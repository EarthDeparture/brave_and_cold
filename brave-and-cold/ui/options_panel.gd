class_name OptionsPanel
extends Control
## Options as real menu pages (W19l): OPTIONS lists Video / Audio / Controls / Gameplay; each opens its own
## page with a "‹ OPTIONS" back arrow, and OPTIONS has "‹ MAIN MENU" (or "‹ PAUSED"). Every page scrolls.
## Esc / pad B / mouse back go up one level; leaving OPTIONS saves and emits `closed`.
## Applies live. Drawn in MenuStyle (no box) in the left column of the title screen and the pause menu.

signal closed

const BINDS := [
	["W A S D", "Move"], ["Shift", "Sprint"], ["Space", "Jump"], ["C", "Crouch: quieter, harder to see"],
	["E (hold)", "Interact, search, stoke, cook"], ["Mouse wheel", "Choose between actions"],
	["Left mouse", "Attack, fire"], ["Right mouse", "Aim / scope"], ["X", "Raise or lower the weapon"], ["1 / 2 / 3", "Long gun / sidearm / hatchet"], ["R", "Reload"],
	["L", "Weapon light / flashlight"], ["T (hold)", "Check the watch"], ["J", "Radio notebook: what you heard"],
	["V", "Light a road flare"], ["B", "Build a campfire"], ["Tab", "Gear: clothing, food, crafting"], ["M", "Field map: plan travel, mark a destination"], ["Esc", "Pause / back"],
]
const VEHICLE_BINDS := [
	["E", "Mount / dismount"], ["F", "Start / stop engine"],
	["W / S", "Throttle / brake and reverse"], ["A / D", "Steer"], ["L", "Headlight"],
	["Space (hold)", "Load the suspension; release to jump"],
]

var back_label := "MAIN MENU"     # where OPTIONS' back arrow goes (the pause menu sets "PAUSED")
var root_page: MenuPage
var pages := {}                   # "video" / "audio" / "controls" / "gameplay" -> MenuPage
var _stack: Array[MenuPage] = []
var _first: Control
var _resolution_picker: OptionButton
var _layout_window_size := Vector2i.ZERO

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_page = _page("OPTIONS", back_label)
	for spec in [["Video", "video"], ["Audio", "audio"], ["Controls", "controls"], ["Gameplay", "gameplay"]]:
		var key: String = spec[1]
		var b := MenuStyle.item(String(spec[0]) + "   ›", func() -> void: open_page(key), 28)
		b.name = "Open_" + key
		root_page.add(b)
		if _first == null: _first = b
	var g := Control.new(); g.custom_minimum_size = Vector2(0, 18); root_page.add(g)
	var credits := MenuStyle.text(MenuStyle.CREDITS, MenuStyle.body_font(), 16, MenuStyle.MUTED)
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_page.add(credits)
	var g2 := Control.new(); g2.custom_minimum_size = Vector2(0, 8); root_page.add(g2)
	root_page.add(MenuStyle.item("Back", _back))
	_build_video(); _build_audio(); _build_controls(); _build_gameplay()
	visibility_changed.connect(func() -> void:
		if visible: _open_root())
	resized.connect(_layout)

func _ready() -> void:
	_layout()

func _layout() -> void:
	if not is_inside_tree(): return
	_layout_window_size = get_window().size
	var x := get_viewport_rect().size.x * 0.0625 if is_inside_tree() else 120.0
	for p: MenuPage in [root_page] + pages.values(): p.place(x)
	var window := get_window()
	if _resolution_picker != null:
		var height := float(window.size.y)
		for i in Settings.RENDER_RES.size():
			var resolution: String = Settings.RENDER_RES[i]
			var fraction := Settings.render_scale_for(height, resolution)
			_resolution_picker.set_item_text(i, "Native (%d p)" % int(height) if resolution == "native" else "%sp (%d%%)" % [resolution, int(round(fraction * 100.0))])

func _process(_delta: float) -> void:
	if get_window().size != _layout_window_size:
		_layout()

