module

public import Mathlib

/-!
# Pure mathematical models of the Sonar graduation-market helpers

Independent models of the pure helper functions of the `curve_market` and
`grad_resolver` crates, written from the Rust source and `SPEC.md`:

* `curve_market::decide`, `curve_market::payout_for`
* `curve_market::dbc::parse_pool`, `curve_market::dbc::parse_config`,
  `curve_market::dbc::PoolView::curve_complete`
* `grad_resolver::market_id_for`, `grad_resolver::pm::parse_market`,
  `grad_resolver::pm::parse_lp_position`, `grad_resolver::pm::encode_initialize_market`

Bytes are modelled as natural numbers (`u8` values are `< 256`), byte slices as
`List Nat`, unsigned integers as `Nat` and signed integers as `Int`.
A `Pubkey` is modelled by its 32 bytes.  `Result<T>` / `Option<T>` results of
the Rust functions are modelled by `Option` (`none` = `Err(_)`).

The `*_statement` definitions are the `SPEC.md` properties phrased over these
models.  They are statements only; no proofs live in this file.
-/

@[expose] public section

namespace Spec

/-! ## Integer ranges -/

/-- `i64::MAX = 2^63 - 1`. -/
def i64Max : Int := 2 ^ 63 - 1

/-- `i64::MIN = -2^63`. -/
def i64Min : Int := -(2 ^ 63)

/-- `x` is a value of Rust type `u8`. -/
def IsU8 (x : Nat) : Prop := x < 2 ^ 8

/-- `x` is a value of Rust type `u16`. -/
def IsU16 (x : Nat) : Prop := x < 2 ^ 16

/-- `x` is a value of Rust type `u64`. -/
def IsU64 (x : Nat) : Prop := x < 2 ^ 64

/-- `x` is a value of Rust type `i64`. -/
def IsI64 (x : Int) : Prop := i64Min ≤ x ∧ x ≤ i64Max

/-- Every element of the list is a byte (`u8`). -/
def IsBytes (bs : List Nat) : Prop := ∀ b ∈ bs, b < 256

/-! ## Little-endian byte helpers -/

/-- The unsigned integer encoded little-endian by the byte list `bs`
(as `u64::from_le_bytes` / `u128::from_le_bytes` for 8 / 16 bytes). -/
def leNat : List Nat → Nat
  | [] => 0
  | b :: bs => b + 256 * leNat bs

/-- The `n` little-endian bytes of `x mod 256^n` (as `to_le_bytes` on an
`n`-byte unsigned integer holding `x`; higher bits are truncated, as with an
`as` cast). -/
def leBytes : Nat → Nat → List Nat
  | 0, _ => []
  | n + 1, x => x % 256 :: leBytes n (x / 256)

/-- The two's-complement 64-bit pattern of an `i64` value, as a `u64`. -/
def i64Bits (x : Int) : Nat := (x % (2 ^ 64 : Int)).toNat

/-- The subslice `data[off..off + len]` (only meaningful when it is in bounds). -/
def slice (data : List Nat) (off len : Nat) : List Nat := (data.drop off).take len

/-! ## `curve_market::Side`, `dbc::PoolKind`, `dbc::PoolView`, `dbc::ConfigView` -/

/-- `curve_market::Side`: `Yes` / `No`. -/
inductive Side
  | yes
  | no
  deriving DecidableEq, Repr

/-- `curve_market::dbc::PoolKind`: `Virtual` (a `VirtualPool` under a `PoolConfig`)
or `TransferHook` (a `TransferHookPool` under a `ConfigWithTransferHook`). -/
inductive PoolKind
  | virtual
  | transferHook
  deriving DecidableEq, Repr

/-- `curve_market::dbc::PoolView`: the DBC pool fields the market reads.
`config` is the 32 bytes of the config `Pubkey`. -/
structure PoolModel where
  /-- `kind: PoolKind` -/
  kind : PoolKind
  /-- `config: Pubkey`, as its 32 bytes -/
  config : List Nat
  /-- `quote_reserve: u64` -/
  quote_reserve : Nat
  /-- `is_migrated: u8` -/
  is_migrated : Nat
  /-- `migration_progress: u8` -/
  migration_progress : Nat
  /-- `finish_curve_timestamp: u64` -/
  finish_curve_timestamp : Nat
  deriving DecidableEq, Repr

