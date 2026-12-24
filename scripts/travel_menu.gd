class_name TravelMenu
extends Control
## Tortuga waystone travel picker opened from Turtle Town's carved stone X pad once Coast/Tuck paths unlock.

signal destination_chosen(map_id: String, spawn_px: Vector2)
signal cancelled

const DESTS := [
	{"id": "coast_g",  "label": "Snackwreck Beach (South-West)", "spawn": Vector2(16, 96)},
	{"id": "cave_d",   "label": "King Bat's Grotto (North-West)",  "spawn": Vector2(32, 96)},
	{"id": "shrine_f", "label": "Tortuga Temple (North)",     "spawn": Vector2(32, 96)},
	{"id": "mine_e",   "label": "Frostcopper Mine (North-East)",  "spawn": Vector2(32, 96)},
	{"id": "",         "label": "Stay in Turtle Town",       "spawn": Vector2(-1, -1)},
]
## The waystone Old Mossback leaves once he is calm (flag MOSS_GIANT), listed before "Stay".
const MOSS_WAYSTONE := {"id": "mossback_f1", "label": "Mossback Woods (North-East)", "spawn": Vector2(268, 358)}

var active: bool = false
var sel: int = 0
var _row_lbls: Array[Label] = []
var _dests: Array = DESTS.duplicate()


## The destinations open right now.
static func dests() -> Array:
	var out: Array = DESTS.duplicate()
	if GameState.flags.has("MOSS_GIANT"):
		out.insert(out.size() - 1, MOSS_WAYSTONE)
	return out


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

	var title := UiTheme.make_label("TRAVEL - TORTUGA", 8, UiTheme.COL_GOLD)
	title.position = Vector2(12, 8)
	panel.add_child(title)

	var sep := ColorRect.new()
	sep.position = Vector2(10, 24)
	sep.size = Vector2(292, 1)
	sep.color = Color("#8fb0f0", 0.55)
	panel.add_child(sep)

	for i in range(DESTS.size() + 1):
		var lbl := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		lbl.position = Vector2(14, 30 + i * 18)
		lbl.size = Vector2(284, 14)
		panel.add_child(lbl)
		_row_lbls.append(lbl)

	var foot := UiTheme.make_label("Confirm: travel   Cancel: stay", 8, UiTheme.COL_MUTED)
	foot.position = Vector2(12, 126)
	panel.add_child(foot)


func open_travel() -> void:
	_dests = dests()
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
	_dests = dests()
	for i in range(_dests.size()):
		if str(_dests[i]["id"]) == map_id:
			sel = i
			_refresh()
			return


func confirm_selection() -> void:
	if not active:
		return
	var d: Dictionary = _dests[clampi(sel, 0, _dests.size() - 1)]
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
	var step := 18 if _dests.size() <= DESTS.size() else 16
	for i in range(_row_lbls.size()):
		_row_lbls[i].visible = i < _dests.size()
		_row_lbls[i].position.y = 30 + i * step
		if i >= _dests.size():
			continue
		var is_sel := (i == sel)
		_row_lbls[i].text = ("%s%s" % ["> " if is_sel else "  ", str(_dests[i]["label"])])
		_row_lbls[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if is_sel else UiTheme.COL_TEXT)


func handle_input() -> bool:
	if not active:
		return false
	if Input.is_action_just_pressed("move_up") and sel > 0:
		sel -= 1
		AudioManager.play_sfx("move")
		_refresh()
	elif Input.is_action_just_pressed("move_down") and sel + 1 < _dests.size():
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
