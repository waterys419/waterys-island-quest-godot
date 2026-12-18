extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/art-sweep"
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

	GameState.flags["FUT_ARRIVED"]=true
	GameState.flags["PAST_ARRIVED"]=true
	for key in DataStore.maps:
		var md: Dictionary=DataStore.maps[key]
		if md.get("era","") not in ["future","past"] or int(md.get("width",0))!=32:continue
		main.enter_world(key,Vector2(124,103));main.world_view.paused=true
		await _frame("map-"+str(key)+"-closed")
	for flag in ["EXEC","GOLEM","GATE1","SW_A","SW_B","PASSWORD","CDOOR","RIDDLE","ROOTGATE","HEARTH","THORNHORN"]:GameState.flags[flag]=true
	for key in ["frozen_town","old_forest","buried_ruins","snowstorm_tower","tower_2f","tower_3f","deep_hollow","hollow_b2"]:
		main.enter_world(key,Vector2(124,103));main.world_view.paused=true
		await _frame("map-"+key+"-open")
	for map_key in ["ow_future","ow_past"]:
		main.enter_world(map_key,Vector2(268,319))
		main._on_start_battle("snowstorm_intern",254,Vector2.ZERO,["snowstorm_intern","ice_wolf","frost_mite"])
		main.battle_view.set_process(false)
		await _frame(map_key+"-battle-default")
	var file := FileAccess.open("res://data/art_sweep_capture.json",FileAccess.READ)
	var capture: Dictionary=JSON.parse_string(file.get_as_text());file.close()
	var enemy_keys: Array=capture.enemies
	for start in range(0,enemy_keys.size(),3):
		main.enter_world("frozen_forest",Vector2(28,95))
		var group: Array=enemy_keys.slice(start,mini(start+3,enemy_keys.size()))
		main._on_start_battle(str(group[0]),254,Vector2.ZERO,group)
		main.battle_view.set_process(false);main.battle_view.anim_t=0
		await _frame("enemies-"+str(start)+"-idle")
		for foe in main.battle_view.foes:foe.flash=99
		main.battle_view.queue_redraw()
		await _frame("enemies-"+str(start)+"-hit")
	main.battle_view.active=false
	main.enter_world("village_a",Vector2(124,119))
	for id in range(1,16):GameState.inv[id]=2
	for id in range(24):GameState.give_gear(id)
	main.start_menu.open_menu()
	main.start_menu._mode="items";main.start_menu._refresh()
	await _frame("inventory-icons")
	main.start_menu._item_sel=14;main.start_menu._refresh()
	await _frame("inventory-icons-scrolled")
	main.start_menu._mode="equip_pick";main.start_menu._char_sel=0;main.start_menu._slot_sel=3;main.start_menu._refresh()
	await _frame("equipment-icons")
	main.start_menu.close_menu()
	for shop in ["fenna_supplies","fenna_gear","nell_gear"]:
		main.shop_menu.open_shop(shop)
		await _frame("shop-"+shop)
	main.shop_menu.active=false;main.shop_menu.visible=false
	main._on_start_battle("snowstorm_intern",254,Vector2.ZERO,["snowstorm_intern"])
	main.battle_view.bstate="items";main.battle_view.item_ids.assign(range(1,16));main.battle_view.item_sel=5
	main.battle_view._refresh_ui()
	await _frame("battle-item-icons")
	main.battle_view.active=false
	main.enter_world("village_a",Vector2(124,119));main.world_view.visible=false
	var gallery := Control.new();add_child(gallery)
	for batch in ["props","field","icons"]:
		var entries: Array=capture[batch]
		var capacity := 24 if batch=="props" else 32
		var pitch_y := 136 if batch=="props" else 100
		for start in range(0,entries.size(),capacity):
			for c in gallery.get_children():c.free()
			var bg := ColorRect.new();bg.color=Color("26303b");bg.size=Vector2(768,432);gallery.add_child(bg)
			for i in range(start,mini(start+capacity,entries.size())):
				var entry: Dictionary=entries[i]
				var tex := AssetStore.get_contract_frame(str(entry.file),int(entry.state));assert(tex!=null)
				var index := i-start
				var cell := Vector2((index%8)*96,(index/8)*pitch_y)
				var img := TextureRect.new();img.texture=tex;img.position=cell+Vector2((96-tex.get_width())/2,4);img.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;gallery.add_child(img)
				var label := Label.new();label.position=cell+Vector2(2,pitch_y-28);label.text=str(entry.file).get_file().trim_suffix(".png")+":"+str(entry.state);label.add_theme_font_size_override("font_size",10);gallery.add_child(label)
			await _frame(batch+"-all-"+str(start))
	gallery.queue_free()
	print("ART_SWEEP_RENDER_OK")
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
