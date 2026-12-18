extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/approved-boss-alternates"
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

	GameState.join_gamersnacks()
	GameState.flags["FUT_ARRIVED"]=true;GameState.flags["PAST_ARRIVED"]=true
	AssetStore.audit_fallbacks_enabled=true;AssetStore.audit_fallbacks.clear()
	for shot in [["coast_g",116,111,"gulls"],["shrine_f",124,127,"warden"],["past_cove",172,111,"grudge"]]:
		main.enter_world(shot[0],Vector2(shot[1],shot[2]));main.world_view.paused=true
		await _frame(str(shot[3])+"-map")
		main._begin_boss_from_map(shot[3])
		main.battle_view.set_process(false);main.battle_view.anim_t=0
		await _frame(str(shot[3])+"-battle-idle")
		for foe in main.battle_view.foes:foe.flash=99
		main.battle_view.queue_redraw()
		await _frame(str(shot[3])+"-battle-hit")
		main.battle_view.active=false
	main.enter_world("past_cove",Vector2(28,95));main.world_view.visible=false
	var gallery := Control.new();add_child(gallery)
	var bg := ColorRect.new();bg.color=Color("26303b");bg.size=Vector2(768,432);gallery.add_child(bg)
	var keys := ["captain","warden","first_mate_grudge"]
	for i in range(keys.size()):
		for frame in range(2):
			var tex := AssetStore.get_v2_foe_frame(keys[i],frame)
			var img := TextureRect.new();img.texture=tex;img.position=Vector2(72+i*240,60+frame*150);img.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;gallery.add_child(img)
		var label := Label.new();label.text=keys[i];label.position=Vector2(40+i*240,20);gallery.add_child(label)
	await _frame("approved-field-both-frames")
	gallery.queue_free()
	var file := FileAccess.open(OUT+"/fallbacks.json",FileAccess.WRITE);file.store_string(JSON.stringify(AssetStore.audit_fallbacks));file.close()
	assert(AssetStore.audit_fallbacks.is_empty())
	print("APPROVED_ALTERNATES_RENDER_OK")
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
