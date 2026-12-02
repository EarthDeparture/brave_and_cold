class_name Weather
extends RefCounted
## Weather state machine: CLEAR -> CLOUDY -> FLURRY -> SNOW -> BLIZZARD (and back). Values blend smoothly toward the
## active state's targets. Drives wind, air temperature offset, precipitation, overcast, fog and cloud coverage.

enum S { CLEAR, CLOUDY, FLURRY, SNOW, BLIZZARD }

const NAMES: Array[String] = ["Clear", "Cloudy", "Light snow", "Snowfall", "Blizzard"]
# per state: wind m/s, temp offset C, precip 0..1, overcast 0..1, fog density multiplier, cloud coverage 0..1
# wind, temp offset, precip, overcast, fog_mult, coverage, visibility (m: fog reaches ~95 % there)
# WX1: TLD "cloudy" is a flat grey dome (0.55 overcast left a blue sky with puffs); a TLD blizzard is a whiteout
# under ~20 m (precip x 18 fog left ~270 m of clear view and a blue sky above the storm)
const TBL: Array = [
	[2.0, 0.0, 0.0, 0.0, 1.0, 0.35, 14000.0],   # P4: clear air sees the far ridges (6 km fog washed 1.5 km hills to white)
	[4.0, -1.5, 0.0, 0.80, 1.5, 0.92, 4500.0],
	[5.5, -2.5, 0.3, 0.86, 3.0, 0.95, 420.0],
	[9.0, -5.0, 0.65, 0.92, 7.0, 0.98, 130.0],
	[19.0, -10.0, 1.0, 1.0, 24.0, 1.0, 18.0],
]
# row = from state, columns = weights to each next state
const NEXT: Array = [
	[0.25, 0.65, 0.10, 0.0, 0.0],
	[0.20, 0.15, 0.45, 0.20, 0.0],
	[0.10, 0.25, 0.20, 0.40, 0.05],
	[0.0, 0.15, 0.30, 0.25, 0.30],
	[0.0, 0.0, 0.25, 0.65, 0.10],
]

var state: int = S.CLOUDY
var locked := false
var wind := 4.0          # gusting, m/s (use this)
var wind_base := 4.0
var temp_off := 0.0
var precip := 0.0
var overcast := 0.0
var fog_mult := 1.0
var coverage := 0.5
var visibility := 6000.0   # m, blended in log space (a whiteout closes in over the blend, not in the last minute)
var wind_dir := Vector2(0.8, 0.6)  # unit xz direction the wind blows TOWARD
var _left_h := 3.0       # game hours left in this state
var _rng := RandomNumberGenerator.new()
var _t := 0.0


func _init(seed_v := 7) -> void:
	_rng.seed = seed_v
	_snap()


func set_state(s: int, snap := false) -> void:
	state = clampi(s, 0, S.BLIZZARD)
	_left_h = _rng.randf_range(1.5, 4.0)
	if snap:
		_snap()


func lock_state(s: int) -> void:
	locked = true
	set_state(s, true)


## Gameplay gloom 0..1: the overcast the gameplay rules (perception darkness, solar yield, greenhouse light) were
## balanced on. WX1 raised the *visual* cloud deck (cloudy 0.55 -> 0.80); this maps it back so a grey day does not
## also become a darker, slower-charging day for the rules: 0.80 -> 0.55, 0.86 -> 0.69, 0.92 -> 0.82, 1 -> 1.
func gloom() -> float:
	if overcast <= 0.8:
		return overcast * 0.6875
	return 0.55 + (overcast - 0.8) / 0.2 * 0.45


func state_name() -> String:
	return NAMES[state]

## Current weather states all produce snow, not rain. Dry flakes do not soak
## clothing; only the sustained, blended conditions above normal snowfall do.
## Use base wind so a single gust cannot switch the clothing rule on and off.
## Preserve the existing full-blizzard wetting rate (5% of visual precipitation).
func clothing_precipitation() -> float:
	var heavy := clampf(inverse_lerp(float(TBL[S.SNOW][2]), float(TBL[S.BLIZZARD][2]), precip), 0.0, 1.0)
	var storm := clampf(inverse_lerp(float(TBL[S.SNOW][0]), float(TBL[S.BLIZZARD][0]), wind_base), 0.0, 1.0)
	return 0.05 * heavy * storm


