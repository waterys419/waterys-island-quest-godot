extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/past-starter"
func _ready() -> void:
	call_deferred("capture")

func capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	AudioManager._headless = true # Render-only run uses Dummy audio; avoid starting WAV playback.
	GameState.save_path = "user://tea_exit_render_save.json"
	SettingsManager.set_config_path("user://tea_exit_render_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "low"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate = 4
	GameState.join_waterys()
	GameState.gate_open = true
	GameState.foe_down = true
	GameState.flags["RUINS_ARRIVAL"] = true
	main.enter_world("tea_house",Vector2(116,127))
	main.world_view.visible=true
	for shot in [["ow_past",268,319,"past-gate"],["ow_past",188,231,"village-icon"],["village_a",116,95,"village"],["village_a",28,95,"village-arrival"],["frozen_forest",156,95,"future-tree"]]:
		GameState.flags["FUT_ARRIVED"]=true
		GameState.flags["PAST_ARRIVED"]=true
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.paused=true
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		await _frame(shot[3])

	print("BATCH_C_FOREST_RENDER_OK")
	main.queue_free()
	await get_tree().process_frame
	get_tree().call_deferred("quit")

func _frame(name: String) -> void:
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image=get_viewport().get_texture().get_image()
	assert(img != null and not img.is_empty())
	img.save_png(OUT+"/"+name+".png")
	print("FRAME_OK ",name," ",img.get_size())
