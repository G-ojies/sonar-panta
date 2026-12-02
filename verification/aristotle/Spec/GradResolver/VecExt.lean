module

public import Spec.Rust.GradResolver
public import SepLogic.Public

/-!
# Assumed contracts of the standard library's `Vec<u8>` operations

`grad_resolver::pm::encode_initialize_market` builds its result with
`<[u8]>::to_vec` and `Vec::<u8>::extend_from_slice` from the Rust standard
library (`alloc`). That code is not part of the supplied sources, so it is not
verified here: each contract below is an explicit premise of every public
property that relies on it. The contracts follow the standard library's
implementation for `u8` elements and the global allocator:

* `to_vec` allocates a vector with capacity exactly `s.len()` and copies the
  bytes of `s` into it;
* `extend_from_slice` appends the bytes of `s`, growing the buffer, when it is
  too small, to `max(2 * capacity, len + s.len(), 8)` bytes, which never
  panics when that new capacity fits in `isize::MAX`.

An allocation failure calls `handle_alloc_error`, which aborts the process: a
non-returning outcome, which these contracts (partial correctness) allow.
-/

@[expose] public section

namespace Spec.GradResolver

open Iris Iris.BI Rust2Lean.Public Mir.GradResolver

variable {PROP : Type} [BI PROP]

/-- `isize::MAX = 2^63 - 1`, the largest size in bytes of any Rust object. -/
def isizeMax : Nat := 2 ^ 63 - 1

/-- The type `alloc::vec::Vec<u8>`. -/
def vecU8Ty (S : Vocab PROP) : S.Ty :=
  S.retTy Fn.«alloc::slice::<impl [u8]>::to_vec»

/--
A share `q` of the bytes `bs`, stored one after the other starting at `p`
(a `[u8]` of length `bs.length`, as a `&[u8]` or `&str` points to).
-/
def bytesAt (S : Vocab PROP) (p : S.Ptr) (q : Qp) (bs : List UInt8) : PROP :=
  S.pointsToF p q (S.arrayTy (S.intTy false 1) bs.length)
    (S.tupleVal (bs.map fun b => S.intVal b.toNat))

/--
The value of a `Vec<u8>` whose buffer starts at `ptr`, with capacity `cap`
and length `len`: the struct
`Vec { buf: RawVec { inner: RawVecInner { ptr: Unique { pointer: NonNull {
pointer: ptr }, _marker }, cap: Cap(cap), alloc: Global }, _marker }, len }`,
fields in declaration order.
-/
def vecU8Val (S : Vocab PROP) (ptr : S.Ptr) (cap len : Nat) : S.Value :=
  S.tupleVal [
    S.tupleVal [
      S.tupleVal [
        S.tupleVal [S.tupleVal [S.ptrVal ptr], S.unitVal],
        S.tupleVal [S.intVal cap],
        S.unitVal],
      S.unitVal],
    S.intVal len]

/--
`v` is a `Vec<u8>` of capacity `cap` holding exactly the bytes `bs`, and we
own everything it owns: its initialised elements, its spare capacity and the
right to free its buffer.
-/
def ownsVecU8 (S : Vocab PROP) (v : S.Value) (cap : Nat) (bs : List UInt8) :
    PROP :=
  iprop(
    -- There is a buffer pointer `ptr` such that
    ∃ ptr : S.Ptr,
      -- `v` is the vector with buffer `ptr`, capacity `cap` and
      -- length `bs.length`,
      ⌊v = vecU8Val S ptr cap bs.length⌋ ∗
      -- `v` is a valid `Vec<u8>` value,
      ⌊S.loadable v (vecU8Ty S)⌋ ∗
      -- the length is at most the capacity, which fits in `isize::MAX`;
      ⌊bs.length ≤ cap ∧ cap ≤ isizeMax⌋ ∗
      -- we own the elements `bs` at the start of the buffer,
      bytesAt S ptr 1 bs ∗
      -- the spare capacity after them, whatever it holds,
      S.pointsToAny (S.offset ptr bs.length)
        (S.arrayTy (S.intTy false 1) (cap - bs.length)) ∗
      -- and the right to free the `cap`-byte buffer.
      S.globalAlloc ptr cap 1)

