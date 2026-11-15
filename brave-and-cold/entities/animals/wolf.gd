class_name Wolf
extends Node3D
## Timber wolf: wander -> (hears noise | sees player) -> alert -> chase -> bite. Slowed by snow depth (less than zombies), uses trampled trails.
## Procedural leg/tail animation on the segmented model.

enum State { WANDER, INVESTIGATE, ALERT, CHASE, RETREAT }
signal attacked   # for GameAudio
signal damaged
signal died
signal growled   # A6: a wolf over its kill warning you off (GameAudio)

var WALK_SPEED := 1.6
var TROT_SPEED := 3.4
var RUN_SPEED := 8.0
var SIGHT_RANGE := 32.0
const SIGHT_FOV_DOT := 0.35  # cos of half-FOV (~70 deg)
var ALERT_TIME := 1.2
var BITE_RANGE := 1.6
var BITE_DAMAGE := 12.0
var BITE_COOLDOWN := 1.3
var GIVE_UP_DIST := 70.0

var model_path := "res://assets/models/animals/wolf_rig.glb"   # R7: skinned + authored clips (bear: legacy parts)
## R7 wolf v3 (tools/blender/gen_wolf_rig.py + wolf_anim.py): one skinned mesh, 30 bones, 13 clips. Locomotion
## clips are authored for these body speeds at 1x (planted-foot IK) and are time-scaled to speed_now.
var CLIP_SPEED := {"walk": 0.85, "stalk": 0.25, "trot": 2.28, "gallop": 5.83}   # per animal (Bear overrides)
## Yaw rate (rad/s) the turn_l / turn_r clips are authored for (wolf_anim.turn_rate): each planted paw is swept round
## the pivot by exactly the body yaw, so played at |yaw rate| / turn_w the paws stay fixed on the snow. Per animal.
var turn_w := 0.81
const LOOP_CLIPS := ["idle", "turn_l", "turn_r", "sniff", "walk", "stalk", "trot", "gallop", "growl", "feed"]
## hit-zone limbs ride the bones (names kept for HitZones.LIMBS): node -> bone
var RIG_LIMBS := {"wolf_leg_fl": "forearm.L", "wolf_leg_fr": "forearm.R", "wolf_leg_bl": "shin.L",
	"wolf_leg_br": "shin.R", "wolf_head": "head"}
## The drawn snow surface sits ~6 cm above terrain.data.get_height(): paws planted at the data height were buried
## and showed through as pale "socks" (A/B: lifted 8 cm they are clean). Measured, not a guess - see capture_wolf_v3.
const FOOT_LIFT := 0.06
const TEX_GAIN := 2.0
const TURN_STEP := 0.7
var tex_gain := TEX_GAIN   # Bear: its black coat is lit by the same gain
var gallop_at := 4.4      # speed (m/s) above which the run clip is the gallop
var lunge_d := 0.55       # the lunge clip ends this far forward (m): the node moves there when it ends (no snap-back)
var _once_clip := ""   # TLD refs: near-black coat, but the blue-grey mottle and form still read in daylight
var rigged := false
var anim: AnimationPlayer
var skel: Skeleton3D
var clip := ""
var _once_t := 0.0
var part_prefix := "wolf"
var death_msg := "Mauled by a wolf"
var body_radius := 0.4
var struggle_gain := 0.14
var _struggle_cd := 0.0
var _tick := 0.0
var terrain: Terrain3D
var snow: SnowField
var player: Player
var forest: ForestScatter
var cabins: Array = []
var state: State = State.WANDER
var _dazzle_t := 0.0
var speed_now := 0.0
var bites := 0
var hp := 40.0
var dead := false
var _dead_t := 0.0
var _carcass: Node3D = null
var _feed_t := 0.0
var _eaten := 0                 # portions eaten at this kill
var _sated_t := 0.0             # > 0: fed, ignores carcasses (real seconds)
var _bleed_t := 0.0             # > 0: wounded, drips blood as it moves
var _blood_d := 0.0
var _model_root: Node3D
## A6 food web 3: a wolf defends its kill (TLD). Under 30 m it stands over it and growls; under 15 m it bluff-charges
## and goes back; stay close after that (or come within 6 m) and it attacks. A lit torch within 10 m or a flare makes it
## flee and abandon the kill for 5 min - the meat is yours. Several wolves at one kill take turns: one feeds, the
## others circle at ~8 m and swap after each portion.
static var player_torch := false   # a burning torch in hand (GameWorld): wolves give it room
const DEFEND_R := 30.0
const BLUFF_R := 15.0
const TORCH_R := 10.0
var defending := false
var growls := 0
var bluffs := 0
var abandons := 0
var _growl_cd := 0.0
var _bluff_t := 0.0                # > 0 charging, < 0 trotting back to the kill
var _bluff_cd := 0.0
var _close_t := 0.0
var _avoid: Node3D = null          # a kill it was driven off
var _avoid_t := 0.0
var _yield_t := 0.0                # just ate a portion with others waiting: let one of them in
var circling := false
const FEED_PORTION_S := 10.0    # a wolf tears off one meat portion every ~10 s at a kill
var sate_portions := 2          # a wolf eats ~2 portions (a bear more) and leaves the rest
var _scent_t := 0.0
var _target := Vector3.ZERO
var _state_t := 0.0
var _bite_cd := 0.0
var _phase := 0.0
var _stuck_t := 0.0
var _legs: Dictionary = {}
var _lows: Dictionary = {}   # X2: lower leg (knee / hock down), child of each leg, bends in the gait
var _tail: Node3D
var _body: Node3D
var _rng := RandomNumberGenerator.new()


