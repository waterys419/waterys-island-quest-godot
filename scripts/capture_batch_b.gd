extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/batch-b-render"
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
	for era in ["future","past"]:
		var gallery := Node2D.new()
		add_child(gallery)
		var backdrop := ColorRect.new()
		backdrop.color=Color("20252e"); backdrop.size=Vector2(768,432)
		gallery.add_child(backdrop)
		var row := 0
		for name in ["ground-variants","water-variants","path-variants","sand-variants","tree","mountain","entrances"]:
			var cols := 8 if name=="entrances" else (1 if name in ["tree","mountain"] else 3)
			for col in range(cols):
				var sprite := Sprite2D.new()
				sprite.texture=AssetStore.get_present_terrain(era+"/overworld/"+name+".png",col,cols)
				sprite.position=Vector2(50+col*80,30+row*56)
				sprite.scale=Vector2(1.5,1.5)
				gallery.add_child(sprite)
			row+=1
		main.world_view.visible=false
		await _frame(era+"-all-cells")
		gallery.queue_free()
		await get_tree().process_frame
	main.world_view.visible=true
	for shot in [["ow_future",268,319,"gate"],["ow_future",188,231,"town"],["ow_future",404,103,"tower-fence"]]:
		GameState.flags["FUT_ARRIVED"]=true
		main.enter_world(shot[0],Vector2(shot[1],shot[2]))
		main.world_view.paused=true
		main.world_view._update_camera()
		main.world_view.queue_redraw()
		await _frame(shot[3])
	print("BATCH_B_RENDER_OK")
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
