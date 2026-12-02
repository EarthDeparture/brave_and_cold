class_name GearScreen
extends CanvasLayer
## Gear and Crafting share one live view of the player's carried items, condition and surroundings.

const VW := 1600.0
const VH := 900.0
const LOADOUT_R := Rect2(26, 96, 370, 758)
const PACK_R := Rect2(410, 96, 666, 548)
const TRANSFER_R := Rect2(1090, 96, 484, 548)
const INSPECT_R := Rect2(410, 658, 1164, 196)
const CRAFT_LIST_R := Rect2(410, 160, 550, 694)
const CRAFT_DETAIL_R := Rect2(974, 160, 600, 694)
const CELL := 98.0
const GAP := 8.0
const COLS := 6
const PACK_O := Vector2(428, 199)
const GROUND_N := 5
const NEAR_R := 2.6
const DOUBLE_S := 0.35
const CRAFT_PER_PAGE := 10
const PARTS_PER_PAGE := 7
const TEXT := Color(0.95, 0.93, 0.89)
const MUTED := Color(0.67, 0.72, 0.73)
const LINE := Color(0.27, 0.32, 0.34)
const SURFACE := Color(0.065, 0.084, 0.096, 0.96)
const TILE := Color(0.085, 0.106, 0.118)
const AMBER := Color(0.98, 0.71, 0.33)
const INK := Color(0.10, 0.085, 0.062)
const WARN := Color(1.0, 0.59, 0.36)
const SLOT_LABELS := {"mount": "Mount", "optic": "Sight", "light": "Light", "muzzle": "Muzzle"}

var world: Node
var inv: Inventory
var player: Player
var needs: Needs
var body: BodyTemperature
var clock: GameClock
var hud: Hud

var is_open := false

var _c: Control
var _hits: Array = []
var _mouse := Vector2.ZERO          # virtual coords
var _sel: Dictionary = {}           # {id, from, slot?, node?}
var _press: Dictionary = {}
var _drag: Dictionary = {}
var _dragging := false
var _menu: Dictionary = {}          # {pos, entries}
var _last_click_t := -10.0
var _last_click_key := ""
var _prev_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _time := 0.0
var _craft_mode := false
var _tasks_mode := false   # W25 S17: the TASKS tab
var _task_scroll := 0
var _craft_page := 0
var _firearms := false
var _recipe_id := ""
var _firearm_id := ""
var _firearm_copy := 0
var _part_slot := "muzzle"
var _part_page := 0
var _notice := ""
var _notice_until := 0.0
var _pscroll := 0
var _edge_scroll := 0.0
var _pack_bar_dragging := false
var _gscroll := 0                   # first visible cell of the nearby / chest row
var _tab := "ground"                 # ground | chest
var _chest: StorageChest = null     # chest within reach, if any


func setup(w: Node, i: Inventory, p: Player, n: Needs, b: BodyTemperature, c: GameClock, h: Hud) -> void:
	world = w
	inv = i
	player = p
	needs = n
	body = b
	clock = c
	hud = h
	layer = 20
	visible = false
	if _c != null:
		return
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_STOP
	_c.draw.connect(_draw_all)
	_c.gui_input.connect(_on_gui)
	add_child(_c)
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_c.resized.connect(_c.queue_redraw)


# ------------------------------------------------------------ open / close

func open() -> void:
	if is_open or player.dead or player.struggling:
		return
	is_open = true
	visible = true
	hud.hide_ui = true
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.ui_open = true
	_sel = {}
	_menu = {}
	_press = {}
	_last_click_key = ""
	_notice_until = 0.0
	_drag = {}
	_dragging = false
	_gscroll = 0
	_craft_mode = false
	_tasks_mode = false
	_tab = "ground"
	_chest = _find_chest()
	_mouse = _to_v(_c.get_local_mouse_position())
	_c.queue_redraw()


func open_chest(c: StorageChest) -> void:
	open()
	if is_open and is_instance_valid(c):
		_chest = c
		_tab = "chest"
		_craft_mode = false
		_gscroll = 0
		_sel = {}


func open_firearms(id := "", copy_index := 0, slot := "muzzle") -> void:
	open()
	if not is_open:
		return
	_craft_mode = true
	_firearms = true
	_firearm_id = id
	_firearm_copy = copy_index
	_part_slot = slot
	_part_page = 0
	_sel = {}
	_menu = {}
	_c.queue_redraw()


func show_notice(message: String) -> void:
	_notice = message
	_notice_until = _time + 4.0


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	hud.hide_ui = false
	player.ui_open = false
	_menu = {}
	_dragging = false
	Input.mouse_mode = _prev_mouse_mode


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo or get_tree().paused:
		return
	var admin: CanvasLayer = world.get("dev") if world != null else null
	if admin != null and admin.visible:
		return
	if e.keycode == KEY_TAB:
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and e.keycode == KEY_ESCAPE:
		if not _menu.is_empty():
			_menu = {}
		else:
			close()
		get_viewport().set_input_as_handled()
	elif is_open:
		get_viewport().set_input_as_handled()   # no gameplay keys while the screen is up


func _process(delta: float) -> void:
	if not is_open:
		return
	_time += delta
	if _dragging and PACK_R.has_point(_mouse):
		_edge_scroll += delta
		if _edge_scroll > .2:
			_edge_scroll = 0
			var step := -1 if _mouse.y < 220 else (1 if _mouse.y > 590 else 0)
			_pscroll = clampi(_pscroll + step, 0, maxi(0, ceili(inv.capacity() / float(COLS)) - 4))
	if player.dead or player.struggling:
		close()
		return
	if not is_instance_valid(_chest) or not _chest_in_reach(_chest):
		var previous_chest := _chest
		_chest = _find_chest()
		if previous_chest != _chest or (_tab == "chest" and not is_instance_valid(previous_chest)):
			if _sel.get("from") == "chest": _sel = {}
			if _drag.get("from") == "chest" or _press.get("from") == "chest":
				_dragging = false
				_drag = {}
				_press = {}
			_menu = {}
			_gscroll = 0
	if _chest == null:
		_tab = "ground"
	_validate_sel()
	_c.queue_redraw()


# ------------------------------------------------------------ helpers

func _scale() -> float:
	var sz := _c.size
	return maxf(0.01, minf(sz.x / VW, sz.y / VH))


func _origin() -> Vector2:
	return (_c.size - Vector2(VW, VH) * _scale()) * 0.5


func _to_v(p: Vector2) -> Vector2:
	return (p - _origin()) / _scale()


func _nearby() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("pickups"):
		var p := n as ItemPickup
		if p == null or p.is_queued_for_deletion():
			continue
		var d := p.global_position.distance_to(player.position)
		if d <= NEAR_R:
			out.append({"d": d, "node": p})
	out.append_array(CorpseLoot.nearby(world))
	out.sort_custom(func(a, b) -> bool: return a["d"] < b["d"])
	return out   # every item in reach; the row scrolls


## Listed chests: within NEAR_R in 3D (a chest on the floor above / below is not yours). An unlisted store opened on
## purpose (the root cellar under the boards) sits deeper than that from the eye: within NEAR_R across, 4 m down.
func _chest_in_reach(c: StorageChest) -> bool:
	if c.listed: return c.global_position.distance_to(player.position) <= NEAR_R
	var d := c.global_position - player.position
	return Vector2(d.x, d.z).length() <= NEAR_R and absf(d.y) <= 4.0


func _find_chest() -> StorageChest:
	var best: StorageChest = null
	var bd := NEAR_R
	for n in get_tree().get_nodes_in_group("chests"):
		var c := n as StorageChest
		if c == null or c.is_queued_for_deletion():
			continue
		var d := c.global_position.distance_to(player.position)
		if d <= bd:
			bd = d
			best = c
	return best


