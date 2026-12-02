module

public import Spec.Rust.GradResolver
public import SepLogic.Public

/-!
# Assumed contracts of Rust standard-library slice operations used by `grad_resolver::pm`

`pubkey_at`, `parse_market` and `parse_lp_position` take subslices with
`<[u8] as Index<Range<usize>>>::index` (`&data[a..b]`) and
`<[u8] as Index<RangeTo<usize>>>::index` (`&data[..b]`), and copy bytes with
`<[u8]>::copy_from_slice`. These are standard-library functions whose bodies
(including their panic and formatting paths) are not part of the supplied
sources, so they are not verified here. Each contract below only describes the
in-bounds / equal-length case — the only case the verified callers use — and
says nothing about out-of-bounds or length-mismatch calls. Each is an explicit
premise of every public property that relies on it.

Byte runs: `data : List UInt8` stored at `p` is one cell of type
`[u8; data.length]` holding the byte values (`bytesVal`).
-/

@[expose] public section

namespace Spec.GradResolver

open Iris Iris.BI Rust2Lean.Public Mir.GradResolver

variable {PROP : Type} [BI PROP]

/-- The type `[u8; n]`: a run of `n` bytes. -/
def bytesTy (S : Vocab PROP) (n : Nat) : S.Ty := S.arrayTy (S.intTy false 1) n

/-- The value of a run of bytes `data` (an array of `u8` values). -/
def bytesVal (S : Vocab PROP) (data : List UInt8) : S.Value :=
  S.tupleVal (data.map fun b => S.intVal (b.toNat : Int))

/-- The `Index<Range<usize>> for [u8]` function handle. -/
abbrev indexRangeFn : RustFn :=
  Fn.«core::slice::index::<impl core::ops::index::Index<core::ops::range::Range<usize>> for [u8]>::index»

/-- The `Index<RangeTo<usize>> for [u8]` function handle. -/
abbrev indexRangeToFn : RustFn :=
  Fn.«core::slice::index::<impl core::ops::index::Index<core::ops::range::RangeTo<usize>> for [u8]>::index»

/-- The `<[u8]>::copy_from_slice` function handle. -/
abbrev copyFromSliceFn : RustFn := Fn.«core::slice::<impl [u8]>::copy_from_slice»

/--
Assumed (Rust std): `&data[a..b]` with `a ≤ b ≤ data.len()` returns a
reference to the subslice `data[a..b]` and does not panic. The caller's share
of `data` is lent to the result and comes back once the result is given up.
-/
def indexRange_ext (S : Vocab PROP) : Prop :=
  -- For any slice `data` at `p`, any share `q`, any bounds `a`, `b`,
  ∀ (p : S.Ptr) (q : Qp) (data : List UInt8) (a b : Nat),
    -- PRECONDITIONS
    -- if the range is in bounds, `a ≤ b ≤ data.len()`,
    a ≤ b → b ≤ data.length →
    -- and we hold share `q` of the bytes of `data`,
    S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ⊢
      -- then `index(&data, a..b)` does not unwind; on normal return,
      S.call indexRangeFn
        [(S.slicePtrVal p data.length, S.argTy indexRangeFn 0),
         (S.tupleVal [S.intVal a, S.intVal b], S.argTy indexRangeFn 1)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- there is a pointer `r` such that
          ∃ r : S.Ptr,
            -- the result is the slice reference `r` of length `b - a`,
            ⌊v = S.slicePtrVal r (b - a)⌋ ∗
            -- we hold share `q` of the subslice `data[a..b]` at `r`,
            S.pointsToF r q (bytesTy S (b - a))
              (bytesVal S ((data.drop a).take (b - a))) ∗
            -- and giving that share up returns our share of `data`.
            (S.pointsToF r q (bytesTy S (b - a))
                (bytesVal S ((data.drop a).take (b - a))) -∗
              S.upd (S.pointsToF p q (bytesTy S data.length) (bytesVal S data)))))

/--
Assumed (Rust std): `&data[..b]` with `b ≤ data.len()` returns a reference to
the prefix `data[..b]` and does not panic. The caller's share of `data` is lent
to the result and comes back once the result is given up.
-/
def indexRangeTo_ext (S : Vocab PROP) : Prop :=
  -- For any slice `data` at `p`, any share `q`, any bound `b`,
  ∀ (p : S.Ptr) (q : Qp) (data : List UInt8) (b : Nat),
    -- PRECONDITIONS
    -- if the bound is in bounds, `b ≤ data.len()`,
    b ≤ data.length →
    -- and we hold share `q` of the bytes of `data`,
    S.pointsToF p q (bytesTy S data.length) (bytesVal S data) ⊢
      -- then `index(&data, ..b)` does not unwind; on normal return,
      S.call indexRangeToFn
        [(S.slicePtrVal p data.length, S.argTy indexRangeToFn 0),
         (S.tupleVal [S.intVal b], S.argTy indexRangeToFn 1)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- there is a pointer `r` such that
          ∃ r : S.Ptr,
            -- the result is the slice reference `r` of length `b`,
            ⌊v = S.slicePtrVal r b⌋ ∗
            -- we hold share `q` of the prefix `data[..b]` at `r`,
            S.pointsToF r q (bytesTy S b) (bytesVal S (data.take b)) ∗
            -- and giving that share up returns our share of `data`.
            (S.pointsToF r q (bytesTy S b) (bytesVal S (data.take b)) -∗
              S.upd (S.pointsToF p q (bytesTy S data.length) (bytesVal S data)))))

/--
Assumed (Rust std): `dst.copy_from_slice(src)` with `dst.len() == src.len()`
overwrites `dst` with the bytes of `src`, returns `()` and does not panic; the
shared borrow of `src` is given back.
-/
def copyFromSlice_ext (S : Vocab PROP) : Prop :=
  -- For any destination bytes `dst` at `d`, any source bytes `src` at `s`,
  -- any share `q`,
  ∀ (d : S.Ptr) (dst : List UInt8) (s : S.Ptr) (q : Qp) (src : List UInt8),
    -- PRECONDITIONS
    -- if the lengths are equal,
    dst.length = src.length →
    -- we own the destination bytes
    S.pointsTo d (bytesTy S dst.length) (bytesVal S dst) ∗
    -- and hold share `q` of the source bytes,
    S.pointsToF s q (bytesTy S src.length) (bytesVal S src) ⊢
      -- then `copy_from_slice(dst, src)` does not unwind; on normal return,
      S.call copyFromSliceFn
        [(S.slicePtrVal d dst.length, S.argTy copyFromSliceFn 0),
         (S.slicePtrVal s src.length, S.argTy copyFromSliceFn 1)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- the result is `()`,
          ⌊v = S.unitVal⌋ ∗
          -- the destination now holds the source bytes,
          S.pointsTo d (bytesTy S src.length) (bytesVal S src) ∗
          -- and our share of the source comes back.
          S.pointsToF s q (bytesTy S src.length) (bytesVal S src)))

/-- All standard-library slice contracts `pubkey_at` relies on. -/
def pubkeyAtStd_ext (S : Vocab PROP) : Prop :=
  indexRange_ext S ∧ copyFromSlice_ext S

end Spec.GradResolver
