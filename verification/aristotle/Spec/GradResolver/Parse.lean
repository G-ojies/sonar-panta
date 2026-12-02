module

public import Spec.Rust.GradResolver
public import Spec.GradResolver.External
public import Spec.GradResolver.StdExt
public import Spec.Model
public import SepLogic.Public

/-!
# Public contracts of `grad_resolver::pm::parse_market`,
# `grad_resolver::pm::parse_lp_position` and `grad_resolver::market_id_for`

* M1: `parse_market` and `parse_lp_position` never panic, for any byte slice.
* M2: `parse_market(data)` is `Ok` iff `data.len() >= 176` and
  `data[..8] == MARKET_DISCRIMINATOR`; on `Ok` its fields are read from the
  offsets of `pm::market_offsets` (`parseMarketModel`).
* M3: `parse_lp_position(data)` is `Ok` iff `data.len() >= 88` and
  `data[..8] == LP_POSITION_DISCRIMINATOR`; on `Ok` its fields are read from
  the offsets of `pm::lp_offsets` (`parseLpModel`).
* M4: `market_id_for(k)` is the little-endian `u64` of the first 8 bytes of
  `k`, and never panics.

The contracts are conditional on the third-party contracts of
`Spec.GradResolver.External` and `Spec.GradResolver.StdExt`. The byte slice
`data` is any list of bytes of length below `2^56` (every Rust object fits
the x86-64 address space). The read-only constants the functions read are
named by their compiled globals (`S.global`): these always hold the
listed bytes in a running program.
-/

@[expose] public section

namespace Spec.GradResolver

open Iris Iris.BI Rust2Lean.Public Mir.GradResolver

variable {PROP : Type} [BI PROP]

/-! ## Values -/

/-- An array of byte values given as natural numbers (`[u8; n]`). -/
def natBytesVal (S : Vocab PROP) (bs : List Nat) : S.Value :=
  S.tupleVal (bs.map fun b => S.intVal (b : Int))

/-- A `Pubkey` (`solana_address::Address([u8; 32])`) with the bytes `k`. -/
def pubkeyVal (S : Vocab PROP) (k : List Nat) : S.Value :=
  S.tupleVal [natBytesVal S k]

/-- `Ok(MarketView { authority, market_id, collateral_mint, yes_mint, no_mint,
vault })` for the model view `m` (fields in declaration order). -/
def okMarketVal (S : Vocab PROP) (m : MarketModel) : S.Value :=
  S.variantVal 0 (S.tupleVal [S.tupleVal [pubkeyVal S m.authority, S.intVal m.market_id,
    pubkeyVal S m.collateral_mint, pubkeyVal S m.yes_mint, pubkeyVal S m.no_mint,
    pubkeyVal S m.vault]])

/-- `Ok(LpView { owner, market, shares })` for the model view `l`. -/
def okLpVal (S : Vocab PROP) (l : LpModel) : S.Value :=
  S.variantVal 0 (S.tupleVal [S.tupleVal [pubkeyVal S l.owner, pubkeyVal S l.market,
    S.intVal l.shares]])

/-- `v` is `Err(e)` for a valid `anchor_lang::error::Error` `e`. -/
def isErrVal (S : Vocab PROP) (v : S.Value) : PROP :=
  iprop(∃ e : S.Value, ⌊v = S.variantVal 1 (S.tupleVal [e])⌋ ∗ ⌊S.loadable e (errorTy S)⌋)

/-! ## Constants -/

/-- The bytes of the string `"programs/grad_resolver/src/pm.rs"`, the source
location `require!` records in its error. -/
def PM_RS_PATH : List UInt8 :=
  [112, 114, 111, 103, 114, 97, 109, 115, 47, 103, 114, 97, 100, 95, 114, 101, 115, 111, 108,
    118, 101, 114, 47, 115, 114, 99, 47, 112, 109, 46, 114, 115]

/-- The read-only constants that the `require!` error path of
`parse_market` / `parse_lp_position` reads: the `ResolverError::NotPmAmmAccount`
value (discriminant 8, a `u32`) and the source path string. -/
def errConsts (S : Vocab PROP) : PROP :=
  iprop(
    -- `ResolverError::NotPmAmmAccount`, stored as the `u32` 8,
    S.global Global.«const [4 bytes] 8700edf1e5a1c4cd» 4 [8, 0, 0, 0] ∗
    -- and the path `"programs/grad_resolver/src/pm.rs"`.
    S.global Global.«"programs/grad_resolver/src/pm.rs"» 1 PM_RS_PATH)

/-- The constant `pm::MARKET_DISCRIMINATOR`. -/
def marketDisc (S : Vocab PROP) : PROP :=
  S.global Global.«const [8 bytes] e590114aac1eea9a» 1 [219, 190, 213, 55, 0, 227, 198, 154]

/-- The constant `pm::LP_POSITION_DISCRIMINATOR`. -/
def lpDisc (S : Vocab PROP) : PROP :=
  S.global Global.«const [8 bytes] 4f8e4a4406341fd5» 1 [105, 241, 37, 200, 224, 2, 252, 90]

/-- All third-party contracts `parse_market` / `parse_lp_position` rely on. -/
def parseExt (S : Vocab PROP) : Prop :=
  resolverErrors_ext S ∧ indexRangeTo_ext S ∧ indexRange_ext S ∧ copyFromSlice_ext S ∧
    newFromArray_ext S

/-! ## M2, M3: results -/