/--
Assumed (Rust standard library): `<[u8]>::to_vec(s)` returns a new
`Vec<u8>` of capacity `s.len()` holding exactly the bytes of `s`, and does
not panic; the shared borrow of `s` is given back.
-/
def toVec_ext (S : Vocab PROP) : Prop :=
  -- For any slice `s` of the bytes `bs` at `p`, any share `q`,
  ∀ (p : S.Ptr) (q : Qp) (bs : List UInt8),
    -- PRECONDITIONS
    -- if `s` fits in `isize::MAX` bytes
    bs.length ≤ isizeMax →
    -- and we hold share `q` of its bytes,
    bytesAt S p q bs ⊢
      -- then `s.to_vec()` does not unwind; on normal return,
      S.call Fn.«alloc::slice::<impl [u8]>::to_vec»
        [(S.slicePtrVal p bs.length,
          S.argTy Fn.«alloc::slice::<impl [u8]>::to_vec» 0)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- the result is an owned vector of capacity `bs.length`
          -- holding exactly `bs`
          ownsVecU8 S v bs.length bs ∗
          -- and our share of the bytes of `s` comes back.
          bytesAt S p q bs))

/--
Assumed (Rust standard library): `Vec::<u8>::extend_from_slice(&mut v, s)`
appends exactly the bytes of `s` to `v`, and does not panic when the grown
capacity `max(2 * capacity, len + s.len(), 8)` fits in `isize::MAX`. The new
capacity is at least the new length and at most that grown capacity; the
shared borrow of `s` is given back.
-/
def extendFromSlice_ext (S : Vocab PROP) : Prop :=
  -- For any reference `r` to a vector `v` of capacity `cap` holding `bs`,
  -- and any slice `s` of the bytes `xs` at `p`, any share `q`,
  ∀ (r : S.Ptr) (v : S.Value) (cap : Nat) (bs : List UInt8)
    (p : S.Ptr) (q : Qp) (xs : List UInt8),
    -- PRECONDITIONS
    -- if twice the capacity fits in `isize::MAX`,
    2 * cap ≤ isizeMax →
    -- and so does the new length,
    bs.length + xs.length ≤ isizeMax →
    iprop(
      -- and we own the vector `v` stored at `r`,
      S.pointsTo r (vecU8Ty S) v ∗
      -- with everything it owns,
      ownsVecU8 S v cap bs ∗
      -- and hold share `q` of the bytes of `s`,
      bytesAt S p q xs) ⊢
      -- then `v.extend_from_slice(s)` does not unwind; on normal return,
      S.call Fn.«alloc::vec::Vec::<u8>::extend_from_slice»
        [(S.ptrVal r, S.argTy Fn.«alloc::vec::Vec::<u8>::extend_from_slice» 0),
         (S.slicePtrVal p xs.length,
          S.argTy Fn.«alloc::vec::Vec::<u8>::extend_from_slice» 1)]
        (S.returns fun u => iprop(
          -- POSTCONDITIONS
          -- the result is `()`,
          ⌊u = S.unitVal⌋ ∗
          -- and there are a new vector value `v'` and capacity `cap'`
          ∃ (v' : S.Value) (cap' : Nat),
            -- with the new length at most `cap'`, and `cap'` at most the
            -- grown capacity,
            ⌊bs.length + xs.length ≤ cap' ∧
              cap' ≤ max (2 * cap) (max (bs.length + xs.length) 8)⌋ ∗
            -- such that `r` now stores `v'`,
            S.pointsTo r (vecU8Ty S) v' ∗
            -- which owns a buffer holding exactly `bs ++ xs`,
            ownsVecU8 S v' cap' (bs ++ xs) ∗
            -- and our share of the bytes of `s` comes back.
            bytesAt S p q xs))

/-- Both `Vec<u8>` contracts `encode_initialize_market` relies on. -/
def vecOps_ext (S : Vocab PROP) : Prop :=
  toVec_ext S ∧ extendFromSlice_ext S

end Spec.GradResolver