func setup(t: Terrain3D, s: SnowField, p: Player, f: ForestScatter, cbs: Array, bus: NoiseBus, seed_value: int) -> void:
	terrain = t
	snow = s
	player = p
	forest = f
	cabins = cbs
	_rng.seed = seed_value
	bus.noise.connect(_on_noise)
	var model := (load(model_path) as PackedScene).instantiate()
	add_child(model)
	_model_root = model
	var mat := fur_material(1.6 if part_prefix == "bear" else 1.0)
	rigged = model_path.ends_with("_rig.glb")
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = Zombie.ACTOR_LAYER   # track decals stay on the ground
		if rigged:   # the painted diffuse already carries the strokes: the shader's strands only add a little
			var src := (mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
			if src != null and src.albedo_texture != null:
				mat.set_shader_parameter("albedo_tex", src.albedo_texture)
				mat.set_shader_parameter("use_tex", 1.0)
				mat.set_shader_parameter("strand", 0.45)
				mat.set_shader_parameter("tex_gain", tex_gain)
				mat.set_shader_parameter("rim_tint", 1.0)
				mat.set_shader_parameter("rim", 0.12)
		(mi as MeshInstance3D).material_override = mat
	if rigged:
		_setup_rig(model)
	else:
		for n in ["fl", "fr", "bl", "br"]:
			_legs[n] = model.find_child(part_prefix + "_leg_" + n, true, false)
			_lows[n] = model.find_child(part_prefix + "_leg_" + n + "_lo", true, false)
		_tail = model.find_child(part_prefix + "_tail", true, false)
		_body = model.find_child(part_prefix + "_body", true, false)
	add_to_group("hostile")
	add_to_group("wolves")   # A6: packmates at a kill take turns
	_pick_wander()


func _setup_rig(model: Node) -> void:
	(model as Node3D).position.y = FOOT_LIFT
	_last_yaw = rotation.y
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk := model.find_children("*", "Skeleton3D", true, false)
	skel = sk[0] as Skeleton3D if not sk.is_empty() else null
	if anim != null:
		for n: String in LOOP_CLIPS:
			if anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_play("idle", 0.0)
		anim.seek(_rng.randf() * 2.5, true)   # packs do not breathe in step
	if skel != null:
		for nm: String in RIG_LIMBS:
			var ba := BoneAttachment3D.new()
			ba.bone_name = RIG_LIMBS[nm]
			skel.add_child(ba)
			var limb := Node3D.new()   # limb space -Y runs down the bone (HitZones offsets are written that way)
			limb.name = nm
			limb.basis = Basis(Vector3.RIGHT, PI)
			ba.add_child(limb)


## True when the lunge's end point (lunge_d ahead) is free: the same trunk / building / road resolves as walking
## would apply leave it (almost) where it is. Otherwise the leap would end inside a tree or a wall.
func lunge_clear() -> bool:
	var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	var np := global_position + fwd * lunge_d
	var want := Vector2(np.x, np.z)
	if forest != null:
		var q := forest.resolve_trunks(np.x, np.z, body_radius)
		np.x = q.x; np.z = q.y
	for cb in cabins:
		var q2: Vector2 = cb.resolve(np.x, np.z, body_radius + 0.05)
		np.x = q2.x; np.z = q2.y
	var road_q := RoadNet.resolve_actor(np, global_position, body_radius)
	return Vector2(road_q.x, road_q.y).distance_to(want) < 0.05


func _play(n: String, blend: float = 0.25) -> void:
	if anim == null or not anim.has_animation(n):
		return
	if n != clip:
		anim.play(n, blend)
		clip = n


## A one-shot clip (lunge / hit / death / bark / howl) that the locomotion picker leaves alone until it ends.
func play_once(n: String) -> void:
	if anim == null or not anim.has_animation(n):
		return
	clip = ""
	_play(n, 0.08)
	anim.speed_scale = 1.0
	_once_clip = n
	_once_t = anim.get_animation(n).length - (0.0 if n == "lunge" else 0.08)


var _alert_shown := false
func _animate_rig(delta: float) -> void:
	if part_prefix == "bear" and anim != null:
		if state == State.ALERT and not _alert_shown and _once_t <= 0.0:
			_alert_shown = true
			play_once("stand" if _rng.randf() < 0.5 else "roar")   # rear up to look / roar, then the charge
		elif state != State.ALERT and state != State.CHASE:
			_alert_shown = false
	var guard := defending or (state == State.ALERT and speed_now < 0.5)
	defend_k = move_toward(defend_k, 1.0 if guard else 0.0, delta * (3.0 if guard else 1.5))
	if _once_t > 0.0:
		_once_t -= delta
		if _once_t <= 0.0 and _once_clip == "lunge":
			# the clip ends lunge_d forward of the node with all feet planted: move the node there and cut to the
			# idle pose in the same frame (the poses match, so nothing visibly moves)
			var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
			var np := global_position + fwd * lunge_d
			if forest != null:
				var q := forest.resolve_trunks(np.x, np.z, body_radius)
				np.x = q.x; np.z = q.y
			for cb in cabins:
				var q2: Vector2 = cb.resolve(np.x, np.z, body_radius + 0.05)
				np.x = q2.x; np.z = q2.y
			global_position = np
			clip = ""
			anim.play("idle", 0.0)
			clip = "idle"
		if _once_t <= 0.0:
			_once_clip = ""
		return
	var want := "idle"
	if is_feeding():
		want = "feed"
	elif guard:
		want = "growl"
	elif speed_now > gallop_at:
		want = "gallop"
	elif speed_now > 1.35:
		want = "trot"
	elif speed_now > 0.12:
		want = "stalk" if state == State.CHASE and speed_now < 0.7 else "walk"
	elif state == State.INVESTIGATE and _carcass == null:
		want = "sniff"
	if anim != null and not anim.has_animation(want):   # the bear has no stalk / sniff-less rigs: never keep the
		want = "walk" if speed_now > 0.12 else "idle"     # old clip running at the missing clip's speed scale
	if want == "idle" or want == "sniff":
		if absf(turn_rate) > TURN_STEP:   # turning on the spot: it pivots, paws stepping round (no sliding round)
			want = turn_clip(turn_rate)
	_play(want)
	if want.begins_with("turn_"):
		anim.speed_scale = clampf(absf(turn_rate) / turn_w, 0.6, 3.0)
	else:
		anim.speed_scale = clampf(speed_now / float(CLIP_SPEED[want]), 0.55, 2.0) if CLIP_SPEED.has(want) else 1.0
	_body_attitude(delta)


## + yaw (Godot rotation.y) is a left turn seen from above.
static func turn_clip(rate: float) -> String:
	return "turn_l" if rate > 0.0 else "turn_r"


var _last_yaw := 0.0
var turn_rate := 0.0   # rad/s, smoothed: a standing animal turning faster than TURN_STEP steps round
var lean := 0.0        # roll into turns (rad, + = leaning left)
var slope_pitch := 0.0 # nose up / down with the ground under it (rad)
## A running wolf leans into its turns and the whole body follows the slope (front paws higher going uphill), so
## it doesn't skate level across hillsides. Applied to the model root; the clips animate inside that frame.
func _body_attitude(delta: float) -> void:
	if _model_root == null:
		return
	var yaw_rate := wrapf(rotation.y - _last_yaw, -PI, PI) / maxf(delta, 0.0001)
	_last_yaw = rotation.y
	turn_rate = lerpf(turn_rate, yaw_rate, minf(1.0, delta * 10.0))
	var want_lean := clampf(yaw_rate * speed_now * 0.045, -0.24, 0.24)
	lean = lerpf(lean, want_lean, minf(1.0, delta * 6.0))
	var want_pitch := 0.0
	if terrain != null and terrain.data != null:
		var f := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)) * 0.6
		var hf: float = terrain.data.get_height(global_position + f)
		var hb: float = terrain.data.get_height(global_position - f)
		if not is_nan(hf) and not is_nan(hb):
			want_pitch = clampf(atan2(hf - hb, 1.2), -0.38, 0.38)
	slope_pitch = lerpf(slope_pitch, want_pitch, minf(1.0, delta * 8.0))
	_model_root.rotation = Vector3(slope_pitch, 0.0, lean)
	_model_root.position.y = FOOT_LIFT


