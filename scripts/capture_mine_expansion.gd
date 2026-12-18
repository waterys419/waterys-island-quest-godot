extends Node
const OUT="/home/waterys/tbots-dev/out/qgodot-shrine-mine-integrated-dec05/screenshots"
func _ready() -> void: call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	AudioManager._headless=true
	GameState.save_path="user://mine_capture.json"
	SettingsManager.set_config_path("user://mine_capture.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style="v2"
	SettingsManager.graphics_quality="high"
	var main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate=4
	GameState.join_waterys()
	for flag in ["LANTERN","EMBER","MINE_LIT","MELTED"]:GameState.flags[flag]=true
	for shot in [["mine_e",28,95,"01-frozen-entrance"],["mine_e",316,151,"02-frozen-workings"],["mine_b2",204,183,"03-pump-docks"],["mine_b2",316,327,"04-pump-bridges"],["mine_b3",228,71,"05-copper-galleries"],["mine_b3",508,375,"06-rail-depths"],["mine_depths",484,183,"07-ironworks"],["mine_depths",148,103,"08-foreman-hall"],["mine_e",124,104,"09-closed-ice-wall"],["mine_b2",204,183,"10-water-later"]]:
		if not OS.get_environment("MINE_CAPTURE_FILTER").is_empty() and OS.get_environment("MINE_CAPTURE_FILTER")!=shot[3]:continue
		if shot[3]=="09-closed-ice-wall":GameState.flags.erase("MELTED")
		else:GameState.flags["MELTED"]=true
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
	get_tree().quit()
