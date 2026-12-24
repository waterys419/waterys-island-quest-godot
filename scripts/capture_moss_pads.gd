extends "res://scripts/capture_moss_fix.gd"
## Every arrival, exit and ladder in Mossback Woods: MOSS_SHOTS=<dir> MOSS_TAG=<prefix> (private display only).

func snap(id: String) -> void:
	w.queue_redraw()
	for i in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(OS.get_environment("MOSS_SHOTS") + "/" + OS.get_environment("MOSS_TAG") + id + ".png") == OK, id)


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://moss_pads_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	GameState.new_game(0, false)
	for f in ["MOSS_OPEN", "MOSS_INSIDE", "FOUNDER", "MOSS_BORER"]: GameState.flags[f] = true
	GameState.join_waterys()
	GameState.join_gamersnacks()
	at("mossback_f2", 26, 32, 1, true)
	w.moss._bump(w, Vector2i(0, 1))
	w.moss.say("The ferns are clenched shut. Wait for the long breath...", 4.0)
	await snap("f2-shut")
	w.moss.toast_time = 0.0
	at("mossback_f2", 26, 32, 2, false, 2.4)
	await snap("f2-warning")
	at("mossback_f2", 26, 32, 3, true, 0.3)
	await snap("f2-opening")
	at("mossback_f2", 26, 33, 3, true, 1.0)
	w.moss.say("The long breath! The ferns open wide. Go!", 3.0)
	await snap("f2-open")
	w.moss.toast_time = 0.0
	at("mossback_f1", 42, 33, 2, false, 2.4)
	await snap("f1-spiral-warning")
	for n in range(1, 6):
		for p in DataStore.get_map("mossback_f%d" % n).pads:
			at("mossback_f%d" % n, int(p.rect_tiles[0]) + 1, int(p.rect_tiles[1]) + (-2 if p.id == "moss_f1_exit" else 3), 0, false)
			await snap(str(p.id))
	get_tree().quit()