static var _fur_shader: Shader
## X3: the shared fur material (strands, soft wrap, fuzz rim) for the lofted animal models; Deer uses it too.
static func fur_material(sc: float) -> ShaderMaterial:
	if _fur_shader == null: _fur_shader = load("res://world/shaders/animal_fur.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _fur_shader
	m.set_shader_parameter("noise_tex", Cabin._grain_tex())
	m.set_shader_parameter("scale", sc)
	m.set_shader_parameter("tint", Color.WHITE)
	return m


func hit(dmg: float, from: Vector3) -> void:
	if dead:
		return
	hp -= dmg
	if hp <= 0.0:
		dead = true
		died.emit()
		remove_from_group("hostile")
		add_to_group("carcasses")
		set_meta("born", Time.get_ticks_msec())
		set_meta("food_age_s",0.0)
		Carcass.blood(get_parent(), global_position, 0.9)
		speed_now = 0.0
		if rigged and anim != null:
			play_once("death")   # collapses onto its side in the clip and holds the last frame
			_once_t = 1e9
		else:
			var tw := create_tween()
			tw.tween_property(self, "rotation:z", PI / 2.0, 0.5)
		return
	damaged.emit()
	if rigged and dmg >= 4.0:
		play_once("hit")
	if dmg >= 8.0:
		_bleed_t = 90.0 + dmg * 3.0   # wounded: a blood trail to follow
	_target = from
	_set_state(State.CHASE)


func _flare_near() -> Node3D:
	for f in get_tree().get_nodes_in_group("flares"):
		var n := f as Node3D
		if n != null and n.global_position.distance_to(global_position) < Flare.REPEL_RADIUS:
			return n
	return null


func repel() -> void:
	_struggle_cd = 12.0
	_bite_cd = 3.0
	var away := global_position - player.position
	away.y = 0.0
	_target = global_position + away.normalized() * 45.0
	_set_state(State.RETREAT)


func struggle_failed() -> void:
	_struggle_cd = 5.0


func _on_noise(pos: Vector3, radius: float, source: Object) -> void:
	if source == self or state == State.CHASE or state == State.ALERT:
		return
	if global_position.distance_to(pos) <= radius:
		_carcass = null
		_target = pos
		_set_state(State.INVESTIGATE)


func _set_state(s: State) -> void:
	state = s
	_state_t = 0.0


func _pick_wander() -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(8.0, 28.0)
	_target = global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)