func _page(t: String, parent: String) -> MenuPage:
	var p := MenuPage.new(t, parent)
	p.back_requested.connect(_back)
	add_child(p)
	return p

func _sub(key: String, t: String) -> MenuPage:
	var p := _page(t, "OPTIONS")
	pages[key] = p
	return p

func _grid(p: MenuPage) -> GridContainer:
	var grid := GridContainer.new(); grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28); grid.add_theme_constant_override("v_separation", 20)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add(grid)
	return grid

func _foot(p: MenuPage, note := "") -> void:
	if note != "":
		var g := Control.new(); g.custom_minimum_size = Vector2(0, 8); p.add(g)
		var l := MenuStyle.text(note, MenuStyle.body_font(), 18, MenuStyle.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; p.add(l)
	var g2 := Control.new(); g2.custom_minimum_size = Vector2(0, 18); p.add(g2)
	p.add(MenuStyle.item("Back", _back))

# --- pages ------------------------------------------------------------------

func _build_video() -> void:
	var p := _sub("video", "VIDEO")
	var grid := _grid(p)
	grid.add_child(_label("Graphics"))
	var gfx := _pick()
	for preset: String in Settings.GRAPHICS: gfx.add_item(preset.capitalize())
	gfx.selected = Settings.GRAPHICS.find(Settings.graphics)
	var gnote := _note(Settings.graphics_note(Settings.graphics)); gnote.name = "GraphicsNote"
	gfx.item_selected.connect(func(i: int) -> void:
		Settings.graphics = Settings.GRAPHICS[i]
		gnote.text = Settings.graphics_note(Settings.graphics)
		Settings.apply_graphics(get_viewport()))   # SSAO and tree shadow casters follow on the next load
	grid.add_child(gfx)
	grid.add_child(Control.new()); grid.add_child(gnote)
	grid.add_child(_label("Anti-aliasing"))   # W19f
	var aab := _pick()
	for mode: String in Settings.AA: aab.add_item(String(Settings.AA_NAMES[mode]))
	aab.selected = maxi(Settings.AA.find(Settings.aa), 0)
	aab.tooltip_text = "SMAA (the preset default) is sharp and cheap. TAA / FSR 2 calm shimmering needles but soften and can smear in motion; FSR 2 (quality) renders at 67 % and is the fastest."
	aab.item_selected.connect(func(i: int) -> void:
		Settings.aa = Settings.AA[i]
		Settings.apply_graphics(get_viewport()))
	grid.add_child(aab)
	grid.add_child(_label("Render resolution"))   # W25 S14
	var rr := _pick()
	_resolution_picker = rr
	var wh := float(DisplayServer.window_get_size().y)   # (built before it is in the tree: no viewport yet)
	for r: String in Settings.RENDER_RES:
		var k := Settings.render_scale_for(wh, r)
		rr.add_item("%s  (%d %%)" % [Settings.RENDER_RES_NAMES[r], int(round(k * 100.0))] if r != "native" else "Native  (%d p)" % int(wh))
	rr.selected = maxi(Settings.RENDER_RES.find(Settings.render_res), 0)
	rr.tooltip_text = "Renders the 3D world at this resolution and upscales it to your screen with AMD FSR (the HUD and menus stay sharp). On a 4K screen 1920 x 1080 draws a quarter of the pixels: a large frame-rate gain for a slightly softer image."
	rr.item_selected.connect(func(i: int) -> void:
		Settings.render_res = Settings.RENDER_RES[i]
		Settings.apply_graphics(get_viewport()))
	grid.add_child(rr)
	grid.add_child(_label("Show FPS"))
	grid.add_child(_check("frame rate and frame time in the corner", Settings.show_fps, func(v: bool) -> void: Settings.show_fps = v))
	_foot(p, "Graphics changes to shadows and ambient occlusion apply on the next load.")

func _build_audio() -> void:
	var p := _sub("audio", "AUDIO")
	var grid := _grid(p)
	_slider(grid, "Master volume", 0.0, 1.0, Settings.master, func(v: float) -> void:
		Settings.master = v
		Settings.apply())
	_slider(grid, "Music volume", 0.0, 1.0, Settings.music, func(v: float) -> void:
		Settings.music = v
		Settings.apply())
	grid.add_child(_label("Menu theme"))
	var theme_btn := _pick()
	theme_btn.add_item("Brave and Cold")
	theme_btn.add_item("Custom file")
	var has_custom := MenuMusic.custom_path() != ""
	theme_btn.set_item_disabled(1, not has_custom)
	theme_btn.tooltip_text = "Custom: put menu_theme.mp3 / .ogg / .wav in %s" % ProjectSettings.globalize_path(MenuMusic.CUSTOM_DIR)
	theme_btn.selected = 1 if Settings.menu_theme == "custom" and has_custom else 0
	theme_btn.item_selected.connect(func(i: int) -> void:
		Settings.menu_theme = "custom" if i == 1 else "main"
		if MenuMusic.current != null: MenuMusic.current.switch_theme())
	grid.add_child(theme_btn)
	_foot(p)

func _build_controls() -> void:
	var p := _sub("controls", "CONTROLS")
	var grid := _grid(p)
	_slider(grid, "Mouse sensitivity", 0.0005, 0.006, Settings.sensitivity, func(v: float) -> void: Settings.sensitivity = v, "sensitivity")
	var g := Control.new(); g.custom_minimum_size = Vector2(0, 10); p.add(g)
	p.add(binds_grid())
	_foot(p)

func _build_gameplay() -> void:
	var p := _sub("gameplay", "GAMEPLAY")
	var grid := _grid(p)
	grid.add_child(_label("Track hints"))
	grid.add_child(_check("read prints and blood", Settings.track_hints, func(v: bool) -> void: Settings.track_hints = v))
	grid.add_child(_label("Awareness eye"))
	grid.add_child(_check("when the infected notice you", Settings.stealth_eye, func(v: bool) -> void: Settings.stealth_eye = v))
	grid.add_child(_label("Developer menu"))
	grid.add_child(_check("` key in game", Settings.dev_menu, func(v: bool) -> void: Settings.dev_menu = v))
	_foot(p)

## Key list, shared with the title screen's Controls page.
static func binds_grid() -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 20)
	for group: Array in [["ON FOOT", BINDS.slice(0, 6)], ["COMBAT & EQUIPMENT", BINDS.slice(6)], ["SNOWMOBILE", VEHICLE_BINDS]]:
		list.add_child(MenuStyle.text(group[0], MenuStyle.item_font(), 20, MenuStyle.OCHRE))
		var grid := GridContainer.new(); grid.columns = 2
		grid.add_theme_constant_override("h_separation", 28)
		grid.add_theme_constant_override("v_separation", 10)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(grid)
		for row: Array in group[1]:
			var key := MenuStyle.text(String(row[0]).to_upper(), MenuStyle.item_font(), 20, MenuStyle.BRIGHT)
			key.custom_minimum_size.x = 190
			grid.add_child(key)
			var action := MenuStyle.text(String(row[1]), MenuStyle.body_font(), 20, MenuStyle.TEXT)
			action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			grid.add_child(action)
	return list

