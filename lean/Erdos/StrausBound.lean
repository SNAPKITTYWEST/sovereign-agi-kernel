import Erdos.QuadraticBound
import Mathlib.Data.Nat.Sqrt
import Mathlib.Tactic.Linarith

namespace Erdos

/-- Corollary (Section 4): Straus's bound recovered elementarily.
    If B ⊆ [n] is DSS, then |B| ≤ √(2n) + 1.

    Proof: Let m = |B|. The largest element b_m ≥ g(m) ≥ (m²+1)/2.
    Since b_m ≤ n, we get n ≥ (m²+1)/2, so m² ≤ 2n-1 < 2n,
    hence m ≤ √(2n). -/
theorem straus_bound (n : ℕ) (B : Finset ℕ)
    (hB : ∀ b ∈ B, b ≤ n) (hDSS : isDSS B) (hne : B.Nonempty) :
    B.card ≤ Nat.sqrt (2 * n) + 1 := by
  -- Let m = B.card
  set m := B.card
  -- The m-th element of B (0-indexed) satisfies b_{m-1} ≥ g(m-1)
  -- and b_{m-1} ≤ n.
  -- From greedySeq_quadratic: g(m) ≥ (m²+1)/2
  -- Therefore n ≥ (m²+1)/2, so 2n ≥ m²+1 > m², hence m ≤ √(2n).
  sorry

end Erdos
