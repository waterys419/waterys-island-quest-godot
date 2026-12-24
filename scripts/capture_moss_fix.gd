extends "res://scripts/test_mossback.gd"
## Screenshots of the playtest fixes: MOSS_SHOTS=<dir> (private display only).

func snap(id: String) -> void:
	w.queue_redraw()
	for i in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(OS.get_environment("MOSS_SHOTS") + "/fix-" + id + ".png") == OK, id)


func at(map_id: String, x: int, y: int, breath := 0, inhale := true, t := 1.5) -> void:
	if GameState.map_id != map_id: main.enter_world(map_id, Vector2(x * 8 - 4, y * 8 - 10))
	GameState.px = x * 8 - 4
	GameState.py = y * 8 - 10
	GameState.reset_trail()
	w.moss.set_phase(breath, inhale, t)
	w._update_camera()
	for tx in range(maxi(0, x - 20), x + 20): w._fog.visit(Vector2i(tx, y))
	w._fog.visit(Vector2i(x, y))


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://moss_fix_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	GameState.new_game(0, false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	for f in ["MOSS_OPEN", "MOSS_INSIDE", "FOUNDER"]: GameState.flags[f] = true
	at("mossback_f1", 11, 18)
	await snap("f1-north-gap")
	at("mossback_f1", 42, 33, 2, false)
	await snap("f1-spiral-sunk")
	at("mossback_f1", 42, 29, 3, true)
	await snap("f1-spiral-up")
	for k in [["closed", 0, false, 1.5], ["parting", 0, true, 0.2], ["open", 0, true, 1.5]]:
		at("mossback_f2", 16, 42, k[1], k[2], k[3])
		await snap("f2-fern-" + k[0])
	at("mossback_f2", 16, 42, 3, true, 2.0)
	await snap("f2-fern-long")
	at("mossback_f2", 24, 41, 3, true, 2.0)
	await snap("f2-fern-inside")
	at("mossback_f2", 10, 17, 0, true, 2.0)
	await snap("f2-fern-west")
	at("mossback_f2", 10, 17, 0, false, 2.0)
	await snap("f2-fern-west-closed")
	at("mossback_f1", 40, 32, 0, false)
	GameState.face = 1
	main.process_mode = Node.PROCESS_MODE_INHERIT
	w.process_mode = Node.PROCESS_MODE_DISABLED
	w.try_interact()
	for i in 90: await get_tree().process_frame
	await snap("f1-spiral-sign")
	main.dialogue_box.advance()
	for i in 90:
		if main.dialogue_box.active: main.dialogue_box.advance()
		await get_tree().process_frame
	at("mossback_f1", 34, 32, 0, false)
	GameState.face = 1
	w.try_interact()
	for i in 90: await get_tree().process_frame
	await snap("f1-examine-seam")
	get_tree().quit()
