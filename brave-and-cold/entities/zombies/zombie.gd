class_name Zombie
extends Node3D
## Shambler: idle wander -> hears noise / sees player -> investigate -> chase -> grab/bite. Slow by design; deep snow makes it slower still
## (SnowField.zombie_speed_mult: 100/95/75/50/30/20 %). Bashes closed cabin doors while the player is inside. Dies to melee.

enum State { IDLE, INVESTIGATE, CHASE, DEAD, SLEEP }
enum Kind { SHAMBLER, HEAVY, SLEEPER }
signal attacked   # for GameAudio: grunt from this body
signal damaged
signal died
signal limb_broke(at: Vector3)          # W21 P5d: GameAudio - the snap
signal body_fell(at: Vector3, hard: float)   # W21 P5d: GameAudio - the thud on snow / boards (0..1 how hard)

const MODEL := "res://assets/infected/detail/winter_worker_detail.glb"
## Infected v3 (gen_infected_rig.py): bulky winter civilians with authored clips (infected_anim.py). Pooled nodes pick
## a wardrobe variant from their seed. use_v3 = false restores the old worker + procedural joint drivers.
const MODEL_V3 := "res://assets/infected/v3/infected_v3_%d.glb"
const V3_VARIANTS := 4
const V3_SPEED := {"shamble": 0.78, "chase": 2.0, "sprint": 3.66, "crawl": 0.19}   # = infected_anim CLIP_SPEED (30 fps authored)
const SPRINT_FROM := 2.9     # m/s: above this a chaser plays the sprint clip (runners only reach it)
const V3_TURN_W := 0.81      # infected_anim turn_rate: yaw (rad/s) the turn_l / turn_r steps carry at 1x
const V3_TURN_STEP := 0.45   # standing and turning faster than this: it steps round (no sliding round on planted boots)
const POSTURE_FWD := -1.0     # sign of a forward bend about a spine / head bone's local X on the v3 rig (checked in test)
const V3_YAW_WALK := 1.6     # max yaw rate while walking (rad/s): a faster turn twists the planted boots over the snow
var _v3_last_yaw := 0.0
var turn_rate := 0.0
const V3_ONCE := ["attack", "hit", "death"]
const ACTOR_LAYER := 2   # visual layer for characters: decals project on layer 1 (ground, buildings) only
const V3_LOOPS := ["idle", "shamble", "chase", "sprint", "bash", "dormant", "turn_l", "turn_r", "crawl", "feed"]
static var use_v3 := true
var v3 := false
var _shadow_meshes: Array[MeshInstance3D] = []
var _shadow_on := true
const SHADOW_M := 28.0   # infected cast shadows only inside this (60 shadow casters cost ~2 ms at 1080p)
var _near_cabins: Array = []   # cabins within 9 m, refreshed with the height sample (every 0.4 m of travel)
var anim: AnimationPlayer
var clip := ""
var _once_t := 0.0
const IDLE_SPEED := 0.8
const INVESTIGATE_SPEED := 1.5
const CHASE_SPEED := 2.4
const SIGHT_RANGE := 28.0       # W22b: open snow at noon (was 18: you could walk past at 20 m). The far band is slow:
                                # weight (1 - (d/r)^2)^1.5 - a walker is picked up within ~3 s out to ~22 m
const GRAB_RANGE := 1.15
const DAMAGE := 7.0
const COOLDOWN := 1.6
const DOOR_BASH_DPS := 10.0
const BREAK_DPS := 6.0            # vs glass / planks at a window
const VAULT_S := 1.4
const CORPSE_LIFE_S := 300.0
# feeding (v3, PZ eaters): an idle infected that smells a kill shambles over, kneels and feeds - distracted (sight
# notices at FEED_NOTICE x the rate, quiet noises are missed), tearing a portion off every FEED_BITE_S
const FEED_SCAN_S := 2.0
const FEED_BITE_S := 20.0
const FEED_SATE := 3             # portions before it gets up and wanders off
const FEED_REACH := 0.62         # knees this far from the kill (the feed clip's hands grip 0.62 m ahead)
const FEED_NOTICE := 0.35
const FEED_SMELL_MAX := 45.0
var feeding := false
var _feed: Node3D = null
var _feed_scan := 0.0
var _feed_bite := 0.0
var _feed_n := 0
var _feed_walk := 0.0
var _sated := 0.0

static var night_factor := 0.0
static var sight_vis := 1.0          # W22: weather on their eyes (1 clear .. 0.45 whiteout); GameWorld sets it
static var player_lit := false     # player's flashlight / weapon light on: seen from far, even at night
## A5 stealth: noticing is gradual. GameWorld sets these once a frame.
static var player_vis := 1.0       # how noticeable the player's movement is: still 0.35 .. crouch-walk 0.6 .. walk 1 .. sprint 2
static var fire_lit := false       # the player stands within 8 m of a burning fire at night: lit up like a stage
static var aurora := 0.0           # aurora strength: a bright aurora night is less dark
static var indoor_dark := false    # inside a building at night with no light: hard to pick out
const NOTICE_RATE := 1.6           # awareness / s at full sight weight and player_vis 1
const SUSPICIOUS := 0.35           # stop, turn, groan, go and look
const AWARE_DECAY := 0.15          # / s while unseen
const POINT_BLANK := 2.5           # closer than this: noticed at once
const ROUSE_R := 15.0              # W22: a chase pulls in the idle ones this close
static var ambient_c := 0.0       # cold stiffens them: slower below -24 C, idle ones freeze solid below -32 C
static var _mats: Array[StandardMaterial3D] = []     # shared tints (batching) instead of one material per zombie
static var _scw_frame := -1
static var _scw_val = null
static var _scw_any = null
static var climbers: Array = []   # W19g: height-aware structures infected can climb (OutpostTower.route_climb)
var _climb: Node3D = null          # the one it is on right now
var _bash_t := 0.0
const AI_EVERY_NEAR := 2                              # 20-60 m: brain+move every 2nd frame
const AI_EVERY_FAR := 6                               # > 60 m: every 6th frame
const GROUND_GAIT_M:=20.0 # precise sole contact where encounter detail is visible

var terrain: Terrain3D
var snow: SnowField
var player: Player
var forest: ForestScatter
var cabins: Array = []
var state: State = State.IDLE
var hp := 100.0
var from_pop := false           # owned by Population (may be parked when far)
var kind := 0                   # Kind: heavy = 160 hp, bigger, breaks barriers twice as fast, slower
var crawling := false           # both legs broken: slow, low, small sight
## W21 damage model (InfectedBody zones). The body pool hp (160-220, seeded per individual; heavies x1.35) never
## drops from full in one non-head hit - only the brain stops them for good. Legs / arms keep their own hp.
const HP_MIN := 160.0
const HP_MAX := 220.0
const LEG_HP := 70.0
const ARM_HP := 45.0
const NECK_DROP_P := 0.30
var hp_max := 190.0
var leg_hp: Array[float] = [LEG_HP, LEG_HP]   # L, R
var arm_hp: Array[float] = [ARM_HP, ARM_HP]
var legs_broken := 0
var arms_broken := 0
var last_hit := {}                            # {zone, part, point, dir, t} of the last hit (wounds / ragdoll impulse)
var _body_rng := RandomNumberGenerator.new()  # W21: own stream (the life _rng drives gait / coat / wander)
var death_speed := 0.0
## W21 P3: who this one is on its feet (own RNG stream, seeded per life). Chase classes: shambler-chaser 78 %,
## lurcher 20 %, runner 2 % (bursts of 6-10 s, then a 25 % slower spell while it gets its wind back... or not).
enum Gait { SHAMBLER, LURCHER, RUNNER }
const RUNNER_P := 0.02
const LURCHER_P := 0.20
var gait_class: Gait = Gait.SHAMBLER
var walk_speed := IDLE_SPEED          # wander / feed walk, 0.55-1.05 m/s
var chase_top := CHASE_SPEED          # class speed: 1.4-2.1 / 2.2-2.8 / 3.2-3.6
var react_s := 0.6                    # 0.2-1.5 s from noticing to setting off
var turn_mult := 1.0                  # 0.75-1.0 of what the boots allow
var _react_t := 0.0
var _burst_t := 0.0                   # runner: seconds of sprint left in this burst
var _wind_t := 0.0                    # runner: seconds still winded (25 % slower)
var _loco_rng := RandomNumberGenerator.new()
## W21 P3 posture layer (additive over the clip, written right after each clip advance so it never compounds):
var lean := 0.0          # rad forward over spine2 / chest (0-14 deg)
var head_tilt := 0.0     # rad roll of the head (+-11 deg)
var head_droop := 0.0    # rad head hung forward (0-12 deg)
var dangle_arm := -1     # 0 L / 1 R: that arm hangs dead and swings (25 %), -1 none
var arc_off := 0.0       # m: lateral offset it closes in on (a group arrives as a ragged arc, not a file)
var _pb := {}            # posture bone ids
var _swing_t := 0.0      # dangling-arm swing phase
var _hang := {}          # bone -> local rotation of the arm / leg in the idle clip (dangle / limp target)
var _ragdoll: InfectedRagdoll = null
var knocked := false                          # W21 P4: down in a knockdown ragdoll (then getting up)
var knockdowns := 0
var _torso_hit_t := -99.0                     # time of the last heavy torso hit (a second within 2 s knocks it down)
var _blend_from := {}                         # bone -> [pos, rot, scale] of the lying pose the get-up blends out of
var _blend_t := -1.0
var _was_limping := false
var voice_pitch := 1.0          # W21 P5d: this one's voice (0.86-1.12), from its seed
var _fell := false              # the body_fell of this fall has sounded
const GETUP_BLEND_S := 0.35
const KNOCK_DMG := 50.0
const POOL_AT_S := 3.0          # W21 P2: a near death simulating / about to (null: authored clip)
static var ragdolls_enabled := true           # tests / perf A-B
var _base_scale := 1.0
var _wake_cd := 0.0
var speed_now := 0.0
var grabs := 0
var _target := Vector3.ZERO
var _last_seen_t := 0.0
var _state_t := 0.0
var _cd := 0.0
var _stagger := 0.0
var _phase := 0.0
var _gait_speed := -1.0
var _gait:=InfectedGait.new()
var _ankle_frames:Array=[]
var _arms: Array[Node3D] = []
var _knees:Array[Node3D]=[]
var _elbows:Array[Node3D]=[]
var _attack_windup:=-1.0
var _coat_meshes:Array[MeshInstance3D]=[]
static var _coats:Array[StandardMaterial3D]=[]
var _legs: Array[Node3D] = []
var _model: Node3D
var _skin: Skeleton3D
var _skin_drivers: Dictionary = {}
var _skin_frames:Array=[]
var _spine_bone:=-1
var _head_bone:=-1
var _spine_rest:=Quaternion.IDENTITY
var _head_rest:=Quaternion.IDENTITY
static var _contact_models:Dictionary={}
var _contact_templates:Array=[]
const COLLAPSE_S:=.85
var _death_progress:=0.0
## W25 S15 (Troy: a dead infected should lie like the dormant ones before they get up). Authored death: the death
## clip's first beat (the hit, the knees going) then the get-up clip run backwards from the kneel - it goes down onto
## its front and ends in the lying pose a sleeper rises from (the death clip ended on its back, both arms raised stiff).
## A ragdoll corpse eases most of the way into that lying pose (face down: rise's first frame, face up: rise_back's)
## once it settles, so it keeps how it fell but loses the stiff / sunk limbs.
const DEATH_LEAD_S := 0.3         # the death clip's hit reaction before the fall
const DEATH_FALL_FROM := 0.5      # where in "rise" (fraction) the fall starts: on the knees
const DEATH_FALL_SPEED := 1.9     # rise is a slow, careful get-up: run back this much faster it is a collapse
const CORPSE_EASE_S := 0.9
const CORPSE_LIFT_MAX := 0.3   # most a lying corpse is lifted (a bad floor sample cannot throw it into the air)
const CORPSE_CORE_H := 0.12    # pelvis / chest / head joints over the snow at least (a sleeper: 0.16 / 0.19)
const CORPSE_EASE_K := 0.75       # how far a ragdoll corpse's limbs ease toward the lying pose (the trunk: all the way)
var _fall_on := false
var _corpse_from := {}; var _corpse_to := {}; var _corpse_t := -1.0; var _corpse_ease_k := CORPSE_EASE_K
var _corpse_core := {}   # trunk bone ids (eased fully)
var _corpse_rot0 := Vector3.ZERO; var _corpse_rot1 := Vector3.ZERO   # model tilt: from -> along the ground
var _death_start_rotation:=Vector3.ZERO
var _death_start_joints:Array[Vector3]=[]
var _death_ground_pitch:=0.0
var _death_ground_roll:=0.0
var _death_floor_cache:Dictionary={}
var _wake_tween:Tween
var _rng := RandomNumberGenerator.new()
var _dead_t := 0.0
var _id := 0
var _bus: NoiseBus
var _sense_rng := RandomNumberGenerator.new()   # W22: own stream for hearing error / attention
var _heard_at := Vector3.INF     # W22: the last sound it placed, and when: a second one near it narrows the guess
var _heard_t := -99.0
var _rouse_t := -99.0            # W22: last time this one pulled the others in (once per 8 s)
var roused_n := 0                # tests: how many it pulled in last time
var just_roused := false         # GameAudio: a low questioning groan as it is pulled along (then clears it)
var _relay_t := -1.0             # W22b: a pulled-in one passes it on after a beat (a wave through a crowd)
var _relay_hops := 0
const RELAY_R := 10.0
const RELAY_HOPS := 2
var _acc := 0.0
var _lod := 0
var _hx := 1e9
var _hz := 1e9
var _hcache := 0.0
var _mcache := 1.0
var _bo: Opening = null         # window being breached
var _bdoor := false
var _bpick_t := 99.0
var _bbld = null
var _sight_cd := 0.0
var _sight_val := 0.0
var awareness := 0.0               # 0..1: SUSPICIOUS investigates, 1 chases
var suspicious := false            # investigating something it half-saw (GameAudio groans once)
var _sus_hold := 0.0               # stands and stares a moment before walking over
var _vault_t := -1.0
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO


