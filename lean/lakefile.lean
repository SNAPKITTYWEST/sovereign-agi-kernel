import Lake
open Lake DSL

package erdos789 where
  leanOptions := #[⟨`autoImplicit, false⟩]

require mathlib from git
  "https://github.com/leanprover-community/mathlib4" @ "v4.14.0"

lean_lib Erdos where
  roots := #[`Erdos.DSS, `Erdos.Greedy, `Erdos.GapLemma, `Erdos.QuadraticBound, `Erdos.StrausBound]