/-- A `PoolModel` whose fields are values of the Rust field types
(`config` is 32 bytes, `u64`/`u8` fields are in range). -/
def PoolModel.WF (p : PoolModel) : Prop :=
  p.config.length = 32 ∧ IsBytes p.config ∧ IsU64 p.quote_reserve ∧
  IsU8 p.is_migrated ∧ IsU8 p.migration_progress ∧ IsU64 p.finish_curve_timestamp

/-- `curve_market::dbc::ConfigView`: the DBC config fields the market reads. -/
structure ConfigModel where
  /-- `kind: PoolKind` -/
  kind : PoolKind
  /-- `quote_mint: Pubkey`, as its 32 bytes -/
  quote_mint : List Nat
  /-- `migration_quote_threshold: u64` -/
  migration_quote_threshold : Nat
  deriving DecidableEq, Repr

/-! ## `curve_market::decide` and `PoolView::curve_complete` -/

/-- Model of `curve_market::decide(pool, threshold, deadline_ts, now)`.

```text
if pool.finish_curve_timestamp > 0 {
    let finished = i64::try_from(pool.finish_curve_timestamp).unwrap_or(i64::MAX);
    return Some(if finished <= deadline_ts { Yes } else { No });
}
if pool.is_migrated == 1 { return Some(Yes); }
if pool.quote_reserve >= threshold && now <= deadline_ts { return Some(Yes); }
if now > deadline_ts { return Some(No); }
None
```
`i64::try_from(u).unwrap_or(i64::MAX)` on a `u64` is `min u i64::MAX`. -/
def decideModel (p : PoolModel) (threshold : Nat) (deadline_ts now : Int) : Option Side :=
  if 0 < p.finish_curve_timestamp then
    some (if min (p.finish_curve_timestamp : Int) i64Max ≤ deadline_ts then Side.yes else Side.no)
  else if p.is_migrated = 1 then
    some Side.yes
  else if threshold ≤ p.quote_reserve ∧ now ≤ deadline_ts then
    some Side.yes
  else if deadline_ts < now then
    some Side.no
  else
    none

/-- Model of `PoolView::curve_complete(threshold)`:
`is_migrated == 1 || finish_curve_timestamp > 0 || quote_reserve >= threshold`. -/
def curveCompleteModel (p : PoolModel) (threshold : Nat) : Bool :=
  p.is_migrated == 1 || decide (0 < p.finish_curve_timestamp) || decide (threshold ≤ p.quote_reserve)

/-! ## `curve_market::payout_for` -/

/-- Model of `curve_market::payout_for(winning_stake, winning_total, total_pool)`;
`none` models `Err(CurveError::Overflow)`.

```text
if winning_stake == 0 { return Ok(0); }
require!(winning_total > 0, CurveError::Overflow);
let payout = (winning_stake as u128).checked_mul(total_pool as u128)?   // u128 overflow -> Err
                 .checked_div(winning_total as u128)?;                   // never fails here
u64::try_from(payout)                                                     // > u64::MAX -> Err
```
-/
def payoutModel (stake total pool : Nat) : Option Nat :=
  if stake = 0 then some 0
  else if total = 0 then none
  else if 2 ^ 128 ≤ stake * pool then none
  else if stake * pool / total < 2 ^ 64 then some (stake * pool / total)
  else none

/-! ## `curve_market::dbc` byte parsing -/

/-- `VIRTUAL_POOL_DISCRIMINATOR = [213, 224, 5, 209, 98, 69, 119, 92]`. -/
def VIRTUAL_POOL_DISCRIMINATOR : List Nat := [213, 224, 5, 209, 98, 69, 119, 92]
/-- `TRANSFER_HOOK_POOL_DISCRIMINATOR = [237, 219, 184, 23, 42, 189, 169, 35]`. -/
def TRANSFER_HOOK_POOL_DISCRIMINATOR : List Nat := [237, 219, 184, 23, 42, 189, 169, 35]
/-- `POOL_CONFIG_DISCRIMINATOR = [26, 108, 14, 123, 116, 230, 129, 43]`. -/
def POOL_CONFIG_DISCRIMINATOR : List Nat := [26, 108, 14, 123, 116, 230, 129, 43]
/-- `CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR = [40, 220, 194, 251, 41, 199, 123, 253]`. -/
def CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR : List Nat := [40, 220, 194, 251, 41, 199, 123, 253]