# --- navigation -------------------------------------------------------------

func _open_root() -> void:
	_layout()
	root_page.back_arrow.text = ("‹  " + back_label).to_upper()
	for p: MenuPage in pages.values(): p.visible = false
	_stack = [root_page]
	root_page.visible = true
	root_page.scroll.scroll_vertical = 0
	(_first if _first != null else root_page.back_arrow).grab_focus.call_deferred()

## The page on top (tests / owners).
func current() -> MenuPage:
	return _stack[-1] if not _stack.is_empty() else null

func open_page(key: String) -> void:
	var p: MenuPage = pages.get(key)
	if p == null or not visible: return
	var top := current()
	p.opener = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if top != null: top.visible = false
	_stack.append(p)
	p.visible = true
	p.scroll.scroll_vertical = 0
	p.focus_first.call_deferred()

## One level up: a sub page back to OPTIONS, OPTIONS closes (saves).
func _back() -> void:
	Settings.save_all()
	if _stack.size() > 1:
		var p: MenuPage = _stack.pop_back()
		p.visible = false
		var top := current()
		top.visible = true
		if p.opener != null and is_instance_valid(p.opener) and p.opener.is_visible_in_tree(): p.opener.grab_focus()
		else: top.focus_first()
		return
	closed.emit()

func _unhandled_input(e: InputEvent) -> void:
	if visible and MenuPage.is_back(e):
		MenuStyle.sound(self, "back")
		_back(); get_viewport().set_input_as_handled()

