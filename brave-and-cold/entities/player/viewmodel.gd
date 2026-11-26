class_name Viewmodel
extends Node3D
## First-person tools with an articulated Blender hand rig. Grip changes blend
## bone rotations on the same skin, keeping wrists attached through bolt operation.

const HANDS := "res://assets/models/viewmodel/survivor_hand_rig.glb"
const AXE := "res://assets/models/viewmodel/vm_axe.glb"
const RIFLE := "res://assets/models/viewmodel/vm_rifle.glb"
const SWING_LEN := 0.82
const FIRE_LEN := 1.05
const AXE_WRIST := Vector3(0.106, 0.006, -0.032)
const RIFLE_WRIST_R := Vector3(0.070, 0.026, 0.175)
const RIFLE_WRIST_L := Vector3(-0.059, -0.041, -0.266)
const BOLT_WRIST := Vector3(0.148, 0.004, 0.155)
const SLEEVE_LENGTH := 0.52
const SLEEVE_R := Vector3.BACK
const SLEEVE_L := Vector3.BACK
const FIST_ROLL := -12.0
## H1 arms: real two-bone arms from fixed shoulders (camera space, metres). The old sleeves ran from the wrist to a
## fixed "elbow" 30 cm *behind* the eye, so every forearm was one long pole out of the screen corner and the hand had
## to bend 60-90 deg at the wrist to meet the weapon. Now: shoulder -> elbow -> wrist with anatomical lengths; the elbow
## swivel is chosen each frame to keep the wrist inside its range (flex/extension, radial/ulnar deviation).
const SHOULDER_R := Vector3(0.19, -0.26, 0.06)
const SHOULDER_L := Vector3(-0.19, -0.26, 0.06)
const UPPER_ARM := 0.30
const FOREARM := 0.265
const SHOULDER_REACH := 0.09      # scapula protraction toward a far hand before the arm would have to stretch
const FLEX_LIM := 50.0            # comfortable wrist flexion / extension (deg)
const DEV_LIM := 22.0             # comfortable radial / ulnar deviation (deg)
const BEND_MAX := 26.0            # most a wrist may visibly bend: past it the hand turns about the palm toward the arm
const PALM := Vector3(0.0, 0.0, -0.065)   # palm centre in hand-rig space (wrist at the origin, fingers toward -Z)
const CLAMP_MAX := 10.0           # the clamp is a last resort: more than this and the hand visibly leaves the grip
const GRIP_PIVOT := Vector3(0.0, -0.032, -0.060)  # centre of the held wood, behind the palm (rig space)
const ROLLS_R := [-45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0]
const ROLLS_L := [-45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0]
const ROLLS_L_ADS := [-45.0, -30.0, -15.0, 0.0, 10.0]
const SLIDES_L := [0.0, -0.05, -0.10, -0.15]
const SLIDES_L_ADS := [0.0, -0.05]   # aimed: the support hand stays out on the fore-end (slid back it loomed over the sights)
const MAG_ROT := Vector3(-45.0, -15.0, 0.0)   # deg (x, y, z) about the palm, magazine hand (swept: 53 -> 21 deg)
const BOLT_CANT := 12.0            # deg the rifle rolls (bolt side up) while the bolt is worked
const AXE_SCALE := 1.0             # was 1.2: a 0.62 m hatchet filled a quarter of the frame; 0.52 m is a real camp hatchet
const AXE_CLAMP := 0.0             # hatchet: no clamp - the authored hammer grip reads right (side / top reviewed);
                                  # the bend metric (rig +Z) does not hold for ToolGrip and reads ~90 deg
const ROLLS_KNOB := [-30.0, -15.0, 0.0, 15.0, 30.0]   # bolt hand: past this it rolls over the scope eyepiece
const ROLLS_BOLT := [-60.0, -45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0, 60.0]
var dbg := {}                     # review flags: nofit / nowrap / noclamp
var ik := {"r": {}, "l": {}}      # last solve per arm (tests / debug): elbow, shoulder, flex, dev, stretch, shift
var _swivel := {"r": 0.25, "l": 0.25}
var _fit := {"r": Vector2.ZERO, "l": Vector2.ZERO}   # smoothed grip roll (deg) / slide (m): no frame-to-frame pops
var _fit_goal := {"r": Vector2.ZERO, "l": Vector2.ZERO}
var _fit_age := {"r": 99, "l": 2}  # frames since the roll / slide grid was searched (staggered L / R)
const FIT_EVERY := 5               # full grid search every N frames per hand (it cost ~2.5 ms a frame every frame)
var _ak := 0.0                    # aim blend this frame (ADS shoulder / elbow)
const SHOULDER_R_ADS := Vector3(0.13, -0.20, 0.10)   # aimed: butt in the shoulder pocket, shoulder rolled in and up
var _base := Transform3D.IDENTITY
var _su_r: MeshInstance3D         # upper-arm sleeves (elbow -> shoulder)
var _su_l: MeshInstance3D
const TUCK_FAR := 0.80             # W19l: wall this close starts the tuck (eye -> hit, metres)
const TUCK_FULL := 0.45            # fully tucked (the player's collision radius is 0.35)
var _tuck_pivot := Vector3(0.10, -0.23, -0.36)    # trigger hand in base space, refreshed while untucked
const TUCK_PITCH := 24.0   # muzzle down: lowered, still in view (38 dropped the pistol off the frame)
const TUCK_YAW := 10.0
const AIM_POS := Vector3(0.0, -0.098, -0.16)   # rear sight 0.35 m ahead of the eye, sight line on the view axis
const BOLT_ORIGIN := Vector3(0.0, 0.046, 0.06)

var detail_enabled := false
var player: Player
var game_clock:GameClock
var watch:Node3D
var watch_hour:Node3D
var watch_minute:Node3D
var treatment_pending:=""
var _cosmetic:=false
var _roll:Node3D
var _bottle:Node3D
var watch_override:=false # deterministic render/test fixture
var _watch_k:=0.0
var mode := "fists"  # fists | axe | rifle
const GLOVES := ["hide_mitts", "wolf_mitts", "work_gloves"]
const GLOVE_TINT := {"hide_mitts": Color(0.58, 0.42, 0.27), "wolf_mitts": Color(0.50, 0.47, 0.44), "work_gloves": Color(0.46, 0.33, 0.22)}
var hand_cold := 0.0    # GameWorld: 0 warm .. 1 numb (hand frostbite risk + air) -> bare skin colour
var glove_item := ""  # Existing inventory hands slot; bare when no mitts are worn.
var _right: SurvivorHandRig
var _left: SurvivorHandRig
var freeze_t := -1.0  # debug: hold animation at this time
var _axe: MeshInstance3D
var _hammer: MeshInstance3D
var work_kind := ""
var work_elapsed := 0.0
var work_duration := 0.0
var work_period := 1.0
var _work_tail := -1.0
var _work_offset := 0.0
var _hammer_entry:=Transform3D.IDENTITY
var _rifle: WeaponPresentation
var _bolt: Node3D
var weapon_id := "timber_bolt_carbine"
var pistol_empty := false
var revolver_state := RevolverCylinder.normalize({})
var revolver_reload_t := -1.0
var revolver_reload_rounds := 0
var revolver_load_index := -1
var scoped_view := false
var light_on := false   # weapon light switched on (GameWorld: L key, battery)
var torch_on := false   # handheld flashlight in the left hand (GameWorld: L with the rifle lowered)
var torch_beam: Node3D  # lamp face of the held flashlight (GameWorld parents its SpotLight here)
var _torch: Node3D
var _torch_spill: OmniLight3D
const TORCH_GLB := "res://assets/weapons/v3/lights/flashlight_hand.glb"
var _weapon_clip := ""
var _weapon_clip_t := 0.0
var _guard_k := 0.0
var _combat_hold := 0.0
var _sl_r: MeshInstance3D
var _sl_l: MeshInstance3D
var _cur := ""
var _equip := 0.0
var _swing_t := -1.0
var _swing_axe := true
var _swing_speed := 1.0
var _fire_t := -1.0
var _kick := 1.0
var _bob := 0.0
var _clock := 0.0
var _prev_yaw := 0.0
var _prev_pitch := 0.0
var _sway := Vector2.ZERO
var _sprint_k := 0.0
var _flash: OmniLight3D
var _push := 0.0
var _was_dead := false


func _ready() -> void:
	_roll=(load("res://assets/maintenance/dressing_roll.glb") as PackedScene).instantiate();add_child(_roll);_roll.visible=false
	_bottle=(load("res://assets/opening_props/field_flask.glb") as PackedScene).instantiate();add_child(_bottle);_bottle.visible=false
	# Uncapped field flask during the sip; inventory retains its reusable container.
	for part:String in ["FlaskCap"]:
		var n:=_bottle.find_child(part,true,false) as Node3D
		if n!=null:n.visible=false
	watch=(load("res://assets/wristwatch/field_watch.glb") as PackedScene).instantiate()
	add_child(watch);watch.visible=false
	watch_hour=watch.find_child("HourHand",true,false)
	watch_minute=watch.find_child("MinuteHand",true,false)
	# Seat the existing bracelet on the narrower anatomical forearm. Keep the
	# dial circular; only the leather loop needs a different cross-section.
	var band := watch.find_child("Surface_rubber",true,false) as Node3D
	if band != null: band.scale=Vector3(.82,.57,1)
	for part:Node3D in watch.get_children():
		if part != band: part.position.y-=.012
	_right = SurvivorHandRig.new()
	_right.name = "RightHand"
	_right.detail_enabled = detail_enabled
	add_child(_right)
	_left = SurvivorHandRig.new()
	_left.name = "LeftHand"
	_left.detail_enabled = detail_enabled
	_left.mirrored = true
	add_child(_left)
	var sleeves := "res://assets/environment_detail/viewmodel/winter_sleeves.glb" if detail_enabled else HANDS
	_sl_r = _pick(sleeves, "vm_sleeve_r")
	_sl_l = _pick(sleeves, "vm_sleeve_l")
	_su_r = _sl_r.duplicate() as MeshInstance3D; add_child(_su_r)
	_su_l = _sl_l.duplicate() as MeshInstance3D; add_child(_su_l)
	_axe = _pick(AXE, "vm_axe")
	# P1: forged head (ground bevel, hammer scale, rust) - the uniform glossy steel mirrored the sky as a blue block
	for i in _axe.mesh.get_surface_count():
		var am := _axe.get_surface_override_material(i)
		if am != null and am.resource_name == "vm_steel":
			var hm := ShaderMaterial.new(); hm.shader = preload("res://entities/player/vm_axe_head.gdshader"); hm.resource_name = "vm_axe_head"
			_axe.set_surface_override_material(i, hm)
	_hammer = _pick("res://assets/survival_props/work_hammer.glb", "work_hammer")
	_hammer.visible = false
	_rifle = WeaponPresentation.new(); add_child(_rifle); _rifle.set_weapon(weapon_id)
	_bolt = _rifle.model.find_child(weapon_id+"__Pivot_Bolt",true,false)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.72, 0.38)
	_flash.omni_range = 6.0
	_flash.light_energy = 0.0
	_flash.shadow_enabled = false
	_flash.position = Vector3(0.0, 0.040, -0.76)
	add_child(_flash)


func _pick(path: String, node_name: String) -> MeshInstance3D:
	var root := (load(path) as PackedScene).instantiate()
	var found := _take_part(root, node_name)
	root.free()
	return found


