class_name ChoiceMenu
extends Control
## Shared source dialogue choices. Cancel closes without granting a reward.
signal chosen(tag: String, index: int)
var active := false
var tag := ""
var selected := 0
var options: Array = []
var title: Label
var rows: Array[Label] = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var panel := Panel.new()
	panel.position = Vector2(64, 48)
	panel.size = Vector2(256, 148)
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(panel)
	title = UiTheme.make_label("", 8, UiTheme.COL_GOLD)
	title.position = Vector2(12, 10)
	panel.add_child(title)
	for i in range(4):
		var row := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		row.position = Vector2(14, 38 + i * 23)
		panel.add_child(row)
		rows.append(row)

func open_choice(prompt: String, choices: Array, action: String, initial := 0) -> void:
	assert(choices.size() > 0 and choices.size() <= rows.size())
	tag = action
	options = choices
	selected = clampi(initial, 0, choices.size() - 1)
	title.text = prompt
	active = true
	visible = true
	_refresh()

func choose(index: int) -> void:
	if not active or index < -1 or index >= options.size():
		return
	active = false
	visible = false
	chosen.emit(tag, index)

func _refresh() -> void:
	for i in range(rows.size()):
		rows[i].text = (("> " if i == selected else "  ") + str(options[i])) if i < options.size() else ""
		rows[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if i == selected else UiTheme.COL_TEXT)

func handle_input() -> bool:
	if not active:
		return false
	if Input.is_action_just_pressed("move_up"):
		selected = maxi(0, selected - 1)
		_refresh()
	elif Input.is_action_just_pressed("move_down"):
		selected = mini(options.size() - 1, selected + 1)
		_refresh()
	elif Input.is_action_just_pressed("confirm"):
		choose(selected)
	elif Input.is_action_just_pressed("cancel"):
		choose(-1)
	return true
