extends RefCounted
## Debug Room picker for the Mossback Woods test: one row per floor.
const FLOORS := 5
var floor_no := 1


func map_id() -> String:
	return "mossback_f%d" % floor_no


func change(direction: int) -> void:
	floor_no = 1 + posmod(floor_no - 1 + direction, FLOORS)


func draw(menu: StartMenu) -> void:
	menu._goal_title_lbl.text = "MOSSBACK WOODS TEST"
	menu._goal_body_lbl.text = "Each warp resets the test.\nLeave Test restores your game."
	menu._sub_title_lbl.text = "Choose a floor"
	for i in FLOORS:
		var place := str(DataStore.get_map("mossback_f%d" % (i + 1)).get("subtitle", "")).get_slice(" · ", 0)
		var picked := i + 1 == floor_no
		menu._set_row(i, "%sF%d  %s" % ["> " if picked else "  ", i + 1, place], UiTheme.COL_GOLD if picked else UiTheme.COL_TEXT)
	menu._set_row(5, "Your party levels up to match.", UiTheme.COL_MUTED)
	menu._sub_detail_lbl.text = "Up/Down: change    Confirm: warp"
