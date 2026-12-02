module

public import Spec.Rust.CurveMarket
public import Spec.CurveMarket.External
public import Spec.Model
public import SepLogic.Public

/-!
# Public contracts of `curve_market::payout_for`

```rust
pub fn payout_for(winning_stake: u64, winning_total: u64, total_pool: u64) -> Result<u64> {
    if winning_stake == 0 {
        return Ok(0);
    }
    require!(winning_total > 0, CurveError::Overflow);
    let payout = (winning_stake as u128)
        .checked_mul(total_pool as u128)
        .ok_or(CurveError::Overflow)?
        .checked_div(winning_total as u128)
        .ok_or(CurveError::Overflow)?;
    u64::try_from(payout).map_err(|_| CurveError::Overflow.into())
}
```

`Result<u64>` is `Result<u64, anchor_lang::error::Error>`: `Ok(n)` is variant `0` holding `n`,
`Err(e)` is variant `1` holding `e`. Every property is about calls with three `u64` arguments.
"Never panics" means the call never unwinds.

Properties P1 and P3 reach the `require!` failure path, which builds an
`anchor_lang::error::AnchorError` from the program's constant data (the `CurveError` value and
the source file name): they assume, through `payout_for_globals`, that this constant data holds its
compiled bytes, as it does for the loaded program.
-/

@[expose] public section

namespace Spec.CurveMarket

open Iris Iris.BI Rust2Lean.Public Mir.CurveMarket

variable {PROP : Type} [BI PROP]

/-- The Rust type `u64`. -/
def u64Ty (S : Vocab PROP) : S.Ty := S.intTy false 8

/-- The arguments `(winning_stake, winning_total, total_pool)` of a `payout_for` call. -/
def payoutArgs (S : Vocab PROP) (ws wt tp : Nat) : List (S.Value × S.Ty) :=
  [(S.intVal ws, u64Ty S), (S.intVal wt, u64Ty S), (S.intVal tp, u64Ty S)]

/-- `Ok(n)` of `Result<u64>`. -/
def okU64 (S : Vocab PROP) (n : Nat) : S.Value := S.variantVal 0 (S.tupleVal [S.intVal n])

/-- `Err(e)` of `Result<u64>`. -/
def errOf (S : Vocab PROP) (e : S.Value) : S.Value := S.variantVal 1 (S.tupleVal [e])

/-- The UTF-8 bytes of `"programs/curve_market/src/lib.rs"`. -/
def libRsPath : List UInt8 := "programs/curve_market/src/lib.rs".toUTF8.toList

/-- The constant data `payout_for`'s `require!` failure path reads holds its compiled bytes: the
`CurveError::Overflow` value (discriminant `19`, a little-endian `u32`) and the source file name
`"programs/curve_market/src/lib.rs"`. -/
def payout_for_globals (S : Vocab PROP) : PROP :=
  iprop(S.global Global.«const [4 bytes] 332647e91d00cce4» 4 [19, 0, 0, 0] ∗
    S.global Global.«"programs/curve_market/src/lib.rs"» 1 libRsPath)

/--
P1: `payout_for` never panics: for any `u64` arguments, the call returns
(with `Ok` or `Err`) and never unwinds.
-/
def payout_for_P1 : Property := fun S =>
  -- Assuming the third-party error-construction code behaves as stated in `curveErrors_ext`,
  curveErrors_ext S →
  -- for any `winning_stake`, `winning_total`, `total_pool`,
  ∀ (ws wt tp : Nat),
    -- PRECONDITIONS
    -- that are `u64` values,
    ws < 2 ^ 64 → wt < 2 ^ 64 → tp < 2 ^ 64 →
    -- and with the program's constant data holding its compiled bytes,
    payout_for_globals S ⊢
      -- the call does not unwind.
      S.call Fn.«curve_market::payout_for» (payoutArgs S ws wt tp)
        (S.returns fun _ => iprop(True))

