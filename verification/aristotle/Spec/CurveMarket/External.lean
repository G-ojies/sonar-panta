module

public import Spec.Rust.CurveMarket
public import SepLogic.Public

/-!
# Assumed contracts of third-party code called by `curve_market`

The in-scope functions of `curve_market` build their `Err` values with code that the
anchor-lang 1.0.2 `#[error_code]` macro generates for `CurveError` (`CurveError::name`, the
`From<CurveError> for u32` / `Display` / `From<CurveError> for anchor_lang::error::Error`
impls, reached through the standard `Into` / `ToString` blanket impls) and with anchor-lang's
`impl From<AnchorError> for anchor_lang::error::Error`. `parse_pool` / `parse_config` build
`Pubkey`s with solana-address 2.8.0's `Address::new_from_array`. None of this code is part of
the supplied sources, so it is not verified here: each contract below is an explicit premise
of every public property that relies on it.
-/

@[expose] public section

namespace Spec.CurveMarket

open Iris Iris.BI Rust2Lean.Public Mir.CurveMarket

variable {PROP : Type} [BI PROP]

/-- The type `curve_market::error::CurveError` (a fieldless enum with 23 variants). -/
def curveErrorTy (S : Vocab PROP) : S.Ty :=
  S.argTy Fn.«<curve_market::error::CurveError as core::convert::Into<u32>>::into» 0

/-- The `CurveError` variant with index `d` (declaration order, from 0). -/
def curveErrorVal (S : Vocab PROP) (d : Nat) : S.Value :=
  S.variantVal d (S.tupleVal [])

/-- The type `alloc::string::String`. -/
def stringTy (S : Vocab PROP) : S.Ty :=
  S.retTy Fn.«<curve_market::error::CurveError as alloc::string::ToString>::to_string»

/-- The type `anchor_lang::error::AnchorError`. -/
def anchorErrorTy (S : Vocab PROP) : S.Ty :=
  S.argTy
    Fn.«<anchor_lang::error::Error as core::convert::From<anchor_lang::error::AnchorError>>::from» 0

/-- The type `anchor_lang::error::Error`. -/
def errorTy (S : Vocab PROP) : S.Ty :=
  S.retTy
    Fn.«<anchor_lang::error::Error as core::convert::From<anchor_lang::error::AnchorError>>::from»

