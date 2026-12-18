class_name ShopMenu
extends Control
## SNES-faithful shop UI for Brindle's Smithy (Present gear 0..7 + Present shop gear) & Meril's Sea Shells.

signal closed(shop_id: String)
signal buy_requested

const VISIBLE_ROWS := 6

var active: bool = false
var shop_id: String = "brindle"
var is_gear_shop: bool = true
var stock_ids: Array[int] = []
var sel: int = 0
var _scroll: int = 0
var _status_msg: String = ""

var _title_lbl: Label
var _gold_lbl: Label
var _row_lbls: Array[Label] = []
var _row_icons: Array[TextureRect] = []
var _desc_lbl: Label
var _foot_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.10, 0.55)
	add_child(dim)

	var panel := Panel.new()
	panel.position = Vector2(22, 16)
	panel.size = Vector2(340, 184)
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(panel)

	_title_lbl = UiTheme.make_label("BRINDLE'S SMITHY", 8, UiTheme.COL_GOLD)
	_title_lbl.position = Vector2(12, 8)
	_title_lbl.size = Vector2(210, 14)
	panel.add_child(_title_lbl)

	_gold_lbl = UiTheme.make_label("Gold: 0", 8, UiTheme.COL_ACCENT)
	_gold_lbl.position = Vector2(220, 8)
	_gold_lbl.size = Vector2(108, 14)
	_gold_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(_gold_lbl)

	var sep1 := ColorRect.new()
	sep1.position = Vector2(10, 24)
	sep1.size = Vector2(320, 1)
	sep1.color = Color("#8fb0f0", 0.55)
	panel.add_child(sep1)

	for i in range(VISIBLE_ROWS):
		var lbl := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		lbl.position = Vector2(12, 29 + i * 17)
		lbl.size = Vector2(316, 14)
		lbl.clip_text = true
		panel.add_child(lbl)
		_row_lbls.append(lbl)
		_row_icons.append(UiTheme.make_inventory_icon(panel,Vector2(12,29+i*17),16))

	var sep2 := ColorRect.new()
	sep2.position = Vector2(10, 134)
	sep2.size = Vector2(320, 1)
	sep2.color = Color("#8fb0f0", 0.55)
	panel.add_child(sep2)

	_desc_lbl = UiTheme.make_label("", 8, UiTheme.COL_TEXT)
	_desc_lbl.position = Vector2(12, 140)
	_desc_lbl.size = Vector2(316, 22)
	_desc_lbl.clip_text = true
	panel.add_child(_desc_lbl)

	_foot_lbl = UiTheme.make_label("Confirm: buy   Cancel: leave", 8, UiTheme.COL_MUTED)
	_foot_lbl.position = Vector2(12, 165)
	_foot_lbl.size = Vector2(316, 14)
	panel.add_child(_foot_lbl)


func open_shop(p_shop_id: String = "brindle") -> void:
	shop_id = p_shop_id
	stock_ids.clear()
	sel = 0
	_scroll = 0
	_status_msg = ""
	if shop_id.begins_with("fenna_"):
		is_gear_shop=shop_id=="fenna_gear"
		_title_lbl.text="FENNA'S STALL"
		if is_gear_shop:
			for gid in range(16,24):
				if int(DataStore.get_gear(gid).get("price",0))>0: stock_ids.append(gid)
		else: stock_ids.assign([13,14,15,1,3])
	elif shop_id.begins_with("nell_"):
		is_gear_shop = shop_id == "nell_gear"
		_title_lbl.text = "NELL'S SALVAGE"
		if is_gear_shop:
			for gid in range(8,16):
				if int(DataStore.get_gear(gid).get("price",0)) > 0: stock_ids.append(gid)
		else:
			stock_ids.assign([10,11,12,3,1])
	elif shop_id == "mabel":
		is_gear_shop = false
		_title_lbl.text = "TEA HOUSE"
		stock_ids.assign([1, 2, 3, 16])
	elif shop_id == "meril":
		is_gear_shop = false
		_title_lbl.text = "MERIL'S SEA SHELLS"
		for iid in range(4, 10):
			if not DataStore.get_item(iid).is_empty():
				stock_ids.append(iid)
	else:
		is_gear_shop = true
		_title_lbl.text = "BRINDLE'S SMITHY"
		# SNES Present gear 0..7 with price > 0, plus Present shop gear from gear.json
		for gid in [0, 1, 2, 3, 4, 5, 6, 7, 100, 101, 104, 105]:
			var g := DataStore.get_gear(gid)
			if not g.is_empty() and int(g.get("price", 0)) > 0:
				stock_ids.append(gid)
	active = true
	visible = true
	AudioManager.play_sfx("confirm")
	_refresh()


func close_shop() -> void:
	if not active:
		return
	active = false
	visible = false
	closed.emit(shop_id)


func select_index(idx: int) -> void:
	if stock_ids.is_empty():
		return
	sel = clampi(idx, 0, stock_ids.size() - 1)
	_status_msg = ""
	_refresh()


