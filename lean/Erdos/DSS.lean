import Mathlib.Data.Finset.Basic
import Mathlib.Data.Finset.Card
import Mathlib.Data.Finset.Sum
import Mathlib.Data.Nat.Basic

namespace Erdos

/-- A finite set B ⊆ ℕ has the Distinct-Sum-Sizes (DSS) property if
    whenever two subsets of B have equal sum, they have equal cardinality. -/
def isDSS (B : Finset ℕ) : Prop :=
  ∀ (X Y : Finset ℕ),
    X ⊆ B → Y ⊆ B →
    X.sum id = Y.sum id →
    X.card = Y.card

/-- The r-sumset: all sums of exactly r distinct elements from B. -/
def rSumset (B : Finset ℕ) (r : ℕ) : Finset ℕ :=
  (B.powersetCard r).image (Finset.sum · id)

/-- Equivalent characterization: B is DSS iff distinct-cardinality sumsets
    are disjoint. -/
theorem isDSS_iff_disjoint (B : Finset ℕ) :
    isDSS B ↔ ∀ r s : ℕ, r ≠ s →
      Disjoint (rSumset B r) (rSumset B s) := by
  constructor
  · intro h r s hrs
    rw [Finset.disjoint_iff_ne]
    intro a ha b hb hab
    simp [rSumset] at ha hb
    obtain ⟨X, hXB, hXr, hXsum⟩ := ha
    obtain ⟨Y, hYB, hYs, hYsum⟩ := hb
    have heq := h X Y (Finset.powersetCard_subset_powerset _ hXB)
      (Finset.powersetCard_subset_powerset _ hYB)
      (by rw [← hXsum, ← hYsum, hab])
    rw [← hXr, ← hYs] at heq
    exact hrs heq
  · intro h X Y hX hY hsum
    by_contra hne
    have hXmem : X.sum id ∈ rSumset B X.card := by
      simp [rSumset]
      exact ⟨X, Finset.mem_powersetCard.mpr ⟨hX, rfl⟩, rfl⟩
    have hYmem : Y.sum id ∈ rSumset B Y.card := by
      simp [rSumset]
      exact ⟨Y, Finset.mem_powersetCard.mpr ⟨hY, rfl⟩, rfl⟩
    have hdisj := h X.card Y.card hne
    rw [Finset.disjoint_iff_ne] at hdisj
    exact hdisj (X.sum id) hXmem (Y.sum id) hYmem hsum

end Erdos
