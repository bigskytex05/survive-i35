class_name EngineSound
extends RefCounted
## A small engine-and-gearbox model that drives the engine loop's pitch and
## volume, so the note behaves like a real car instead of a sawtooth.
##
## Why it exists: the old mapping put redline exactly at top speed and snapped
## the note between gears purely from speed. Cruising flat out sat on the
## rev limiter, and any wobble around a shift point flipped the note up and
## down. Here:
##  - Gear ratios are spaced so top speed lands at CRUISE_RPM in top gear:
##    flat out sounds like a strong cruise, not a bouncing limiter.
##  - An automatic gearbox with hysteresis: it upshifts high, downshifts low,
##    and won't shift again for SHIFT_HOLD seconds, so no hunting.
##  - Revs have inertia: they glide to their target (quickly falling through a
##    shift, a little slower climbing), and the throttle dips for a beat at
##    each upshift like a real driver lifting.
##  - Pulling away, the clutch slips: revs flare above road speed in first.
## rpm is normalized: 0 = idle, 1 = redline. CarData.engine_pitch maps it to
## the loop's pitch (x at idle, y at redline).

## Revs at top speed in top gear.
const CRUISE_RPM := 0.78
## Upshift points (full and light throttle) and the downshift point.
const UPSHIFT_RPM := 0.9
const UPSHIFT_LIGHT := 0.62
const DOWNSHIFT_RPM := 0.32
## Seconds after a shift before another one is allowed.
const SHIFT_HOLD := 0.45
## How long the throttle lifts during an upshift.
const SHIFT_LIFT := 0.14
## Rev glide rates (per second, exponential).
const RISE_RATE := 9.0
const FALL_RATE := 16.0

var data: CarData
var gear := 0
var rpm := 0.0
## 0..1: how hard the engine is working (drives the volume and timbre).
var engine_load := 0.0

var _hold := 0.0
var _lift := 0.0


func _init(car: CarData) -> void:
	data = car


## Engine speed (0..1) for road speed `speed_ratio` in gear `g`, steady state.
static func rpm_in_gear(car: CarData, speed_ratio: float, g: int) -> float:
	var gears := maxi(car.engine_gears, 1)
	if car.engine_gears <= 0:
		return clampf(speed_ratio, 0.0, 1.0) * CRUISE_RPM
	return speed_ratio * gear_ratio(car, g) / gear_ratio(car, gears - 1) * CRUISE_RPM


## Relative gear ratio (top gear = 1). Spread so first covers about a quarter
## of top speed, and the gaps narrow toward the top like a real gearbox.
static func gear_ratio(car: CarData, g: int) -> float:
	var gears := maxi(car.engine_gears, 1)
	var steps := float(gears - 1 - g)
	var spread := 3.4 if gears >= 5 else 2.9
	if gears <= 1:
		return 1.0
	# Progressive spacing: bigger steps in the low gears.
	var t := steps / float(gears - 1)
	return pow(spread, pow(t, 0.85))


## The gear a car settles into at a steady `speed_ratio` (used to start in).
static func steady_gear(car: CarData, speed_ratio: float) -> int:
	if car.engine_gears <= 0:
		return 0
	for g in car.engine_gears:
		if rpm_in_gear(car, speed_ratio, g) < UPSHIFT_LIGHT + 0.1:
			return g
	return car.engine_gears - 1


## Steady-state pitch at a speed (the garage blip and tests use this).
static func pitch_at(car: CarData, speed_ratio: float) -> float:
	var g := steady_gear(car, speed_ratio)
	return lerpf(car.engine_pitch.x, car.engine_pitch.y, maxf(rpm_in_gear(car, speed_ratio, g), 0.0))


func reset(speed_ratio := 0.0) -> void:
	gear = steady_gear(data, speed_ratio)
	rpm = rpm_in_gear(data, speed_ratio, gear)
	_hold = 0.0
	_lift = 0.0


## Advances the model. `free_rev` is for revving with no load (at the line).
func update(speed_ratio: float, throttle: float, delta: float, free_rev := false) -> void:
	var r := clampf(absf(speed_ratio), 0.0, 1.2)
	_hold = maxf(0.0, _hold - delta)
	_lift = maxf(0.0, _lift - delta)
	var target: float
	if free_rev:
		gear = 0
		target = throttle * 0.72
	elif data.engine_gears <= 0:
		target = rpm_in_gear(data, r, 0)
	else:
		_pick_gear(r, throttle)
		target = rpm_in_gear(data, r, gear)
		# Clutch slip pulling away: revs flare above road speed in first.
		if gear == 0:
			var slip := throttle * 0.42 * (1.0 - smoothstep(0.0, 0.12, r))
			target = maxf(target, slip)
	target = clampf(target, 0.0, 1.0)
	var rate := RISE_RATE if target > rpm else FALL_RATE
	rpm = lerpf(rpm, target, 1.0 - exp(-rate * delta))
	var effective := throttle * (0.35 if _lift > 0.0 else 1.0)
	engine_load = lerpf(engine_load, effective, 1.0 - exp(-(10.0 if effective < engine_load else 5.0) * delta))


func _pick_gear(r: float, throttle: float) -> void:
	if _hold > 0.0:
		return
	var top := data.engine_gears - 1
	var up_at := lerpf(UPSHIFT_LIGHT, UPSHIFT_RPM, clampf(throttle, 0.0, 1.0))
	var now := rpm_in_gear(data, r, gear)
	if gear < top and now > up_at:
		gear += 1
		_hold = SHIFT_HOLD
		_lift = SHIFT_LIFT if throttle > 0.3 else 0.0
	elif gear > 0 and now < DOWNSHIFT_RPM:
		# Only drop if the lower gear won't itself be past the upshift point.
		if rpm_in_gear(data, r, gear - 1) < UPSHIFT_RPM - 0.04:
			gear -= 1
			_hold = SHIFT_HOLD


func pitch() -> float:
	var p := lerpf(data.engine_pitch.x, data.engine_pitch.y, rpm)
	# A touch higher under load (the note hardens), never a jump.
	return p * (1.0 + 0.025 * engine_load)
