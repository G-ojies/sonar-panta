# Sonar Graduation Markets: verification spec

Workspace with two Anchor (Solana) programs: `curve_market` (crate `curve_market`) and `grad_resolver`
(crate `grad_resolver`, depends on `curve_market`). Scope is the pure helper functions the on-chain
handlers rely on. The instruction handlers, account-validation macros and cross-program invocations
are OUT of scope.

In scope:
- `curve_market::decide` (programs/curve_market/src/lib.rs)
- `curve_market::payout_for` (programs/curve_market/src/lib.rs)
- `curve_market::dbc::parse_pool`, `curve_market::dbc::parse_config`, `curve_market::dbc::PoolView::curve_complete`
  (programs/curve_market/src/dbc.rs)
- `grad_resolver::market_id_for` (programs/grad_resolver/src/lib.rs)
- `grad_resolver::pm::parse_market`, `grad_resolver::pm::parse_lp_position`,
  `grad_resolver::pm::encode_initialize_market` (programs/grad_resolver/src/pm.rs)

Panics matter: none of these functions may panic on any input (a panic aborts the transaction).
The release profile has `overflow-checks = true`.

## Background: what `decide` means

A market asks "does DBC pool P finish its bonding curve at or before `deadline_ts`?". `decide(pool, threshold,
deadline_ts, now)` returns `Some(Side::Yes)`, `Some(Side::No)`, or `None` (not known yet).
`grad_resolver::halt` calls `decide` at some time t1 and withdraws liquidity; `grad_resolver::resolve` calls it
again at a later time t2 >= t1 (after the deadline) and resolves the market with that answer. If the two calls
disagree, the market is resolved with an outcome different from the one that halted it.

## Properties

### decide
D1. `decide` never panics, for every `PoolView`, `threshold: u64`, `deadline_ts: i64`, `now: i64`.

D2. If `pool.finish_curve_timestamp > 0`, the result is `Some(Yes)` exactly when
`pool.finish_curve_timestamp <= deadline_ts` (comparing as mathematical integers; a timestamp above `i64::MAX`
is after every deadline), else `Some(No)`. The result does not depend on `now`.

D3. If `now <= deadline_ts`, `pool.finish_curve_timestamp == 0`, `pool.is_migrated != 1` and
`pool.quote_reserve < threshold`, the result is `None`.

D4. If `now > deadline_ts`, the result is never `None`.

D5 (stability in time, no extra assumption). For a FIXED `pool`, `threshold` and `deadline_ts`, and any
`t1 <= t2`: if `decide(pool, threshold, deadline_ts, t1) == Some(s)` then
`decide(pool, threshold, deadline_ts, t2) == Some(s)`.
(If this is false, give the counterexample.)

D6 (stability as the pool progresses). Model the pool's evolution as follows: `finish_curve_timestamp` goes
from 0 to a nonzero value at most once and then never changes; when it becomes nonzero it is set to the
current time; `is_migrated` goes from 0 to 1 at most once and only when `finish_curve_timestamp > 0`;
`quote_reserve >= threshold` implies `finish_curve_timestamp > 0`. Under these assumptions, for pool states
p1 (at time t1) and p2 (at a later time t2 >= t1, with p2 reachable from p1), `decide(p1, .., t1) == Some(s)`
implies `decide(p2, .., t2) == Some(s)`.

D7. `decide` agrees with `curve_complete`: if `pool.curve_complete(threshold)` and `now <= deadline_ts`
then `decide(pool, threshold, deadline_ts, now)` is `Some(_)`; and whenever `decide` returns `Some(Yes)`,
`pool.curve_complete(threshold)` is true.

### payout_for
P1. Never panics.
P2. If `winning_stake == 0` returns `Ok(0)`.
P3. If `winning_stake > 0` and `winning_total == 0` returns `Err`.
P4. If `0 < winning_stake <= winning_total`, it returns `Ok(floor(winning_stake * total_pool / winning_total))`,
the result is `<= total_pool`, and it never returns `Err` in that case.
P5 (no over-payment). For any list of stakes `s_1..s_n` (each `<= u64::MAX`) whose sum `W` fits in u64 and is
> 0, and any `total_pool: u64`, the sum of `payout_for(s_i, W, total_pool)` is `<= total_pool`.

### dbc parsing
B1. `parse_pool` and `parse_config` never panic for any byte slice.
B2. `parse_pool(data)` returns `Ok` iff `data.len() >= 424` and `data[0..8]` equals `VIRTUAL_POOL_DISCRIMINATOR`
or `TRANSFER_HOOK_POOL_DISCRIMINATOR`. On `Ok`, `kind` matches the discriminator, `config` is `data[72..104]`,
`quote_reserve` is the little-endian u64 at 240, `is_migrated` is `data[305]`, `migration_progress` is
`data[308]`, `finish_curve_timestamp` is the little-endian u64 at 344.
B3. `parse_config(data)` returns `Ok` iff the discriminator is `POOL_CONFIG_DISCRIMINATOR` with
`data.len() >= 1048`, or `CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR` with `data.len() >= 1128`. On `Ok`,
`quote_mint` is `data[8..40]` and `migration_quote_threshold` is the little-endian u64 at 264.
B4. `curve_complete(threshold)` is exactly `is_migrated == 1 || finish_curve_timestamp > 0 || quote_reserve >= threshold`.

### pm-AMM helpers (grad_resolver)
M1. `parse_market` and `parse_lp_position` never panic for any byte slice.
M2. `parse_market(data)` is `Ok` iff `data.len() >= 176` and `data[0..8] == MARKET_DISCRIMINATOR`; on `Ok` the
fields are read from offsets authority 8, market_id 40 (LE u64), collateral_mint 48, yes_mint 80, no_mint 112,
vault 144.
M3. `parse_lp_position(data)` is `Ok` iff `data.len() >= 88` and `data[0..8] == LP_POSITION_DISCRIMINATOR`; on
`Ok` owner is `data[8..40]`, market is `data[40..72]`, shares is the LE u128 at 72.
M4. `market_id_for(k)` is the little-endian u64 of the first 8 bytes of `k`, and never panics.
M5. `encode_initialize_market(id, end, name, price)` never panics for `name.len() <= 64`, has length
`8 + 8 + 8 + 4 + name.len() + 2`, and is the Borsh encoding: `INITIALIZE_MARKET_DISCRIMINATOR`, `id` LE,
`end` LE, `name.len() as u32` LE, the UTF-8 bytes of `name`, `price` LE.