/-- `VIRTUAL_POOL_LEN = TRANSFER_HOOK_POOL_LEN = 424`. -/
def POOL_LEN : Nat := 424
/-- `POOL_CONFIG_LEN = 1048`. -/
def POOL_CONFIG_LEN : Nat := 1048
/-- `CONFIG_WITH_TRANSFER_HOOK_LEN = 1128`. -/
def CONFIG_WITH_TRANSFER_HOOK_LEN : Nat := 1128

/-- The `PoolView` read from pool bytes `data` once the kind is known and
`data.len() >= 424`: `config = data[72..104]`, `quote_reserve` = LE `u64` at 240,
`is_migrated = data[305]`, `migration_progress = data[308]`,
`finish_curve_timestamp` = LE `u64` at 344. -/
def poolFields (kind : PoolKind) (data : List Nat) : PoolModel where
  kind := kind
  config := slice data 72 32
  quote_reserve := leNat (slice data 240 8)
  is_migrated := data.getD 305 0
  migration_progress := data.getD 308 0
  finish_curve_timestamp := leNat (slice data 344 8)

/-- Model of `curve_market::dbc::parse_pool(data)` (`none` = `Err`):
requires `data.len() >= 8`; the first 8 bytes select `Virtual`
(`VIRTUAL_POOL_DISCRIMINATOR`) or `TransferHook` (`TRANSFER_HOOK_POOL_DISCRIMINATOR`),
any other discriminator is an error; then requires `data.len() >= 424` and reads
the fields of `poolFields`. -/
def parsePoolModel (data : List Nat) : Option PoolModel :=
  if data.length < 8 then none
  else
    let kind? : Option PoolKind :=
      if data.take 8 = VIRTUAL_POOL_DISCRIMINATOR then some PoolKind.virtual
      else if data.take 8 = TRANSFER_HOOK_POOL_DISCRIMINATOR then some PoolKind.transferHook
      else none
    match kind? with
    | none => none
    | some kind => if data.length < POOL_LEN then none else some (poolFields kind data)

/-- Model of `curve_market::dbc::parse_config(data)` (`none` = `Err`):
requires `data.len() >= 8`; `POOL_CONFIG_DISCRIMINATOR` selects `Virtual` with
minimum length 1048, `CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR` selects
`TransferHook` with minimum length 1128, anything else is an error; on success
`quote_mint = data[8..40]` and `migration_quote_threshold` is the LE `u64` at 264. -/
def parseConfigModel (data : List Nat) : Option ConfigModel :=
  if data.length < 8 then none
  else
    let sel : Option (PoolKind × Nat) :=
      if data.take 8 = POOL_CONFIG_DISCRIMINATOR then some (PoolKind.virtual, POOL_CONFIG_LEN)
      else if data.take 8 = CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR then
        some (PoolKind.transferHook, CONFIG_WITH_TRANSFER_HOOK_LEN)
      else none
    match sel with
    | none => none
    | some (kind, minLen) =>
      if data.length < minLen then none
      else some { kind := kind
                  quote_mint := slice data 8 32
                  migration_quote_threshold := leNat (slice data 264 8) }

/-! ## `grad_resolver` helpers -/

/-- `pm::MARKET_DISCRIMINATOR = [219, 190, 213, 55, 0, 227, 198, 154]`. -/
def MARKET_DISCRIMINATOR : List Nat := [219, 190, 213, 55, 0, 227, 198, 154]
/-- `pm::LP_POSITION_DISCRIMINATOR = [105, 241, 37, 200, 224, 2, 252, 90]`. -/
def LP_POSITION_DISCRIMINATOR : List Nat := [105, 241, 37, 200, 224, 2, 252, 90]
/-- `pm::INITIALIZE_MARKET_DISCRIMINATOR = [35, 35, 189, 193, 155, 48, 170, 203]`. -/
def INITIALIZE_MARKET_DISCRIMINATOR : List Nat := [35, 35, 189, 193, 155, 48, 170, 203]