func buy_selected() -> Dictionary:
	if stock_ids.is_empty():
		return {"ok": false, "reason": "empty"}
	var entry_id := stock_ids[clampi(sel, 0, stock_ids.size() - 1)]
	if is_gear_shop:
		var g := DataStore.get_gear(entry_id)
		var price := int(g.get("price", 0))
		if GameState.gear_owned.has(entry_id):
			AudioManager.play_sfx("cancel")
			_status_msg = "You already have that."
			_refresh()
			return {"ok": false, "reason": "owned"}
		if GameState.gold < price:
			AudioManager.play_sfx("cancel")
			_status_msg = "Not enough gold."
			_refresh()
			return {"ok": false, "reason": "poor"}
		GameState.gold -= price
		GameState.give_gear(entry_id)
		GameState.save_game()
		AudioManager.play_sfx("chest")
		_status_msg = "Bought %s!" % str(g.get("name", "Gear"))
		_refresh()
		return {"ok": true, "reason": "bought", "id": entry_id}
	else:
		var it := DataStore.get_item(entry_id)
		var price := int(it.get("price", 0))
		if GameState.gold < price:
			AudioManager.play_sfx("cancel")
			_status_msg = "Not enough gold."
			_refresh()
			return {"ok": false, "reason": "poor"}
		if int(GameState.inv.get(entry_id, 0)) >= 9:
			AudioManager.play_sfx("cancel")
			_status_msg = "Your bag can't hold more (9 max)."
			_refresh()
			return {"ok": false, "reason": "full"}
		GameState.gold -= price
		GameState.give_item(entry_id, 1)
		GameState.save_game()
		AudioManager.play_sfx("chest")
		_status_msg = "Bought %s!" % str(it.get("name", "Item"))
		_refresh()
		return {"ok": true, "reason": "bought", "id": entry_id}


func _refresh() -> void:
	for icon in _row_icons: icon.visible=false
	_gold_lbl.text = "Gold: %d" % GameState.gold
	if stock_ids.is_empty():
		for lbl in _row_lbls:
			lbl.visible = false
		_desc_lbl.text = "Nothing for sale."
		return
	sel = clampi(sel, 0, stock_ids.size() - 1)
	if sel < _scroll:
		_scroll = sel
	elif sel >= _scroll + VISIBLE_ROWS:
		_scroll = sel - VISIBLE_ROWS + 1
	_scroll = clampi(_scroll, 0, maxi(0, stock_ids.size() - VISIBLE_ROWS))
	for i in range(VISIBLE_ROWS):
		var idx := _scroll + i
		if idx >= stock_ids.size():
			_row_lbls[i].visible = false
			continue
		var entry_id := stock_ids[idx]
		var icon_tex := AssetStore.get_inventory_icon(entry_id,is_gear_shop)
		_row_icons[i].texture=icon_tex
		_row_icons[i].visible=icon_tex!=null
		_row_lbls[i].position.x=30 if icon_tex!=null else 12
		_row_lbls[i].size.x=298 if icon_tex!=null else 316
		var is_sel := (idx == sel)
		var mark := "> " if is_sel else "  "
		_row_lbls[i].visible = true
		if is_gear_shop:
			var g := DataStore.get_gear(entry_id)
			var owned := GameState.gear_owned.has(entry_id)
			var tag := "[OWNED]" if owned else "%3dg" % int(g.get("price", 0))
			_row_lbls[i].text = "%s%-19s %s" % [mark, str(g.get("name", "")).left(19), tag]
			var col := Color("#7d8aa8") if owned else (UiTheme.COL_GOLD if is_sel else UiTheme.COL_TEXT)
			_row_lbls[i].add_theme_color_override("font_color", col)
		else:
			var it := DataStore.get_item(entry_id)
			var cnt := int(GameState.inv.get(entry_id, 0))
			_row_lbls[i].text = "%s%-17s %2dg x%d" % [mark, str(it.get("name", "")).left(17), int(it.get("price", 0)), cnt]
			_row_lbls[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if is_sel else UiTheme.COL_TEXT)

	if not _status_msg.is_empty():
		_desc_lbl.text = _status_msg
		_desc_lbl.add_theme_color_override("font_color", UiTheme.COL_ACCENT if "Bought" in _status_msg else UiTheme.COL_GOLD)
	else:
		var cur_id := stock_ids[sel]
		var desc := str(DataStore.get_gear(cur_id).get("desc", "")) if is_gear_shop else str(DataStore.get_item(cur_id).get("desc", ""))
		_desc_lbl.text = desc
		_desc_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT)


func handle_input() -> bool:
	if not active:
		return false
	if Input.is_action_just_pressed("move_up") and sel > 0:
		sel -= 1
		_status_msg = ""
		AudioManager.play_sfx("move")
		_refresh()
	elif Input.is_action_just_pressed("move_down") and sel + 1 < stock_ids.size():
		sel += 1
		_status_msg = ""
		AudioManager.play_sfx("move")
		_refresh()
	elif Input.is_action_just_pressed("confirm"):
		buy_requested.emit()
	elif Input.is_action_just_pressed("cancel"):
		AudioManager.play_sfx("cancel")
		close_shop()
	return true
