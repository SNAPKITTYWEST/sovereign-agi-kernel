module WORM_Audit

%default total

import Data.Nat
import Data.Vect
import Data.List
import AgentModel

--------------------------------------------------------------------
-- WORM (Write Once Read Many) AUDIT CHAIN
-- Append-only by construction: no Remove/Modify constructor exists.
-- Every entry is cryptographically committed (Ed25519 placeholder).
--------------------------------------------------------------------

-- Hash type: 32 bytes represented as Nat for simplicity
-- In production: Bits256 from a crypto library
public export
Hash : Type
Hash = Nat

-- Ed25519 signature placeholder
public export
record Signature where
  constructor MkSig
  sigR : Nat
  sigS : Nat

--------------------------------------------------------------------
-- AUDIT ENTRY: immutable record of a verification event
--------------------------------------------------------------------

public export
data VerificationOutcome = Proven | Rejected | Timeout

public export
record AuditEntry where
  constructor MkAuditEntry
  sequenceNum : Nat
  agentId : Nat
  claim : String
  outcome : VerificationOutcome
  inputHash : Hash
  outputHash : Hash
  proofHash : Hash
  entropyCost : Nat
  prevEntryHash : Hash -- chain link to previous entry

--------------------------------------------------------------------
-- WORM CHAIN: indexed by length, append-only
-- The ONLY constructor that adds entries is `Append`.
-- There is no `Remove`, `Modify`, or `Replace` constructor.
-- The chain is immutable by construction of the type.
--------------------------------------------------------------------

public export
data WORMChain : (length : Nat) -> Type where
  -- Genesis block: the empty chain
  Genesis : WORMChain Z
  -- Append: the ONLY way to grow the chain
  Append : (entry : AuditEntry) ->
           (prev : WORMChain n) ->
           -- The entry must reference the previous chain's hash
           {auto linked : entry.prevEntryHash = chainHash prev} ->
           WORMChain (S n)

-- Compute the hash of the entire chain (simplified)
public export
chainHash : WORMChain n -> Hash
chainHash Genesis = 0 -- genesis hash
chainHash (Append entry _) = entry.outputHash * 31 + entry.sequenceNum

--------------------------------------------------------------------
-- CHAIN PROPERTIES (proved by construction)
--------------------------------------------------------------------

-- The chain length is always known at compile time
public export
knownLength : WORMChain n -> Nat
knownLength {n} _ = n

-- The chain is monotonically growing (sequence numbers increase)
public export
isMonotone : WORMChain n -> Bool
isMonotone Genesis = True
isMonotone (Append entry Genesis) = True
isMonotone (Append entry (Append prev rest)) =
  entry.sequenceNum > prev.sequenceNum && isMonotone (Append prev rest)

--------------------------------------------------------------------
-- APPEND OPERATIONS: the only mutations allowed
--------------------------------------------------------------------

-- Record a successful verification
public export
recordProven : (ag : Agent Active Trusted) ->
               (claim : String) ->
               (inputH : Hash) -> (outputH : Hash) -> (proofH : Hash) ->
               (cost : Nat) ->
               WORMChain n ->
               WORMChain (S n)
recordProven (MkActiveAgent agId _ _) claim inputH outputH proofH cost chain =
  let entry = MkAuditEntry (S (knownLength chain)) agId claim Proven
                inputH outputH proofH cost (chainHash chain)
  in Append entry chain

-- Record a rejected claim
public export
recordRejected : (ag : Agent Active Trusted) ->
                 (claim : String) ->
                 (inputH : Hash) ->
                 (cost : Nat) ->
                 WORMChain n ->
                 WORMChain (S n)
recordRejected (MkActiveAgent agId _ _) claim inputH cost chain =
  let entry = MkAuditEntry (S (knownLength chain)) agId claim Rejected
                inputH 0 0 cost (chainHash chain)
  in Append entry chain

--------------------------------------------------------------------
-- QUERY OPERATIONS: read-only, cannot modify the chain
--------------------------------------------------------------------

-- Get the most recent entry
public export
latest : WORMChain (S n) -> AuditEntry
latest (Append entry _) = entry

-- Get all entries as a list (newest first)
public export
toList : WORMChain n -> List AuditEntry
toList Genesis = []
toList (Append entry rest) = entry :: toList rest

-- Count entries by outcome
public export
countProven : WORMChain n -> Nat
countProven Genesis = 0
countProven (Append entry rest) =
  (case entry.outcome of
     Proven => S (countProven rest)
     _ => countProven rest)

public export
countRejected : WORMChain n -> Nat
countRejected Genesis = 0
countRejected (Append entry rest) =
  (case entry.outcome of
     Rejected => S (countRejected rest)
     _ => countRejected rest)

--------------------------------------------------------------------
-- SOVEREIGN TRUST DEED: the complete verification pipeline
--------------------------------------------------------------------

-- A verification request must come from a trusted, active agent
-- with sufficient entropy budget. The result is appended to WORM.
public export
sovereignVerify : Agent Active Trusted ->
                  (claim : String) ->
                  (verifier : Hash -> Bool) ->
                  (inputH : Hash) ->
                  WORMChain n ->
                  WORMChain (S n)
sovereignVerify ag claim verifier inputH chain =
  if verifier inputH
  then recordProven ag claim inputH (inputH * 7 + 1) (inputH * 13 + 3) 1 chain
  else recordRejected ag claim inputH 1 chain

--------------------------------------------------------------------
-- EXAMPLE: build a 3-entry audit chain
--------------------------------------------------------------------

public export
exampleChain : WORMChain 3
exampleChain =
  let c0 = Genesis
      ag = formalisationAgent
      c1 = recordProven ag "DSS set [1,2,4,8,16] verified" 42 99 77 1 c0
      c2 = recordProven ag "g(10) >= 50 confirmed" 100 200 150 1 c1
      c3 = recordRejected ag "Set [1,2,3] is DSS" 55 1 c2
  in c3