## Half-size (m) of a building collider's footprint: its own hx / hz (outpost interiors, outbuildings), a tile's
## size (outpost blocks), else a cabin's ~4 m. Cached per instance.
static var _bounds := {}
static func bound_of(cb: Node) -> float:
	var id := cb.get_instance_id()
	if _bounds.has(id): return _bounds[id]
	var r := 4.0
	for k in ["hx", "hz", "half_x", "half_z"]:
		var v = cb.get(k)
		if v is float or v is int: r = maxf(r, float(v))
	var sz = cb.get("size")
	if sz is Vector2: r = maxf(r, maxf(sz.x, sz.y) * 0.5)
	elif sz is Vector3: r = maxf(r, maxf(sz.x, sz.z) * 0.5)
	if cb.has_method("bound_radius"): r = maxf(r, float(cb.call("bound_radius")))
	_bounds[id] = r
	return r


func setup(t: Terrain3D, s: SnowField, p: Player, f: ForestScatter, cbs: Array, bus: NoiseBus, seed_value: int, model_path: String = MODEL) -> void:
	terrain = t
	snow = s
	player = p
	forest = f
	cabins = cbs
	_rng.seed = seed_value
	_id = seed_value
	_bus = bus
	bus.register(self)
	_init_life(seed_value)
	if model_path == MODEL and use_v3:
		_v3_vi = posmod(seed_value, V3_VARIANTS)
		var vp := MODEL_V3 % _v3_vi
		if ResourceLoader.exists(vp):
			model_path = vp
			if InfectedHitMesh.warm(vp): hit_model = vp   # W21: shots meet this mesh (InfectedHitMesh)
	_model = (load(model_path) as PackedScene).instantiate()
	add_child(_model)
	for candidate:Node in _model.find_children("*","Skeleton3D",true,false):
		_skin = candidate as Skeleton3D;break
	var clips:=_model.find_child("AnimationPlayer",true,false) as AnimationPlayer
	v3 = clips != null and clips.has_animation("shamble")
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		_shadow_meshes.append(mi)
		mi.layers = ACTOR_LAYER   # off layer 1: the track / footprint decals (cull_mask 1) painted a kneeling feeder's legs
	if v3:
		anim = clips
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # advanced by the AI tick
		for n in V3_LOOPS:   # (glTF clips import as one-shots: a crawler / turner / feeder froze after one cycle)
			if anim.has_animation(n): anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		anim.play("idle"); clip = "idle"; _v3_last_yaw = rotation.y
	elif clips!=null:clips.stop()
	if _skin!=null:_skin.reset_bone_poses()
	for mi:MeshInstance3D in _model.find_children("*","MeshInstance3D",true,false):
		if String(mi.name).contains("winter_canvas"):_coat_meshes.append(mi)
	if model_path == MODEL and _coats.is_empty() and not _coat_meshes.is_empty():
		var original:=_coat_meshes[0].mesh.surface_get_material(0) as StandardMaterial3D
		for color:Color in [Color(1,1,1),Color(.72,.87,1.12)]:
			var m:=original.duplicate() as StandardMaterial3D;m.albedo_color=color;_coats.append(m)
	_apply_coat(seed_value)
	for n in ["l", "r"]:
		_arms.append(_model.find_child("zombie_arm_" + n, true, false))
		_legs.append(_model.find_child("zombie_leg_" + n, true, false))
		_knees.append(_model.find_child("zombie_knee_"+n,true,false));_elbows.append(_model.find_child("zombie_elbow_"+n,true,false))
	if _skin != null:
		for driver:Node3D in _arms+_legs+_knees+_elbows:
			if driver != null:
				var bone := _skin.find_bone("skin_"+String(driver.name))
				if bone >= 0:_skin_drivers[bone]=driver
	_base_scale = _rng.randf_range(0.94, 1.06)
	_model.scale = Vector3.ONE * _base_scale
	_phase = _rng.randf() * TAU
	_bind_skin_drivers();_prepare_contact_samples()
	add_to_group("hostile")
	_pick_wander()


## Pool reuse (Population): reset everything per-life, no instantiate cost.
func activate(p: Vector3, seed_value: int, k: int = 0) -> void:
	for key:String in ["corpse_loot","corpse_frozen","corpse_away_s","renewal_id","managed_corpse"]:
		if has_meta(key):remove_meta(key)
	p.y=RoadNet.lift(p.y,p.x,p.z)
	global_position = p
	rotation.y = randf() * TAU
	_rng.seed = seed_value
	_id = seed_value
	_drop_ragdoll()
	_init_life(seed_value)
	if _wake_tween!=null and _wake_tween.is_valid():_wake_tween.kill()
	_dead_t=0;_death_progress=0;_death_start_joints.clear();_death_floor_cache.clear();remove_from_group("bodies")
	_fall_on=false;_corpse_t=-1.0;_corpse_from.clear();_corpse_to.clear();_corpse_ease_k=CORPSE_EASE_K
	state = State.IDLE
	speed_now = 0.0
	feeding = false; _feed = null; _sated = 0.0; _feed_scan = _rng.randf() * FEED_SCAN_S
	grabs = 0
	_state_t = 0.0
	_cd = 0.0
	_stagger = 0.0
	_acc = 0.0
	_vault_t = -1.0
	_bo = null
	_bdoor = false
	_bbld = null
	_bpick_t = 99.0
	_sight_cd = 0.0
	_sight_val = false
	_hx = 1e9
	_hz = 1e9
	_last_seen_t = 0.0
	_attack_windup=-1;_apply_coat(seed_value)
	if v3:
		_once_t = 0.0; anim.speed_scale = 1.0; anim.play("idle", 0.0); clip = "idle"; _v3_last_yaw = rotation.y; turn_rate = 0.0
	_gait_speed=-1
	_gait.reset()
	for joint:Node3D in _arms+_legs+_knees+_elbows:
		if joint!=null:joint.rotation=Vector3.ZERO
	if _skin != null:_skin.reset_bone_poses()
	_model.rotation = Vector3.ZERO
	_model.position = Vector3.ZERO
	kind = k
	crawling = false
	for lg in _legs:
		if lg != null:
			lg.visible = true
	_model.scale = Vector3.ONE * _base_scale * (1.15 if k == Kind.HEAVY else 1.0)
	if k == Kind.HEAVY:
		hp_max *= 1.35; hp = hp_max
	if k == Kind.SLEEPER:
		state = State.SLEEP
		if v3:   # the clip lies it face down in the snow (and gets it up again: "rise")
			anim.play("dormant", 0.0); clip = "dormant"; anim.seek(randf() * 3.0, true)
		else:
			_model.rotation.x = -PI / 2.0
			_model.position.y = 0.12
		_wake_cd = randf() * 0.25
	visible = true
	set_process(true)
	add_to_group("hostile")
	if _bus != null:
		_bus.register(self)
	_pick_wander()


func park() -> void:
	remove_from_group("bodies")
	for child:Node in get_children():
		if child is CorpseLootItem:remove_child(child);child.queue_free()
	if is_instance_valid(_military_pack):_military_pack.queue_free();_military_pack=null
	_drop_ragdoll()
	_release()
	_bo = null
	remove_from_group("hostile")
	if _bus != null:
		_bus.unregister(self)
	visible = false
	set_process(false)


## Mid-vault or breaching zombies stay real until they are done.
func can_park() -> bool:
	return _vault_t < 0.0 and _bo == null and state != State.DEAD


func _exit_tree() -> void:
	_drop_ragdoll()
	_release()
	if _bus != null:
		_bus.unregister(self)


## Called by NoiseBus.emit_noise for listeners already inside the radius.
func on_noise(pos: Vector3, _radius_in: float, _source: Object) -> void:
	var _radius := _radius_in
	if state == State.DEAD:
		return
	if state == State.SLEEP:
		var dd := Vector2(pos.x - global_position.x, pos.z - global_position.z).length()
		if dd < maxf(12.0, _radius * 0.25):
			_target = pos
			_wake()
		return
	# W22 hearing: sound tells WHERE only roughly - the error grows with distance (~15 %), a second sound from the
	# same place within 8 s halves it; far at the edge of its reach a quiet sound is only sometimes noticed
	var dist := global_position.distance_to(pos)
	if _radius < 100.0 and dist > _radius * 0.6 and state != State.CHASE:
		var p_notice := lerpf(1.0, 0.45, clampf((dist / _radius - 0.6) / 0.4, 0.0, 1.0))
		if _sense_rng.randf() > p_notice: return
	var now_s := Time.get_ticks_msec() / 1000.0
	var err := dist * 0.15
	if now_s - _heard_t < 8.0 and _heard_at.distance_to(pos) < maxf(6.0, dist * 0.3): err *= 0.4
	_heard_at = pos; _heard_t = now_s
	var guess := pos
	if err > 0.5:
		var a := _sense_rng.randf() * TAU
		guess += Vector3(cos(a), 0.0, sin(a)) * err * sqrt(_sense_rng.randf())
	_target = guess
	if _radius >= 100.0 and _source == player and global_position.distance_to(pos) < 40.0:
		_target = pos
		awareness = 1.0   # a gunshot this close: it knows exactly where you are
		suspicious = false
		_last_seen_t = 0.0
		_set_state(State.CHASE)
		return
	if feeding and _radius < 100.0 and global_position.distance_to(pos) > _radius * 0.5:
		return   # busy at a kill: only a loud or close noise lifts its head
	if state != State.CHASE:
		_set_state(State.INVESTIGATE)


## Weak lure: lit windows at night draw idle zombies to look.
func on_light(pos: Vector3, _radius: float, _source: Object) -> void:
	if state == State.IDLE:
		_target = pos
		_set_state(State.INVESTIGATE)


