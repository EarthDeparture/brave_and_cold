class_name VehicleKit
extends RefCounted
## W19i: the abandoned-vehicle kit (tools/blender/gen_vehicles.py): pickup, sedan, army 6x6 cargo truck, field
## ambulance. Each GLB has three slots - <name>_body (one baked painterly albedo: paint, chips, rust, grime),
## Glass, Snow (roof / hood loads and the drift it sits in). Materials are shared per vehicle kind; Godot builds the
## LODs on import.
const DIR := "res://assets/vehicles/"
static var _mats: Dictionary = {}


static func instance(kind: String) -> Node3D:
	var ps := load(DIR + kind + ".glb") as PackedScene
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _mat_for(kind, mi.mesh.surface_get_material(i)))
		mi.visibility_range_end = 450.0
	return n


static func _mat_for(kind: String, src: Material) -> Material:
	var nm := src.resource_name if src != null else ""
	var key := kind + "/" + nm
	if _mats.has(key):
		return _mats[key]
	var m: Material
	if nm == "Snow":
		m = Outpost.shared_material("Snow")   # the same powder as every roof load at the outpost
	elif nm == "Glass":
		var g := StandardMaterial3D.new()
		g.albedo_color = Color(0.045, 0.06, 0.07)   # grimy, frosted at the edges in the bake's absence: dark, a sky sheen
		g.roughness = 0.14
		g.metallic = 0.25
		g.metallic_specular = 0.8
		m = g
	else:
		var b := StandardMaterial3D.new()
		var sm := src as BaseMaterial3D
		if sm != null: b.albedo_texture = sm.albedo_texture
		b.roughness = 0.78
		b.metallic_specular = 0.35
		b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m = b
	_mats[key] = m
	return m
