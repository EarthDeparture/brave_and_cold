class_name ContactShadow
extends RefCounted
## W10: soft contact shade under actors. Under overcast (TLD's commonest sky) the sun shadow is gone and a dark
## figure on pale snow floated - the probe put the feet on the ground (0-5 cm). Decals were tried first: they skip
## the trail and road (alpha-blended), which is exactly where things walk. So: the nearest 12 actors go into global
## shader uniforms (xyz + radius) and the terrain / trail / road shaders press a soft grey hollow round them.
const N := 12
static var _ready := false

static func ensure() -> void:
	if _ready: return
	_ready = true
	# declared in project.godot [shader_globals] (shaders compile before any script runs)

## actors: Array of [Vector3 feet, float radius]. Nearest N to `eye` within 50 m are kept.
static func update(eye: Vector3, actors: Array) -> void:
	ensure()
	actors.sort_custom(func(a: Array, b: Array) -> bool: return eye.distance_squared_to(a[0]) < eye.distance_squared_to(b[0]))
	for i in N:
		var v := Vector4(0, -10000, 0, 0)
		if i < actors.size() and eye.distance_squared_to(actors[i][0]) < 2500.0:
			var p: Vector3 = actors[i][0]; v = Vector4(p.x, p.y, p.z, float(actors[i][1]))
		RenderingServer.global_shader_parameter_set(StringName("contact_%d" % i), v)