## W22 (PZ's herd): one that spots you and turns to give chase pulls the idle ones round it along - those within
## 15 m that can see it (not through a wall) come to look where it is going. They still have to see you themselves
## to chase: a herd drifts toward trouble, it does not teleport onto you.
func _rouse_near(r := -1.0, hops := 0) -> void:
	if r < 0.0: r = Difficulty.k("rouse_r")
	roused_n = 0
	var now_s := Time.get_ticks_msec() / 1000.0
	if _bus == null or now_s - _rouse_t < 8.0: return
	_rouse_t = now_s
	var me_in = _building_at(global_position)
	for o in _bus.listeners:
		var z := o as Zombie
		if z == null or z == self or not is_instance_valid(z): continue
		if z.state == State.DEAD or z.state == State.SLEEP or z.state == State.CHASE: continue
		var dd := z.global_position.distance_to(global_position)
		if dd > r: continue
		if z._building_at(z.global_position) != me_in: continue   # a wall between: it did not see
		if z.roused(_target, global_position, hops + 1): roused_n += 1

func _building_at(p: Vector3):
	if _bus != null:
		for b in _bus.buildings:
			if b.contains_xz(p.x, p.z): return b
	return null

## Pulled along by another's chase: go and look where it was heading (the guess spreads with distance).
func roused(where: Vector3, from: Vector3, hops := 1) -> bool:
	if state == State.CHASE or state == State.DEAD or state == State.SLEEP: return false
	if state == State.INVESTIGATE and _relay_t > 0.0: return false   # already on its way, passing it on
	if feeding and global_position.distance_to(from) > 6.0: return false   # busy at a kill
	var err := global_position.distance_to(where) * 0.12
	var a := _sense_rng.randf() * TAU
	_target = where + Vector3(cos(a), 0.0, sin(a)) * err * sqrt(_sense_rng.randf())
	suspicious = false
	awareness = maxf(awareness, SUSPICIOUS * 0.8)
	_set_state(State.INVESTIGATE)
	just_roused = true
	# W22b: it passes the stir on (smaller ring) after 1-1.8 s - up to RELAY_HOPS deep, so a crowd turns in a wave
	_relay_hops = hops
	_relay_t = (1.0 + 0.8 * _sense_rng.randf()) if hops <= int(Difficulty.k("relay_hops")) else -1.0
	return true

func _release() -> void:
	if _bo != null:
		_bo.release(self)


func _set_state(s: State) -> void:
	if s == State.CHASE and state != State.CHASE: _react_t = react_s   # it has to notice, turn, and go
	state = s
	_state_t = 0.0
	if s != State.IDLE:
		feeding = false
		_feed = null


## Nearest kill with meat left whose scent reaches us (deer / wolves / bears: the "carcasses" group).
func _smell_kill() -> Node3D:
	var best: Node3D = null
	var bd := FEED_SMELL_MAX
	for cn in get_tree().get_nodes_in_group("carcasses"):
		var c := cn as Node3D
		if c == null or c.is_queued_for_deletion() or not Carcass.has_meat(c):
			continue
		var d := c.global_position.distance_to(global_position)
		if d < bd and Carcass.smelled_by(c, global_position):
			bd = d
			best = c
	return best


## Idle: find / walk to / feed at a kill. Returns the wanted speed, or -1 when it is not about food.
func _feed_tick(delta: float) -> float:
	if crawling or not v3:
		return -1.0
	if _feed == null or not is_instance_valid(_feed) or _feed.is_queued_for_deletion() or not Carcass.has_meat(_feed):
		_feed = null
		feeding = false
		if _sated > 0.0:
			return -1.0
		_feed_scan -= delta
		if _feed_scan > 0.0:
			return -1.0
		_feed_scan = FEED_SCAN_S
		_feed = _smell_kill()
		if _feed == null:
			return -1.0
		_feed_n = 0
		_feed_walk = 0.0
	var c := _feed.global_position
	var to := Vector3(c.x - global_position.x, 0.0, c.z - global_position.z)
	var d := to.length()
	if not feeding:
		_feed_walk += delta
		if _feed_walk > 60.0:   # can't get there (a fence, a wall): give up for a while
			_feed = null
			_sated = 120.0
			return -1.0
		if d > FEED_REACH + 0.15:
			_target = c - to / maxf(d, 0.001) * FEED_REACH
			return walk_speed
		feeding = true
		_feed_bite = FEED_BITE_S * _rng.randf_range(0.6, 1.0)
	_face(c, delta, 2.0)
	_feed_bite -= delta
	if _feed_bite <= 0.0:
		_feed_bite = FEED_BITE_S
		_feed_n += 1
		var sp := Carcass.species_of(_feed)
		var full := int(Carcass.SPECIES[sp].meat_n) if Carcass.SPECIES.has(sp) else 1
		var sc := Carcass.scavenged(_feed) + 1.0
		_feed.set_meta("scavenged", sc)
		if sc >= float(full):
			var done: Dictionary = _feed.get_meta("done", {})
			done["meat"] = true
			_feed.set_meta("done", done)
		if _feed_n >= FEED_SATE or sc >= float(full):
			feeding = false
			_feed = null
			_sated = 900.0
			_pick_wander()
	return 0.0


func _pick_wander() -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(3.0, 12.0)
	_target = global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)


## Which building holds the player (any door state) / which CLOSED one does. Computed once per frame for all zombies.
func _scan_bld() -> void:
	var f := Engine.get_process_frames()
	if f != _scw_frame:
		_scw_frame = f
		_scw_val = null
		_scw_any = null
		for cb in cabins:
			if cb.contains_xz(player.position.x, player.position.z):
				_scw_any = cb
				if not cb.door_open and not cb.openings.is_empty():
					_scw_val = cb
				break


func _shut_cabin_with_player():
	_scan_bld()
	return _scw_val


## How lit the player is for a zombie's eyes: day 1, night 0.55 (aurora lifts it), firelight 1.6, own lamp 2.5.
static func light_factor() -> float:
	if player_lit: return 2.5
	var l := 1.0 - 0.45 * night_factor + 0.3 * clampf(aurora, 0.0, 1.0) * night_factor
	if indoor_dark and night_factor > 0.5: l *= 0.6
	return maxf(l, 1.6 if fire_lit else 0.0)


func _can_see_player() -> bool:
	return _sight_k() > 0.0


## Sight weight 0..1 (0 = can't see): cone (full ahead, 0.45 at the edge, 0.6 all round inside 4 m) x distance
## falloff (1 - (d / range)^2). Range scales with stance and light; walls and trunks still block.
func _sight_k() -> float:
	var to := player.position - global_position
	var dy: float = to.y - 1.6          # player eye vs its eyes
	to.y = 0.0
	var d := to.length()
	# W22b: up is hard to see - it looks ahead and down. A player above it (roof, deck, the lookout) is seen less as
	# the angle climbs (from 15 deg) and not at all past 40 deg (right underneath a deck it never looks up)
	var el_k := 1.0
	if dy > 2.0 and d > 3.0:
		var el := rad_to_deg(atan2(dy, d))
		if el > 40.0: return 0.0
		el_k = 1.0 - 0.7 * clampf((el - 15.0) / 25.0, 0.0, 1.0)
		d = sqrt(d * d + dy * dy)
	var rng_m := SIGHT_RANGE * Difficulty.k("sight") * (0.55 if player.crouching else 1.0) * light_factor() * (0.5 if crawling else 1.0) * sight_vis
	if d > rng_m:
		return 0.0
	var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	var ca := fwd.dot(to / maxf(d, 0.001))
	var cone := 0.0
	if ca > 0.3:
		cone = lerpf(0.45, 1.0, clampf((ca - 0.3) / 0.6, 0.0, 1.0))
	elif d < 4.0:
		cone = 0.6
	else:
		return 0.0
	# walls block sight except through uncovered windows / the open door (either side of the wall)
	var zeye := global_position + Vector3(0, 1.5, 0)
	for structure in climbers:
		if (structure is HillsideMedical or structure is SouthRidgeBunker) and structure.ray_t(zeye,(player.position-zeye).normalized(),zeye.distance_to(player.position)) < zeye.distance_to(player.position)-.1: return 0.0
	_scan_bld()
	var pb = _scw_any
	if pb != null and not pb.contains_xz(global_position.x, global_position.z):
		if not pb.sight_line_open(zeye, player.position):   # player.position is already eye height
			return 0.0
	elif pb == null:
		for cb in cabins:
			if cb.contains_xz(global_position.x, global_position.z):
				if not cb.sight_line_open(zeye, player.position):
					return 0.0
				break
	# trunks in between: each one cuts the range by a quarter (close range is exempt)
	if forest != null and d > 4.0:
		var n := forest.trunks_on_segment(global_position.x, global_position.z, player.position.x, player.position.z)
		if n > 0:
			rng_m *= maxf(0.0, 1.0 - 0.25 * float(n))
			if d > rng_m:
				return 0.0
	return cone * el_k * pow(1.0 - pow(d / maxf(rng_m, 0.01), 2.0), 1.5)


func _sees_cached(delta: float) -> float:
	_sight_cd -= delta
	if _sight_cd <= 0.0:
		_sight_cd = 0.12
		_sight_val = _sight_k()
	return _sight_val


## Downed / kneeling / crawling / dormant: the head is low and still - a hatchet finishes it (PZ's loop).
func is_finishable() -> bool:
	return crawling or feeding or knocked or state == State.SLEEP or (v3 and clip in ["rise", "rise_back"])

## W21: hit(dmg, from, zone, info). zone "" = legacy / environment (raw damage to the pool, no rules).
## info: melee (bool), power (bool: a wound-up hatchet swing), point, dir.
func hit(dmg: float, from: Vector3, zone: String = "", info: Dictionary = {}) -> void:
	if state == State.DEAD:
		return
	var melee := bool(info.get("melee", false))
	var power := bool(info.get("power", false))
	last_hit = {"zone": zone, "part": String(info.get("part", "")), "point": info.get("point", Vector3.ZERO), "dir": info.get("dir", Vector3.ZERO), "melee": melee, "power": power, "dmg": dmg}
	var full := hp >= hp_max - 0.01
	_was_limping = legs_broken >= 1
	var kill := false
	var stagger := 0.5
	match zone:
		"":
			if state == State.SLEEP: dmg *= 3.0   # legacy callers: a sleeper dies to a sneak attack
			hp -= dmg
		"head":
			# the brain: any firearm; a hatchet on a power swing or a downed / kneeling / crawling / dormant target
			if not melee or power or is_finishable(): kill = true
			else:
				hp -= dmg * 2.0; stagger = 1.0
		"neck":
			hp -= dmg * 1.6
			if _body_rng.randf() < NECK_DROP_P: stagger = 1.4   # drops (P4 turns this into a knockdown)
		"chest", "belly", "pelvis":
			hp -= dmg * (1.0 if zone == "chest" else (0.9 if zone == "belly" else 0.8))
			if zone == "pelvis": _hurt_leg(0, dmg * 0.5); _hurt_leg(1, dmg * 0.5)
			if melee and power: stagger = 1.2
		"leg":
			hp -= dmg * 0.6
			_hurt_leg(_side_of(String(info.get("part", ""))), dmg)
		"arm":
			hp -= dmg * 0.5
			var ai := _side_of(String(info.get("part", "")))
			if arm_hp[ai] > 0.0:
				arm_hp[ai] -= dmg
				if arm_hp[ai] <= 0.0: arms_broken += 1; limb_broke.emit(last_hit.point if last_hit.point != Vector3.ZERO else global_position + Vector3(0, 1.2, 0))   # hangs limp, grabs weaker
		_:
			hp -= dmg
	if zone != "" and zone != "head" and full and hp <= 0.0: hp = 1.0   # never one body hit from full
	if kill: hp = 0.0
	_stagger = maxf(_stagger, stagger)
	if v3 and hp > 0.0 and state != State.SLEEP and not knocked and not (clip in ["rise", "rise_back"] and _once_t > 0.0): _play_once("hit")
	if knocked and _ragdoll != null and _ragdoll.phase == "sim" and hp > 0.0: _ragdoll._kick(false)   # a hit while down still moves it
	# W21 P4 knockdowns: a neck drop, a power swing to the body, a broken leg, or two heavy torso hits within 2 s
	var now_s := Time.get_ticks_msec() / 1000.0
	var torso := zone in ["chest", "belly", "pelvis"]
	var knock_it := hp > 0.0 and not knocked and not crawling and state != State.SLEEP and (
		(zone == "neck" and stagger >= 1.4) or (torso and melee and power) or (zone == "leg" and legs_broken == 1 and not _was_limping)
		or (torso and dmg >= KNOCK_DMG and now_s - _torso_hit_t < 2.0))
	if torso and dmg >= KNOCK_DMG: _torso_hit_t = now_s
	_was_limping = legs_broken >= 1
	if hp <= 0.0:
		_die()
	else:
		damaged.emit()
		if state == State.SLEEP:
			_wake()
		if not crawling and legs_broken >= 2:
			_make_crawler()
		elif knock_it:
			knock_down()
		_target = from
		_set_state(State.CHASE)
		_last_seen_t = 0.0
		awareness = 1.0
		suspicious = false


