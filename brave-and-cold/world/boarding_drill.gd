class_name BoardingDrill
extends Node3D
## The hangar's static set and its walk surfaces share a Blender-authored manifest.

const HEAD := AABB(Vector3(-0.105, 1.27, -0.038), Vector3(0.21, 0.24, 0.076))
const TORSO := AABB(Vector3(-0.245, 0.70, -0.038), Vector3(0.49, 0.57, 0.076))
const TARGET_PIVOT := Vector3(0.0, 0.40, 0.0)

var walk_blocks: Array[Rect2] = []
var _shot_blocks: Array[AABB] = []
var _headers: Array[AABB] = []
var _bounds: AABB
var _deck: Array
var _targets: Array[Node3D] = []
var _knocked_down: Array[bool] = []
var _reset_tweens: Array[Tween] = []
var _start: Vector3
var _finish: Vector3
var _active := false
var _elapsed := 0.0
var _score := 0
var _last_result := ""


func setup(data: Dictionary) -> void:
	_deck = data.deck
	_start = _xyz(data.start)
	_finish = _xyz(data.finish)
	for r: Array in data.blockers:
		var volume := AABB(_xyz(r), Vector3(float(r[3]), float(r[4]), float(r[5])))
		if bool(r[6]):
			walk_blocks.append(Rect2(volume.position.x, volume.position.z, volume.size.x, volume.size.z))
		else:
			_headers.append(volume)
		_bounds = volume if _shot_blocks.is_empty() else _bounds.merge(volume)
		_shot_blocks.append(volume)
	var plywood := Outpost.shared_material("Wood")
	var stencil := StandardMaterial3D.new()
	stencil.albedo_color = Color(0.73, 0.39, 0.20)
	stencil.roughness = 0.92
	for t: Array in data.targets:
		var root := Node3D.new()
		add_child(root)
		root.position = _xyz(t)
		root.rotation.y = deg_to_rad(float(t[3]))
		var steel := Outpost.shared_material("CabSill")
		_add_box(root, Vector3(0.0, 0.034, 0.0), Vector3(0.52, 0.068, 0.39), steel)
		_add_box(root, Vector3(0.0, 0.22, 0.0), Vector3(0.08, 0.38, 0.075), steel)
		var pivot := Node3D.new()
		root.add_child(pivot)
		pivot.position = TARGET_PIVOT
		_add_box(pivot, Vector3(0.0, 0.19, 0.0), Vector3(0.08, 0.38, 0.075), steel)
		for piece: AABB in [HEAD, TORSO]:
			var c := piece.get_center() - TARGET_PIVOT
			_add_box(pivot, c, piece.size, plywood)
			_add_box(pivot, c + Vector3(0, 0, piece.size.z * 0.5 + 0.002),
					Vector3(piece.size.x * 0.76, piece.size.y * 0.81, 0.004), stencil)
		_targets.append(pivot)
		_knocked_down.append(false)
		_reset_tweens.append(null)
	for p: Array in data.lights:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.87, 0.66) if float(p[0]) < 0.0 else Color(0.77, 0.85, 1.0)
		l.light_energy = 1.85
		l.light_specular = 0.22
		l.omni_range = 6.4
		l.omni_attenuation = 1.25
		l.light_volumetric_fog_energy = 0.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = 34.0
		l.distance_fade_length = 12.0
		add_child(l)
		l.position = _xyz(p) - Vector3(0, 0.43, 0)
	set_process(false)


func _xyz(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _add_box(parent: Node3D, at: Vector3, dimensions: Vector3, mat: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = mat
	instance.mesh = mesh
	parent.add_child(instance)
	instance.position = at


func deck_height(p: Vector2) -> float:
	var profile: Array = _deck[2]
	if p.x < float(_deck[0]) or p.x > float(_deck[1]):
		return NAN
	for i in range(1, profile.size()):
		var a: Array = profile[i - 1]
		var b: Array = profile[i]
		if p.y >= float(a[0]) and p.y <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), inverse_lerp(float(a[0]), float(b[0]), p.y))
	return NAN


func ceiling_at(p: Vector3) -> float:
	for header: AABB in _headers:
		if p.x >= header.position.x and p.x <= header.end.x and p.z >= header.position.z and p.z <= header.end.z:
			return header.position.y
	return INF


func wall_hit(eye: Vector3, end: Vector3) -> float:
	if _bounds.intersects_segment(eye, end) == null:
		return INF
	var distance := INF
	for box: AABB in _shot_blocks:
		var impact: Variant = box.intersects_segment(eye, end)
		if impact is Vector3:
			distance = minf(distance, eye.distance_to(impact))
	return distance


func target_hit(eye: Vector3, end: Vector3) -> Dictionary:
	var local_eye := to_local(eye)
	var local_end := to_local(end)
	if _bounds.intersects_segment(local_eye, local_end) == null:
		return {}
	var closest := {}
	var distance := INF
	for i in _targets.size():
		if _knocked_down[i]:
			continue
		var stand := _targets[i].get_parent_node_3d()
		var a := stand.to_local(eye)
		var b := stand.to_local(end)
		for part: AABB in [HEAD, TORSO]:
			var impact: Variant = part.intersects_segment(a, b)
			if impact is Vector3 and a.distance_to(impact) < distance:
				distance = a.distance_to(impact)
				closest = {"training_target": i, "t": distance}
	return closest


func hit(index: int, game: Node3D) -> void:
	if _knocked_down[index]:
		return
	_knocked_down[index] = true
	_reset_tweens[index] = create_tween()
	_reset_tweens[index].tween_property(_targets[index], "rotation:x", -PI * 0.5, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _active:
		_score += 1
		game._say("Boarding drill  •  %d / %d targets" % [_score, _targets.size()])
	else:
		game._say("Practice target down")


func actions(op: LookoutOpening) -> Array:
	var result := [op._action(to_global(_start), "Restart boarding drill" if _active else "Start boarding drill", start, 0, 0.02)]
	# The timer is mounted on the aisle face of the hull, so it is used after crossing the hatch.
	if to_local(op.world.player.global_position).x > _finish.x + 0.12:
		return result
	if _active:
		result.append(op._action(to_global(_finish), "Stop the drill timer", finish, 0, 0.02))
	elif not _last_result.is_empty():
		result.append(op._action(to_global(_finish), "Check the last drill result", _show_result, 0, 0.02))
	return result


func reset() -> void:
	for i in _targets.size():
		if _reset_tweens[i] != null:
			_reset_tweens[i].kill()
		_targets[i].rotation.x = 0.0
		_knocked_down[i] = false
	_elapsed = 0.0
	_score = 0
	_active = false
	set_process(false)


func start() -> void:
	reset()
	_active = true
	set_process(true)
	get_parent().world._say("Boarding drill started. Six targets. Stop the timer in the west aisle.")


func finish() -> void:
	if not _active:
		return
	_last_result = "Boarding drill  •  %.1f s  •  %d / %d targets" % [_elapsed, _score, _targets.size()]
	_show_result()
	_active = false
	set_process(false)


func _show_result() -> void:
	get_parent().world._say(_last_result)


func _process(delta: float) -> void:
	var hangar := get_parent() as OutpostHQ
	var p: Vector3 = hangar.world.player.global_position
	if hangar.world.player.dead or not hangar.contains_xz(p.x, p.z):
		_active = false
		set_process(false)
		hangar.world._say("Boarding drill cancelled")
		return
	_elapsed += delta