func _put(id: String, n: int) -> void:
	if _tab == "chest" and is_instance_valid(_chest):
		world.chest_put(_chest, id, n)
	else:
		world.drop_item(id, n)


func _pack_rect(i: int) -> Rect2:
	return Rect2(PACK_O + Vector2((i % COLS) * (CELL + GAP), (i / COLS - _pscroll) * (CELL + GAP)), Vector2(CELL, CELL))


func _ground_rect(i: int) -> Rect2:
	return Rect2(1108, 228 + i * 60, 448, 54)


func _slot_rect(slot: String) -> Rect2:
	if slot == "back": return Rect2(44, 350, 334, 34)
	var ci := Inventory.EXTRA_SLOTS.find(slot)
	if ci >= 0:
		return Rect2(44 + (ci % 3) * 112, 392 + (ci / 3) * 75, 106, 69)
	var i := {"primary": 0, "sidearm": 1, "tool": 2}[slot] as int
	return Rect2(44, 151 + i * 64, 334, 58)


func _slot_item(slot: String) -> String:
	match slot:
		"primary":
			return inv.long_gun_id()
		"sidearm":
			return inv.sidearm_id()
		"tool":
			return "axe" if inv.count("axe") > 0 else ""
	return String(inv.extra.get(slot, ""))


func _in_hand(slot: String) -> bool:
	if slot == "primary" or slot == "sidearm":
		var sid := _slot_item(slot)
		return world.rifle_up and sid != "" and inv.firearm_id() == sid
	if slot == "tool":
		return (not world.rifle_up or inv.firearm_id() == "") and inv.count("axe") > 0
	return false


## W18: drag between hand slots = take that one into your hands (long gun, sidearm or hatchet).
func _hold(slot: String) -> void:
	if slot == "tool":
		world.gear_hands(false)
		return
	var id := _slot_item(slot)
	if id == "":
		return
	inv.active_rifle = id
	world.gear_hands(true)


func _validate_sel() -> void:
	if _sel.is_empty():
		return
	var id: String = _sel["id"]
	var from: String = _sel["from"]
	var ok := false
	match from:
		"pack":
			var stacks := inv.stacks()
			var idx: int = _sel.get("idx", -1)
			if idx < 0 or idx >= stacks.size() or stacks[idx].id != id:
				idx = stacks.find_custom(func(stack: Dictionary) -> bool: return stack.id == id)
			ok = idx >= 0
			if ok:
				_sel.idx = idx
				_sel.n = stacks[idx].n
		"equip":
			ok = _slot_item(_sel["slot"]) == id
		"ground":
			var pickup := _sel.get("node") as ItemPickup
			ok = is_instance_valid(pickup) and not pickup.is_queued_for_deletion() and pickup.global_position.distance_to(player.position) <= NEAR_R
			if ok: _sel.n = pickup.n
		"chest":
			ok = is_instance_valid(_chest) and _chest.count(id) > 0
			if ok: _sel.n = _chest.count(id)
	if not ok:
		_sel = {}


func _is_sel(id: String, from: String, slot: String = "", node: Node = null, index := -1) -> bool:
	if _sel.is_empty() or _sel["id"] != id or _sel["from"] != from:
		return false
	if from == "equip":
		return _sel["slot"] == slot
	if from == "ground":
		return _sel.get("node") == node
	if from == "pack":
		return _sel.get("idx", -1) == index
	return true


# ------------------------------------------------------------ actions

func _entries(id: String, from: String, n: int, node: Node = null) -> Array:
	var out: Array = []
	var kind := Inventory.kind_of(id)
	if from == "ground":
		if node is CorpseLootItem and id == "military_backpack":
			out.append({"label":"Equip from body","act":func() -> void: (node as CorpseLootItem).take_from_corpse(world,true)})
		out.append({"label": "Take", "act": func() -> void: _take(node)})
		return out
	if from == "chest":
		out.append({"label": "Take all (%d)" % n if n > 1 else "Take", "act": func() -> void: world.chest_take(_chest, id, n)})
		if n > 1:
			out.append({"label": "Take one", "act": func() -> void: world.chest_take(_chest, id, 1)})
		return out
	match kind:
		"drink":
			out.append({"label":"Drink 0.5 L","act":func()->void:world.gear_use(id)})
		"med":
			var label: String={"bandage":"Apply bandage","antiseptic":"Clean wound","antibiotics":"Take antibiotics","fever_tablets":"Control fever","outbreak_treatment":"Treat outbreak exposure"}.get(id,"Use medicine")
			out.append({"label":label,"act":func()->void:world.gear_use(id)})
		"food":
			if not Inventory.ITEMS[id].get("raw",false):
				out.append({"label": "Eat", "act": func() -> void: world.gear_use(id)})
		"clothing":
			var worn: bool = inv.is_worn(id)
			out.append({"label": "Take off" if worn else "Wear", "act": func() -> void: world.gear_use(id)})
		"tool":
			if id == "flare":
				out.append({"label": "Light flare", "act": func() -> void: world.gear_use(id)})
			elif id == "axe":
				out.append({"label": "Hold hatchet", "act": func() -> void: world.gear_hands(false)})
		"weapon":
			var up: bool = world.rifle_up and inv.firearm_id() == id
			out.append({"label": "Lower weapon" if up else "Raise weapon", "act": func() -> void:
				if inv.firearm_id() != id: world.gear_use(id)
				world.gear_hands(not up)})
			if RifleDB.is_v3(id):
				out.append({"label": "Fit attachments", "act": open_firearms.bind(id)})
		"attachment":
			out.append({"label": "Fit to a firearm", "act": open_firearms.bind(inv.firearm_id(), 0, String(RifleDB.attachment(id).kind))})
	if FieldMaintenance.repairable(id) and inv.condition(id)<.98:
		out.append({"label":"Maintain at lookout desk","act":func()->void:world.gear_maintain(id)})
	if inv.count(id) - (1 if from == "pack" and inv.is_worn(id) else 0) >= 1 or from == "equip":
		out.append({"label": "Drop one" if n > 1 else "Drop", "act": func() -> void: world.drop_item(id, 1)})
		if n > 1:
			out.append({"label": "Drop all (%d)" % n, "act": func() -> void: world.drop_item(id, n)})
		if is_instance_valid(_chest):
			out.append({"label": "Store one" if n > 1 else "Store in chest", "act": func() -> void: world.chest_put(_chest, id, 1)})
			if n > 1:
				out.append({"label": "Store all (%d)" % n, "act": func() -> void: world.chest_put(_chest, id, n)})
	return out


func _take(node: Node) -> void:
	if is_instance_valid(node):
		world.take_pickup(node)


func _primary(id: String, from: String, n: int, node: Node) -> void:
	var e := _entries(id, from, n, node)
	if not e.is_empty():
		(e[0]["act"] as Callable).call()


func _tk(h: Dictionary) -> String:
	if h.is_empty():
		return "blank"
	return String(h["k"])


func _drop_on(target: Dictionary) -> void:
	# resolve a drag release
	var id: String = _drag["id"]
	var from: String = _drag["from"]
	var n: int = _drag.get("n", 1)
	var tk := _tk(target)
	var chest_row := _tab == "chest" and is_instance_valid(_chest)
	var to_ground := tk == "dropzone" or tk == "ground" or (chest_row and tk == "chest")
	match from:
		"chest":
			if tk == "pack" and is_instance_valid(_chest):
				world.chest_take(_chest, id, n)
		"pack":
			if tk == "equip" and Inventory.kind_of(id) == "clothing" and target["slot"] == Inventory.slot_of(id) and not inv.is_worn(id):
				world.gear_use(id)
			elif to_ground:
				_put(id, n)
		"equip":
			var slot: String = _drag["slot"]
			if Inventory.EXTRA_SLOTS.has(slot):
				if tk == "pack":
					world.gear_use(id)   # take off
				elif to_ground:
					_put(id, 1)
			else:
				if tk == "equip" and target["slot"] != slot:
					_hold(String(target["slot"]))
				elif to_ground:
					_put(id, 1)
		"ground":
			if tk == "equip" and id == "military_backpack" and _drag.get("node") is CorpseLootItem:
				(_drag.node as CorpseLootItem).take_from_corpse(world,true);return
			if tk == "pack" or (tk == "equip" and Inventory.kind_of(id) == "clothing" and target["slot"] == Inventory.slot_of(id)):
				_take(_drag["node"])
				if tk == "equip" and Inventory.kind_of(id) == "clothing":
					world.gear_use(id)


