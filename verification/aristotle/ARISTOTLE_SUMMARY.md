# Summary of changes for run eab5a3e2-e6f0-40a9-b225-4d93ab0d8169
All 20 numbered properties in SPEC.md are settled: 18 hold and 2 (D2, D5) are false, with concrete counterexamples. The 18 positive results are machine-checked proofs about the compiled code (release profile, `overflow-checks = true`). Each is registered in the Properties table. Following your answer to the scope question, only the supplied code was verified; third-party calls are covered by explicit assumptions listed below.

**Refuted (counterexamples in `sim/decide_counterexamples/`, run with `cargo run --release --offline`):**
- **D2:** with `finish_curve_timestamp = 2^63` and `deadline_ts = i64::MAX`, `decide` returns `Some(Yes)` instead of `Some(No)`. The cause is that `i64::try_from(..).unwrap_or(i64::MAX)` clamps the timestamp to `i64::MAX`.
- **D5:** take `quote_reserve = 1`, `threshold = 1`, no migration, no finish timestamp and `deadline_ts = 0`. `decide` returns `Some(Yes)` at `now = 0` but `Some(No)` at `now = 1`.

**Proved:**
- **`decide`:** D1 (never panics, and the result is exactly the four-rule decision), D3, D4, D6 (under SPEC's pool-evolution model) and D7.
- **`PoolView::curve_complete`:** B4. These `decide`/`curve_complete` results take the pool by `&PoolView`. Their proof is complete, but the property rows are plain-language statements rather than public specification files. The `std` calls `i64::try_from` and `Result::unwrap_or` are proved too, not assumed.
- **`payout_for`:** P1–P5, with public specifications in `Spec/CurveMarket/PayoutFor.lean`. P5 says every call `payout_for(s_i, W, total_pool)` returns `Ok(pay_i)` and the payouts sum to at most `total_pool`.
- **`parse_pool` / `parse_config`:** B1 (one row per function), B2 and B3, in `Spec/CurveMarket/Parse.lean`.
- **`parse_market` / `parse_lp_position`:** M1, M2 and M3. **`market_id_for`:** M4. Both in `Spec/GradResolver/Parse.lean`.
- **`encode_initialize_market`:** M5, in `Spec/GradResolver/Encode.lean`. For `name.len() <= 64` it never panics and returns an owned `Vec<u8>` of length `30 + name.len()` holding exactly the Borsh encoding.
- `read_u64`, `read_u8`, `read_pubkey`, `pubkey_at` and the small `std` helpers they reach are proved, not assumed. This covers slice `len`/`get`, `&data[..8]` in `curve_market`, `[u8]`/array `==`, `try_into`, `from_le_bytes`/`to_le_bytes`, `str::len`/`as_bytes`, `checked_mul`/`checked_div` on `u128`, `TryFrom<u128> for u64`, and the `Option`/`Result` combinators and `?`.

**Assumed (not verified), stated as explicit premises in the public specifications:**
- **anchor-lang 1.0.2 error construction:** the code its `#[error_code]` macro generates for `CurveError` and `ResolverError` (`name()`, `Into<u32>`, `to_string()`, `Into<anchor_lang::error::Error>`), plus `From<AnchorError> for Error`. These are assumed to return valid values without panicking, and the boxed `Error` is owned by the caller. This matters only on `Err` paths. The contracts are in `Spec/CurveMarket/External.lean` and `Spec/GradResolver/External.lean`.
- **solana-address 2.8.0:** `Address::new_from_array(a)` returns `Address(a)`, and `Address::to_bytes` returns the wrapped bytes.
- **`std`, used only in `grad_resolver`:**
  - In-bounds `&data[a..b]` and `&data[..b]`, and equal-length `copy_from_slice` (`Spec/GradResolver/StdExt.lean`).
  - `<[u8]>::to_vec` and `Vec::<u8>::extend_from_slice` append exactly the given bytes, with std's growth bound on capacity (`Spec/GradResolver/VecExt.lean`). Allocation failure aborts, which counts as not returning.
- **Constants:** the compiled read-only constants (discriminators, promoted `CurveError`/`ResolverError` values, source-file name strings) hold their compiled bytes.
- **Object size:** every Rust object is smaller than \(2^{56}\) bytes. This is explicit as `data.len() < 2^56` in the byte-slice results.

All results are partial correctness: no undefined behaviour, no unwinding, and the stated result if the call returns. Termination is not claimed. Not verified: the instruction handlers, account-validation macros and cross-program invocations, which SPEC.md puts out of scope, and the bodies of the third-party functions above.

## Suggested follow-up

One likely unintended bug in `curve_market::decide`, behind both D2 and D5:

- **D2:** `unwrap_or(i64::MAX)` makes a `finish_curve_timestamp` above `i64::MAX` count as finishing in time when `deadline_ts == i64::MAX`.
- **D5:** the `quote_reserve >= threshold && now <= deadline_ts` rule means one pool snapshot can answer `Some(Yes)` before the deadline and `Some(No)` after it. So `halt` and `resolve` can disagree unless the D6 invariants hold, i.e. the reserve can't reach the threshold without the finish timestamp being set.

I can propose and verify a fix for either if that's useful. For D2, compare as mathematical integers by returning `No` when the timestamp doesn't fit in `i64`. For D5, pin the decision once it is `Some`.