class_name Difficulty
extends RefCounted
## W24: the two ways to play. Chosen on the title screen, saved with the run, fixed for that run (like TLD).
##   normal   - the "Play" button: the game as tuned. Every knob here is the identity (x1.0 / today's value).
##   hardcore - "Are You Dead Yet?": colder faster, hungrier, more and bigger hordes, sharper infected, scarcer loot,
##              cleared ground fills again, and death deletes the save.
## Systems read Difficulty.k("knob"). Health pools and the headshot / body-shot rules are the same on both: harder
## never means spongier.
const NORMAL := "normal"
const HARDCORE := "hardcore"
const TITLES := {NORMAL: "Play", HARDCORE: "Are You Dead Yet?"}
const PRESETS := {
	NORMAL: {
		# cold / survival
		"cold_loss": 1.0, "wind_chill": 1.0, "night_c": 0.0, "cal_burn": 1.0, "thirst": 1.0, "fatigue": 1.0,
		"rest_recover": 1.0, "storm_weight": 1.0, "frostbite": 1.0,
		# infected
		"pop_count": 1.0, "horde_min": 12.0, "horde_max": 45.0, "horde_share": 0.22, "runner_p": 0.02,
		"notice": 1.0, "sight": 1.0, "hearing": 1.0, "rouse_r": 15.0, "relay_hops": 2.0, "grab_dmg": 1.0,
		"bite_infect": 0.30, "struggle": 1.0, "drift_speed": 1.0, "drift_night": 1.6, "refill": 0.0,
		# world
		"loot": 1.0, "ammo": 1.0, "decay": 1.0, "wolves": 1.0, "wolf_aggro": 1.0, "bear_aggro": 1.0,
	},
	HARDCORE: {
		"cold_loss": 1.35, "wind_chill": 1.25, "night_c": -4.0, "cal_burn": 1.2, "thirst": 1.25, "fatigue": 1.2,
		"rest_recover": 0.7, "storm_weight": 1.5, "frostbite": 1.3,
		"pop_count": 1.6, "horde_min": 25.0, "horde_max": 80.0, "horde_share": 0.30, "runner_p": 0.06,
		"notice": 1.3, "sight": 32.0 / 28.0, "hearing": 1.2, "rouse_r": 20.0, "relay_hops": 3.0, "grab_dmg": 1.3,
		"bite_infect": 0.60, "struggle": 1.3, "drift_speed": 1.33, "drift_night": 2.0, "refill": 1.0,
		"loot": 0.6, "ammo": 0.45, "decay": 1.3, "wolves": 5.0 / 3.0, "wolf_aggro": 1.25, "bear_aggro": 1.2,
	},
}
static var level := NORMAL      # the running game's
static var chosen := NORMAL     # the title screen's pick, applied when a NEW game starts

static func k(knob: String) -> float:
	var p: Dictionary = PRESETS.get(level, PRESETS[NORMAL])
	return float(p.get(knob, (PRESETS[NORMAL] as Dictionary).get(knob, 1.0)))

static func hardcore() -> bool: return level == HARDCORE
static func title() -> String: return String(TITLES.get(level, "Play"))
## Death deletes the save (Are You Dead Yet?).
static func permadeath() -> bool: return level == HARDCORE

## New game: the title screen's pick. Loaded game: what the save says (old saves are Normal).
static func begin(loading: bool, sv: Dictionary) -> void:
	level = String(sv.get("difficulty", NORMAL)) if loading else chosen
	if not PRESETS.has(level): level = NORMAL