func _take_part(root: Node, node_name: String) -> MeshInstance3D:
	var found := root.find_child(node_name, true, false) as MeshInstance3D
	assert(found != null, "Missing viewmodel mesh: " + node_name)
	found.owner = null
	found.get_parent().remove_child(found)
	for i in found.mesh.get_surface_count():
		var m := found.mesh.surface_get_material(i) as StandardMaterial3D
		if m != null:
			m = m.duplicate() as StandardMaterial3D
			found.set_surface_override_material(i, m)
			m.vertex_color_use_as_albedo = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			# Weathered wood and subdued blued steel fit the pale winter palette.
			# Preserve existing item geometry and texture resources.
			if m.resource_name == "vm_beech":
				m.albedo_color = Color(0.68, 0.60, 0.52)
				m.roughness = 0.78
			elif m.resource_name in ["vm_blued", "vm_steel"]:
				m.albedo_color = Color(0.55, 0.58, 0.62)
				m.roughness = 0.65
			elif m.resource_name == "survivor_cloth":
				m.albedo_texture = load("res://assets/models/viewmodel/parka_fabric.png")
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 5.0
			if detail_enabled:
				if m.resource_name in ["vm_beech", "vm_ash", "vm_walnut"]:
					m.normal_enabled = true
					m.normal_texture = preload("res://assets/environment_detail/textures/timber_nrm.png")
					m.normal_scale = 0.35
					m.roughness_texture = m.normal_texture
					m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
				elif m.resource_name in ["vm_blued", "vm_steel"]:
					m.roughness = 0.48
					m.metallic = 0.65
				elif m.resource_name == "survivor_cloth":
					m.roughness = 0.96
					m.metallic_specular = 0.15
	found.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(found)
	return found


## P1: bring a lowered / holstered hand or tool straight up (an attack from the empty view swings at once,
## rising from below instead of waiting for the lower-then-raise equip cycle)
func raise_now(m: String) -> void:
	if _cur == m: return
	mode = m; _cur = m
	_equip = minf(_equip, 0.35)


## W21: start_t > 0 starts the stroke part-way (a power swing comes down from the already wound-up hatchet).
func swing(has_axe: bool, speed := 1.0, start_t := 0.0) -> void:
	_swing_axe = has_axe
	_swing_speed = speed
	_swing_t = start_t
	if not has_axe: _combat_hold = .8


var flash_mult := 1.0   # GameWorld: 0 with a moderator, 1.4 with a muzzle brake
signal mech(event: String)   # action foley (bolt / lever) at fixed points of the cycle clip -> GameAudio.mech
var _cycle_prev := -1.0
## Fractions of the 0..0.9 cycle clip where each part moves (probed on the v3 clips: ranger bolt back .18-.36, forward .62-.76; lever open .0-.30, closes ~.86).
const BOLT_EVENTS := [[0.04, "bolt_up"], [0.22, "bolt_back"], [0.62, "bolt_fwd"], [0.79, "bolt_down"]]
const LEVER_EVENTS := [[0.03, "lever_open"], [0.80, "lever_close"]]
## Reload foley (probed on the v3 clips: magazine out .36-1.04, in 1.28-1.88; empty reloads then work the
## action 1.92-2.68; lever loading gate .12-.28, round in by .56). [time, event, who: all|bolt|semi|lever]
const RELOAD_EVENTS := {
	"reload_tactical": [[0.32, "mag_release", "all"], [0.40, "mag_out", "all"], [1.30, "mag_in", "all"], [1.84, "mag_seat", "all"]],
	"reload_empty": [[0.32, "mag_release", "all"], [0.40, "mag_out", "all"], [1.30, "mag_in", "all"], [1.84, "mag_seat", "all"],
		[1.94, "bolt_up", "bolt"], [2.00, "bolt_back", "bolt"], [2.42, "bolt_fwd", "bolt"], [2.74, "bolt_down", "bolt"],
		[1.94, "charge_back", "semi"], [2.40, "bolt_release", "semi"]],
	"reload_insert": [[0.10, "round_insert", "lever"], [0.30, "gate_close", "lever"]],
	"reload_start": [[0.30, "gate_close", "lever"]],                                   # thumb finds the gate
	"reload_end": [[0.12, "lever_open", "lever"], [0.34, "lever_close", "lever"]],   # work the lever to chamber
}
var _clip_prev := -1.0

func fire() -> void:
	_kick = 1.0
	_fire_t = 0.0
	_cycle_prev = -1.0


func dry() -> void:
	mech.emit("dry_click")
	_kick = 0.25
	_fire_t = 0.0


static func _sstep(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Swing angles over time: x = hand pitch about the shoulder (deg), y = sweep (deg). Windup, hold, chop, recover.
func _swing_curve(t: float) -> Vector2:
	if t < 0.16:
		var k := _sstep(t / 0.16)
		return Vector2(34.0 * k, 10.0 * k)
	if t < 0.25:
		return Vector2(34.0 + 4.0 * _sstep((t - 0.16) / 0.09), 10.0)
	if t < 0.35:
		var k2 := (t - 0.25) / 0.10
		k2 *= k2
		return Vector2(lerpf(38.0, -14.0, k2), lerpf(10.0, -10.0, k2))
	if t < 0.45:
		return Vector2(lerpf(-14.0, -17.0, (t - 0.35) / 0.10), -10.0)
	var k3 := _sstep((t - 0.45) / (SWING_LEN - 0.45))
	return Vector2(lerpf(-17.0, 0.0, k3), lerpf(-10.0, 0.0, k3))


## W19l: walls, buildings, trunks and props tuck the weapon; bodies that move (infected, animals, the player) do not.
static func _tucks_for(c: Variant) -> bool:
	if not (c is Object) or not is_instance_valid(c): return false
	if c is CharacterBody3D or c is RigidBody3D or c is PhysicalBone3D: return false
	if c is Node and ((c as Node).is_in_group("zombies") or (c as Node).is_in_group("animals")): return false
	return c is StaticBody3D or c is CSGShape3D or c is GridMap


static func _about(pivot: Vector3, b: Basis) -> Transform3D:
	return Transform3D(b, pivot) * Transform3D(Basis.IDENTITY, -pivot)


func _process(delta: float) -> void:
	if player == null:
		return
	_clock += delta
	_combat_hold = maxf(0,_combat_hold-delta)
	var guarding := not player.ui_open and (_combat_hold > 0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	_guard_k = move_toward(_guard_k,1.0 if guarding else 0.0,delta*5.0)
	if _weapon_clip != "":
		if player.dead or player.ui_open or mode != "rifle" or work_kind != "" or (player.struggling and _rifle.pistol_motion != null):
			cancel_weapon_clip()
		elif freeze_t < 0 and _rifle.pistol_motion == null:
			var t0 := _weapon_clip_t if _clip_prev >= 0.0 else -1.0
			_weapon_clip_t += delta * clip_speed
			var who := "lever" if _rifle.is_lever_action() else ("bolt" if _rifle.is_bolt_action() else "semi")
			for ev in RELOAD_EVENTS.get(_weapon_clip, []):
				if (ev[2] == "all" or ev[2] == who) and t0 < float(ev[0]) and _weapon_clip_t >= float(ev[0]): mech.emit(String(ev[1]))
			_clip_prev = _weapon_clip_t
			if _weapon_clip_t >= _rifle.clip_length(_weapon_clip): cancel_weapon_clip()
	_roll.visible=false;_bottle.visible=false
	if treatment_pending!="" and not player.ui_open and not player.dead and work_kind=="":
		var kind:=treatment_pending;treatment_pending="";begin_work(kind,1.7);_cosmetic=true
	if _cosmetic:
		if player.aim_k>.1 or _swing_t>=0 or _fire_t>=0 or player.struggling or player.ui_open:end_work(false)
		else:
			work_elapsed+=delta
			if work_elapsed>=work_duration:end_work(false)
	if player.ui_open and work_kind != "": end_work(false)
	if player.dead:
		end_work(false)
		visible = false
		_was_dead = true
		return
	if _was_dead:  # revived: the old code never un-hid the hands/gun
		_was_dead = false
		visible = true
		_cur = ''
		_equip = 0.0
	var gt: Color = GLOVE_TINT.get(glove_item, Color(0.52, 0.38, 0.26))
	var mitts := "trigger" if glove_item == "hide_mitts" else ("full" if glove_item == "wolf_mitts" else "")   # hunter's mitt / fur mitten
	_right.set_gloved(glove_item in GLOVES, gt, mitts)
	_left.set_gloved(glove_item in GLOVES, gt, mitts)
	_right.set_cold(hand_cold); _left.set_cold(hand_cold)
	# equip / mode switching: lower the old thing, raise the new
	if mode != _cur:
		cancel_weapon_clip()
		_equip -= delta * 3.2
		if _equip <= 0.0:
			_equip = 0.0
			_cur = mode
			_swing_t = -1.0
			_fire_t = -1.0
	else:
		_equip = minf(1.0, _equip + delta * 2.6)
	if freeze_t >= 0.0:
		if _swing_t >= 0.0:
			_swing_t = freeze_t
		if _fire_t >= 0.0:
			_fire_t = freeze_t
	else:
		if _swing_t >= 0.0:
			_swing_t += delta * _swing_speed
			if _swing_t > SWING_LEN:
				_swing_t = -1.0
		if _fire_t >= 0.0:
			_fire_t += delta
			if _fire_t > FIRE_LEN:
				_fire_t = -1.0
	# bob / sway / sprint
	var spd := player.speed_now if player.moving else 0.0
	_bob += delta * (2.2 + spd * 1.5)
	var bk := clampf(spd / 3.0, 0.0, 1.6)
	var off := Vector3(sin(_bob) * 0.004 * bk, (cos(_bob*2.0)-1.0) * 0.003 * bk, 0.0)
	# W21: aimed, the sights ARE the shot line (bullets leave along the camera axis) - the idle drift and the
	# mouse-lag sway below are hip-only, else the irons point up to 3 deg off where the round goes on a flick
	var hipk := 1.0 - 0.95 * clampf(player.aim_k, 0.0, 1.0)
	off.y += sin(_clock * 1.7) * 0.0025 * hipk
	off.x += sin(_clock * 0.9) * 0.0015 * hipk
	var dyaw := wrapf(player.yaw - _prev_yaw, -PI, PI)
	var dpitch := player.pitch - _prev_pitch
	_prev_yaw = player.yaw
	_prev_pitch = player.pitch
	var want := Vector2(clampf(-dyaw * 0.9, -0.05, 0.05), clampf(-dpitch * 0.9, -0.04, 0.04))
	_sway = _sway.lerp(want, clampf(delta * 9.0, 0.0, 1.0))
	off += Vector3(_sway.x, _sway.y, 0.0) * hipk
	_sprint_k = move_toward(_sprint_k, 1.0 if player.sprinting else 0.0, delta * 4.0)
	# W19l wall tuck: a wall within arm's length lowers and tucks the weapon about the shoulder (TLD / most FPS).
	# The old pullback slid the whole viewmodel up to 0.55 m back toward the eye: the pistol (0.40 m out) swelled
	# 2.7x, went behind the near plane and popped back as the ray hit and missed - and an infected in your face
	# shoved the gun into your eye. Only static geometry counts now; _push is the 0..1 tuck.
	var want_push := 0.0
	if freeze_t < 0.0:
		var from := global_position
		var to := from - global_basis.z * TUCK_FAR
		var q := PhysicsRayQueryParameters3D.create(from, to)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.6 and _tucks_for(hit.get("collider")):
			want_push = clampf((TUCK_FAR - from.distance_to(hit["position"] as Vector3)) / (TUCK_FAR - TUCK_FULL), 0.0, 1.0)
	_push = lerpf(_push, want_push, clampf(delta * 10.0, 0.0, 1.0))
	if _push < 0.001: _push = 0.0
	_flash.light_energy = 0.0
	if _fire_t >= 0.0 and _fire_t < 0.09 and _kick > 0.5:
		_flash.light_energy = 7.0 * flash_mult * (1.0 - _fire_t / 0.09)
	var e := _sstep(_equip)
	off.y -= (1.0 - e) * 0.5
	off += Vector3(0.025, -0.045, 0.0) * _sprint_k
	var base := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-12.0) * _sprint_k) * Basis(Vector3.UP, deg_to_rad(_sway.x * 60.0 * hipk)), off)
	if _push > 0.0:
		var tk := _sstep(_push)
		# about the trigger hand (last frame, base space): the muzzle drops, the hands do not come at the eye
		base = base * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.025, 0.015) * tk) * _about(_tuck_pivot, Basis(Vector3.RIGHT, deg_to_rad(-TUCK_PITCH) * tk) * Basis(Vector3.UP, deg_to_rad(TUCK_YAW) * tk))
	_base = base; _ak = 0.0
	if _work_tail >= 0:
		_work_tail -= delta
		work_elapsed += delta
		if _work_tail <= 0: end_work(false)
	var working := work_kind != ""
	var inspecting:bool=(watch_override or Input.is_physical_key_pressed(KEY_T)) and not player.ui_open and not working and player.aim_k<.1 and _swing_t<0 and _fire_t<0
	_watch_k=move_toward(_watch_k,1.0 if inspecting else 0.0,delta*3.5)
	base.origin.y-=_watch_k*.52
	# P1: "none" = empty view (TLD shows no hands until something is used)
	var shown := work_kind if working else (_cur if _equip > 0.0 and _cur != "none" else "")
	# W25 S10: seated on a sled both hands hold the bars (the arms solve to the grips every frame, steering included)
	var sled := player.riding as Snowmobile if player.riding is Snowmobile else null
	if sled != null and not player.ui_open and not working: shown = "bars"
	_hammer.visible = shown == "hammer"
	_axe.visible = shown in ["axe", "split", "chop"]
	_rifle.visible = shown == "rifle"
	# Bolt and magazines remain children of the complete animated weapon.
	_right.visible = shown != ""
	_left.visible = shown in ["rifle", "fists", "bars"]
	_sl_r.visible = shown != ""
	_sl_l.visible = shown != "" and shown != "axe"
	# Looking through optics: the HUD draws the scope picture, the model and hands step aside.
	scoped_view = shown == "rifle" and not working and RifleDB.is_scoped(weapon_id) and player.aim_k > .92 and _weapon_clip == ""
	# Kit v3 reflex / red-dot tubes stay visible: their lens shader draws the collimated dot.
	# Scoped: the model's meshes step aside, the node stays (a fitted light keeps shining).
	_rifle.set_meshes_visible(not scoped_view)
	_rifle.set_lamp(light_on and shown == "rifle" and not working)
	if scoped_view:
		_right.visible = false; _left.visible = false; _sl_r.visible = false; _sl_l.visible = false
	if working:
		# Keep normal arm reach, without moving the player toward distant targets.
		_pose_work(base)
	elif shown == "axe":
		_pose_axe(base)
	elif shown == "rifle":
		_pose_rifle(base)
	elif shown == "fists":
		_pose_fists(base)
	elif shown == "bars":
		_pose_bars(sled)

	var holding_torch := torch_on and shown != "rifle" and not working and _watch_k < .01 and not player.ui_open
	if _torch != null: _torch.visible = holding_torch
	if holding_torch: _pose_torch(base)
	elif torch_beam != null and not torch_on: pass
	watch.visible=_watch_k>.01 and not player.ui_open
	if watch.visible:
		_pose_watch(_watch_k)
	_su_r.visible = _sl_r.visible and _right.visible
	_su_l.visible = _sl_l.visible and _left.visible
	if dbg.has("hideL"): _left.visible = false; _sl_l.visible = false; _su_l.visible = false
	if _push == 0.0 and _right.visible: _tuck_pivot = (base.affine_inverse() * _right.position)