func _player_indoors_shut() -> bool:
	for cb in cabins:
		if cb.contains_xz(player.position.x, player.position.z) and not cb.door_open:
			return true
	return false


static var raven_kills: Array = []   # carcasses with ravens over them (AmbientLife): seen from far, followed in
const RAVEN_SIGHT := 450.0
var _give_up := 40.0
static var player_lit := false   # player's flashlight / weapon light on (GameWorld)

func _can_see_player() -> bool:
	var to := player.position - global_position
	to.y = 0.0
	var d := to.length()
	var range_m := SIGHT_RANGE * (0.55 if player.crouching else 1.0) * (1.6 if player_lit else 1.0)
	if d > range_m or _player_indoors_shut():
		return false
	var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	return d < 6.0 or fwd.dot(to / maxf(d, 0.001)) > SIGHT_FOV_DOT


## Nearest carcass with meat left whose scent reaches us.
func _smell_carcass() -> Node3D:
	var best: Node3D = null
	var bd := 1e9
	for cn in get_tree().get_nodes_in_group("carcasses"):
		var c := cn as Node3D
		if c == null or c == self or c.is_queued_for_deletion() or not Carcass.has_meat(c) or _sated_t > 0.0:
			continue
		if c == _avoid and _avoid_t > 0.0:
			continue
		var d := c.global_position.distance_to(global_position)
		if not Carcass.smelled_by(c, global_position) and not (d < RAVEN_SIGHT and raven_kills.has(c)):
			continue
		if d < bd:
			bd = d
			best = c
	return best