/--
P2: `payout_for(0, winning_total, total_pool)` returns `Ok(0)` (and does not panic).
-/
def payout_for_P2 : Property := fun S =>
  -- For any `winning_total`, `total_pool`,
  ∀ (wt tp : Nat),
    -- PRECONDITIONS
    -- that are `u64` values,
    wt < 2 ^ 64 → tp < 2 ^ 64 →
    iprop(emp) ⊢
      -- a call with `winning_stake = 0` does not unwind, and
      S.call Fn.«curve_market::payout_for» (payoutArgs S 0 wt tp)
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- returns `Ok(0)`.
          ⌊v = okU64 S 0⌋))

/--
P3: `winning_stake > 0` and `winning_total == 0` give `Err(_)` (and no panic).
-/
def payout_for_P3 : Property := fun S =>
  -- Assuming the third-party code that builds the `require!` error behaves as stated
  -- (`CurveError::name`, `to_string`, `Into<u32>`, `Error::from(AnchorError)`),
  curveErrorName_ext S → curveErrorToString_ext S → curveErrorIntoU32_ext S →
  anchorErrorIntoError_ext S →
  -- for any `winning_stake`, `total_pool`,
  ∀ (ws tp : Nat),
    -- PRECONDITIONS
    -- that are `u64` values, with `winning_stake > 0`,
    ws < 2 ^ 64 → tp < 2 ^ 64 → 0 < ws →
    -- and with the program's constant data holding its compiled bytes,
    payout_for_globals S ⊢
      -- a call with `winning_total = 0` does not unwind, and
      S.call Fn.«curve_market::payout_for» (payoutArgs S ws 0 tp)
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- returns `Err(e)` for a valid `anchor_lang::error::Error` `e`.
          ⌊∃ e, v = errOf S e ∧ S.loadable e (errorTy S)⌋))

/--
P4: for `0 < winning_stake <= winning_total`, the call returns
`Ok(floor(winning_stake * total_pool / winning_total))`, which is at most `total_pool`;
it never returns `Err` (and never panics).
-/
def payout_for_P4 : Property := fun S =>
  -- For any `winning_stake`, `winning_total`, `total_pool`,
  ∀ (ws wt tp : Nat),
    -- PRECONDITIONS
    -- that are `u64` values,
    ws < 2 ^ 64 → wt < 2 ^ 64 → tp < 2 ^ 64 →
    -- with `0 < winning_stake <= winning_total`,
    0 < ws → ws ≤ wt →
    iprop(emp) ⊢
      -- the call does not unwind, and
      S.call Fn.«curve_market::payout_for» (payoutArgs S ws wt tp)
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- returns `Ok(winning_stake * total_pool / winning_total)` (floor division),
          ⌊v = okU64 S (ws * tp / wt) ∧
            -- and this payout is at most `total_pool`.
            ws * tp / wt ≤ tp⌋))

/--
P5: for `u64` stakes `s_0, …, s_(k-1)` whose sum `W` is a positive `u64`, and a `u64`
`total_pool`, every call `payout_for(s_i, W, total_pool)` returns `Ok(pay_i)` (never `Err`,
never a panic), and `pay_0 + … + pay_(k-1) <= total_pool`.
-/
def payout_for_P5 : Property := fun S =>
  -- For any list of stakes and any `total_pool`,
  ∀ (stakes : List Nat) (tp : Nat),
    -- PRECONDITIONS
    -- every stake is a `u64` value,
    (∀ s ∈ stakes, s < 2 ^ 64) →
    -- `total_pool` is a `u64` value,
    tp < 2 ^ 64 →
    -- and the stakes' sum `W` is positive and a `u64` value,
    0 < stakes.sum → stakes.sum < 2 ^ 64 →
    -- POSTCONDITIONS
    -- there are payouts, one per stake,
    ∃ pays : List Nat, pays.length = stakes.length ∧
      -- that sum to at most `total_pool`,
      pays.sum ≤ tp ∧
      -- and the call for stake `i` does not unwind and returns `Ok(pays[i])`.
      ∀ (i : Nat) (hi : i < stakes.length) (hp : i < pays.length),
        iprop(emp) ⊢
          S.call Fn.«curve_market::payout_for» (payoutArgs S stakes[i] stakes.sum tp)
            (S.returns fun v => iprop(⌊v = okU64 S pays[i]⌋))

end Spec.CurveMarket
