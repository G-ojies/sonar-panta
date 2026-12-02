# Counterexamples for `curve_market::decide` (SPEC.md D2 and D5)

Run from this directory:

    cargo run --release --offline

Observed output:

    D2: decide(fct = 2^63, deadline_ts = i64::MAX, now = 0) = Some(Yes) (D2 requires Some(No))
    D2 VIOLATED
    D5: decide(.., now = 0) = Some(Yes), decide(.., now = 1) = Some(No)
    D5 VIOLATED
    2 of 2 properties violated

* **D2.** `pool.finish_curve_timestamp = 2^63` (above `i64::MAX`, so after every deadline) and
  `deadline_ts = i64::MAX`. `i64::try_from(..).unwrap_or(i64::MAX)` clamps the timestamp to
  `i64::MAX`, so `finished <= deadline_ts` holds and `decide` returns `Some(Side::Yes)`, while D2
  requires `Some(Side::No)`.
* **D5.** Fixed pool with `quote_reserve = 1`, `is_migrated = 0`, `finish_curve_timestamp = 0`,
  `threshold = 1`, `deadline_ts = 0`. At `t1 = 0` the reserve rule gives `Some(Side::Yes)`; at
  `t2 = 1 > deadline_ts` that rule no longer applies and `decide` returns `Some(Side::No)`.

The harness is a standalone crate that depends on the unchanged `programs/curve_market` source.