## Left hand holding the flashlight low and forward, beam toward the view centre; the fist's
## knuckle line is tilted down from the beam (wrist bent), forearm runs down and back to the elbow.
func _pose_torch(base: Transform3D) -> void:
	if _torch == null:
		if not ResourceLoader.exists(TORCH_GLB): return
		_torch = (load(TORCH_GLB) as PackedScene).instantiate(); add_child(_torch)
		var wp := WeaponPresentation.new(); wp._apply_materials(_torch); wp.free()
		for mi: MeshInstance3D in _torch.find_children("*", "MeshInstance3D", true, false): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		torch_beam = _torch.find_child("*Socket_Beam", true, false) as Node3D
		# spill: a real torch leaks light out of the bezel and off the reflector rim onto the hand and sleeve
		_torch_spill = OmniLight3D.new(); _torch_spill.omni_range = 0.55; _torch_spill.light_energy = 0.22
		_torch_spill.light_color = Color(1.0, 0.93, 0.80); _torch_spill.shadow_enabled = false; _torch_spill.light_specular = 0.2
		(torch_beam if torch_beam != null else _torch).add_child(_torch_spill); _torch_spill.position = Vector3(0, 0, 0.05)
	if _torch_spill != null: _torch_spill.visible = torch_on
	var fist := Vector3(-.135, -.185, -.43)   # 2 cm higher than W6: the fist read too low at night
	var beam := Vector3(.10, .045, -1.0).normalized()
	var x := (Basis(Vector3.RIGHT, deg_to_rad(-35.0)) * beam).normalized()
	var y := (Vector3.RIGHT - x * x.dot(Vector3.RIGHT)).normalized()
	var hb := Basis(x, y, x.cross(y))
	var hand := Transform3D(hb, fist - hb * Vector3(0, -.028, -.072))
	_left.visible = true; _sl_l.visible = true
	_left.transform = base * hand; _left.pose("Shaft")
	var tz := -beam; var ty := (Vector3.UP - tz * tz.dot(Vector3.UP)).normalized()
	var tb := Basis(ty.cross(tz), ty, tz)
	_torch.transform = base * Transform3D(tb, fist - tb * Vector3(0, 0, .040))

	_aim_sleeve(_sl_l, _left.transform, Vector3.ZERO, base * Vector3(-.40, -.62, .16), _torch)

func _pose_watch(k:float)->void:
	_left.visible=true;_sl_l.visible=true
	var wrist:=Vector3(.04,-.10-(1-k)*.55,-.36)
	var elbow:=Vector3(-.50,-.35,.12)
	var z:=(elbow-wrist).normalized()
	var y:=(Vector3.BACK-z*Vector3.BACK.dot(z)).normalized()
	var x:=y.cross(z).normalized()
	var target:=Transform3D(Basis(x,z.cross(x),z),wrist)
	_left.transform=target;_left.pose("Fist","Open",.20)
	_aim_sleeve(_sl_l,target,Vector3.ZERO,elbow)
	# H1: the forearm now runs to the IK elbow, not along the hand's +Z, so the strap rides the real forearm axis
	# (in the hand frame it hung off the wrist as a loose ring)
	var fe: Vector3 = ik.l.get("elbow", target * Vector3(0, 0, .3))
	var fz := (fe - target.origin).normalized()
	# dial up toward the eye (it sat a quarter turn round the wrist): rolled about the forearm
	var to_eye := -target.origin
	var fy := (to_eye - fz * to_eye.dot(fz)).normalized()
	var fx := fy.cross(fz).normalized()
	watch.transform = Transform3D(Basis(fx, fy, fz), target.origin + fz * .030)
	if game_clock!=null:
		watch_hour.rotation.y=-TAU*fposmod(game_clock.hour,12)/12
		watch_minute.rotation.y=-TAU*fposmod(game_clock.hour,1)

## Forearm + upper-arm sleeves for a hand. The elbow comes from the arm solve (the old fixed elbow argument is
## ignored: it was the cause of the bent wrists).
func _aim_sleeve(sl: MeshInstance3D, hand: Transform3D, wrist: Vector3, _old_elbow: Vector3, carry: Node3D = null, clamp_max := -1.0) -> void:
	var side := "r" if sl == _sl_r else "l"
	var rig := _right if sl == _sl_r else _left
	var elbow := _solve_arm(side, hand)
	# Wrist clamp: no arm can reach the grip without a wrist bent past BEND_MAX -> the hand (and what it carries)
	# turns about the palm toward the forearm. Two passes: turning the hand moves the wrist, which moves the elbow.
	if clamp_max < 0.0: clamp_max = 0.0 if carry is MeshInstance3D else CLAMP_MAX
	for it in (0 if dbg.has("noclamp") or clamp_max <= 0.0 else 3):
		var bend: float = ik[side].bend
		if bend <= BEND_MAX: break
		var ed := (elbow - hand.origin).normalized()
		var ax := _nd.cross(ed)
		if ax.length() < 1e-5: break
		var rb := Basis(ax.normalized(), deg_to_rad(minf(bend - BEND_MAX, clamp_max)))
		var pivot := hand * PALM
		var turn := Transform3D(rb, pivot - rb * pivot)
		hand = turn * hand
		rig.transform = hand
		if carry != null: carry.transform = turn * carry.transform
		elbow = _solve_arm(side, hand)
	var wp := hand * wrist
	var along := elbow - wp
	rig.align_forearm(hand.affine_inverse()*elbow)
	var cuff := wp+along.normalized()*.040
	along = elbow-cuff
	var q := Quaternion(Vector3.BACK, along.normalized())
	var b := Basis(q).scaled_local(Vector3(1.28, 1.28, (along.length() + 0.03) / SLEEVE_LENGTH))
	sl.transform = Transform3D(b, cuff)
	# upper arm: a fuller sleeve from just below the elbow to the shoulder (mostly out of view, it closes the arm)
	var up := _su_r if side == "r" else _su_l
	var sh: Vector3 = ik[side].shoulder
	var e0 := elbow + (elbow - sh).normalized() * 0.035
	var ua := sh - e0
	var ub := Basis(Quaternion(Vector3.BACK, ua.normalized())).scaled_local(Vector3(1.55, 1.55, ua.length() / SLEEVE_LENGTH))
	up.transform = Transform3D(ub, e0)


## Wrist bend (deg) for an elbow, measured on the real hand bone: x / y = bend about the neutral forearm's two
## cross axes (one is flexion-extension, the other radial-ulnar deviation), z = total bend.
var _nd := Vector3.BACK               # neutral elbow direction (viewmodel space) of the hand being solved
var _nb := Basis.IDENTITY             # neutral forearm frame (viewmodel space)
var _nbi := Basis.IDENTITY
func wrist_angles(wrist: Vector3, elbow: Vector3) -> Vector3:
	var e := (elbow - wrist).normalized()
	var f := _nbi * e                 # neutral = (0, -1, 0)
	return Vector3(rad_to_deg(atan2(f.x, -f.y)), rad_to_deg(atan2(f.z, -f.y)), rad_to_deg(_nd.angle_to(e)))


