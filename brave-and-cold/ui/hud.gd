class_name Hud
extends CanvasLayer
## Arma 2 / DayZ-mod style HUD: status pictograms bottom-right (white -> yellow -> red), debug-monitor bottom-left,
## system messages, scroll-wheel action menu left of centre, weapon readout, damage desaturation/vignette.
## F3 toggles the monitor, F4 the developer overlay.

const MSG_LIFE := 8.0
const MAX_MSGS := 6
const SCREEN_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float sat = 1.0;
uniform float dark = 0.0;
uniform float cold = 0.0;
uniform float flash = 0.0;
uniform float freeze = 0.0;   // W25 S17: 0 .. 1 as the core falls toward freezing to death
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(g), c, sat);
	vec2 q = (SCREEN_UV - 0.5) * vec2(1.0, 0.85);
	float v = smoothstep(0.22, 0.80, length(q));
	c = mix(c, vec3(0.0), v * dark);
	c = mix(c, vec3(0.62, 0.78, 0.98), v * cold * 0.55);
	// W25 S17 (Troy: freezing gave little warning). Past the cold vignette the whole picture drains to a pale, washed-
	// out blue as death nears: colour leaches out, the image lifts toward ice-white, frost closes from the edges.
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(lum), freeze * 0.85);
	c = mix(c, vec3(0.70, 0.82, 0.95) * (0.62 + 0.55 * lum), freeze * 0.72);
	c = mix(c, vec3(0.86, 0.93, 1.0), smoothstep(0.30, 0.85, length(q)) * freeze * 0.75);
	c = mix(c, vec3(0.55, 0.0, 0.0), flash * (0.2 + 0.7 * v));
	COLOR = vec4(c, 1.0);
}
"""

var radio_heading := ""
var radio_device := ""
var radio_text := ""
var prompt := ""          # kept for tests: text of the selected action
var info := ""            # developer overlay extra line
var indoor_c := NAN       # room air temperature while indoors (GameWorld rooms)
var player: Player
var body: BodyTemperature
var snow: SnowField
var clock: GameClock
var weather: Weather
var needs: Needs
var inv: Inventory
var actions: Array = []   # action-menu lines
var action_sel := 0
var action_t := -1.0       # hold-to-act progress 0..1, -1 = none
var action_label := ""
var sleep_fade := 0.0      # 0..1 black-out while sleeping
var sleep_text := ""
var rifle_up := false
var aim_k := 0.0  # rifle aim blend, from the player
var spread_deg := 0.0   # W21 P5d: the shot cone now (half-angle); the hip crosshair opens to it
var cam_fov := 70.0
var hit_ms := -9999  # last confirmed hit (ticks ms)
var hit_kill := false
var hit_head := false
var miss_ms := -9999
var kills := 0
var show_monitor := true
var show_dev := false
var aware := 0.0          # A5: the most aware infected nearby (0 = none above 0.15); drawn as a faint eye
var aware_chase := false
var track_hint := ""   # alive A1: what the prints / blood under the crosshair say ("Deer · fresh · running")
var hide_ui := false   # gear screen covers everything

var _ui: Control
var _fx: ColorRect
var _fx_mat: ShaderMaterial
var _msgs: Array = []     # [{t, text}]
var _place := {}          # W18 O6: {name, sub, t} the location card on first entry
const PLACE_LIFE := 6.5
var _flash := 0.0
var _last_hp := 100.0
## W25 S17: seconds until death from each cause at the current trend (real seconds; INF = not dying). Icons only
## flash - red - inside DEATH_WARN_S; the freeze wash deepens with the core temperature itself.
const DEATH_WARN_S := 15.0
var death_eta := {"blood": INF, "food": INF, "water": INF, "temp": INF}
var _core_rate := 0.0
var _hp_rate := 0.0
var _last_core := NAN
var _last_hp_t := NAN
var _t := 0.0
var _redraw_t := 1.0
var scoped := false   # aimed through a rifle optic (viewmodel hides the rifle)
var optic_kind := ""   # RifleDB optic type of the slung rifle (reflex: no vignette, dot only)
var scope: ScopeOverlay


func setup(p: Player, b: BodyTemperature, s: SnowField, c: GameClock) -> void:
	player = p
	body = b
	snow = s
	clock = c
	_last_hp = p.health
	_fx = ColorRect.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SCREEN_SHADER
	_fx_mat = ShaderMaterial.new()
	_fx_mat.shader = sh
	_fx.material = _fx_mat
	add_child(_fx)
	scope = ScopeOverlay.new()
	add_child(scope)   # above the 3D/screen fx, below text and prompts
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	add_child(_ui)


func say(msg: String) -> void:
	_msgs.append({"t": 0.0, "text": msg})
	while _msgs.size() > MAX_MSGS:
		_msgs.pop_front()


func place_card(name: String, sub: String) -> void:
	_place = {"name": name, "sub": sub, "t": 0.0}
	_stinger()


## W25 S11: a short swelling chord under the place card (tools/audio/gen_discovery_stinger.py), on the Music bus so
## the music slider owns it.
const STINGER := "res://assets/audio/ui/discovery_stinger.wav"
var _sting: AudioStreamPlayer
var stinger_plays := 0
func _stinger() -> void:
	if not ResourceLoader.exists(STINGER): return
	if _sting == null:
		_sting = AudioStreamPlayer.new(); _sting.stream = load(STINGER); _sting.volume_db = -4.0
		_sting.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
		add_child(_sting)
	_sting.play(); stinger_plays += 1


func place_card_name() -> String:
	return String(_place.get("name", ""))


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F3:
			show_monitor = not show_monitor
		elif e.keycode == KEY_F4:
			show_dev = not show_dev


func _process(delta: float) -> void:
	if player == null:
		return
	_t += delta
	# W4: the track read fades in / out instead of popping (keeps the last words while it fades)
	if track_hint != "":
		_th_text = track_hint
		_th_a = move_toward(_th_a, 1.0, delta * 5.0)
	else:
		_th_a = move_toward(_th_a, 0.0, delta * 3.0)
	if not _place.is_empty():
		_place["t"] = float(_place["t"]) + delta
		if float(_place["t"]) > PLACE_LIFE: _place = {}
	for m in _msgs:
		m["t"] += delta
	while not _msgs.is_empty() and float(_msgs[0]["t"]) > MSG_LIFE:
		_msgs.pop_front()
	if player.health < _last_hp - 0.4:
		_flash = minf(1.0, _flash + (_last_hp - player.health) / 25.0)
	_last_hp = player.health
	_flash = maxf(0.0, _flash - delta * 1.6)
	var h := clampf(player.health / 100.0, 0.0, 1.0)
	_fx_mat.set_shader_parameter("sat", lerpf(0.25, 1.0, smoothstep(0.0, 0.65, h)))
	_fx_mat.set_shader_parameter("dark", (1.0 - smoothstep(0.0, 0.7, h)) * 0.85)
	_fx_mat.set_shader_parameter("cold", clampf((36.0 - body.core) / 2.0, 0.0, 1.0))
	_fx_mat.set_shader_parameter("freeze", freeze_k())
	_death_trend(delta)
	_fx_mat.set_shader_parameter("flash", _flash)
	aim_k = player.aim_k if player != null else 0.0
	# Text layout is the costly part (~1.5 ms/frame measured). Redraw at 30 Hz unless something
	# is animating: hold ring, aim blend, hit marker, damage flash, struggle, sleep or death.
	if Settings.show_fps: _fps_tick(delta)
	_redraw_t += delta
	var live := not _place.is_empty() or action_t >= 0.0 or (aim_k > 0.0 and aim_k < 1.0) or _flash > 0.0 or player.struggling or player.dead or sleep_fade > 0.0 or Time.get_ticks_msec() - hit_ms < 600
	if live or _redraw_t >= 1.0 / 30.0:
		_redraw_t = 0.0
		_ui.queue_redraw()


# ---------------------------------------------------------------- drawing

func _frac_blood() -> float:
	return clampf(player.health / 100.0, 0.0, 1.0)


func _frac_food() -> float:
	return clampf(needs.calories / 1500.0, 0.0, 1.0) if needs != null else 1.0


func _frac_water() -> float:
	return clampf(needs.water / 70.0, 0.0, 1.0) if needs != null else 1.0


## W25 S17: the whole way to freezing to death (28 C), not just to severe hypothermia (32): the icon went red and
## flashed with 4 C (minutes) still to go.
func _frac_temp() -> float:
	return clampf((body.core - BodyTemperature.FATAL) / (36.5 - BodyTemperature.FATAL), 0.0, 1.0)

## 0 above 34 C .. 1 at the edge of freezing to death
func freeze_k() -> float:
	return pow(clampf((34.0 - body.core) / (34.0 - (BodyTemperature.FATAL + 0.15)), 0.0, 1.0), 1.15)

func _death_trend(delta: float) -> void:
	if delta <= 0.0: return
	if not is_nan(_last_core):
		_core_rate = lerpf(_core_rate, (body.core - _last_core) / delta, clampf(delta * 0.8, 0.0, 1.0))
	_last_core = body.core
	if not is_nan(_last_hp_t):
		# a single hit is not a trend: clamp the instant rate (bleeding out runs well under 5 HP/s)
		_hp_rate = lerpf(_hp_rate, clampf((player.health - _last_hp_t) / delta, -5.0, 5.0), clampf(delta * 0.8, 0.0, 1.0))
	_last_hp_t = player.health
	death_eta.temp = (body.core - BodyTemperature.FATAL) / -_core_rate if _core_rate < -1e-5 else INF
	var hp_eta: float = player.health / -_hp_rate if _hp_rate < -1e-4 else INF
	death_eta.blood = hp_eta
	death_eta.food = hp_eta if needs != null and needs.calories <= 0.0 else INF
	death_eta.water = hp_eta if needs != null and needs.water <= 0.0 else INF


func _draw_ui() -> void:
	if player == null:
		return
	if Settings.show_fps:
		_draw_fps(_ui.size, _ui.size.y / 900.0)
	if hide_ui:
		return
	var sz := _ui.size
	var k := sz.y / 900.0
	_draw_status(sz, k)
	_draw_weapon(sz, k)
	if show_monitor:
		_draw_monitor(sz, k)
	_draw_messages(sz, k)
	_draw_place(sz, k)
	_draw_radio(sz, k)
	_draw_actions(sz, k)
	_draw_crosshair(sz, k)
	_draw_track_hint(sz, k)
	_draw_aware(sz, k)
	_draw_action(sz, k)
	if player.struggling:
		_draw_struggle(sz, k)
	if show_dev:
		_draw_dev(k)
	if sleep_fade > 0.0:
		_draw_sleep(sz, k)
	if player.dead:
		_draw_death(sz, k)


func _draw_status(sz: Vector2, k: float) -> void:
	var s := 56.0 * k
	var gap := 12.0 * k
	var kinds := ["blood", "food", "water", "temp"]
	var fr := [_frac_blood(), _frac_food(), _frac_water(), _frac_temp()]
	var x0 := sz.x - 28.0 * k - 4.0 * s - 3.0 * gap
	var y := sz.y - 28.0 * k - s
	for i in 4:
		var col := DZ.status_color(fr[i])
		# W25 S17 (Troy): steady colour while there is time; a fast red flash only in the last ~15 s before death
		if float(death_eta[kinds[i]]) <= DEATH_WARN_S:
			col = Color(0.92, 0.12, 0.10, 0.40 + 0.60 * absf(sin(_t * 6.0)))
		if i == 0 and player.injury.bleeding():
			col = Color(0.85, 0.14, 0.12, 0.65 + 0.35 * absf(sin(_t * 4.0)))   # bleeding: red pulse
		DZ.status_icon(_ui, kinds[i], Rect2(x0 + i * (s + gap), y, s, s), col)
	if player.stamina < 99.0:
		var w := 4.0 * s + 3.0 * gap
		_ui.draw_rect(Rect2(x0, y + s + 6.0 * k, w, 4.0 * k), Color(0, 0, 0, 0.55))
		var sc := Color(0.80, 0.82, 0.72) if not player.exhausted else DZ.WARN
		_ui.draw_rect(Rect2(x0, y + s + 6.0 * k, w * player.stamina / 100.0, 4.0 * k), sc)


func _draw_weapon(sz: Vector2, k: float) -> void:
	if inv == null:
		return
	var right := sz.x - 28.0 * k
	var y := sz.y - 28.0 * k - 56.0 * k - 18.0 * k
	var line := ""
	if rifle_up and inv.firearm_id() != "":
		var rid := inv.firearm_id()
		line = "%s    %d / %d" % [inv.name_of(rid).to_upper(), inv.firearm_loaded(), maxi(0, inv.count(RifleDB.ammo_id(inv.firearm_id())) - inv.firearm_loaded())]
		if inv.firearm_loaded() == 0 and inv.count(RifleDB.ammo_id(inv.firearm_id())) > 0: line += "    [R] RELOAD"
		var lt := RifleDB.light(rid)
		if not lt.is_empty():
			var lh := float(RifleDB.fitted(rid).get("light_h", 0.0))
			var pct := int(round(100.0 * lh / maxf(0.01, float(lt.get("battery_h", 1.0)))))
			line += "    [L] LIGHT %s %d%%" % ["ON" if inv.light_on and lh > 0.0 else "OFF", pct]
	elif inv.count("axe") > 0:
		line = "HATCHET"
	if line != "":
		DZ.text(_ui, line, Vector2(right - 680.0 * k, y), int(21.0 * k), DZ.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 680.0 * k)
		y -= 26.0 * k
	var q := ""
	if inv.count("flashlight") > 0 and not rifle_up:
		q += "[L] Flashlight %s %d%%    " % ["on" if inv.torch_on and inv.torch_h > 0.0 else "off", int(round(100.0 * inv.torch_h / 6.0))]
	if inv.count("flare") > 0:
		q += "[V] Flare x%d    " % inv.count("flare")
	if inv.count("matches") > 0 and inv.count("wood") > 0:
		q += "[B] Campfire"
	if q != "":
		DZ.text(_ui, q.strip_edges(), Vector2(right - 560.0 * k, y), int(14.0 * k), DZ.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 560.0 * k)


func _draw_monitor(sz: Vector2, k: float) -> void:
	var lines: Array[String] = []
	lines.append("Blood: %d" % int(player.health * 120.0))
	for il in player.injury.status_lines():
		lines.append(il)
	if needs != null:
		lines.append("Food: %d kcal" % int(needs.calories))
		lines.append("Water: %d%%" % int(needs.water))
	lines.append("Temperature: %.1f C" % body.core)
	if weather != null:
		lines.append(("Indoors: %.0f C   Feels: %.0f C" % [indoor_c, body.feels_like]) if not is_nan(indoor_c) else ("Air: %.0f C   Feels: %.0f C" % [clock.ambient_c(), body.feels_like]))
		lines.append("%s   Wind: %.0f m/s" % [weather.state_name(), weather.wind])
	lines.append("Zombies killed: %d" % kills)
	var hrs := clock.total_game_s / 3600.0
	lines.append("Survived: %d d %d h" % [int(hrs / 24.0), int(fmod(hrs, 24.0))])
	lines.append("Time: %s" % clock.time_string())
	var fs := int(15.0 * k)
	var lh := 19.0 * k
	var y := sz.y - 22.0 * k - lh * (lines.size() - 1)
	for i in lines.size():
		DZ.text(_ui, lines[i], Vector2(24.0 * k, y + i * lh), fs, Color(0.80, 0.82, 0.76, 0.92))


func _draw_messages(sz: Vector2, k: float) -> void:
	var lh := 20.0 * k
	var base := sz.y - 22.0 * k - 19.0 * k * 8.0 - 26.0 * k
	if not show_monitor:
		base = sz.y - 30.0 * k
	var n := _msgs.size()
	for i in n:
		var m: Dictionary = _msgs[n - 1 - i]
		var a := clampf((MSG_LIFE - float(m["t"])) / 2.0, 0.0, 1.0)
		DZ.text(_ui, String(m["text"]), Vector2(24.0 * k, base - i * lh), int(16.0 * k), Color(0.95, 0.85, 0.45, a))


## Centred in the upper third, fades in, holds, fades out; a thin rule between the name and the line under it.
func _draw_place(sz: Vector2, k: float) -> void:
	if _place.is_empty():
		return
	var t := float(_place["t"])
	var a := clampf(t / 1.2, 0.0, 1.0) * clampf((PLACE_LIFE - t) / 1.8, 0.0, 1.0)
	a = a * a * (3.0 - 2.0 * a)
	if a <= 0.0:
		return
	var nm := String(_place["name"]).to_upper()
	var fs := int(34.0 * k)
	var y := sz.y * 0.27
	var w := DZ.text_w(nm, fs)
	DZ.text(_ui, nm, Vector2((sz.x - w) * 0.5 + 1.5 * k, y + 1.5 * k), fs, Color(0, 0, 0, 0.45 * a))
	DZ.text(_ui, nm, Vector2((sz.x - w) * 0.5, y), fs, Color(0.93, 0.92, 0.88, a))
	var rw := maxf(w * 0.55, 120.0 * k) * clampf(t / 1.6, 0.0, 1.0)
	_ui.draw_rect(Rect2(Vector2((sz.x - rw) * 0.5, y + 14.0 * k), Vector2(rw, maxf(1.0, k))), Color(0.93, 0.92, 0.88, 0.55 * a))
	var sub := String(_place["sub"])
	if sub != "":
		var fs2 := int(15.0 * k)
		var w2 := DZ.text_w(sub, fs2)
		DZ.text(_ui, sub, Vector2((sz.x - w2) * 0.5, y + 38.0 * k), fs2, Color(0.80, 0.80, 0.76, 0.85 * a))


func _draw_actions(sz: Vector2, k: float) -> void:
	if actions.is_empty() or player.dead or scoped:
		return   # nothing written over the glass
	var x := 54.0 * k
	var y := sz.y * 0.46
	var lh := 26.0 * k
	var fs := int(20.0 * k)
	var maxl := 7
	var n := actions.size()
	var first := clampi(action_sel - maxl / 2, 0, maxi(0, n - maxl))
	var shown := mini(n, maxl)
	if first > 0:
		DZ.text(_ui, "^ %d more" % first, Vector2(x, y - lh), int(13.0 * k), DZ.DIM)
	for j in shown:
		var i := first + j
		var sel: bool = i == action_sel
		var col := DZ.ACCENT if sel else Color(0.78, 0.80, 0.74, 0.78)
		if sel:
			_ui.draw_colored_polygon(PackedVector2Array([Vector2(x - 26.0 * k, y + j * lh - 14.0 * k), Vector2(x - 26.0 * k, y + j * lh + 2.0 * k), Vector2(x - 12.0 * k, y + j * lh - 6.0 * k)]), DZ.ACCENT)
		DZ.text(_ui, String(actions[i]), Vector2(x, y + j * lh), fs, col)
	var below := n - first - shown
	var yy := y + shown * lh
	if below > 0:
		DZ.text(_ui, "v %d more" % below, Vector2(x, yy - 4.0 * k), int(13.0 * k), DZ.DIM)
		yy += lh * 0.6
	if n > 1:
		DZ.text(_ui, "Mouse wheel: select (%d/%d)     E: do" % [action_sel + 1, n], Vector2(x, yy + 6.0 * k), int(12.0 * k), DZ.DIM)
	else:
		DZ.text(_ui, "E: do", Vector2(x, y + lh + 2.0 * k), int(12.0 * k), DZ.DIM)


func _draw_hitmarker(c: Vector2, k: float) -> void:
	var age := float(Time.get_ticks_msec() - hit_ms) / 1000.0
	if age < 0.0 or age > 0.35:
		return
	var a := 1.0 - age / 0.35
	var col := (Color(0.95, 0.2, 0.15, a) if hit_kill else (Color(1.0, 0.85, 0.3, a) if hit_head else Color(0.95, 0.95, 0.95, a)))
	var g := (6.0 + 5.0 * age / 0.35) * k
	var l := 8.0 * k
	for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		_ui.draw_line(c + d * g, c + d * (g + l), col, 2.5)


func _draw_aim_overlay(sz: Vector2, c: Vector2, ak: float) -> void:
	if scoped or optic_kind == "reflex":
		return   # ScopeOverlay (GPU) draws the optic picture and reticle
	if inv != null and RifleDB.is_v3(inv.firearm_id()):
		return   # v3 rifles: real modelled irons / collimated dot, no fake vignette or centre dot
	# smooth dark vignette (clear centre -> black edge), like looking down the rifle
	var r0 := sz.y * 0.42
	var r1 := sz.y * 0.62
	var r2 := sz.length()
	var n := 72
	var clear := Color(0, 0, 0, 0)
	var dark := Color(0, 0, 0, 0.82 * ak)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		_ui.draw_polygon(PackedVector2Array([c + d0 * r0, c + d0 * r1, c + d1 * r1, c + d1 * r0]), PackedColorArray([clear, dark, dark, clear]))
		_ui.draw_polygon(PackedVector2Array([c + d0 * r1, c + d0 * r2, c + d1 * r2, c + d1 * r1]), PackedColorArray([dark, dark, dark, dark]))
	_ui.draw_circle(c, 1.8, Color(0.9, 0.2, 0.15, 0.85 * ak))


## A faint eye above the crosshair: outline brightens and the pupil fills with awareness; amber once something is
## looking for you, red when it has you.
func _draw_aware(sz: Vector2, k: float) -> void:
	if aware <= 0.0 or aim_k > 0.15:
		return
	var c := Vector2(sz.x * 0.5, sz.y * 0.5 - 46.0 * k)
	var w := 15.0 * k
	var h := 6.5 * k
	var col := Color(0.92, 0.92, 0.88)
	if aware >= Zombie.SUSPICIOUS: col = Color(0.96, 0.72, 0.30)
	if aware_chase: col = Color(0.92, 0.30, 0.22)
	col.a = 0.28 + 0.55 * clampf(aware, 0.0, 1.0)
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for i in 17:
		var t := float(i) / 16.0
		var x := lerpf(-w, w, t)
		var y := h * sin(PI * t)
		top.append(c + Vector2(x, -y)); bot.append(c + Vector2(x, y))
	_ui.draw_polyline(top, col, 1.4 * maxf(k, 1.0), true)
	_ui.draw_polyline(bot, col, 1.4 * maxf(k, 1.0), true)
	_ui.draw_circle(c, 1.2 * k + 3.4 * k * clampf(aware, 0.0, 1.0), col)


var _th_text := ""
var _th_a := 0.0
func _draw_track_hint(sz: Vector2, k: float) -> void:
	if _th_a <= 0.01 or _th_text == "" or aim_k > 0.15 or action_t >= 0.0:
		return
	var a := _th_a * _th_a * (3.0 - 2.0 * _th_a)
	var fs := int(19.0 * k)
	var w := DZ.text_w(_th_text, fs)
	var p := Vector2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 + 64.0 * k)
	_ui.draw_rect(Rect2(p + Vector2(-14.0, -fs * 1.05) * k, Vector2(w + 28.0 * k, fs * 1.55)), Color(0.04, 0.05, 0.06, 0.42 * a))
	DZ.text(_ui, _th_text, p + Vector2(1, 1) * k, fs, Color(0, 0, 0, 0.6 * a))
	DZ.text(_ui, _th_text, p, fs, Color(0.90, 0.88, 0.80, 0.92 * a))


func _draw_crosshair(sz: Vector2, k: float) -> void:
	var c := sz * 0.5
	var col := Color(0.9, 0.92, 0.86, 0.6)
	_draw_hitmarker(c, k)
	if aim_k > 0.15:
		_draw_aim_overlay(sz, c, aim_k)
		return
	if rifle_up and inv != null and inv.firearm_id() != "":
		# the ticks sit on the edge of the cone the round can leave in: from the hip a pistol's covers a man at 5 m -
		# what you see is what you get, no small dot promising a headshot
		var cone := tan(deg_to_rad(spread_deg)) / tan(deg_to_rad(cam_fov) * 0.5) * sz.y * 0.5
		var g := maxf(7.0 * k, cone)
		var l := 9.0 * k
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			_ui.draw_line(c + d * g, c + d * (g + l), col, 2.0)
		_ui.draw_circle(c, 1.5, col)
	else:
		_ui.draw_circle(c, 1.6 * maxf(k, 1.0), col)


func _draw_action(sz: Vector2, k: float) -> void:
	if action_t < 0.0:
		return
	var c := sz * 0.5
	var r := 30.0 * k
	_ui.draw_arc(c, r, 0.0, TAU, 48, Color(0, 0, 0, 0.55), 7.0 * k, true)
	_ui.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(action_t, 0.0, 1.0), 48, DZ.ACCENT, 5.0 * k, true)
	DZ.text(_ui, action_label, Vector2(c.x - 160.0 * k, c.y + r + 26.0 * k), int(20.0 * k), DZ.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 320.0 * k)


func _draw_struggle(sz: Vector2, k: float) -> void:
	var w := 320.0 * k
	var x := sz.x * 0.5 - w * 0.5
	var y := sz.y * 0.5 + 70.0 * k
	DZ.text(_ui, "STRUGGLE!   mash SPACE / E", Vector2(x, y - 14.0 * k), int(24.0 * k), DZ.ACCENT, HORIZONTAL_ALIGNMENT_CENTER, w)
	_ui.draw_rect(Rect2(x, y, w, 14.0 * k), Color(0, 0, 0, 0.65))
	_ui.draw_rect(Rect2(x, y, w * player.struggle_prog, 14.0 * k), DZ.ACCENT)
	_ui.draw_rect(Rect2(x, y, w, 14.0 * k), DZ.EDGE, false, 1.5)


func _draw_dev(k: float) -> void:
	var tier: int = snow.tier_at(player.position.x, player.position.z)
	var t := ("%s   Indoors %.0f C   Feels %.0f C\n" % [clock.time_string(), indoor_c, body.feels_like]) if not is_nan(indoor_c) else ("%s   Air %.0f C   Feels %.0f C\n" % [clock.time_string(), clock.ambient_c(), body.feels_like])
	t += "Core %.1f C  %s\n" % [body.core, body.state_name()]
	t += "Snow: %s  (x%.2f speed)\n" % [SnowField.TIER_NAMES[tier], SnowField.PLAYER_SPEED[tier]]
	t += "Noise radius %.0f m%s" % [player.noise_radius(), "   [FIRE]" if player.fire_w > 0.0 else ""]
	if info != "":
		t += "\n" + info
	var y := 28.0 * k
	for line in t.split("\n"):
		DZ.text(_ui, line, Vector2(24.0 * k, y), int(14.0 * k), Color(0.7, 0.9, 0.7))
		y += 18.0 * k


func _draw_sleep(sz: Vector2, k: float) -> void:
	_ui.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, sleep_fade))
	if sleep_text != "":
		DZ.text(_ui, sleep_text, Vector2(sz.x * 0.5 - 400.0 * k, sz.y * 0.5), int(24.0 * k), Color(0.78, 0.78, 0.74, sleep_fade), HORIZONTAL_ALIGNMENT_CENTER, 800.0 * k)


func _draw_death(sz: Vector2, k: float) -> void:
	_ui.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.62))
	var cx := sz.x * 0.5
	DZ.text(_ui, "YOU ARE DEAD", Vector2(cx - 400.0 * k, sz.y * 0.42), int(58.0 * k), Color(0.80, 0.80, 0.76), HORIZONTAL_ALIGNMENT_CENTER, 800.0 * k)
	DZ.text(_ui, player.death_cause, Vector2(cx - 400.0 * k, sz.y * 0.42 + 44.0 * k), int(22.0 * k), DZ.ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 800.0 * k)
	var hrs := clock.total_game_s / 3600.0
	DZ.text(_ui, "You survived %d d %d h.   Zombies killed: %d" % [int(hrs / 24.0), int(fmod(hrs, 24.0)), kills], Vector2(cx - 400.0 * k, sz.y * 0.42 + 80.0 * k), int(18.0 * k), DZ.DIM, HORIZONTAL_ALIGNMENT_CENTER, 800.0 * k)
	DZ.text(_ui, "Your save is gone.       M: main menu" if Difficulty.permadeath() else "R: respawn from last save       M: main menu", Vector2(cx - 400.0 * k, sz.y * 0.42 + 130.0 * k), int(18.0 * k), DZ.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 800.0 * k)


func _draw_radio(sz: Vector2, k: float) -> void:
	if radio_text == "" or sleep_fade > 0: return
	var width := minf(760 * k, sz.x * .70)
	var font := DZ.font()
	var lines: Array[String] = []
	var line := ""
	for word: String in radio_text.split(" "):
		var next := line + (" " if line != "" else "") + word
		if font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, int(18*k)).x > width - 36*k:
			lines.append(line); line = word
		else: line = next
	if line != "": lines.append(line)
	var height := (52 + lines.size()*23)*k
	var at := Vector2((sz.x-width)*.5,sz.y-140*k-height)
	_ui.draw_rect(Rect2(at,Vector2(width,height)),Color(.025,.035,.04,.82))
	DZ.text(_ui,radio_heading,at+Vector2(18,26)*k,int(16*k),Color(.62,.79,1) if radio_device=="public" else Color(1,.80,.40))
	for i in lines.size(): DZ.text(_ui,lines[i],at+Vector2(18,51+i*23)*k,int(18*k),Color(.93,.93,.89))


## Options -> Show FPS: averaged over half a second (a raw per-frame number flickers unreadably), plus the
## worst frame in that window (hitches show there first) and the active graphics preset.
var _fps_worst := 0.0
var _fps_text := ""
var _fps_f0 := -1
var _fps_us0 := 0
func _fps_tick(dt: float) -> void:   # every processed frame: catches the worst frame between readouts
	_fps_worst = maxf(_fps_worst, dt)

## Average from the engine frame counter over >=0.5 s windows (independent of how often the HUD redraws).
func _draw_fps(sz: Vector2, k: float) -> void:
	var f := Engine.get_frames_drawn(); var us := Time.get_ticks_usec()
	if _fps_f0 < 0: _fps_f0 = f; _fps_us0 = us
	var span := float(us - _fps_us0) / 1000000.0
	if span >= 0.5 and f > _fps_f0:
		var avg := span / float(f - _fps_f0)
		_fps_text = "%d FPS  %.1f ms  (worst %.0f ms)  %s" % [roundi(1.0 / avg), avg * 1000.0, maxf(_fps_worst, avg) * 1000.0, Settings.graphics.capitalize()]
		_fps_f0 = f; _fps_us0 = us; _fps_worst = 0.0
	if _fps_text == "": return
	var fs := int(15.0 * k)
	var w := DZ.text_w(_fps_text, fs)
	var pos := Vector2(sz.x - w - 18.0 * k, 26.0 * k)
	DZ.text(_ui, _fps_text, pos + Vector2(1, 1), fs, Color(0, 0, 0, 0.55))
	DZ.text(_ui, _fps_text, pos, fs, Color(0.92, 0.90, 0.82, 0.92))
