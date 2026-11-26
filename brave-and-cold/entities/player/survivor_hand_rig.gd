class_name SurvivorHandRig
extends Node3D
## Approved anatomy, curved nails and leather shells on matching 17-bone rigs.
const ASSET := preload("res://assets/models/viewmodel/anatomical_hand_rig.glb")
const MITTENS := "res://assets/models/viewmodel/hand_mittens.glb"   # tools/blender/gen_hand_mittens.py
var mitten: MeshInstance3D
var trigger_mitt: MeshInstance3D   # W9: hunter's mitt, index finger free
var skeleton: Skeleton3D
var bare: MeshInstance3D
var glove: MeshInstance3D
var nails: MeshInstance3D
var grips: Dictionary = {}
var mirrored := false
var detail_enabled := false
var rest_positions: Array[Vector3] = []
var rest_scales: Array[Vector3] = []   # W19m: pose() restores these every frame
const SKIN_WARM := Color(0.80, 0.66, 0.57)
const SKIN_COLD := Color(0.90, 0.50, 0.46)   # cold hands: red knuckles and fingers (blood held back, then flushing)
const SKIN_NUMB := Color(0.70, 0.66, 0.72)   # near frostbite: waxy, blue-grey
const SKIN_SHADER := preload("res://world/shaders/skin.gdshader")
var _skin: Array[ShaderMaterial] = []
var cold_k := 0.0
## 0 = warm .. 0.6 = cold red .. 1 = numb (frostbite risk high).
func set_cold(k: float) -> void:
	if absf(k - cold_k) < 0.02: return
	cold_k = k
	var c := SKIN_WARM.lerp(SKIN_COLD, clampf(k / 0.6, 0.0, 1.0)) if k <= 0.6 else SKIN_COLD.lerp(SKIN_NUMB, clampf((k - 0.6) / 0.4, 0.0, 1.0))
	for m in _skin: m.set_shader_parameter("tint", c)
func _ready() -> void:
	var asset := ASSET.instantiate(); add_child(asset)
	var arm := asset.find_child("LeftHandRig" if mirrored else "HandRig",true,false)
	skeleton = arm.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	for bone in skeleton.get_bone_count(): rest_positions.append(skeleton.get_bone_pose_position(bone))
	for bone in skeleton.get_bone_count(): rest_scales.append(skeleton.get_bone_pose_scale(bone))
	bare = asset.find_child("BareHandLeft" if mirrored else "BareHand",true,false)
	glove = asset.find_child("LeatherGloveLeft" if mirrored else "LeatherGlove",true,false)
	nails = asset.find_child("NailsLeft" if mirrored else "NailsRight",true,false)
	for mesh in [bare,glove,nails]:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
			mat.cull_mode = BaseMaterial3D.CULL_BACK
			if mesh == bare:
				# snow light washed the skin to white plastic: weathered, a touch darker and matte
				# (blue snow ambient on a pale texture read grey-blue: warmer tint, light scattering under the skin,
				# and a little red light through thin fingers)
				# W8: a skin shader on the same textures, with pores + crease grain + varying roughness
				var sm := ShaderMaterial.new(); sm.shader = SKIN_SHADER
				sm.set_shader_parameter("albedo_tex", mat.albedo_texture)
				sm.set_shader_parameter("normal_tex", mat.normal_texture)
				sm.set_shader_parameter("normal_scale", mat.normal_scale if mat.normal_enabled else 0.0)
				if mat.roughness_texture != null:
					sm.set_shader_parameter("rough_tex", mat.roughness_texture)
					var ch := [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.3333, 0.3333, 0.3333, 0)]
					sm.set_shader_parameter("rough_channel", ch[clampi(int(mat.roughness_texture_channel), 0, 4)])
				sm.set_shader_parameter("tint", SKIN_WARM)
				mesh.set_surface_override_material(i, sm)
				_skin.append(sm)
				continue
			mesh.set_surface_override_material(i,mat)
	_attach_mitten()
	var player := asset.find_child("AnimationPlayer",true,false) as AnimationPlayer
	player.stop()
	for name in player.get_animation_list():
		if String(name) == "FlexCycle" or String(name) == "RESET": continue
		var animation := player.get_animation(name)
		var rotations: Array[Quaternion] = []; rotations.resize(skeleton.get_bone_count())
		for bone in skeleton.get_bone_count(): rotations[bone] = skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		for track in animation.get_track_count():
			if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D: continue
			var path := animation.track_get_path(track)
			if path.get_subname_count() == 0: continue
			var target := player.get_node(player.root_node).get_node_or_null(NodePath(path.get_concatenated_names()))
			if target != skeleton: continue
			var bone := skeleton.find_bone(path.get_subname(0))
			if bone >= 0 and animation.track_get_key_count(track) > 0: rotations[bone] = animation.track_get_key_value(track,0)
		grips[String(name)] = rotations
	var unused := asset.find_child("HandRig" if mirrored else "LeftHandRig",true,false)
	unused.queue_free()
	assert(skeleton.get_bone_count() == 17 and grips.has("Relaxed") and grips.has("Magazine"))
	set_gloved(false); pose("Relaxed")