static func _wrist_cost(a: Vector3) -> float:
	var fx := a.x / FLEX_LIM; var dv := a.y / FLEX_LIM
	var c := fx * fx + dv * dv
	if a.z > DEV_LIM * 1.6: c += 10.0 * pow(a.z / (DEV_LIM * 1.6) - 1.0, 2.0)
	return c


## Elbow candidates on the swivel circle for shoulder s and wrist w. Returns [centre, u, v, h, stretch, s].
func _arm_circle(side: String, w: Vector3) -> Array:
	var sx := 1.0 if side == "r" else -1.0
	var s := _base * (SHOULDER_R.lerp(SHOULDER_R_ADS, _ak) if side == "r" else SHOULDER_L)
	var to := w - s; var d := to.length()
	var reach := (UPPER_ARM + FOREARM) * 0.985
	var shift := 0.0
	if d > reach:
		shift = minf(SHOULDER_REACH, d - reach)
		s += to / d * shift; to = w - s; d = to.length()
	var stretch := maxf(1.0, d / reach)
	var l1 := UPPER_ARM * stretch; var l2 := FOREARM * stretch
	d = clampf(d, absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var n := to.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var ref := (_base.basis * Vector3(sx * 0.45, -1.0, 0.15)).normalized()   # elbows hang down, a little out and back
	var u := (ref - n * n.dot(ref)).normalized()
	var v := n.cross(u).normalized() * sx                                   # +swivel lifts the elbow outward
	return [s + n * a, u, v, h, stretch, s, shift]


## Elbows hang: one level with the shoulder reads as a chicken wing, and a forearm that runs past the face
## (bolt cycling) puts the camera inside the sleeve.
func _elbow_cost(e: Vector3, w: Vector3, sh: Vector3) -> float:
	var c := 0.0
	var up := e.y - (sh.y - 0.12 + 0.10 * _ak)
	if up > 0.0: c += 25.0 * up * up / 0.01 * 0.1 * (1.0 - 0.6 * _ak)
	var eye := _base.origin
	var seg := e - w
	var u := clampf((eye - w).dot(seg) / maxf(seg.length_squared(), 1e-6), 0.0, 1.0)
	var dist := (w + seg * u - eye).length()
	if dist < 0.16: c += 40.0 * pow((0.16 - dist) / 0.16, 2.0)
	return c


## Best elbow for this hand: swivel searched for the most natural wrist, gently preferring a hanging elbow.
func _best_swivel(side: String, hand: Transform3D, circ: Array, refine := true) -> Vector2:
	var c: Vector3 = circ[0]; var u: Vector3 = circ[1]; var v: Vector3 = circ[2]; var h: float = circ[3]
	var sh: Vector3 = circ[5]
	var best := 1e9; var best_t := 0.0
	var t := -1.2
	while t <= 1.9:
		var e := c + (u * cos(t) + v * sin(t)) * h
		var cost := _wrist_cost(wrist_angles(hand.origin, e)) + 0.35 * t * t + _elbow_cost(e, hand.origin, sh)
		if cost < best: best = cost; best_t = t
		t += 0.15
	if not refine: return Vector2(best_t, best)
	var lo := best_t - 0.15
	t = lo
	while t <= best_t + 0.15:
		var e := c + (u * cos(t) + v * sin(t)) * h
		var cost := _wrist_cost(wrist_angles(hand.origin, e)) + 0.35 * t * t + _elbow_cost(e, hand.origin, sh)
		if cost < best: best = cost; best_t = t
		t += 0.03
	return Vector2(best_t, best)


## H1 grip fit: a hand on a gun / handle may turn about the held wood (roll about `axis` through the wood centre
## behind the palm) and slide along it; pick the roll / slide whose best arm gives the most natural wrist, with
## gentle preferences for the authored roll, no slide and no arm stretch. The fingers keep wrapping the wood.
func _fit_hand(side: String, hand: Transform3D, axis: Vector3, rolls: Array, slides: Array, line_o := Vector3.INF, pivot_l := GRIP_PIVOT) -> Transform3D:
	var rig := _right if side == "r" else _left
	rig.transform = hand
	if dbg.has("nofit"): return hand
	var inv := global_basis.orthonormalized().inverse()
	var hbi := hand.basis.orthonormalized().inverse()
	var nd_l := hbi * (inv * rig.neutral_elbow_dir())
	var nb_l := hbi * (inv * rig.neutral_forearm_basis())
	var ax := axis.normalized()
	var pivot := hand * pivot_l
	if line_o != Vector3.INF:   # a handle: turn about its real centre line (nearest point to the palm)
		var pp := hand * PALM
		pivot = line_o + ax * ax.dot(pp - line_o)
	var best := 1e9; var best_rs: Vector2 = _fit_goal[side]
	_fit_age[side] = int(_fit_age[side]) + 1
	var search := freeze_t >= 0.0 or int(_fit_age[side]) >= FIT_EVERY
	if search: _fit_age[side] = 0
	for sl: float in (slides if search else []):
		for r: float in rolls:
			var rb := Basis(ax, deg_to_rad(r))
			var t := Transform3D(rb, pivot - rb * pivot) * hand
			t.origin += ax * sl
			_nd = (t.basis * nd_l).normalized(); _nb = t.basis * nb_l; _nbi = _nb.inverse()
			var circ := _arm_circle(side, t.origin)
			var sv := _best_swivel(side, t, circ, false)
			var st: float = circ[4]
			var cost := sv.y + 0.35 * pow(r / 60.0, 2.0) + 0.6 * pow(sl / 0.15, 2.0) + 12.0 * pow(st - 1.0, 2.0)
			if cost < best: best = cost; best_rs = Vector2(r, sl)
	_fit_goal[side] = best_rs
	var k := 1.0 if freeze_t >= 0.0 else clampf(get_process_delta_time() * 12.0, 0.0, 1.0)
	_fit[side] = (_fit[side] as Vector2).lerp(best_rs, k)
	var fr: Vector2 = _fit[side]
	var fb := Basis(ax, deg_to_rad(fr.x))
	var best_t := Transform3D(fb, pivot - fb * pivot) * hand
	best_t.origin += ax * fr.y
	rig.transform = best_t
	return best_t


func _solve_arm(side: String, hand: Transform3D) -> Vector3:
	var rig := _right if side == "r" else _left
	var inv := global_basis.orthonormalized().inverse()
	_nd = (inv * rig.neutral_elbow_dir()).normalized()
	_nb = inv * rig.neutral_forearm_basis()
	_nbi = _nb.inverse()
	var circ := _arm_circle(side, hand.origin)
	var sv := _best_swivel(side, hand, circ)
	var k := 1.0 if freeze_t >= 0.0 else clampf(get_process_delta_time() * 14.0, 0.0, 1.0)
	_swivel[side] = lerpf(float(_swivel[side]), sv.x, k)
	var tt := float(_swivel[side])
	var e: Vector3 = circ[0] + ((circ[1] as Vector3) * cos(tt) + (circ[2] as Vector3) * sin(tt)) * float(circ[3])
	var wa := wrist_angles(hand.origin, e)
	ik[side] = {"elbow": e, "shoulder": circ[5], "wrist": hand.origin, "flex": wa.x, "dev": wa.y, "bend": wa.z, "stretch": circ[4], "shift": circ[6], "cost": sv.y}
	return e


## Hand whose forearm axis points at a hidden elbow (so cuff and sleeve always line up), twisted about that axis.
func _free_hand(sx: float, wrist_t: Vector3, elbow: Vector3, twist: float, base: Transform3D) -> Transform3D:
	var nat := (SLEEVE_R if sx > 0.0 else SLEEVE_L).normalized()
	var dir := (elbow - wrist_t).normalized()
	var b := Basis(dir, deg_to_rad(twist)) * Basis(Quaternion(nat, dir))
	return base * Transform3D(b, wrist_t)


var power_wind := 0.0   # W21: 0..1 the hatchet drawn back over the shoulder while the guard winds a power swing
func _pose_axe(base: Transform3D) -> void:
	var a := Vector2(34.0, 10.0) * _sstep(power_wind) if _swing_t < 0.0 else _swing_curve(_swing_t)
	var rest := Basis(Vector3.BACK, deg_to_rad(10.0)) * Basis(Vector3.RIGHT, deg_to_rad(-30.0 + a.x * 0.9))
	var shoulder := Vector3(0.20, -0.30, 0.12)
	var rot := Basis(Vector3.RIGHT, deg_to_rad(a.x)) * Basis(Vector3.UP, deg_to_rad(a.y)) * Basis(Vector3.BACK, deg_to_rad(-a.y * 0.8))
	var w := base * _about(shoulder, rot) * Transform3D(rest, Vector3(0.24, -0.13, -0.40))
	_axe.transform = w.scaled_local(Vector3.ONE * AXE_SCALE)
	_right.transform = w * Transform3D(Basis(Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT), AXE_WRIST)
	_right.pose("ToolGrip")
	# the hand may turn about / slide along the handle (tool +Y) to suit the arm
	# (hatchet: the authored hammer grip wraps the handle; rolling it on the handle opened the fingers, so the
	#  arm solve only places the elbow here - the wrist is cocked as a real upright hatchet grip is)
	var arm := base * _about(shoulder, rot)
	# W3: at the real hatchet size (1.0) the authored fist stood ~2 mm off the thinner handle; close each finger
	# onto the handle's oval section (the hand does not roll: rolling it opened the fist)
	if not dbg.has("nowrap"):
		var ht := _axe.transform.orthonormalized()
		var hax := (ht.basis * Vector3.UP).normalized()
		var pp := _right.transform * PALM
		var hc := ht.origin + hax * hax.dot(pp - ht.origin)
		var g := global_transform
		_right.wrap("ToolGrip", g * hc, g.basis * hax, g.basis * (ht.basis * Vector3.BACK).normalized(), .0122 * AXE_SCALE, .0168 * AXE_SCALE)
	_aim_sleeve(_sl_r, _right.transform, Vector3.ZERO, arm * Vector3(0.48, -0.56, 0.30), _axe, AXE_CLAMP)


func equip_weapon(id: String) -> void:
	assert(id in WeaponPresentation.IDS or RifleDB.SIDEARMS.has(id))
	cancel_weapon_clip(); weapon_id = id
	revolver_reload_t = -1.0
	_fire_t = -1.0
	if _rifle != null:
		_rifle.set_weapon(id)
		_bolt = _rifle.model.find_child(id+"__Pivot_Bolt",true,false)

func weapon_busy() -> bool:
	return _weapon_clip != ""

## Presentation only: existing inventory remains the owner of each fired round.
var clip_speed := 1.0   # < 1 slows a weapon clip (wolf-fur mittens fumble the reload); foley keys on clip fraction so it stays in step
func play_weapon_clip(clip: String, speed := 1.0) -> bool:
	var pistol := _rifle.pistol_motion != null
	var recoil_busy := _fire_t >= 0 and (not pistol or _fire_t < ServicePistolMotion.FIRE_S)
	if mode != "rifle" or work_kind != "" or recoil_busy or player.dead or player.ui_open: return false
	if pistol and player.struggling: return false
	if _rifle.clip_length(clip) <= 0: return false
	if pistol: raise_now("rifle")
	_weapon_clip = clip; _weapon_clip_t = 0.0; _clip_prev = 0.0; clip_speed = speed
	return true


## GameWorld owns the pistol's reload clock and commits its ammo on this same timeline.
func advance_pistol_reload(time: float) -> void:
	var before := _weapon_clip_t
	_weapon_clip_t = time
	for event in ServicePistolMotion.RELOAD_FOLEY.get(_weapon_clip, []):
		if before < float(event[0]) and time >= float(event[0]):
			mech.emit(String(event[1]))

func cancel_weapon_clip() -> void:
	_weapon_clip = ""; _weapon_clip_t = 0.0

func _right_weapon_basis() -> Basis:
	var z := Vector3(.22,0,.975).normalized() if _rifle.is_pistol_grip() else Vector3(.40,.60,.693).normalized()
	var y := z.cross(Vector3.DOWN).normalized() if _rifle.is_pistol_grip() else (Vector3.RIGHT-z*z.x).normalized()
	return Basis(y.cross(z).normalized(),y,z)

func _bolt_weapon_basis() -> Basis:
	var z := Vector3(.55,0,.835).normalized()
	var x := Vector3.UP
	return Basis(x,z.cross(x),z)

func _pose_rifle(base: Transform3D) -> void:
	if _rifle.weapon_id != weapon_id:
		equip_weapon(weapon_id)
	elif _rifle.is_v3() and _rifle.fit_sig != RifleDB.fit_sig(weapon_id):
		if _rifle.pistol_motion != null:
			_rifle.set_weapon(weapon_id)
		else:
			equip_weapon(weapon_id)
	if _rifle.pistol_motion != null:
		_pose_pistol(base)
		return
	if _rifle.revolver_motion != null:
		_pose_revolver(base)
		return
	var ak := player.aim_k
	var kick := 0.0
	if _fire_t >= 0:
		kick = ((_fire_t/.05) if _fire_t < .05 else exp(-(_fire_t-.05)*7.0))*_kick
	var clip := "idle"; var time := fposmod(_clock,1.2); var cycle := -1.0
	if _weapon_clip != "":
		clip = _weapon_clip; time = _weapon_clip_t
	elif _fire_t >= 0 and _kick > .5:
		if _fire_t < .30: clip = "fire"; time = _fire_t
		elif _rifle.is_bolt_action() or _rifle.is_lever_action():
			clip = "cycle"; cycle = clampf((_fire_t-.30)/.75*.9,0,.9); time = cycle
			for ev in (LEVER_EVENTS if _rifle.is_lever_action() else BOLT_EVENTS):
				if _cycle_prev < float(ev[0]) and cycle >= float(ev[0]): mech.emit(String(ev[1]))
			_cycle_prev = cycle
	# Socket_Aim belongs to the complete imported model, including inspect tilt.
	_rifle.sample(clip,time)
	var mag := tan(deg_to_rad(Player.AIM_FOV*.5))/tan(deg_to_rad(player.cam.fov*.5))
	# v3: cheek on the comb, eye ~22 cm behind the trigger (v2 art sat 30 cm out, stock ahead of the eye)
	var aimed := Vector3(0,-_rifle.aim_height(),(-.22 if _rifle.is_v3() else -.30)-.17*clampf(mag-1,0,1.8))
	# H1 low ready: butt tucked under the shoulder (it hung 40 cm out at shoulder height, both arms straight out),
	# muzzle a touch low and toward the centre line
	var hip := Vector3(.12,-.255,-.32) if _rifle.is_v3() else Vector3(.10,-.17,-.42)
	var rpos := hip.lerp(aimed,ak)
	var rb := Basis(Vector3.UP,deg_to_rad((6.0 if _rifle.is_v3() else 24.0)*(1-ak))) * Basis(Vector3.RIGHT, deg_to_rad(-4.0 * (1 - ak)))
	# H1 bolt work: the rifle goes out and cants a little so the bolt hand works at arm's length (with the low
	# ready the knob sat ~15 cm from the eye and the hand filled a third of the screen)
	var cyc_k := 0.0
	if cycle >= 0 and not _rifle.is_lever_action():
		cyc_k = _sstep(cycle/.16) if cycle < .16 else (1.0-_sstep((cycle-.78)/.12) if cycle > .78 else 1.0)
	rpos += Vector3(-.01, -.03, -.10) * cyc_k * (1.0 - .5 * ak)
	rb = rb * Basis(Vector3.FORWARD, deg_to_rad(BOLT_CANT * cyc_k))
	var butt := rpos+Vector3(0,0,.38)
	var recoil := _about(butt,Basis(Vector3.RIGHT,deg_to_rad(lerpf(7,4,ak)*kick)))
	var w := base*recoil*Transform3D(rb,rpos)
	_rifle.transform = w
	if _rifle.is_v3():
		# collimated dot: along the bore, settling onto the shot line (camera axis) as the rifle comes up
		var gun_fwd := -(global_transform * w).basis.z.normalized()
		var cam_fwd := -player.cam.global_transform.basis.z.normalized()
		var h := fposmod(game_clock.hour, 24.0) if game_clock != null else 12.0
		var night := 1.0 - clampf(minf(h - 5.5, 19.5 - h) / 1.5, 0.0, 1.0)
		_rifle.update_sight(gun_fwd.lerp(cam_fwd, ak * ak).normalized(), night)
	var right_offset := Vector3(.024,.054,.0585) if not _rifle.is_pistol_grip() else Vector3(.057,-.037,.050)
	var trigger := _rifle.resting_socket_transform("HandR")*Transform3D(_right_weapon_basis(),right_offset)
	var support := _rifle.resting_socket_transform("HandL")*Transform3D(Basis(Vector3.FORWARD,Vector3.DOWN,Vector3.LEFT),Vector3(-.042,-.035,.030))
	var fe := {}; var wr := {}
	if _rifle.is_v3():
		fe = _rifle.section_at(_rifle.socket_model("HandL").z)
		wr = _rifle.section_at(_rifle.socket_model("HandR").z + .012)
		if not fe.is_empty(): support = _model_vm() * _support_on(fe)
	trigger.origin += _rifle.resting_socket_transform("HandR").basis*_rifle.contact_offset("hold","right")
	support.origin += _rifle.resting_socket_transform("HandL").basis*_rifle.contact_offset("hold","left")
	var right := trigger; var left := support; var reach := 0.0
	var left_grip := "ForeGrip"; var left_mix := 0.0
	if cycle >= 0 and not _rifle.is_lever_action():
		reach = _sstep(cycle/.16) if cycle < .16 else (1.0-_sstep((cycle-.78)/.12) if cycle > .78 else 1.0)
	if clip in ["reload_tactical","reload_empty"]:
		var duration := _rifle.clip_length(clip)
		left_mix = _sstep(time/.30) if time < .30 else (1.0-_sstep((time-1.85)/(duration-1.85)) if time > 1.85 else 1.0)
		var mag_hand := _rifle.socket_transform("MagazineHand")
		# Keep the fingers at the actual moving magazine, including withdrawal.
		var mag_pose := mag_hand*Transform3D(Basis(Vector3.FORWARD,Vector3.LEFT,Vector3.UP),Vector3(-.061,.045,.018))
		mag_pose.origin += mag_hand.basis*_rifle.contact_offset("magazine","left")
		# H1: a fixed turn of the hand about its palm, in the magazine's frame (so the contact stays exact):
		# the authored magazine hand bent the wrist ~56 deg against the new arm
		var mr: Vector3 = dbg.get("magrot", MAG_ROT)
		var mrb := Basis.from_euler(mr * (PI / 180.0))
		mag_pose = mag_pose * Transform3D(mrb, PALM - mrb * PALM)
		left = support.interpolate_with(mag_pose,left_mix)
		left.origin += w.basis*Vector3(-.10,-.035,0)*sin(PI*left_mix)
		left_grip = "Magazine"
		if clip == "reload_empty" and time > 1.85:
			reach = _sstep((time-1.85)/.28) if time < 2.13 else (1.0-_sstep((time-2.63)/.37) if time > 2.63 else 1.0)
	elif clip in ["reload_start","reload_insert","reload_end"] and _rifle.is_lever_action():
		left_mix = _sstep(time/.45) if clip == "reload_start" else (1.0-_sstep(time/.45) if clip == "reload_end" else 1.0)
		var gate := _rifle.socket_transform("LoadingGate")*Transform3D(Basis(Vector3.FORWARD,Vector3.LEFT,Vector3.UP),Vector3(-.060,.04,.015))
		left = support.interpolate_with(gate,left_mix); left_grip = "PinchReady"
	if reach > 0:
		var bolt := _rifle.socket_transform("BoltHand")*Transform3D(_bolt_weapon_basis(),Vector3(.066,.047,.043))
		bolt.origin += _rifle.socket_transform("BoltHand").basis*_rifle.contact_offset("bolt","right")
		# H1: the knob sits inside the loose fist (where held wood sits), not 5 cm under a flat palm
		bolt.origin += _rifle.socket_transform("BoltHand").origin - bolt * GRIP_PIVOT
		right = trigger.interpolate_with(bolt,reach)
		right.origin += w.basis*Vector3(.115,.035,.025)*sin(PI*reach)
	_right.transform = right
	# bolt: the authored Bolt grip round the knob (PinchReady left the fingers splayed flat in front of the camera)
	_right.pose("Trigger" if _rifle.is_pistol_grip() else "StockGrip","Bolt",reach,.15*sin(PI*reach))
	if reach == 0 and _fire_t >= 0 and _fire_t < .22 and _kick > .5:
		var press := sin(PI*_fire_t/.22)
		_right.pose("Trigger" if _rifle.is_pistol_grip() else "StockGrip","PistolFire" if _rifle.is_pistol_grip() else "StockFire",press)
	if _rifle.is_lever_action() and cycle >= 0:
		_right.transform = _rifle.socket_transform("HandR")*Transform3D(_right_weapon_basis(),right_offset)
		_right.position += _rifle.socket_transform("HandR").basis*_rifle.contact_offset("hold","right")
		_right.pose("StockGrip","ToolGrip",sin(PI*cycle/.9)*.6)
	_left.transform = left; _left.pose("ForeGrip",left_grip,left_mix,.45*sin(PI*left_mix))
	var gun_axis := (w.basis * Vector3.FORWARD).normalized()
	_ak = ak
	if not (_rifle.is_lever_action() and cycle >= 0):
		# grip hand turns about the wrist wood; on the bolt it turns about the knob in the fingers (it bent 54 deg)
		_right.transform = _fit_hand("r", _right.transform, gun_axis, ROLLS_R if reach < .02 else ROLLS_KNOB, [0.0])
	if left_mix < .02:
		# W25 S14 (Troy: the support hand blocked the sight on some rifles): rolling the hand up the far side put the
		# fingers beside the front sight / dot - aimed, it may only roll under the wood, never up toward the line
		left = _fit_hand("l", _left.transform, gun_axis, ROLLS_L if ak < 0.3 or dbg.has("rollsall") else ROLLS_L_ADS, SLIDES_L if ak < 0.3 else SLIDES_L_ADS)
	elif left_grip == "PinchReady":   # loading-gate hand turns about its pinch (the gate reach bent 76 deg);
		# a magazine hand stays exactly on the moving magazine (its authored pose already bends ~25 deg)
		left = _fit_hand("l", _left.transform, gun_axis, ROLLS_BOLT, [0.0], Vector3.INF, GRIP_PIVOT.lerp(PALM, left_mix))
	if not fe.is_empty() and left_mix < .02:
		_support_wrap_clear(_left, fe, gun_axis, ak, base * Vector3(-.46, -.58, .28))
	if not wr.is_empty() and reach < .02 and not (_rifle.is_lever_action() and cycle >= 0):
		_wrap(_right, "Trigger" if _rifle.is_pistol_grip() else "StockGrip", wr, ["middle", "ring", "little", "thumb"])
	_aim_sleeve(_sl_r,_right.transform,Vector3.ZERO,base*Vector3(.46,-.56,.32))
	# a hand on the moving magazine stays exactly on it: no wrist clamp while it holds it
	_aim_sleeve(_sl_l,_left.transform,Vector3.ZERO,base*Vector3(-.46,-.58,.28),null,CLAMP_MAX*(1.0-left_mix) if left_grip=="Magazine" else -1.0)
	_flash.position = _rifle.socket_transform("Muzzle").origin

func _pose_pistol(base: Transform3D) -> void:
	var clip := "idle"
	var time := 0.0
	var reloading := _weapon_clip != ""
	var firing := not reloading and _fire_t >= 0.0 and _fire_t < ServicePistolMotion.FIRE_S and _kick > 0.5
	if reloading:
		clip = _weapon_clip
		time = _weapon_clip_t
	elif firing:
		clip = "fire"
		time = _fire_t
	_rifle.pistol_empty = pistol_empty
	_rifle.sample(clip, time)
	var tilt := 0.0
	var seat := 0.0
	if reloading:
		tilt = ServicePistolMotion.ease_between(time, 0.0, ServicePistolMotion.REACH_S) * (1.0 - ServicePistolMotion.ease_between(time, ServicePistolMotion.SEAT_S + 0.04, _rifle.clip_length(clip)))
		seat = ServicePistolMotion.ease_between(time, ServicePistolMotion.SEAT_S - 0.025, ServicePistolMotion.SEAT_S + 0.015) * (1.0 - ServicePistolMotion.ease_between(time, ServicePistolMotion.SEAT_S + 0.015, ServicePistolMotion.SEAT_S + 0.085))
	var aim := player.aim_k * (1.0 - tilt)
	var recovery := 0.0
	if firing:
		recovery = ServicePistolMotion.ease_between(time, 0.0, 0.026) * (1.0 - ServicePistolMotion.ease_between(time, 0.026, ServicePistolMotion.FIRE_S))
	var hip := Vector3(0.110, -0.234, -0.400)
	var sights := Vector3(0.0, -_rifle.aim_height(), -0.485)
	var suppressed := _rifle.pistol_suppressed
	var reload_position := Vector3(-0.037, 0.087, -0.050) if suppressed else Vector3(-0.054, 0.105, -0.026)
	var origin := hip.lerp(sights, aim) + reload_position * tilt + Vector3.BACK * (0.022 * recovery) + Vector3.UP * (0.004 * seat)
	var pitch := deg_to_rad(-11.0 * (1.0 - aim) + (13.0 if suppressed else 18.0) * tilt + 8.5 * recovery + 1.5 * seat)
	var yaw := deg_to_rad(7.0 * (1.0 - aim) + (8.0 if suppressed else 14.0) * tilt)
	var cant := deg_to_rad((19.0 if suppressed else 27.0) * tilt)
	var weapon := base * Transform3D(Basis.from_euler(Vector3(pitch, yaw, cant)), origin)
	_rifle.transform = weapon
	_ak = aim

	# Palm centres are in the pistol's grip frame. The hand rig's -Z points toward the fingers.
	var shell := 0.003 if glove_item in GLOVES else 0.0
	var right_basis := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)
	var left_basis := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	var right_palm := Vector3(0.027 + shell, -0.007, 0.012)
	var left_palm := Vector3(-0.028 - shell, -0.016, -0.007)
	_right.transform = weapon * Transform3D(right_basis, right_palm - right_basis * PALM)
	var press := (1.0 - ServicePistolMotion.ease_between(time, 0.022, 0.121)) if firing else 0.0
	_right.pose("Trigger", "PistolFire", press)
	var support := weapon * Transform3D(left_basis, left_palm - left_basis * PALM)
	var handoff := 0.0
	var thumb_release := 0.0
	if reloading:
		handoff = ServicePistolMotion.ease_between(time, 0.03, ServicePistolMotion.REACH_S)
		var hand_return := ServicePistolMotion.RELEASE_S - 0.025 if clip == "reload_empty" else ServicePistolMotion.TACTICAL_S - 0.06
		handoff *= 1.0 - ServicePistolMotion.ease_between(time, ServicePistolMotion.SEAT_S, hand_return)
		if clip == "reload_empty":
			thumb_release = ServicePistolMotion.ease_between(time, ServicePistolMotion.SEAT_S + 0.065, ServicePistolMotion.RELEASE_S) * (1.0 - ServicePistolMotion.ease_between(time, ServicePistolMotion.RELEASE_S + 0.04, ServicePistolMotion.EMPTY_S - 0.07))
	var mag_socket := _rifle.socket_transform("MagazineHand")
	var mag_turn := mag_socket.basis * _rifle.resting_socket_transform("MagazineHand").basis.inverse()
	var mag_basis := (mag_turn * weapon.basis * left_basis).orthonormalized()
	var mag_palm := mag_socket.origin + mag_turn * weapon.basis * Vector3(-0.016 - shell, 0.018, 0.006)
	var mag_hold := Transform3D(mag_basis, mag_palm - mag_basis * PALM)
	_left.transform = support.interpolate_with(mag_hold, handoff)
	_left.position += weapon.basis * (Vector3(-0.037, -0.012, 0.0) * sin(PI * handoff) + Vector3(-0.008, 0.016, -0.014) * thumb_release)
	_left.pose("ForeGrip", "Magazine", handoff, 0.1 * sin(PI * handoff))
	_aim_sleeve(_sl_r, _right.transform, Vector3.ZERO, Vector3.ZERO, null, 6.0)
	_aim_sleeve(_sl_l, _left.transform, Vector3.ZERO, Vector3.ZERO, null, 8.0 * (1.0 - handoff))
	if glove_item != "wolf_mitts":
		var index_rest := Vector3(0.022 + shell, 0.030, -0.063)
		var index_press := Vector3(0.006, 0.012, -0.054)
		_right.aim_digit("index", _rifle.global_transform * index_rest.lerp(index_press, press), _rifle.global_basis * Vector3(0.9, 0.4, 0.0))
		if thumb_release > 0.0:
			_left.aim_digit("thumb", _rifle.global_transform * Vector3(-0.021 - shell, 0.031, -0.012), _rifle.global_basis * Vector3(-0.9, 0.5, 0.0), thumb_release)
	_flash.position = _rifle.socket_transform("Muzzle").origin


