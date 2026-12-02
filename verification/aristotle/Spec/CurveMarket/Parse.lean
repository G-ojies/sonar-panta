module

public import Spec.Rust.CurveMarket
public import Spec.CurveMarket.External
public import Spec.Model
public import SepLogic.Public

/-!
# Public contracts of `curve_market::dbc::parse_pool` and `parse_config`

`parse_pool(data: &[u8]) -> Result<PoolView>` and
`parse_config(data: &[u8]) -> Result<ConfigView>` read a few fields of a DBC pool / config
account at fixed byte offsets.  The properties below state, for every byte slice `data`
(holding the bytes `bytes`):

* **B1** -- neither function panics (the call never unwinds) and the caller's shared borrow of
  the bytes comes back;
* **B2** -- `parse_pool(data)` is `Ok` exactly when `data.len() >= 424` and `data[0..8]` is
  `VIRTUAL_POOL_DISCRIMINATOR` or `TRANSFER_HOOK_POOL_DISCRIMINATOR`; then the `PoolView`'s kind
  matches the discriminator and its fields are the ones of `Spec.poolFields`
  (`config = data[72..104]`, `quote_reserve` = LE `u64` at 240, `is_migrated = data[305]`,
  `migration_progress = data[308]`, `finish_curve_timestamp` = LE `u64` at 344);
* **B3** -- `parse_config(data)` is `Ok` exactly when the discriminator is
  `POOL_CONFIG_DISCRIMINATOR` and `data.len() >= 1048`, or
  `CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR` and `data.len() >= 1128`; then the `ConfigView`'s kind
  matches the discriminator, `quote_mint = data[8..40]` and `migration_quote_threshold` is the
  LE `u64` at 264.

Every property is conditional on the third-party contracts of `Spec.CurveMarket.External` it
lists (anchor-lang error construction, solana-address `Pubkey::new_from_array`), on the
read-only constants the functions read (the promoted discriminator / `CurveError` constants and
the source file name used in `err!` locations), and on the slice being smaller than `2^56` bytes.
-/

@[expose] public section

namespace Spec.CurveMarket

open Iris Iris.BI Rust2Lean.Public Mir.CurveMarket

variable {PROP : Type} [BI PROP]

/-! ## Representations -/

/-- The bytes `bytes` as the value of a `[u8; bytes.len()]`: one `u8` per byte, in order. -/
def byteArrayVal (S : Vocab PROP) (bytes : List UInt8) : S.Value :=
  S.tupleVal (bytes.map fun b => S.intVal b.toNat)

/-- A share `q` of the bytes `bytes` that a `&[u8]` with data pointer `data` refers to:
the `bytes.len()` consecutive `u8`s starting at `data`. -/
def sliceBytes (S : Vocab PROP) (data : S.Ptr) (q : Qp) (bytes : List UInt8) : PROP :=
  S.pointsToF data q (S.arrayTy (S.intTy false 1) bytes.length) (byteArrayVal S bytes)

/-- A `curve_market::dbc::PoolKind` value: `Virtual` is variant 0, `TransferHook` variant 1
(no fields). -/
def poolKindVal (S : Vocab PROP) : PoolKind → S.Value
  | .virtual => S.variantVal 0 (S.tupleVal [])
  | .transferHook => S.variantVal 1 (S.tupleVal [])

/-- A `Pubkey` (`solana_address::Address([u8; 32])`) holding the bytes `b`. -/
def pubkeyVal (S : Vocab PROP) (b : List Nat) : S.Value :=
  S.tupleVal [S.tupleVal (b.map fun x : Nat => S.intVal (x : Int))]

/-- The `curve_market::dbc::PoolView` value with the fields of `m`, in declaration order
(`kind`, `config`, `quote_reserve`, `is_migrated`, `migration_progress`,
`finish_curve_timestamp`). -/
def poolViewVal (S : Vocab PROP) (m : PoolModel) : S.Value :=
  S.tupleVal [poolKindVal S m.kind, pubkeyVal S m.config, S.intVal m.quote_reserve,
    S.intVal m.is_migrated, S.intVal m.migration_progress, S.intVal m.finish_curve_timestamp]

/-- The `curve_market::dbc::ConfigView` value with the fields of `m`, in declaration order
(`kind`, `quote_mint`, `migration_quote_threshold`). -/
def configViewVal (S : Vocab PROP) (m : ConfigModel) : S.Value :=
  S.tupleVal [poolKindVal S m.kind, pubkeyVal S m.quote_mint, S.intVal m.migration_quote_threshold]