## W21: everything that makes this individual who it is, per life. Called from setup() too: a zombie made fresh
## (pool empty) never went through activate(), so it kept hp 100 and the default gait / posture - every new one.
func _init_life(seed_value: int) -> void:
	_roll_gait(seed_value)
	_body_rng.seed = hash(seed_value * 7919 + 21)
	_sense_rng.seed = hash(seed_value * 3571 + 9); _heard_at = Vector3.INF; _heard_t = -99.0; _rouse_t = -99.0; _relay_t = -1.0; just_roused = false
	hp_max = _body_rng.randf_range(HP_MIN, HP_MAX)
	hp = hp_max
	leg_hp = [LEG_HP, LEG_HP]; arm_hp = [ARM_HP, ARM_HP]; legs_broken = 0; arms_broken = 0; last_hit = {}
	var vr := RandomNumberGenerator.new(); vr.seed = hash(seed_value * 6151 + 77)
	voice_pitch = vr.randf_range(0.86, 1.12); _fell = false

func _roll_gait(seed_value: int) -> void:
	_loco_rng.seed = hash(seed_value * 104729 + 3)
	var r := _loco_rng.randf()
	var rp := Difficulty.k("runner_p")   # W24: 2 % (Play) / 6 % (Are You Dead Yet?)
	gait_class = Gait.RUNNER if r < rp else (Gait.LURCHER if r < rp + LURCHER_P else Gait.SHAMBLER)
	walk_speed = _loco_rng.randf_range(0.55, 1.05)
	match gait_class:
		Gait.RUNNER: chase_top = _loco_rng.randf_range(3.2, 3.6)
		Gait.LURCHER: chase_top = _loco_rng.randf_range(2.2, 2.8)
		_: chase_top = _loco_rng.randf_range(1.4, 2.1)
	react_s = _loco_rng.randf_range(0.2, 1.5)
	turn_mult = _loco_rng.randf_range(0.75, 1.0)
	lean = deg_to_rad(_loco_rng.randf_range(0.0, 14.0))
	head_tilt = deg_to_rad(_loco_rng.randf_range(-11.0, 11.0))
	head_droop = deg_to_rad(_loco_rng.randf_range(0.0, 12.0))
	dangle_arm = (0 if _loco_rng.randf() < 0.5 else 1) if _loco_rng.randf() < 0.25 else -1
	arc_off = _loco_rng.randf_range(-1.4, 1.4)
	_react_t = 0.0; _wind_t = 0.0; _burst_t = _loco_rng.randf_range(6.0, 10.0)

## Chase speed right now: the class top speed; a runner sprints in bursts and is 25 % slower while winded.
func chase_speed() -> float:
	if gait_class == Gait.RUNNER and _wind_t > 0.0: return chase_top * 0.75
	return chase_top

func _gait_tick(delta: float) -> void:
	if _react_t > 0.0: _react_t -= delta
	if gait_class != Gait.RUNNER: return
	if _wind_t > 0.0:
		_wind_t -= delta * (1.0 if state == State.CHASE else 2.0)
		if _wind_t <= 0.0: _burst_t = _loco_rng.randf_range(6.0, 10.0)
	elif state == State.CHASE:
		_burst_t -= delta
		if _burst_t <= 0.0: _wind_t = _loco_rng.randf_range(6.0, 9.0)

## Personal spacing is gentle steering; close pursuit keeps only the old body clearance.
const SEP_R:=.62
const IDLE_SPACE:=1.4
const INVESTIGATE_SPACE:=1.2
const INDOOR_SPACE:=.68
func _crowd_register()->void:
	ZombieCrowd.prepare(get_tree())
func _crowd_blocked(other:Vector3)->bool:
	var start:=global_position+Vector3.UP*.8;var end:=other+Vector3.UP*.8
	var distance:=start.distance_to(end)
	if distance<.001:return false
	var buildings:Array=_near_cabins.duplicate()
	if _climb!=null and not buildings.has(_climb):buildings.append(_climb)
	return not buildings.is_empty() and HitZones.building_block(buildings,start,(end-start)/distance,distance)<distance-.02
func _crowd_radius()->float:
	if state==State.CHASE:return SEP_R
	if _climb!=null:return INDOOR_SPACE
	for building:Node3D in _near_cabins:
		if building.contains_xz(global_position.x,global_position.z):return INDOOR_SPACE
	return INVESTIGATE_SPACE if state==State.INVESTIGATE else IDLE_SPACE
func _crowd_steering(pos:Vector3)->Vector3:
	if state==State.CHASE or feeding or _stagger>0 or _once_t>0 or _attack_windup>=0:return Vector3.ZERO
	if _climb!=null and _climb.speed_mult_at(pos)<1:return Vector3.ZERO
	return ZombieCrowd.pressure(self,pos,_crowd_radius())*.55
func _separation(pos:Vector3,delta:float)->Vector3:
	return ZombieCrowd.pressure(self,pos,SEP_R)*minf(1.5*delta,.12)

## Knocked off its feet: a ragdoll near the player (P2 rules + budget), else a long stagger.
func knock_down() -> void:
	if state == State.DEAD or knocked or not v3: return
	if ragdolls_enabled and player != null and _ragdoll == null and InfectedRagdoll.eligible(self, player.position):
		death_speed = speed_now
		_fell = false
		_ragdoll = InfectedRagdoll.begin(self, true)
		knocked = true; knockdowns += 1
		speed_now = 0.0; _attack_windup = -1.0
	else:
		_stagger = maxf(_stagger, 1.6)

## The ragdoll settled: blend from the lying pose into the matching get-up clip, standing where it lay.
func begin_getup(face_up: bool) -> void:
	_ragdoll = null
	knocked = false
	_blend_from.clear()
	for b in _skin.get_bone_count():
		_blend_from[b] = [_skin.get_bone_pose_position(b), _skin.get_bone_pose_rotation(b), _skin.get_bone_pose_scale(b)]
	# back to rest first: the frozen pose wrote every bone (positions, scales too); bones the clip does not key would
	# otherwise keep the lying values for good (it "stood up" with its torso still on the ground)
	_skin.reset_bone_poses()
	_play_once("rise_back" if face_up else "rise")
	anim.play(clip, 0.0); anim.seek(0.0, true)
	_blend_t = 0.0
	_stagger = anim.get_animation(clip).length
	_v3_last_yaw = rotation.y; turn_rate = 0.0

## W25 S15: the ragdoll corpse settled (node already turned like a knockdown's): ease from how it lies toward the
## first frame of the matching get-up clip - the dormant lying pose - most of the way, then hold.
func settle_corpse_pose(face_up: bool) -> void:
	if _skin == null or anim == null: return
	var n := "rise_back" if face_up else "dormant"   # face down: the sleeper's own pose (rise's first frame props it up on its hands)
	if not anim.has_animation(n): return
	_corpse_from.clear(); _corpse_to.clear()
	for b in _skin.get_bone_count():
		_corpse_from[b] = [_skin.get_bone_pose_position(b), _skin.get_bone_pose_rotation(b)]
	_skin.reset_bone_poses()
	anim.play(n, 0.0); anim.seek(0.0, true); anim.advance(0.0)   # manual mixer: the advance writes the pose
	anim.pause()
	clip = n
	for b in _skin.get_bone_count():
		_corpse_to[b] = [_skin.get_bone_pose_position(b), _skin.get_bone_pose_rotation(b)]
	# the lying pose is flat to the node: lay it along the ground's slope (head / boots end, and side to side), or on
	# a slope one end sank into the snow and the other stood off it
	var fw := -global_basis.z; fw.y = 0.0; fw = fw.normalized()
	var rt := global_basis.x; rt.y = 0.0; rt = rt.normalized()
	var p0 := global_position
	_corpse_rot0 = _model.rotation
	_corpse_rot1 = Vector3(clampf(atan2(_corpse_floor(p0 + fw * 0.9) - _corpse_floor(p0 - fw * 0.8), 1.7), -0.45, 0.45), 0.0,
		clampf(atan2(_corpse_floor(p0 + rt * 0.35) - _corpse_floor(p0 - rt * 0.35), 0.7), -0.35, 0.35))
	_corpse_t = 0.0; _corpse_ease_k = CORPSE_EASE_K
	_corpse_ease(0.0)

func _corpse_ease(delta: float) -> void:
	_corpse_t += delta
	var s := smoothstep(0.0, CORPSE_EASE_S, _corpse_t)
	if _corpse_core.is_empty():
		for nm in ["root", "pelvis", "spine1", "spine2", "chest"]: _corpse_core[_skin.find_bone(nm)] = true
	for b in _corpse_from:
		# the trunk goes all the way (a part-way root / spine left the body tilted on one end, head or boots in the
		# air); the limbs and head keep a little of how it fell, so no two bodies lie the same
		var k := s if _corpse_core.has(b) else s * _corpse_ease_k
		var f: Array = _corpse_from[b]; var to: Array = _corpse_to[b]
		_skin.set_bone_pose_position(b, (f[0] as Vector3).lerp(to[0], k))
		_skin.set_bone_pose_rotation(b, (f[1] as Quaternion).slerp(to[1], k))
	_model.rotation = _corpse_rot0.lerp(_corpse_rot1, s)
	# lift only as far as the trunk needs: pelvis, chest and head joints stay CORPSE_CORE_H over the local floor, as in
	# a sleeper lying on flat snow (16 cm). The skin's extreme-vertex probes and the padded hit capsules both floated
	# the body 15-45 cm (hands / boot tips / padding under it) - a sleeper sinks its hands into the snow, so may this.
	_model.position.y = 0.0
	var need := 0.0
	for nm in ["pelvis", "chest", "head"]:
		var bi := _skin.find_bone(nm)
		if bi < 0: continue
		var p: Vector3 = _skin.global_transform * _skin.get_bone_global_pose(bi).origin
		need = maxf(need, CORPSE_CORE_H - (p.y - _corpse_floor(p)))
	_model.position.y = clampf(need, 0.0, CORPSE_LIFT_MAX) / maxf(0.001, global_basis.get_scale().y)
	if _corpse_t >= CORPSE_EASE_S: _corpse_t = -1.0; _corpse_from.clear(); _corpse_to.clear()

func _knock_tick(delta: float) -> void:
	if _ragdoll == null: knocked = false; return
	if not _ragdoll.step(delta):   # stairs / ledge: no ragdoll here after all
		_ragdoll = null; knocked = false; _stagger = maxf(_stagger, 1.6)