/-- The type `[u8; 32]`. -/
def bytes32Ty (S : Vocab PROP) : S.Ty :=
  S.argTy Fn.«solana_address::Address::new_from_array [solana_address[d0bc131a14790130]::{impl#8}::new_from_array]» 0

/--
Assumed (anchor-lang `#[error_code]`): `CurveError::name(&self)` on any
variant returns a valid `String` and does not panic; the caller's
shared borrow of the error is given back.
-/
def curveErrorName_ext (S : Vocab PROP) : Prop :=
  -- For any reference `p` to a `CurveError`, any share `q`, any variant `d`,
  ∀ (p : S.Ptr) (q : Qp) (d : Nat),
    -- PRECONDITIONS
    -- if `d` is one of the 23 variants
    d < 23 →
    -- and we hold share `q` of the error at `p`,
    S.pointsToF p q (curveErrorTy S) (curveErrorVal S d) ⊢
      -- then `name()` does not unwind; on normal return,
      S.call Fn.«curve_market::error::CurveError::name»
        [(S.ptrVal p, S.argTy Fn.«curve_market::error::CurveError::name» 0)]
        (S.returns fun s => iprop(
          -- POSTCONDITIONS
          -- the result is a valid `String`
          ⌊S.loadable s (stringTy S)⌋ ∗
          -- and our share of the error comes back.
          S.pointsToF p q (curveErrorTy S) (curveErrorVal S d)))

/--
Assumed (std `ToString` over the `#[error_code]`-generated `Display`):
`CurveError::to_string(&self)` returns a valid `String` and does not
panic; the shared borrow is given back.
-/
def curveErrorToString_ext (S : Vocab PROP) : Prop :=
  -- For any reference `p` to a `CurveError`, any share `q`, any variant `d`,
  ∀ (p : S.Ptr) (q : Qp) (d : Nat),
    -- PRECONDITIONS
    -- if `d` is one of the 23 variants
    d < 23 →
    -- and we hold share `q` of the error at `p`,
    S.pointsToF p q (curveErrorTy S) (curveErrorVal S d) ⊢
      -- then `to_string()` does not unwind; on normal return,
      S.call Fn.«<curve_market::error::CurveError as alloc::string::ToString>::to_string»
        [(S.ptrVal p,
          S.argTy Fn.«<curve_market::error::CurveError as alloc::string::ToString>::to_string» 0)]
        (S.returns fun s => iprop(
          -- POSTCONDITIONS
          -- the result is a valid `String`
          ⌊S.loadable s (stringTy S)⌋ ∗
          -- and our share of the error comes back.
          S.pointsToF p q (curveErrorTy S) (curveErrorVal S d)))

/--
Assumed (std `Into` over the `#[error_code]`-generated
`From<CurveError> for u32`): `<CurveError as Into<u32>>::into` returns
a `u32` and does not panic.
-/
def curveErrorIntoU32_ext (S : Vocab PROP) : Prop :=
  -- For any variant `d`,
  ∀ (d : Nat),
    -- PRECONDITIONS
    -- if `d` is one of the 23 variants,
    d < 23 →
    iprop(emp) ⊢
      -- then `into()` does not unwind; on normal return,
      S.call Fn.«<curve_market::error::CurveError as core::convert::Into<u32>>::into»
        [(curveErrorVal S d, curveErrorTy S)]
        (S.returns fun n => iprop(
          -- POSTCONDITIONS
          -- the result is some `u32`.
          ⌊∃ k : Int, n = S.intVal k ∧ 0 ≤ k ∧ k < 2 ^ 32⌋))

/--
Assumed (std `Into` over the `#[error_code]`-generated
`From<CurveError> for anchor_lang::error::Error`):
`<CurveError as Into<Error>>::into` returns a valid, caller-owned `Error`
and does not panic.
-/
def curveErrorIntoError_ext (S : Vocab PROP) : Prop :=
  -- For any variant `d`,
  ∀ (d : Nat),
    -- PRECONDITIONS
    -- if `d` is one of the 23 variants,
    d < 23 →
    iprop(emp) ⊢
      -- then `into()` does not unwind; on normal return,
      S.call Fn.«<curve_market::error::CurveError as core::convert::Into<anchor_lang::error::Error>>::into»
        [(curveErrorVal S d, curveErrorTy S)]
        (S.returns fun e => iprop(
          -- POSTCONDITIONS
          -- there is an ownership predicate `Own` (of the
          -- freshly boxed error) such that
          ∃ Own : S.Value → PROP,
            -- the result is a valid `anchor_lang::error::Error`,
            ⌊S.loadable e (errorTy S)⌋ ∗
            -- retagging it (moving it on) preserves `Own`,
            ⌊S.retaggable (errorTy S) Own iprop(emp)⌋ ∗
            -- and we own it (its box) through `Own`.
            Own e))

/--
Assumed (anchor-lang 1.0.2): `impl From<AnchorError> for Error`
(`Error::AnchorError(Box::new(e))`) returns a valid, caller-owned `Error`
(the new box) for any valid `AnchorError` and does not panic.
-/
def anchorErrorIntoError_ext (S : Vocab PROP) : Prop :=
  -- For any value `v`,
  ∀ (v : S.Value),
    -- PRECONDITIONS
    -- if `v` is a valid `AnchorError`,
    S.loadable v (anchorErrorTy S) →
    iprop(emp) ⊢
      -- then `Error::from(v)` does not unwind; on normal return,
      S.call
        Fn.«<anchor_lang::error::Error as core::convert::From<anchor_lang::error::AnchorError>>::from»
        [(v, anchorErrorTy S)]
        (S.returns fun e => iprop(
          -- POSTCONDITIONS
          -- there is an ownership predicate `Own` (of the
          -- freshly boxed error) such that
          ∃ Own : S.Value → PROP,
            -- the result is a valid `anchor_lang::error::Error`,
            ⌊S.loadable e (errorTy S)⌋ ∗
            -- retagging it (moving it on) preserves `Own`,
            ⌊S.retaggable (errorTy S) Own iprop(emp)⌋ ∗
            -- and we own it (its box) through `Own`.
            Own e))

/--
Assumed (solana-address 2.8.0): `Address::new_from_array(a)` returns
`Address(a)` and does not panic.
-/
def newFromArray_ext (S : Vocab PROP) : Prop :=
  -- For any value `v`,
  ∀ (v : S.Value),
    -- PRECONDITIONS
    -- if `v` is a valid `[u8; 32]`,
    S.loadable v (bytes32Ty S) →
    iprop(emp) ⊢
      -- then `new_from_array(v)` does not unwind; on normal return,
      S.call Fn.«solana_address::Address::new_from_array [solana_address[d0bc131a14790130]::{impl#8}::new_from_array]»
        [(v, bytes32Ty S)]
        (S.returns fun a => iprop(
          -- POSTCONDITIONS
          -- the result is the `Address` wrapping `v`.
          ⌊a = S.tupleVal [v]⌋))

/-- All error-construction contracts `curve_market`'s `Err` paths rely on. -/
def curveErrors_ext (S : Vocab PROP) : Prop :=
  curveErrorName_ext S ∧ curveErrorToString_ext S ∧ curveErrorIntoU32_ext S ∧
    curveErrorIntoError_ext S ∧ anchorErrorIntoError_ext S

end Spec.CurveMarket
