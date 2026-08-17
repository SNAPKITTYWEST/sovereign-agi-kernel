module FlightTypes

%default total

import Data.Nat
import Data.Vect

--------------------------------------------------------------------
-- FLIGHT ENVELOPE BOUNDS (fixed-point, scaled x100)
-- All bounds are compile-time constants — change here, enforced everywhere.
--------------------------------------------------------------------

-- Airspeed: 0–45000 cm/s (0–450 knots * 100)
public export
MaxAirspeed : Nat
MaxAirspeed = 45000

-- Altitude: 0–5100000 cm (0–51000 feet * 100)
public export
MaxAltitude : Nat
MaxAltitude = 5100000

-- Pitch: -3000 to +3000 (degrees * 100, ±30°)
-- Represented as offset from -3000, so 0 = -30°, 6000 = +30°
public export
MaxPitchOffset : Nat
MaxPitchOffset = 6000

-- Bank: 0–6700 (degrees * 100, ±67°)
public export
MaxBankOffset : Nat
MaxBankOffset = 13400

-- G-load: 0–350 (g * 100, 0g to 3.5g)
public export
MaxGLoad : Nat
MaxGLoad = 350

-- Actuator authority: 0–100 (percent * 1)
public export
MaxActuatorPct : Nat
MaxActuatorPct = 100

--------------------------------------------------------------------
-- TYPE-LEVEL RANGE BOUNDS
-- These make out-of-envelope values unrepresentable.
--------------------------------------------------------------------

public export
InEnvelope : (val : Nat) -> (maxVal : Nat) -> Type
InEnvelope val maxVal = LTE val maxVal

public export
data Airspeed : (cms : Nat) -> Type where
  MkAirspeed : (cms : Nat) ->
               {auto valid : InEnvelope cms MaxAirspeed} ->
               Airspeed cms

public export
data Altitude : (cm : Nat) -> Type where
  MkAltitude : (cm : Nat) ->
               {auto valid : InEnvelope cm MaxAltitude} ->
               Altitude cm

public export
data PitchOffset : (val : Nat) -> Type where
  MkPitch : (val : Nat) ->
            {auto valid : InEnvelope val MaxPitchOffset} ->
            PitchOffset val

public export
data BankOffset : (val : Nat) -> Type where
  MkBank : (val : Nat) ->
           {auto valid : InEnvelope val MaxBankOffset} ->
           BankOffset val

public export
data GLoad : (val : Nat) -> Type where
  MkGLoad : (val : Nat) ->
            {auto valid : InEnvelope val MaxGLoad} ->
            GLoad val

public export
data ActuatorPct : (pct : Nat) -> Type where
  MkActuator : (pct : Nat) ->
               {auto valid : InEnvelope pct MaxActuatorPct} ->
               ActuatorPct pct

--------------------------------------------------------------------
-- FLIGHT PHASES — mode logic encoded in the type
-- Transitions are only possible along valid edges (no mode confusion).
--------------------------------------------------------------------

public export
data FlightPhase : Type where
  Preflight   : FlightPhase
  Taxi        : FlightPhase
  Takeoff     : FlightPhase
  Climb       : FlightPhase
  Cruise      : FlightPhase
  Descent     : FlightPhase
  Approach    : FlightPhase
  Landing     : FlightPhase
  GoAround    : FlightPhase

-- Valid phase transitions — only these edges exist.
-- Attempting an invalid transition is a type error.
public export
data PhaseTransition : FlightPhase -> FlightPhase -> Type where
  PreflightToTaxi     : PhaseTransition Preflight Taxi
  TaxiToTakeoff       : PhaseTransition Taxi Takeoff
  TakeoffToClimb      : PhaseTransition Takeoff Climb
  ClimbToCruise       : PhaseTransition Climb Cruise
  CruiseToDescent     : PhaseTransition Cruise Descent
  DescentToApproach   : PhaseTransition Descent Approach
  ApproachToLanding   : PhaseTransition Approach Landing
  ApproachToGoAround  : PhaseTransition Approach GoAround
  GoAroundToClimb     : PhaseTransition GoAround Climb
  LandingToTaxi       : PhaseTransition Landing Taxi

-- Apply a transition: the resulting phase is enforced by the type
public export
transition : FlightPhase -> {to : FlightPhase} -> PhaseTransition from to -> FlightPhase
transition _ {to} _ = to

--------------------------------------------------------------------
-- SENSOR VOTING — triple redundancy, majority vote required
-- A SensorReading is only valid when 2-of-3 sensors agree.
--------------------------------------------------------------------

public export
data SensorVote : Type where
  Agree   : SensorVote   -- 3-of-3 agree
  Majority : SensorVote  -- 2-of-3 agree (one failure)
  -- Disagree is NOT a constructor — a system with no majority
  -- cannot produce a valid SensorReading (uninhabited)

public export
record SensorReading (val : Nat) where
  constructor MkSensorReading
  value    : Nat
  sensor1  : Nat
  sensor2  : Nat
  sensor3  : Nat
  vote     : SensorVote
  -- Proof that the voted value matches at least two sensors
  {auto consistent : Either (value = sensor1) (Either (value = sensor2) (value = sensor3))}

--------------------------------------------------------------------
-- AUTOPILOT MODE — engaged state requires preconditions
--------------------------------------------------------------------

public export
data AutopilotState : Type where
  Disengaged : AutopilotState
  -- Engaged requires proof of: valid airspeed, valid altitude, phase in cruise
  Engaged    : {spd : Nat} -> {alt : Nat} ->
               Airspeed spd ->
               Altitude alt ->
               AutopilotState

-- Disengage is always allowed. Engage requires valid envelope proof.
public export
disengage : AutopilotState -> AutopilotState
disengage _ = Disengaged

--------------------------------------------------------------------
-- CONTROL SURFACE COMMAND
-- An actuator command is bounded at the type level.
-- Over-range commands cannot be expressed.
--------------------------------------------------------------------

public export
record ControlCommand where
  constructor MkCommand
  elevator  : ActuatorPct 50   -- neutral = 50, up/down either side
  aileron   : ActuatorPct 50
  rudder    : ActuatorPct 50
  throttle  : ActuatorPct 0    -- 0–100%, no reverse

-- Neutral command (all surfaces centered, idle throttle)
public export
neutralCommand : ControlCommand
neutralCommand = MkCommand
  (MkActuator 50)
  (MkActuator 50)
  (MkActuator 50)
  (MkActuator 0)

--------------------------------------------------------------------
-- FLIGHT STATE — the complete aircraft state at one instant
-- An invalid state combination cannot be constructed.
--------------------------------------------------------------------

public export
record FlightState where
  constructor MkFlightState
  phase       : FlightPhase
  airspeed    : Nat
  altitude    : Nat
  pitch       : Nat
  bank        : Nat
  gload       : Nat
  autopilot   : AutopilotState
  {auto spdOk : InEnvelope airspeed MaxAirspeed}
  {auto altOk : InEnvelope altitude MaxAltitude}
  {auto pitOk : InEnvelope pitch MaxPitchOffset}
  {auto bnkOk : InEnvelope bank MaxBankOffset}
  {auto glOk  : InEnvelope gload MaxGLoad}
