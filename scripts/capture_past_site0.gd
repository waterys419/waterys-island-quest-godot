extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/past-site0"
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
	for shot in [["past_cave",124,95,"cave"],["past_shrine",124,95,"shrine"],["deep_hollow",124,95,"hollow-sealed"]]:
		GameState.flags["FUT_ARRIVED"]=true
		GameState.flags["PAST_ARRIVED"]=true
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.paused=true
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		await _frame(shot[3])

	GameState.flags["EXEC"]=true
	GameState.flags["CDOOR"]=true
	main.enter_world("deep_hollow",Vector2(212,39))
	main.world_view.paused=true
	main.world_view.queue_redraw()
	await _frame("hollow-open")
	for map_key in ["past_cave","past_shrine","deep_hollow"]:
		main.enter_world(map_key,Vector2(28,95))
		main._on_start_battle("root_crawler",254,Vector2.ZERO,["root_crawler","frost_seedling"])
		main.battle_view.set_process(false)
		main.battle_view.anim_t=0
		await _frame(map_key+"-battle")
		for foe in main.battle_view.foes: foe.flash=99
		main.battle_view.queue_redraw()
		await _frame(map_key+"-hit")
	print("PAST_SITE0_RENDER_OK")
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
