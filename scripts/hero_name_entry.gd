class_name HeroNameEntry
extends Control

signal submitted(hero_name: String)
signal cancelled
var entry: LineEdit
var message: Label
var title: Label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.1, 0.8)
	add_child(dim)
	var panel := Panel.new()
	panel.position = Vector2(36, 40)
	panel.size = Vector2(312, 136)
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(panel)
	title = UiTheme.make_label("Name your hero", 10, UiTheme.COL_GOLD)
	title.position = Vector2(16, 12)
	panel.add_child(title)
	entry = LineEdit.new()
	entry.position = Vector2(16, 34)
	entry.size = Vector2(280, 25)
	entry.max_length = GameState.HERO_NAME_LIMIT
	entry.add_theme_font_override("font", UiTheme.get_pixel_font())
	entry.add_theme_font_size_override("font_size", 8)
	entry.text_submitted.connect(func(_text): submit())
	panel.add_child(entry)
	message = UiTheme.make_label("7 letters/numbers; spaces, ' and - allowed.", 8, UiTheme.COL_MUTED)
	message.position = Vector2(16, 65)
	panel.add_child(message)
	var blank := UiTheme.make_label("Blank uses your class name. Esc: cancel.", 8, UiTheme.COL_MUTED)
	blank.position = Vector2(16, 80)
	panel.add_child(blank)
	for i in range(2):
		var button := Button.new()
		button.text = "Confirm" if i == 0 else "Cancel"
		button.position = Vector2(16 + i * 144, 100)
		button.size = Vector2(136, 25)
		button.add_theme_font_override("font", UiTheme.get_pixel_font())
		button.add_theme_font_size_override("font_size", 8)
		if i == 0:
			button.pressed.connect(submit)
		else:
			button.pressed.connect(func(): cancelled.emit())
		panel.add_child(button)

func open_name(value: String, fallback: String) -> void:
	title.text = "Name your hero"
	entry.text = value
	entry.placeholder_text = fallback
	message.text = "7 letters/numbers; spaces, ' and - allowed."
	visible = true
	entry.grab_focus()
	entry.select_all()

func submit() -> void:
	var value := entry.text.strip_edges()
	if value != GameState.clean_hero_name(value):
		message.text = "Use letters, numbers, spaces, ' or - only."
		return
	submitted.emit(value)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	# X, Z, Space and WASD are text here, not the world's action bindings.
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancelled.emit()
