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
	print("ART_UI_RENDER_OK")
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