# --- widgets ----------------------------------------------------------------

func _label(s: String) -> Label:
	var l := MenuStyle.text(s.to_upper(), MenuStyle.item_font(), 20, MenuStyle.TEXT)
	l.custom_minimum_size = Vector2(210, 0)
	return l

func _note(s: String) -> Label:
	var l := MenuStyle.text(s, MenuStyle.body_font(), 17, MenuStyle.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _pick() -> OptionButton:
	var b := OptionButton.new()
	b.add_theme_font_override("font", MenuStyle.body_font()); b.add_theme_font_size_override("font_size", 20)
	# OptionButton applies its effective canvas scale when it opens this window.
	var popup := b.get_popup()
	popup.add_theme_font_override("font", MenuStyle.body_font())
	popup.add_theme_font_size_override("font_size", 20)
	popup.add_theme_constant_override("v_separation", 12)
	b.add_theme_color_override("font_color", MenuStyle.TEXT); b.add_theme_color_override("font_hover_color", MenuStyle.BRIGHT)
	var flat := StyleBoxFlat.new(); flat.bg_color = Color(1, 1, 1, 0.06); flat.content_margin_left = 12; flat.content_margin_right = 12
	flat.content_margin_top = 4; flat.content_margin_bottom = 4
	var flat_h := flat.duplicate() as StyleBoxFlat; flat_h.bg_color = Color(1, 1, 1, 0.12); flat_h.border_color = MenuStyle.OCHRE; flat_h.border_width_left = 2
	for k in ["normal", "pressed"]: b.add_theme_stylebox_override(k, flat)
	for k in ["hover", "focus"]: b.add_theme_stylebox_override(k, flat_h)
	b.custom_minimum_size = Vector2(320, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	return b

func _check(text: String, on: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text; c.button_pressed = on
	c.add_theme_font_override("font", MenuStyle.body_font()); c.add_theme_font_size_override("font_size", 18)
	c.add_theme_color_override("font_color", MenuStyle.MUTED); c.add_theme_color_override("font_hover_color", MenuStyle.TEXT)
	c.add_theme_color_override("font_focus_color", MenuStyle.TEXT); c.add_theme_color_override("font_pressed_color", MenuStyle.TEXT)
	c.toggled.connect(cb)
	c.mouse_entered.connect(func() -> void: c.grab_focus())
	return c

func _slider(grid: GridContainer, t: String, lo: float, hi: float, v: float, on_change: Callable, units := "percent") -> HSlider:
	grid.add_child(_label(t))
	var row := HBoxContainer.new(); row.custom_minimum_size.x = 320
	row.add_theme_constant_override("separation", 12)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(row)
	var s := HSlider.new(); s.min_value = lo; s.max_value = hi
	s.step = 0.00001 if units == "sensitivity" else (hi - lo) / 100.0
	s.value = v
	s.custom_minimum_size = Vector2(220, 32); s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.scrollable = false   # the mouse wheel scrolls the page; it must not nudge a volume under the cursor
	MenuStyle.slider(s)
	s.value_changed.connect(on_change)
	row.add_child(s)
	var value := MenuStyle.text("", MenuStyle.body_font(), 18, MenuStyle.BRIGHT)
	value.custom_minimum_size.x = 64
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value)
	var show_value := func(amount: float) -> void:
		value.text = "%.2f×" % (amount / 0.002) if units == "sensitivity" else "%d%%" % int(round(amount * 100.0))
		s.tooltip_text = t + " · " + value.text
	show_value.call(s.value)
	s.value_changed.connect(show_value)
	return s
