extends SceneTree
## Exercise cancellation, OS close requests and the actual confirmed exit path.
## Run twice, with and without -- pause-quit, to cover both exit handlers.

var checks := 0
var failures := 0

class MenuHost extends Node:
	var gear: Control

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ") + label)

func run() -> void:
	root.size = Vector2i(1280, 720)
	var original_auto_quit := auto_accept_quit
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	for frame in 4: await process_frame
	var quit_button: Button
	for button: Button in menu._items:
		if button.text == "QUIT": quit_button = button
	quit_button.grab_focus()
	quit_button.pressed.emit()
	await process_frame
	check(menu._quit_confirm.visible and not menu._main.visible and not menu._starting, "main Quit opens confirmation without exiting")
	check(root.gui_get_focus_owner() == menu._quit_confirm.cancel_button, "main quit defaults to Cancel")
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	menu._unhandled_input(escape)
	await process_frame
	check(menu._main.visible and not menu._quit_confirm.visible and root.gui_get_focus_owner() == quit_button, "Escape returns to the main Quit button")
	menu._show_options()
	menu._options.open_page("controls")
	for frame in 3: await process_frame
	var controls: MenuPage = menu._options.current()
	controls.scroll.scroll_vertical = 150
	root.close_requested.emit()
	await process_frame
	check(not auto_accept_quit and menu._quit_confirm.visible, "window close requests use the main confirmation")
	menu._quit_confirm.back_arrow.pressed.emit()
	for frame in 3: await process_frame
	check(menu._options.visible and menu._options.current() == controls, "cancel restores the active Options subpage")
	menu._options._back()
	menu._options._back()
	menu._quit()
	for dimensions: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160)]:
		root.size = dimensions
		for frame in 4: await process_frame
		check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(menu._quit_confirm.get_global_rect()), "quit confirmation fits %s" % str(dimensions))
	menu._quit_confirm.cancel_button.pressed.emit()
	menu.queue_free()
	await process_frame
	check(auto_accept_quit == original_auto_quit, "main menu releases its window-close policy")

	var host := MenuHost.new()
	root.add_child(host)
	host.gear = Control.new()
	host.gear.visible = false
	host.add_child(host.gear)
	var pause_menu := PauseMenu.new()
	host.add_child(pause_menu)
	await process_frame
	pause_menu.open()
	await process_frame
	pause_menu._quit_btn.grab_focus()
	pause_menu._quit_btn.pressed.emit()
	await process_frame
	check(paused and pause_menu._quit_confirm.visible and not pause_menu._box.visible, "in-game Quit keeps play paused behind confirmation")
	check(root.gui_get_focus_owner() == pause_menu._quit_confirm.cancel_button, "in-game quit defaults to Cancel")
	pause_menu._unhandled_input(escape)
	await process_frame
	check(paused and pause_menu._box.visible and root.gui_get_focus_owner() == pause_menu._quit_btn, "Escape returns to paused Quit without resuming play")
	pause_menu._show_options()
	pause_menu._options.open_page("audio")
	for frame in 3: await process_frame
	var audio: MenuPage = pause_menu._options.current()
	root.close_requested.emit()
	await process_frame
	pause_menu._quit_confirm.cancel_button.pressed.emit()
	for frame in 3: await process_frame
	check(paused and pause_menu._options.visible and pause_menu._options.current() == audio, "cancel restores the paused Options subpage")
	pause_menu.resume()
	var previous_mouse_mode := Input.mouse_mode
	root.close_requested.emit()
	await process_frame
	check(paused and pause_menu.visible and pause_menu._quit_confirm.visible, "window close during play pauses and asks")
	pause_menu._quit_confirm.cancel_button.pressed.emit()
	await process_frame
	var mouse_restored := Input.mouse_mode == previous_mouse_mode
	check(not paused and not pause_menu.visible and mouse_restored, "cancel returns to gameplay when closing from gameplay")
	host.gear.visible = true
	var gear_action := MenuStyle.item("Inspect", func() -> void: pass)
	host.gear.add_child(gear_action)
	gear_action.grab_focus()
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	root.close_requested.emit()
	await process_frame
	check(not host.gear.visible and pause_menu._quit_confirm.visible, "other game screens are hidden beneath the quit prompt")
	pause_menu._quit_confirm.cancel_button.pressed.emit()
	await process_frame
	check(host.gear.visible and paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and root.gui_get_focus_owner() == gear_action, "cancel restores a previously paused screen, pointer and focus")
	paused = false
	await process_frame

	if failures > 0:
		print("QUIT_CONFIRMATION_TEST checks=%d failures=%d" % [checks, failures])
		quit(1)
		return
	# The test deliberately relies on the production exit handler to terminate.
	create_timer(5.0).timeout.connect(func() -> void:
		print("FAIL confirmed quit did not exit")
		quit(2))
	if OS.get_cmdline_user_args().has("pause-quit"):
		pause_menu.open()
		pause_menu._quit()
		print("QUIT_CONFIRMATION_TEST checks=%d failures=0 confirming=pause" % checks)
		pause_menu._quit_confirm.quit_button.pressed.emit()
	else:
		host.queue_free()
		await process_frame
		menu = load("res://ui/main_menu.tscn").instantiate()
		root.add_child(menu)
		for frame in 4: await process_frame
		menu._quit()
		print("QUIT_CONFIRMATION_TEST checks=%d failures=0 confirming=main" % checks)
		menu._quit_confirm.quit_button.pressed.emit()