## Tear off one portion (shared 'scavenged' count with the ravens). The meat step is gone only when every portion
## is; a sated wolf walks off and leaves the rest for the ravens - or you.
func _eat_carcass() -> void:
	var leave := true
	if _carcass != null and is_instance_valid(_carcass):
		var sp := Carcass.species_of(_carcass)
		var full := int(Carcass.SPECIES[sp].meat_n) if Carcass.SPECIES.has(sp) else 1
		var s := Carcass.scavenged(_carcass) + 1.0
		_carcass.set_meta("scavenged", s)
		_eaten += 1
		if s >= float(full):
			var done: Dictionary = _carcass.get_meta("done", {})
			done["meat"] = true
			_carcass.set_meta("done", done)
			if Carcass.open_steps(sp, done).is_empty():
				_carcass.queue_free()
		else:
			leave = _eaten >= sate_portions
	if not leave:
		_feed_t = 0.0
		if _carcass != null and is_instance_valid(_carcass) and _others_waiting(_carcass):
			_carcass.set_meta("feeder", 0)   # a packmate's turn
			_yield_t = FEED_PORTION_S * 1.2
		return
	if _carcass != null and is_instance_valid(_carcass) and int(_carcass.get_meta("feeder", 0)) == get_instance_id():
		_carcass.set_meta("feeder", 0)
	if _eaten > 0:
		_sated_t = 600.0
	_eaten = 0
	_carcass = null
	_feed_t = 0.0
	_set_state(State.WANDER)
	_pick_wander()


func _others_waiting(c: Node3D) -> bool:
	for w in get_tree().get_nodes_in_group("wolves"):
		if w != self and is_instance_valid(w) and not w.dead and w._carcass == c and w.global_position.distance_to(c.global_position) < 15.0:
			return true
	return false


## Driven off its kill: flee from the player and leave the carcass alone for a while.
func abandon_kill() -> void:
	if _carcass != null and is_instance_valid(_carcass):
		_avoid = _carcass
		_avoid_t = 300.0
		if int(_carcass.get_meta("feeder", 0)) == get_instance_id(): _carcass.set_meta("feeder", 0)
	abandons += 1
	_carcass = null
	defending = false
	circling = false
	_bluff_t = 0.0
	var away := global_position - player.position
	away.y = 0.0
	_target = global_position + (away.normalized() if away.length() > 0.01 else Vector3.FORWARD) * 45.0
	_set_state(State.RETREAT)


## Standing over the kill with the player within DEFEND_R. Returns the speed to move at.
func _defend(delta: float, dist: float, pp: Vector3) -> float:
	if (player_torch and dist < TORCH_R) or _flare_near() != null:
		abandon_kill()
		return TROT_SPEED
	defending = true
	_growl_cd -= delta
	_bluff_cd = maxf(0.0, _bluff_cd - delta)
	if _growl_cd <= 0.0:
		_growl_cd = _rng.randf_range(2.2, 3.8)
		growls += 1
		growled.emit()
	if _bluff_t > 0.0:   # the charge: straight at you, stopping short
		_bluff_t -= delta
		_target = pp
		if dist < 6.0 or _bluff_t <= 0.0:
			_bluff_t = -2.2
		return RUN_SPEED * 0.85
	if _bluff_t < 0.0:   # back over the kill
		_bluff_t = minf(0.0, _bluff_t + delta)
		_target = _carcass.global_position
		return TROT_SPEED
	_face(pp, delta, 6.0)
	if dist < BLUFF_R:
		_close_t += delta
		if dist < 6.0 or (bluffs > 0 and _close_t > 3.0):   # you didn't back off: now it means it
			defending = false
			if int(_carcass.get_meta("feeder", 0)) == get_instance_id(): _carcass.set_meta("feeder", 0)
			_carcass = null
			_set_state(State.ALERT)
			return 0.0
		if _bluff_cd <= 0.0:
			_bluff_cd = 9.0
			_bluff_t = 1.5
			bluffs += 1
			growls += 1
			growled.emit()
	else:
		_close_t = maxf(0.0, _close_t - delta * 0.5)
	return 0.0


func is_feeding() -> bool:
	return state == State.INVESTIGATE and _carcass != null and is_instance_valid(_carcass) and speed_now < 0.3 \
		and Vector2(_carcass.global_position.x - global_position.x, _carcass.global_position.z - global_position.z).length() < 2.5


func animal_snow_mult(x: float, z: float) -> float:
	return pow(snow.zombie_speed_mult(x, z), 0.5)


