extends Node
const OUT="/home/waterys/tbots-dev/out/qgodot-cave-polish-dec05/screenshots"
func _ready() -> void: call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	AudioManager._headless=true
	GameState.save_path="user://cave_capture.json"
	SettingsManager.set_config_path("user://cave_capture.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style="v2"
	SettingsManager.graphics_quality="high"
	var main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate=4
	GameState.join_waterys()
	for shot in [["cave_d",28,95,"01-entrance"],["cave_d",472,307,"02-entrance-depths"],["cave_d_b2",88,51,"03-flooded-galleries"],["cave_d_b2",280,291,"04-water-bridges"],["cave_d_b3",440,67,"05-crystal-passages"],["cave_d_b3",264,355,"06-crystal-depths"],["cave_d_b4",88,355,"07-roost-approach"],["cave_d_b4",456,95,"08-king-bat-roost"],["cave_d",108,367,"09-guarded-descent"],["cave_d_b2",280,291,"10-water-later"]]:
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.visible=true
		main.world_view.paused=true
		main.world_view.anim_t=4.2 if shot[3]=="10-water-later" else 1.2
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		for i in range(4):await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img=get_viewport().get_texture().get_image()
		assert(img!=null and not img.is_empty())
		assert(img.save_png(OUT+"/"+shot[3]+".png")==OK)
		print("CAPTURE_OK ",shot[3])
	main._on_menu_settings_requested()
	main.settings_menu.select_row_by_key("invincible")
	main.settings_menu.step_confirm()
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT+"/11-debug-settings.png")
	main.settings_menu.select_row_by_key("infinite_en")
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT+"/13-debug-options.png")
	main.settings_menu.close_settings()
	main.start_menu.close_menu()
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT+"/12-god-mode.png")
	GameState.set_god_mode(false)
	main.god_tag.visible=false
	main.enter_world("cave_d_b4",Vector2(456,95))
	main._on_start_battle("kingbat",254,Vector2.ZERO,["kingbat","bat"])
	main.battle_view.set_process(false)
	main.battle_view.b_turn=1
	main.battle_view.enemy_turn_pos=0
	main.battle_view._enemy_act()
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT+"/14-sonic-warning.png")
	main.battle_view.b_turn=3
	main.battle_view._enemy_act()
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT+"/15-helper-bats.png")
	get_tree().quit()