func _drop_ragdoll() -> void:
	if _ragdoll != null: _ragdoll.cancel()
	_ragdoll = null
	knocked = false; _blend_t = -1.0; _blend_from.clear(); _torso_hit_t = -99.0

func _side_of(part: String) -> int: return 1 if part.ends_with(".R") else 0

func _hurt_leg(i: int, dmg: float) -> void:
	if leg_hp[i] <= 0.0: return
	leg_hp[i] -= dmg
	if leg_hp[i] <= 0.0:
		legs_broken += 1   # one: limps; both: crawls
		var at: Vector3 = last_hit.get("point", Vector3.ZERO)
		limb_broke.emit(at if at != Vector3.ZERO else global_position + Vector3(0, 0.5, 0))

func _die() -> void:
	if state==State.DEAD:return
	_gait.reset()
	state = State.DEAD
	died.emit()
	_release()
	_vault_t = -1.0
	remove_from_group("hostile")
	add_to_group("bodies")
	death_speed = speed_now   # W21: the ragdoll carries the stride on (a shot runner pitches forward)
	if not knocked: _fell = false
	speed_now = 0.0
	_attack_windup=-1;_dead_t=0;_death_progress=0;_death_floor_cache.clear()
	if _wake_tween!=null and _wake_tween.is_valid():_wake_tween.kill()
	_death_start_rotation=_model.rotation;_death_start_joints.clear()
	var front:=global_position-global_basis.z*1.3
	var back:=global_position+global_basis.z*.3
	_death_ground_pitch=clampf(atan2(_corpse_floor(front)-_corpse_floor(back),1.6),-.42,.42)
	_death_ground_roll=clampf(atan2(_corpse_floor(global_position+global_basis.x*.4)-_corpse_floor(global_position-global_basis.x*.4),.8),-.35,.35)
	for joint:Node3D in _arms+_legs+_knees+_elbows:_death_start_joints.append(joint.rotation if joint!=null else Vector3.ZERO)
	if v3: _play_once("death"); _once_t = 1e9
	if knocked and _ragdoll != null and _ragdoll.phase != "done":
		_ragdoll.knock = false; knocked = false   # killed while down: the knockdown ragdoll finishes as the corpse
	elif ragdolls_enabled and player != null and InfectedRagdoll.eligible(self, player.position):
		knocked = false
		_ragdoll = InfectedRagdoll.begin(self)


## Optional frame-budget accounting (profile_frame_budget.gd); off in play.
static var prof_on := false
static var prof_us := 0
static var prof_anim_us := 0
static var prof_sight_us := 0
static var prof_move_us := 0
static var prof_ticks := 0

func _process(delta: float) -> void:
	if not prof_on:
		_tick(delta)
		return
	var t0 := Time.get_ticks_usec()
	_tick(delta)
	prof_us += Time.get_ticks_usec() - t0

func _tick(delta: float) -> void:
	if terrain == null or terrain.data == null or player == null:
		return
	if state == State.DEAD:
		var was := _dead_t
		_dead_t += delta
		if was < POOL_AT_S and _dead_t >= POOL_AT_S and not last_hit.is_empty() and _skin != null and get_parent() != null:
			# W21 P5: once it lies still, a pool spreads under the wound (the head for a headshot)
			var pb := _skin.find_bone("head" if String(last_hit.get("zone", "")) == "head" else "spine1")
			var at: Vector3 = (_skin.global_transform * _skin.get_bone_global_pose(pb)).origin if pb >= 0 else global_position
			InfectedGore.pool(get_parent(), at, 1.25 if String(last_hit.get("zone", "")) == "head" else 1.0)
		if _ragdoll == null and not _fell and _skin != null and _dead_t > 0.15:
			# an authored death (no ragdoll): the thud when the chest comes down onto the ground
			var cb := _skin.find_bone("chest")
			if cb >= 0:
				var cw: Vector3 = _skin.global_transform * _skin.get_bone_global_pose(cb).origin
				if cw.y - _corpse_floor(cw) < 0.42:
					_fell = true; body_fell.emit(Vector3(cw.x, _corpse_floor(cw), cw.z), 0.8)   # at the floor it lands on
		if _ragdoll != null:
			if _ragdoll.phase != "done":
				# a body shot: the death clip leads for the pending frames and the blend; a headshot holds the pose
				if not _ragdoll.head and (_ragdoll.phase != "sim" or _ragdoll.t < InfectedRagdoll.BLEND_S): anim.advance(delta)
				if not _ragdoll.step(delta): _ragdoll = null   # stairs / ledge: the authored clip takes over
			if _ragdoll != null:
				_death_progress = 1.0
				if _corpse_t >= 0.0: _corpse_ease(delta)
				if _dead_t > CORPSE_LIFE_S and not get_meta("managed_corpse",false): queue_free()
				return
		if v3 and not _fall_on and _dead_t >= DEATH_LEAD_S and anim.has_animation("rise") and _death_progress < 1:
			_fall_on = true   # from the hit into the fall onto its front (rise, backwards from the kneel)
			var rl := anim.get_animation("rise").length
			anim.play("rise", 0.35, -DEATH_FALL_SPEED)
			anim.seek(rl * DEATH_FALL_FROM, true)
			clip = "rise"
			_death_progress = 0.0
		if _corpse_t >= 0.0 and _ragdoll == null: _corpse_ease(delta)
		if _death_progress<1:
			var dur := (anim.get_animation("rise").length * DEATH_FALL_FROM / DEATH_FALL_SPEED + 0.1) if _fall_on else (1.7 if v3 else COLLAPSE_S)
			_death_progress=minf(1,_death_progress+delta/dur)
			if v3: anim.advance(delta); _settle_corpse()   # it falls; this keeps it on the local floor
			else: _death_pose(_death_progress)
			if v3 and _fall_on and _death_progress >= 1.0 and anim.has_animation("dormant"):
				settle_corpse_pose(false); _corpse_ease_k = 1.0   # the last of the fall settles flat, like a sleeper
		if _dead_t > CORPSE_LIFE_S and not get_meta("managed_corpse",false):
			queue_free()
		return
	if state == State.SLEEP:
		if v3 and (Engine.get_process_frames() + _id) % 4 == 0:
			anim.advance(delta * 4.0)   # a slow shudder now and then; four-frame steps are plenty for a sleeper
		_wake_cd -= delta
		if _wake_cd <= 0.0:
			_wake_cd = 0.25
			var sx := player.position.x - global_position.x
			var sz := player.position.z - global_position.z
			var near := 3.0 if player.crouching else 6.0
			if sx * sx + sz * sz < near * near:
				_target = player.position
				_wake()
		return
	if _vault_t >= 0.0:
		_do_vault(delta)
		return
	if knocked:
		_knock_tick(delta)
		return
	_gait_tick(delta)
	if _relay_t > 0.0:
		_relay_t -= delta
		if _relay_t <= 0.0 and state == State.INVESTIGATE: _rouse_near(RELAY_R, _relay_hops)
	var pp := player.position
	var gx := pp.x - position.x
	var gz := pp.z - position.z
	var d2 := gx * gx + gz * gz
	_lod = 0 if d2 < 400.0 else (1 if d2 < 3600.0 else 2)
	_crowd_register()
	var sh := d2 < SHADOW_M * SHADOW_M
	if sh != _shadow_on:
		_shadow_on = sh
		for mi in _shadow_meshes:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lod > 0:
		_acc += delta
		var every := AI_EVERY_NEAR if _lod == 1 else AI_EVERY_FAR
		if (Engine.get_process_frames() + _id) % every != 0:
			return
		delta = _acc
		_acc = 0.0
	_state_t += delta
	_cd = maxf(0.0, _cd - delta)
	_stagger = maxf(0.0, _stagger - delta)
	_sated = maxf(0.0, _sated - delta)
	var dist := sqrt(d2)
	var want := 0.0
	var tp0 := Time.get_ticks_usec() if prof_on else 0
	var sk := _sees_cached(delta)
	if prof_on: prof_sight_us += Time.get_ticks_usec() - tp0; prof_ticks += 1
	if sk > 0.0:
		if dist < POINT_BLANK:
			awareness = 1.0
		else:
			awareness = minf(1.0, awareness + NOTICE_RATE * Difficulty.k("notice") * player_vis * sk * delta * (FEED_NOTICE if feeding else 1.0))
	else:
		awareness = maxf(0.0, awareness - AWARE_DECAY * delta)
	var sees := sk > 0.0 and (awareness >= 1.0 or state == State.CHASE)
	if sees:
		# close in on a point beside the player that slides onto it over the last few metres: several arrive spread
		var to_p := Vector2(pp.x - global_position.x, pp.z - global_position.z)
		var dl := to_p.length()
		var lat := Vector2(-to_p.y, to_p.x) / maxf(dl, 0.001) * arc_off * clampf((dl - 2.5) / 6.0, 0.0, 1.0)
		_target = pp + Vector3(lat.x, 0.0, lat.y)
		_last_seen_t = 0.0
		suspicious = false
		if state != State.CHASE:
			_set_state(State.CHASE)
			_rouse_near()
	else:
		_last_seen_t += delta
		if sk > 0.0 and awareness >= SUSPICIOUS and state != State.CHASE:
			_target = pp   # it half-saw something there
			if not suspicious:
				suspicious = true
				_sus_hold = 1.3
				_set_state(State.INVESTIGATE)
	match state:
		State.IDLE:
			var fw := _feed_tick(delta)
			var dd := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
			if fw >= 0.0:
				want = fw
			elif dd < 1.0 or _state_t > 10.0:
				if _state_t > 3.0:
					_pick_wander()
					_state_t = 0.0
			else:
				want = walk_speed
		State.INVESTIGATE:
			want = clampf(walk_speed * 1.8, 1.0, 1.8)
			if suspicious:   # stop and stare, then shuffle over to look
				_sus_hold -= delta
				if _sus_hold > 0.0:
					want = 0.0
					_face(_target, delta, 3.0)
				else:
					want = 0.9
			var dd2 := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
			if _shut_cabin_with_player() != null and dist < 30.0 and _state_t > 1.0:
				_set_state(State.CHASE)   # someone is hiding in there: go for them
			elif dd2 < 2.0 or _state_t > 20.0:
				_set_state(State.IDLE)
				suspicious = false
				_pick_wander()
		State.CHASE:
			want = chase_speed()
			if _react_t > 0.0:   # noticed: stare and turn first
				want = 0.0
				_face(pp, delta, 5.0)
			if dist < GRAB_RANGE and absf(pp.y - global_position.y - 1.0) < 2.0:
				want = 0.0
				_face(pp, delta, 10.0)
				if _cd <= 0.0 and _stagger <= 0.0:
					_cd = COOLDOWN
					_attack_windup=.35
			var cb = _shut_cabin_with_player()
			if cb != null and not cb.contains_xz(global_position.x, global_position.z):
				want = _breach(cb, delta, want)   # smash a window / the door to get in
			elif _bo != null:
				_release()
				_bo = null
			# W18: the player is inside an OPEN building: go round to its door, not straight at the wall between
			# (fine for a 4 m cabin, a dead end against a 28 m HQ)
			var ob = _scw_any
			if cb == null and ob != null and ob.door_open and not ob.contains_xz(global_position.x, global_position.z):
				var dp: Vector3 = ob.route_entry(global_position, player.position) if ob.has_method("route_entry") else ob.door_world_pos()
				if Vector2(dp.x - global_position.x, dp.z - global_position.z).length() > 1.0:
					_target = Vector3(dp.x, _target.y, dp.z)
			elif ob != null and ob.has_method("route_point") and ob.contains_xz(global_position.x, global_position.z):
				var rp: Vector3 = ob.route_point(global_position, player.position)   # room to room through doorways
				_target = Vector3(rp.x, _target.y, rp.z)
			if _last_seen_t > 8.0 and cb == null:
				_set_state(State.INVESTIGATE)
	if not climbers.is_empty() and state in [State.CHASE, State.INVESTIGATE]:   # W19g: up (or down) the tower stair
		var goal: Vector3 = pp if state == State.CHASE else _target
		for cs in climbers:
			var rp3: Vector3 = cs.route_climb(global_position, goal)
			if rp3 != Vector3.INF:
				_target = rp3
				break
		# at the lookout's shut cabin door with the player inside: bash it (boards first), like a cabin breach
		if _climb != null and _climb.has_method("bash_nearby_door") and state == State.CHASE:
			_bash_t-=delta
			if _bash_t<=0 and _climb.bash_nearby_door(global_position,14.0 if kind==Kind.HEAVY else 7.0):
				_bash_t=1.3
				if _bus!=null:_bus.emit_noise(global_position,18.0,self)
		elif _climb != null and _climb.has_method("bash_door") and not _climb.door_open and state == State.CHASE:
			var dw: Vector3 = _climb.door_world_pos()
			if Vector2(dw.x - global_position.x, dw.z - global_position.z).length() < 1.4 and absf(dw.y - 1.15 - global_position.y) < 1.0:
				want = 0.0
				_face(dw, delta, 6.0)
				_bash_t -= delta
				if _bash_t <= 0.0:
					_bash_t = 1.3
					_climb.bash_door(14.0 if kind == Kind.HEAVY else 7.0)
					if _bus != null: _bus.emit_noise(dw, 18.0, self)   # the banging carries: more come
	if _attack_windup>=0:
		_attack_windup-=delta
		if _attack_windup<=0:
			_attack_windup=-1
			if _stagger<=0 and state==State.CHASE and dist<GRAB_RANGE+.08 and absf(pp.y-global_position.y-1)<2 and _can_see_player():
				grabs+=1;attacked.emit();player.hurt(DAMAGE*Difficulty.k("grab_dmg")*(1.0-.3*mini(arms_broken,2)),"Torn apart by the infected");player.injury.wound(.45,Difficulty.k("bite_infect"),true)
	if _stagger > 0.0:
		want = 0.0
	var tm0 := Time.get_ticks_usec() if prof_on else 0
	_move(want, delta)
	if prof_on: prof_move_us += Time.get_ticks_usec() - tm0
	# v3 clips also run beyond 60 m (stepped at the far AI rate, ~10 fps): the old path froze them there, so 60-85 m
	# infected glided along in one pose
	if _lod <= 1 or v3:
		if prof_on:
			var ta := Time.get_ticks_usec()
			_animate(delta)
			prof_anim_us += Time.get_ticks_usec() - ta
		else:
			_animate(delta)


