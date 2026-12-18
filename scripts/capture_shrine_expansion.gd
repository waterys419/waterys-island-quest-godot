extends Node
const OUT="/home/waterys/tbots-dev/out/qgodot-shrine-mine-integrated-dec05/screenshots"
func _ready() -> void:call_deferred("run")
func run() -> void:
	AudioManager._headless=true
	GameState.save_path="user://shrine_capture.json"
	SettingsManager.set_config_path("user://shrine_capture.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style="v2"
	SettingsManager.graphics_quality="high"
	var main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate=4
	GameState.join_waterys()
	GameState.flags["KINGBAT"]=true
	for shot in [["shrine_f",28,95,"01-stone-garden"],["shrine_f",288,307,"02-garden-chapels"],["shrine_f_b2",64,323,"03-reflecting-cloister"],["shrine_f_b2",256,195,"04-pool-crossing"],["shrine_f_b3",64,91,"05-reliquary"],["shrine_f_b3",344,219,"06-vaults"],["shrine_f_b4",64,323,"07-sanctum-approach"],["shrine_f_b4",496,107,"08-warden-altar"]]:
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.visible=true
		main.world_view.paused=true
		main.world_view.anim_t=1.2
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		for i in range(4):await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img=get_viewport().get_texture().get_image()
		assert(img.save_png(OUT+"/"+shot[3]+".png")==OK)
		print("CAPTURE_OK ",shot[3])
	get_tree().quit()
