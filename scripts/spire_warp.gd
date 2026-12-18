extends RefCounted
## Pause-menu picker. Each wing has ten floors and every fifth floor has an arena.
enum Row { FLOOR, WING, ROOM, ERA }
var row := Row.FLOOR
var floor_no := 1
var arena := false
var era := SpireState.ERA_PRESENT


func map_id() -> String:
	return "spire_f%02d" % floor_no + ("_arena" if arena else "")


func _enabled(index: int) -> bool:
	match index:
		Row.ROOM: return floor_no % 5 == 0
		Row.ERA: return not DataStore.get_map(map_id()).get("era_locked", false)
	return true


func move(direction: int) -> void:
	row = posmod(row + direction, 4)
	while not _enabled(row):
		row = posmod(row + direction, 4)


func change(direction: int) -> void:
	match row:
		Row.FLOOR, Row.WING:
			var step := 10 if row == Row.WING else 1
			floor_no = 1 + posmod(floor_no - 1 + step * direction, 30)
			if floor_no % 5 != 0: arena = false
		Row.ROOM:
			arena = not arena
		Row.ERA:
			era = posmod(era + direction, 3)
	if not _enabled(Row.ERA): era = SpireState.ERA_PRESENT


func draw(menu: StartMenu) -> void:
	menu._goal_title_lbl.text = "SPIRE TEST"
	menu._goal_body_lbl.text = "Each warp resets the test.\nLeave Test restores your game."
	menu._sub_title_lbl.text = "Choose a starting point"
	var wing := (floor_no - 1) / 10
	var values := ["Floor   %02d" % floor_no, "Wing    " + ["I", "II", "III"][wing],
		"Room    " + ("Boss arena" if arena else "Floor entrance"),
		"Era     " + GameState.spire.era_name(era)]
	for i in values.size():
		var enabled := _enabled(i)
		var color := UiTheme.COL_TEXT if enabled else menu.COL_DISABLED
		var text := str(values[i])
		if not enabled:
			text += "  (fixed)"
		if i == row:
			text = "< " + text + " >"
			color = UiTheme.COL_GOLD
		menu._set_row(i, text, color)
	menu._set_row(4, str(DataStore.get_map(map_id()).name).replace(" — ", " - "), UiTheme.COL_ACCENT)
	menu._set_row(5, "Arenas every five floors.", UiTheme.COL_MUTED)
	menu._sub_detail_lbl.text = "Left/Right: change    Confirm: warp"