/--
M2. For any byte slice `data`, `parse_market(data)` does not panic. It
returns `Ok` exactly when `data.len() >= 176` and
`data[..8] == MARKET_DISCRIMINATOR`, with the fields read at the offsets of
`pm::market_offsets` (`parseMarketModel`), and `Err` otherwise.
-/
def parse_market_M2 : Property := fun S =>
  -- Given the third-party contracts,
  parseExt S →
  -- for any slice `data` at `p` and any share `q`,
  ∀ (p : S.Ptr) (q : Qp) (data : List UInt8),
    -- PRECONDITIONS
    -- if `data` fits the address space,
    data.length < 2 ^ 56 →
    -- the discriminator and error constants hold their values,
    marketDisc S ∗ errConsts S ∗
    -- and we hold share `q` of the bytes of `data`,
    S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ⊢
      -- then `parse_market(data)` does not unwind; on normal return,
      S.call Fn.«grad_resolver::pm::parse_market»
        [(S.slicePtrVal p data.length, S.argTy Fn.«grad_resolver::pm::parse_market» 0)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- our share of `data` comes back,
          S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ∗
          -- and the result is
          match parseMarketModel (data.map (·.toNat)) with
          -- `Ok` of the model view when the checks pass,
          | some m => ⌊v = okMarketVal S m⌋
          -- and `Err` of a valid error otherwise.
          | none => isErrVal S v))

/--
M3. For any byte slice `data`, `parse_lp_position(data)` does not panic. It
returns `Ok` exactly when `data.len() >= 88` and
`data[..8] == LP_POSITION_DISCRIMINATOR`, with `owner = data[8..40]`,
`market = data[40..72]` and `shares` the little-endian `u128` at 72
(`parseLpModel`), and `Err` otherwise.
-/
def parse_lp_position_M3 : Property := fun S =>
  -- Given the third-party contracts,
  parseExt S →
  -- for any slice `data` at `p` and any share `q`,
  ∀ (p : S.Ptr) (q : Qp) (data : List UInt8),
    -- PRECONDITIONS
    -- if `data` fits the address space,
    data.length < 2 ^ 56 →
    -- the discriminator and error constants hold their values,
    lpDisc S ∗ errConsts S ∗
    -- and we hold share `q` of the bytes of `data`,
    S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ⊢
      -- then `parse_lp_position(data)` does not unwind; on normal return,
      S.call Fn.«grad_resolver::pm::parse_lp_position»
        [(S.slicePtrVal p data.length, S.argTy Fn.«grad_resolver::pm::parse_lp_position» 0)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- our share of `data` comes back,
          S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ∗
          -- and the result is
          match parseLpModel (data.map (·.toNat)) with
          -- `Ok` of the model view when the checks pass,
          | some l => ⌊v = okLpVal S l⌋
          -- and `Err` of a valid error otherwise.
          | none => isErrVal S v))

/-! ## M1: no panics -/

/--
M1. For any byte slice `data`, neither `parse_market(data)` nor
`parse_lp_position(data)` panics.
-/
def pm_parse_M1 : Property := fun S =>
  -- Given the third-party contracts,
  parseExt S →
  -- for any slice `data` at `p` and any share `q`,
  ∀ (p : S.Ptr) (q : Qp) (data : List UInt8),
    -- PRECONDITIONS
    -- if `data` fits the address space,
    data.length < 2 ^ 56 →
    -- (a) with the market discriminator and error constants and a share
    -- of `data`,
    (marketDisc S ∗ errConsts S ∗
      S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ⊢
      -- `parse_market(data)` does not unwind (on return, anything).
      S.call Fn.«grad_resolver::pm::parse_market»
        [(S.slicePtrVal p data.length, S.argTy Fn.«grad_resolver::pm::parse_market» 0)]
        (S.returns fun _ => iprop(True))) ∧
    -- (b) with the LP discriminator and error constants and a share of
    -- `data`,
    (lpDisc S ∗ errConsts S ∗
      S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ⊢
      -- `parse_lp_position(data)` does not unwind (on return, anything).
      S.call Fn.«grad_resolver::pm::parse_lp_position»
        [(S.slicePtrVal p data.length, S.argTy Fn.«grad_resolver::pm::parse_lp_position» 0)]
        (S.returns fun _ => iprop(True)))

/-! ## M4: `market_id_for` -/

/--
M4. For any `Pubkey` `binding` with bytes `k`, `market_id_for(&binding)` does
not panic and returns the little-endian `u64` of `k[0..8]`
(`marketIdModel`); the shared borrow is given back.
-/
def market_id_for_M4 : Property := fun S =>
  -- Given the contract of `Address::to_bytes`,
  toBytes_ext S →
  -- for any `Pubkey` at `p` with bytes `k`, any share `q`,
  ∀ (p : S.Ptr) (q : Qp) (k : List UInt8),
    -- PRECONDITIONS
    -- if `k` has the 32 bytes of a `Pubkey`,
    k.length = 32 →
    -- and we hold share `q` of the `Pubkey(k)` at `p`,
    S.pointsToF p q (addressTy S) (S.tupleVal [bytesVal S k]) ⊢
      -- then `market_id_for(&binding)` does not unwind; on normal return,
      S.call Fn.«grad_resolver::market_id_for»
        [(S.ptrVal p, S.argTy Fn.«grad_resolver::market_id_for» 0)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- the result is the little-endian `u64` of `k[0..8]`,
          ⌊v = S.intVal (marketIdModel (k.map (·.toNat)))⌋ ∗
          -- and our share of the `Pubkey` comes back.
          S.pointsToF p q (addressTy S) (S.tupleVal [bytesVal S k])))

end Spec.GradResolver