func _pose_revolver(base: Transform3D) -> void:
	var t := revolver_reload_t
	var close := RevolverMotion.load_end(revolver_reload_rounds)
	var handoff := RevolverMotion.ease_between(t, .015, .36) * (1.0 - RevolverMotion.ease_between(t, close + .27, close + RevolverMotion.CLOSE_S))
	var aim := player.aim_k * (1.0 - handoff)
	var hip := Vector3(.107, -.196, -.422)
	var sight := Vector3(0.0, -_rifle.aim_height(), -.49)
	var pull := _fire_t if t < 0.0 and _fire_t >= 0.0 and _fire_t < RevolverMotion.FIRE_S else -1.0
	var kick := 0.0
	if pull >= 0.0:
		kick = RevolverMotion.ease_between(pull, 0.0, .035) * (1.0 - RevolverMotion.ease_between(pull, .04, RevolverMotion.FIRE_S))
		kick *= 1.0 if _kick > .45 else .16
	var cradle := Vector3(-.075, .075, -.008) * handoff
	var origin := hip.lerp(sight, aim) + cradle + Vector3(0.0, .008, .028) * kick
	var angles := Vector3(-8.0 * (1.0 - aim) + 17.0 * handoff + 14.5 * kick,
		7.0 * (1.0 - aim) + 13.0 * handoff, 27.0 * handoff + 4.0 * kick) * PI / 180.0
	var weapon := base * Transform3D(Basis.from_euler(angles), origin)
	_rifle.transform = weapon
	_ak = aim
	var motion := _rifle.revolver_motion
	motion.sample(revolver_state, t, revolver_reload_rounds, revolver_load_index, pull)

	var padding := .003 if glove_item in GLOVES else 0.0
	var grip := _rifle.resting_socket_transform("Grip")
	var right_basis := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)
	var right_palm := Vector3(.022 + padding, .004, .008)
	_right.transform = grip * Transform3D(right_basis, right_palm - right_basis * PALM)
	var press := 1.0 - RevolverMotion.ease_between(pull, .028, .15) if pull >= 0.0 else 0.0
	_right.pose("Trigger", "PistolFire", press)
	var left_basis := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	var support_basis := Basis.from_euler(Vector3(.13, -.26, -.16)) * left_basis
	var support_position := Vector3(-.025 - padding, -.022, -.022)
	var support := grip * Transform3D(support_basis, support_position - support_basis * PALM)
	var locate := global_transform.affine_inverse() * motion.extractor.global_transform
	var reload_basis := weapon.basis * Basis.from_euler(Vector3(-.42, -.88, .3)) * left_basis
	var reload_palm := locate.origin + weapon.basis * Vector3(-.027 - padding, -.024, .016)
	if motion.feed_weight > 0.0:
		var cartridge := global_transform.affine_inverse() * motion.round_in_hand.global_position
		reload_palm = reload_palm.lerp(cartridge + weapon.basis * Vector3(-.018 - padding, -.038, .035), motion.feed_weight)
	var reload_pose := Transform3D(reload_basis, reload_palm - reload_basis * PALM)
	_left.transform = support.interpolate_with(reload_pose, handoff)
	_left.pose("ForeGrip", "Magazine", handoff, .07 * sin(PI * handoff))
	_aim_sleeve(_sl_r, _right.transform, Vector3.ZERO, Vector3.ZERO, null, 6.0)
	_aim_sleeve(_sl_l, _left.transform, Vector3.ZERO, Vector3.ZERO, null, 7.0 * (1.0 - handoff))
	if glove_item != "wolf_mitts":
		var trigger := _rifle.sockets["Trigger"] as Node3D
		var safe := trigger.global_position + _rifle.global_basis * Vector3(.016 + padding, .012, -.009)
		_right.aim_digit("index", safe.lerp(trigger.global_position, press), _rifle.global_basis * Vector3(.9, .25, 0.0))
		if motion.round_in_hand.visible:
			var brass := motion.round_in_hand.global_transform
			_left.aim_digit("thumb", brass * Vector3(-.005, .003, -.014), _rifle.global_basis * Vector3(-1, .3, 0))
			_left.aim_digit("index", brass * Vector3(.005, 0.0, -.015), _rifle.global_basis * Vector3(-.9, .5, 0))
		if motion.feed_weight > 0.0:
			# Tuck the fingers that do not pinch the cartridge alongside the palm.
			var weapon_axes := _rifle.global_basis
			var brass_center := motion.round_in_hand.global_position
			var blend := motion.feed_weight * handoff
			var bend := weapon_axes * Vector3(-1, -.35, .1)
			_left.aim_digit("middle", brass_center + weapon_axes * Vector3(.008, -.036, -.014), bend, blend)
			_left.aim_digit("ring", brass_center + weapon_axes * Vector3(.014, -.050, .003), bend, blend)
			_left.aim_digit("little", brass_center + weapon_axes * Vector3(.016, -.058, .014), bend, blend)
	_flash.position = _rifle.socket_transform("Muzzle").origin


