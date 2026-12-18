extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/round-nov30-art"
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
	var roles := ["mabel","nell","brindleold","dot","pipold","gus","tilly","wade","rowan","fenna","moss","bram","wren","tamsin","ysolde"]
	for page in range(3):
		var gallery := Node2D.new()
		add_child(gallery)
		var backdrop := ColorRect.new()
		backdrop.color = Color("20252e")
		backdrop.size = Vector2(768,432)
		gallery.add_child(backdrop)
		for ri in range(5):
			for direction in [0,2,3,1]:
				for step in range(3):
					var sprite := Sprite2D.new()
					sprite.texture = AssetStore.get_v2_char_frame(roles[page*5+ri],direction,0 if step==1 else 2,step>0)
					sprite.position=Vector2(40+[0,2,3,1].find(direction)*180+step*48,48+ri*78)
					gallery.add_child(sprite)
		main.world_view.visible=false
		await _frame("npc-page-"+str(page))
		gallery.queue_free()
		await get_tree().process_frame
	main.world_view.visible=true
	for shot in [["tea_house",116,127,"mabel-live"],["ow_future",268,319,"future-gate"],["frozen_town",116,95,"frozen-town"],["warming_hut",116,127,"warming-hut"]]:
		GameState.flags["FUT_ARRIVED"]=true
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.paused=true
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		await _frame(shot[3])
	print("TEA_EXIT_RENDER_OK")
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
