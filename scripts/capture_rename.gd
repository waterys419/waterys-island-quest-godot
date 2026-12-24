extends Node

const OUT := "/home/waterys/tbots-dev/out/qgodot-rename-dec08/screenshots"
var manifest: Array = []

func _ready() -> void:
	call_deferred("capture")

func frame(label: String, detail: String = "") -> void:
	for i in range(4):
		await get_tree().process_frame
	if "--validate-only" in OS.get_cmdline_user_args():
		manifest.append({"file": label + ".png", "detail": detail})
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	assert(img != null and not img.is_empty())
	assert(img.save_png(OUT + "/" + label + ".png") == OK)
	manifest.append({"file": label + ".png", "detail": detail})
	print("FRAME_OK ", label)

func width_of(box: Dictionary) -> float:
	var width := 0.0
	for line in box.lines:
		width = maxf(width, UiTheme.get_pixel_font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
	return width

func capture() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://rename_capture_save.json"
	SettingsManager.set_config_path("user://rename_capture_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "low"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	main.set_process(false)
	for key in ["ow_present", "ow_past", "ow_future"]:
		main.enter_world(key, Vector2(256, 224))
		main.world_view.set_process(false)
		main.world_view.cam_offset = Vector2(64, 112)
		main.world_view.queue_redraw()
		await frame(key + "-overview")
		for pad in main.world_view.map_data.pads:
			var rect: Rect2 = main.world_view._pad_rect_px(pad)
			var center := rect.get_center()
			main.world_view.cam_offset = Vector2(clampf(center.x - 192, 0, main.world_view.map_w * 8 - 384), clampf(center.y - 108, 0, main.world_view.map_h * 8 - 216))
			main.world_view.queue_redraw()
			await frame(key + "-" + str(pad.id), str(pad.label))
	main.enter_world("town_a", Vector2(112, 96))
	main.world_view.queue_redraw()
	main.travel_menu.open_travel()
	await frame("travel-menu")
	main.travel_menu.visible = false
	main.travel_menu.active = false
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rename_validation.json"))
	var boxes: Array = fixture.boxes
	boxes.sort_custom(func(a, b): return width_of(a) > width_of(b))
	var seen: Dictionary = {}
	var captured := 0
	for box in boxes:
		var text := " ".join(box.lines)
		var renamed := false
		for place in ["Turtle Town", "Turtle Town Woods", "Mossback Woods", "Shellstone Ruins", "King Bat's Grotto", "Frostcopper", "Tortuga Temple", "Snackwreck Beach", "Turtleberry Hollow", "Shellspire Temple", "Pearlscale Inlet", "Frostroot", "Ice Grotto"]:
			if place in text:
				renamed = true
		if not renamed:
			continue
		if seen.has(text):
			continue
		seen[text] = true
		main.dialogue_box.start_dynamic(str(box.speaker), box.lines)
		main.dialogue_box.advance()
		await frame("dialogue-%02d" % captured, str(box.source) + ": " + text)
		captured += 1
		if captured == 8:
			break
	main.dialogue_box.visible = false
	main.dialogue_box.active = false
	main.start_menu.visible = true
	main.start_menu._refresh()
	var goals: Array = fixture.goals
	goals.sort_custom(func(a, b): return width_of({"lines": [a.line1, a.line2]}) > width_of({"lines": [b.line1, b.line2]}))
	for i in range(4):
		var goal: Dictionary = goals[i]
		var lines := UiTheme.wrap_display_lines([goal.line1, goal.line2], 292)
		if lines.size() > 2:
			lines = UiTheme.wrap_display_lines([goal.line1 + " " + goal.line2], 292)
		main.start_menu._goal_body_lbl.text = "\n".join(lines)
		await frame("goal-%02d" % i, str(goal))
	if "--validate-only" in OS.get_cmdline_user_args():
		print("RENAME_CAPTURE_DRYRUN_OK: ", manifest.size(), " frames planned; no screenshots")
	else:
		var file := FileAccess.open(OUT + "/manifest.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(manifest, "  "))
		print("RENAME_RENDER_OK: ", manifest.size(), " frames")
	get_tree().quit()