func _barrier(o: Opening) -> float:
	if o.passable():
		return 0.0
	return (0.0 if o.glass_broken else 3.0) + 10.0 * float(o.boards)


func _pick_opening(bld) -> void:
	_release()
	_bo = null
	_bdoor = false
	_bbld = bld
	var pos := global_position
	var best := 1e9
	for o in bld.openings:
		var c: float = pos.distance_to(o.outside_pos()) + _barrier(o)
		if not o.has_slot(self):
			c += 30.0
		if c < best:
			best = c
			_bo = o
	var dc: float = pos.distance_to(bld.door_world_pos()) + (0.0 if bld.door_open else 20.0 + 10.0 * float(bld.door_boards))
	if dc <= best:
		_bo = null
		_bdoor = true
	_bpick_t = 0.0


## Cheapest way in: window (glass 3 + 10 per plank + distance), door (20 closed), crowding. Returns wanted speed.
func _breach(bld, delta: float, want: float) -> float:
	_bpick_t += delta
	if _bbld != bld or (_bo == null and not _bdoor) or _bpick_t > 3.0:
		_pick_opening(bld)
	var gp := global_position
	if _bdoor:
		if bld.door_open:
			_target = player.position
			return chase_speed()
		_target = bld.door_world_pos()
		if Vector2(_target.x - gp.x, _target.z - gp.z).length() < 2.3:
			_face(_target, delta, 8.0)
			bld.bash_door(DOOR_BASH_DPS * delta * (2.0 if kind == Kind.HEAVY else 1.0))
			return 0.0
		return chase_speed()
	var slot := _bo.reserve(self)
	if slot < 0:
		_pick_opening(bld)
		return want
	var sp := _bo.slot_pos(slot)
	if Vector2(sp.x - gp.x, sp.z - gp.z).length() > 0.6:
		_target = sp
		return chase_speed()
	_face(_bo.global_position, delta, 8.0)
	if _bo.passable():
		_vault_from = gp
		var ip := _bo.inside_pos()
		_vault_to = Vector3(ip.x, bld.floor_y, ip.z)
		_vault_t = 0.0
		return 0.0
	_bo.hit(BREAK_DPS * delta * (2.0 if kind == Kind.HEAVY else 1.0))   # glass_break / board_break raise the noise via Opening.event
	return 0.0


func _do_vault(delta: float) -> void:
	_vault_t += delta
	var t := clampf(_vault_t / VAULT_S, 0.0, 1.0)
	var p := _vault_from.lerp(_vault_to, t)
	p.y += sin(t * PI) * 0.3
	global_position = p
	_face(_vault_to, delta, 10.0)
	_animate(delta)
	_model.rotation.x = -0.35 * sin(t * PI)          # lean over the sill, arms grabbing ahead
	for ar in _arms:
		if ar != null:
			ar.rotation.x = -1.2
	_deform_skin()
	if t >= 1.0:
		_model.rotation.x = 0.0
		_vault_t = -1.0
		_release()
		_bo = null
		_hx = 1e9


func _face(p: Vector3, delta: float, rate: float) -> void:
	if v3 and clip == "rise" and _once_t > 0.0:
		return   # getting up off the ground: turning would sweep the lying body round over the snow
	var d := p - global_position
	if not v3:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1.0, delta * rate))
		return
	# v3: turns are capped to what the feet can carry - stepping round on the spot (turn clips), or a walking turn
	var step := wrapf(atan2(-d.x, -d.z) - rotation.y, -PI, PI) * minf(1.0, delta * rate)
	# walking: the turn radius stays above ~0.8 m (a tighter turn twists the planted boots over the snow)
	var cap := (clampf(speed_now / 0.8, 0.6, V3_YAW_WALK * 1.9) if speed_now > 0.12 else V3_TURN_W * (3.0 if state == State.CHASE else 2.5)) * delta * turn_mult
	rotation.y += clampf(step, -cap, cap)


func _move(want: float, delta: float) -> void:
	var pos := global_position
	var start:=Vector2(pos.x,pos.z)
	var mx := pos.x - _hx
	var mz := pos.z - _hz
	if mx * mx + mz * mz > 0.16:            # height + snow tier only re-sampled after 0.4 m of travel
		_hx = pos.x
		_hz = pos.z
		var hq: float = RoadNet.lift(IceField.lift(terrain.data.get_height(Vector3(pos.x, 0.0, pos.z)), pos.x, pos.z),pos.x,pos.z,pos.y)
		_hcache = hq
		_mcache = snow.zombie_speed_mult(pos.x, pos.z)
		_near_cabins.clear()
		for cbn in cabins:
			var rb := bound_of(cbn) + 5.6   # W25 S14: by the building's own size (the airfield's hangar / HQ / barracks
			var gp: Vector3 = cbn.global_position  # run 14-20 m from their centre: walls past 9.6 m were walked through)
			if absf(gp.x - pos.x) < rb and absf(gp.z - pos.z) < rb:
				_near_cabins.append(cbn)
	var mult := _mcache * _cold_mult() * (0.35 if crawling else (0.65 if legs_broken == 1 else 1.0)) * (0.9 if kind == Kind.HEAVY else 1.0)
	_climb = null
	var ch := NAN
	for cs in climbers:
		var range_limit:float=46.0 if cs is SouthRidgeBunker else (28.0 if cs is HillsideMedical else 12.0)
		if absf(cs.global_position.x - pos.x) > range_limit or absf(cs.global_position.z - pos.z) > range_limit: continue   # cheap: most are nowhere near
		ch = cs.floor_at_world(pos)
		if not is_nan(ch) and (cs is HillsideMedical or cs is SouthRidgeBunker or pos.y - cs.global_position.y > 0.6 or cs.speed_mult_at(pos) < 1.0):
			_climb = cs
			mult *= cs.CLIMB_SPEED if cs.speed_mult_at(pos) < 1.0 else 1.0
			break
		ch = NAN
	var move_goal:=_target
	var steering:=_crowd_steering(pos)
	if steering.length_squared()>.0009:
		if want>.03:
			var desired:=Vector3(_target.x-pos.x,0,_target.z-pos.z).normalized()*maxf(want*mult,.3)
			move_goal=pos+(desired+steering)*3
		elif state==State.IDLE and mult>.05:
			# An idle infected turns and takes small steps; never a standing sideways slide.
			want=minf(walk_speed,steering.length())
			move_goal=pos+steering.normalized()*2
	speed_now = lerpf(speed_now, want * mult, minf(1.0, delta * 5.0))
	if v3 and speed_now > 0.03:
		# a walker does not swing round on its planted boots: facing well away from where it wants to go, it slows
		# and steps round on the spot first (turn clips), then sets off - a slow turning arc otherwise
		var dt := Vector2(move_goal.x - pos.x, move_goal.z - pos.z)
		if dt.length_squared() > 0.04:
			var off := absf(wrapf(atan2(-dt.x, -dt.y) - rotation.y, -PI, PI))
			speed_now *= clampf((1.3 - off) / 0.7, 0.0, 1.0)
			if speed_now <= 0.03:
				_face(move_goal, delta, 4.0)
	if speed_now > 0.03:
		_face(move_goal, delta, 4.0)
		var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		var np := pos + fwd * speed_now * delta
		var contact:=_separation(pos,delta)
		if _climb!=null and contact!=Vector3.ZERO:
			var base_floor:float=_climb.floor_at_world(np)
			var pushed_floor:float=_climb.floor_at_world(np+contact)
			if is_nan(base_floor) or is_nan(pushed_floor) or absf(base_floor-pushed_floor)>.35:contact=Vector3.ZERO
		np+=contact
		np.y = pos.y
		if forest != null and not SouthRidgeBunker.point_in_void(pos+Vector3.UP*.5):
			var q := forest.resolve_trunks(np.x, np.z, 0.35)
			np.x = q.x
			np.z = q.y
		if _climb != null:
			var qc: Vector2 = _climb.resolve_at(np, pos, 0.3)   # the lookout's door is a player-width gap
			np.x = qc.x
			np.z = qc.y
		for cb in _near_cabins:
			var rb2 := bound_of(cb) + 5.0
			if absf(cb.global_position.x - np.x) > rb2 or absf(cb.global_position.z - np.z) > rb2:
				continue
			if _climb != null and cb.get("pass_over") == _climb and _climb.foot_up(pos):
				continue   # up on the tower: the plinth tile is below it
			var q2: Vector2 = cb.resolve(np.x, np.z, 0.4)
			np.x = q2.x
			np.z = q2.y
		var road_q:=RoadNet.resolve_actor(np,pos,.4)
		np.x=road_q.x;np.z=road_q.y
		pos = np
		for structure in climbers:
			if (structure is HillsideMedical or structure is SouthRidgeBunker) and Vector2(pos.x-structure.position.x,pos.z-structure.position.z).length()<46:
				var resolved:Vector2=structure.resolve_at(pos,global_position,.4)
				pos.x=resolved.x;pos.z=resolved.y
	var h: float = _hcache
	if _climb != null:
		var hc: float = _climb.floor_at_world(Vector3(pos.x, global_position.y, pos.z))
		if not is_nan(hc): h = hc
	for cb2 in _near_cabins:
		if _climb != null and not is_nan(h) and h > _hcache + 0.6: break
		var rb3 := bound_of(cb2) + 5.0
		if absf(cb2.global_position.x - pos.x) < rb3 and absf(cb2.global_position.z - pos.z) < rb3:
			var fh: float = cb2.floor_at(pos.x, pos.z, _hcache)
			if not is_nan(fh):
				h = fh
				break
	if not is_nan(h):
		pos.y = lerpf(pos.y, h, minf(1.0, delta * 14.0))
	global_position = pos
	_gait_speed=start.distance_to(Vector2(pos.x,pos.z))/maxf(delta,.0001)


