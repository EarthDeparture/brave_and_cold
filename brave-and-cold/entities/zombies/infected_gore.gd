class_name InfectedGore
extends RefCounted
## W21 P5 (Reduced gore - Troy): what a hit on an infected shows. No gibs, no dismemberment.
##  - entry: a small dark spurt back toward the shooter;
##  - a wound mark ON the body where the bullet / blade went in (a decal riding the hit bone, actor layer only);
##  - through-and-through (every headshot; heavy calibre body shots): an exit mist thrown along the shot, droplets,
##    an exit wound, and splatter on the snow behind;
##  - drops on the snow under it; a pool spreads under the body once it lies still (InfectedGore.pool).
##  - sound: a wet slap on the body, a hard crack on the head.
const MAX_WOUNDS := 6
const EXIT_DMG := 80.0      # body shots at or over this go through (rifle class)
static var _dot: Texture2D
static var _splats: Array[Texture2D] = []

static func _soft_dot() -> Texture2D:
	if _dot != null: return _dot
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 1.6))
	_dot = ImageTexture.create_from_image(img)
	return _dot

static func _splat(i: int) -> Texture2D:
	while _splats.size() < 4: _splats.append(AnimalTracks._make_blood(_splats.size() + 11))
	return _splats[i % 4]

## One spray burst. dir: main throw; spread deg; v: speed range; size m; n particles; alpha.
static func _spray(world: Node, at: Vector3, dir: Vector3, spread: float, v: Vector2, size: Vector2, n: int, alpha: float, life: float, grav: float) -> void:
	var ps := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL   # lit: unshaded blood glowed crimson in the shade
	m.roughness = 0.6
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	m.disable_receive_shadows = true
	q.material = m
	ps.mesh = q
	ps.amount = n; ps.one_shot = true; ps.explosiveness = 0.95; ps.lifetime = life
	ps.local_coords = false
	ps.direction = Vector3(0, 0, -1); ps.spread = spread
	ps.initial_velocity_min = v.x; ps.initial_velocity_max = v.y
	ps.damping_min = 0.8; ps.damping_max = 2.0
	ps.gravity = Vector3(0, -grav, 0)
	ps.scale_amount_min = size.x; ps.scale_amount_max = size.y
	var sc := Curve.new(); sc.add_point(Vector2(0, 0.6)); sc.add_point(Vector2(0.25, 1.0)); sc.add_point(Vector2(1, 1.3)); ps.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(0.20, 0.008, 0.012, alpha)); g.set_color(1, Color(0.10, 0.0, 0.005, 0.0))
	ps.color_ramp = g
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ps)
	var fwd := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	ps.global_transform = Transform3D(Basis.looking_at(fwd, up), at)
	ps.emitting = true
	ps.finished.connect(ps.queue_free)

## A wound mark on the body: a decal riding the hit bone, painting only actors (layer 2).
static func wound(z: Node3D, part: String, at: Vector3, dir: Vector3, size: float) -> void:
	var sk = z.get("_skin")
	if not (sk is Skeleton3D) or part == "": return
	var skel := sk as Skeleton3D
	if skel.find_bone(part) < 0: return
	var holder: Node3D = skel.get_node_or_null("Wounds_" + part.replace(".", "_"))
	if holder == null:
		var ba := BoneAttachment3D.new(); ba.name = "Wounds_" + part.replace(".", "_"); ba.bone_name = part
		skel.add_child(ba); holder = ba
	var all: Array = []
	for c in skel.get_children():
		if c is BoneAttachment3D and String(c.name).begins_with("Wounds_"):
			for d in c.get_children(): all.append(d)
	if all.size() >= MAX_WOUNDS: (all[0] as Node).queue_free()
	var dc := Decal.new()
	dc.texture_albedo = _splat(randi())
	dc.size = Vector3(size, 0.10, size)   # shallow: a deep box painted the far side of the skull too
	dc.cull_mask = 2            # Zombie.ACTOR_LAYER: on the body, never the snow behind it
	dc.albedo_mix = 1.0
	dc.upper_fade = 0.15; dc.lower_fade = 0.15
	dc.normal_fade = 0.35       # not smeared along surfaces seen edge-on
	holder.add_child(dc)
	# project along the shot: the decal looks down its -Y, so +Y points back at the shooter
	var y := -dir.normalized()
	var x := y.cross(Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT).normalized().rotated(y, randf() * TAU)
	dc.global_transform = Transform3D(Basis(x, y, x.cross(y)), at)

## Blood on the ground at (x, z) near `at` (the snow / floor log handles placement and fading).
static func ground(world: Node, at: Vector3, size: float) -> void:
	var y := at.y
	if world.has_method("_ground_y"): y = float(world.call("_ground_y", at.x, at.z))
	Carcass.blood(world, Vector3(at.x, y, at.z), size)

## The hit: zone, point, shot direction (unit), damage, melee? killed?
static func impact(world: Node, z: Node3D, point: Vector3, dir: Vector3, zone: String, part: String, dmg: float, melee: bool) -> void:
	if world == null or z == null: return
	var d := dir.normalized() if dir.length() > 0.01 else (point - (world.get("player") as Node3D).global_position).normalized()
	var head := zone == "head"
	var through := not melee and (head or dmg >= EXIT_DMG)
	# entry: a short dark spurt back toward the shooter
	_spray(world, point - d * 0.02, -d + Vector3(0, 0.25, 0), 40.0, Vector2(0.6, 1.8), Vector2(0.012, 0.035), 10 if not head else 14, 0.9, 0.45, 6.0)
	wound(z, part, point, d, 0.10 if head else (0.10 if melee else 0.08))
	if through:
		var exit_at := point + d * (0.16 if head else 0.28)
		# exit mist thrown along the shot + heavier droplets
		# a fine mist cone (not a disc: low damping, wide-ish cone) and heavier droplets that arc down to the snow
		_spray(world, exit_at, d, 22.0 if head else 26.0, Vector2(2.0, 6.0), Vector2(0.03, 0.09) if head else Vector2(0.025, 0.06), 46 if head else 22, 0.42, 0.5, 1.5)
		_spray(world, exit_at, d + Vector3(0, 0.15, 0), 26.0, Vector2(1.5, 4.5), Vector2(0.008, 0.02), 24 if head else 10, 1.0, 0.9, 9.8)
		wound(z, part, exit_at - d * 0.04, -d, 0.12 if head else 0.10)
		# the snow behind takes it
		for k in (3 if head else 1):
			var dd := 0.8 + k * 0.7 + randf() * 0.5
			ground(world, exit_at + d * dd, (0.95 if head else 0.5) - k * 0.2)
	# drops under it
	ground(world, point + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)), 0.3 if not head else 0.4)
	var au = world.get("audio")
	if au != null and au.has_method("play_at"):
		if head and not melee: au.play_at("headcrack", point, 1.0, randf_range(0.92, 1.08), 9.0, 90.0)
		else: au.play_at("fleshhit", point, -2.0, randf_range(0.85, 1.15), 8.0, 70.0)

## The pool that spreads under a body once it lies still.
static func pool(world: Node, at: Vector3, size: float) -> void:
	ground(world, at, size)
