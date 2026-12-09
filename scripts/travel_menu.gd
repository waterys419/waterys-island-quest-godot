class_name TravelMenu
extends Control
## Present Island waystone travel picker opened from Turtle Town's carved stone X pad once Coast/Tuck paths unlock.

signal destination_chosen(map_id: String, spawn_px: Vector2)
signal cancelled

const DESTS := [
	{"id": "coast_g",  "label": "Snackwreck Beach (South-West)", "spawn": Vector2(16, 96)},
	{"id": "cave_d",   "label": "King Bat's Grotto (North-West)",  "spawn": Vector2(32, 96)},
	{"id": "shrine_f", "label": "Tortuga Temple (North)",     "spawn": Vector2(32, 96)},
	{"id": "mine_e",   "label": "Frostcopper Mine (North-East)",  "spawn": Vector2(32, 96)},
	{"id": "",         "label": "Stay in Turtle Town",       "spawn": Vector2(-1, -1)},
]

var active: bool = false
var sel: int = 0
var _row_lbls: Array[Label] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.10, 0.55)
	add_child(dim)

	var panel := Panel.new()
	panel.position = Vector2(36, 34)
	panel.size = Vector2(312, 146)
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(panel)

	var title := UiTheme.make_label("TRAVEL — PRESENT ISLAND", 8, UiTheme.COL_GOLD)
	title.position = Vector2(12, 8)
	panel.add_child(title)

	var sep := ColorRect.new()
	sep.position = Vector2(10, 24)
	sep.size = Vector2(292, 1)
	sep.color = Color("#8fb0f0", 0.55)
	panel.add_child(sep)

	for i in range(DESTS.size()):
		var lbl := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		lbl.position = Vector2(14, 30 + i * 18)
		lbl.size = Vector2(284, 14)
		panel.add_child(lbl)
		_row_lbls.append(lbl)

	var foot := UiTheme.make_label("Confirm: travel   Cancel: stay", 8, UiTheme.COL_MUTED)
	foot.position = Vector2(12, 126)
	panel.add_child(foot)


func open_travel() -> void:
	sel = 0
	# Pre-highlight the current objective destination for smooth play!
	if GameState.gamersnacks_joined:
		if not GameState.flags.has("LANTERN"):
			sel = 1 # King Bat's Grotto
		elif not GameState.flags.has("EMBER"):
			sel = 2 # Tortuga Temple
		elif not GameState.flags.has("FOREMAN"):
			sel = 3 # Frostcopper Mine
	active = true
	visible = true
	AudioManager.play_sfx("confirm")
	_refresh()


func select_by_map_id(map_id: String) -> void:
	for i in range(DESTS.size()):
		if str(DESTS[i]["id"]) == map_id:
			sel = i
			_refresh()
			return


func confirm_selection() -> void:
	if not active:
		return
	var d: Dictionary = DESTS[clampi(sel, 0, DESTS.size() - 1)]
	var target_id := str(d["id"])
	active = false
	visible = false
	if target_id.is_empty():
		AudioManager.play_sfx("cancel")
		cancelled.emit()
	else:
		AudioManager.play_sfx("door")
		destination_chosen.emit(target_id, d["spawn"])


func _refresh() -> void:
	for i in range(DESTS.size()):
		var is_sel := (i == sel)
		_row_lbls[i].text = ("%s%s" % ["> " if is_sel else "  ", str(DESTS[i]["label"])])
		_row_lbls[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if is_sel else UiTheme.COL_TEXT)


func handle_input() -> bool:
	if not active:
		return false
	if Input.is_action_just_pressed("move_up") and sel > 0:
		sel -= 1
		AudioManager.play_sfx("move")
		_refresh()
	elif Input.is_action_just_pressed("move_down") and sel + 1 < DESTS.size():
		sel += 1
		AudioManager.play_sfx("move")
		_refresh()
	elif Input.is_action_just_pressed("confirm"):
		confirm_selection()
	elif Input.is_action_just_pressed("cancel"):
		active = false
		visible = false
		AudioManager.play_sfx("cancel")
		cancelled.emit()
	return true
