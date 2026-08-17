module FlightWORM

%default total

import Data.Nat
import Data.Vect
import Data.List
import FlightTypes
import FlightKernel
import AgentModel

--------------------------------------------------------------------
-- FLIGHT DATA RECORDER (FDR) — WORM CHAIN
-- DO-178C / EASA CS-25 aligned.
-- Append-only by construction. No Remove constructor exists.
-- Every entry is hash-linked to the previous entry.
-- The chain length is tracked at the type level.
--------------------------------------------------------------------

public export
Hash : Type
Hash = Nat

-- Hash a flight state (placeholder — production uses Blake3)
public export
hashFlightState : FlightState -> Hash
hashFlightState fs =
  fs.airspeed * 7 +
  fs.altitude * 13 +
  fs.pitch * 17 +
  fs.bank * 19 +
  fs.gload * 23

--------------------------------------------------------------------
-- FDR ENTRY TYPES (DO-178C event categories)
--------------------------------------------------------------------

public export
data FDREventType : Type where
  NormalCycle       : FDREventType  -- routine flight cycle
  EnvelopeExceed    : FDREventType  -- envelope protection triggered
  AlphaFloorEvent   : FDREventType  -- alpha floor triggered
  SensorFault       : FDREventType  -- sensor voting failure
  CommandLimited    : FDREventType  -- actuator authority limit applied
  PhaseChange       : FDREventType  -- flight phase transition
  AutopilotEngage   : FDREventType  -- autopilot engaged
  AutopilotDisengage: FDREventType  -- autopilot disengaged
  ControlLawChange  : FDREventType  -- control law degraded

public export
record FDREntry where
  constructor MkFDREntry
  seqNum       : Nat
  eventType    : FDREventType
  stateHash    : Hash
  prevHash     : Hash          -- chain link
  airspeed     : Nat
  altitude     : Nat
  pitch        : Nat
  bank         : Nat
  gload        : Nat
  controlLaw   : ControlLaw

--------------------------------------------------------------------
-- FDR CHAIN — append-only, length-indexed
-- The ONLY way to add an entry is Append.
-- There is no Remove, Modify, or Replace constructor.
-- Tamper-evidence is structural, not enforced by access control.
--------------------------------------------------------------------

public export
data FDRChain : (length : Nat) -> Type where
  FDRGenesis : FDRChain Z
  FDRAppend  : (entry : FDREntry) ->
               (prev  : FDRChain n) ->
               {auto linked : entry.prevHash = fdrChainHash prev} ->
               FDRChain (S n)

-- Compute the rolling hash of the chain
public export
fdrChainHash : FDRChain n -> Hash
fdrChainHash FDRGenesis         = 0
fdrChainHash (FDRAppend entry _) = entry.stateHash * 31 + entry.seqNum

-- Chain length is always known at compile time
public export
fdrLength : FDRChain n -> Nat
fdrLength {n} _ = n

-- Get all entries as a list (newest first)
public export
fdrToList : FDRChain n -> List FDREntry
fdrToList FDRGenesis          = []
fdrToList (FDRAppend e rest)  = e :: fdrToList rest

-- Get the most recent entry
public export
fdrLatest : FDRChain (S n) -> FDREntry
fdrLatest (FDRAppend entry _) = entry

--------------------------------------------------------------------
-- FDR WRITE OPERATIONS — the only mutations
--------------------------------------------------------------------

-- Record a normal flight cycle
public export
recordCycle : FlightCycleResult -> ControlLaw -> FDRChain n -> FDRChain (S n)
recordCycle result law chain =
  let fs = result.newState
      eventType = if result.envelopeTriggered then EnvelopeExceed
                  else if result.alphaTriggered then AlphaFloorEvent
                  else if result.sensorFault then SensorFault
                  else if result.commandLimited then CommandLimited
                  else NormalCycle
      stH = hashFlightState fs
      entry = MkFDREntry
                (S (fdrLength chain))
                eventType
                stH
                (fdrChainHash chain)
                fs.airspeed
                fs.altitude
                fs.pitch
                fs.bank
                fs.gload
                law
  in FDRAppend entry chain

-- Record a phase transition
public export
recordPhaseChange : FlightPhase -> FlightState -> FDRChain n -> FDRChain (S n)
recordPhaseChange newPhase fs chain =
  let stH = hashFlightState fs
      entry = MkFDREntry
                (S (fdrLength chain))
                PhaseChange
                stH
                (fdrChainHash chain)
                fs.airspeed
                fs.altitude
                fs.pitch
                fs.bank
                fs.gload
                Normal
  in FDRAppend entry chain

-- Record a control law degradation
public export
recordLawChange : ControlLaw -> FlightState -> FDRChain n -> FDRChain (S n)
recordLawChange law fs chain =
  let stH = hashFlightState fs
      entry = MkFDREntry
                (S (fdrLength chain))
                ControlLawChange
                stH
                (fdrChainHash chain)
                fs.airspeed
                fs.altitude
                fs.pitch
                fs.bank
                fs.gload
                law
  in FDRAppend entry chain

--------------------------------------------------------------------
-- FDR QUERY — read-only, cannot modify chain
--------------------------------------------------------------------

-- Count events by type
public export
countEventType : FDREventType -> FDRChain n -> Nat
countEventType _ FDRGenesis = 0
countEventType t (FDRAppend e rest) =
  let count = countEventType t rest
  in case (t, e.eventType) of
       (NormalCycle, NormalCycle)           => S count
       (EnvelopeExceed, EnvelopeExceed)     => S count
       (AlphaFloorEvent, AlphaFloorEvent)   => S count
       (SensorFault, SensorFault)           => S count
       (CommandLimited, CommandLimited)     => S count
       (PhaseChange, PhaseChange)           => S count
       (ControlLawChange, ControlLawChange) => S count
       _                                    => count

-- Has any envelope exceedance been recorded?
public export
hasEnvelopeExceedance : FDRChain n -> Bool
hasEnvelopeExceedance chain = countEventType EnvelopeExceed chain > 0

-- Has any sensor fault been recorded?
public export
hasSensorFault : FDRChain n -> Bool
hasSensorFault chain = countEventType SensorFault chain > 0

--------------------------------------------------------------------
-- EXAMPLE: 3-entry FDR chain
--------------------------------------------------------------------

public export
exampleFDR : FDRChain 3
exampleFDR =
  let c0 = FDRGenesis
      r1 = MkCycleResult exampleCruiseState False False False False
      c1 = recordCycle r1 Normal c0
      r2 = MkCycleResult exampleCruiseState True False False False
      c2 = recordCycle r2 Normal c1
      r3 = MkCycleResult exampleCruiseState False True False False
      c3 = recordCycle r3 Normal c2
  in c3
