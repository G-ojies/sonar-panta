# Formal verification of the graduation-market programs

The pure logic that decides and pays out graduation markets was checked by
[Aristotle](https://aristotle.harmonic.fun) (Harmonic), which proves properties about the compiled Rust in Lean.
Run `eab5a3e2-e6f0-40a9-b225-4d93ab0d8169`, November 2026, on the `curve_market` and `grad_resolver` sources in
`onchain/programs` (release profile, `overflow-checks = true`).

**Result: 20 properties settled. 18 machine-checked proofs, 2 refuted with concrete counterexamples, and neither
counterexample can occur on chain (see below).**

Everything Aristotle returned is in [`verification/aristotle/`](../verification/aristotle):

| File | What it is |
|---|---|
| `SPEC.md` | the 20 properties as they were asked (D1-D7, P1-P5, B1-B4, M1-M5) |
| `ARISTOTLE_SUMMARY.md` | Aristotle's own report: what was proved, refuted and assumed |
| `Spec/`, `SepLogic/` | the public Lean specifications the proofs are stated against |
| `decide_counterexamples/` | a runnable crate that reproduces the two refutations against the unchanged program source |

## What is proved

| Function | Properties | In plain words |
|---|---|---|
| `curve_market::decide` | D1, D3, D4, D6, D7 | never panics; the answer is exactly the four-rule decision; before the deadline with no finish it says "not yet"; after the deadline it always answers; **once it answers, the answer never changes as a real pool evolves** (D6); it agrees with `curve_complete` |
| `curve_market::payout_for` | P1-P5 | never panics; a zero stake gets 0 and a winning side with no stake is an error; for any stake up to the winning total it returns the floored pro-rata share and never fails; **the payouts to all winners never add up to more than the pool** (P5) |
| `dbc::parse_pool`, `dbc::parse_config`, `PoolView::curve_complete` | B1-B4 | the Meteora DBC account parsers never panic on any byte slice, accept exactly the right account types and sizes, and read exactly the documented offsets |
| `grad_resolver` `parse_market`, `parse_lp_position`, `market_id_for`, `encode_initialize_market` | M1-M5 | the pm-AMM account parsers and the instruction encoder never panic, and the encoder emits exactly the Borsh bytes (length `30 + name.len()`) |

Results are partial correctness: no undefined behaviour, no panic or unwinding, and the stated result whenever the
call returns. Assumptions are explicit premises in the Lean files: the code anchor-lang 1.0.2 generates for error
values, `solana-address` byte conversions, a few in-bounds `std` slice and `Vec` operations in `grad_resolver`, and
objects smaller than 2^56 bytes. The instruction handlers, account constraints and CPIs were out of scope.

## The two refuted properties, and why they cannot happen on chain

Run them yourself: `cd verification/aristotle/decide_counterexamples && cargo run --release`
(it uses the lockfile Aristotle verified against).

**D2: a finish timestamp above `i64::MAX` against a deadline of exactly `i64::MAX`.**
`decide` converts the pool's `u64` finish timestamp with `i64::try_from(..).unwrap_or(i64::MAX)`, so a timestamp of
2^63 or more compares as "finished in time" when the deadline is `i64::MAX`. On chain this needs both:

- a market deadline of `i64::MAX`, but `curve_market::create_market` and `grad_resolver` both refuse any deadline
  more than `MAX_DEADLINE_SECS` (180 days) after the current clock; and
- a finish timestamp of 2^63 or more, but Meteora DBC sets it in the swap that completes the curve, from the
  current Unix time, which is nowhere near 2^63 seconds.

So D2 is unreachable. The function could still compare as wide integers for robustness; that would need a program
upgrade and is left for the next deploy.

**D5: the same pool snapshot answering Yes before the deadline and No after it.**
D5 was deliberately the strong form, with no assumption about how pools change: a pool whose reserve has reached the
threshold but which has no finish timestamp answers Yes before the deadline and No after it. That pool state does
not exist on Meteora DBC. In `process_swap.rs` the quote reserve changes only in swaps, the swap that reaches
`migration_quote_threshold` sets `finish_curve_timestamp` in the same instruction (or the whole swap reverts), and
swaps are refused once the curve is complete. Under that real pool evolution, stability is property **D6, which is
proved**: once `halt` sees an answer, `resolve` sees the same one.