# ------------------------------------------------------------ input

func _hit_at(v: Vector2) -> Dictionary:
	for i in range(_hits.size() - 1, -1, -1):
		if (_hits[i]["r"] as Rect2).has_point(v):
			return _hits[i]
	return {}


func _on_gui(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_mouse = _to_v(e.position)
		if _pack_bar_dragging:
			_pscroll = clampi(roundi((_mouse.y - 199) / 416 * ceili(inv.capacity() / float(COLS))) - 2, 0, maxi(0,ceili(inv.capacity() / float(COLS)) - 4))
			_c.queue_redraw(); return
		if not _press.is_empty() and not _dragging and (_mouse - _press["v"]).length() > 8.0:
			_dragging = true
			_drag = _press
			_menu = {}
		return
	if not (e is InputEventMouseButton):
		return
	_mouse = _to_v(e.position)
	if e.button_index == MOUSE_BUTTON_LEFT:
		if not e.pressed and _pack_bar_dragging: _pack_bar_dragging = false; return
		if e.pressed and not _craft_mode and not _tasks_mode and inv.capacity() > 24 and Rect2(1059,199,12,416).has_point(_mouse):
			_pack_bar_dragging = true; _press = {}; _menu = {}
			_pscroll = clampi(roundi((_mouse.y - 199) / 416 * ceili(inv.capacity() / float(COLS))) - 2,0,ceili(inv.capacity() / float(COLS)) - 4)
			_c.queue_redraw(); return
	if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := 1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if _tasks_mode:
			_task_scroll = maxi(0, _task_scroll + step)
		elif _craft_mode:
			if _firearms and CRAFT_DETAIL_R.has_point(_mouse): _part_page += step
			elif not _firearms and CRAFT_LIST_R.has_point(_mouse): _craft_page += step
		elif PACK_R.has_point(_mouse):
			_pscroll = clampi(_pscroll + step, 0, maxi(0, ceili(inv.capacity() / float(COLS)) - 4))
		elif TRANSFER_R.has_point(_mouse):
			_gscroll += step
		return
	var h := _hit_at(_mouse)
	if e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		if not _menu.is_empty():
			if h.get("k", "") == "menu":
				(h["act"] as Callable).call()
			_menu = {}
			return
		var k: String = h.get("k", "")
		if k == "btn":
			(h["act"] as Callable).call()
		elif k in ["pack", "equip", "ground", "chest"] and h.get("id", "") != "":
			_sel = _selection(h)
			_press = _sel.duplicate()
			_press.v = _mouse
			var key := "%s/%s/%d" % [k, h["id"], h.get("idx", 0)]
			var now := Time.get_ticks_msec() / 1000.0
			if key == _last_click_key and now - _last_click_t < DOUBLE_S:
				_primary(h["id"], k, h.get("n", 1), h.get("node"))
				_press = {}
				_last_click_key = ""
			else:
				_last_click_key = key
				_last_click_t = now
		else:
			_sel = {}
	elif e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		if _dragging:
			_drop_on(h)
		_dragging = false
		_press = {}
		_drag = {}
	elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		var k2: String = h.get("k", "")
		if k2 in ["pack", "equip", "ground", "chest"] and h.get("id", "") != "":
			_sel = _selection(h)
			_menu = {"pos": _mouse, "entries": _entries(h["id"], k2, h.get("n", 1), h.get("node"))}
		else:
			_menu = {}


func _selection(hit: Dictionary) -> Dictionary:
	return {"id": hit.id, "from": hit.k, "slot": hit.get("slot", ""), "node": hit.get("node"),
		"idx": hit.get("idx", -1), "n": hit.get("n", 1)}


# ------------------------------------------------------------ drawing

## Permanent wristwatch: uses the same world clock as every broadcast.
func watch_text() -> String:
	return "WRISTWATCH • "+clock.time_string()
func _label(value: String, pos: Vector2, size: int, color := TEXT, max_width := -1.0) -> void:
	if max_width > 0.0 and DZ.text_w(value, size) > max_width:
		var short := value
		while short.length() > 1 and DZ.text_w(short + "…", size) > max_width:
			short = short.left(-1)
		value = short + "…"
	_c.draw_string(DZ.font(), pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _right(value: String, x: float, y: float, size: int, color := TEXT) -> void:
	_label(value, Vector2(x - DZ.text_w(value, size), y), size, color)


func _paragraph(value: String, pos: Vector2, width: float, size: int, lines: int, color := MUTED) -> void:
	_c.draw_multiline_string(DZ.font(), pos, value, HORIZONTAL_ALIGNMENT_LEFT, width, size, lines, color)


func _panel(rect: Rect2, fill := SURFACE, edge := LINE) -> void:
	DZ.panel(_c, rect, fill, edge)


func _line(x1: float, y: float, x2: float) -> void:
	_c.draw_line(Vector2(x1, y), Vector2(x2, y), LINE, 1.0)


func _button(rect: Rect2, caption: String, callback: Callable, marked := false, enabled := true) -> void:
	var hot := enabled and rect.has_point(_mouse) and not _dragging and _menu.is_empty()
	_panel(rect, AMBER if marked and enabled else TILE.lightened(0.08) if hot else TILE, AMBER if hot else LINE)
	var size := 20
	while size > 14 and DZ.text_w(caption, size) > rect.size.x - 14: size -= 1
	_label(caption, Vector2(rect.get_center().x - minf(DZ.text_w(caption, size), rect.size.x - 12) * 0.5,
		rect.get_center().y + size * 0.34), size, INK if marked and enabled else TEXT if enabled else MUTED, rect.size.x - 12)
	if enabled: _hits.append({"k": "btn", "r": rect, "act": callback})


func _icon(id: String, rect: Rect2) -> void:
	DZ.gear_icon(_c, id, rect)


func _set_tasks() -> void:
	_set_crafting(false)
	_tasks_mode = true
	_task_scroll = 0

func _set_crafting(enabled: bool) -> void:
	_tasks_mode = false
	_craft_mode = enabled
	_sel = {}
	_menu = {}
	_press = {}
	_drag = {}
	_dragging = false


func _draw_all() -> void:
	if inv == null:
		return
	_hits.clear()
	_c.draw_rect(Rect2(Vector2.ZERO, _c.size), Color(0.02, 0.035, 0.055, 0.65))
	_c.draw_set_transform(_origin(), 0.0, Vector2.ONE * _scale())
	_draw_header()
	_panel(LOADOUT_R)
	_draw_equipment()
	_draw_condition()
	if _tasks_mode:
		_draw_tasks()
	elif _craft_mode:
		_panel(CRAFT_LIST_R)
		_panel(CRAFT_DETAIL_R)
		_button(Rect2(410, 96, 162, 47), "Recipes", func() -> void: _firearms = false, not _firearms)
		_button(Rect2(582, 96, 162, 47), "Firearms", func() -> void: _firearms = true, _firearms)
		if _firearms: _draw_firearms()
		else: _draw_craft()
	else:
		_draw_pack()
		_draw_ground()
		_draw_info()
	if _time < _notice_until:
		_label(_notice, Vector2(32, 882), 19, AMBER, 920)
	elif _tasks_mode:
		_label("Ticks itself off as you work  ·  Mouse wheel to scroll  ·  Full text: the work order on the lookout desk", Vector2(32, 882), 19, MUTED)
	elif not _craft_mode:
		_label("Double-click to use  ·  Right-click for options  ·  Drag to transfer", Vector2(32, 882), 19, MUTED)
	_right("Tab / Esc  Close", 1574, 882, 20)
	if _dragging:
		_draw_drag()
	elif not _menu.is_empty():
		_draw_menu()
	else:
		_draw_tooltip()
	_c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_header() -> void:
	_panel(Rect2(26, 20, 1548, 62))
	_button(Rect2(38, 28, 136, 46), "GEAR", _set_crafting.bind(false), not _craft_mode and not _tasks_mode)
	_button(Rect2(182, 28, 156, 46), "CRAFTING", _set_crafting.bind(true), _craft_mode and not _tasks_mode)
	var open_n := tasks_open()
	_button(Rect2(346, 28, 156, 46), "TASKS" + ("  %d" % open_n if open_n > 0 else ""), _set_tasks, _tasks_mode)
	_right(watch_text(), 1556, 47, 21)
	if world.opening != null:
		var state: LookoutAssignment = world.opening.state
		_right(state.walkie_status(), 1556, 70, 17, MUTED if state.walkie_ready() else WARN)


# ------------------------------------------------------------ W25 S17 tasks tab
## Troy: a TASKS tab beside GEAR and CRAFTING - see what is still to do and keep on track. One list from the
## systems that already track the work: the day's work order (ShiftTasks: carried-over items, timed windows,
## the suspended / secure list) and the optional winter fieldwork. Ticks itself off; nothing to manage by hand.
const TASKS_R := Rect2(410, 96, 1164, 758)
const DONE_C := Color(0.55, 0.80, 0.52)

## [{title, detail, done, tag, next}] for one section; tags: "carried over", "until 10:30", "missed" ...
func task_rows() -> Array:
	var out: Array = []
	var op = world.get("opening")
	if op == null or op.get("shift") == null: return out
	var sw: ShiftWork = op.shift
	var st: ShiftTasks = sw.tasks
	var suspended: bool = sw._suspended()
	var list: Array = st.secure_list() if suspended else st.order_for(clock.day)
	var first_open := true
	for t: Dictionary in list:
		var done := st.is_done(String(t.id))
		var tag := ""
		if bool(t.get("carried", false)): tag = "carried over"
		if t.has("window") and not done:
			var w: Array = t.window
			if clock.hour < float(w[0]): tag = "from %s" % _hhmm(float(w[0]))
			elif clock.hour <= float(w[1]): tag = "until %s" % _hhmm(float(w[1]))
			else: tag = "missed"
		var nxt := not done and tag != "missed" and first_open
		if nxt: first_open = false
		out.append({"title": String(t.get("title", "")), "detail": String(t.get("detail", "")), "done": done, "tag": tag, "next": nxt})
	return out

func optional_rows() -> Array:
	var out: Array = []
	var op = world.get("opening")
	if op == null or op.get("electrical") == null: return out
	var sv: ElectricalService = op.electrical.service
	out.append({"title": "Collect the crew reserve packet", "detail": "Fuse and connector pair, on the logging track.", "done": sv.packet_claimed})
	out.append({"title": "Collect the winter controller", "detail": "In its fitted case at the North Ridge Supply counter.", "done": sv.controller_claimed})
	out.append({"title": "Recover the test lead at the crew-spur cabinet", "detail": "Isolate the crew feeder first.", "done": sv.cable_claimed})
	return out

func tasks_open() -> int:
	var n := 0
	for r: Dictionary in task_rows():
		if not bool(r.done) and String(r.tag) != "missed": n += 1
	return n

func _hhmm(h: float) -> String:
	return "%02d:%02d" % [int(h), int(round(fmod(h, 1.0) * 60.0)) % 60]

func _draw_tasks() -> void:
	_panel(TASKS_R)
	var op = world.get("opening")
	var rows := task_rows()
	var opt := optional_rows()
	var x := TASKS_R.position.x + 26.0
	var w := TASKS_R.size.x - 52.0
	if op == null or op.get("shift") == null:
		_label("No tasks", Vector2(x, 160), 28)
		return
	var sw: ShiftWork = op.shift
	var suspended: bool = sw._suspended()
	_label("SECURE THE LOOKOUT" if suspended else "WORK ORDER • " + sw.tasks.day_name(clock.day).to_upper(), Vector2(x, 140), 28)
	if suspended: _label("Dispatch suspended the day's list. Stay at your post; this is what still matters.", Vector2(x, 170), 19, WARN, w)
	var done_n := 0
	for r: Dictionary in rows: done_n += 1 if bool(r.done) else 0
	_right("%d / %d done" % [done_n, rows.size()], x + w, 140, 22, DONE_C if done_n == rows.size() and rows.size() > 0 else TEXT)
	var bar := Rect2(x, 184 if not suspended else 184, w, 6)
	_c.draw_rect(bar, Color(0, 0, 0, 0.45))
	if rows.size() > 0: _c.draw_rect(Rect2(bar.position, Vector2(w * done_n / rows.size(), 6)), DONE_C)
	# rows: the work order, then the optional fieldwork, scrolled together
	var all: Array = []
	for r: Dictionary in rows: all.append(r)
	if not opt.is_empty():
		all.append({"header": "OPTIONAL • WINTER FIELDWORK"})
		for r: Dictionary in opt: all.append(r)
	var row_h := 80.0
	var visible_n := int((TASKS_R.end.y - 214.0 - 10.0) / row_h)
	_task_scroll = clampi(_task_scroll, 0, maxi(0, all.size() - visible_n))
	var y := 214.0
	for i in range(_task_scroll, mini(all.size(), _task_scroll + visible_n)):
		var r: Dictionary = all[i]
		if r.has("header"):
			_line(x, y + 20.0, x + w); _label(String(r.header), Vector2(x, y + 52.0), 20, MUTED); y += row_h; continue
		var done := bool(r.done)
		var box := Rect2(x, y + 10.0, 30, 30)
		_panel(box, TILE, DONE_C if done else (AMBER if bool(r.get("next", false)) else LINE))
		if done:
			_c.draw_polyline(PackedVector2Array([box.position + Vector2(6, 16), box.position + Vector2(13, 23), box.position + Vector2(25, 8)]), DONE_C, 3.0)
		var tc := MUTED if done else (AMBER if bool(r.get("next", false)) else TEXT)
		_label(String(r.title), Vector2(x + 46.0, y + 33.0), 24, tc, w - 300.0)
		_paragraph(String(r.detail), Vector2(x + 46.0, y + 60.0), w - 60.0, 18, 1, MUTED.darkened(0.15) if done else MUTED)
		var tag := String(r.get("tag", ""))
		if done: tag = "done"
		if tag != "": _right(tag, x + w, y + 33.0, 19, DONE_C if done else (WARN if tag == "missed" else MUTED))
		y += row_h
	if all.size() > visible_n:
		_right("%d-%d of %d" % [_task_scroll + 1, mini(all.size(), _task_scroll + visible_n), all.size()], x + w, TASKS_R.end.y - 14.0, 17, MUTED)

func _draw_craft() -> void:
	var recipes := RecipeDB.all()
	var near_fire: bool = world._near_fire()
	var busy: bool = not world.craft_job.is_empty()
	var pages := maxi(1, ceili(float(recipes.size()) / CRAFT_PER_PAGE))
	_craft_page = clampi(_craft_page, 0, pages - 1)
	var selected := {}
	_label("RECIPES", Vector2(428, 203), 28)
	_right("%d recipes" % recipes.size(), 940, 201, 20, MUTED)
	for i in range(_craft_page * CRAFT_PER_PAGE, mini(recipes.size(), (_craft_page + 1) * CRAFT_PER_PAGE)):
		var recipe: Dictionary = recipes[i]
		var rect := Rect2(428, 222 + (i % CRAFT_PER_PAGE) * 54, 514, 48)
		var reason := RecipeDB.blocked(inv, recipe, near_fire)
		var id := String(recipe.id)
		_cell_bg(rect, rect.has_point(_mouse), id == _recipe_id)
		var outputs: Dictionary = recipe.out
		if not outputs.is_empty():
			_icon(String(outputs.keys()[0]), Rect2(rect.position + Vector2(7, 3), Vector2(42, 42)))
		_label(String(recipe.name), rect.position + Vector2(59, 31), 21, TEXT, 348)
		_right("Ready" if reason == "" else "Requirements", rect.end.x - 11, rect.position.y + 31, 17, AMBER if reason == "" else MUTED)
		_hits.append({"k": "btn", "r": rect, "act": func() -> void: _recipe_id = id})
	_page_buttons(Vector2(428, 793), 514, _craft_page, pages, func(step: int) -> void: _craft_page += step)
	if _recipe_id != "":
		selected = RecipeDB.get_recipe(_recipe_id)
	if selected.is_empty() and not recipes.is_empty():
		selected = recipes[_craft_page * CRAFT_PER_PAGE]
		_recipe_id = String(selected.id)
	_draw_recipe(selected, near_fire, busy)


func _draw_recipe(recipe: Dictionary, near_fire: bool, busy: bool) -> void:
	if recipe.is_empty():
		_label("No recipes available", Vector2(994, 208), 26)
		return
	var pos := Vector2(994, 206)
	_label(String(recipe.name), pos, 31, TEXT, 548)
	_paragraph(String(recipe.desc), pos + Vector2(0, 34), 548, 22, 3)
	_line(pos.x, 300, 1554)
	_label("INGREDIENTS", Vector2(pos.x, 333), 21, MUTED)
	var y := 366.0
	for id: String in recipe.inputs:
		var have := inv.count(id)
		var required := int(recipe.inputs[id])
		_icon(id, Rect2(pos.x, y - 27, 35, 35))
		_label(inv.name_of(id), Vector2(pos.x + 47, y), 22, TEXT, 430)
		_right("%d / %d" % [have, required], 1549, y, 22, TEXT if have >= required else WARN)
		y += 39
	var tools: Array = recipe.get("tools", [])
	if not tools.is_empty():
		_paragraph("Tools  " + ", ".join(tools.map(func(id: String) -> String: return inv.name_of(id))),
			Vector2(pos.x, y + 8), 555, 20, 2)
		y += 41
	if String(recipe.get("station", "")) == "fire":
		_label("Requires a lit fire nearby", Vector2(pos.x, y + 7), 20, TEXT if near_fire else WARN)
		y += 30
	var output_names := PackedStringArray()
	for id: String in recipe.out:
		output_names.append("%s ×%d" % [inv.name_of(id), int(recipe.out[id])])
	_paragraph("Makes  " + ", ".join(output_names), Vector2(pos.x, y + 14), 555, 21, 2)
	var reason := RecipeDB.blocked(inv, recipe, near_fire)
	if busy:
		var job: Dictionary = world.craft_job
		var progress := clampf(float(job.t) / maxf(0.1, float(job.r.time_s)), 0.0, 1.0)
		var track := Rect2(pos.x, 744, 555, 9)
		_c.draw_rect(track, LINE)
		_c.draw_rect(Rect2(track.position, Vector2(track.size.x * progress, track.size.y)), AMBER)
		_label("Crafting  " + String(job.r.name), Vector2(pos.x, 728), 22, TEXT, 548)
		_button(Rect2(pos.x, 772, 555, 52), "Cancel crafting", func() -> void: world.craft_cancel("Cancelled"))
	else:
		_paragraph(reason, Vector2(pos.x, 742), 555, 20, 2, WARN)
		_button(Rect2(pos.x, 782, 555, 52), "Craft  ·  %s s" % str(recipe.time_s),
			func() -> void:
				var error: String = world.craft_start(String(recipe.id))
				if error != "": show_notice(error), true, reason == "")


func _page_buttons(pos: Vector2, width: float, page: int, pages: int, change: Callable) -> void:
	if pages <= 1:
		return
	_button(Rect2(pos, Vector2(52, 39)), "‹", change.bind(-1), false, page > 0)
	_button(Rect2(pos + Vector2(width - 52, 0), Vector2(52, 39)), "›", change.bind(1), false, page + 1 < pages)
	_label("%d / %d" % [page + 1, pages], pos + Vector2(width * 0.5 - 20, 26), 20, MUTED)


func _draw_firearms() -> void:
	_label("CARRIED FIREARMS", Vector2(428, 203), 28)
	var carried: Array[String] = []
	for id: String in Inventory.RIFLE_IDS + RifleDB.SIDEARMS:
		if inv.count(id) > 0: carried.append(id)
	if carried.is_empty():
		_label("No firearm carried", Vector2(428, 257), 23, MUTED)
		_paragraph("Pick up a firearm and compatible parts to fit attachments here.", Vector2(994, 234), 555, 23, 3)
		return
	if not carried.has(_firearm_id): _select_firearm(carried[0])
	var count := inv.count(_firearm_id)
	_firearm_copy = clampi(_firearm_copy, 0, inv.spare_count(_firearm_id))
	for i in carried.size():
		var id := carried[i]
		var rect := Rect2(428, 222 + i * 62, 514, 54)
		_cell_bg(rect, rect.has_point(_mouse), id == _firearm_id)
		_icon(id, Rect2(rect.position + Vector2(9, 5), Vector2(105, 44)))
		_label(inv.name_of(id), rect.position + Vector2(127, 34), 22, TEXT, 330)
		if inv.count(id) > 1: _right("×%d" % inv.count(id), rect.end.x - 12, rect.position.y + 34, 20, MUTED)
		_hits.append({"k": "btn", "r": rect, "act": _select_firearm.bind(id)})
	_label(inv.name_of(_firearm_id), Vector2(994, 205), 29, TEXT, 548)
	if count > 1:
		_label("Copy %d / %d" % [_firearm_copy + 1, count], Vector2(994, 247), 20, MUTED)
		_button(Rect2(1428, 222, 54, 36), "‹", _change_copy.bind(-1), false, _firearm_copy > 0)
		_button(Rect2(1493, 222, 54, 36), "›", _change_copy.bind(1), false, _firearm_copy + 1 < count)
	if not RifleDB.accepts_attachments(_firearm_id):
		_label("This firearm takes no attachments", Vector2(994, 299), 23, MUTED)
		if _firearm_id == RifleDB.REVOLVER:
			var cylinder: Dictionary = inv.state_of(_firearm_id, _firearm_copy).cylinder
			_label("CYLINDER", Vector2(994, 362), 18, MUTED)
			_label("%d live  ·  %d spent  ·  6 chambers" % [cylinder.chambers.count(RevolverCylinder.LIVE),
				cylinder.chambers.count(RevolverCylinder.SPENT)], Vector2(994, 394), 23, TEXT, 548)
			_label(".357 Magnum Rounds", Vector2(994, 440), 21, MUTED)
		return
	var bench: bool = world.at_workbench()
	_label("Workbench  ·  Fittings retain zero" if bench else "Field fitting  ·  Sights may need re-zeroing", Vector2(994, 283), 20, MUTED)
	var state := inv.state_of(_firearm_id, _firearm_copy)
	var fit: Dictionary = state.fit
	var slots: Array = ["muzzle"] if _firearm_id == RifleDB.PISTOL else RifleDB.SLOTS
	if not slots.has(_part_slot): _part_slot = slots[0]
	for i in slots.size():
		var slot: String = slots[i]
		_button(Rect2(994 + i * 142, 302, 132, 42), SLOT_LABELS[slot],
			func() -> void: _part_slot = slot; _part_page = 0, _part_slot == slot)
	var fitted_id := String(fit.get(_part_slot, ""))
	_label("FITTED", Vector2(994, 376), 18, MUTED)
	if fitted_id == "":
		_label("Empty slot", Vector2(994, 408), 23, TEXT)
	else:
		_label(inv.name_of(fitted_id), Vector2(994, 407), 23, TEXT, 390)
		var blocked := inv.attachment_change_reason(_firearm_id, _part_slot, "", bench, _firearm_copy)
		_button(Rect2(1426, 379, 128, 40), "Remove", _fit_part.bind(""), false, blocked == "")
		if blocked != "": _label(blocked, Vector2(994, 434), 18, WARN, 552)
	_line(994, 448, 1554)
	_label("ATTACHMENTS IN BACKPACK", Vector2(994, 475), 19, MUTED)
	var available: Array[String] = []
	for id: String in RifleDB.attachments():
		if inv.count(id) > 0 and RifleDB.attachment(id).kind == _part_slot: available.append(id)
	if available.is_empty():
		_label("No carried parts for this slot", Vector2(994, 515), 22, MUTED)
		return
	var pages := ceili(float(available.size()) / PARTS_PER_PAGE)
	_part_page = clampi(_part_page, 0, pages - 1)
	for i in range(_part_page * PARTS_PER_PAGE, mini(available.size(), (_part_page + 1) * PARTS_PER_PAGE)):
		var id := available[i]
		var rect := Rect2(994, 490 + (i % PARTS_PER_PAGE) * 43, 560, 40)
		var blocked := inv.attachment_change_reason(_firearm_id, _part_slot, id, bench, _firearm_copy)
		_cell_bg(rect, rect.has_point(_mouse) and blocked == "", false)
		_icon(id, Rect2(rect.position + Vector2(5, 3), Vector2(57, 34)))
		_label(inv.name_of(id), rect.position + Vector2(69, 19), 18, TEXT, 370)
		_label("×%d carried" % inv.count(id) if blocked == "" else blocked, rect.position + Vector2(69, 35), 15,
			MUTED if blocked == "" else WARN, 378)
		if blocked == "":
			_button(Rect2(rect.end.x - 100, rect.position.y + 3, 96, 34), "Fit  ·  %d m" % int(RifleDB.attachment(id).get("fit_min", 5)), _fit_part.bind(id))
	_page_buttons(Vector2(994, 804), 560, _part_page, pages, func(step: int) -> void: _part_page += step)


func _select_firearm(id: String) -> void:
	_firearm_id = id
	_firearm_copy = 0
	_part_page = 0
	if id == RifleDB.PISTOL: _part_slot = "muzzle"


func _change_copy(step: int) -> void:
	_firearm_copy += step
	_part_page = 0


func _fit_part(id: String) -> void:
	var why: String = world.gunsmith_fit(_firearm_id, _part_slot, id, world.at_workbench(), true, _firearm_copy)
	if why != "": show_notice(why)


func _cell_bg(r: Rect2, hover: bool, selected: bool, dim_fill: bool = false) -> void:
	var fill := SURFACE if dim_fill else TILE
	if selected: fill = TILE.lerp(AMBER, 0.16)
	elif hover: fill = TILE.lightened(0.08)
	_c.draw_rect(r, fill)
	_c.draw_rect(r, AMBER if selected else LINE, false, 3.0 if selected else 1.0)


func _draw_item_cell(r: Rect2, id: String, n: int, selected: bool, hit: Dictionary) -> void:
	var hover := r.has_point(_mouse) and not _dragging
	_cell_bg(r, hover, selected)
	_icon(id, r.grow(-10))
	var wf := _hit_cond(id, hit)
	if wf >= 0.0:   # condition bar under worn tools (hammer, hatchet, knife...)
		var bw := r.size.x - 16.0
		_c.draw_rect(Rect2(r.position + Vector2(8, r.size.y - 9.0), Vector2(bw, 5.0)), Color(0.02, 0.02, 0.02, 0.9))
		_c.draw_rect(Rect2(r.position + Vector2(8, r.size.y - 9.0), Vector2(bw * clampf(wf, 0.0, 1.0), 5.0)), DZ.status_color(wf))
	var ff := _hit_fresh(id, hit)
	if ff >= 0.0:   # food: freshness bar, and the cell sours toward olive as it nears spoiling
		if ff < 0.4:
			_c.draw_rect(r.grow(-2), Color(0.36, 0.40, 0.10, 0.34 * (1.0 - ff / 0.4)))
		var fw := r.size.x - 16.0
		_c.draw_rect(Rect2(r.position + Vector2(8, r.size.y - 9.0), Vector2(fw, 5.0)), Color(0.02, 0.02, 0.02, 0.9))
		_c.draw_rect(Rect2(r.position + Vector2(8, r.size.y - 9.0), Vector2(fw * clampf(ff, 0.0, 1.0), 5.0)), DZ.status_color(ff))
	if n > 1:
		var cnt := "x%d" % n
		var count_rect := Rect2(r.end - Vector2(DZ.text_w(cnt, 20) + 15, 32), Vector2(DZ.text_w(cnt, 20) + 10, 22))
		_c.draw_rect(count_rect, SURFACE)
		_right(cnt, count_rect.end.x - 5, count_rect.end.y - 4, 20)
	hit["r"] = r
	_hits.append(hit)


## Freshness 1..0 of a perishable cell (pack, chest or ground), -1 for anything else.
func _hit_fresh(id: String, hit: Dictionary) -> float:
	var s := Inventory.shelf_s(id)
	if s <= 0.0:
		return -1.0
	match String(hit.get("k", hit.get("from", ""))):
		"pack":
			return inv.freshness(id)
		"chest":
			return clampf(1.0 - float(_chest.age.get(id, 0.0)) / s, 0.0, 1.0) if is_instance_valid(_chest) else 1.0
		"ground":
			var p := hit.get("node") as ItemPickup
			return clampf(1.0 - p.age_s / s, 0.0, 1.0) if p != null else 1.0
	return -1.0


## Condition 0..1 of a worn-tool cell, or -1 when the item has no tracked condition.
func _hit_cond(id: String, hit: Dictionary) -> float:
	if not Inventory.wears(id):
		return -1.0
	match String(hit.get("k", hit.get("from", ""))):
		"pack", "equip":
			return inv.condition(id)
		"chest":
			return float(_chest.cond.get(id, 1.0)) if is_instance_valid(_chest) else 1.0
		"ground":
			var p := hit.get("node") as ItemPickup
			return p.cond if p != null and p.cond >= 0.0 else 1.0
	return -1.0


func _draw_equipment() -> void:
	_label("LOADOUT", Vector2(44, 132), 30)
	var slots := ["primary", "sidearm", "tool"]
	var names := ["LONG GUN", "SIDEARM", "TOOL"]
	for i in slots.size():
		var slot: String = slots[i]
		var rect := _slot_rect(slot)
		var id := _slot_item(slot)
		var selected := id != "" and _is_sel(id, "equip", slot)
		_cell_bg(rect, rect.has_point(_mouse), selected)
		_panel(Rect2(rect.position + Vector2(8, 12), Vector2(32, 34)), SURFACE)
		_label(str(i + 1), rect.position + Vector2(18, 36), 21)
		if id != "":
			_icon(id, Rect2(rect.position + Vector2(46, 5), Vector2(106, 48)))
		_label(names[i] + ("  ·  IN HANDS" if _in_hand(slot) else ""), rect.position + Vector2(161, 24), 16,
			AMBER if _in_hand(slot) else MUTED, 165)
		var name := "Service 9" if id == RifleDB.PISTOL else (".357 Revolver" if id == RifleDB.REVOLVER else inv.name_of(id) if id != "" else "Empty")
		_label(name, rect.position + Vector2(161, 48), 20,
			TEXT if id != "" else MUTED, 165)
		_hits.append({"k": "equip", "slot": slot, "id": id, "n": 1, "r": rect})
	_line(44, 348, 378)
	for slot: String in Inventory.EXTRA_SLOTS:
		var rect := _slot_rect(slot)
		var id := _slot_item(slot)
		_cell_bg(rect, rect.has_point(_mouse), id != "" and _is_sel(id, "equip", slot), id == "")
		if id != "": _icon(id, Rect2(rect.position + Vector2(26, 2), Vector2(54, 46 if slot != "back" else 28)))
		var name := slot.to_upper()
		_label(name, Vector2(rect.get_center().x - DZ.text_w(name, 16) * 0.5, rect.end.y - 7), 16, TEXT if id != "" else MUTED)
		_hits.append({"k": "equip", "slot": slot, "id": id, "n": 1, "r": rect})
	var wet := "Dry" if body.wetness <= 0.005 else "%d%% wet  ·  %s" % [roundi(body.wetness * 100), drying_text()]
	_label(wet, Vector2(44, 558), 19, WARN if body.wetness > 0.3 else MUTED, 333)
	_label("Warmth %d%%" % roundi(body.warmth * 100), Vector2(44, 584), 16, MUTED)
	_label("Windproof %d%%" % roundi(body.windproof * 100), Vector2(148, 584), 16, MUTED)
	_right("Waterproof %d%%" % roundi(body.waterproof * 100), 378, 584, 16, MUTED)
	_line(44, 600, 378)


func _bar(y: float, label: String, fraction: float, value: String) -> void:
	_label(label, Vector2(44, y), 20)
	var track := Rect2(153, y - 12, 123, 9)
	_c.draw_rect(track, LINE)
	_c.draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(fraction, 0.0, 1.0), track.size.y)),
		DZ.status_color(fraction))
	_right(value, 378, y, 20)


