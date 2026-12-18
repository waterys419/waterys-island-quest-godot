extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/past-ending"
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
	for shot in [["hollow_b2",124,191,"b2-closed"],["hollow_b3",124,120,"b3-root-floor"]]:
		GameState.flags["FUT_ARRIVED"]=true
		GameState.flags["PAST_ARRIVED"]=true
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.paused=true
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		await _frame(shot[3])

	GameState.flags["RIDDLE"]=true
	GameState.flags["ROOTGATE"]=true
	main.enter_world("hollow_b2",Vector2(164,95))
	main.world_view.paused=true
	await _frame("b2-open")
	main.enter_world("hollow_b3",Vector2(124,95))
	main._begin_boss_from_map("founder")
	main.battle_view.set_process(false)
	main.battle_view.anim_t=0
	await _frame("founder-battle")
	main.battle_view.foes[0].flash=99
	main.battle_view.queue_redraw()
	await _frame("founder-hit")
	main.battle_view.foes[0].hp=0
	main.battle_view._after_ally()
	main.battle_view.step_confirm()
	await _frame("winter-root-battle")
	main.battle_view.foes[0].flash=99
	main.battle_view.queue_redraw()
	await _frame("winter-root-hit")
	main.battle_view.active=false
	main.enter_world("village_a",Vector2(124,119))
	main._on_dialogue_finished("past_end")
	await _frame("source-ending-card")
	main._close_finale()
	await _frame("keep-playing")
	print("PAST_ENDING_RENDER_OK")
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