## PF5 (W19o) simulation LOD: an animal past 150 m from the player thinks and animates every 4th frame (every
## 12th past 400 m) with the summed delta, its AnimationPlayer stepped by hand. 11 animals 1-1.4 km away cost 3.5 ms
## a frame at full rate (profile_airfield animals); inside 150 m (and while chasing) nothing changes.
const SIM_NEAR := 150.0
const SIM_FAR := 400.0
var _sim_acc := 0.0
var _sim_n := -1
var _anim_manual := false
var sim_ticks := 0   # tests: AI steps taken
func _process(delta: float) -> void:
	if _sim_n < 0: _sim_n = int(get_instance_id() % 12)   # stagger the ticks across frames
	var every := 1
	if player != null and not dead and state != State.CHASE:
		var dd := global_position.distance_squared_to(player.global_position)
		if player.cam != null:   # through a scope a far animal is near on screen: judge by apparent distance
			var z := clampf(player.cam.fov / 70.0, 0.05, 1.0); dd *= z * z
		every = 1 if dd < SIM_NEAR * SIM_NEAR else (4 if dd < SIM_FAR * SIM_FAR else 12)
	var manual := every > 1 and anim != null
	if manual != _anim_manual and anim != null:
		_anim_manual = manual
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if manual else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	_sim_acc += delta
	_sim_n += 1
	if _sim_n < every: return
	var dt := _sim_acc
	_sim_acc = 0.0; _sim_n = 0
	_sim(dt)
	sim_ticks += 1
	if _anim_manual and anim != null and is_instance_valid(anim): anim.advance(dt)