func _draw_condition() -> void:
	_label("CONDITION", Vector2(44, 630), 26)
	_bar(659, "Blood", player.health / 100.0, str(int(player.health * 120.0)))
	_bar(685, "Food", needs.calories / 1500.0, "%d kcal" % int(needs.calories))
	_bar(711, "Water", needs.water / 70.0, "%d%%" % int(needs.water))
	_bar(737, "Core temp", (body.core - 32.0) / 4.5, "%.1f °C" % body.core)
	var fatigue := String(needs.fatigue_state())
	_bar(763, "Fatigue", 1.0 - needs.fatigue / 100.0, fatigue.get_slice(" ", 0))
	var warnings := PackedStringArray()
	var recovery: String = player.injury.recovery_status(needs, body.core)
	if recovery != "": warnings.append(recovery)
	var frost: Frostbite = world.get("frostbite")
	if frost != null and frost.worst() != "" and float(frost.risk[frost.worst()]) >= 1.0:
		warnings.append("Frostbite risk  %s %d%%" % [Frostbite.LABEL[frost.worst()], int(frost.risk[frost.worst()])])
	if frost != null and frost.count() > 0:
		var affected := frost.bitten.keys().filter(func(key: String) -> bool: return bool(frost.bitten[key]))
		warnings.append("Frostbitten  " + ", ".join(affected.map(func(key: String) -> String: return Frostbite.LABEL[key])))
	var advice := fatigue.substr(fatigue.get_slice(" ", 0).length()).strip_edges().lstrip("•· ")
	if needs.fatigue >= 65 and advice != "": warnings.append(advice.capitalize())
	if not warnings.is_empty():
		var urgent := player.injury.bleeding() or warnings.size() > 1 or needs.fatigue >= 65
		_paragraph("\n".join(warnings), Vector2(44, 787), 334, 16, 4, WARN if urgent else MUTED)


