class_name RevolverMotion
extends RefCounted
## Pure presentation of the authored pivots. The world commits extraction and seating.

const OPEN_S := .54
const EXTRACT_S := .88
const LOAD_S := .96
const ROUND_S := .42
const SEAT_FRACTION := .80
const CLOSE_S := .58
const CLOSE_LATCH_S := .34
const FIRE_S := .31

var yoke: Node3D
var cylinder: Node3D
var extractor: Node3D
var hammer: Node3D
var trigger: Node3D
var round_in_hand: Node3D
var feed_weight := 0.0
var chambers: Array[Node3D] = []
var live: Array[Node3D] = []
var spent: Array[Node3D] = []
var _rest: Dictionary = {}


func _init(art: Node3D) -> void:
	yoke = _part(art, "Yoke")
	cylinder = _part(art, "Cylinder")
	extractor = _part(art, "Extractor")
	hammer = _part(art, "Hammer")
	trigger = _part(art, "Trigger")
	round_in_hand = _part(art, "Reload_Round")
	for i in RevolverCylinder.CAPACITY:
		chambers.append(_part(art, "Chamber_%d" % i))
		live.append(_part(art, "Live_%d" % i))
		spent.append(_part(art, "Spent_%d" % i))


func _part(art: Node3D, id: String) -> Node3D:
	var node := art.find_child(id, true, false) as Node3D
	assert(node != null, "Missing revolver node " + id)
	_rest[node] = node.transform
	return node


static func load_end(round_count: int) -> float:
	return LOAD_S + float(round_count) * ROUND_S


static func seat_at(index: int) -> float:
	return LOAD_S + (float(index) + SEAT_FRACTION) * ROUND_S


static func ease_between(t: float, lo: float, hi: float) -> float:
	return smoothstep(lo, hi, t)


func _pose(node: Node3D, axis: Vector3, angle: float, delta := Vector3.ZERO) -> void:
	var rest: Transform3D = _rest[node]
	node.transform = Transform3D(rest.basis * Basis(axis, angle), rest.origin + delta)


func sample(state: Dictionary, reload_t: float, reload_rounds: int, load_index: int, trigger_t: float) -> void:
	var t := reload_t
	var close := load_end(reload_rounds)
	var open_k := ease_between(t, .16, OPEN_S) * (1.0 - ease_between(t, close, close + CLOSE_LATCH_S))
	var push := ease_between(t, .59, .75) * (1.0 - ease_between(t, .75, EXTRACT_S))
	var travel := 0.0
	var hammer_k := 0.0
	var press := 0.0
	if trigger_t >= 0.0:
		travel = 1.0 - ease_between(trigger_t, 0.0, .075)
		hammer_k = ease_between(trigger_t, 0.0, .026) * (1.0 - ease_between(trigger_t, .026, .072))
		press = 1.0 - ease_between(trigger_t, .025, .16)
	_pose(yoke, Vector3.BACK, 1.52 * open_k)
	# Idle leaves the just-fired chamber on the bore axis. During the next pull it indexes one position.
	var previous := posmod(int(state.next) - 1, RevolverCylinder.CAPACITY)
	_pose(cylinder, Vector3.BACK, -TAU * (float(previous) - travel) / float(RevolverCylinder.CAPACITY))
	_pose(extractor, Vector3.RIGHT, 0.0, Vector3.BACK * (.013 * push))
	_pose(hammer, Vector3.RIGHT, -.41 * hammer_k)
	_pose(trigger, Vector3.RIGHT, -.25 * press)
	var fall := ease_between(t, .75, EXTRACT_S)
	for i in RevolverCylinder.CAPACITY:
		live[i].visible = state.chambers[i] == RevolverCylinder.LIVE
		spent[i].visible = state.chambers[i] == RevolverCylinder.SPENT
		_pose(spent[i], Vector3.RIGHT, fall * (1.7 + float(i) * .15),
			Vector3((float(i) - 2.5) * .008, -.046, .046) * fall)
	round_in_hand.hide()
	feed_weight = 0.0
	if load_index >= 0 and t >= LOAD_S and t < close:
		var u := fposmod(t - LOAD_S, ROUND_S) / ROUND_S
		var chamber := chambers[load_index]
		var seat := ease_between(u, .16, SEAT_FRACTION)
		var retreat := ease_between(u, SEAT_FRACTION, 1.0)
		var approach := Vector3(-.036, -.105, .095).lerp(Vector3.ZERO, seat) + Vector3(-.027, -.095, .060) * retreat
		round_in_hand.global_transform = chamber.global_transform
		round_in_hand.global_position += (round_in_hand.get_parent() as Node3D).global_basis * approach
		feed_weight = ease_between(u, 0.0, .18) * (1.0 - ease_between(u, .90, 1.0))
		round_in_hand.visible = u > .07 and u < SEAT_FRACTION
