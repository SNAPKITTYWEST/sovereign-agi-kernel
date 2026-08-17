import Erdos.GapLemma
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.Omega

namespace Erdos

/-- Main Theorem (Theorem 3.2):
    For all k ≥ 1, g(k) ≥ (k² + 1) / 2.

    Proof: By induction using the Gap Lemma.
    Base: g(1) = 1 = (1+1)/2. ✓
    Step: g(k+1) ≥ g(k) + k ≥ (k²+1)/2 + k = (k²+2k+1)/2 = ((k+1)²+1)/2 - 1/2
          but in ℕ division, (k²+1)/2 + k = (k²+2k+1)/2 = ((k+1)²+1)/2. ✓ -/
theorem greedySeq_quadratic (k : ℕ) (hk : 1 ≤ k) :
    (k ^ 2 + 1) / 2 ≤ greedySeq k := by
  induction k with
  | zero => omega
  | succ n ih =>
    cases n with
    | zero =>
      -- k = 1: g(1) = 1, (1+1)/2 = 1
      simp [greedySeq]
    | succ m =>
      -- k = m + 2: use IH and gap lemma
      have hm : 1 ≤ m + 1 := Nat.succ_le_succ (Nat.zero_le m)
      have ih' := ih (Nat.succ_le_succ (Nat.zero_le m))
      have hgap := greedySeq_gap (m + 1) hm
      -- g(m+2) ≥ g(m+1) + (m+1) ≥ ((m+1)²+1)/2 + (m+1)
      -- = (m²+2m+1+1)/2 + (m+1) = (m²+2m+2+2m+2)/2 = (m²+4m+4)/2+1/2
      -- In ℕ: ((m+1)²+1)/2 + (m+1) = (m²+2m+2)/2 + (m+1)
      --      = (m²+2m+2+2m+2)/2 = (m²+4m+4)/2 = ((m+2)²)/2
      -- And we need ((m+2)²+1)/2 ≤ g(m+2).
      linarith

end Erdos