func _draw_pack() -> void:
	_panel(PACK_R)
	var stacks := inv.stacks()
	var weight := inv.total_weight()
	_label("BACKPACK", Vector2(428, 134), 30)
	_right("%d / %d stacks   ·   %.1f kg" % [stacks.size(), inv.capacity(), weight], 1057, 134, 22,
		WARN if weight > Inventory.WEIGHT_SOFT or stacks.size() >= inv.capacity() else TEXT)
	_label("Slows at %d kg  ·  Limit %d kg" % [Inventory.WEIGHT_SOFT, Inventory.WEIGHT_HARD],
		Vector2(428, 166), 18, MUTED)
	var gauge := Rect2(815, 153, 239, 8)
	_c.draw_rect(gauge, LINE)
	_c.draw_rect(Rect2(gauge.position, Vector2(gauge.size.x * clampf(weight / Inventory.WEIGHT_HARD, 0.0, 1.0), 8)),
		WARN if weight > Inventory.WEIGHT_SOFT else AMBER)
	var threshold := gauge.position.x + gauge.size.x * Inventory.WEIGHT_SOFT / Inventory.WEIGHT_HARD
	_c.draw_line(Vector2(threshold, gauge.position.y - 3), Vector2(threshold, gauge.end.y + 3), TEXT, 1.0)
	_line(428, 181, 1058)
	_pscroll = clampi(_pscroll, 0, maxi(0, ceili(inv.capacity() / float(COLS)) - 4))
	for i in range(_pscroll * COLS, mini(inv.capacity(), (_pscroll + 4) * COLS)):
		var rect := _pack_rect(i)
		if i < stacks.size():
			var stack: Dictionary = stacks[i]
			_draw_item_cell(rect, stack.id, stack.n, _is_sel(stack.id, "pack", "", null, i),
				{"k": "pack", "id": stack.id, "n": stack.n, "idx": i})
		else:
			_cell_bg(rect, false, false, true)
			_hits.append({"k": "pack", "id": "", "r": rect})

	if inv.capacity() > 24:
		var track := Rect2(1060, 199, 9, 416)
		_c.draw_rect(track, LINE)
		var rows := ceili(inv.capacity() / float(COLS))
		_c.draw_rect(Rect2(track.position + Vector2(0, track.size.y * _pscroll / rows), Vector2(9, track.size.y * 4 / rows)), AMBER)
		_hits.append({"k":"btn", "r":track, "act":func() -> void: _pscroll = clampi(roundi((_mouse.y - 199) / 416 * rows) - 2, 0, rows - 4)})