## `tint` colours the leather shell. Its texture is a pale neutral grey, so untinted it rendered as a white
## rubber glove in the snow light (it was the "pale plastic hand" of W6, not the skin).
## The mitten shell is the leather glove with the four fingers merged into one bag (same skeleton); it is
## re-parented onto this rig's Skeleton3D and shares the glove's (tinted) material.
func _attach_mitten() -> void:
	if not ResourceLoader.exists(MITTENS): return
	var src := (load(MITTENS) as PackedScene).instantiate()
	mitten = _take_shell(src, "MittenShellLeft" if mirrored else "MittenShell")
	trigger_mitt = _take_shell(src, "TriggerMittLeft" if mirrored else "TriggerMitt")
	src.free()

func _take_shell(src: Node, nm: String) -> MeshInstance3D:
	var mi := src.find_child(nm, true, false) as MeshInstance3D
	if mi == null: return null
	var xf := mi.transform
	mi.get_parent().remove_child(mi); mi.owner = null
	skeleton.add_child(mi); mi.transform = xf; mi.skeleton = NodePath("..")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in mi.mesh.get_surface_count(): mi.set_surface_override_material(i, glove.get_surface_override_material(min(i, glove.mesh.get_surface_count() - 1)))
	mi.visible = false
	return mi


## mitts: "" (glove), "full" (mitten bag) or "trigger" (bag + free index finger).
func set_gloved(worn: bool, tint := Color(0.52, 0.38, 0.26), mitts := "") -> void:
	var shell: MeshInstance3D = (mitten if mitts == "full" else (trigger_mitt if mitts == "trigger" else null)) if worn else null
	bare.visible = not worn; nails.visible = not worn; glove.visible = worn and shell == null
	if mitten != null: mitten.visible = shell == mitten
	if trigger_mitt != null: trigger_mitt.visible = shell == trigger_mitt
	if worn and tint != _glove_tint:
		_glove_tint = tint
		for i in glove.mesh.get_surface_count():
			var m := glove.get_surface_override_material(i) as StandardMaterial3D
			if m != null: m.albedo_color = tint; m.metallic_specular = 0.3; m.roughness = 0.86
var _glove_tint := Color(1, 1, 1)
func pose(grip: String, second := "", blend := 0.0, release := 0.0) -> void:
	assert(grips.has(grip) and (second == "" or grips.has(second)),"Unknown anatomical grip")
	var first: Array = grips[grip]
	var other: Array = grips[second] if second != "" else first
	var open: Array = grips["Open"]
	var mix := clampf(blend,0,1); var relaxed := clampf(release,0,1)
	for i in skeleton.get_bone_count():
		skeleton.set_bone_pose_position(i,rest_positions[i])
		# W19m: scale too. The IK below writes whole global poses; any scale error stayed in the pose and compounded
		# every frame (index_02 reached x4800 after 100 s): Troy's brown bar growing across the pistol / hatchet.
		skeleton.set_bone_pose_scale(i,rest_scales[i])
		var rotation := (first[i] as Quaternion).slerp(other[i],mix)
		skeleton.set_bone_pose_rotation(i,rotation.slerp(open[i],relaxed))
	for mesh in [bare, glove, mitten, trigger_mitt]:
		if mesh == null: continue
		for i in mesh.mesh.get_blend_shape_count():
			var name := String(mesh.mesh.get_blend_shape_name(i))
			var weight := (1.0-mix if name == "corrective_"+grip else 0.0) + (mix if second != "" and name == "corrective_"+second else 0.0)
			mesh.set_blend_shape_value(i,weight*(1.0-relaxed))