## real_delta seconds, game_s game seconds elapsed this frame.
func advance(real_delta: float, game_s: float) -> void:
	_t += real_delta
	if not locked:
		_left_h -= game_s / 3600.0
		if _left_h <= 0.0:
			_pick_next()
	var row: Array = TBL[state]
	var k := clampf(game_s / 1500.0, 0.0, 1.0)  # ~25 game-min blend
	wind_base = lerpf(wind_base, row[0], k)
	temp_off = lerpf(temp_off, row[1], k)
	precip = lerpf(precip, row[2], k)
	overcast = lerpf(overcast, row[3], k)
	fog_mult = lerpf(fog_mult, row[4], k)
	coverage = lerpf(coverage, row[5], k)
	visibility = exp(lerpf(log(maxf(visibility, 1.0)), log(float(row[6])), k))
	var gust := 1.0 + 0.35 * sin(_t * 0.7) * sin(_t * 0.23 + 1.3) + 0.15 * sin(_t * 2.1)
	wind = maxf(wind_base * gust, 0.0)
	var a := 0.9 + 0.35 * sin(_t * 0.011)
	wind_dir = Vector2(cos(a), sin(a))


func _pick_next() -> void:
	var w: Array = (NEXT[state] as Array).duplicate()
	# W24: Are You Dead Yet? leans toward snow and blizzard (renormalised)
	var sw := Difficulty.k("storm_weight")
	if sw != 1.0:
		var tot := 0.0
		for i in w.size():
			if i >= S.SNOW: w[i] = float(w[i]) * sw
			tot += float(w[i])
		for i in w.size(): w[i] = float(w[i]) / maxf(tot, 0.0001)
	var r := _rng.randf()
	var acc := 0.0
	var nxt := state
	for i in range(w.size()):
		acc += float(w[i])
		if r <= acc:
			nxt = i
			break
	set_state(nxt)
	if nxt == S.BLIZZARD:
		_left_h = _rng.randf_range(0.8, 2.5)


func _snap() -> void:
	var row: Array = TBL[state]
	wind_base = row[0]
	wind = wind_base
	temp_off = row[1]
	precip = row[2]
	overcast = row[3]
	fog_mult = row[4]
	coverage = row[5]
	visibility = row[6]


func to_dict() -> Dictionary:
	# JSON numbers cannot exactly hold every 64-bit RNG state; store it as text.
	return {"schema":2,"state":state,"left":_left_h,"elapsed_s":_t,
		"rng_seed":str(_rng.seed),"rng_state":str(_rng.state),
		"blend":[wind_base,temp_off,precip,overcast,fog_mult,coverage,visibility]}


func from_dict(d: Dictionary) -> void:
	set_state(int(d.get("state",state)),true)
	_left_h = maxf(float(d.get("left",_left_h)),0.0)
	if int(d.get("schema",1)) < 2:
		return
	_t = maxf(float(d.get("elapsed_s",0.0)),0.0)
	var blend: Array = d.get("blend",[])
	if blend.size() >= 6:
		wind_base = maxf(float(blend[0]),0.0)
		temp_off = float(blend[1])
		precip = clampf(float(blend[2]),0.0,1.0)
		overcast = clampf(float(blend[3]),0.0,1.0)
		fog_mult = maxf(float(blend[4]),0.0)
		coverage = clampf(float(blend[5]),0.0,1.0)
		if blend.size() >= 7: visibility = clampf(float(blend[6]), 5.0, 20000.0)
	if d.has("rng_seed") and d.has("rng_state"):
		_rng.seed = int(String(d.rng_seed))
		_rng.state = int(String(d.rng_state))
	advance(0.0,0.0)
