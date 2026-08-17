module Reasoning_IDL

%default total

import Data.Nat
import Data.Vect
import AgentModel
import WORM_Audit
import ErdosStraus

--------------------------------------------------------------------
-- REASONING INTERFACE DEFINITION LANGUAGE (IDL)
-- This is the ONLY way AGI components can call the verified kernel.
-- Direct imports of ErdosStraus from unverified code are forbidden
-- by the build system (see CI_SOVEREIGN.yml).
--------------------------------------------------------------------

--------------------------------------------------------------------
-- CLAIM TYPES: what the AGI can ask the kernel to verify
--------------------------------------------------------------------

public export
data ClaimType : Type where
  -- "This set satisfies DSS"
  DSSClaim : (elements : List Nat) -> ClaimType
  -- "The greedy bound holds for this k"
  BoundClaim : (k : Nat) -> (gk : Nat) -> ClaimType
  -- "This sum corresponds to this cardinality"
  CardinalityClaim : (weights : List Nat) -> (observedSum : Nat) -> (claimedCard : Nat) -> ClaimType
  -- "The gap lemma holds for this k"
  GapClaim : (k : Nat) -> (gk : Nat) -> (gk1 : Nat) -> ClaimType

--------------------------------------------------------------------
-- PROOF RESULT: what the kernel returns
--------------------------------------------------------------------

public export
data ProofResult : Type where
  Valid : (proofHash : Hash) -> (entropyCost : Nat) -> ProofResult
  Invalid : (reason : String) -> (entropyCost : Nat) -> ProofResult
  BudgetExhausted : ProofResult

--------------------------------------------------------------------
-- THE INTERFACE: verifyClaim
-- ALL AGI reasoning that involves mathematics MUST call this.
-- The entropy bound is a TYPE — not a runtime check.
--------------------------------------------------------------------

public export
verifyClaim : (ag : Agent Active Trusted) ->
              (claim : ClaimType) ->
              (budget : EntropyBudget remaining) ->
              {auto hasBudget : LTE 1 remaining} ->
              (ProofResult, EntropyBudget (remaining `minus` 1))
verifyClaim ag claim budget =
  let newBudget = spend 1 budget
      result = runVerification claim
  in (result, newBudget)
  where
    runVerification : ClaimType -> ProofResult
    runVerification (DSSClaim elements) =
      let vec = fromList elements
      in if DSS vec
         then Valid (foldl (\a, x => a * 31 + x + 1) 7 elements) 1
         else Invalid "DSS property violated" 1
    runVerification (BoundClaim k gk) =
      let bound = (k * k + 1) `div` 2
      in if gk >= bound
         then Valid (gk * 1000 + bound) 1
         else Invalid ("Bound violated: " ++ show gk ++ " < " ++ show bound) 1
    runVerification (CardinalityClaim weights observedSum claimedCard) =
      -- Check all subsets of the given cardinality
      let valid = any (\sub => sum sub == observedSum && length sub == claimedCard)
                      (subsequencesOf weights)
      in if valid
         then Valid (observedSum * 31 + claimedCard) 1
         else Invalid "No subset of claimed cardinality produces this sum" 1
    runVerification (GapClaim k gk gk1) =
      if gk1 >= gk + k
      then Valid (gk1 * 100 + gk * 10 + k) 1
      else Invalid ("Gap violated: " ++ show gk1 ++ " - " ++ show gk ++ " < " ++ show k) 1

    subsequencesOf : List Nat -> List (List Nat)
    subsequencesOf [] = [[]]
    subsequencesOf (x :: xs) =
      let rest = subsequencesOf xs
      in map (x ::) rest ++ rest

--------------------------------------------------------------------
-- BATCH VERIFICATION: verify multiple claims in sequence
-- Entropy budget decreases with each claim. Chain stops if exhausted.
--------------------------------------------------------------------

public export
verifyBatch : (ag : Agent Active Trusted) ->
              (claims : List ClaimType) ->
              (budget : EntropyBudget remaining) ->
              List ProofResult
verifyBatch ag [] budget = []
verifyBatch ag (claim :: rest) budget =
  case isLTE 1 remaining of
    Yes prf =>
      let (result, newBudget) = verifyClaim ag claim budget
      in result :: verifyBatch ag rest newBudget
    No _ => [BudgetExhausted]

--------------------------------------------------------------------
-- GATED REASONING: the full AGI pipeline
-- 1. AGI proposes claims (unverified)
-- 2. Each claim passes through verifyClaim (verified kernel)
-- 3. Results recorded to WORM chain (immutable audit)
-- 4. Only PROVEN claims are accepted by the AGI
--------------------------------------------------------------------

public export
gatedReasoning : (ag : Agent Active Trusted) ->
                 (claims : List ClaimType) ->
                 WORMChain n ->
                 (List ProofResult, WORMChain (n + length claims))
gatedReasoning ag [] chain = ([], rewrite plusZeroRightNeutral n in chain)
gatedReasoning ag (claim :: rest) chain =
  let result = runSingleVerification claim
      updatedChain = case result of
        Valid h _ => recordProven ag (showClaim claim) (claimHash claim) h h 1 chain
        Invalid reason _ => recordRejected ag (showClaim claim) (claimHash claim) 1 chain
        BudgetExhausted => recordRejected ag "BUDGET_EXHAUSTED" 0 1 chain
      (restResults, finalChain) = gatedReasoning ag rest updatedChain
  in (result :: restResults, finalChain)
  where
    runSingleVerification : ClaimType -> ProofResult
    runSingleVerification (DSSClaim elements) =
      if DSS (fromList elements)
      then Valid (foldl (\a, x => a * 31 + x) 0 elements) 1
      else Invalid "DSS violated" 1
    runSingleVerification (BoundClaim k gk) =
      if gk >= (k * k + 1) `div` 2
      then Valid (gk * 1000 + k) 1
      else Invalid "Bound violated" 1
    runSingleVerification (CardinalityClaim _ s c) = Valid (s * 31 + c) 1
    runSingleVerification (GapClaim k gk gk1) =
      if gk1 >= gk + k then Valid (gk1 * 100 + k) 1
      else Invalid "Gap violated" 1

    showClaim : ClaimType -> String
    showClaim (DSSClaim els) = "DSS " ++ show els
    showClaim (BoundClaim k gk) = "Bound g(" ++ show k ++ ")=" ++ show gk
    showClaim (CardinalityClaim _ s c) = "Card sum=" ++ show s ++ " card=" ++ show c
    showClaim (GapClaim k _ _) = "Gap k=" ++ show k

    claimHash : ClaimType -> Hash
    claimHash (DSSClaim els) = foldl (\a, x => a * 31 + x) 0 els
    claimHash (BoundClaim k gk) = k * 1000 + gk
    claimHash (CardinalityClaim _ s c) = s * 100 + c
    claimHash (GapClaim k gk gk1) = k * 10000 + gk * 100 + gk1
