class_name FieldMap
extends CanvasLayer
## Paused field survey. Snapshots input/UI ownership, including an already-open inventory.

var world: Node
var is_open := false
var canvas: FieldMapCanvas
var _root: Control
var _column: VBoxContainer
var _margin: MarginContainer
var _title: Label
var _hint: Label
var _status: Label
var _legend: Label
var _credit: Label
var _buttons: Array[Button] = []
var _clear: Button
var _previous_paused := false
var _previous_disable_3d := false
var _previous_mouse := Input.MOUSE_MODE_CAPTURED
var _previous_ui := false
var _previous_hide := false
var _hidden: Array[Node] = []
var _focus: Control
var _layout_size := Vector2.ZERO
var _destination := Vector2.INF

func setup(host: Node, state: Dictionary = {}) -> void:
	world = host
	restore(state)

func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var background := ColorRect.new()
	background.color = Color(0.035, 0.05, 0.055)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(background)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_margin)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 10)
	_margin.add_child(_column)
	_title = _label("VALLEY FIELD MAP", 32, MenuStyle.BRIGHT)
	_hint = _label("M / Esc  Close  ·  Drag / arrows  Pan  ·  Wheel / + −  Zoom  ·  Click  Set destination", 18)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 12)
	_column.add_child(toolbar)
	_button(toolbar, "−", func() -> void: canvas.zoom_at(0.8, canvas.size * 0.5))
	_button(toolbar, "+", func() -> void: canvas.zoom_at(1.25, canvas.size * 0.5))
	_button(toolbar, "Fit valley", func() -> void: canvas.fit_valley())
	_button(toolbar, "Find me", func() -> void: canvas.locate_player())
	_clear = _button(toolbar, "Clear pin", clear_destination)
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)
	_button(toolbar, "Close", close)
	canvas = FieldMapCanvas.new()
	canvas.texture = load("res://assets/ui/map/valley_survey.png") as Texture2D
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/field_map.json"))
	var b: Array = metadata.bounds
	canvas.bounds = Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3]))
	canvas.destination_changed.connect(set_destination)
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size.y = 180
	_column.add_child(canvas)
	_legend = _label("○ Printed place    ● Visited    ▲ Your position    ⊕ Destination    ━ Road    ┄ Trail", 18)
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status = _label("", 18, MenuStyle.BRIGHT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credit = _label("20 m contours · Geography does not indicate safe passage or current supplies.\n" + String(metadata.attribution), 14, MenuStyle.MUTED)
	_credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	get_viewport().size_changed.connect(_layout)
	_layout()

func _label(value: String, font_size: int, color := MenuStyle.TEXT) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", MenuStyle.body_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_column.add_child(label)
	return label

func _button(parent: Control, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.add_theme_font_override("font", MenuStyle.item_font())
	button.add_theme_color_override("font_color", MenuStyle.BRIGHT)
	button.pressed.connect(action)
	parent.add_child(button)
	_buttons.append(button)
	return button

func _layout() -> void:
	if canvas == null: return
	_layout_size = get_viewport().get_visible_rect().size
	var scale := clampf(minf(_layout_size.x / 1600.0, _layout_size.y / 900.0), 0.8, 2.4)
	var margin := 24 * scale
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		_margin.add_theme_constant_override(side, roundi(margin))
	_column.add_theme_constant_override("separation", roundi(9 * scale))
	canvas.ui_scale = scale
	for pair: Array in [[_title, 32], [_hint, 18], [_legend, 18], [_status, 18], [_credit, 14]]:
		(pair[0] as Label).add_theme_font_size_override("font_size", roundi(float(pair[1]) * scale))
	for button in _buttons:
		button.add_theme_font_size_override("font_size", roundi(20 * scale))
		button.custom_minimum_size = Vector2(42, 40) * scale
	canvas.queue_redraw()

func _process(_delta: float) -> void:
	if is_open and visible and get_viewport().get_visible_rect().size != _layout_size: _layout()

func can_open() -> bool:
	if world == null or not bool(world.get("built")) or world.get("player") == null: return false
	var player: Player = world.get("player")
	if player.dead or player.struggling or bool(world.get("_sl_on")) or get_tree().paused: return false
	var gear: GearScreen = world.get("gear")
	# Reading, workbench and scripted modals keep their own input ownership.
	if player.ui_open and (gear == null or not gear.is_open): return false
	var developer: CanvasLayer = world.get("dev")
	return developer == null or not developer.visible

func open() -> void:
	if is_open or not can_open(): return
	var player: Player = world.get("player")
	var hud: Hud = world.get("hud")
	_previous_paused = get_tree().paused
	_previous_disable_3d = get_viewport().disable_3d
	_previous_mouse = Input.mouse_mode
	_previous_ui = player.ui_open
	_previous_hide = hud.hide_ui
	_focus = get_viewport().gui_get_focus_owner()
	_hidden.clear()
	for key in ["hud", "viewmodel", "gear"]:
		var node: Node = world.get(key)
		if node != null and bool(node.get("visible")):
			node.set("visible", false); _hidden.append(node)
	player.ui_open = true
	hud.hide_ui = true
	world.set("_lmb_held", false)
	if player.riding != null:
		var sled := player.riding as Snowmobile
		if sled != null:
			sled.suspend_controls()
	_refresh()
	is_open = true; visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	get_viewport().disable_3d = true
	_layout()
	canvas.grab_focus.call_deferred()

func close() -> void:
	if not is_open: return
	is_open = false; visible = false
	canvas._dragging = false
	if is_instance_valid(world):
		var player: Player = world.get("player")
		var hud: Hud = world.get("hud")
		if is_instance_valid(player): player.ui_open = _previous_ui
		if is_instance_valid(hud): hud.hide_ui = _previous_hide
	for node in _hidden:
		if is_instance_valid(node): node.set("visible", true)
	_hidden.clear()
	get_tree().paused = _previous_paused
	get_viewport().disable_3d = _previous_disable_3d
	Input.mouse_mode = _previous_mouse
	if is_instance_valid(_focus) and _focus.is_visible_in_tree(): _focus.grab_focus.call_deferred()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo: return
	# Hidden under an OS quit prompt: let that modal keep every key.
	if is_open and not visible: return
	if event.keycode == KEY_M:
		if is_open: close()
		elif can_open(): open()
		else: return
		get_viewport().set_input_as_handled()
	elif is_open and event.keycode == KEY_ESCAPE:
		close(); get_viewport().set_input_as_handled()
	elif is_open and event.keycode == KEY_TAB:
		# Return to a suspended inventory, or switch directly into it.
		close()
		var gear: GearScreen = world.get("gear")
		if gear != null and not gear.is_open:
			gear.setup(world, world.get("inv"), world.get("player"), world.get("needs"), world.get("body"), world.get("clock"), world.get("hud"))
			gear.open()
		get_viewport().set_input_as_handled()

func _refresh() -> void:
	var player: Player = world.get("player")
	canvas.player_position = Vector2(player.position.x, player.position.z)
	canvas.player_yaw = player.yaw
	canvas.places.clear()
	var visited: Dictionary = world.get("discovered")
	for place: Dictionary in world.call("_world_landmarks"):
		var copy := place.duplicate()
		copy["visited"] = visited.has(String(place.id))
		canvas.places.append(copy)
	canvas.road.clear(); canvas.trail.clear()
	var road: RoadNet = world.get("road")
	if road != null:
		for i in range(0, road.points.size(), 4): canvas.road.append(road.points[i])
		if not road.points.is_empty(): canvas.road.append(road.points[-1])
	var lookout: FireLookout = world.get("fire_lookout")
	if lookout != null:
		var path: Array = lookout.site.get("path", {}).get("points_world_xyz", [])
		for i in range(0, path.size(), 8):
			var point: Array = path[i]
			canvas.trail.append(Vector2(float(point[0]), float(point[2])))
	canvas.destination = _destination
	_update_status()
	canvas.queue_redraw()

func set_destination(point: Vector2) -> void:
	if not point.is_finite() or not canvas.bounds.has_point(point): return
	_destination = point
	canvas.destination = point
	_update_status(); canvas.queue_redraw()

func clear_destination() -> void:
	_destination = Vector2.INF
	canvas.destination = _destination
	_update_status(); canvas.queue_redraw()

func _update_status() -> void:
	_clear.disabled = not _destination.is_finite()
	_status.text = "Play paused · Click the map to mark a destination."
	if _destination.is_finite():
		_status.text = "Destination: %d m in a straight line · No route or safe crossing implied · Play paused" % roundi(canvas.player_position.distance_to(_destination))

func to_dict() -> Dictionary:
	return {"destination": [_destination.x, _destination.y]} if _destination.is_finite() else {}

func restore(state: Dictionary) -> void:
	_destination = Vector2.INF
	var value: Variant = state.get("destination", [])
	if value is Array and value.size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int):
		var point := Vector2(float(value[0]), float(value[1]))
		if point.is_finite() and Rect2(-1024, -1024, 2048, 2048).has_point(point): _destination = point

func _exit_tree() -> void:
	if is_open: close()
