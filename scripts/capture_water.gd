extends Node
## Every kind of water in the game at fixed spots: WATER_SHOTS=<prefix path> (private display only).

const SPOTS := [
	["coast_g", 19, 13, "", 0, "beach"], ["coast_g", 19, 13, "rain", 0, "beach-rain"], ["coast_g", 19, 13, "storm", 0, "beach-storm"],
	["past_cove", 19, 15, "", 0, "past-cove"], ["frozen_coast", 19, 14, "", 0, "frozen-coast"],
	["ow_present", 8, 8, "", 0, "ow-present"], ["ow_present", 40, 28, "", 0, "ow-present-lake"], ["ow_past", 8, 8, "", 0, "ow-past"], ["ow_future", 8, 8, "", 0, "ow-future"],
	["town_a", 7, 17, "", 0, "town-pond"], ["village_a", 12, 20, "", 0, "village-pond"], ["old_forest", 23, 10, "", 0, "forest-pond"],
	["mossback_f1", 34, 45, "", 0, "mossback-sea"], ["secret_island", 46, 50, "", 0, "secret-dock"],
	["cave_d_b2", 80, 42, "", 0, "cave"], ["mine_b2", 48, 42, "", 0, "mine"], ["shrine_f_b2", 43, 49, "", 0, "shrine"], ["locked_shrine_b2", 38, 27, "", 0, "reliquary"],
	["spire_f11", 24, 16, "", 0, "spire-past"], ["spire_f11", 24, 16, "", 1, "spire-present"], ["spire_f11", 24, 16, "", 2, "spire-future"]]


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://capture_water.json"
	SettingsManager.set_config_path("user://capture_water.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "high"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 2: await get_tree().process_frame
	GameState.new_game(0, false)
	GameState.join_waterys(3)
	for f in ["GULLS", "MOSS_OPEN", "MOSS_INSIDE", "FOUNDER", "ISLE_LANDED"]: GameState.flags[f] = true
	var w = main.world_view
	var only := OS.get_environment("WATER_ONLY")
	for s: Array in SPOTS:
		if only != "" and not str(s[5]).contains(only): continue
		main.enter_world(s[0], Vector2(int(s[1]) * 8, int(s[2]) * 8))
		main.dialogue_box.active = false
		main.dialogue_box.visible = false
		w.paused = true
		if w.map_data.has("spire_floor"): GameState.spire.era = int(s[4])
		w.ambient.clock_override = 720.0
		if s[3] == "": w.ambient.weather.stop(true)
		else: w.ambient.weather.start(s[3], true)
		GameState.px = int(s[1]) * 8
		GameState.py = int(s[2]) * 8
		for i in 4:
			w.anim_t = 2.0
			if w.map_data.has("mossback_floor"): w.moss.clock = 2.0
			w._update_camera()
			w.queue_redraw()
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("WATER_SHOTS") + str(s[5]) + ".png")
	get_tree().quit()