## W18: wardrobe swap for a v3 body ("" = its own clothes, "soldier", "medic"). One shared material per
## (body layout, outfit), so outfits batch like the base tints. Re-applied on every pool acquire.
static var _outfit_mats: Dictionary = {}
var outfit := ""
var _military_pack: BoneAttachment3D

func refresh_military_pack() -> void:
	if is_instance_valid(_military_pack): _military_pack.queue_free(); _military_pack = null
	var profile: Dictionary = get_meta("military_profile",{})
	if not profile.get("pack",false) or get_meta("searched",false) or (has_meta("corpse_loot") and not (get_meta("corpse_loot") as Dictionary).has("military_backpack")): return
	var skeleton := _model.find_children("*","Skeleton3D",true,false)
	if skeleton.is_empty(): return
	var rig := skeleton[0] as Skeleton3D
	var bone := rig.find_bone("chest") if v3 else rig.find_bone("spine")
	var path := "res://assets/items/worn/military_backpack.glb"
	if bone < 0 or not ResourceLoader.exists(path): return
	_military_pack = BoneAttachment3D.new(); _military_pack.bone_name = rig.get_bone_name(bone); rig.add_child(_military_pack)
	var pack: Node3D = load(path).instantiate()
	_military_pack.add_child(pack)
	for mesh: MeshInstance3D in pack.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end = 50
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if material != null: material.vertex_color_use_as_albedo = true
	var desired := rig.global_transform.affine_inverse() * _model.global_transform * Transform3D(Basis.IDENTITY,Vector3(0,.78,.25))
	pack.transform = rig.get_bone_global_rest(bone).affine_inverse() * desired
var hit_model := ""     # W21: the glb whose own mesh shots are tested against ("" -> capsule zones)
var _v3_vi := 0   # which body layout this instance loaded (fixed for its life, through pool reuse)
func set_outfit(o: String) -> void:
	if not v3 or _model == null or o == outfit:
		return
	outfit = o
	var vi := _v3_vi
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if o == "":
			mi.material_override = null
			continue
		var key := "%d_%s" % [vi, o]
		if not _outfit_mats.has(key):
			var path := "res://assets/infected/v3/infected_v3_%d_%s.png" % [vi, o]
			var base := mi.mesh.surface_get_material(0)
			if not ResourceLoader.exists(path) or not base is StandardMaterial3D:
				return
			var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_texture = load(path)
			_outfit_mats[key] = m
		mi.material_override = _outfit_mats[key]


func _apply_coat(id:int)->void:
	if _coats.is_empty():return
	for mesh:MeshInstance3D in _coat_meshes:mesh.material_override=_coats[posmod(id,2)]
func _play_once(n: String) -> void:
	if anim == null or not anim.has_animation(n): return
	anim.speed_scale = 1.0
	anim.play(n, 0.12)
	anim.seek(0.0, true)
	clip = n
	_once_t = anim.get_animation(n).length - 0.08


## v3: clips picked by state, playback scaled by actual travel speed so planted boots hold the ground.
func _animate_v3(delta: float) -> void:
	var travel := speed_now if _gait_speed < 0 else minf(_gait_speed, speed_now)
	var yr := wrapf(rotation.y - _v3_last_yaw, -PI, PI) / maxf(delta, 0.0001)
	_v3_last_yaw = rotation.y
	turn_rate = lerpf(turn_rate, yr, minf(1.0, delta * 10.0))
	if _once_t > 0.0:
		_once_t -= delta
		_v3_advance(delta)
		return
	var want := "idle"
	var scale := 1.0
	if crawling:
		want = "crawl"
		scale = clampf(travel / float(V3_SPEED["crawl"]), 0.2, 2.0) if travel > 0.02 else 0.0
	elif feeding and travel < 0.08:
		want = "feed"
	elif _attack_windup >= 0.0:
		want = "attack"
		scale = 0.45 / 0.35   # the clip's bite lands at 45 % of its second; the windup is 0.35 s
	elif _bo != null or _bdoor:
		want = "bash"
	elif travel > 0.08 or _vault_t >= 0.0:
		want = "chase" if (state == State.CHASE and travel > 1.3) or _vault_t >= 0.0 else "shamble"
		if want == "chase" and travel > SPRINT_FROM and _vault_t < 0.0 and anim.has_animation("sprint"): want = "sprint"   # W21 runner
		scale = clampf(travel / float(V3_SPEED[want]), 0.15, 2.2) if _vault_t < 0.0 else 1.2   # (a 0.45 floor slid the boots 25 cm when wading)
	elif absf(turn_rate) > V3_TURN_STEP and _vault_t < 0.0:
		want = "turn_l" if turn_rate > 0.0 else "turn_r"   # + yaw = a left turn seen from above
		scale = clampf(absf(turn_rate) / V3_TURN_W, 0.6, 3.0)
	if want != clip:
		anim.play(want, 0.6 if "feed" in [want, clip] else (0.15 if want in ["shamble", "chase", "sprint", "turn_l", "turn_r"] else 0.25))   # kneeling down / getting up: a slow blend   # short blends: a long one slid the boots
		var from_loco := clip in ["shamble", "chase", "sprint"]
		clip = want
		if want == "attack": anim.seek(0.0, true)
		elif want in ["shamble", "chase", "sprint"] and not from_loco:
			# set off from standing at the cycle point where the left boot is planted under the body and the right is
			# swinging: the blend then only lifts a foot instead of dragging both from the rest pose (slid 25 cm)
			anim.seek(anim.get_animation(want).length * (0.31 if want == "shamble" else 0.25), true)
	anim.speed_scale = scale
	_v3_advance(delta)


## Manual advance (same tick as the AI, so far-away throttled zombies also animate less), then overrides the clips
## cannot know about: a crawler's legs are gone.
func _v3_advance(delta: float) -> void:
	# during the get-up blend, start every frame from rest: bones the clip does not key (the pelvis) would otherwise
	# keep last frame's blended value and the lerp toward "current" never left the lying pose
	if _blend_t >= 0.0 and _skin != null: _skin.reset_bone_poses()
	anim.advance(delta)
	_swing_t += delta * (1.2 + speed_now * 2.6)
	# (W21 Reduced gore: a crawler keeps its legs - the thighs are no longer scaled away every frame)
	if state != State.DEAD and _skin != null: _posture()
	if _blend_t >= 0.0 and _skin != null:   # out of the lying ragdoll pose into the get-up clip
		_blend_t += delta
		var k := smoothstep(0.0, GETUP_BLEND_S, _blend_t)
		for b in _blend_from:
			var f: Array = _blend_from[b]
			_skin.set_bone_pose_position(b, (f[0] as Vector3).lerp(_skin.get_bone_pose_position(b), k))
			_skin.set_bone_pose_rotation(b, (f[1] as Quaternion).slerp(_skin.get_bone_pose_rotation(b), k))
		if _blend_t >= GETUP_BLEND_S: _blend_t = -1.0; _blend_from.clear()

## Additive posture over the clip pose just advanced: lean, head tilt / droop, a dead arm, a limp on a broken leg.
func _posture() -> void:
	if _pb.is_empty(): _bind_posture()
	if _pb.is_empty(): return
	var sk := _skin
	_keyed_now = _keyed_for(anim.current_animation)
	if lean > 0.0 and not crawling:
		for b in [_pb.spine2, _pb.chest]:
			if b >= 0: sk.set_bone_pose_rotation(b, _base(b) * Quaternion(Vector3.RIGHT, lean * 0.5 * POSTURE_FWD))
	if _pb.head >= 0:
		sk.set_bone_pose_rotation(_pb.head, _base(_pb.head) * Quaternion(Vector3.RIGHT, head_droop * POSTURE_FWD) * Quaternion(Vector3.BACK, head_tilt))
	if dangle_arm >= 0 or arms_broken > 0:
		var sides: Array = [dangle_arm] if dangle_arm >= 0 else []
		if arms_broken > 0 and sides.is_empty(): sides = [0 if arm_hp[0] <= 0.0 else 1]
		for sd: int in sides:
			var sw := sin(_swing_t + float(sd)) * 0.14 * clampf(speed_now / 1.5, 0.15, 1.0)   # it swings with the gait
			for b: int in [_pb.upperarm[sd], _pb.forearm[sd]]:
				if b >= 0 and _hang.has(b): sk.set_bone_pose_rotation(b, _base(b).slerp(_hang[b], 0.85) * Quaternion(Vector3.RIGHT, sw))
	if legs_broken == 1 and not crawling:
		var bs := 0 if leg_hp[0] <= 0.0 else 1
		for b: int in [_pb.thigh[bs], _pb.shin[bs]]:   # the broken leg stays stiff and drags
			if b >= 0 and _hang.has(b): sk.set_bone_pose_rotation(b, _base(b).slerp(_hang[b], 0.6))
		if _pb.pelvis >= 0: sk.set_bone_pose_rotation(_pb.pelvis, _base(_pb.pelvis) * Quaternion(Vector3.BACK, deg_to_rad(6.0) * (1.0 if bs == 0 else -1.0)))

## The pose the layer builds on: the clip's pose when the playing clip keys that bone, else the rest pose. Building on
## an un-keyed bone's current pose compounded every advance (a limping infected's pelvis spun it into the air).
var _keyed_now := {}
var _keyed_cache := {}
func _base(b: int) -> Quaternion:
	return _skin.get_bone_pose_rotation(b) if _keyed_now.has(b) else _skin.get_bone_rest(b).basis.get_rotation_quaternion()

func _keyed_for(clip_name: String) -> Dictionary:
	if _keyed_cache.has(clip_name): return _keyed_cache[clip_name]
	var out := {}
	if anim.has_animation(clip_name):
		var a: Animation = anim.get_animation(clip_name)
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				var bn := String(a.track_get_path(t)).get_slice(":", 1)
				var bi := _skin.find_bone(bn)
				if bi >= 0: out[bi] = true
	_keyed_cache[clip_name] = out
	return out

## Bone ids + the idle clip's arm / leg rotations (the "hanging" target), sampled once per model.
func _bind_posture() -> void:
	var sk := _skin
	var f := func(n: String) -> int: return sk.find_bone(n)
	_pb = {"spine2": f.call("spine2"), "chest": f.call("chest"), "head": f.call("head"), "pelvis": f.call("pelvis"),
		"upperarm": [f.call("upperarm.L"), f.call("upperarm.R")], "forearm": [f.call("forearm.L"), f.call("forearm.R")],
		"thigh": [f.call("thigh.L"), f.call("thigh.R")], "shin": [f.call("shin.L"), f.call("shin.R")]}
	if _pb.head < 0: _pb = {}; return
	var idle: Animation = anim.get_animation("idle") if anim.has_animation("idle") else null
	if idle == null: return
	for b: int in _pb.upperarm + _pb.forearm + _pb.thigh + _pb.shin:
		if b < 0: continue
		var ti := -1
		for t in idle.get_track_count():
			if idle.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(idle.track_get_path(t)).ends_with(":" + sk.get_bone_name(b)): ti = t; break
		if ti >= 0: _hang[b] = idle.rotation_track_interpolate(ti, 0.5)

