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
	check(m._layers.size() == 6 and m._layers.filter(func(l: TextureRect) -> bool: return l.modulate.a > 0.99).size() == 1, "six current landscape backdrops, one showing")
	var before: int = m._cur
	m._show_backdrop((before + 1) % m._layers.size())
	check(m._cur == (before + 1) % m._layers.size() and m._layers[(before + 1) % m._layers.size()].modulate.a == 1.0, "backdrops crossfade to the next scene")
	var labels: Array = m._items.map(func(b: Button) -> String: return b.text)
	check(labels.has("PLAY") and not labels.has("ARE YOU DEAD YET?") and labels.has("OPTIONS") and labels.has("CONTROLS") and labels.has("QUIT"), "main menu shows navigation, difficulty lives under Play: %s" % str(labels))
	check(labels.has("CONTINUE") == SaveGame.can_continue(SaveGame.read()), "Continue only when a living run can be resumed")
	if SaveGame.can_continue(SaveGame.read()):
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
	m._show_play()
	await process_frame
	check(m._play.visible and not m._main.visible and not m._starting, "Play opens the mode page without starting a game")
	check(m._mode_buttons.map(func(b: Button) -> String: return b.text) == ["STANDARD", "ARE YOU DEAD YET?"], "both modes are available on the Play page")
	m._play.back_arrow.pressed.emit()
	check(m._main.visible and get_root().gui_get_focus_owner().text == "PLAY", "Play back arrow returns focus to Play")
	if SaveGame.exists():
		m._new_game()
		check(m._confirm.visible and not m._starting, "New Game with a save asks first, starts nothing")
		m._show_main()
		check(not m._confirm.visible and m._main.visible, "Back from the confirm keeps the save")
	m.queue_free(); await process_frame
	await _run_states_and_resolutions()
	await _pause_navigation()
	print("MAIN_MENU_TEST checks=", checks, " failures=", failures); quit(1 if failures else 0)

func _run_states_and_resolutions() -> void:
	# --script uses test_save.json. Preserve any earlier diagnostic fixture as well.
	var destination := SaveGame.path()
	var existed := FileAccess.file_exists(destination)
	var original := FileAccess.get_file_as_bytes(destination) if existed else PackedByteArray()
	var fixture := {"v": SaveGame.VERSION, "clock": {"day": 2, "hour": 7.5}, "player": {"x": 1.0, "z": 2.0, "yaw": 0.0, "pitch": 0.0, "hp": 80.0, "stam": 60.0}, "difficulty": Difficulty.HARDCORE}
	for state: String in ["missing", "corrupt", "dead", "alive"]:
		if state == "missing":
			SaveGame.delete()
		else:
			fixture.player.hp = 0.0 if state == "dead" else 80.0
			var file := FileAccess.open(destination, FileAccess.WRITE)
			file.store_string("broken json" if state == "corrupt" else JSON.stringify(fixture))
			file.close()
		var menu: Control = load("res://ui/main_menu.tscn").instantiate()
		root.add_child(menu)
		for frame in 4: await process_frame
		var has_continue: bool = menu._items.any(func(button: Button) -> bool: return button.text == "CONTINUE")
		check(has_continue == (state == "alive"), "Continue visibility for %s save" % state)
		if state == "alive":
			menu._show_play()
			menu._mode_buttons[1].pressed.emit()
			check(Difficulty.chosen == Difficulty.HARDCORE and menu._confirm.visible and not menu._starting, "hardcore choice shows replacement confirmation")
			menu._confirm.back_arrow.pressed.emit()
			await process_frame
			check(menu._play.visible and root.gui_get_focus_owner() == menu._mode_buttons[1], "confirmation back preserves the selected mode and focus")
			menu._mode_buttons[0].pressed.emit()
			check(Difficulty.chosen == Difficulty.NORMAL and menu._confirm.visible, "standard choice selects the standard run")
			menu._show_main()
			for dimensions: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(3840, 2160), Vector2i(1024, 768)]:
				root.size = dimensions
				for frame in 4: await process_frame
				var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
				var contained := bounds.encloses(menu._main.get_global_rect())
				contained = contained and is_equal_approx(menu._main.scale.x, MenuStyle.ui_scale(root))
				menu._show_play()
				await process_frame
				contained = contained and bounds.encloses(menu._play.get_global_rect())
				menu._show_main(); menu._show_controls()
				await process_frame
				contained = contained and bounds.encloses(menu._controls.get_global_rect())
				menu._show_main(); menu._show_options()
				for key: String in ["video", "audio", "controls", "gameplay"]:
					menu._options.open_page(key)
					await process_frame
					var page: MenuPage = menu._options.current()
					contained = contained and bounds.encloses(page.get_global_rect())
					contained = contained and page.body.get_combined_minimum_size().x <= page.scroll.size.x + 1.0
					menu._options._back()
				var picker: OptionButton = menu._options._resolution_picker
				check(picker.get_popup().get_theme_font_size("font_size") == picker.get_theme_font_size("font_size") and picker.get_item_text(0) == "Native (%d p)" % root.size.y, "dropdown text and resolution update at %s" % str(dimensions))
				menu._show_main()
				check(contained, "menus and settings fit after resizing to %s" % str(dimensions))
		menu.queue_free(); await process_frame
	if existed:
		var file := FileAccess.open(destination, FileAccess.WRITE)
		file.store_buffer(original); file.close()
	else:
		SaveGame.delete()

func _pause_navigation() -> void:
	var pause_menu := PauseMenu.new()
	root.add_child(pause_menu)
	await process_frame
	pause_menu.open()
	await process_frame
	check(root.gui_get_focus_owner() == pause_menu._resume_btn, "pause opens with Resume focused")
	pause_menu._show_options()
	await process_frame
	check(pause_menu._options.current().back_arrow.text == "‹  PAUSED", "paused options identify their parent")
	pause_menu._options.open_page("controls")
	await process_frame
	pause_menu._options._back()
	pause_menu._options._back()
	check(pause_menu._box.visible and root.gui_get_focus_owner() == pause_menu._opt_btn, "paused options return focus to Options")
	pause_menu.resume()
	check(not paused and not pause_menu.visible, "Resume unpauses the game")
	pause_menu.queue_free(); await process_frame
