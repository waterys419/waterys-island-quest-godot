extends Node

var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	AudioManager._headless = true
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rename_validation.json"))
	var dialogue := DialogueBox.new()
	add_child(dialogue)
	var font := UiTheme.get_pixel_font()
	var pages := 0
	for box in fixture.boxes:
		dialogue.start_dynamic(str(box.speaker), box.lines)
		for page in dialogue._boxes:
			pages += 1
			check(page.lines.size() <= 3, "Too many dialogue lines: " + box.source)
			check(font.get_string_size(str(page.speaker).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= 290, "Speaker overflow: " + str(page.speaker))
			for line in page.lines:
				check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= 300, "Dialogue overflow: " + line)
			check(font.get_multiline_string_size("\n".join(page.lines), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).y <= 38, "Dialogue height: " + box.source)
	for goal in fixture.goals:
		var lines := UiTheme.wrap_display_lines([goal.line1, goal.line2], 292)
		if lines.size() > 2:
			lines = UiTheme.wrap_display_lines([goal.line1 + " " + goal.line2], 292)
		check(lines.size() <= 2, "Goal too tall: " + str(goal))
		check(font.get_multiline_string_size("\n".join(lines), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).y <= 25, "Goal height: " + str(goal))
	for dest in TravelMenu.DESTS:
		check(font.get_string_size("> " + dest.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= 284, "Travel overflow: " + dest.label)
	var world := WorldView.new()
	add_child(world)
	for key in ["ow_present", "ow_past", "ow_future"]:
		world.map_data = DataStore.get_map(key)
		var rectangles: Array[Rect2] = []
		for pad in world.map_data.pads:
			var rect := world.overworld_label_rect(pad)
			for previous in rectangles:
				check(not rect.intersects(previous), "Overlapping labels on " + key)
			rectangles.append(rect)
			check(rect.position.x >= 0 and rect.end.x <= float(world.map_data.width) * 16, "Label outside map: " + pad.label)
		print("LABELS_OK ", key, " ", rectangles.size())
	check(DataStore.get_map("village_a").name == "Turtleberry Hollow", "Past town name")
	check(DataStore.get_map("mine_depths").name == "Frostcopper Depths", "Mine depths name")
	check(DataStore.get_map("ice_cave").name == "Ice Grotto", "Ice cave name")
	if failures.is_empty():
		print("RENAME_LAYOUT_OK: ", fixture.boxes.size(), " boxes / ", pages, " pages, ", fixture.goals.size(), " goals, travel and all overworld labels")
	get_tree().quit(0 if failures.is_empty() else 1)
