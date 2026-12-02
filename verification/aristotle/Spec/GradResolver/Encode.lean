module

public import Spec.Rust.GradResolver
public import Spec.GradResolver.VecExt
public import Spec.Model
public import SepLogic.Public

/-!
# M5: `grad_resolver::pm::encode_initialize_market`

```rust
pub fn encode_initialize_market(
    market_id: u64, end_ts: i64, name: &str, initial_price_bps: u16,
) -> Vec<u8>
```

For a `name` of at most 64 bytes, the call never panics, and returns a vector
of `8 + 8 + 8 + 4 + name.len() + 2` bytes holding the Borsh encoding
`INITIALIZE_MARKET_DISCRIMINATOR ++ market_id.to_le_bytes() ++
end_ts.to_le_bytes() ++ (name.len() as u32).to_le_bytes() ++ name.as_bytes() ++
initial_price_bps.to_le_bytes()`, i.e. `Spec.encodeInitializeMarketModel` of
the arguments.

The function builds its result with the standard library's `<[u8]>::to_vec` and
`Vec::<u8>::extend_from_slice`, whose behaviour is the assumed contract
`vecOps_ext` (see `Spec.GradResolver.VecExt`); the property is conditional on it.
-/

@[expose] public section

namespace Spec.GradResolver

open Iris Iris.BI Rust2Lean.Public Mir.GradResolver

/-- The bytes of the constant `INITIALIZE_MARKET_DISCRIMINATOR`, as `u8` values. -/
def initializeMarketDiscriminatorBytes : List UInt8 :=
  Spec.INITIALIZE_MARKET_DISCRIMINATOR.map UInt8.ofNat

/--
M5: `encode_initialize_market(market_id, end_ts, name, initial_price_bps)`
never panics for `name.len() <= 64`, and returns an owned `Vec<u8>` holding
exactly `encodeInitializeMarketModel market_id end_ts name initial_price_bps`,
of length `8 + 8 + 8 + 4 + name.len() + 2`. Assumes the standard library's
`Vec<u8>` contracts `vecOps_ext`.
-/
def encode_initialize_market_M5 : Property := fun S =>
  -- Assuming the contracts of `<[u8]>::to_vec` and `Vec::<u8>::extend_from_slice`,
  vecOps_ext S →
  -- for any `market_id: u64`, `end_ts: i64`, any `name: &str` pointing to the
  -- bytes `bs` at `p` (shared with share `q`), and any `initial_price_bps: u16`,
  ∀ (market_id : Nat) (end_ts : Int) (p : S.Ptr) (q : Qp) (bs : List UInt8)
    (initial_price_bps : Nat),
    -- PRECONDITIONS
    -- the arguments are values of their Rust types,
    market_id < 2 ^ 64 →
    -2 ^ 63 ≤ end_ts ∧ end_ts < 2 ^ 63 →
    initial_price_bps < 2 ^ 16 →
    -- `name.len() <= 64`,
    bs.length ≤ 64 →
    iprop(
      -- the program's constant `INITIALIZE_MARKET_DISCRIMINATOR` holds its bytes,
      S.global Global.«const [8 bytes] cedddecbb355f1c0» 1
        initializeMarketDiscriminatorBytes ∗
      -- and we hold share `q` of the bytes of `name`;
      bytesAt S p q bs) ⊢
      -- then the call does not panic (no unwinding); on normal return with `v`,
      S.call Fn.«grad_resolver::pm::encode_initialize_market»
        [(S.intVal market_id, S.argTy Fn.«grad_resolver::pm::encode_initialize_market» 0),
         (S.intVal end_ts, S.argTy Fn.«grad_resolver::pm::encode_initialize_market» 1),
         (S.slicePtrVal p bs.length,
          S.argTy Fn.«grad_resolver::pm::encode_initialize_market» 2),
         (S.intVal initial_price_bps,
          S.argTy Fn.«grad_resolver::pm::encode_initialize_market» 3)]
        (S.returns fun v => iprop(
          -- POSTCONDITIONS
          -- there are a capacity `cap` and bytes `out` such that
          ∃ (cap : Nat) (out : List UInt8),
            -- `out` is the Borsh encoding of the arguments,
            ⌊out.map UInt8.toNat =
              Spec.encodeInitializeMarketModel market_id end_ts (bs.map UInt8.toNat)
                initial_price_bps⌋ ∗
            -- of length `8 + 8 + 8 + 4 + name.len() + 2`,
            ⌊out.length = 8 + 8 + 8 + 4 + bs.length + 2⌋ ∗
            -- `v` is an owned `Vec<u8>` of capacity `cap` holding exactly `out`,
            ownsVecU8 S v cap out ∗
            -- and our share of the bytes of `name` comes back.
            bytesAt S p q bs))

end Spec.GradResolver