## ---- v3 hand placement on the real wood (weapon mesh cross-sections) + finger-curl wrap.
func _model_vm() -> Transform3D:
	return _rifle.transform * _rifle.model.transform

## W25 S14 (Troy: on some rifles the support hand blocked the sight): aimed, no part of the support hand may stand in
## the sight picture. The eye looks down the sights, so the picture is the view centre and the band just above it:
## a disc of SIGHT_R round the centre (peep, post, dot, reflex window) plus anything higher than SIGHT_FLOOR (under the
## centre) inside the central band. The finger/thumb joints and tips (+ a mitten's bag past them) are measured in eye
## space; if one stands in the picture the hand rolls about the fore-end (palm turning under the wood, as a shooter
## does) and/or drops, the fingers are wrapped again for each try, and the smallest change that clears it wins. The
## found correction is kept per gun (rechecked every 15 frames), so the search does not run every frame.
const SIGHT_R := 0.065        # tan (~3.7 deg)
const SIGHT_FLOOR := -0.028   # tan: the band above this line, beside the sights, must stay clear...
const SIGHT_HALF_W := 0.13    # ...within this half width
var sight_clear_steps := 0    # tests
var _clear_key := ""; var _clear_fix := Vector2.ZERO; var _clear_ok := true   # (roll deg, drop m)
var _clear_sec := {}; var _clear_done := false; var _clear_cur := Vector2.ZERO; var _clear_wait := 0.0; var _clear_t := 0; var _clear_light := false
func _over_wood(rig: SurvivorHandRig, sec: Dictionary) -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var to_eye := cam.global_transform.affine_inverse() if cam else global_transform.affine_inverse()
	# a gun whose fore-end rides up at the sight line (a full-length handguard under a big rear sight) hides the
	# picture's lower edge behind its own wood: a finger no higher than that wood top adds nothing to block
	var m := global_transform * _model_vm()
	var top: Vector3 = to_eye * (m * ((sec.c as Vector3) + Vector3(0, float(sec.hh), 0)))
	var wood_k := top.y / -top.z if top.z < -0.05 else -1.0
	var floor_k := maxf(SIGHT_FLOOR, wood_k + 0.006)
	var worst := -1.0
	var sk := rig.skeleton
	var to_e := to_eye * sk.global_transform
	var bag := 0.045 if (rig.mitten != null and rig.mitten.visible) or (rig.trigger_mitt != null and rig.trigger_mitt.visible) else 0.025
	for f: String in ["index", "middle", "ring", "little", "thumb"]:
		for bn: String in [f + "_02", f + "_03"]:
			var b := sk.find_bone(bn)
			if b < 0: continue
			var gp := sk.get_bone_global_pose(b)
			for ext in [0.0, bag]:
				var p: Vector3 = to_e * (gp * Vector3(0, ext, 0))
				if p.z > -0.05: continue
				var x := p.x / -p.z; var y := p.y / -p.z
				var over := SIGHT_R - Vector2(x, y).length() if y > wood_k + 0.006 else -1.0
				if absf(x) < SIGHT_HALF_W: over = maxf(over, y - floor_k)
				if dbg.has("tips"): print("  tip ", bn, " ", ext, " x=", snappedf(x, 0.001), " y=", snappedf(y, 0.001), " over=", snappedf(over, 0.001))
				worst = maxf(worst, over)
	return worst
