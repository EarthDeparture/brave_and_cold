extends Control
## Title screen (TLD-style): live-looking backdrops rendered from the current game
## (tests/visual/capture_landscape_beauties.gd) that drift and crossfade with snowfall,
## a quiet serif title, plain text menu items, Continue with the save's day and time,
## a confirm before New Game overwrites a save, a Controls page, and fades in and out.
## Command-line hooks kept for tooling: menushot=<png>, autostart, autocontinue.

const GAME := "res://world/game_world.tscn"
const QuitPrompt := preload("res://ui/quit_confirmation.gd")
const BACKDROPS := MenuBackdrops.IMAGES
const HOLD_S := 42.0
const FADE_S := 5.0
const TEXT := MenuStyle.TEXT
const BRIGHT := MenuStyle.BRIGHT
const MUTED := MenuStyle.MUTED
const OCHRE := MenuStyle.OCHRE
const TIPS := [
	"A fire on embers relights without a match. Feed it before it goes cold.",
	"Wind snuffs matches. Light a campfire in the lee of a trunk or a wall.",
	"Wet boots freeze toes. Dry your clothes by a stove before a long walk.",
	"Food keeps far longer in a cold box outside than in a warm cabin.",
	"Firelight carries at night. The dead come to light.",
	"A snare by a rabbit warren checks itself every hour.",
	"Tea warms you from the inside. Rose hips grow along the road.",
]

var _layers: Array[TextureRect] = []
var _backdrops: MenuBackdrops
var _live_building := false
var _cur := 0
var _main: VBoxContainer
var _items: Array[Button] = []
var _options: OptionsPanel
var _controls: Control
var _confirm: Control
var _play: MenuPage
var _mode_buttons: Array[Button] = []
var _confirm_title: Label
var _confirm_note: Label
var _save: Dictionary = {}
var _layout_window_size := Vector2i.ZERO
var _quit_confirm: QuitPrompt
var _quit_return_page: Control
var _quit_return_focus: Control
var _quit_options_key := ""
var _quit_options_scroll := 0
var _previous_auto_accept_quit := true
var _loading: Control
var _load_fill: ColorRect
var _load_stage: Label
const LOAD_BAR_W := 420.0
var _black: ColorRect
var _wind: AudioStreamPlayer
var _music: MenuMusic
var _starting := false
# Photographs rotate alongside an optional live 3D lookout slot.
var _base: ColorRect
var _still_timer: Timer
var _diorama: MenuDiorama
var _live := false
const LIVE_DELAY_S := 2.4      # build after the fade-in, not during it (terrain load hitches)
const LIVE_FADE_S := 4.0
const LOOKOUT_STILL := 0       # Golden lookout fallback when releasing the live slot.
const LIVE_IDLE_MS := 800      # the terrain load is one ~0.6 s hitch: wait for a quiet moment
var _last_input_ms := 0

