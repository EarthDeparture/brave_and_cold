class_name GroundItemArt
extends RefCounted
## Shared, static, one-surface meshes. No per-pickup resource duplication or physics bodies.
static var _catalogue: Dictionary = {}
static var _meshes: Dictionary = {}
static var _field_material:ShaderMaterial

static func catalogue() -> Dictionary:
	if _catalogue.is_empty():
		_catalogue = JSON.parse_string(FileAccess.get_file_as_string("res://data/ground_items.json")) as Dictionary
	return _catalogue

static func mesh_for(id: String) -> Mesh:
	if _meshes.has(id): return _meshes[id]
	var data: Dictionary = catalogue().get(id, {})
	if not data.has("scene"): return null
	var root := (load(String(data.scene)) as PackedScene).instantiate()
	var nodes := root.find_children("*", "MeshInstance3D", true, false)
	assert(nodes.size() == 1, "Ground art must contain one mesh: " + id)
	var mesh := (nodes[0] as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as StandardMaterial3D
		if id in ["military_parka","military_trousers"]:
			if _field_material==null:
				_field_material=ShaderMaterial.new();_field_material.shader=preload("res://world/shaders/field_garment.gdshader")
				_field_material.set_shader_parameter("field_textile",preload("res://assets/infected/v3/field_camouflage.png"))
			mesh.surface_set_material(surface,_field_material)
		elif material != null: material.vertex_color_use_as_albedo = true
	root.free()
	_meshes[id] = mesh
	return mesh

static func unit_radius(id: String) -> float:
	if RifleDB.SIDEARMS.has(id): return .19
	return float(catalogue().get(id, {}).get("radius", .15))

static func poses(id: String, amount: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var count := mini(maxi(amount, 1), 3)
	if Inventory.kind_of(id) == "clothing" or id in ["bear_pelt", "wolf_pelt", "deer_hide"]: count = 1
	if id in ["ammo", "ammo_9mm", "ammo_357"]: count = mini(maxi(amount, 1), 6)
	var radius := unit_radius(id)
	for i in count:
		var offset := Vector3.ZERO
		if Inventory.is_firearm(id):
			offset.x = (float(i) - float(count - 1) * .5) * .18
		elif count > 1:
			var spacing := radius * 2.1
			offset = Vector3((float(i % 3) - float(mini(count, 3) - 1) * .5) * spacing, 0, floorf(float(i) / 3) * spacing)
		out.append(Transform3D(Basis(Vector3.UP, sin(float(i) * 2.3) * .12), offset))
	return out

static func radius(id: String, amount: int) -> float:
	if id in ["wood", "plank", "stick"]: return .42
	var extent := unit_radius(id)
	for pose in poses(id, amount): extent = maxf(extent, pose.origin.length() + unit_radius(id))
	return extent

static func build(parent: Node3D, id: String, amount: int) -> void:
	var mesh := mesh_for(id)
	assert(mesh != null, "Missing ground item art: " + id)
	var node := MultiMeshInstance3D.new()
	node.name = "Ground_" + id
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	var transforms := poses(id, amount)
	multimesh.instance_count = transforms.size()
	for i in transforms.size(): multimesh.set_instance_transform(i, transforms[i])
	node.multimesh = multimesh
	node.visibility_range_end = 55 if unit_radius(id) < .12 else 85
	node.visibility_range_end_margin = 8
	parent.add_child(node)