func _switch_transfer(tab: String) -> void:
	_tab = tab
	_gscroll = 0
	if _sel.get("from") in ["ground", "chest"]: _sel = {}


func _draw_ground() -> void:
	_panel(TRANSFER_R)
	var near := _nearby()
	var storage := is_instance_valid(_chest)
	var chest_mode := _tab == "chest" and storage
	var chest_name := _chest.label if storage and _chest.label != "" else "Storage"
	if storage and world.opening != null and _chest == world.opening.pantry:
		chest_name = "Lookout provisions"
	var entries: Array = _chest.stacks() if chest_mode else near
	var total := entries.size()
	_gscroll = clampi(_gscroll, 0, maxi(0, total - GROUND_N))
	_label("TRANSFER", Vector2(1108, 134), 30)
	_button(Rect2(1108, 153, 161, 47), "Nearby  %d" % near.size(), _switch_transfer.bind("ground"), not chest_mode)
	_button(Rect2(1278, 153, 278, 47), chest_name if storage else "Storage", _switch_transfer.bind("chest"), chest_mode, storage)
	if chest_mode:
		_label("%d / %d stacks" % [total, StorageChest.CAP], Vector2(1108, 220), 16, MUTED)
	else:
		_label("Ground  ·  within %.1f m" % NEAR_R, Vector2(1108, 220), 16, MUTED)
	if total == 0:
		_label("Storage is empty" if chest_mode else "No items nearby", Vector2(1116, 268), 22, MUTED)
	for i in mini(total, GROUND_N):
		var idx := _gscroll + i
		var rect := _ground_rect(i)
		var entry: Dictionary = entries[idx]
		var pickup: ItemPickup = null if chest_mode else entry.node
		var id: String = entry.id if chest_mode else pickup.id
		var amount: int = entry.n if chest_mode else pickup.n
		var kind := "chest" if chest_mode else "ground"
		_cell_bg(rect, rect.has_point(_mouse), _is_sel(id, kind, "", pickup))
		_icon(id, Rect2(rect.position + Vector2(8, 5), Vector2(66, 44)))
		_label(inv.name_of(id) + (" • body" if pickup is CorpseLootItem else ""), rect.position + Vector2(84, 35), 22, TEXT, 307)
		_right("×%d" % amount, rect.end.x - 13, rect.position.y + 35, 21)
		_hits.append({"k": kind, "id": id, "n": amount, "node": pickup, "idx": idx, "r": rect})
	if total > GROUND_N:
		_button(Rect2(1108, 534, 47, 29), "‹", func() -> void: _gscroll -= 1, false, _gscroll > 0)
		_button(Rect2(1509, 534, 47, 29), "›", func() -> void: _gscroll += 1, false, _gscroll + GROUND_N < total)
		_label("%d–%d of %d" % [_gscroll + 1, _gscroll + GROUND_N, total], Vector2(1290, 555), 18, MUTED)
	var zone := Rect2(1108, 575, 448, 52)
	var valid_drag: bool = _dragging and _drag.get("from") in ["pack", "equip"]
	_panel(zone, TILE.lightened(0.05) if valid_drag else TILE, AMBER if valid_drag else LINE)
	var label := "Drag here to store" if chest_mode else "Drag here to drop on ground"
	_label(label, Vector2(zone.get_center().x - DZ.text_w(label, 20) * 0.5, 608), 20,
		AMBER if valid_drag else MUTED)
	_hits.append({"k": "dropzone", "r": zone})