## ---- Finger-curl grip solver. After pose(grip), close each finger (and the thumb) from Open toward
## the grip's curl - and past it - until it touches an elliptical section (a fore-end, a stock wrist):
## the hand wraps the real wood instead of a fixed, guessed fist. Section given in world space:
## centre, axis (along the gun), up (gun up), half-width hw, half-height hh.
const FINGERS := {"index": ["index_01", "index_02", "index_03"], "middle": ["middle_01", "middle_02", "middle_03"],
	"ring": ["ring_01", "ring_02", "ring_03"], "little": ["little_01", "little_02", "little_03"], "thumb": ["thumb_01", "thumb_02", "thumb_03"]}
const PAD := 0.0085          # finger half-thickness (glove adds a little)
var last_wrap: Dictionary = {}   # finger -> curl t used (debug / tests)
## ceil_k (W25 S14): a finger stops closing once a joint / tip would rise above ceil_k x hh over the centre (a support
## hand under a fore-end keeps its fingertips on the far side's lower half - they curled up over it beside the sights).
func wrap(grip: String, centre: Vector3, axis: Vector3, up: Vector3, hw: float, hh: float, fingers: Array = ["index", "middle", "ring", "little", "thumb"], max_t := 1.35, ceil_k := INF) -> void:
	var inv := skeleton.global_transform.affine_inverse()
	var c := inv * centre; var a := (inv.basis * axis).normalized(); var u := (inv.basis * up).normalized()
	u = (u - a * a.dot(u)).normalized(); var r := a.cross(u).normalized()
	var hand := skeleton.find_bone("hand")
	var hand_g := skeleton.get_bone_global_pose(hand)
	var open: Array = grips["Open"]; var g: Array = grips[grip]
	var pad := PAD + (0.003 if glove.visible else 0.0)
	last_wrap.clear()
	for f: String in fingers:
		var chain: Array = FINGERS[f]
		var ids: Array[int] = []; var logs: Array = []
		for n: String in chain:
			var b := skeleton.find_bone(n); ids.append(b)
			logs.append(((open[b] as Quaternion).inverse() * (g[b] as Quaternion)).log())
		var tip_off := (rest_positions[ids[2]] as Vector3) * 0.95   # last segment continues roughly as the one before
		var best := max_t
		var t := 0.0
		while t <= max_t + 0.001:
			var x := hand_g
			var hit := false
			for k in 3:
				var b := ids[k]
				var q := (open[b] as Quaternion) * Quaternion((logs[k] as Quaternion).x * t, (logs[k] as Quaternion).y * t, (logs[k] as Quaternion).z * t, 0.0).exp()
				x = x * Transform3D(Basis(q), rest_positions[b])
				if k > 0 and _inside(x.origin, c, r, u, hw + pad, hh + pad): hit = true
				if k > 0 and f != "thumb" and (x.origin - c).dot(u) > ceil_k * hh: hit = true
			var tip := x * tip_off
			if not hit and f != "thumb" and (tip - c).dot(u) > ceil_k * hh: hit = true
			if hit or _inside(tip, c, r, u, hw + pad, hh + pad):
				# touching before the finger has really closed = it starts inside the section (a tall
				# pistol grip): keep the authored grip curl rather than leaving it straight
				best = maxf(0.0, t - 0.04) if t >= 0.35 else 1.0
				break
			t += 0.05
		last_wrap[f] = best
		for k in 3:
			var b := ids[k]
			var lq := logs[k] as Quaternion
			skeleton.set_bone_pose_rotation(b, (open[b] as Quaternion) * Quaternion(lq.x * best, lq.y * best, lq.z * best, 0.0).exp())

func _inside(p: Vector3, c: Vector3, r: Vector3, u: Vector3, hw: float, hh: float) -> bool:
	var d := p - c
	var x := d.dot(r) / hw; var y := d.dot(u) / hh
	return x * x + y * y < 1.0


