import Erdos.DSS
import Mathlib.Data.Nat.Basic
import Mathlib.Order.WellFounded

namespace Erdos

/-- The greedy DSS sequence. g(0) = 1. g(k+1) is the smallest x > g(k)
    such that {g(0), ..., g(k), x} is DSS. -/
noncomputable def greedySeq : ℕ → ℕ
  | 0 => 1
  | (k + 1) => Nat.find (greedySeq_succ_exists k)
where
  greedySeq_succ_exists (k : ℕ) :
      ∃ x, x > greedySeq k ∧
        isDSS (Finset.cons x (Finset.range (k + 1) |>.image greedySeq)
          (by sorry)) := by
    sorry

/-- The greedy sequence is strictly increasing. -/
theorem greedySeq_strictMono : StrictMono greedySeq := by
  intro a b hab
  induction hab with
  | refl => exact Nat.lt.base _
  | step h ih => exact Nat.lt_trans ih (by sorry)

/-- Minimality: any DSS set has k-th element ≥ g(k). -/
theorem greedy_minimal (B : Finset ℕ) (hDSS : isDSS B) (k : ℕ)
    (hk : k < B.card) :
    greedySeq k ≤ (B.sort (· ≤ ·)).get ⟨k, by rwa [Finset.length_sort]⟩ := by
  sorry

end Erdos