/-- `Ok(v) : Result<T, anchor_lang::error::Error>` (variant 0). -/
def okVal (S : Vocab PROP) (v : S.Value) : S.Value := S.variantVal 0 (S.tupleVal [v])

/-- `Err(e) : Result<T, anchor_lang::error::Error>` (variant 1). -/
def errVal (S : Vocab PROP) (e : S.Value) : S.Value := S.variantVal 1 (S.tupleVal [e])

/-- `r` is some `Err(e)` holding a valid `anchor_lang::error::Error` `e`. -/
def IsErr (S : Vocab PROP) (r : S.Value) : Prop :=
  ∃ e, r = errVal S e ∧ S.loadable e (errorTy S)

/-! ## Read-only constants -/

/-- The UTF-8 bytes of `"programs/curve_market/src/dbc.rs"`, the file name `err!` /
`require!` record in an error's source location. -/
def dbcFileName : List UInt8 :=
  [112, 114, 111, 103, 114, 97, 109, 115, 47, 99, 117, 114, 118, 101, 95, 109, 97, 114, 107,
    101, 116, 47, 115, 114, 99, 47, 100, 98, 99, 46, 114, 115]

/-- The read-only constants `parse_pool` reads, each persistently holding its bytes:
the promoted copies of `VIRTUAL_POOL_DISCRIMINATOR` and `TRANSFER_HOOK_POOL_DISCRIMINATOR`
(8 bytes, alignment 1), of `CurveError::PoolDiscriminator` and `CurveError::PoolLayout`
(variants 1 and 2 as little-endian `u32`, alignment 4), and the file name `dbcFileName`. -/
def parsePoolConstants (S : Vocab PROP) : PROP :=
  iprop(
    S.global Global.«const [8 bytes] 373318e9e1748acd» 1
      (VIRTUAL_POOL_DISCRIMINATOR.map Nat.toUInt8) ∗
    S.global Global.«const [8 bytes] ff96679222aa9bfa» 1
      (TRANSFER_HOOK_POOL_DISCRIMINATOR.map Nat.toUInt8) ∗
    S.global Global.«const [4 bytes] fda90979969654de» 4 [1, 0, 0, 0] ∗
    S.global Global.«const [4 bytes] 3c39c15917e8015b» 4 [2, 0, 0, 0] ∗
    S.global Global.«"programs/curve_market/src/dbc.rs"» 1 dbcFileName)

/-- The read-only constants `parse_config` reads, each persistently holding its bytes:
the promoted copies of `POOL_CONFIG_DISCRIMINATOR` and `CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR`
(8 bytes, alignment 1), of `CurveError::ConfigDiscriminator` and `CurveError::ConfigLayout`
(variants 4 and 5 as little-endian `u32`, alignment 4), and the file name `dbcFileName`. -/
def parseConfigConstants (S : Vocab PROP) : PROP :=
  iprop(
    S.global Global.«const [8 bytes] 3ded10b66035facb» 1
      (POOL_CONFIG_DISCRIMINATOR.map Nat.toUInt8) ∗
    S.global Global.«const [8 bytes] b209b43918753cd1» 1
      (CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR.map Nat.toUInt8) ∗
    S.global Global.«const [4 bytes] 9c4adc1b2cf11039» 4 [4, 0, 0, 0] ∗
    S.global Global.«const [4 bytes] e85f1b504f470972» 4 [5, 0, 0, 0] ∗
    S.global Global.«"programs/curve_market/src/dbc.rs"» 1 dbcFileName)

/-! ## The results B2 and B3 prescribe -/

/-- B2: `r` is the `Result<PoolView>` that `parse_pool` must return for the bytes `data`. -/
def poolResult (S : Vocab PROP) (data : List Nat) (r : S.Value) : Prop :=
  -- with at least 424 bytes and `VIRTUAL_POOL_DISCRIMINATOR` first, `r` is
  -- `Ok` of the `Virtual` view of `poolFields`;
  (POOL_LEN ≤ data.length ∧ data.take 8 = VIRTUAL_POOL_DISCRIMINATOR →
    r = okVal S (poolViewVal S (poolFields PoolKind.virtual data))) ∧
  -- with at least 424 bytes and `TRANSFER_HOOK_POOL_DISCRIMINATOR` first,
  -- `r` is `Ok` of the `TransferHook` view of `poolFields`;
  (POOL_LEN ≤ data.length ∧ data.take 8 = TRANSFER_HOOK_POOL_DISCRIMINATOR →
    r = okVal S (poolViewVal S (poolFields PoolKind.transferHook data))) ∧
  -- otherwise `r` is an `Err` holding a valid error.
  (¬ (POOL_LEN ≤ data.length ∧ (data.take 8 = VIRTUAL_POOL_DISCRIMINATOR ∨
      data.take 8 = TRANSFER_HOOK_POOL_DISCRIMINATOR)) →
    IsErr S r)