func _draw_info() -> void:
	_panel(INSPECT_R)
	if _sel.is_empty():
		_label("Select an item", Vector2(436, 705), 29)
		_label("View its condition, weight and available actions.", Vector2(436, 742), 22, MUTED)
		return
	var id: String = _sel.id
	var data: Dictionary = Inventory.ITEMS[id]
	var count: int = _sel.get("n", 1)
	_icon(id, Rect2(427, 674, 178, 163))
	_c.draw_line(Vector2(617, 676), Vector2(617, 834), LINE)
	_label(inv.name_of(id) + (" ×%d" % count if count > 1 else ""), Vector2(640, 702), 30, TEXT, 557)
	_paragraph(String(data.get("desc", "")), Vector2(640, 740), 548, 22, 3)
	var facts := PackedStringArray(["%.2f kg each" % Inventory.weight_of(id)])
	if data.has("kcal"): facts.append("%d kcal" % int(data.kcal))
	var condition := _hit_cond(id, _sel)
	if condition >= 0: facts.append("Condition %d%%" % roundi(condition * 100))
	var freshness := _hit_fresh(id, _sel)
	if freshness >= 0: facts.append("Freshness %d%%" % roundi(freshness * 100))
	_label("  ·  ".join(facts), Vector2(640, 831), 20, MUTED, 553)
	var entries := _entries(id, _sel.from, count, _sel.get("node"))
	if entries.is_empty(): return
	_button(Rect2(1223, 679, 333, 46), entries[0].label, entries[0].act, true)
	if entries.size() == 1: return
	var next := 1
	for i in range(1, entries.size()):
		if String(entries[i].label).begins_with("Store"):
			next = i
			break
	_button(Rect2(1223, 736, 333, 46), entries[next].label, entries[next].act)
	if entries.size() > 2:
		_button(Rect2(1223, 792, 333, 43), "More actions",
			func() -> void: _menu = {"pos": Vector2(1217, 784 - entries.size() * 36), "entries": entries})