func _animate(delta:float)->void:
	if v3:
		_animate_v3(delta)
		return
	var travel:=speed_now if _gait_speed<0 else minf(_gait_speed,speed_now)
	var stride:=lerpf(.85,1.30,clampf(travel/CHASE_SPEED,0,1))
	_phase+=delta*travel*TAU/(stride*maxf(.1,_model.scale.y))
	var amp:=clampf(travel/CHASE_SPEED,0,1)*.48
	for i in mini(2,_legs.size()):
		var wave:=sin(_phase+i*PI)
		if _legs[i]!=null:_legs[i].rotation.x=wave*amp
		if _knees[i]!=null:_knees[i].rotation.x=-maxf(0,-wave)*amp*.9
		var reach:= .60 if state==State.CHASE else .08
		if _attack_windup>=0:reach=.90+sin((.35-_attack_windup)/.35*PI)*.35
		elif state==State.CHASE and _cd>COOLDOWN-.75:reach=lerpf(.60,.90,smoothstep(COOLDOWN-.75,COOLDOWN-.35,_cd))
		elif _bo!=null or _bdoor:reach=.6+.25*sin(_state_t*6+i)
		if _arms[i]!=null:_arms[i].rotation.x=reach-wave*amp*.3
		if _elbows[i]!=null:_elbows[i].rotation.x=.15+amp*.1
	var close_detail:=player==null or global_position.distance_squared_to(player.global_position)<GROUND_GAIT_M*GROUND_GAIT_M
	var grounded:=close_detail and travel>.03 and _gait_speed>=0 and not crawling and _vault_t<0 and _stagger<=0 and state not in [State.SLEEP,State.DEAD]
	_model.rotation.z=sin(_state_t*12)*.10*clampf(_stagger/.5,0,1)
	if grounded and _ankle_frames.size()==2:
		_gait.solve(self,_phase,stride)
	else:
		_gait.reset()
		if not crawling and _vault_t<0 and state not in [State.SLEEP,State.DEAD] and (_wake_tween==null or not _wake_tween.is_running()):_model.position.y=0
	_deform_skin()

func _deform_skin() -> void:
	if _skin == null:return
	if _skin_frames.size()!=_skin_drivers.size():_bind_skin_drivers()
	# Existing logical joints drive skin in the exported rest frame. Damage and
	# movement remain authoritative gameplay outcomes, independent of animation.
	for entry:Array in _skin_frames:
		var driver:Node3D=entry[1]
		var local:Basis=entry[2]*Basis.from_euler(driver.rotation)*entry[3]
		_skin.set_bone_pose_rotation(entry[0],local.get_rotation_quaternion())
	for i in _ankle_frames.size():
		var entry:Array=_ankle_frames[i]
		var rotation_basis:Basis=_gait.ankle_bases[i] if _gait.active else Basis.IDENTITY
		var local:Basis=entry[1]*rotation_basis*entry[2]
		_skin.set_bone_pose_rotation(entry[0],local.get_rotation_quaternion())
	if _spine_bone>=0:
		var anticipation:=sin(clampf((.35-_attack_windup)/.35,0,1)*PI)*.10 if _attack_windup>=0 else 0.0
		_skin.set_bone_pose_rotation(_spine_bone,_spine_rest*Quaternion(Vector3.RIGHT,anticipation))
	if _head_bone>=0:
		_skin.set_bone_pose_rotation(_head_bone,_head_rest*Quaternion(Vector3.UP,sin(_state_t*1.2)*(.09 if state==State.INVESTIGATE else .015)))

func _bind_skin_drivers()->void:
	if _skin==null:return
	_skin_frames.clear()
	_ankle_frames.clear()
	for bone:int in _skin_drivers:
		var frame:=_skin.get_bone_global_rest(bone).basis.orthonormalized()
		_skin_frames.append([bone,_skin_drivers[bone],_skin.get_bone_rest(bone).basis*frame.inverse(),frame])
	for side:String in ["l","r"]:
		var bone:=_skin.find_bone("skin_zombie_ankle_"+side)
		if bone>=0:
			var frame:=_skin.get_bone_global_rest(bone).basis.orthonormalized()
			_ankle_frames.append([bone,_skin.get_bone_rest(bone).basis*frame.inverse(),frame])
	_spine_bone=_skin.find_bone("spine");_head_bone=_skin.find_bone("head")
	if _spine_bone>=0:_spine_rest=_skin.get_bone_rest(_spine_bone).basis.get_rotation_quaternion()
	if _head_bone>=0:_head_rest=_skin.get_bone_rest(_head_bone).basis.get_rotation_quaternion()

## Original joint acting; gameplay death has already happened before this runs.
func _death_pose(t:float)->void:
	_gait.reset()
	var fold:=smoothstep(0.0,.55,t)
	var fall:=smoothstep(.12,1.0,t)
	var side:float=-1.0 if posmod(_id,2)==0 else 1.0
	var buckle:=sin(t*PI)*.32
	var target:Array[Vector3]=[Vector3(.02,.02,-.45),Vector3(.02,-.02,.30),Vector3.ZERO,Vector3.ZERO,Vector3(-.04-buckle,0,0),Vector3(-.01-buckle*.6,0,0),Vector3(0,0,-.20),Vector3(0,0,.35)]
	var joints:Array=_arms+_legs+_knees+_elbows
	for i in joints.size():
		if joints[i]!=null:joints[i].rotation=_death_start_joints[i].lerp(target[i],fold)
	_deform_skin()
	if _skin!=null:
		if _spine_bone>=0:_skin.set_bone_pose_rotation(_spine_bone,_spine_rest*Quaternion(Vector3.RIGHT,-.16*fold*(1-smoothstep(.65,1.0,t))))
		if _head_bone>=0:_skin.set_bone_pose_rotation(_head_bone,_head_rest*Quaternion(Vector3.UP,side*.24*fold))
	_model.rotation=_death_start_rotation.lerp(Vector3(-PI/2+_death_ground_pitch,0,side*.025+_death_ground_roll),fall)
	_settle_corpse()

## Cache extremal vertices per weighted body region once for the shared model.
## These are visual support probes, not new collision shapes or rigid bodies.
func _prepare_contact_samples()->void:
	if _skin==null or not _contact_templates.is_empty():return
	var model_key:=_model.scene_file_path
	if _contact_models.has(model_key):_contact_templates=_contact_models[model_key];return
	for mi:MeshInstance3D in _model.find_children("*","MeshInstance3D",true,false):
		if mi.skin==null:continue
		var bone_ids:=PackedInt32Array();var binds:Array[Transform3D]=[]
		for i in mi.skin.get_bind_count():
			var bone:=_skin.find_bone(mi.skin.get_bind_name(i))
			if bone<0:bone=mi.skin.get_bind_bone(i)
			bone_ids.append(bone);binds.append(mi.skin.get_bind_pose(i))
		for surface in mi.mesh.get_surface_count():
			var ar:=mi.mesh.surface_get_arrays(surface);var vertices:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
			var slots:PackedInt32Array=ar[Mesh.ARRAY_BONES];var weights:PackedFloat32Array=ar[Mesh.ARRAY_WEIGHTS]
			var stride:=int(weights.size()/vertices.size());var extremes:Dictionary={}
			for i in vertices.size():
				var main:=0
				for j in stride:
					if weights[i*stride+j]>weights[i*stride+main]:main=j
				var region:=slots[i*stride+main]
				for axis in 3:
					for direction:int in [-1,1]:
						var key:=region*6+axis*2+(1 if direction>0 else 0)
						if not extremes.has(key) or vertices[i][axis]*direction>vertices[extremes[key]][axis]*direction:extremes[key]=i
			var points:Array=[];var used:Dictionary={}
			for i:int in extremes.values():
				if used.has(i):continue
				used[i]=true;points.append([vertices[i],slots.slice(i*stride,(i+1)*stride),weights.slice(i*stride,(i+1)*stride)])
			_contact_templates.append({"bone_ids":bone_ids,"binds":binds,"points":points})
	_contact_models[model_key]=_contact_templates

func _corpse_floor(p:Vector3)->float:
	for bunker:SouthRidgeBunker in SouthRidgeBunker.instances:
		if not bunker.in_void(global_position+Vector3.UP*.5):continue
		var buried_floor:float=bunker.floor_at_world(Vector3(p.x,global_position.y,p.z))
		if not is_nan(buried_floor):return buried_floor
	if terrain==null or terrain.data==null:return global_position.y
	var h:float=terrain.data.get_height(Vector3(p.x,0,p.z))
	if is_nan(h):return global_position.y
	h=RoadNet.lift(IceField.lift(h,p.x,p.z),p.x,p.z,global_position.y)
	for cb in cabins:
		if absf(cb.position.x-p.x)<9 and absf(cb.position.z-p.z)<9:
			var floor_h:float=cb.floor_at(p.x,p.z,h)
			if not is_nan(floor_h):return floor_h
	return h

func _settle_corpse(max_lift:=INF)->void:
	if _skin==null:return
	_prepare_contact_samples()
	_model.position.y=0
	var offset:=-INF
	for group:Dictionary in _contact_templates:
		var matrices:Array[Transform3D]=[]
		for i in group.bone_ids.size():matrices.append(_skin.get_bone_global_pose(group.bone_ids[i])*group.binds[i])
		for point:Array in group.points:
			var local:=Vector3.ZERO
			for j in point[1].size():local+=(matrices[point[1][j]]*point[0])*point[2][j]
			var p:Vector3=_skin.global_transform*local
			offset=maxf(offset,_support_floor(p)+.04-p.y)
	if is_finite(offset):
		# a capped (lying-pose) settle only ever lifts: pulling the body down to the probes sank it into the snow
		if is_finite(max_lift):offset=clampf(offset,0.0,max_lift)
		_model.position.y=offset/maxf(.001,global_basis.get_scale().y)

## Static local ground at 10 cm spacing; share the four samples across probes.
## Discontinuous floor edges take the higher support instead of interpolating
## down through a threshold. This cache only affects the falling visual skin.
func _support_floor(p:Vector3)->float:
	var q:=Vector2(p.x,p.z)*10
	var cell:=Vector2i(floori(q.x),floori(q.y));var frac:=q-Vector2(cell)
	var heights:Array[float]=[]
	for corner:Vector2i in [Vector2i.ZERO,Vector2i(1,0),Vector2i(0,1),Vector2i.ONE]:
		var key:=cell+corner
		if not _death_floor_cache.has(key):_death_floor_cache[key]=_corpse_floor(Vector3(key.x*.1,p.y,key.y*.1))
		heights.append(_death_floor_cache[key])
	if heights.max()-heights.min()>.065:return heights.max()
	return lerpf(lerpf(heights[0],heights[1],frac.x),lerpf(heights[2],heights[3],frac.x),frac.y)


func is_dead() -> bool:
	return state == State.DEAD


func _wake() -> void:
	if state != State.SLEEP:
		return
	state = State.INVESTIGATE
	_state_t = 0.0
	_stagger = 1.2
	if v3:
		_play_once("rise")   # 1.8 s: pushes up, a knee under, stands
		_stagger = 1.8
		return
	_wake_tween=create_tween()
	_wake_tween.tween_property(_model, "rotation:x", 0.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_wake_tween.parallel().tween_property(_model, "position:y", 0.0, 1.0)


func _make_crawler() -> void:
	crawling = true
	for lg in _legs:
		if lg != null:
			lg.visible = false
	if not v3:
		_model.position.y = -0.55
		_model.rotation.x = 0.35
	# W21 (Reduced gore, no dismemberment): a v3 crawler keeps its legs - the crawl clip drags them, broken, behind it
	if _skin != null and not v3:
		for side:String in ["skin_zombie_leg_l","skin_zombie_leg_r"]:
			var bone:=_skin.find_bone(side)
			if bone>=0:_skin.set_bone_pose_scale(bone,Vector3.ONE*.001)


## 1.0 above -24 C; stiffening to 0.5 at -32 C; idle zombies stand frozen below -32 C.
func _cold_mult() -> float:
	if ambient_c > -24.0:
		return 1.0
	if ambient_c < -32.0 and state == State.IDLE:
		return 0.0
	return lerpf(1.0, 0.5, clampf((-24.0 - ambient_c) / 8.0, 0.0, 1.0))