func _support_fix(base_t: Transform3D, sec: Dictionary, ax: Vector3, roll: float, drop: float, k: float) -> Transform3D:
	# roll about the real fore-end centre line (nearest point to the palm), then lower; k blends it in with the aim
	var lo := _model_vm() * (sec.c as Vector3)
	var pp := base_t * PALM
	var pivot := lo + ax * ax.dot(pp - lo)
	var rb := Basis(ax, deg_to_rad(roll * k))
	var t := Transform3D(rb, pivot - rb * pivot) * base_t
	t.origin.y -= drop * k
	return t
func _support_wrap_clear(rig: SurvivorHandRig, sec: Dictionary, axis: Vector3, ak: float, elbow_l: Vector3) -> void:
	_clear_sec = sec
	var base_t := rig.transform
	var ceil_k := float(dbg.get("ceil", INF))
	var fingers := ["index", "middle", "ring", "little", "thumb"]
	var ax := axis.normalized()
	var key := "%s" % weapon_id
	if key != _clear_key: _clear_key = key; _clear_fix = Vector2.ZERO; _clear_done = false; _clear_ok = true; _clear_wait = 0.0; _clear_cur = Vector2.ZERO; _clear_light = false; _clear_queue.clear()
	if dbg.has("noclear"): _clear_fix = Vector2.ZERO; _clear_done = true
	if dbg.has("roll"): _clear_fix = Vector2(float(dbg.roll), float(dbg.get("drop", 0.0))); _clear_done = true; _clear_ok = true
	# the search needs the real sight picture: only fully aimed (half-way up the gun is nowhere near the eye)
	_clear_wait = _clear_wait + get_process_delta_time() if ak > 0.95 else 0.0
	# after the grip fit has settled (it eases in ~0.3 s): searching on the way up measured a transient pose
	if ak > 0.95 and (_clear_wait > 0.35 or freeze_t >= 0.0) and not dbg.has("noclear") and not dbg.has("roll"):
		var recheck := false
		if _clear_done and _clear_ok and Engine.get_process_frames() % 15 == 0 and Time.get_ticks_msec() - _clear_t > 2000:
			rig.transform = _support_fix(base_t, sec, ax, _clear_fix.x, _clear_fix.y, 1.0)
			_wrap(rig, "ForeGrip", sec, fingers, minf(ceil_k, 0.75) if _clear_light else ceil_k)
			recheck = _over_seen(rig, sec, elbow_l) > 0.004
		if not _clear_done or recheck or not _clear_queue.is_empty(): _search_clear(rig, base_t, sec, ax, fingers, ceil_k, elbow_l)
	var k := clampf((ak - 0.25) / 0.6, 0.0, 1.0)
	# a fresh search result eases in (no pop); the aim blend k scales it, so at the hip nothing of it is left
	_clear_cur = _clear_fix if freeze_t >= 0.0 else _clear_cur.lerp(_clear_fix, clampf(get_process_delta_time() * 12.0, 0.0, 1.0))
	rig.transform = _support_fix(base_t, sec, ax, _clear_cur.x, _clear_cur.y, k)
	_wrap(rig, "ForeGrip", sec, fingers, minf(ceil_k, lerpf(3.0, 0.75, k)) if _clear_light else ceil_k)
## measured on the hand as it will be drawn: after the wrist clamp in _aim_sleeve (it turns a hand whose wrist would
## bend too far - measured before it, the search cleared a pose the clamp then turned back into the sights)
func _over_seen(rig: SurvivorHandRig, sec: Dictionary, elbow_l: Vector3) -> float:
	_aim_sleeve(_sl_l, rig.transform, Vector3.ZERO, elbow_l)
	return _over_wood(rig, sec)
## The search runs a few tries per frame (a full search at once was a 13-18 ms hitch the moment the gun came up)
const CLEAR_TRIES_PER_FRAME := 2
var _clear_queue: Array[Vector3] = []
var _clear_best := Vector3.ZERO; var _clear_best_cost := INF; var _clear_best_v := INF
func _search_clear(rig: SurvivorHandRig, base_t: Transform3D, sec: Dictionary, ax: Vector3, fingers: Array, ceil_k: float, elbow_l: Vector3) -> void:
	if _clear_queue.is_empty():   # start: z 0 = fingers close freely; 1 = they stop at the top of the wood's far side
		_clear_done = false       # (a lighter grip) - only when turning and lowering the hand cannot clear the picture
		_clear_t = Time.get_ticks_msec()
		_clear_best = Vector3.ZERO; _clear_best_cost = INF; _clear_best_v = INF
		sight_clear_steps = 0
		for cz: float in [0.0, 1.0]:
			for drop: float in [0.0, 0.012, 0.024, 0.036, 0.048]:
				for step in range(0, 5):
					for sgn in ([1.0, -1.0] if step > 0 else [1.0]):
						_clear_queue.append(Vector3(15.0 * step * sgn, drop, cz))
	var n := 1000 if freeze_t >= 0.0 else CLEAR_TRIES_PER_FRAME
	while n > 0 and not _clear_queue.is_empty():
		var c: Vector3 = _clear_queue.pop_front()
		n -= 1
		rig.transform = _support_fix(base_t, sec, ax, c.x, c.y, 1.0)
		_wrap(rig, "ForeGrip", sec, fingers, ceil_k if c.z == 0.0 else minf(ceil_k, 0.75))
		var v := _over_seen(rig, sec, elbow_l)
		sight_clear_steps += 1
		# clear beats not clear; among clear (or among not) the smallest change, then the least intrusion
		var cost := (0.0 if v <= 0.0 else 100.0 + v * 1000.0) + absf(c.x) / 15.0 + c.y / 0.012 + c.z * 2.0
		# a turn that clears the sights by cranking the wrist is no answer (H1: holds stay under 35 deg): a wrist past
		# 33 deg loses to a hand a little in the picture
		var bend := float((ik.get("l", {}) as Dictionary).get("bend", 0.0))
		if bend > 33.0: cost += 300.0 + (bend - 33.0) * 20.0
		if cost < _clear_best_cost: _clear_best_cost = cost; _clear_best = c; _clear_best_v = v
		# a (grip, drop) level finished with a clear picture: no bigger change is needed
		var nxt: Vector3 = _clear_queue[0] if not _clear_queue.is_empty() else Vector3(0, -1, -1)
		if _clear_best_v <= 0.0 and (nxt.y != c.y or nxt.z != c.z): _clear_queue.clear()
	if _clear_queue.is_empty():
		_clear_done = true
		_clear_fix = Vector2(_clear_best.x, _clear_best.y); _clear_light = _clear_best.z > 0.5; _clear_ok = _clear_best_v <= 0.0

## Support hand on a fore-end section (model space): palm against the lower-left of the wood, turned
## ~38 deg up toward the gun, fingers pointing across under it and a little forward (they wrap the far side),
## thumb along the near side. Returns the hand transform in model space.
const SUPPORT_PHI := 38.0   # palm on the lower-left of the wood; aimed, _support_wrap_clear keeps the fingers out of the sights
const SUPPORT_YAW := 24.0
func _support_on(sec: Dictionary) -> Transform3D:
	var phi := deg_to_rad(float(dbg.get("phi", SUPPORT_PHI))); var psi := deg_to_rad(float(dbg.get("psi", SUPPORT_YAW)))
	var c: Vector3 = sec.c; var hw: float = sec.hw; var hh: float = sec.hh
	var n_out := Vector3(-sin(phi) * hh, -cos(phi) * hw, 0).normalized()   # ellipse normal at the contact
	var p := c + Vector3(-hw * sin(phi), -hh * cos(phi), 0)
	var tdir := Vector3(-n_out.y, n_out.x, 0)                               # around under the wood, to the right
	var fing := (tdir * cos(psi) + Vector3.FORWARD * sin(psi)).normalized()
	var y := n_out
	var z := -(fing - y * y.dot(fing)).normalized()
	var b := Basis(y.cross(z), y, z)
	return Transform3D(b, p - b * Vector3(0, -0.013, -0.050))