/-- B3: `r` is the `Result<ConfigView>` that `parse_config` must return for the bytes `data`. -/
def configResult (S : Vocab PROP) (data : List Nat) (r : S.Value) : Prop :=
  -- with `POOL_CONFIG_DISCRIMINATOR` first and at least 1048 bytes, `r` is
  -- `Ok` of the `Virtual` view with `quote_mint = data[8..40]` and the
  -- LE `u64` at 264 as `migration_quote_threshold`;
  (data.take 8 = POOL_CONFIG_DISCRIMINATOR ∧ POOL_CONFIG_LEN ≤ data.length →
    r = okVal S (configViewVal S
      { kind := PoolKind.virtual, quote_mint := slice data 8 32,
        migration_quote_threshold := leNat (slice data 264 8) })) ∧
  -- with `CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR` first and at least
  -- 1128 bytes, `r` is `Ok` of the `TransferHook` view with the same
  -- fields;
  (data.take 8 = CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR ∧
      CONFIG_WITH_TRANSFER_HOOK_LEN ≤ data.length →
    r = okVal S (configViewVal S
      { kind := PoolKind.transferHook, quote_mint := slice data 8 32,
        migration_quote_threshold := leNat (slice data 264 8) })) ∧
  -- otherwise `r` is an `Err` holding a valid error.
  (¬ ((data.take 8 = POOL_CONFIG_DISCRIMINATOR ∧ POOL_CONFIG_LEN ≤ data.length) ∨
      (data.take 8 = CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR ∧
        CONFIG_WITH_TRANSFER_HOOK_LEN ≤ data.length)) →
    IsErr S r)

/-! ## Properties -/

/--
B1 for `parse_pool`: for any byte slice, `parse_pool(data)` does not panic
(it never unwinds) and gives back the shared borrow of the bytes.
-/
def parse_pool_B1 : Property := fun S =>
  -- Assuming the third-party contracts of anchor-lang's error
  -- construction and solana-address's `Pubkey::new_from_array`:
  curveErrorName_ext S → curveErrorToString_ext S → curveErrorIntoU32_ext S →
  anchorErrorIntoError_ext S → newFromArray_ext S →
  -- for any slice data pointer `data`, share `q` and bytes `bytes`,
  ∀ (data : S.Ptr) (q : Qp) (bytes : List UInt8),
    -- PRECONDITIONS
    -- if the slice is smaller than 2^56 bytes,
    bytes.length < 2 ^ 56 →
    -- the read-only constants hold their bytes,
    parsePoolConstants S ∗
    -- and we hold share `q` of the bytes,
    sliceBytes S data q bytes ⊢
      -- then `parse_pool(data)` does not unwind; on normal return,
      S.call Fn.«curve_market::dbc::parse_pool»
        [(S.slicePtrVal data bytes.length, S.argTy Fn.«curve_market::dbc::parse_pool» 0)]
        (S.returns fun _ =>
          -- POSTCONDITIONS
          -- our share of the bytes comes back.
          sliceBytes S data q bytes)

/--
B1 for `parse_config`: for any byte slice, `parse_config(data)` does not panic
(it never unwinds) and gives back the shared borrow of the bytes.
-/
def parse_config_B1 : Property := fun S =>
  -- Assuming the third-party contracts of anchor-lang's error
  -- construction and solana-address's `Pubkey::new_from_array`:
  curveErrorName_ext S → curveErrorToString_ext S → curveErrorIntoU32_ext S →
  anchorErrorIntoError_ext S → newFromArray_ext S →
  -- for any slice data pointer `data`, share `q` and bytes `bytes`,
  ∀ (data : S.Ptr) (q : Qp) (bytes : List UInt8),
    -- PRECONDITIONS
    -- if the slice is smaller than 2^56 bytes,
    bytes.length < 2 ^ 56 →
    -- the read-only constants hold their bytes,
    parseConfigConstants S ∗
    -- and we hold share `q` of the bytes,
    sliceBytes S data q bytes ⊢
      -- then `parse_config(data)` does not unwind; on normal return,
      S.call Fn.«curve_market::dbc::parse_config»
        [(S.slicePtrVal data bytes.length, S.argTy Fn.«curve_market::dbc::parse_config» 0)]
        (S.returns fun _ =>
          -- POSTCONDITIONS
          -- our share of the bytes comes back.
          sliceBytes S data q bytes)

