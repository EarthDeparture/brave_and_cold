class_name PauseMenu
extends CanvasLayer
## Esc menu in the title screen's style (MenuStyle): the paused game stays visible,
## darkened toward a left column of plain text items. Pauses the tree; this node keeps
## processing.

signal resumed
signal save_requested

const QuitPrompt := preload("res://ui/quit_confirmation.gd")

var _save_btn: Button
var _opt_btn: Button   # focus returns here from Options
var _box: VBoxContainer
var _options: OptionsPanel
var _dim: ColorRect
var _hidden: Array = []   # HUD / hands hidden while paused, restored on resume
var _resume_btn: Button
var _layout_window_size := Vector2i.ZERO
var _quit_confirm: QuitPrompt
var _quit_btn: Button
var _quit_opened_pause := false
var _quit_return_focus: Control
var _quit_options_key := ""
var _quit_options_scroll := 0
var _quit_from_options := false
var _previous_auto_accept_quit := true
var _previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _previous_paused := false


func _init() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ float a = mix(0.82, 0.45, smoothstep(0.0, 0.7, SCREEN_UV.x)); COLOR = vec4(0.012, 0.016, 0.026, a); }"
	var m := ShaderMaterial.new(); m.shader = sh; _dim.material = m
	add_child(_dim)
	_box = _column(VBoxContainer.new())
	_box.add_theme_constant_override("separation", 6)
	_box.add_child(MenuStyle.heading("PAUSED", 48))
	if Difficulty.hardcore():   # W24: the run's mode, under the heading
		var dl := Label.new(); dl.text = Difficulty.title().to_upper() + "   ·   death is final"
		dl.add_theme_font_size_override("font_size", 16); dl.add_theme_color_override("font_color", Color(0.78, 0.36, 0.28))
		_box.add_child(dl)
	_box.add_child(MenuStyle.rule(260))
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 30); _box.add_child(gap)
	for spec in [["Resume", resume], ["Save Game", func() -> void: save_requested.emit()], ["Options", _show_options], ["Main Menu", _to_menu], ["Quit Game", _quit]]:
		var b := MenuStyle.item(spec[0], spec[1], 24)
		if spec[0] == "Resume":
			_resume_btn = b
		if spec[0] == "Save Game":
			_save_btn = b
		if spec[0] == "Options":
			_opt_btn = b
		if spec[0] == "Quit Game":
			_quit_btn = b
		_box.add_child(b)
	_options = OptionsPanel.new()   # full-rect, pages in the same left column
	_options.back_label = "PAUSED"
	_options.visible = false
	add_child(_options)
	_options.closed.connect(func() -> void:
		_options.visible = false
		_box.visible = true
		_opt_btn.grab_focus())
	_quit_confirm = QuitPrompt.new("PAUSED", true)
	_quit_confirm.cancelled.connect(_cancel_quit)
	_quit_confirm.confirmed.connect(_quit_now)
	add_child(_quit_confirm)

func _ready() -> void:
	_previous_auto_accept_quit = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_quit)
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	_layout_window_size = get_window().size
	MenuStyle.place_column(_box)
	_quit_confirm.place()

func _process(_delta: float) -> void:
	if visible and get_window().size != _layout_window_size:
		_layout()


func _column(c: Control) -> Control:
	c.anchor_left = 0.0; c.anchor_top = 0.16; c.anchor_right = 0.0; c.anchor_bottom = 0.16
	c.offset_left = 72.0   # W19l: same column as the title screen and the Options pages (6.25 % of the 1152 canvas)
	c.grow_horizontal = Control.GROW_DIRECTION_END; c.grow_vertical = Control.GROW_DIRECTION_END
	add_child(c)
	return c


func _unhandled_input(e: InputEvent) -> void:
	if visible and not _options.visible and (MenuPage.is_back(e) or e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE):
		if _quit_confirm.visible: _cancel_quit()
		else: resume()
		get_viewport().set_input_as_handled()


func open() -> void:
	_previous_mouse_mode = Input.mouse_mode
	_previous_paused = get_tree().paused
	visible = true
	_layout()
	MenuStyle.quiet_until_ms = Time.get_ticks_msec() + 150  # opening focus grab is not a hover
	if _save_btn != null:
		_save_btn.disabled = not SaveGame.admin_checkpoint.is_empty()
		_save_btn.text = "SAVE DISABLED • TEST SESSION" if _save_btn.disabled else "SAVE GAME"
	_box.visible = true
	_options.visible = false
	_quit_confirm.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hide_play_ui()
	_resume_btn.grab_focus.call_deferred()


func save_status(ok: bool) -> void:
	_save_btn.text = "SAVED" if ok else "CANNOT SAVE NOW"


func resume() -> void:
	_quit_confirm.visible = false
	visible = false
	get_tree().paused = _previous_paused
	Input.mouse_mode = _previous_mouse_mode
	_restore_play_ui()
	resumed.emit()


## The paused frame stays (TLD), but HUD text, status icons and the held tool go.
func _hide_play_ui() -> void:
	_hidden.clear()
	var w := get_parent()
	if w == null: return
	for key in ["hud", "viewmodel", "gear", "reading", "gunsmith", "dev", "field_map"]:
		var n: Object = w.get(key)
		if n != null and bool(n.get("visible")):
			n.set("visible", false); _hidden.append(n)

func _restore_play_ui() -> void:
	for n: Object in _hidden:
		if is_instance_valid(n): n.set("visible", true)
	_hidden.clear()


func _show_options() -> void:
	_box.visible = false
	_options.visible = true


func _to_menu() -> void:
	_restore_play_ui()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")


func _quit() -> void:
	if _quit_confirm.visible: return
	_quit_opened_pause = not visible
	_quit_return_focus = get_viewport().gui_get_focus_owner()
	if _quit_opened_pause: open()
	_quit_from_options = _options.visible
	_quit_options_key = ""
	if _quit_from_options:
		var current := _options.current()
		_quit_options_key = str(_options.pages.find_key(current)) if current != _options.root_page else ""
		_quit_options_scroll = current.scroll.scroll_vertical
	_box.visible = false
	_options.visible = false
	_quit_confirm.show_prompt()

func _cancel_quit() -> void:
	_quit_confirm.visible = false
	if _quit_opened_pause:
		resume()
		if is_instance_valid(_quit_return_focus) and _quit_return_focus.is_visible_in_tree():
			_quit_return_focus.grab_focus.call_deferred()
		return
	if _quit_from_options:
		_options.visible = true
		if _quit_options_key != "": _options.open_page(_quit_options_key)
		_options.current().scroll.scroll_vertical = _quit_options_scroll
	else:
		_box.visible = true
	if is_instance_valid(_quit_return_focus) and _quit_return_focus.is_visible_in_tree():
		_quit_return_focus.grab_focus.call_deferred()
	else:
		_quit_btn.grab_focus.call_deferred()

func _quit_now() -> void:
	Settings.save_all()
	get_tree().quit()

func _exit_tree() -> void:
	get_tree().auto_accept_quit = _previous_auto_accept_quit