func _ready() -> void:
	Settings.load_all()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var base := ColorRect.new(); base.color = Color(0.02, 0.025, 0.035); base.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(base)
	base.set_meta("loading_keep", true); _base = base
	_add_backdrops()
	_add_grade()
	get_child(get_child_count() - 1).set_meta("loading_keep", true)   # the grade rect
	_save = SaveGame.read()
	_build_main()
	_build_play()
	_build_controls()
	_build_confirm()
	_options = OptionsPanel.new()   # full-rect: lays its pages out in the same left column
	_options.back_label = "MAIN MENU"
	_options.visible = false
	_options.closed.connect(_show_main)
	add_child(_options)
	_quit_confirm = QuitPrompt.new()
	_quit_confirm.cancelled.connect(_cancel_quit)
	_quit_confirm.confirmed.connect(_quit_now)
	add_child(_quit_confirm)
	_build_loading()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_previous_auto_accept_quit = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_quit)
	_black = ColorRect.new(); _black.color = Color.BLACK; _black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_black)
	create_tween().tween_property(_black, "modulate:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	_main.modulate.a = 0.0
	create_tween().tween_property(_main, "modulate:a", 1.0, 1.4).set_delay(0.7)
	MenuStyle.quiet_until_ms = Time.get_ticks_msec() + 700  # no tick for the opening auto-focus
	_wind = AudioStreamPlayer.new(); _wind.stream = Sfx.get_stream("wind"); _wind.volume_db = -40.0; add_child(_wind); _wind.play()
	if not "autostart" in OS.get_cmdline_user_args() and not "autocontinue" in OS.get_cmdline_user_args():
		_music = MenuMusic.new(); add_child(_music)   # fades in from silence with the title (4 s)
	create_tween().tween_property(_wind, "volume_db", -16.0, 2.5)
	if not _items.is_empty(): _items[0].grab_focus.call_deferred()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("menushot="):
			_black.modulate.a = 0.0; _main.modulate.a = 1.0
			var page := ""
			for b in OS.get_cmdline_user_args():
				if b.begins_with("menupage="): page = b.substr(9)
				if b.begins_with("menubg="): _show_backdrop(int(b.substr(7)), true)
			if page == "controls": _show_controls()
			elif page == "play": _show_play()
			elif page == "confirm": _confirm.visible = true; _main.visible = false
			elif page == "loading":
				_main.visible = false; _loading.visible = true
				_load_stage.text = "GROWING THE TIMBER"; _load_fill.size.x = LOAD_BAR_W * 0.42
			elif page.begins_with("options"):   # options / options_video / options_controls ...
				_show_options()
				if page.contains("_"): _options.open_page(page.get_slice("_", 1))
			if "menulive" in OS.get_cmdline_user_args():
				await _go_live_now()
				await get_tree().create_timer(LIVE_FADE_S + 1.0).timeout
				print("MENU_LIVE fps=%d" % Engine.get_frames_per_second())
			await get_tree().create_timer(1.2).timeout
			get_viewport().get_texture().get_image().save_png(a.substr(9))
			print("MENU_SHOT")
			get_tree().quit()
		elif a == "autostart" or a == "autocontinue":
			# Scripted start: skip the menu's 1.6 s fade-in, or the first loading frame is black.
			_black.modulate.a = 0.0; _black.visible = false
			if a == "autostart": _new_game_now()
			else: _continue()
	if not _starting and not Array(OS.get_cmdline_user_args()).any(func(x: String) -> bool: return x.begins_with("menushot=")):
		_maybe_live()


## The expensive live 3D preview is opt-in for tooling. Production menus use
## native 4K photographs with smooth shader motion and animated light snow.
func _live_allowed() -> bool:
	return DisplayServer.get_name() != "headless" and MenuDiorama.available() \
		and "menulive" in OS.get_cmdline_user_args() and not ("menustill" in OS.get_cmdline_user_args())


func _maybe_live() -> void:
	if not _live_allowed(): return
	await get_tree().create_timer(LIVE_DELAY_S).timeout
	# don't freeze the menu under a moving mouse / key press: wait for ~0.8 s of no input
	while is_inside_tree() and not _starting and Time.get_ticks_msec() - _last_input_ms < LIVE_IDLE_MS:
		await get_tree().create_timer(0.2).timeout
	if _starting or not is_inside_tree(): return
	await _go_live_now()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion or e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton:
		_last_input_ms = Time.get_ticks_msec()


func _go_live_now() -> void:
	if _diorama != null or _starting: return
	_live_building = true
	var viewport := _backdrops.create_live_view()
	_diorama = MenuDiorama.new()
	viewport.add_child(_diorama)
	await _diorama.build()
	if _starting or not _diorama.ready_ok:
		_live_building = false
		return
	await _backdrops.add_live_slot()
	_live_building = false

# --- backdrop ---------------------------------------------------------------

func _add_backdrops() -> void:
	_backdrops = MenuBackdrops.new()
	_backdrops.set_meta("loading_keep", true)
	add_child(_backdrops)
	_layers = _backdrops.layers
	_cur = _backdrops.current
	_still_timer = _backdrops.timer
	_backdrops.changed.connect(func(index: int) -> void:
		_cur = index
		_live = index == _backdrops.live_index)

func _show_backdrop(i: int, instant := false) -> void:
	_backdrops.show_index(i, instant)

## Vignette, a darker wash behind the menu column, and fine animated grain.
func _add_grade() -> void:
	var r := ColorRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float grain = 0.035;
float hash(vec2 p){ return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment(){
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - vec2(0.55, 0.5)) * vec2(1.15, 1.0);
	float vig = smoothstep(0.35, 0.95, length(c));
	float column = (1.0 - smoothstep(0.0, 0.48, uv.x)) * 0.55;
	float floor_shade = smoothstep(0.62, 1.0, uv.y) * 0.35;
	float a = clamp(vig * 0.75 + column + floor_shade, 0.0, 0.85);
	float n = (hash(floor(FRAGCOORD.xy) + floor(TIME * 24.0)) - 0.5) * grain;
	COLOR = vec4(vec3(0.012, 0.016, 0.026) + n, a + abs(n));
}"""
	var m := ShaderMaterial.new(); m.shader = sh; r.material = m
	add_child(r)

# --- type -------------------------------------------------------------------

## Body face (bundled Barlow Regular); names are only the missing-file fallback.
static func _font(names: Array, weight: int, spacing: int) -> Font: return MenuStyle.font(MenuStyle.BODY_FILE, names, weight, spacing)
static func _title_font() -> Font: return MenuStyle.title_font()

const LOGO := "res://assets/ui/logo.png"
## Weathered painted wordmark (tools/ui/make_logo.py); typeset text if the file is missing.
func _title() -> Control:
	if ResourceLoader.exists(LOGO):
		var tex := load(LOGO) as Texture2D
		if tex != null:
			var r := TextureRect.new(); r.name = "Logo"; r.texture = tex
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			var w := 680.0  # emblem + wordmark lockup
			r.custom_minimum_size = Vector2(w, w * float(tex.get_height()) / float(tex.get_width()))
			r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			return r
	return _text("BRAVE AND COLD", _title_font(), 54, Color(0.92, 0.91, 0.87))
static func _menu_font() -> Font: return MenuStyle.item_font()
func _text(s: String, font: Font, size: int, col: Color) -> Label: return MenuStyle.text(s, font, size, col)

func _item(s: String, act: Callable, note := "", font_size := 22) -> Button:
	var b := MenuStyle.item(s, act, font_size)
	if note != "": b.set_meta("note", note)
	return b

# --- pages ------------------------------------------------------------------

func _build_main() -> void:
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 6)
	add_child(_main)
	_main.add_child(_title())
	var rule := ColorRect.new(); rule.color = Color(OCHRE, 0.75); rule.custom_minimum_size = Vector2(250, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _main.add_child(rule)
	var tag := _text("SURVIVE THE COLD  ·  SURVIVE THE DEAD", _font(["Bahnschrift", "Segoe UI", "Arial"], 300, 2), 16, MUTED)
	_main.add_child(tag)
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 48); _main.add_child(gap)
	var resumable := SaveGame.can_continue(_save)
	if resumable:
		_items.append(_item("Continue", _continue, _save_note(), 38))
	_items.append(_item("Play", _show_play, "", 30 if resumable else 38))
	_items.append(_item("Options", _show_options))
	_items.append(_item("Controls", _show_controls))
	_items.append(_item("Quit", _quit))
	for b in _items:
		if b.text == "OPTIONS":
			var utility_gap := Control.new(); utility_gap.custom_minimum_size.y = 26; _main.add_child(utility_gap)
		_main.add_child(b)
		if b.has_meta("note"):   # the save's day / time, tucked under Continue
			var n := _text(String(b.get_meta("note")), MenuStyle.body_font(), 18, MUTED)
			var m := MarginContainer.new(); m.add_theme_constant_override("margin_left", 26); m.add_theme_constant_override("margin_top", -8)
			m.add_theme_constant_override("margin_bottom", 8); m.add_child(n); _main.add_child(m)
	var build := _text("Pre-alpha build", _menu_font(), 14, Color(MUTED, 0.7))
	build.name = "BuildLabel"
	build.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	build.grow_horizontal = Control.GROW_DIRECTION_BEGIN; build.grow_vertical = Control.GROW_DIRECTION_BEGIN
	build.offset_right = -36.0; build.offset_bottom = -28.0
	add_child(build)

func _layout() -> void:
	_layout_window_size = get_window().size
	MenuStyle.place_column(_main)
	for page: MenuPage in [_play, _controls, _confirm, _quit_confirm]:
		page.place()
	var factor := MenuStyle.ui_scale(get_viewport())
	var build := get_node("BuildLabel") as Label
	build.set_anchors_preset(Control.PRESET_TOP_LEFT)
	build.scale = Vector2.ONE * factor
	build.position = get_viewport_rect().size - (build.get_combined_minimum_size() + Vector2(36, 28)) * factor
	_loading.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_loading.scale = Vector2.ONE * factor
	_loading.position = Vector2(get_viewport_rect().size.x * 0.0625, get_viewport_rect().size.y - (90.0 + _loading.get_combined_minimum_size().y) * factor)

func _process(_delta: float) -> void:
	# Canvas stretching can retain the same logical viewport size when the
	# physical window changes, so Control.resized alone cannot drive UI scaling.
	if get_window().size != _layout_window_size:
		_layout()

## Compact run identity from the save itself.
func _save_note() -> String:
	if not SaveGame.can_continue(_save): return "No active run."
	var sv := _save
	var parts: Array = []
	var ck: Dictionary = sv.get("clock", {}) if sv.get("clock", {}) is Dictionary else {}
	if ck.has("day"): parts.append("Day %d" % int(ck.day))
	if ck.has("hour"):
		var h := float(ck.hour); parts.append("%02d:%02d" % [int(h) % 24, int(fmod(h, 1.0) * 60.0)])
	parts.append("Hardcore" if sv.get("difficulty", Difficulty.NORMAL) == Difficulty.HARDCORE else "Standard")
	return "   ·   ".join(parts)

## W19l: a MenuPage ("‹ MAIN MENU" arrow, scrolling body) in the left column.
func _page(title: String, back := Callable(), parent_label := "MAIN MENU") -> MenuPage:
	var box := MenuPage.new(title, parent_label)
	box.back_requested.connect(back if back.is_valid() else _show_main)
	add_child(box)
	box.place()
	return box

func _build_play() -> void:
	_play = _page("PLAY")
	# Play is navigation. A run's difficulty is selected only on this page.
	for spec: Array in [["Standard", Difficulty.NORMAL, "The survival experience.", 30], ["Are You Dead Yet?", Difficulty.HARDCORE, "Colder nights, scarcer supplies, and more dangerous infected.\nOne life. Death deletes the save.", 26]]:
		if spec[1] == Difficulty.HARDCORE:
			var gap := Control.new(); gap.custom_minimum_size.y = 20; _play.add(gap)
			var label := _text("HARDCORE", _menu_font(), 16, OCHRE)
			var label_margin := MarginContainer.new()
			label_margin.add_theme_constant_override("margin_left", 26)
			label_margin.add_child(label); _play.add(label_margin)
		var mode: String = spec[1]
		var button := MenuStyle.item(spec[0], func() -> void: _choose_mode(mode), int(spec[3]))
		_mode_buttons.append(button)
		_play.add(button)
		var note := _text(spec[2], MenuStyle.body_font(), 18, MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var margin := MarginContainer.new(); margin.add_theme_constant_override("margin_left", 26)
		margin.add_child(note); _play.add(margin)

func _choose_mode(mode: String) -> void:
	Difficulty.chosen = mode
	_new_game()

const BINDS := OptionsPanel.BINDS

func _build_controls() -> void:
	var box := _page("CONTROLS")
	box.add(OptionsPanel.binds_grid())
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 22); box.add(gap)
	box.add(_item("Back", _show_main))
	_controls = box

func _build_confirm() -> void:
	var box := _page("NEW GAME", _return_to_play, "PLAY")
	_confirm_title = _text("", _menu_font(), 24, BRIGHT); box.add(_confirm_title)
	_confirm_note = _text("", MenuStyle.body_font(), 18, TEXT)
	_confirm_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; box.add(_confirm_note)
	box.add(_text("Starting over replaces your saved game.", MenuStyle.body_font(), 20, TEXT))
	box.add(_text(_save_note() if SaveGame.exists() else "", MenuStyle.body_font(), 18, MUTED))
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 22); box.add(gap)
	box.add(_item("Start over", _new_game_now))
	box.add(_item("Back", _return_to_play))
	_confirm = box

func _build_loading() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	box.offset_left = 120.0; box.offset_bottom = -90.0
	box.grow_horizontal = Control.GROW_DIRECTION_END; box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_theme_constant_override("separation", 10)
	box.add_child(_text("ENTERING THE VALLEY", _menu_font(), 22, BRIGHT))
	box.add_child(_text(TIPS[randi() % TIPS.size()], _menu_font(), 18, MUTED))
	# M5 progress: thin track + ochre fill + the current build stage, driven by LoadingOverlay
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 6); box.add_child(gap)
	var track := ColorRect.new(); track.color = Color(1, 1, 1, 0.14)
	track.custom_minimum_size = Vector2(LOAD_BAR_W, 2); track.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_load_fill = ColorRect.new(); _load_fill.color = Color(OCHRE, 0.9); _load_fill.size = Vector2(0, 2)
	track.add_child(_load_fill); box.add_child(track)
	_load_stage = _text("", _font(["Bahnschrift", "Segoe UI", "Arial"], 300, 1), 18, MUTED)
	box.add_child(_load_stage)
	box.visible = false
	add_child(box)
	_loading = box

func _unhandled_input(e: InputEvent) -> void:
	if MenuPage.is_back(e) and not _starting and _quit_confirm.visible:
		MenuStyle.sound(self, "back")
		_cancel_quit()
		get_viewport().set_input_as_handled()
		return
	if MenuPage.is_back(e) and not _starting and (_controls.visible or _confirm.visible or _play.visible):
		MenuStyle.sound(self, "back")
		if _confirm.visible: _return_to_play()
		else: _show_main()
		get_viewport().set_input_as_handled()

func _focus_first(page: Control) -> void:
	if page is MenuPage: (page as MenuPage).focus_first(); return
	for c in page.get_children():
		if c is Button: (c as Button).grab_focus(); return

func _show_options() -> void:
	_main.visible = false; _options.visible = true

func _show_controls() -> void:
	_main.visible = false; _controls.visible = true; _focus_first(_controls)

func _show_play() -> void:
	_main.visible = false; _confirm.visible = false; _play.visible = true
	_play.scroll.scroll_vertical = 0
	_mode_buttons[0].grab_focus.call_deferred()

func _return_to_play() -> void:
	_confirm.visible = false; _play.visible = true
	_mode_buttons[1 if Difficulty.chosen == Difficulty.HARDCORE else 0].grab_focus.call_deferred()

func _show_main() -> void:
	var from := "options" if _options.visible else ("controls" if _controls.visible else ("play" if _play.visible or _confirm.visible else ""))
	_options.visible = false; _controls.visible = false; _confirm.visible = false; _play.visible = false
	_main.visible = true
	# back on the item that opened the page (real menus), else the first
	var want: String = {"options": "OPTIONS", "controls": "CONTROLS", "play": "PLAY"}.get(from, "")
	for b in _items:
		if b.text == want: b.grab_focus(); return
	if not _items.is_empty(): _items[0].grab_focus()

# --- flow -------------------------------------------------------------------

func _new_game() -> void:
	if SaveGame.exists():
		_confirm_title.text = "ARE YOU DEAD YET?" if Difficulty.chosen == Difficulty.HARDCORE else "STANDARD"
		_confirm_note.text = "One life. Death deletes the save." if Difficulty.chosen == Difficulty.HARDCORE else "The survival experience."
		_main.visible = false; _play.visible = false; _confirm.visible = true; _focus_first(_confirm)
	else:
		_new_game_now()

func _new_game_now() -> void:
	SaveGame.pending = {}
	_start()

func _continue() -> void:
	var saved := SaveGame.read()
	if not SaveGame.can_continue(saved): return
	SaveGame.pending = saved
	_start()

func _start() -> void:
	if _starting: return
	SaveGame.admin_checkpoint = {}
	_starting = true
	MenuStyle.sound(self, "start")
	if _music != null: _music.leave()   # 1.6 s fade-out, carried over the scene change (finishes before the world build)
	# Let a partially built slice finish before freeing its nodes under an awaited build.
	while _live_building: await get_tree().process_frame
	_backdrops.prepare_loading(LOOKOUT_STILL)
	_diorama = null; _live = false
	_main.visible = false; _confirm.visible = false; _controls.visible = false; _play.visible = false
	_loading.visible = true
	_load_stage.text = "READING THE MAP"
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_wind, "volume_db", -40.0, 0.9)
	await get_tree().process_frame
	await get_tree().process_frame
	# Hand the loading look to a root-level overlay so it outlives this scene, then load.
	var keep: Array = []
	for c in get_children():
		if c.has_meta("loading_keep") or c == _loading:
			keep.append(c)
	LoadingOverlay.adopt(get_tree(), keep, _load_fill, LOAD_BAR_W, _load_stage, null)
	LoadingOverlay.current.set_progress(0.01, "Reading the map")
	# The world scene's script and its preloads take seconds to load (3.9 s headless):
	# load them on a worker thread so the overlay keeps drawing, then switch scenes.
	var t0 := Time.get_ticks_msec()
	if ResourceLoader.load_threaded_request(GAME) == OK:
		var prog: Array = []
		while true:
			var st := ResourceLoader.load_threaded_get_status(GAME, prog)
			if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS: break
			# Godot reports this load in a couple of coarse steps; ease on elapsed time too
			# (approaches 90% of the slice over ~3 s) so the bar never stalls, then take the max.
			var real := float(prog[0]) if not prog.is_empty() else 0.0
			var eased := 0.9 * (1.0 - exp(-float(Time.get_ticks_msec() - t0) / 1500.0))
			LoadingOverlay.current.set_progress(lerpf(0.01, LoadingOverlay.WORLD_BASE, maxf(real, eased)), "Reading the map")
			await get_tree().process_frame
		var packed := ResourceLoader.load_threaded_get(GAME) as PackedScene
		print("LOAD_STAGE scene %d ms" % (Time.get_ticks_msec() - t0))
		# the world build holds the main thread for seconds: the music must be silent before it starts, or the
		# fade tween stalls and the theme hangs at half volume through the first build stages
		while MenuMusic.current != null and is_instance_valid(MenuMusic.current) and MenuMusic.current.gain > 0.001:
			await get_tree().process_frame
		if packed != null:
			get_tree().change_scene_to_packed(packed)
			return
	get_tree().change_scene_to_file(GAME)

func _quit() -> void:
	if _starting or _quit_confirm.visible: return
	_quit_return_focus = get_viewport().gui_get_focus_owner()
	_quit_options_key = ""
	for page: Control in [_main, _play, _controls, _confirm, _options]:
		if page.visible:
			_quit_return_page = page
			if page == _options:
				var current := _options.current()
				_quit_options_key = str(_options.pages.find_key(current)) if current != _options.root_page else ""
				_quit_options_scroll = current.scroll.scroll_vertical
			page.visible = false
	_quit_confirm.show_prompt()

func _cancel_quit() -> void:
	_quit_confirm.visible = false
	if _quit_return_page == null: return
	_quit_return_page.visible = true
	if _quit_return_page == _options:
		if _quit_options_key != "": _options.open_page(_quit_options_key)
		_options.current().scroll.scroll_vertical = _quit_options_scroll
	if is_instance_valid(_quit_return_focus) and _quit_return_focus.is_visible_in_tree():
		_quit_return_focus.grab_focus.call_deferred()

func _quit_now() -> void:
	if _starting: return
	_starting = true
	Settings.save_all()
	if _music != null: _music.fade_to(0.0, 0.5)
	var tw := create_tween(); tw.tween_property(_black, "modulate:a", 1.0, 0.5)
	await tw.finished
	get_tree().quit()

func _exit_tree() -> void:
	get_tree().auto_accept_quit = _previous_auto_accept_quit