func _draw_drag() -> void:
	if _drag.get("id", "") == "":
		return
	var r := Rect2(_mouse - Vector2(40, 40), Vector2(80, 80))
	_c.draw_rect(r, Color(0, 0, 0, 0.5))
	_icon(_drag["id"], r.grow(-8))
	var h := _hit_at(_mouse)
	var tip := ""
	var tk := _tk(h)
	var id: String = _drag["id"]
	var from: String = _drag["from"]
	if tk == "equip" and h.get("slot", "") == Inventory.slot_of(id) and Inventory.kind_of(id) == "clothing" and from != "equip":
		tip = "Wear"
	elif tk in ["dropzone", "ground", "chest"] and from in ["pack", "equip"]:
		tip = "Store" if _tab == "chest" and is_instance_valid(_chest) else "Drop on ground"
	elif tk == "pack" and from in ["ground", "chest", "equip"]:
		tip = "Take" if from in ["ground", "chest"] else "Put in pack"
	elif tk == "equip" and from == "equip" and h.get("slot", "") != _drag.get("slot", ""):
		tip = "Swap"
	if tip != "":
		var x := clampf(_mouse.x + 50, 16.0, VW - DZ.text_w(tip, 19) - 20)
		_label(tip, Vector2(x, clampf(_mouse.y + 10, 24.0, VH - 20)), 19, AMBER)


func _draw_menu() -> void:
	var entries: Array = _menu["entries"]
	if entries.is_empty():
		return
	var p: Vector2 = _menu["pos"]
	var w := 286.0
	var lh := 38.0
	p.x = clampf(p.x, 16.0, VW - w - 16.0)
	p.y = clampf(p.y, 16.0, VH - lh * entries.size() - 24.0)
	var r := Rect2(p, Vector2(w, lh * entries.size() + 8.0))
	_panel(r, SURFACE)
	for i in entries.size():
		var er := Rect2(p + Vector2(4, 4 + i * lh), Vector2(w - 8, lh))
		var hv := er.has_point(_mouse)
		if hv:
			_c.draw_rect(er, TILE.lightened(0.08))
		_label(String(entries[i]["label"]), er.position + Vector2(10, 26), 20, AMBER if hv else TEXT, w - 24)
		_hits.append({"k": "menu", "r": er, "act": entries[i]["act"]})


func _draw_tooltip() -> void:
	var h := _hit_at(_mouse)
	var id: String = h.get("id", "")
	if id == "" or not (h.get("k", "") in ["pack", "equip", "ground", "chest"]):
		return
	var t: String = Inventory.ITEMS[id]["name"]
	var n: int = h.get("n", 1)
	if n > 1:
		t += "  x%d" % n
	var tf := _hit_cond(id, h)
	if tf >= 0.0:
		t += "   (%d%%)" % int(round(tf * 100.0))
	var w := minf(DZ.text_w(t, 19) + 20.0, 454)
	var x := clampf(_mouse.x + 18, 12, VW - w - 12)
	var y := clampf(_mouse.y + 18, 12, VH - 52)
	var r := Rect2(x, y, w, 36)
	_panel(r)
	_label(t, r.position + Vector2(10, 25), 19, TEXT, w - 20)

func drying_text()->String:
	var external:float=body.last_gain_w-BodyTemperature.BASE_METABOLISM_W*body.metabolism_mult-BodyTemperature.ACTIVITY_W[clampi(world.player.activity,0,2)]
	if external>100:return "drying by heat"
	if world.air_c()>0:return "drying slowly"
	return "seek heat"
