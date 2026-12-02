extends MenuPage
## Shared quit page. Opening it never writes a save or exits the application.

signal cancelled
signal confirmed

var cancel_button: Button
var quit_button: Button

func _init(parent_label := "MAIN MENU", in_game := false) -> void:
	super("QUIT GAME?", parent_label)
	var message := "Progress since your last save will be lost." if in_game else "Quit to desktop?"
	var note := MenuStyle.text(message, MenuStyle.body_font(), 20, MenuStyle.TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add(note)
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	add(gap)
	cancel_button = MenuStyle.item("Cancel", func() -> void: cancelled.emit(), 26)
	add(cancel_button)
	quit_button = MenuStyle.item("Quit to desktop", func() -> void: confirmed.emit(), 22)
	add(quit_button)
	back_requested.connect(func() -> void: cancelled.emit())

func show_prompt() -> void:
	visible = true
	place()
	scroll.scroll_vertical = 0
	cancel_button.grab_focus.call_deferred()
