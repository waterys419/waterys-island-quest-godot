class_name SaveSlots
extends Control

enum Purpose { LOAD, NEW, SAVE }
signal chosen(slot: int)
signal cancelled

var purpose := Purpose.LOAD
var selected := 1
var confirming := false
var overwrite := false
var _panel: Panel
var _heading: Label
var _rows: Array[Panel] = []
var _names: Array[Label] = []
var _areas: Array[Label] = []
var _dates: Array[Label] = []
var _times: Array[Label] = []
var _question: Label
var _answers: Array[Label] = []
var _info: Array[Dictionary] = []


func _label(parent: Control, at: Vector2, width: float) -> Label:
	var label := UiTheme.make_label("", 8)
	label.position = at
	label.size = Vector2(width, 13)
	label.clip_text = true
	parent.add_child(label)
	return label


func _ready() -> void:
	hide()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.1, 0.75)
	add_child(dim)
	_panel = Panel.new()
	_panel.size = Vector2(324, 166)
	_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(_panel)
	_heading = _label(_panel, Vector2(14, 9), 296)
	_heading.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	for i in range(GameState.SLOT_COUNT):
		var row := Panel.new()
		row.position = Vector2(10, 26 + i * 37)
		row.size = Vector2(304, 34)
		var bg := StyleBoxFlat.new()
		bg.set_border_width_all(1)
		bg.set_corner_radius_all(3)
		row.add_theme_stylebox_override("panel", bg)
		_panel.add_child(row)
		_rows.append(row)
		_names.append(_label(row, Vector2(7, 5), 186))
		_areas.append(_label(row, Vector2(30, 18), 211))
		_dates.append(_label(row, Vector2(204, 5), 92))
		_times.append(_label(row, Vector2(244, 18), 52))
		_dates[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_times[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for label in [_areas[i], _dates[i], _times[i]]:
			label.add_theme_color_override("font_color", UiTheme.COL_MUTED)
	_question = _label(_panel, Vector2(14, 143), 194)
	_answers.append(_label(_panel, Vector2(220, 143), 40))
	_answers.append(_label(_panel, Vector2(268, 143), 44))
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	if not is_inside_tree():
		return
	size = get_viewport().get_visible_rect().size / 2.0
	get_child(0).size = size
	_panel.position = ((size - _panel.size) / 2.0).floor()


func open(action: Purpose) -> void:
	purpose = action
	selected = GameState.active_slot
	confirming = false
	overwrite = false
	_info.clear()
	for slot in range(1, GameState.SLOT_COUNT + 1):
		_info.append(GameState.slot_summary(slot))
	for i in range(_info.size()):
		if (action == Purpose.NEW and _info[i].is_empty()) or (action == Purpose.LOAD and _info[selected-1].get("name", "") == "" and _info[i].has("name")):
			selected = i + 1
			break
	_layout()
	_refresh()
	show()


func _refresh() -> void:
	_heading.text = ["CONTINUE", "NEW GAME", "SAVE GAME"][purpose]
	for i in range(_info.size()):
		var data := _info[i]
		var focused := i + 1 == selected
		var bg := _rows[i].get_theme_stylebox("panel") as StyleBoxFlat
		bg.border_color = UiTheme.COL_GOLD if focused else Color("456699")
		bg.bg_color = Color("1b426d") if focused else Color("101e40")
		var name_text := "Empty" if data.is_empty() else "Unreadable"
		if data.has("name"):
			name_text = "%s   Lv %d" % [data.name, data.level]
		_names[i].text = "%s%d  %s" % [">" if focused else " ", i+1, name_text]
		_names[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if focused else UiTheme.COL_TEXT)
		_areas[i].text = str(data.get("area", ""))
		_dates[i].text = str(data.get("date", ""))
		_times[i].text = str(data.get("time", ""))
	_question.text = "Overwrite slot %d?" % selected if confirming else ""
	for i in range(2):
		var focused := i == int(overwrite)
		_answers[i].visible = confirming
		_answers[i].text = (">" if focused else " ") + ["No", "Yes"][i]
		_answers[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if focused else UiTheme.COL_TEXT)


func fail(message: String) -> void:
	confirming = false
	_refresh()
	_question.text = message


func move(direction: int) -> void:
	if confirming:
		overwrite = direction > 0
	else:
		selected = wrapi(selected + direction, 1, GameState.SLOT_COUNT + 1)
	AudioManager.play_sfx("move")
	_refresh()


func back() -> void:
	AudioManager.play_sfx("cancel")
	if confirming:
		confirming = false
		_refresh()
	else:
		hide()
		cancelled.emit()


func accept() -> void:
	if confirming and not overwrite:
		back()
		return
	if purpose == Purpose.LOAD:
		if not _info[selected-1].has("name"):
			fail("Empty slot" if _info[selected-1].is_empty() else "Cannot load slot")
			return
	elif not confirming and FileAccess.file_exists(GameState.slot_path(selected)):
		confirming = true
		overwrite = false
		_refresh()
		return
	AudioManager.play_sfx("confirm")
	chosen.emit(selected)


func handle_input() -> void:
	if Input.is_action_just_pressed("cancel"):
		back()
	elif Input.is_action_just_pressed("move_up") or Input.is_action_just_pressed("move_left"):
		move(-1)
	elif Input.is_action_just_pressed("move_down") or Input.is_action_just_pressed("move_right"):
		move(1)
	elif Input.is_action_just_pressed("confirm"):
		accept()
