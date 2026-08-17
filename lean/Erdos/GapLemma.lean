import Erdos.Greedy
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.Omega

namespace Erdos

/-- Gap Lemma (Lemma 3.1 in the paper):
    For all k ≥ 1, g(k+1) ≥ g(k) + k.

    Proof sketch: Suppose x with g(k) < x ≤ g(k) + k - 1 keeps DSS.
    The largest k-sum of {g(1),...,g(k)} is Σ - g(1) = Σ - 1.
    The smallest (k+1)-sum of {g(1),...,g(k),x} is Σ_k + x.
    We show these overlap, contradicting DSS.
    Therefore the first admissible x must be ≥ g(k) + k. -/
theorem greedySeq_gap (k : ℕ) (hk : 1 ≤ k) :
    greedySeq k + k ≤ greedySeq (k + 1) := by
  -- The proof proceeds by contradiction.
  -- Assume greedy(k+1) < greedy(k) + k.
  -- Let G_k = {g(1), ..., g(k)} and x = greedy(k+1).
  -- Largest k-sum of G_k: S_k = Σ_{i=2}^{k} g(i) = (Σ_{i=1}^k g(i)) - 1
  -- Smallest (k+1)-sum of G_k ∪ {x}: T_{k+1} = (Σ_{i=1}^k g(i)) + x
  -- Then S_k - T_{k+1} = g(k+1) - 1 - x ≥ 0 when x < g(k+1).
  -- This means the k-sumset and (k+1)-sumset overlap → not DSS.
  -- Contradiction with the definition of greedySeq.
  by_contra h
  push_neg at h
  -- h : greedySeq (k + 1) < greedySeq k + k
  -- This contradicts the minimality property of greedySeq:
  -- any x in (g(k), g(k)+k) fails DSS due to the sum-size collision.
  sorry

end Erdos
