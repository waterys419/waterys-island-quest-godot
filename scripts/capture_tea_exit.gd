extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/tea-exit-render"
func _ready() -> void:
	call_deferred("capture")

func capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	AudioManager._headless = true # Render-only run uses Dummy audio; avoid starting WAV playback.
	GameState.save_path = "user://tea_exit_render_save.json"
	SettingsManager.set_config_path("user://tea_exit_render_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "high"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate = 4
	GameState.join_waterys()
	GameState.gate_open = true
	GameState.foe_down = true
	GameState.flags["RUINS_ARRIVAL"] = true
	var shots := [["tea_house",116,127,"idle"], ["tea_house",116,135,"highlight"]]
	for shot in shots:
		main.enter_world(shot[0], Vector2(shot[1], shot[2]))
		main.world_view.paused = true
		main.world_view.anim_t = 0.0
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		for i in range(4): await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			push_error("TEA_EXIT_EMPTY_FRAME")
			get_tree().quit(1)
			return
		img.save_png(OUT + "/" + shot[3] + ".png")
		print("FRAME_OK ", shot[3], " ", img.get_size())
	print("TEA_EXIT_RENDER_OK")
	main.queue_free()
	await get_tree().process_frame
	get_tree().call_deferred("quit")
