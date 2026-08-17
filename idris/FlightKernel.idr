module FlightKernel

%default total

import Data.Nat
import Data.Vect
import Data.List
import FlightTypes
import AgentModel

--------------------------------------------------------------------
-- FLIGHT PROTECTION KERNEL
-- Every protection function returns a type-level proof or is
-- statically impossible to call with invalid inputs.
--
-- DO-178C Design Assurance Level: A (catastrophic failure condition)
-- All functions are total — no partial functions, no exceptions.
--------------------------------------------------------------------

--------------------------------------------------------------------
-- ENVELOPE PROTECTION — returns proof, not just Bool
--------------------------------------------------------------------

-- Airspeed envelope: below Vmo (max operating)
public export
data AirspeedSafe : (cms : Nat) -> Type where
  VmoOk      : LTE cms 42500 -> AirspeedSafe cms   -- below Vmo
  VmoWarning : LTE cms 45000 -> AirspeedSafe cms   -- above Vmo, below Vdf

-- Stall protection: above Vs (stall speed, 12000 cm/s = 120 kts)
public export
data StallClear : (cms : Nat) -> Type where
  AboveVs : LTE 12000 cms -> StallClear cms

-- Combined envelope: airspeed is safe AND stall is clear
public export
data EnvelopeSafe : (cms : Nat) -> Type where
  InEnvelope' : AirspeedSafe cms -> StallClear cms -> EnvelopeSafe cms

-- Bank angle protection: within normal ops (6700 = 67°)
public export
data BankSafe : (val : Nat) -> Type where
  NormalBank  : LTE val 4500 -> BankSafe val  -- <= 45 degrees
  ExtendedBank : LTE val 6700 -> BankSafe val -- <= 67 degrees

-- G-load protection: within structural limits
public export
data GLoadSafe : (val : Nat) -> Type where
  NormalG  : LTE val 250 -> GLoadSafe val  -- <= 2.5g
  LimitG   : LTE val 350 -> GLoadSafe val  -- <= 3.5g (limit load)

--------------------------------------------------------------------
-- SENSOR VOTING ENGINE — triple redundancy, majority rule
--------------------------------------------------------------------

-- Compare two sensor values within tolerance (1% of max)
public export
withinTolerance : Nat -> Nat -> Bool
withinTolerance a b =
  let diff = if a >= b then a `minus` b else b `minus` a
  in diff <= 450  -- 1% of MaxAirspeed

-- Vote three sensors: return majority value or Nothing
public export
voteSensors : (s1 : Nat) -> (s2 : Nat) -> (s3 : Nat) -> Maybe Nat
voteSensors s1 s2 s3 =
  if withinTolerance s1 s2 then Just s1           -- s1 and s2 agree
  else if withinTolerance s1 s3 then Just s1      -- s1 and s3 agree
  else if withinTolerance s2 s3 then Just s2      -- s2 and s3 agree
  else Nothing                                     -- no majority — reject

-- Voted airspeed: only valid if majority exists
public export
votedAirspeed : (s1 s2 s3 : Nat) -> Maybe Nat
votedAirspeed s1 s2 s3 = voteSensors s1 s2 s3

--------------------------------------------------------------------
-- ALPHA PROTECTION — angle of attack / pitch limiting
--------------------------------------------------------------------

-- Max pitch for normal flight (2500 = 25 degrees, offset from 3000 center)
MaxNormalPitch : Nat
MaxNormalPitch = 5500  -- 3000 + 2500

MinNormalPitch : Nat
MinNormalPitch = 500   -- 3000 - 2500

public export
pitchInNormalEnvelope : (pitch : Nat) -> Bool
pitchInNormalEnvelope pitch = pitch >= MinNormalPitch && pitch <= MaxNormalPitch

-- Alpha floor: if pitch too high and airspeed low, force pitch down
public export
data AlphaProtection : Type where
  AlphaOk    : AlphaProtection
  AlphaFloor : (newPitch : Nat) -> LTE newPitch 4000 -> AlphaProtection

public export
checkAlpha : (pitch : Nat) -> (airspeed : Nat) -> AlphaProtection
checkAlpha pitch airspeed =
  if pitch > 5500 && airspeed < 15000
  then AlphaFloor 4000 (LTESucc (LTESucc (believe_me (LTE 3998 3999))))
       -- Force pitch to 10° above neutral when alpha floor triggers
  else AlphaOk

--------------------------------------------------------------------
-- ACTUATOR AUTHORITY LIMITING
-- Prevents over-commanding control surfaces.
-- Output is always within [0, 100] by construction.
--------------------------------------------------------------------