/-- `grad_resolver::pm::MarketView`. Pubkeys are modelled by their 32 bytes. -/
structure MarketModel where
  /-- `authority: Pubkey` -/
  authority : List Nat
  /-- `market_id: u64` -/
  market_id : Nat
  /-- `collateral_mint: Pubkey` -/
  collateral_mint : List Nat
  /-- `yes_mint: Pubkey` -/
  yes_mint : List Nat
  /-- `no_mint: Pubkey` -/
  no_mint : List Nat
  /-- `vault: Pubkey` -/
  vault : List Nat
  deriving DecidableEq, Repr

/-- `grad_resolver::pm::LpView`. -/
structure LpModel where
  /-- `owner: Pubkey` -/
  owner : List Nat
  /-- `market: Pubkey` -/
  market : List Nat
  /-- `shares: u128` -/
  shares : Nat
  deriving DecidableEq, Repr

/-- Model of `grad_resolver::pm::parse_market(data)` (`none` = `Err`):
`Ok` iff `data.len() >= 176 && data[..8] == MARKET_DISCRIMINATOR`; fields at
authority 8, market_id 40 (LE `u64`), collateral_mint 48, yes_mint 80,
no_mint 112, vault 144. -/
def parseMarketModel (data : List Nat) : Option MarketModel :=
  if 176 ≤ data.length ∧ data.take 8 = MARKET_DISCRIMINATOR then
    some { authority := slice data 8 32
           market_id := leNat (slice data 40 8)
           collateral_mint := slice data 48 32
           yes_mint := slice data 80 32
           no_mint := slice data 112 32
           vault := slice data 144 32 }
  else none

/-- Model of `grad_resolver::pm::parse_lp_position(data)` (`none` = `Err`):
`Ok` iff `data.len() >= 88 && data[..8] == LP_POSITION_DISCRIMINATOR`;
owner `data[8..40]`, market `data[40..72]`, shares the LE `u128` at 72. -/
def parseLpModel (data : List Nat) : Option LpModel :=
  if 88 ≤ data.length ∧ data.take 8 = LP_POSITION_DISCRIMINATOR then
    some { owner := slice data 8 32
           market := slice data 40 32
           shares := leNat (slice data 72 16) }
  else none

/-- Model of `grad_resolver::market_id_for(binding)`: the little-endian `u64`
of the first 8 bytes of the 32-byte key `binding`. -/
def marketIdModel (key : List Nat) : Nat := leNat (key.take 8)

/-- Model of `grad_resolver::pm::encode_initialize_market(market_id, end_ts, name,
initial_price_bps)`, with `name` given by its UTF-8 bytes: the Borsh encoding
`INITIALIZE_MARKET_DISCRIMINATOR ++ market_id.to_le_bytes() ++ end_ts.to_le_bytes()
++ (name.len() as u32).to_le_bytes() ++ name.as_bytes() ++ initial_price_bps.to_le_bytes()`. -/
def encodeInitializeMarketModel (id : Nat) (end_ts : Int) (name : List Nat) (price : Nat) :
    List Nat :=
  INITIALIZE_MARKET_DISCRIMINATOR ++ leBytes 8 id ++ leBytes 8 (i64Bits end_ts) ++
    leBytes 4 name.length ++ name ++ leBytes 2 price

/-! ## D6: pool evolution -/

/-- Per-state invariant of a DBC pool assumed in D6, for config threshold `thr`:
`is_migrated` is 0, or it is 1 and `finish_curve_timestamp > 0`; and
`quote_reserve >= thr` implies `finish_curve_timestamp > 0`. -/
def PoolInvariant (thr : Nat) (p : PoolModel) : Prop :=
  (p.is_migrated = 0 ∨ (p.is_migrated = 1 ∧ 0 < p.finish_curve_timestamp)) ∧
  (thr ≤ p.quote_reserve → 0 < p.finish_curve_timestamp)

