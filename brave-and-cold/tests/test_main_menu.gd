extends SceneTree
## Title screen: current-game backdrops load and crossfade, every page opens and closes,
## and New Game asks before replacing an existing save. Never writes or deletes the save,
## never starts the game.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	# Headless root is 1152x1152; force the project's 16:9 base so layout checks mean something.
	root.size = Vector2i(1152, 648)
	var m: Control = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 5: await process_frame
	check(m._layers.size() == 3 and m._layers.filter(func(l: TextureRect) -> bool: return l.modulate.a > 0.99).size() == 1, "three backdrops, one showing")
	var before: int = m._cur
	m._show_backdrop((before + 1) % 3)
	check(m._cur == (before + 1) % 3 and m._layers[(before + 1) % 3].modulate.a == 1.0, "backdrops crossfade to the next scene")
	var labels: Array = m._items.map(func(b: Button) -> String: return b.text)
	check(labels.has("PLAY") and labels.has("ARE YOU DEAD YET?") and labels.has("OPTIONS") and labels.has("CONTROLS") and labels.has("QUIT") and not labels.has("NEW GAME"), "menu items: %s" % str(labels))   # W24
	check(labels.has("CONTINUE") == SaveGame.exists(), "Continue only when a save exists")
	if SaveGame.exists():
		var note_found := false
		for c in m._main.get_children():
			if c is MarginContainer: note_found = true
		check(note_found, "Continue shows the save's day / time")
	m._show_controls()
	check(m._controls.visible and not m._main.visible, "Controls page opens")
	check(m.BINDS.size() >= 12, "controls list the real bindings (%d)" % m.BINDS.size())
	await process_frame; await process_frame
	var vis := Rect2(Vector2.ZERO, Vector2(1152, 648))
	# W19l: the back arrow is always on screen; the bottom Back scrolls into view with the list
	var back_b: Button = (m._controls as MenuPage).back_arrow
	check(back_b != null and vis.encloses(back_b.get_global_rect()), "Controls back arrow on screen (%s in %s)" % [str(back_b.get_global_rect() if back_b else null), str(vis)])
	check(vis.encloses((m._controls as MenuPage).scroll.get_global_rect()), "Controls list scrolls inside the window")
	check(MenuStyle.bundled(), "bundled OFL fonts present")
	var logo := m._main.find_child("Logo", true, false) as TextureRect
	check(logo != null and logo.texture != null and logo.get_global_rect().size.x > 400.0, "painted logo replaces the typeset title")
	# UI sounds: hover once per focus move, throttled; press plays a click; Back plays back.
	MenuStyle.quiet_until_ms = 0; MenuStyle.played.clear()
	m._show_main()
	var items: Array = m._items
	MenuStyle.played.clear()
	await create_timer(0.25).timeout
	items[1].grab_focus()
	items[2].grab_focus()   # within 80 ms: throttled
	check(MenuStyle.played.count("hover") == 1, "hover ticks once for a fast sweep (%s)" % str(MenuStyle.played))
	await create_timer(0.12).timeout
	items[3].grab_focus()
	check(MenuStyle.played.count("hover") == 2, "hover ticks again after the gap")
	for k in MenuStyle.UI_SOUNDS: check(ResourceLoader.exists(MenuStyle.UI_SOUNDS[k][0]), "ui sound asset: " + k)
	var tf := MenuStyle.title_font() as FontVariation
	check(tf != null and tf.base_font is FontFile, "title uses the bundled font file, not a system font")
	check(FileAccess.file_exists("res://assets/fonts/Cormorant_Garamond/OFL.txt") and FileAccess.file_exists("res://assets/fonts/Barlow_Semi_Condensed/OFL.txt"), "font licences ship beside the fonts")
	m._show_main()
	check(m._main.visible and not m._controls.visible, "and returns")
	m._show_options()
	check(m._options.visible and not m._main.visible, "Options page opens")
	# W19l real-menu navigation: every page has a back arrow on screen, scrolls, Esc goes up one level
	await process_frame; await process_frame
	var op: OptionsPanel = m._options
	check(op.current() == op.root_page and op.root_page.back_arrow.text == "‹  MAIN MENU", "OPTIONS has a '‹ MAIN MENU' arrow (%s)" % op.root_page.back_arrow.text)
	for key: String in ["video", "audio", "controls", "gameplay"]:
		op.open_page(key)
		await process_frame; await process_frame
		var pg: MenuPage = op.current()
		var ar := pg.back_arrow.get_global_rect()
		check(pg == op.pages[key] and pg.visible and not op.root_page.visible and pg.back_arrow.text == "‹  OPTIONS" and vis.encloses(ar), "%s page: '‹ OPTIONS' arrow on screen %s" % [key, str(ar)])
		check(vis.encloses(pg.scroll.get_global_rect()), "%s page body fits the 1152x648 window (scrolls inside) %s" % [key, str(pg.scroll.get_global_rect())])
		var ev := InputEventAction.new(); ev.action = "ui_cancel"; ev.pressed = true
		op._unhandled_input(ev)
		check(op.current() == op.root_page and op.root_page.visible and not pg.visible and op.visible, "%s: Esc goes back to OPTIONS, not out of it" % key)
	op.open_page("controls"); await process_frame; await process_frame
	var cs: ScrollContainer = op.current().scroll
	check(cs.get_v_scroll_bar().max_value > cs.size.y + 1.0, "Controls page is taller than the window and scrolls (%.0f > %.0f)" % [cs.get_v_scroll_bar().max_value, cs.size.y])
	var sl_ok := true
	for s2 in op.find_children("*", "HSlider", true, false): sl_ok = sl_ok and not (s2 as HSlider).scrollable
	check(sl_ok, "the wheel scrolls pages, never nudges a slider")
	op.current().back_arrow.pressed.emit()
	check(op.current() == op.root_page, "the arrow goes back one page")
	var mb := InputEventMouseButton.new(); mb.button_index = MOUSE_BUTTON_XBUTTON1; mb.pressed = true
	op._unhandled_input(mb)
	check(m._main.visible and not m._options.visible, "mouse back button from OPTIONS returns to the title")
	var fo := root.gui_get_focus_owner()
	check(fo is Button and (fo as Button).text == "OPTIONS", "focus lands back on OPTIONS (%s)" % str(fo))
	m._show_options()
	m._options._back()
	check(m._main.visible and not m._options.visible, "Options Back returns")
	m._show_controls(); await process_frame
	check((m._controls as MenuPage).back_arrow.text == "‹  MAIN MENU" and vis.encloses((m._controls as MenuPage).back_arrow.get_global_rect()), "Controls page has a '‹ MAIN MENU' arrow")
	(m._controls as MenuPage).back_arrow.pressed.emit()
	check(m._main.visible and not m._controls.visible, "and it returns")
	if SaveGame.exists():
		m._new_game()
		check(m._confirm.visible and not m._starting, "New Game with a save asks first, starts nothing")
		m._show_main()
		check(not m._confirm.visible and m._main.visible, "Back from the confirm keeps the save")
	m.queue_free(); await process_frame
	print("MAIN_MENU_TEST checks=", checks, " failures=", failures); quit(1 if failures else 0)
