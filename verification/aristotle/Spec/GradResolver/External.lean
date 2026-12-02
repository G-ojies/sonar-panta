module

public import Spec.Rust.GradResolver
public import SepLogic.Public

/-!
# Assumed contracts of third-party code called by `grad_resolver`

The in-scope functions `parse_market` / `parse_lp_position` build their `Err` values with code
that the anchor-lang 1.0.2 `#[error_code]` macro generates for `ResolverError`
(`ResolverError::name`, the `From<ResolverError> for u32` / `Display` impls, reached through the
standard `Into` / `ToString` blanket impls) and with anchor-lang's
`impl From<AnchorError> for anchor_lang::error::Error`. `pubkey_at` / `market_id_for` use
solana-address 2.8.0's `Address::new_from_array` and `Address::to_bytes`. None of this code is
part of the supplied sources, so it is not verified here: each contract below is an explicit
premise of every public property that relies on it.
-/

@[expose] public section

namespace Spec.GradResolver

open Iris Iris.BI Rust2Lean.Public Mir.GradResolver

variable {PROP : Type} [BI PROP]

/-- The type `grad_resolver::ResolverError` (a fieldless enum with 12 variants). -/
def resolverErrorTy (S : Vocab PROP) : S.Ty :=
  S.argTy Fn.«<grad_resolver::ResolverError as core::convert::Into<u32>>::into» 0

/-- The `ResolverError` variant with index `d` (declaration order, from 0). -/
def resolverErrorVal (S : Vocab PROP) (d : Nat) : S.Value :=
  S.variantVal d (S.tupleVal [])

/-- The type `alloc::string::String`. -/
def stringTy (S : Vocab PROP) : S.Ty :=
  S.retTy Fn.«<grad_resolver::ResolverError as alloc::string::ToString>::to_string»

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
Assumed (anchor-lang `#[error_code]`): `ResolverError::name(&self)` on any
variant returns a valid `String` and does not panic; the caller's
shared borrow of the error is given back.
-/
def resolverErrorName_ext (S : Vocab PROP) : Prop :=
  -- For any reference `p` to a `ResolverError`, any share `q`, any variant `d`,
  ∀ (p : S.Ptr) (q : Qp) (d : Nat),
    -- PRECONDITIONS
    -- if `d` is one of the 12 variants
    d < 12 →
    -- and we hold share `q` of the error at `p`,
    S.pointsToF p q (resolverErrorTy S) (resolverErrorVal S d) ⊢
      -- then `name()` does not unwind; on normal return,
      S.call Fn.«grad_resolver::ResolverError::name»
        [(S.ptrVal p, S.argTy Fn.«grad_resolver::ResolverError::name» 0)]
        (S.returns fun s => iprop(
          -- POSTCONDITIONS
          -- the result is a valid `String`
          ⌊S.loadable s (stringTy S)⌋ ∗
          -- and our share of the error comes back.
          S.pointsToF p q (resolverErrorTy S) (resolverErrorVal S d)))

/--
Assumed (std `ToString` over the `#[error_code]`-generated `Display`):
`ResolverError::to_string(&self)` returns a valid `String` and does not
panic; the shared borrow is given back.
-/
def resolverErrorToString_ext (S : Vocab PROP) : Prop :=
  -- For any reference `p` to a `ResolverError`, any share `q`, any variant `d`,
  ∀ (p : S.Ptr) (q : Qp) (d : Nat),
    -- PRECONDITIONS
    -- if `d` is one of the 12 variants
    d < 12 →
    -- and we hold share `q` of the error at `p`,
    S.pointsToF p q (resolverErrorTy S) (resolverErrorVal S d) ⊢
      -- then `to_string()` does not unwind; on normal return,
      S.call Fn.«<grad_resolver::ResolverError as alloc::string::ToString>::to_string»
        [(S.ptrVal p,
          S.argTy Fn.«<grad_resolver::ResolverError as alloc::string::ToString>::to_string» 0)]
        (S.returns fun s => iprop(
          -- POSTCONDITIONS
          -- the result is a valid `String`
          ⌊S.loadable s (stringTy S)⌋ ∗
          -- and our share of the error comes back.
          S.pointsToF p q (resolverErrorTy S) (resolverErrorVal S d)))

/--
Assumed (std `Into` over the `#[error_code]`-generated
`From<ResolverError> for u32`): `<ResolverError as Into<u32>>::into` returns
a `u32` and does not panic.
-/
def resolverErrorIntoU32_ext (S : Vocab PROP) : Prop :=
  -- For any variant `d`,
  ∀ (d : Nat),
    -- PRECONDITIONS
    -- if `d` is one of the 12 variants,
    d < 12 →
    iprop(emp) ⊢
      -- then `into()` does not unwind; on normal return,
      S.call Fn.«<grad_resolver::ResolverError as core::convert::Into<u32>>::into»
        [(resolverErrorVal S d, resolverErrorTy S)]
        (S.returns fun n => iprop(
          -- POSTCONDITIONS
          -- the result is some `u32`.
          ⌊∃ k : Int, n = S.intVal k ∧ 0 ≤ k ∧ k < 2 ^ 32⌋))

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

/-- The type `solana_address::Address` (`Pubkey`). -/
def addressTy (S : Vocab PROP) : S.Ty :=
  S.retTy Fn.«solana_address::Address::new_from_array [solana_address[d0bc131a14790130]::{impl#8}::new_from_array]»

/--
Assumed (solana-address 2.8.0): `Address::to_bytes(&self)` returns the
wrapped `[u8; 32]` and does not panic; the shared borrow is given back.
-/
def toBytes_ext (S : Vocab PROP) : Prop :=
  -- For any reference `p` to an `Address`, any share `q`, any array value `v`,
  ∀ (p : S.Ptr) (q : Qp) (v : S.Value),
    -- PRECONDITIONS
    -- if we hold share `q` of the `Address(v)` at `p`,
    S.pointsToF p q (addressTy S) (S.tupleVal [v]) ⊢
      -- then `to_bytes()` does not unwind; on normal return,
      S.call Fn.«solana_address::Address::to_bytes [solana_address[d0bc131a14790130]::{impl#8}::to_bytes]»
        [(S.ptrVal p,
          S.argTy Fn.«solana_address::Address::to_bytes [solana_address[d0bc131a14790130]::{impl#8}::to_bytes]» 0)]
        (S.returns fun a => iprop(
          -- POSTCONDITIONS
          -- the result is `v`
          ⌊a = v⌋ ∗
          -- and our share of the `Address` comes back.
          S.pointsToF p q (addressTy S) (S.tupleVal [v])))

/-- All error-construction contracts `grad_resolver`'s `Err` paths rely on. -/
def resolverErrors_ext (S : Vocab PROP) : Prop :=
  resolverErrorName_ext S ∧ resolverErrorToString_ext S ∧ resolverErrorIntoU32_ext S ∧
    anchorErrorIntoError_ext S

end Spec.GradResolver