/-- D6 evolution model: pool state `p2` observed at time `t2` is reachable from
state `p1` observed at time `t1`:
* `t1 ≤ t2`;
* both states satisfy `PoolInvariant thr`;
* a nonzero `finish_curve_timestamp` never changes;
* if `finish_curve_timestamp` goes from 0 to nonzero it was set to the current
  time, so `t1 ≤ p2.finish_curve_timestamp ≤ t2`;
* `is_migrated` never goes back from 1. -/
def PoolEvolves (thr : Nat) (p1 : PoolModel) (t1 : Int) (p2 : PoolModel) (t2 : Int) : Prop :=
  t1 ≤ t2 ∧
  PoolInvariant thr p1 ∧ PoolInvariant thr p2 ∧
  (p1.finish_curve_timestamp ≠ 0 → p2.finish_curve_timestamp = p1.finish_curve_timestamp) ∧
  (p1.finish_curve_timestamp = 0 → p2.finish_curve_timestamp ≠ 0 →
    t1 ≤ (p2.finish_curve_timestamp : Int) ∧ (p2.finish_curve_timestamp : Int) ≤ t2) ∧
  (p1.is_migrated = 1 → p2.is_migrated = 1)

/-! ## `SPEC.md` properties over the models

D1, P1, B1, M1 ("never panics") and the panic part of M4 / M5 concern the Rust
execution itself and have no pure counterpart. -/

/-- D2: for a pool with `finish_curve_timestamp > 0`, `decide` returns `Some(Yes)`
exactly when `finish_curve_timestamp <= deadline_ts` as integers (else `Some(No)`),
independently of `now`. -/
def D2_statement : Prop :=
  ∀ (p : PoolModel) (thr : Nat) (dl now : Int),
    p.WF → IsU64 thr → IsI64 dl → IsI64 now → 0 < p.finish_curve_timestamp →
    decideModel p thr dl now =
      some (if (p.finish_curve_timestamp : Int) ≤ dl then Side.yes else Side.no)

/-- D3: if `now <= deadline_ts`, `finish_curve_timestamp == 0`, `is_migrated != 1`
and `quote_reserve < threshold`, `decide` returns `None`. -/
def D3_statement : Prop :=
  ∀ (p : PoolModel) (thr : Nat) (dl now : Int),
    now ≤ dl → p.finish_curve_timestamp = 0 → p.is_migrated ≠ 1 → p.quote_reserve < thr →
    decideModel p thr dl now = none

/-- D4: if `now > deadline_ts`, `decide` never returns `None`. -/
def D4_statement : Prop :=
  ∀ (p : PoolModel) (thr : Nat) (dl now : Int), dl < now → decideModel p thr dl now ≠ none

/-- D5: for a fixed pool, threshold and deadline, a `Some(s)` answer at time `t1`
is the same at every later time `t2 >= t1`. -/
def D5_statement : Prop :=
  ∀ (p : PoolModel) (thr : Nat) (dl t1 t2 : Int) (s : Side),
    p.WF → IsU64 thr → IsI64 dl → IsI64 t1 → IsI64 t2 →
    t1 ≤ t2 → decideModel p thr dl t1 = some s → decideModel p thr dl t2 = some s

/-- D6: under the pool-evolution model `PoolEvolves`, with `deadline_ts`, `t1`, `t2`
values of type `i64`, a `Some(s)` answer for `p1` at `t1` is the answer for `p2`
at `t2`. -/
def D6_statement : Prop :=
  ∀ (thr : Nat) (dl : Int) (p1 : PoolModel) (t1 : Int) (p2 : PoolModel) (t2 : Int) (s : Side),
    IsI64 dl → IsI64 t1 → IsI64 t2 →
    PoolEvolves thr p1 t1 p2 t2 →
    decideModel p1 thr dl t1 = some s → decideModel p2 thr dl t2 = some s

/-- D7: `decide` agrees with `curve_complete`: a complete curve at or before the
deadline gives `Some(_)`, and `Some(Yes)` implies the curve is complete. -/
def D7_statement : Prop :=
  ∀ (p : PoolModel) (thr : Nat) (dl now : Int),
    (curveCompleteModel p thr = true → now ≤ dl → (decideModel p thr dl now).isSome) ∧
    (decideModel p thr dl now = some Side.yes → curveCompleteModel p thr = true)

