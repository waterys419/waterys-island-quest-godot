extends Node
## Off-screen validation only; launch on a private virtual display, never the desktop.
## Captures outdoor maps with the ambient layer (clouds, birds, water life) for review.
const OUT := "/home/waterys/tbots-dev/out/ambient"

func _ready() -> void:
	call_deferred("capture")

func capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	AudioManager._headless = true
	GameState.save_path = "user://ambient_render_save.json"
	SettingsManager.set_config_path("user://ambient_render_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate = 4
	GameState.join_waterys()
	GameState.gate_open = true
	GameState.foe_down = true
	for f in ["RUINS_ARRIVAL", "FUT_ARRIVED", "PAST_ARRIVED", "PORTAL"]: GameState.flags[f] = true
	for shot in [["ow_present", 188, 231, "1-present-island"], ["coast_g", 150, 110, "2-snackwreck-beach"], ["town_a", 120, 194, "3-turtle-town"],
			["forest_b", 128, 110, "4-mossback-woods"], ["ow_future", 268, 319, "5-future-island"], ["past_cove", 120, 110, "6-pearlscale-inlet"]]:
		for off in ([false, true] if shot[0] in ["ow_present", "past_cove"] else [false]):
			SettingsManager.ambient_effects = not off
			main.enter_world(shot[0], Vector2(shot[1], shot[2]))
			var wv = main.world_view
			wv.paused = true
			wv._update_camera()
			var amb: AmbientLayer = wv.ambient
			amb.configure(shot[0], wv.map_data, wv.rows, 11)
			amb.step(18.0)                 # let clouds and gulls settle into a natural spread
			if str(amb.cfg.get("flock", "")) != "":
				amb.spawn_flock()
				for i in 60:                   # bring the flock into view
					amb.step(0.1)
					var seen := false
					for b in amb.flock_birds:
						if b.alive and Rect2(amb.cam + Vector2(90, 40), Vector2(200, 130)).has_point(b.pos): seen = true
					if seen: break
			if amb.cfg.get("cloud_bodies", false) and not amb.clouds.is_empty():
				# show one wispy body in open country (screen lower right), the rest wherever the wind left them
				var c0: Dictionary = amb.clouds[0]
				var best := Vector2(230, 128)
				var found := false
				var cands := []
				for sy in range(0, 150, 6):
					for sx in range(0, 250, 6):
						cands.append(Vector2(sx, sy))
				cands.sort_custom(func(a, b): return a.distance_to(Vector2(120, 70)) < b.distance_to(Vector2(120, 70)))
				for cand in cands:
					c0.s = cand   # screen-space cloud position (weather cloud model)
					if amb.cloud_clear_target(c0) == 1.0:
						best = cand
						found = true
						break
				c0.s = best
				c0.fade = amb.cloud_clear_target(c0)
				print("CLOUD_AT ", best, " clear=", found)
			amb.set_process(false)             # freeze for a sharp still
			var on_screen := []
			for b in amb.flock_birds + amb.gulls + amb.butterflies:
				if b.alive:
					var bp: Vector2 = (b.pos if b.has("pos") else amb._gull_pos(b)) - amb.cam
					if Rect2(Vector2.ZERO, AmbientLayer.VIEW).has_point(bp): on_screen.append(bp.round())
			print("SHOT ", shot[3], " cam=", amb.cam, " active=", amb.active, " ", amb.counts(), " on_screen=", on_screen)
			wv.queue_redraw()
			amb.queue_redraw()
			await _frame(shot[3] + ("-ambient-off" if off else ""))
			amb.set_process(true)
	print("AMBIENT_RENDER_OK")
	main.queue_free()
	await get_tree().process_frame
	get_tree().call_deferred("quit")

func _frame(name: String) -> void:
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + name + ".png")
	print("FRAME_OK ", name, " ", img.get_size())