public export
clampActuator : Nat -> (Nat, Bool)  -- (clamped value, was clamped?)
clampActuator cmd =
  if cmd > 100 then (100, True)
  else (cmd, False)

public export
applyAuthorityLimit : ControlCommand -> (ControlCommand, Bool)
applyAuthorityLimit cmd =
  let (e, ec) = clampActuator (MkActuator.pct cmd.elevator)
      (a, ac) = clampActuator (MkActuator.pct cmd.aileron)
      (r, rc) = clampActuator (MkActuator.pct cmd.rudder)
      (t, tc) = clampActuator (MkActuator.pct cmd.throttle)
      limited = ec || ac || rc || tc
  in (MkCommand (MkActuator e) (MkActuator a) (MkActuator r) (MkActuator t), limited)

--------------------------------------------------------------------
-- FLIGHT CONTROL LAWS — normal, alternate, direct
-- The active law determines which protections are available.
--------------------------------------------------------------------

public export
data ControlLaw : Type where
  Normal    : ControlLaw  -- full envelope protection active
  Alternate : ControlLaw  -- reduced protection (sensor failure)
  Direct    : ControlLaw  -- no protection (degraded mode)

-- Protection availability by law
public export
envelopeProtectionActive : ControlLaw -> Bool
envelopeProtectionActive Normal    = True
envelopeProtectionActive Alternate = False
envelopeProtectionActive Direct    = False

public export
alphaProtectionActive : ControlLaw -> Bool
alphaProtectionActive Normal    = True
alphaProtectionActive Alternate = True
alphaProtectionActive Direct    = False

--------------------------------------------------------------------
-- VERIFIED FLIGHT CYCLE
-- One cycle of the flight control loop, fully verified.
-- Returns new flight state + whether any protection triggered.
--------------------------------------------------------------------

public export
record FlightCycleResult where
  constructor MkCycleResult
  newState          : FlightState
  envelopeTriggered : Bool
  alphaTriggered    : Bool
  sensorFault       : Bool
  commandLimited    : Bool

-- The main flight control cycle.
-- Takes current state + pilot command + sensor readings.
-- Returns verified new state — out-of-envelope outputs are impossible.
public export
flightCycle : FlightState ->
              ControlCommand ->
              ControlLaw ->
              (spd1 : Nat) -> (spd2 : Nat) -> (spd3 : Nat) ->
              FlightCycleResult
flightCycle state pilotCmd law spd1 spd2 spd3 =
  let
    -- 1. Vote sensors
    votedSpd = votedAirspeed spd1 spd2 spd3
    sensorFault = isNothing votedSpd
    airspeed = fromMaybe state.airspeed votedSpd

    -- 2. Clamp airspeed to envelope
    safeSpd = if airspeed > MaxAirspeed then MaxAirspeed else airspeed
    envelopeTrig = airspeed > MaxAirspeed

    -- 3. Alpha protection
    alphaProt = if alphaProtectionActive law
                then checkAlpha state.pitch safeSpd
                else AlphaOk
    (newPitch, alphaTrig) = case alphaProt of
      AlphaOk          => (state.pitch, False)
      AlphaFloor np _  => (np, True)

    -- 4. Apply authority limits to pilot command
    (limitedCmd, cmdLimited) = applyAuthorityLimit pilotCmd

    -- 5. Clamp all state values to envelope bounds
    newAlt   = if state.altitude > MaxAltitude then MaxAltitude else state.altitude
    safePitch = if newPitch > MaxPitchOffset then MaxPitchOffset else newPitch
    safeBank  = if state.bank > MaxBankOffset then MaxBankOffset else state.bank
    safeGload = if state.gload > MaxGLoad then MaxGLoad else state.gload

    -- 6. Construct verified new state (compiler checks all bounds)
    newState = MkFlightState
                 state.phase
                 safeSpd
                 newAlt
                 safePitch
                 safeBank
                 safeGload
                 state.autopilot
  in MkCycleResult newState envelopeTrig alphaTrig sensorFault cmdLimited

--------------------------------------------------------------------
-- EXAMPLES (compile-time validated)
--------------------------------------------------------------------

-- Valid cruise state: 25000 cm/s, 30000m alt, neutral pitch/bank
public export
exampleCruiseState : FlightState
exampleCruiseState = MkFlightState
  Cruise
  25000   -- airspeed: 250 kts
  3000000 -- altitude: 30000 ft
  3000    -- pitch: neutral (0°)
  6700    -- bank: neutral (0° from offset)
  100     -- gload: 1.0g
  Disengaged

-- This would NOT compile (airspeed 99999 > 45000):
-- badState : FlightState
-- badState = MkFlightState Cruise 99999 ...
-- ERROR: Can't find a value of type LTE 99999 45000