/-- P2: `payout_for(0, winning_total, total_pool) == Ok(0)`. -/
def P2_statement : Prop := ∀ total pool : Nat, payoutModel 0 total pool = some 0

/-- P3: `winning_stake > 0` and `winning_total == 0` gives `Err`. -/
def P3_statement : Prop := ∀ stake pool : Nat, 0 < stake → payoutModel stake 0 pool = none

/-- P4: for `u64` inputs with `0 < winning_stake <= winning_total`, the result is
`Ok(floor(winning_stake * total_pool / winning_total))`, and it is `<= total_pool`. -/
def P4_statement : Prop :=
  ∀ stake total pool : Nat, IsU64 stake → IsU64 total → IsU64 pool →
    0 < stake → stake ≤ total →
    payoutModel stake total pool = some (stake * pool / total) ∧ stake * pool / total ≤ pool

/-- P5: for `u64` stakes whose sum `W` is a positive `u64` and a `u64` `total_pool`,
every `payout_for(s_i, W, total_pool)` is `Ok`, and the payouts sum to at most
`total_pool`. -/
def P5_statement : Prop :=
  ∀ (stakes : List Nat) (pool : Nat), (∀ s ∈ stakes, IsU64 s) → IsU64 pool →
    0 < stakes.sum → IsU64 stakes.sum →
    (∀ s ∈ stakes, (payoutModel s stakes.sum pool).isSome) ∧
    (stakes.map (fun s => (payoutModel s stakes.sum pool).getD 0)).sum ≤ pool

/-- B2: `parse_pool(data)` is `Ok` iff `data.len() >= 424` and `data[0..8]` is one of
the two pool discriminators; on `Ok` the kind matches the discriminator and the
fields are read at the documented offsets (`poolFields`). -/
def B2_statement : Prop :=
  ∀ data : List Nat,
    ((parsePoolModel data).isSome ↔
      (POOL_LEN ≤ data.length ∧
        (data.take 8 = VIRTUAL_POOL_DISCRIMINATOR ∨
          data.take 8 = TRANSFER_HOOK_POOL_DISCRIMINATOR))) ∧
    ∀ v, parsePoolModel data = some v →
      (data.take 8 = VIRTUAL_POOL_DISCRIMINATOR → v = poolFields PoolKind.virtual data) ∧
      (data.take 8 = TRANSFER_HOOK_POOL_DISCRIMINATOR → v = poolFields PoolKind.transferHook data)

/-- B3: `parse_config(data)` is `Ok` iff the discriminator is
`POOL_CONFIG_DISCRIMINATOR` with `data.len() >= 1048`, or
`CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR` with `data.len() >= 1128`; on `Ok`,
`quote_mint = data[8..40]` and `migration_quote_threshold` is the LE `u64` at 264. -/
def B3_statement : Prop :=
  ∀ data : List Nat,
    ((parseConfigModel data).isSome ↔
      ((data.take 8 = POOL_CONFIG_DISCRIMINATOR ∧ POOL_CONFIG_LEN ≤ data.length) ∨
       (data.take 8 = CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR ∧
          CONFIG_WITH_TRANSFER_HOOK_LEN ≤ data.length))) ∧
    ∀ v, parseConfigModel data = some v →
      v.quote_mint = slice data 8 32 ∧ v.migration_quote_threshold = leNat (slice data 264 8)

/-- B4: `curve_complete(threshold)` is exactly
`is_migrated == 1 || finish_curve_timestamp > 0 || quote_reserve >= threshold`. -/
def B4_statement : Prop :=
  ∀ (p : PoolModel) (thr : Nat),
    curveCompleteModel p thr = true ↔
      (p.is_migrated = 1 ∨ 0 < p.finish_curve_timestamp ∨ thr ≤ p.quote_reserve)

/-- M5 (length part): for `name.len() <= 64` the encoding has length
`8 + 8 + 8 + 4 + name.len() + 2`. -/
def M5_length_statement : Prop :=
  ∀ (id : Nat) (end_ts : Int) (name : List Nat) (price : Nat),
    name.length ≤ 64 →
    (encodeInitializeMarketModel id end_ts name price).length = 8 + 8 + 8 + 4 + name.length + 2

end Spec

end
