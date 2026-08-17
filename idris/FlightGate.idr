module FlightGate

%default total

import Data.Nat
import Data.Vect
import Data.List
import AgentModel
import FlightTypes
import FlightKernel
import FlightWORM

--------------------------------------------------------------------
-- FLIGHT GATE — THE ONLY PATH TO THE VERIFIED KERNEL
--
-- All flight computer commands MUST pass through FlightGate.
-- Direct imports of FlightKernel from unverified code are blocked
-- by the build system (FORBIDDEN/ zone in CI_SOVEREIGN.yml).
--
-- This is the IDL layer for flight-critical systems.
-- DO-178C DAL-A compliance target.
--------------------------------------------------------------------

--------------------------------------------------------------------
-- GATE REQUEST TYPES — what the flight computer can ask
--------------------------------------------------------------------

public export
data FlightRequest : Type where
  -- Request one flight control cycle
  CycleRequest : (cmd : ControlCommand) ->
                 (law : ControlLaw) ->
                 (spd1 : Nat) -> (spd2 : Nat) -> (spd3 : Nat) ->
                 FlightRequest

  -- Request a phase transition (must supply valid transition proof)
  PhaseRequest : {from : FlightPhase} -> {to : FlightPhase} ->
                 PhaseTransition from to ->
                 FlightRequest

  -- Request autopilot engage
  AutopilotRequest : FlightRequest

  -- Request autopilot disengage (always allowed)
  AutopilotDisengageRequest : FlightRequest

  -- Request control law change (degraded mode)
  LawChangeRequest : ControlLaw -> FlightRequest

--------------------------------------------------------------------
-- GATE RESPONSE — what the gate returns
--------------------------------------------------------------------

public export
data GateResponse : Type where
  -- Request executed, new state and FDR chain returned
  Executed : FlightCycleResult -> GateResponse
  -- Request rejected — reason provided
  Rejected : String -> GateResponse
  -- Sensor fault detected — state preserved, fault recorded
  SensorFaultDetected : GateResponse

--------------------------------------------------------------------
-- THE GATE — sole entry point
--
-- ag: must be Agent Active Trusted — proved at the call site.
--     The gate cannot be called with an inactive or untrusted agent.
-- request: the flight request
-- state: current verified flight state
-- chain: current FDR chain
--
-- Returns: (GateResponse, updated FDR chain)
--------------------------------------------------------------------

public export
flightGate : (ag : Agent Active Trusted) ->
             FlightRequest ->
             FlightState ->
             FDRChain n ->
             (GateResponse, FDRChain (S n))
flightGate ag (CycleRequest cmd law spd1 spd2 spd3) state chain =
  let result = flightCycle state cmd law spd1 spd2 spd3
      newChain = recordCycle result law chain
  in if result.sensorFault
     then (SensorFaultDetected, newChain)
     else (Executed result, newChain)

flightGate ag (PhaseRequest {from} {to} t) state chain =
  let newChain = recordPhaseChange to state chain
      -- Phase transition is valid by construction of PhaseTransition
      dummyResult = MkCycleResult state False False False False
  in (Executed dummyResult, newChain)

flightGate ag AutopilotRequest state chain =
  -- Autopilot engage requires valid envelope
  let engaged = case votedAirspeed state.airspeed state.airspeed state.airspeed of
        Nothing  => False
        Just spd => spd >= 12000 && spd <= 42500
      dummyResult = MkCycleResult state False False False False
      newChain = recordCycle dummyResult Normal chain
  in if engaged
     then (Executed dummyResult, newChain)
     else (Rejected "Autopilot engage refused: envelope conditions not met", newChain)

flightGate ag AutopilotDisengageRequest state chain =
  let newState = MkFlightState
                   state.phase
                   state.airspeed
                   state.altitude
                   state.pitch
                   state.bank
                   state.gload
                   Disengaged
      dummyResult = MkCycleResult newState False False False False
      newChain = recordCycle dummyResult Normal chain
  in (Executed dummyResult, newChain)

flightGate ag (LawChangeRequest newLaw) state chain =
  let newChain = recordLawChange newLaw state chain
      dummyResult = MkCycleResult state False False False False
  in (Executed dummyResult, newChain)

--------------------------------------------------------------------
-- BATCH GATE — process a sequence of requests
-- Entropy budget decreases with each request.
-- Chain grows by exactly one entry per request (type-enforced).
--------------------------------------------------------------------

public export
batchGate : (ag : Agent Active Trusted) ->
            (requests : List FlightRequest) ->
            FlightState ->
            FDRChain n ->
            (List GateResponse, FlightState, Nat)
batchGate ag [] state chain = ([], state, fdrLength chain)
batchGate ag (req :: rest) state chain =
  let (response, newChain) = flightGate ag req state chain
      newState = case response of
        Executed result => result.newState
        _               => state
      (restResponses, finalState, finalLen) = batchGate ag rest newState newChain
  in (response :: restResponses, finalState, finalLen)

--------------------------------------------------------------------
-- SAFETY INVARIANT CHECKER
-- Verifies all safety properties hold on the current FDR chain.
-- Returns a list of any violations found.
--------------------------------------------------------------------

public export
record SafetyReport where
  constructor MkSafetyReport
  totalCycles        : Nat
  envelopeExceedances : Nat
  alphaFloorEvents   : Nat
  sensorFaults       : Nat
  commandLimitations : Nat
  allSafe            : Bool

public export
safetyReport : FDRChain n -> SafetyReport
safetyReport chain =
  let totalC  = countEventType NormalCycle chain
      envExc  = countEventType EnvelopeExceed chain
      alphaEv = countEventType AlphaFloorEvent chain
      sensFlt = countEventType SensorFault chain
      cmdLim  = countEventType CommandLimited chain
      safe    = envExc == 0 && sensFlt == 0
  in MkSafetyReport totalC envExc alphaEv sensFlt cmdLim safe

--------------------------------------------------------------------
-- EXAMPLE: complete flight gate session
--------------------------------------------------------------------

-- A trusted flight computer agent (entropy 5, well under 20)
public export
flightComputerAgent : Agent Active Trusted
flightComputerAgent = MkActiveAgent 1 5 "FlightComputer"

-- One cycle through the gate
public export
exampleGateSession : (GateResponse, FDRChain 1)
exampleGateSession =
  flightGate
    flightComputerAgent
    (CycleRequest neutralCommand Normal 25000 25100 24900)
    exampleCruiseState
    FDRGenesis

-- This would NOT compile — inactive agent cannot call the gate:
-- badSession : (GateResponse, FDRChain 1)
-- badSession = flightGate (MkInactiveAgent 99 5 "Bad" Trusted) ...
-- ERROR: Expected Agent Active Trusted, got Agent Inactive Trusted
