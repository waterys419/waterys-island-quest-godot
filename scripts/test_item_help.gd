extends Node

var checks := 0
var failures := 0

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	GameState.save_path = "user://item-help.json"
	GameState.new_game(0)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	GameState.inv.clear()
	for id in DataStore.items:
		GameState.give_item(id, 2)
	var battle := BattleView.new()
	var field := StartMenu.new()
	var shop := ShopMenu.new()
	for menu in [battle, field, shop]:
		add_child(menu)
		menu.set_process(false)
	battle.begin_battle_group(["mole", "drone", "mole"], 7)
	battle.step_confirm()
	battle._show_menu()
	battle.choose_menu_index(battle.menu_list.find(battle.ITEM_CODE))
	field.open_menu()
	field.select_main_by_name("Items")
	var strip = battle.get("_item_help")
	check(strip != null, "Missing battle help strip")
	check(battle.item_ids.size() == DataStore.items.size(), "All inventory items available")
	for i in battle.item_ids.size():
		var id: int = battle.item_ids[i]
		var item := DataStore.get_item(id)
		var desc := str(item.desc)
		var expected := ""
		match int(item.kind):
			1: expected = "Restores %d HP to one ally." % int(item.amt)
			2: expected = "Restores %d HP to each living ally." % int(item.amt)
			3: expected = "Restores %d EN to one ally." % int(item.amt)
			4:
				expected = {4:"Magic hits deal 4 more damage.", 5:"Receive 6 more HP per heal.",
					6:"Weapon hits deal 4 more damage.", 7:"Take 3 less damage per hit.",
					8:"30% chance to dodge.", 9:"Widens normal attack timing."}.get(id, "")
				expected += " (4 turns)"
			5: expected = "Revives one ally with %d HP in battle." % int(item.amt)
			6: expected = "Reveals one foe's weakness in battle."
		check(not desc.is_empty() and desc == expected, item.name + " effect: " + desc)
		field.select_item_by_id(id)
		check(field._sub_detail_lbl.text == desc, item.name + " field selection")
		var pixels := UiTheme.get_pixel_font()
		check(pixels.get_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= field._sub_detail_lbl.size.x, item.name + " field width")
		if strip == null: continue
		battle.item_sel = i
		battle._refresh_ui()
		check(strip.visible and strip.text == desc, item.name + " highlight")
		check(battle.get_layout_audit().ok, item.name + " grid layout")
		var panel := battle._panel.get_rect()
		check(Rect2(Vector2.ZERO, panel.size).encloses(strip.get_rect()) and panel.end.y < battle._party_panel.position.y, "Inside panel above party")
		for cell in battle._opt_labels + battle._item_icons + [battle._scroll_up_lbl, battle._scroll_dn_lbl]:
			check(not cell.visible or not cell.get_rect().intersects(strip.get_rect()), item.name + " clear of grid")
		# Native uses the bitmap face. At 1080p the 384x216 UI is scaled fivefold.
		var native := pixels.get_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
		check(native.x <= strip.size.x and native.y <= strip.size.y, item.name + " native")
		var serif := preload("res://assets/ui/type/DejaVuSerif-Bold.ttf")
		var hd := serif.get_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, -1, 9 * 5)
		check(hd.x <= strip.size.x * 5 and hd.y <= strip.size.y * 5, item.name + " 1080p")
	for id in ["mabel", "meril", "nell_supplies", "fenna_supplies"]:
		shop.open_shop(id)
		for i in shop.stock_ids.size():
			shop.select_index(i)
			var item := DataStore.get_item(shop.stock_ids[i])
			check(shop._desc_lbl.text == item.desc, item.name + " shop selection")
			var width := UiTheme.get_pixel_font().get_string_size(item.desc, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			check(width <= shop._desc_lbl.size.x, item.name + " shop width")
		shop.close_shop()
	if strip != null:
		battle.item_sel = 0
		battle._refresh_ui()
		battle._select_item()
		check(battle.bstate == "target" and not strip.visible, "Hidden while targeting")
		battle._cancel_current()
		check(strip.visible and strip.text == DataStore.get_item(1).desc, "Restored after cancel")
		battle._cancel_current()
		check(not strip.visible, "Hidden on commands")
	print("ITEM_HELP items=%d checks=%d failures=%d" % [DataStore.items.size(), checks, failures])
	get_tree().quit(int(failures > 0))