/--
B2: `parse_pool(data)` returns `Ok` exactly when `data.len() >= 424` and
`data[0..8]` is `VIRTUAL_POOL_DISCRIMINATOR` or
`TRANSFER_HOOK_POOL_DISCRIMINATOR`; on `Ok` the kind matches the
discriminator and the fields are `poolFields` (`config = data[72..104]`,
`quote_reserve` = LE `u64` at 240, `is_migrated = data[305]`,
`migration_progress = data[308]`, `finish_curve_timestamp` = LE `u64` at
344). It never unwinds and gives back the borrow.
-/
def parse_pool_B2 : Property := fun S =>
  -- Assuming the third-party contracts of anchor-lang's error
  -- construction and solana-address's `Pubkey::new_from_array`:
  curveErrorName_ext S → curveErrorToString_ext S → curveErrorIntoU32_ext S →
  anchorErrorIntoError_ext S → newFromArray_ext S →
  -- for any slice data pointer `data`, share `q` and bytes `bytes`,
  ∀ (data : S.Ptr) (q : Qp) (bytes : List UInt8),
    -- PRECONDITIONS
    -- if the slice is smaller than 2^56 bytes,
    bytes.length < 2 ^ 56 →
    -- the read-only constants hold their bytes,
    parsePoolConstants S ∗
    -- and we hold share `q` of the bytes,
    sliceBytes S data q bytes ⊢
      -- then `parse_pool(data)` does not unwind; on normal return
      -- with result `r`,
      S.call Fn.«curve_market::dbc::parse_pool»
        [(S.slicePtrVal data bytes.length, S.argTy Fn.«curve_market::dbc::parse_pool» 0)]
        (S.returns fun r => iprop(
          -- POSTCONDITIONS
          -- `r` is the result B2 prescribes for the bytes,
          ⌊poolResult S (bytes.map UInt8.toNat) r⌋ ∗
          -- and our share of the bytes comes back.
          sliceBytes S data q bytes))

/--
B3: `parse_config(data)` returns `Ok` exactly when the discriminator is
`POOL_CONFIG_DISCRIMINATOR` with `data.len() >= 1048` or
`CONFIG_WITH_TRANSFER_HOOK_DISCRIMINATOR` with `data.len() >= 1128`; on
`Ok` the kind matches the discriminator, `quote_mint = data[8..40]` and
`migration_quote_threshold` is the LE `u64` at 264. It never unwinds and
gives back the borrow.
-/
def parse_config_B3 : Property := fun S =>
  -- Assuming the third-party contracts of anchor-lang's error
  -- construction and solana-address's `Pubkey::new_from_array`:
  curveErrorName_ext S → curveErrorToString_ext S → curveErrorIntoU32_ext S →
  anchorErrorIntoError_ext S → newFromArray_ext S →
  -- for any slice data pointer `data`, share `q` and bytes `bytes`,
  ∀ (data : S.Ptr) (q : Qp) (bytes : List UInt8),
    -- PRECONDITIONS
    -- if the slice is smaller than 2^56 bytes,
    bytes.length < 2 ^ 56 →
    -- the read-only constants hold their bytes,
    parseConfigConstants S ∗
    -- and we hold share `q` of the bytes,
    sliceBytes S data q bytes ⊢
      -- then `parse_config(data)` does not unwind; on normal return
      -- with result `r`,
      S.call Fn.«curve_market::dbc::parse_config»
        [(S.slicePtrVal data bytes.length, S.argTy Fn.«curve_market::dbc::parse_config» 0)]
        (S.returns fun r => iprop(
          -- POSTCONDITIONS
          -- `r` is the result B3 prescribes for the bytes,
          ⌊configResult S (bytes.map UInt8.toNat) r⌋ ∗
          -- and our share of the bytes comes back.
          sliceBytes S data q bytes))

end Spec.CurveMarket
