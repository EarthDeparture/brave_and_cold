class_name ServicePistolMotion
extends RefCounted
## Mechanical poses in metres, sampled by the same clock that drives the hands.

const TRAVEL := 0.029
const FIRE_S := 0.16
const REACH_S := 0.29
const OUT_S := 0.60
const STOW_S := 0.85
const FETCH_S := 1.00
const ALIGN_S := 1.38
const SEAT_S := 1.60
const RELEASE_S := 1.83
const TACTICAL_S := 1.98
const EMPTY_S := 2.23
const LOWERED_MAG := Vector3(0.0, -0.101, 0.022)
const BELT_MAG := Vector3(-0.106, -0.263, 0.087)
const RELOAD_FOLEY := {
	"reload_tactical": [[REACH_S, "mag_release"], [OUT_S, "mag_out"], [ALIGN_S, "mag_in"], [SEAT_S, "mag_seat"]],
	"reload_empty": [[REACH_S, "mag_release"], [OUT_S, "mag_out"], [ALIGN_S, "mag_in"], [SEAT_S, "mag_seat"], [RELEASE_S, "bolt_release"]],
}

var model: Node3D
var slide: Node3D
var barrel: Node3D
var magazine: Node3D
var trigger: Node3D
var hammer: Node3D
var magazine_round: Node3D
var rest: Dictionary = {}
var model_axes: Dictionary = {}


func _init(art: Node3D) -> void:
	model = art
	slide = art.find_child("Slide", true, false) as Node3D
	barrel = art.find_child("Barrel", true, false) as Node3D
	magazine = art.find_child("Magazine", true, false) as Node3D
	trigger = art.find_child("Trigger", true, false) as Node3D
	hammer = art.find_child("Hammer", true, false) as Node3D
	magazine_round = art.find_child("Magazine_Round", true, false) as Node3D
	for part: Node3D in [slide, barrel, magazine, trigger, hammer]:
		assert(part != null)
		rest[part] = part.transform
		model_axes[part] = (model.global_transform.affine_inverse() * (part.get_parent() as Node3D).global_transform).basis


static func duration(clip: String) -> float:
	match clip:
		"reload_tactical": return TACTICAL_S
		"reload_empty": return EMPTY_S
		"fire": return FIRE_S
		"idle": return 1.0
	return 0.0


static func ease_between(t: float, start: float, finish: float) -> float:
	var k := clampf((t - start) / (finish - start), 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _pose(part: Node3D, shift: Vector3, rotation: Basis = Basis.IDENTITY) -> void:
	var at: Transform3D = rest[part]
	var axes: Basis = model_axes[part]
	var inverse := axes.inverse()
	part.transform = Transform3D(inverse * rotation * axes * at.basis, at.origin + inverse * shift)


func sample(clip: String, time: float, empty: bool) -> void:
	var opening := 1.0 if empty else 0.0
	var press := 0.0
	var magazine_shift := Vector3.ZERO
	var magazine_roll := 0.0
	var returning_mag := false
	var exchanging := false
	if clip == "fire":
		opening = ease_between(time, 0.0, 0.037)
		if not empty: opening *= 1.0 - ease_between(time, 0.054, 0.118)
		press = 1.0 - ease_between(time, 0.022, 0.121)
	elif clip in ["reload_tactical", "reload_empty"]:
		if clip == "reload_empty":
			opening = 1.0 - ease_between(time, RELEASE_S, RELEASE_S + 0.075)
		if time < OUT_S:
			magazine_shift = LOWERED_MAG * ease_between(time, REACH_S, OUT_S)
		elif time < STOW_S:
			var k := ease_between(time, OUT_S, STOW_S)
			magazine_shift = LOWERED_MAG.lerp(BELT_MAG, k)
			magazine_roll = k * 0.38
		elif time < FETCH_S:
			exchanging = true
			magazine_shift = BELT_MAG
			magazine_roll = 0.38
		elif time < ALIGN_S:
			returning_mag = true
			var k := ease_between(time, FETCH_S, ALIGN_S)
			magazine_shift = BELT_MAG.lerp(LOWERED_MAG, k)
			magazine_roll = (1.0 - k) * 0.38
		else:
			returning_mag = true
			magazine_shift = LOWERED_MAG * (1.0 - ease_between(time, ALIGN_S, SEAT_S))
	_pose(slide, Vector3.BACK * TRAVEL * opening)
	_pose(barrel, Vector3(0.0, -0.0037, 0.0028) * opening, Basis(Vector3.RIGHT, -0.053 * opening))
	_pose(hammer, Vector3.ZERO, Basis(Vector3.RIGHT, -0.8 * opening))
	_pose(trigger, Vector3.ZERO, Basis(Vector3.RIGHT, -0.19 * press))
	_pose(magazine, magazine_shift, Basis(Vector3.FORWARD, magazine_roll))
	magazine.visible = not exchanging
	magazine_round.visible = returning_mag or not empty
