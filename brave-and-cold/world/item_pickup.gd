class_name ItemPickup
extends Node3D
## Dropped items preserve quantity and condition. Resources use shared, original unit meshes.

var id := ""
var n := 1
var age_s:=0.0
var support := "" # Only authored placements; ordinary player drops keep their position.
var cond := -1.0   # worn tools keep their condition on the ground (-1 = pristine); dropping must not repair them
var states: Array = []   # rifles: each one's own fit / zero / rounds (Inventory.state_of)
var _fall: Tween


static func spawn(parent: Node, item_id: String, count: int, pos: Vector3, condition := -1.0,food_age := 0.0, rifle_states: Array = []) -> ItemPickup:
	var p := ItemPickup.new()
	p.id = Inventory.DEFAULT_RIFLE if item_id == "rifle" else item_id
	p.states = rifle_states.duplicate(true)
	p.n = count
	p.cond = condition
	p.age_s=maxf(0,food_age)
	parent.add_child(p)
	p.global_position = pos
	# Local deterministic variation: spawning loot must not consume world RNG.
	p.rotation.y = float(absi((item_id + str(pos)).hash()) % 6283) / 1000.0
	return p


func _ready() -> void:
	add_to_group("pickups")
	if Inventory.shelf_s(id)>0:add_to_group("perishable_pickups")
	_build_visual()

func tick(game_s:float, rate:float=1.0) -> void:
	var shelf:=Inventory.shelf_s(id)
	if shelf<=0:return
	age_s+=maxf(0,game_s)*rate
	if age_s>=shelf:
		id="rotten_meat";age_s=0;remove_from_group("perishable_pickups")
		if _fall != null: _fall.kill()
		for child:Node in get_children():
			remove_child(child); child.queue_free()
		_build_visual()

func restore_rotation(value: Variant) -> void:
	if not (value is Array) or value.size() != 3: return
	for component in value:
		if not (component is int or component is float): return
	var restored := Vector3(float(value[0]), float(value[1]), float(value[2]))
	if restored.is_finite(): rotation = restored

func _build_visual() -> void:
	if id in ["wood", "plank", "stick"]:
		_resource_pile()
		return
	if Inventory.is_firearm(id):
		var poses := GroundItemArt.poses(id, n)
		for i in poses.size():
			var st: Dictionary = states[i] if i < states.size() and states[i] is Dictionary else {}
			_build_firearm(st, poses[i].origin)
		return
	GroundItemArt.build(self, id, n)

func _build_firearm(state: Dictionary, offset: Vector3) -> void:
	var gun: Node3D
	if RifleDB.is_v3(id):
		var wp := WeaponPresentation.new(); add_child(wp)
		wp.set_weapon(id, state.get("fit", RifleDB.factory(id)))
		if id == RifleDB.REVOLVER:
			wp.revolver_motion.sample(RevolverCylinder.normalize(state.get("cylinder", {}), int(state.get("loaded", 0))), -1.0, 0, -1, -1.0)
		gun = wp
	else:
		gun = (load("res://assets/weapons/north_ridge/" + id + ".glb") as PackedScene).instantiate(); add_child(gun)
	gun.rotation = Vector3(0, 0, PI * .5)
	var bounds := visual_bounds(gun, self)
	gun.position = Vector3(-bounds.get_center().x, -bounds.position.y + .006, -bounds.get_center().z) + offset
	for mesh: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 85
		mesh.visibility_range_end_margin = 8

static func visual_bounds(node: Node3D, relative_to: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		var box := (relative_to.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result

## Only visuals fall. The logical pickup and its saved transform already occupy
## the final support point, so saving or picking up mid-animation cannot lose loot.
func settle_from(from_world: Vector3) -> void:
	if _fall != null: _fall.kill()
	var offset := global_basis.inverse() * (from_world - global_position)
	if offset.length() > 1.0: offset = offset.normalized()
	var children: Array[Node3D] = []
	var origins: Array[Vector3] = []
	for child in get_children():
		if child is Node3D: children.append(child); origins.append(child.position)
	var animate := func(progress: float) -> void:
		var displacement := offset * (1.0 - progress * progress)
		for i in children.size():
			if is_instance_valid(children[i]): children[i].position = origins[i] + displacement
	animate.call(0.0)
	_fall = create_tween()
	_fall.tween_method(animate, 0.0, 1.0, .28)

## Bounded unit count, without solid collision or an enlarged interaction footprint.
## Excess quantities remain accurately reported by the existing pickup prompt.
func _resource_pile() -> void:
	var poses: Array[Transform3D] = []
	var capacity := 12 if id == "wood" else (8 if id == "plank" else 16)
	for i in mini(maxi(n, 0), capacity):
		var pos: Vector3
		var yaw: float
		if id == "wood":
			pos = Vector3(0, floorf(float(i)/3)*.066, (float(i%3)-1)*.13)
			yaw = sin(float(i)*2.7)*.06
		elif id == "plank":
			pos = Vector3(0, i*.029, 0)
			yaw = sin(float(i)*1.9)*.035
		else:
			pos = Vector3((float(i%4)-1.5)*.025, floorf(float(i)/4)*.02, (float(i%3)-1)*.032)
			yaw = sin(float(i)*2.4)*.20
		poses.append(Transform3D(Basis(Vector3.UP, yaw), pos))
	SurvivalProps.pile(self, id, poses)
