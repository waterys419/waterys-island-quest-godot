extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/past-temple-cove"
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
	for shot in [["past_temple",28,95,"temple-arrival"],["past_temple",124,39,"temple-altar"],["past_cove",28,95,"cove-arrival"],["past_cove",212,111,"cove-ship"]]:
		GameState.flags["FUT_ARRIVED"]=true
		GameState.flags["PAST_ARRIVED"]=true
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.paused=true
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		await _frame(shot[3])

	for shot in [["past_temple","frost_wraith","rimewisp","stone_sentinel"],["past_cove","first_mate_grudge","deckhand","reef_crab"],["old_forest","wild_boarlet"]]:
		main.enter_world(shot[0],Vector2(28,95))
		main._on_start_battle(shot[1],254,Vector2.ZERO,shot.slice(1))
		main.battle_view.set_process(false)
		main.battle_view.anim_t=0
		await _frame(str(shot[0])+"-battle")
		for foe in main.battle_view.foes: foe.flash=99
		main.battle_view.queue_redraw()
		await _frame(str(shot[0])+"-hit")
	print("PAST_TEMPLE_COVE_RENDER_OK")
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