## Close the fingers around a round handle along the tool's +Y (axe, hammer, torch body), nearest the palm.
func _wrap_handle(rig: SurvivorHandRig, grip: String, tool: Transform3D, r: float, along := Vector3.UP) -> void:
	var ax := (tool.basis * along).normalized()
	var pp := rig.transform * PALM
	var c := tool.origin + ax * ax.dot(pp - tool.origin)
	var up := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.9 else Vector3.UP).normalized()
	var g := global_transform
	rig.wrap(grip, g * c, g.basis * ax, g.basis * up, r, r)


func _wrap(rig: SurvivorHandRig, grip: String, sec: Dictionary, fingers: Array, ceil_k := INF) -> void:
	var m := global_transform * _model_vm()
	rig.wrap(grip, m * (sec.c as Vector3), m.basis * Vector3.FORWARD, m.basis * Vector3.UP, float(sec.hw), float(sec.hh), fingers, 1.35, ceil_k)

func _pose_fists(base: Transform3D) -> void:
	var jab := 0.0
	if _swing_t >= 0.0 and not _swing_axe:
		jab = sin(clampf(_swing_t / 0.38, 0.0, 1.0) * PI)
	var guard := _guard_k
	if _swing_t >= 0 and not _swing_axe: guard = maxf(guard,_sstep(_swing_t/.07))
	var er := Vector3(0.48, -0.65, 0.40)
	var el := Vector3(-0.48, -0.65, 0.40)
	var wr := Vector3(.23,-.29,-.40).lerp(Vector3(.22,-.24,-.34),guard)+Vector3(0,.05*jab,-.24*jab)
	var wl := Vector3(-.23,-.30,-.40).lerp(Vector3(-.22,-.25,-.34),guard)
	var tr := _free_hand(1.0, wr, er, FIST_ROLL, base)
	var tl := _free_hand(-1.0, wl, el, -FIST_ROLL, base)
	_right.transform = tr
	_right.pose("Relaxed","Fist",guard)
	_left.transform = tl
	_left.pose("Relaxed","Fist",guard)
	_aim_sleeve(_sl_r, tr, Vector3.ZERO, base * er)
	_aim_sleeve(_sl_l, tl, Vector3.ZERO, base * el)

## W25 S10: both hands on the snowmobile's grips. Each grip is a tool frame like the hatchet handle (tool +Y = along
## the bar toward the middle, the thumb side; tool -X = forward, where the fingers wrap), so the authored power grip
## ("ToolGrip") and its wrist offset seat the palm on the bar; the fingers then close onto the real grip section and
## the two-bone arms solve from the shoulders. BAR_ROLL / BAR_TWIST: palm-over-the-bar tuning (deg).
const BAR_ROLL := 35.0
const BAR_TWIST := 0.0
const BAR_R := 0.0165          # grip radius (m) the fingers close on
var bars_dbg := {}             # tests: grip -> palm distance per side
func _pose_bars(sled: Snowmobile) -> void:
	var inv := global_transform.affine_inverse()
	var gr := inv * sled.grip_world(1.0)
	var gl := inv * sled.grip_world(-1.0)
	# the left hand is the right hand's recipe on the left grip seen in a mirror (the left rig is the mirrored mesh)
	var mp := (gr.origin + gl.origin) * 0.5
	var mn := (gr.origin - gl.origin).normalized()
	for side in [1.0, -1.0]:
		var g := gr if side > 0.0 else _mirror(gl, mp, mn)
		var inward := (-g.basis.x).normalized() if side > 0.0 else (g.basis.x).normalized()
		var back := g.basis.z.normalized()
		back = (back - inward * inward.dot(back)).normalized()
		var tz := back.cross(inward).normalized()             # right-handed tool frame (x = back, y = inward, z)
		var tool := Transform3D(Basis(back, inward, tz), g.origin)
		tool = tool * Transform3D(Basis(Vector3.UP, deg_to_rad(BAR_ROLL)) * Basis(Vector3.RIGHT, deg_to_rad(BAR_TWIST)), Vector3.ZERO)
		var hand := tool * Transform3D(Basis(Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT), AXE_WRIST)
		if side < 0.0: hand = _mirror(hand, mp, mn)
		var rig := _right if side > 0.0 else _left
		rig.transform = hand
		rig.pose("ToolGrip")
		var gc := gr if side > 0.0 else gl
		if not dbg.has("nowrap"):
			var gg := global_transform
			rig.wrap("ToolGrip", gg * gc.origin, gg.basis * gc.basis.x.normalized(), gg.basis * gc.basis.y.normalized(), BAR_R, BAR_R)
		bars_dbg[side] = (rig.transform * PALM).distance_to(gc.origin)
		var el := Vector3(0.46 * side, -0.62, 0.22)
		_aim_sleeve(_sl_r if side > 0.0 else _sl_l, rig.transform, Vector3.ZERO, el)

## Reflect a frame across the plane (point p, unit normal n), keeping it right-handed (its local X flips).
static func _mirror(t: Transform3D, p: Vector3, n: Vector3) -> Transform3D:
	var m := Basis(Vector3(1, 0, 0) - 2.0 * n * n.x, Vector3(0, 1, 0) - 2.0 * n * n.y, Vector3(0, 0, 1) - 2.0 * n * n.z)
	var b := m * t.basis
	b.x = -b.x
	return Transform3D(b, t.origin - 2.0 * n * n.dot(t.origin - p))

## Action-owned presentation: no timers or gameplay resource mutations here.
func begin_work(kind: String, duration: float, repeating := false) -> void:
	# Recover the tool frame from the current wrist; keep the fitted socket
	# invariant while easing into a repeated service stroke.
	if kind=="hammer" and _right!=null:
		_hammer_entry=_right.transform*Transform3D(Basis(Vector3.DOWN,Vector3.FORWARD,Vector3.RIGHT),AXE_WRIST).affine_inverse()
	cancel_weapon_clip()
	end_work(false)
	if kind not in ["split", "chop", "hammer", "reach","treat","drink"]: return
	work_kind = kind; work_duration = maxf(duration,.01); work_elapsed = 0
	var cycles := 1 if kind in ["chop","reach"] else maxi(1,int(ceil(duration/.85)))
	# Final stroke reaches impact at completion; earlier strokes give rhythm.
	work_period = work_duration/(float(cycles-1)+.35/SWING_LEN)
	_work_offset = 0
	if repeating and kind == "chop":
		work_period = work_duration
		_work_offset = .35/SWING_LEN*work_period
	_swing_t = -1; _fire_t = -1
func update_work(elapsed: float) -> void:
	if work_kind != "" and _work_tail<0: work_elapsed = clampf(elapsed,0,work_duration)
func end_work(completed: bool) -> void:
	if completed and work_kind != "":
		work_elapsed = work_duration
		_work_tail = .47/SWING_LEN*work_period if work_kind != "reach" else .15
		return
	work_kind = ""; _work_tail = -1; work_elapsed = 0;_cosmetic=false
func work_impacts(elapsed: float) -> int:
	if work_kind not in ["split","hammer"]: return 0
	return maxi(0,int(floor(elapsed/work_period-.35/SWING_LEN+.00001))+1)
func _hammer_curve(phase:float)->Vector2:
	var impact:=.35/SWING_LEN
	if phase<.25:return Vector2(15,4)*_sstep(phase/.25)
	if phase<impact:return Vector2(15,4).lerp(Vector2(-9,-2),_sstep((phase-.25)/(impact-.25)))
	if phase<.50:return Vector2(-9,-2)
	return Vector2(-9,-2)*(1-_sstep((phase-.50)/.50))
func _pose_work(base: Transform3D) -> void:
	_left.visible = false; _sl_l.visible = false
	if work_kind in ["treat","drink"]:
		_pose_consumable(base);return
	if work_kind == "reach":
		var progress := clampf(work_elapsed/work_duration,0,1)
		var reach := sin(progress*PI)
		_right.transform = _free_hand(1,Vector3(.18,-.23,-.42-.14*reach),Vector3(.48,-.56,.26),-25,base)
		_right.pose("Open","Support",reach*.20)
		_aim_sleeve(_sl_r,_right.transform,Vector3.ZERO,base*Vector3(.48,-.56,.26))
		return
	var phase := fposmod(work_elapsed+_work_offset,work_period)/work_period
	var a := _swing_curve(phase*SWING_LEN)
	if work_kind == "hammer": a = _hammer_curve(phase)
	var rest := Basis(Vector3.BACK,deg_to_rad(10))*Basis(Vector3.RIGHT,deg_to_rad(-30+a.x*.9))
	var shoulder := Vector3(.20,-.30,.12)
	var rot := Basis(Vector3.RIGHT,deg_to_rad(a.x))*Basis(Vector3.UP,deg_to_rad(a.y))*Basis(Vector3.BACK,deg_to_rad(-a.y*.8))
	var w := base*_about(shoulder,rot)*Transform3D(rest,Vector3(.24,-.13,-.40))
	if work_kind=="hammer":
		w=_hammer_entry.interpolate_with(w,_sstep(work_elapsed/minf(.14,work_duration*.15)))
	var tool := _hammer if work_kind == "hammer" else _axe
	tool.transform = w.scaled_local(Vector3.ONE*1.2)
	_right.transform = w*Transform3D(Basis(Vector3.DOWN,Vector3.FORWARD,Vector3.RIGHT),AXE_WRIST)
	_right.pose("ToolGrip")
	_aim_sleeve(_sl_r,_right.transform,Vector3.ZERO,base*_about(shoulder,rot)*Vector3(.48,-.56,.30),tool)

func queue_treatment(id:String)->void:
	if id=="bandage":treatment_pending="treat"
	elif id=="clean_water":treatment_pending="drink"
func _pose_consumable(base:Transform3D)->void:
	var t:=clampf(work_elapsed/work_duration,0,1)
	var lift:=sin(t*PI)
	if work_kind=="drink":
		_right.transform=_free_hand(1,Vector3(.15,-.29+.25*lift,-.43+.15*lift),Vector3(.49,-.57,.25),-65,base)
		# Tilt the wrist and flask together; the flask must not rotate through
		# fingers whose grip stays fixed during a sip.
		_right.transform.basis*=Basis(Vector3.RIGHT,-.15-.65*lift)
		# Loosen the fingers around the actual 84mm flask body, including gloves.
		# The 2mm socket adjustment and release were fitted to deformed vertices.
		_right.pose("BottleGrip","",0,.24)
		_bottle.visible=true;_bottle.transform=_right.transform*Transform3D(Basis(Vector3.BACK,PI*.5),Vector3(.12,-.064,-.095))
	else:
		_left.visible=true;_sl_l.visible=true
		_left.transform=_free_hand(-1,Vector3(-.12,-.26,-.44),Vector3(-.46,-.57,.22),35,base);_left.pose("Open","Support",.35)
		_aim_sleeve(_sl_l,_left.transform,Vector3.ZERO,base*Vector3(-.46,-.57,.22))
		_right.transform=_free_hand(1,Vector3(.11-.07*lift,-.25+.025*sin(t*TAU*2),-.43),Vector3(.46,-.57,.25),-35,base);_right.pose("Shaft","Support",.2)
		_roll.visible=true;_roll.transform=_right.transform*Transform3D(Basis.IDENTITY,Vector3(0,-.075,-.075))
	# the clamp turns flask / bandage with the hand, so the fitted grip stays on them
	_aim_sleeve(_sl_r,_right.transform,Vector3.ZERO,base*Vector3(.49,-.57,.25),_bottle if work_kind=="drink" else _roll,CLAMP_MAX)