func _sim(delta: float) -> void:
	if terrain == null or terrain.data == null or player == null:
		return
	if dead:
		_dead_t += delta
		if _dead_t > 900.0:
			queue_free()
		return
	_state_t += delta
	_sated_t = maxf(0.0, _sated_t - delta)
	_avoid_t = maxf(0.0, _avoid_t - delta)
	_yield_t = maxf(0.0, _yield_t - delta)
	if _bleed_t > 0.0:
		_bleed_t -= delta
		_blood_d += speed_now * delta
		if _blood_d > _rng.randf_range(1.8, 3.5):
			_blood_d = 0.0
			Carcass.blood(get_parent(), global_position, _rng.randf_range(0.14, 0.26))
	_bite_cd = maxf(0.0, _bite_cd - delta)
	_struggle_cd = maxf(0.0, _struggle_cd - delta)
	var fl := _flare_near()
	if fl != null and _carcass != null:
		abandon_kill()
	if fl != null:
		var away := global_position - fl.global_position
		away.y = 0.0
		_target = global_position + away.normalized() * 40.0
		if state != State.RETREAT:
			_set_state(State.RETREAT)
		if player.struggling and player.struggle_by == self:
			player.struggling = false
		_state_t = minf(_state_t, 6.0)
	var pp := player.position
	var dist := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
	var want_speed := 0.0
	match state:
		State.WANDER:
			if _can_see_player():
				_set_state(State.ALERT)
			else:
				_scent_t -= delta
				if _scent_t <= 0.0:
					_scent_t = 1.5
					var sc := _smell_carcass()
					if sc != null:
						_carcass = sc
						_feed_t = 0.0
						_target = sc.global_position
						_give_up = 40.0 + sc.global_position.distance_to(global_position) / TROT_SPEED
						_set_state(State.INVESTIGATE)
				var dd := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
				if dd < 1.5 or _state_t > 14.0:
					if _state_t > 4.0:
						_pick_wander()
						_state_t = 0.0
					want_speed = 0.0
				else:
					want_speed = WALK_SPEED
		State.INVESTIGATE:
			var kill_ok := _carcass != null and is_instance_valid(_carcass) and not _carcass.is_queued_for_deletion() and Carcass.has_meat(_carcass)
			var kcd := 1e9
			if kill_ok:
				kcd = Vector2(_carcass.global_position.x - global_position.x, _carcass.global_position.z - global_position.z).length()
			if kill_ok and kcd < 11.0 and dist < DEFEND_R:
				want_speed = _defend(delta, dist, pp)
			elif _can_see_player():
				defending = false
				_set_state(State.ALERT)
			elif kill_ok:
				defending = false
				var cd := kcd
				var fid := int(_carcass.get_meta("feeder", 0))
				var fw = instance_from_id(fid) if fid != 0 else null
				var other_feeding: bool = fw != null and fw != self and is_instance_valid(fw) and not fw.dead and fw._carcass == _carcass
				if cd < 11.0 and (other_feeding or _yield_t > 0.0):   # a packmate is eating: circle and wait
					circling = true
					var a := _state_t * 0.22 + float(get_instance_id() % 628) * 0.01
					_target = _carcass.global_position + Vector3(cos(a), 0, sin(a)) * 8.0
					want_speed = WALK_SPEED
					_give_up = _state_t + 40.0   # waiting its turn is not giving up
				elif cd < 2.5:
					circling = false
					if fid == 0 or not other_feeding: _carcass.set_meta("feeder", get_instance_id())
					_target = _carcass.global_position
					want_speed = 0.0
					_feed_t += delta
					if _feed_t > FEED_PORTION_S:
						_eat_carcass()
				else:
					want_speed = TROT_SPEED
					circling = false
					_target = _carcass.global_position   # (a circling packmate's turn: in to the kill)
					if _state_t > _give_up:
						_carcass = null
						_set_state(State.WANDER)
						_pick_wander()
			else:
				_carcass = null
				var dd := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
				want_speed = TROT_SPEED
				if dd < 3.0 or _state_t > 12.0:
					_set_state(State.WANDER)
					_pick_wander()
		State.ALERT:
			_face(pp, delta, 8.0)
			if _state_t >= ALERT_TIME:
				_set_state(State.CHASE)
		State.CHASE:
			_target = pp
			want_speed = RUN_SPEED
			# a light held in its eyes under 15 m: the wolf checks, slows and weaves - wary, not scared off
			if player_lit and dist < 15.0 and dist > BITE_RANGE:
				var look := -player.cam.global_basis.z
				var to_me := (global_position + Vector3.UP * 0.5 - player.cam.global_position).normalized()
				if look.dot(to_me) > 0.975:
					_dazzle_t += delta
					# side-steps out of the beam at its range, then circles in (wolves are wary of a light, not scared off)
					var away := global_position - pp; away.y = 0.0; away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
					var perp := Vector3(-away.z, 0.0, away.x) * (1.0 if sin(_state_t * 0.8 + float(get_instance_id() % 7)) >= 0.0 else -1.0)
					want_speed = WALK_SPEED * (1.0 if _dazzle_t < 1.5 else 1.6)
					_target = global_position + perp * 3.0 - away * (0.0 if _dazzle_t < 1.5 else 1.2)
				else:
					_dazzle_t = maxf(0.0, _dazzle_t - delta)
			if dist < BITE_RANGE and absf(pp.y - global_position.y - 1.0) < 2.5:
				want_speed = 0.0
				_face(pp, delta, 12.0, true)
				if player.struggling and player.struggle_by == self:
					_tick -= delta
					if _tick <= 0.0:
						_tick = 1.3
						player.hurt(BITE_DAMAGE * 0.3, death_msg)
				elif _bite_cd <= 0.0:
					_bite_cd = BITE_COOLDOWN
					bites += 1
					attacked.emit()
					if rigged:   # the leap only where there is room (a trunk / wall / road edge in the way: a snap in place)
						play_once("lunge" if lunge_clear() else "growl")
					if not player.struggling and _struggle_cd <= 0.0 and not player.dead:
						player.start_struggle(self, struggle_gain)
						_tick = 1.3
					player.hurt(BITE_DAMAGE, death_msg)
					player.injury.wound(0.6, 0.08)
			if dist > GIVE_UP_DIST or (_state_t > 25.0 and dist > 35.0) or _stuck_t > 6.0:
				_set_state(State.RETREAT)
				var away := (global_position - pp)
				away.y = 0.0
				_target = global_position + away.normalized() * 40.0
				_stuck_t = 0.0
		State.RETREAT:
			want_speed = TROT_SPEED
			if _state_t > 10.0:
				_set_state(State.WANDER)
				_pick_wander()
	_move(want_speed, delta)
	_animate(delta)


## Standing (or nearly), the body may not swing faster than the turn clips can step it round: above
## turn_w x STAND_TURN_X the paws would slide (and 6+ steps a second reads as frantic). urgent (biting range) lets it
## use the clip's full range. Moving, the locomotion clips + lean carry the turn and there is no cap.
const STAND_TURN_X := 2.5
const STAND_TURN_SPEED := 0.12   # = the speed below which the idle / turn clips play (the cap is for them)


func _face(p: Vector3, delta: float, rate: float, urgent := false) -> void:
	var d := p - global_position
	var step := wrapf(atan2(-d.x, -d.z) - rotation.y, -PI, PI) * minf(1.0, delta * rate)
	if speed_now < STAND_TURN_SPEED and rigged:
		var cap := turn_w * (3.0 if urgent else STAND_TURN_X) * delta
		step = clampf(step, -cap, cap)
	rotation.y += step


