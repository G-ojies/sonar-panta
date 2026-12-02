//! Concrete counterexamples to SPEC.md properties D2 and D5 for
//! `curve_market::decide`, run against the unchanged crate.
//!
//! Run with: `cargo run --release --offline` from this directory.

use curve_market::dbc::{PoolKind, PoolView};
use curve_market::{decide, Side};
use anchor_lang::prelude::Pubkey;

fn pool(quote_reserve: u64, is_migrated: u8, finish_curve_timestamp: u64) -> PoolView {
    PoolView {
        kind: PoolKind::Virtual,
        config: Pubkey::default(),
        quote_reserve,
        is_migrated,
        migration_progress: 0,
        finish_curve_timestamp,
    }
}

fn main() {
    let mut failures = 0;

    // D2: finish_curve_timestamp = 2^63 is above i64::MAX, so it is after every
    // deadline and D2 requires Some(No). With deadline_ts = i64::MAX, `decide`
    // clamps the timestamp to i64::MAX and answers Some(Yes).
    let p = pool(0, 0, 1u64 << 63);
    let r = decide(&p, 0, i64::MAX, 0);
    println!("D2: decide(fct = 2^63, deadline_ts = i64::MAX, now = 0) = {:?} (D2 requires Some(No))", r);
    if r != Some(Side::No) {
        println!("D2 VIOLATED");
        failures += 1;
    }

    // D5: fixed pool (quote_reserve = 1, not migrated, no finish timestamp),
    // threshold = 1, deadline_ts = 0. At t1 = 0 the answer is Some(Yes); at the
    // later time t2 = 1 the answer flips to Some(No).
    let p = pool(1, 0, 0);
    let r1 = decide(&p, 1, 0, 0);
    let r2 = decide(&p, 1, 0, 1);
    println!("D5: decide(.., now = 0) = {:?}, decide(.., now = 1) = {:?}", r1, r2);
    if r1 == Some(Side::Yes) && r2 != r1 {
        println!("D5 VIOLATED");
        failures += 1;
    }

    println!("{} of 2 properties violated", failures);
}