## Place a digit's last joint on a weapon landmark with a controlled direction of bend.
func aim_digit(digit: String, target_world: Vector3, bend_world: Vector3, weight := 1.0) -> void:
	var chain: Array = FINGERS[digit]
	var a := skeleton.find_bone(chain[0])
	var b := skeleton.find_bone(chain[1])
	var c := skeleton.find_bone(chain[2])
	var inv := skeleton.global_transform.affine_inverse()
	var base := skeleton.get_bone_global_pose(a)
	var mid := skeleton.get_bone_global_pose(b)
	var tip := skeleton.get_bone_global_pose(c)
	var l1 := base.origin.distance_to(mid.origin)
	var l2 := mid.origin.distance_to(tip.origin)
	var toward := tip.origin.lerp(inv * target_world, weight) - base.origin
	if toward.length_squared() < 0.0000001: return
	var axis := toward.normalized()
	var distance := clampf(toward.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var guide := (inv.basis * bend_world).slide(axis).normalized()
	if guide.length_squared() < 0.01: return
	var along := (l1 * l1 - l2 * l2 + distance * distance) / (2.0 * distance)
	var elbow := base.origin + axis * along + guide * sqrt(maxf(0.0, l1 * l1 - along * along))
	var target := base.origin + axis * distance
	var turn := _arc((mid.origin - base.origin), (elbow - base.origin))
	skeleton.set_bone_global_pose(a, Transform3D(Basis(turn) * base.basis, base.origin))
	mid = skeleton.get_bone_global_pose(b)
	tip = skeleton.get_bone_global_pose(c)
	turn = _arc((tip.origin - mid.origin), (target - mid.origin))
	skeleton.set_bone_global_pose(b, Transform3D(Basis(turn) * mid.basis, mid.origin))

## W19m: shortest-arc rotation that is always a unit quaternion (identity for degenerate input). The bare
## Quaternion(u, v) is not normalised for near-opposite / zero vectors, and Basis(q) then scales.
static func _arc(u: Vector3, v: Vector3) -> Quaternion:
	if u.length_squared() < 1e-12 or v.length_squared() < 1e-12: return Quaternion.IDENTITY
	var un := u.normalized(); var vn := v.normalized()
	if un.dot(vn) < -0.9999: return Quaternion(un.cross(Vector3.UP if absf(un.y) < 0.9 else Vector3.RIGHT).normalized(), PI)
	var q := Quaternion(un, vn)
	return q.normalized() if q.is_finite() else Quaternion.IDENTITY

## Direction (global) the forearm would point if the wrist were straight for the current hand-bone pose: the hand
## bone's frame with its rest offset to the forearm removed, -Y (bones run elbow -> wrist). The arm solve keeps the
## real elbow close to this. Call after pose() and before align_forearm().
func neutral_elbow_dir() -> Vector3:
	var hb := skeleton.find_bone("hand")
	var fb := skeleton.get_bone_global_pose(hb).basis.orthonormalized() * skeleton.get_bone_rest(hb).basis.orthonormalized().inverse()
	return (skeleton.global_basis.orthonormalized() * (fb * Vector3.DOWN)).normalized()


## Neutral-forearm frame (global basis) for decomposing a wrist bend into its two axes.
func neutral_forearm_basis() -> Basis:
	var hb := skeleton.find_bone("hand")
	var fb := skeleton.get_bone_global_pose(hb).basis.orthonormalized() * skeleton.get_bone_rest(hb).basis.orthonormalized().inverse()
	return skeleton.global_basis.orthonormalized() * fb


## Bend the independent forearm toward the sleeve without moving finger contact.
func align_forearm(elbow_local: Vector3) -> void:
	var forearm := skeleton.find_bone("forearm")
	var wrist := skeleton.find_bone("hand")
	var hand_global := skeleton.get_bone_global_pose(wrist)
	# from the forearm's *current* direction (BACK at rest, turned by the grip pose), not always from BACK: a grip
	# that rotates the forearm left the skin forearm pointing off to the side of its sleeve (H1)
	var rest_g := skeleton.get_bone_global_rest(forearm).basis.orthonormalized()
	var cur_g := skeleton.get_bone_global_pose(forearm).basis.orthonormalized()
	var cur := ((cur_g * rest_g.inverse()) * Vector3.BACK).normalized()
	var turn := Transform3D(Basis(_arc(cur,elbow_local)),Vector3.ZERO)
	skeleton.set_bone_global_pose(forearm,turn*skeleton.get_bone_global_pose(forearm))
	skeleton.set_bone_global_pose(wrist,hand_global)
