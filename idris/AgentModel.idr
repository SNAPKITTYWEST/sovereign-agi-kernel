module AgentModel

%default total

import Data.Nat
import Data.Vect
import Data.List

--------------------------------------------------------------------
-- REFINEMENT TYPES: entropy <= 0.20 as COMPILE-TIME constraint
-- These are NOT runtime checks. The Idris 2 compiler rejects any
-- program that constructs an Agent violating these bounds.
--------------------------------------------------------------------

-- Fixed-point entropy ceiling: 20 = 0.20 * 100
public export
MaxEntropy : Nat
MaxEntropy = 20

-- Type-level entropy bound — this IS the constraint, not a check
public export
EntropyBound : (n : Nat) -> Type
EntropyBound n = LTE n MaxEntropy

-- Trusted status: only True or False, no Maybe
public export
data TrustStatus = Trusted | Untrusted

-- Active status
public export
data ActiveStatus = Active | Inactive

--------------------------------------------------------------------
-- CORE AGENT MODEL
-- Invariant: Active => Trusted (enforced by the constructor)
-- An Active agent MUST carry proof of trust. There is no way to
-- construct an Active+Untrusted agent — the type system forbids it.
--------------------------------------------------------------------

public export
data Agent : ActiveStatus -> TrustStatus -> Type where
  -- Active agent: MUST be Trusted (no other constructor exists)
  MkActiveAgent : (agentId : Nat) ->
                  (entropy : Nat) ->
                  {auto bound : EntropyBound entropy} ->
                  (role : String) ->
                  Agent Active Trusted

  -- Inactive agent: can be either trusted or untrusted
  MkInactiveAgent : (agentId : Nat) ->
                    (entropy : Nat) ->
                    {auto bound : EntropyBound entropy} ->
                    (role : String) ->
                    (trust : TrustStatus) ->
                    Agent Inactive trust

--------------------------------------------------------------------
-- PROOF: Active implies Trusted
-- This is not a theorem we need to prove — it's IMPOSSIBLE to violate
-- by construction. But we state it for documentation:
--------------------------------------------------------------------

public export
activeImpliesTrusted : Agent Active ts -> ts = Trusted
activeImpliesTrusted (MkActiveAgent _ _ _) = Refl

-- Attempting to create an Active+Untrusted agent:
-- badAgent : Agent Active Untrusted
-- badAgent = ???  -- NO CONSTRUCTOR EXISTS. Compiler rejects.

--------------------------------------------------------------------
-- AGENT LIFECYCLE: state transitions with proof
--------------------------------------------------------------------

-- Activate an agent: requires proof of trust AND entropy bound
public export
activate : Agent Inactive Trusted -> Agent Active Trusted
activate (MkInactiveAgent id ent role Trusted) = MkActiveAgent id ent role

-- Deactivate: always allowed (relaxes constraints)
public export
deactivate : Agent Active Trusted -> Agent Inactive Trusted
deactivate (MkActiveAgent id ent role) = MkInactiveAgent id ent role Trusted

-- Revoke trust: must deactivate first (can't be Active+Untrusted)
public export
revokeTrust : Agent Inactive Trusted -> Agent Inactive Untrusted
revokeTrust (MkInactiveAgent id ent role Trusted) = MkInactiveAgent id ent role Untrusted

--------------------------------------------------------------------
-- ENTROPY ACCOUNTING: type-level budget tracking
--------------------------------------------------------------------

-- Remaining entropy after spending some
public export
data EntropyBudget : (remaining : Nat) -> Type where
  MkBudget : (remaining : Nat) -> {auto valid : LTE remaining MaxEntropy} -> EntropyBudget remaining

-- Spend entropy: only succeeds if cost fits in remaining budget
public export
spend : (cost : Nat) -> EntropyBudget remaining ->
        {auto fits : LTE cost remaining} ->
        EntropyBudget (remaining `minus` cost)
spend cost (MkBudget remaining) = MkBudget (remaining `minus` cost)

-- Fresh budget at maximum
public export
freshBudget : EntropyBudget MaxEntropy
freshBudget = MkBudget MaxEntropy

--------------------------------------------------------------------
-- REASONING STEP: entropy-costed, bounded by type
--------------------------------------------------------------------

public export
record ReasoningStep where
  constructor MkReasoningStep
  stepId : Nat
  cost : Nat
  claim : String
  verified : Bool

-- A chain of reasoning steps that cannot exceed entropy budget
public export
data ReasoningChain : (budget : Nat) -> Type where
  Empty : ReasoningChain budget
  Cons : (step : ReasoningStep) ->
         {auto fits : LTE step.cost budget} ->
         ReasoningChain (budget `minus` step.cost) ->
         ReasoningChain budget

-- Total cost of a reasoning chain
public export
totalCost : ReasoningChain budget -> Nat
totalCost Empty = 0
totalCost (Cons step rest) = step.cost + totalCost rest

-- Number of steps
public export
chainLength : ReasoningChain budget -> Nat
chainLength Empty = 0
chainLength (Cons _ rest) = S (chainLength rest)

--------------------------------------------------------------------
-- EXAMPLE AGENTS (compile-time validated)
--------------------------------------------------------------------

-- This compiles: entropy 7 <= 20
public export
formalisationAgent : Agent Active Trusted
formalisationAgent = MkActiveAgent 4 7 "Formalisation"

-- This compiles: entropy 15 <= 20
public export
auditAgent : Agent Active Trusted
auditAgent = MkActiveAgent 5 15 "Audit"

-- This compiles: inactive, untrusted, entropy 3
public export
quarantinedAgent : Agent Inactive Untrusted
quarantinedAgent = MkInactiveAgent 99 3 "Quarantined" Untrusted

-- This would NOT compile (entropy 25 > 20):
-- overEntropy : Agent Active Trusted
-- overEntropy = MkActiveAgent 666 25 "Rogue"
-- ERROR: Can't find a value of type LTE 25 20

-- This would NOT compile (Active + Untrusted):
-- untrustedActive : Agent Active Untrusted
-- untrustedActive = ???
-- ERROR: No constructor for Agent Active Untrusted

--------------------------------------------------------------------
-- EXAMPLE REASONING CHAIN (budget = 20, each step costs 3)
--------------------------------------------------------------------

public export
exampleChain : ReasoningChain 20
exampleChain =
  Cons (MkReasoningStep 1 3 "Compute greedy sequence" True) $
  Cons (MkReasoningStep 2 3 "Verify DSS property" True) $
  Cons (MkReasoningStep 3 3 "Check quadratic bound" True) $
  Cons (MkReasoningStep 4 3 "Verify gap lemma" True) $
  Cons (MkReasoningStep 5 3 "Issue proof certificate" True) $
  Empty -- 5 steps * 3 cost = 15 <= 20. Compiles.

-- This would NOT compile (6 steps * 4 = 24 > 20):
-- overBudget : ReasoningChain 20
-- overBudget =
--   Cons (MkReasoningStep 1 4 "step" True) $
--   Cons (MkReasoningStep 2 4 "step" True) $
--   Cons (MkReasoningStep 3 4 "step" True) $
--   Cons (MkReasoningStep 4 4 "step" True) $
--   Cons (MkReasoningStep 5 4 "step" True) $
--   Cons (MkReasoningStep 6 4 "step" True) $   -- budget exhausted here
--   Empty
-- ERROR: Can't find a value of type LTE 4 0