func _move(want: float, delta: float) -> void:
	var pos := global_position
	var mult := animal_snow_mult(pos.x, pos.z)
	speed_now = lerpf(speed_now, want * mult, minf(1.0, delta * 6.0))
	if speed_now > 0.05:
		var d := _target - pos
		d.y = 0.0
		if d.length() > 0.05:
			_face(_target, delta, 7.0)
			var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
			var step := fwd * speed_now * delta
			var np := pos + step
			np.y = pos.y
			var before := Vector2(np.x, np.z)
			if forest != null:
				var q := forest.resolve_trunks(np.x, np.z, body_radius)
				np.x = q.x
				np.z = q.y
			for cb in cabins:
				var q2: Vector2 = cb.resolve(np.x, np.z, body_radius + 0.05)
				np.x = q2.x
				np.z = q2.y
			var road_q:=RoadNet.resolve_actor(np,pos,body_radius)
			np.x=road_q.x;np.z=road_q.y
			if state == State.CHASE and Vector2(np.x, np.z).distance_to(before) > step.length() * 0.6:
				_stuck_t += delta
			else:
				_stuck_t = maxf(0.0, _stuck_t - delta)
			pos = np
	var h: float = RoadNet.lift(IceField.lift(terrain.data.get_height(Vector3(pos.x, 0.0, pos.z)), pos.x, pos.z),pos.x,pos.z,pos.y)
	if not is_nan(h):
		pos.y = lerpf(pos.y, h, minf(1.0, delta * 14.0))
	global_position = pos


var defend_k := 0.0   # W6: 0..1 how far into the guarding stance (head low, braced, tail out stiff)
func _animate(delta: float) -> void:
	if rigged:
		if anim != null: _animate_rig(delta)
		return
	_phase += delta * speed_now * 3.2
	var amp := clampf(speed_now / RUN_SPEED, 0.0, 1.0) * 0.5 + (0.2 if speed_now > 0.1 else 0.0)   # X2: the knees carry the stride now
	var guard := defending or (state == State.ALERT and speed_now < 0.5)
	defend_k = move_toward(defend_k, 1.0 if guard else 0.0, delta * (3.0 if guard else 1.5))
	var dk := defend_k * defend_k * (3.0 - 2.0 * defend_k)
	amp *= 1.0 - 0.45 * dk   # the bluff charge is stiff-legged: short hard strides
	var s := sin(_phase) * amp
	if _legs.get("fl") != null:   # braced: forelegs planted forward, hind legs set back under the crouch
		(_legs["fl"] as Node3D).rotation.x = s + 0.24 * dk
		(_legs["br"] as Node3D).rotation.x = s - 0.2 * dk
		(_legs["fr"] as Node3D).rotation.x = -s + 0.24 * dk
		(_legs["bl"] as Node3D).rotation.x = -s - 0.2 * dk
		_bend_lows(_phase, amp, dk)
	if _tail != null:   # hanging and swaying -> held straight out behind, rigid
		var t_relaxed := -0.15 + sin(_phase * 0.5) * 0.06 - (0.35 if state == State.CHASE else 0.0)
		_tail.rotation.x = lerpf(t_relaxed, -0.85 + sin(_t_snarl() * 31.0) * 0.015, dk)
	if _body != null:   # a low growl's tremor through the body
		_body.position.y = absf(sin(_phase)) * 0.04 * amp + sin(_t_snarl() * 38.0) * 0.004 * dk
	if _model_root != null:   # feeding: nose down at the kill, tugging; guarding: head and shoulders dropped
		var feed := is_feeding() and dk < 0.5
		var want := (-0.20 + sin(_state_t * 5.0) * 0.05) if feed else -0.13 * dk
		_model_root.rotation.x = lerpf(_model_root.rotation.x, want, minf(1.0, delta * 4.0))
		_model_root.position.y = lerpf(_model_root.position.y, -0.07 * dk, minf(1.0, delta * 4.0))


## X2: the knee folds the foot back while the leg swings forward (front), the hock flexes less (hind);
## planted legs stay straight. In the guarding crouch the hind hocks sit a little flexed.
func _bend_lows(ph: float, amp: float, dk: float) -> void:
	for n: String in ["fl", "fr", "bl", "br"]:
		var lo := _lows.get(n) as Node3D
		if lo == null: continue
		var p := ph if (n == "fl" or n == "br") else ph + PI
		var swing := maxf(0.0, cos(p)) * amp
		if n[0] == "f": lo.rotation.x = -1.1 * swing
		else: lo.rotation.x = 0.55 * swing + 0.12 * dk


func _t_snarl() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func is_dead() -> bool:
	return dead
