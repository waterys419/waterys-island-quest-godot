class_name StartMenu
extends Control
## Classic SNES Start menu upgraded per playtest notes:
## - Party summary, Gold, and "NEXT:" goal
## - Magic: cast non-combat skills (heals) out of combat (caster -> skill -> target, EN cost, greyed out if unusable)
## - Items: use consumables out of combat
## - Equip: view and change gear across the 9 approved equipment slots with live before -> after stat comparison
## - Status: view each character's full stats (HP, EN, ATK, DEF, Lv, XP to next, learned skills)
## - Talk / Save / Return to Main Menu / Close

signal closed
signal request_dialogue(speaker: String, lines: Array, reopen_menu: bool)
signal request_scene(scene_id: String, reopen_menu: bool)
signal request_settings
signal request_title
signal request_rename
signal request_save
signal request_debug_room
signal request_spire_test(map_id: String, era: int)
signal request_moss_test(floor_no: int)

var warp := preload("res://scripts/spire_warp.gd").new()
var moss_warp := preload("res://scripts/moss_warp.gd").new()

var world: WorldView
var _options: Array[int] = []
var active: bool = false
var _mode: String = "main"
# Modes: "main", "items", "magic_caster", "magic_skill", "magic_target",
#        "equip_char", "equip_slot", "equip_pick", "party_status", "status"

const PartyStatus := preload("res://scripts/party_status.gd")
var _status_list := PartyStatus.new()
var _status_detail := preload("res://scripts/status_detail.gd").new()
var _equip_from_status := false

var _row_icons: Array[TextureRect] = []
var _sel: int = 0
var _item_sel: int = 0
var _item_ids: Array[int] = []

var _party_ids: Array[int] = [0]
var _char_sel: int = 0
var _skill_ids: Array[int] = []
var _skill_sel: int = 0
var _target_sel: int = 0

var _slot_sel: int = 0
var _pick_gear_ids: Array[int] = [] # -1 = Unequip, else gear_id
var _pick_sel: int = 0

var _top_panel: Panel
var _bot_panel: Panel
var _stats_lbl: Label
var _goal_title_lbl: Label
var _goal_body_lbl: Label
var _gold_lbl: Label
var _pause := preload("res://scripts/pause_panel.gd").new()
var _sub_title_lbl: Label
var _sub_rows: Array[Label] = []
var _sub_detail_lbl: Label

const MAIN_OPTS := ["Magic", "Items", "Key Items", "Equip", "Status", "Talk", "Settings", "Save", "Return to Main Menu", "Rename", "Debug Room", "Close"]
const SETTINGS_INDEX := 6
const COL_DISABLED := Color("#6f7ea3")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.1, 0.38)
	add_child(dim)

	# Compact SNES-proportioned panels leaving the live world visible around the edges
	_top_panel = Panel.new()
	_top_panel.position = Vector2(36, 10)
	_top_panel.size = Vector2(312, 78)
	_top_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(_top_panel)

	_stats_lbl = UiTheme.make_label("", 8, UiTheme.COL_TEXT)
	_stats_lbl.position = Vector2(10, 7)
	_stats_lbl.size = Vector2(292, 26)
	_top_panel.add_child(_stats_lbl)

	_goal_title_lbl = UiTheme.make_label("NEXT:", 8, UiTheme.COL_GOLD)
	_goal_title_lbl.position = Vector2(10, 35)
	_top_panel.add_child(_goal_title_lbl)

	_gold_lbl = UiTheme.make_label("", 8, UiTheme.COL_GOLD)
	_gold_lbl.position = Vector2(214, 35)
	_gold_lbl.size = Vector2(88, 12)
	_gold_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_top_panel.add_child(_gold_lbl)

	_goal_body_lbl = UiTheme.make_label("", 8, UiTheme.COL_TEXT)
	_goal_body_lbl.position = Vector2(10, 48)
	_goal_body_lbl.size = Vector2(292, 25)
	_top_panel.add_child(_goal_body_lbl)

	_bot_panel = Panel.new()
	_bot_panel.position = Vector2(36, 92)
	_bot_panel.size = Vector2(312, 114)
	_bot_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(_bot_panel)

	_sub_title_lbl = UiTheme.make_label("", 8, UiTheme.COL_GOLD)
	_sub_title_lbl.position = Vector2(10, 7)
	_sub_title_lbl.size = Vector2(292, 14)
	_bot_panel.add_child(_sub_title_lbl)

	for i in range(6):
		var rlbl := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		rlbl.position = Vector2(12, 22 + i * 12)
		rlbl.size = Vector2(288, 12)
		_bot_panel.add_child(rlbl)
		_sub_rows.append(rlbl)
		_row_icons.append(UiTheme.make_inventory_icon(_bot_panel,Vector2(12,22+i*12)))

	_sub_detail_lbl = UiTheme.make_label("", 8, UiTheme.COL_MUTED)
	_sub_detail_lbl.position = Vector2(10, 96)
	_sub_detail_lbl.size = Vector2(292, 14)
	_bot_panel.add_child(_sub_detail_lbl)
	add_child(_pause)
	add_child(_status_list)
	add_child(_status_detail)


func _has_lens_controls() -> bool:
	if not world: return false
	if world.map_data.has("spire_floor"): return world.spire_room.shift_available()
	return world.lens.available()


func open_menu() -> void:
	# Keep command IDs stable as optional actions become available.
	_options.clear()
	for i in MAIN_OPTS.size():
		if MAIN_OPTS[i] == "Key Items" and not _has_lens_controls(): continue
		if MAIN_OPTS[i] == "Talk" and not (GameState.can_talk() or GameState.debug_room_active): continue
		_options.append(i)
	active = true
	visible = true
	_mode = "main"
	_sel = 0
	_party_ids = GameState.active_party_ids()
	AudioManager.play_sfx("confirm")
	_refresh()


func close_menu() -> void:
	active = false
	visible = false
	closed.emit()


func get_next_goal_text() -> String:
	var g := GameState.get_current_goal()
	var l1 := str(g.get("line1", ""))
	var l2 := str(g.get("line2", ""))
	var lines := UiTheme.wrap_display_lines([l1, l2], 292.0)
	if lines.size() > 2:
		lines = UiTheme.wrap_display_lines([l1 + " " + l2], 292.0)
	return "\n".join(lines).strip_edges()


func get_status_summary(member_id: int = 0) -> String:
	var xp_left := maxi(0, GameState.need_xp(member_id) - GameState.member_xp(member_id))
	var sk_names: Array[String] = []
	for sid in GameState.member_learned_skills(member_id):
		var sk := GameState.skill_for_member(member_id,sid)
		sk_names.append("%s(%d)" % [str(sk.get("name", "")), int(sk.get("cost", 0))])
	return "%s Lv %d | HP %d/%d EN %d/%d | ATK %d DEF %d | Next XP %d | Skills: %s" % [
		GameState.member_name(member_id), GameState.member_lv(member_id),
		GameState.member_hp(member_id), GameState.member_max_hp(member_id),
		GameState.member_en(member_id), GameState.member_max_en(member_id),
		GameState.member_atk(member_id), GameState.member_def(member_id), xp_left, ", ".join(sk_names)
	]


func _refresh() -> void:
	for i in range(_sub_rows.size()):
		_sub_rows[i].visible=false
		_sub_rows[i].position.x=12
		_sub_rows[i].size.x=288
		_row_icons[i].visible=false

	var listing := _mode == "party_status"
	_status_list.visible = listing
	_status_detail.visible = _mode == "status"
	_pause.visible = _mode == "main"
	_top_panel.visible = not (listing or _status_detail.visible or _pause.visible)
	_bot_panel.visible = _top_panel.visible
	if _pause.visible:
		var commands: Array[String] = []
		for id in _options: commands.append(main_label(id))
		_pause.populate(commands,_options.find(_sel))
		return
	if listing or _status_detail.visible:
		_party_ids = GameState.active_party_ids()
		_char_sel = clampi(_char_sel, 0, _party_ids.size() - 1)
		if listing:
			_status_list.set_party(_party_ids.map(PartyStatus.member), _char_sel)
		else:
			_status_detail.set_member(_party_ids[_char_sel], _member_slots(), _party_ids.size() > 1)
		return
	var xp_left := maxi(0, GameState.need_xp() - GameState.xp)
	_stats_lbl.text = "%s   Lv %d   Next XP %d\nHP %d/%d   EN %d/%d   ATK %d   DEF %d" % [
		GameState.hero_name(), GameState.lv, xp_left,
		GameState.hp, GameState.max_hp(), GameState.en, GameState.max_en(),
		GameState.atk(), GameState.def_stat()
	]
	_gold_lbl.text = "Gold: %d" % GameState.gold
	_goal_title_lbl.text = "NEXT:"
	_goal_body_lbl.text = get_next_goal_text()

	_sub_detail_lbl.add_theme_color_override("font_color", UiTheme.COL_MUTED)
	match _mode:
		"spire_test": warp.draw(self)
		"moss_test": moss_warp.draw(self)
		"keys":
			_sub_title_lbl.text = "KEY ITEMS"
			var spire := world.map_data.has("spire_floor")
			_set_row(0, "Era Lens" if spire else "Horizon Lens", UiTheme.COL_GOLD)
			_set_row(1, "Shift inside the Spire." if spire else "Shift at matching landmarks.")
			if not spire:
				_set_row(2, "Visit each era by portal first.")
				_set_row(5, "Recharges in 2 seconds.")
			if spire or not world.lens.destination(-1).is_empty():
				_set_row(3, InputPrompts.era_glyph(false) + "    Previous era")
			if spire or not world.lens.destination(1).is_empty():
				_set_row(4, InputPrompts.era_glyph(true) + "    Next era")
			_sub_detail_lbl.text = "Cancel: back"
		"items": _draw_items()
		"item_target": _draw_item_target()
		"magic_caster": _draw_magic_caster()
		"magic_skill": _draw_magic_skill()
		"magic_target": _draw_magic_target()
		"equip_char": _draw_equip_char()
		"equip_slot": _draw_equip_slot()
		"equip_pick": _draw_equip_pick()


func _set_row(idx: int, text: String, color: Color = UiTheme.COL_TEXT) -> void:
	if idx < 0 or idx >= _sub_rows.size():
		return
	_sub_rows[idx].visible = true
	_sub_rows[idx].text = text
	_sub_rows[idx].add_theme_color_override("font_color", color)


func _draw_items() -> void:
	_party_ids = GameState.active_party_ids()
	_sub_title_lbl.text = "ITEMS  (Confirm: use  Cancel: back)"
	_item_ids.clear()
	var keys := GameState.inv.keys()
	keys.sort()
	for k in keys:
		if int(GameState.inv[k]) > 0:
			_item_ids.append(int(k))
	if _item_ids.is_empty():
		_set_row(0, "The bag is empty.", UiTheme.COL_MUTED)
		_sub_detail_lbl.text = "Cancel: back"
		return
	_item_sel = clampi(_item_sel, 0, _item_ids.size() - 1)
	var top := maxi(0, _item_sel - 5)
	for i in range(mini(6, _item_ids.size() - top)):
		var iid := _item_ids[top + i]
		_show_row_icon(i,iid,false)
		var it := DataStore.get_item(iid)
		var sel := (top + i == _item_sel)
		_set_row(i, "%s%-20s x%d" % ["> " if sel else "  ", str(it.get("name", "")), int(GameState.inv[iid])],
			UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
	_sub_detail_lbl.text = str(DataStore.get_item(_item_ids[_item_sel]).get("desc", ""))


func _draw_item_target() -> void:
	_party_ids = GameState.active_party_ids()
	if _item_ids.is_empty():
		_mode = "items"
		_draw_items()
		return
	var iid := _item_ids[clampi(_item_sel, 0, _item_ids.size() - 1)]
	var it := DataStore.get_item(iid)
	var kind := int(it.get("kind", 0))
	var amt := int(it.get("amt", 0))
	_sub_title_lbl.text = "%s - Pick Target" % str(it.get("name", "Item"))
	_target_sel = clampi(_target_sel, 0, maxi(0, _party_ids.size() - 1))
	for i in range(_party_ids.size()):
		var tid := _party_ids[i]
		var sel := (i == _target_sel)
		if kind == 3:
			var cur := GameState.member_en(tid)
			var mx := GameState.member_max_en(tid)
			var full := cur >= mx
			var after := mini(mx, cur + amt)
			var tag := " [Full]" if full else ""
			var col := COL_DISABLED if full else (UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
			_set_row(i, "%s%-12s EN %d/%d -> %d/%d%s" % [
				"> " if sel else "  ", GameState.member_name(tid), cur, mx, after, mx, tag
			], col)
		else:
			var cur := GameState.member_hp(tid)
			var mx := GameState.member_max_hp(tid)
			var full := cur >= mx
			var after := mini(mx, cur + amt)
			var tag := " [Full]" if full else ""
			var col := COL_DISABLED if full else (UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
			_set_row(i, "%s%-12s HP %d/%d -> %d/%d%s" % [
				"> " if sel else "  ", GameState.member_name(tid), cur, mx, after, mx, tag
			], col)
	_sub_detail_lbl.text = "Confirm: use item   Cancel: back"


func _draw_magic_caster() -> void:
	_sub_title_lbl.text = "FIELD MAGIC - Pick Caster"
	_party_ids = GameState.active_party_ids()
	_char_sel = clampi(_char_sel, 0, _party_ids.size() - 1)
	for i in range(_party_ids.size()):
		var mid := _party_ids[i]
		var sel := (i == _char_sel)
		_set_row(i, "%s%-12s HP %d/%d  EN %d/%d" % [
			"> " if sel else "  ", GameState.member_name(mid),
			GameState.member_hp(mid), GameState.member_max_hp(mid),
			GameState.member_en(mid), GameState.member_max_en(mid)
		], UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
	_sub_detail_lbl.text = "Confirm: choose skills   Cancel: back"


func _draw_magic_skill() -> void:
	var caster := _party_ids[_char_sel]
	_sub_title_lbl.text = "MAGIC (%s  EN %d/%d) - Pick Skill" % [GameState.member_name(caster), GameState.member_en(caster), GameState.member_max_en(caster)]
	_skill_ids = GameState.member_learned_skills(caster)
	_skill_sel = clampi(_skill_sel, 0, maxi(0, _skill_ids.size() - 1))
	var top:=maxi(0,_skill_sel-5)
	for row in range(mini(6, _skill_ids.size()-top)):
		var i:=row+top
		var sid := _skill_ids[i]
		var sk := GameState.skill_for_member(caster,sid)
		var chk := GameState.can_cast_field_skill(caster, sid)
		var ok := bool(chk["ok"])
		var sel := (i == _skill_sel)
		var tag := "" if ok else " [%s]" % str(chk["reason"])
		var col := (UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT) if ok else COL_DISABLED
		_set_row(row, "%s%-14s %2d %s%s" % ["> " if sel else "  ", str(sk.name), int(sk.get("hp_cost", sk.cost)), "HP" if sk.has("hp_cost") else "EN", tag], col)
	if not _skill_ids.is_empty():
		var cur_sk := GameState.skill_for_member(caster,_skill_ids[_skill_sel])
		_sub_detail_lbl.text = "%s  (Cancel: back)" % str(cur_sk.get("desc", ""))


func _draw_magic_target() -> void:
	var caster := _party_ids[_char_sel]
	var sid := _skill_ids[_skill_sel]
	var sk := GameState.skill_for_member(caster,sid)
	
	_sub_title_lbl.text = "%s (%d EN) - Pick Target" % [str(sk.get("name", "")), int(sk.get("cost", 0))]
	var targets := [caster] if int(sk.get("kind", 0)) == 8 else _party_ids
	_target_sel = clampi(_target_sel, 0, targets.size() - 1)
	for i in range(targets.size()):
		var tid: int = targets[i]
		var after_hp := mini(GameState.member_max_hp(tid), GameState.member_hp(tid) + GameState.skill_healing(caster,tid,sk))
		if not GameState.member_alive(tid) and int(sk.get("kind",0))!=10:after_hp=0
		var sel := (i == _target_sel)
		_set_row(i, "%s%-12s HP %d/%d -> %d/%d" % [
			"> " if sel else "  ", GameState.member_name(tid),
			GameState.member_hp(tid), GameState.member_max_hp(tid), after_hp, GameState.member_max_hp(tid)
		], UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
	_sub_detail_lbl.text = "Confirm: cast (-%d EN)   Cancel: back" % int(sk.get("cost", 0))


func _draw_equip_char() -> void:
	_sub_title_lbl.text = "EQUIP - Pick Character"
	_party_ids = GameState.active_party_ids()
	_char_sel = clampi(_char_sel, 0, _party_ids.size() - 1)
	for i in range(_party_ids.size()):
		var mid := _party_ids[i]
		var sel := (i == _char_sel)
		_set_row(i, "%s%-12s ATK %d   DEF %d" % [
			"> " if sel else "  ", GameState.member_name(mid),
			GameState.member_atk(mid), GameState.member_def(mid)
		], UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
	_sub_detail_lbl.text = "Confirm: view slots   Cancel: back"


func _member_slots() -> Array:
	if _party_ids[_char_sel] in [GameState.WATERYS_MEMBER, GameState.GAMER_MEMBER]:
		return DataStore.equipment_slots.filter(func(slot): return slot.key != "weapon")
	return DataStore.equipment_slots


func _draw_equip_slot() -> void:
	var mid := _party_ids[_char_sel]
	var slots := _member_slots()
	_slot_sel = clampi(_slot_sel, 0, maxi(0, slots.size() - 1))
	_sub_title_lbl.text = "EQUIP (%s)  ATK %d  DEF %d   [%d/%d]" % [
		GameState.member_name(mid), GameState.member_atk(mid), GameState.member_def(mid), _slot_sel + 1, slots.size()
	]
	var top := maxi(0, _slot_sel - 5)
	for i in range(mini(6, slots.size() - top)):
		var sdef: Dictionary = slots[top + i]
		var skey := str(sdef["key"])
		var gid := GameState.get_equipped(mid, skey)
		_show_row_icon(i,gid,true)
		var gname := str(DataStore.get_gear(gid).get("name", "(empty)")) if gid >= 0 else "(empty)"
		var owned_cnt := GameState.owned_gear_for_slot(mid, skey).size()
		var sel := (top + i == _slot_sel)
		_set_row(i, "%s%s:  %s  (%d)" % ["> " if sel else "  ", str(sdef["label"]), gname, owned_cnt],
			UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
	var cur_sdef: Dictionary = slots[_slot_sel]
	var cur_gid := GameState.get_equipped(mid, str(cur_sdef["key"]))
	var desc := str(DataStore.get_gear(cur_gid).get("desc", "Empty slot.")) if cur_gid >= 0 else "Empty slot. Confirm to equip."
	_sub_detail_lbl.add_theme_color_override("font_color", UiTheme.COL_MUTED)
	_sub_detail_lbl.text = "%s  (Confirm: change)" % desc
	if cur_gid == 108:
		_goal_title_lbl.text = DataStore.island.cog
		_goal_body_lbl.text = "\n".join(UiTheme.wrap_display_lines([desc], 292.0))
		_sub_detail_lbl.text = "DEF +2"


func _draw_equip_pick() -> void:
	var mid := _party_ids[_char_sel]
	var sdef: Dictionary = _member_slots()[_slot_sel]
	var skey := str(sdef["key"])
	var cur_gid := GameState.get_equipped(mid, skey)
	_pick_gear_ids.clear()
	_pick_gear_ids.append(-1) # Unequip
	for gid in GameState.owned_gear_for_slot(mid, skey):
		_pick_gear_ids.append(gid)
	_pick_sel = clampi(_pick_sel, 0, _pick_gear_ids.size() - 1)
	_sub_title_lbl.text = "EQUIP %s (%s)" % [str(sdef["label"]).to_upper(), GameState.member_name(mid)]
	var top := maxi(0, _pick_sel - 5)
	for i in range(mini(6, _pick_gear_ids.size() - top)):
		var gid := _pick_gear_ids[top + i]
		_show_row_icon(i,gid,true)
		var label := "(Unequip)"
		if gid >= 0:
			var g := DataStore.get_gear(gid)
			var st_lbl := "ATK" if int(g.get("stat", 0)) == 0 else "DEF"
			label = "%s (+%d %s)" % [str(g.get("name", "")), int(g.get("amt", 0)), st_lbl]
			if gid == cur_gid:
				label += " [E]"
		var sel := (top + i == _pick_sel)
		_set_row(i, "%s%s" % ["> " if sel else "  ", label], UiTheme.COL_GOLD if sel else UiTheme.COL_TEXT)
	var cand_gid := _pick_gear_ids[_pick_sel]
	var prev := GameState.preview_stats_with_gear(mid, skey, cand_gid)
	var da := int(prev["atk_after"]) - int(prev["atk_before"])
	var dd := int(prev["def_after"]) - int(prev["def_before"])
	var da_txt := (" (+%d)" % da) if da > 0 else ((" (%d)" % da) if da < 0 else "")
	var dd_txt := (" (+%d)" % dd) if dd > 0 else ((" (%d)" % dd) if dd < 0 else "")
	var col := UiTheme.COL_ACCENT if (da > 0 or dd > 0) else (Color("#ff8c8c") if (da < 0 or dd < 0) else UiTheme.COL_TEXT)
	_sub_detail_lbl.add_theme_color_override("font_color", col)
	_sub_detail_lbl.text = "Before -> After:  ATK %d->%d%s   DEF %d->%d%s" % [
		int(prev["atk_before"]), int(prev["atk_after"]), da_txt,
		int(prev["def_before"]), int(prev["def_after"]), dd_txt
	]


func main_label(i: int) -> String:
	if GameState.debug_room_active:
		if MAIN_OPTS[i] == "Rename": return "Spire Test"
		if MAIN_OPTS[i] == "Talk": return "Mossback Test"
		if MAIN_OPTS[i] == "Debug Room":
			return "Leave Test" if GameState.in_spire_test() else "Leave Room"
	return MAIN_OPTS[i]


func select_main_option(index: int) -> void:
	if index not in _options: return
	_sel = index
	_activate_main()


func select_main_by_name(opt_name: String) -> void:
	for i in MAIN_OPTS.size():
		if main_label(i) == opt_name:
			select_main_option(i)
			return


func get_mode() -> String:
	return _mode


func get_detail_text() -> String:
	return _sub_detail_lbl.text


func step_confirm() -> void:
	if not active:
		return
	match _mode:
		"main": _activate_main()
		"spire_test":
			active = false
			hide()
			request_spire_test.emit(warp.map_id(), warp.era)
		"moss_test":
			active = false
			hide()
			request_moss_test.emit(moss_warp.floor_no)
		"items": _use_selected_item()
		"item_target": _confirm_item_target()
		"magic_caster":
			AudioManager.play_sfx("confirm"); _skill_sel = 0; _mode = "magic_skill"; _refresh()
		"magic_skill":
			if not _skill_ids.is_empty():
				var chk := GameState.can_cast_field_skill(_party_ids[_char_sel], _skill_ids[_skill_sel])
				if bool(chk["ok"]):
					AudioManager.play_sfx("confirm"); _target_sel = 0; _mode = "magic_target"; _refresh()
				else:
					AudioManager.play_sfx("cancel")
		"magic_target":
			var caster := _party_ids[_char_sel]
			var sid := _skill_ids[_skill_sel]
			var sk := GameState.skill_for_member(caster,sid)
			var targets: Array[int] = [caster] if int(sk.get("kind", 0)) == 8 else _party_ids
			var tid: int = targets[clampi(_target_sel, 0, targets.size() - 1)]
			var res := GameState.cast_field_skill(caster, sid, tid)
			if bool(res["ok"]):
				AudioManager.play_battle("skill_%d" % sid); active = false; visible = false
				request_dialogue.emit("", [str(res["msg1"]), str(res["msg2"])], true)
		"equip_char":
			AudioManager.play_sfx("confirm"); _slot_sel = 0; _mode = "equip_slot"; _refresh()
		"equip_slot":
			AudioManager.play_sfx("confirm"); _pick_sel = 0; _mode = "equip_pick"; _refresh()
		"equip_pick":
			if not _pick_gear_ids.is_empty():
				var mid := _party_ids[_char_sel]
				var skey := str(_member_slots()[_slot_sel]["key"])
				GameState.equip_gear(mid, skey, _pick_gear_ids[_pick_sel])
				AudioManager.play_sfx("confirm"); _mode = "equip_slot"; _refresh()
		"party_status":
			AudioManager.play_sfx("confirm")
			_mode = "status"
			_refresh()
		"status":
			AudioManager.play_sfx("confirm")
			_equip_from_status = true
			_slot_sel = 0
			_mode = "equip_slot"
			_refresh()


func select_equip_slot_by_key(slot_key: String) -> void:
	var slots := _member_slots()
	for i in range(slots.size()):
		if str(slots[i].get("key", "")) == slot_key:
			_slot_sel = i
			_refresh()
			return


func select_equip_pick_index(idx: int) -> void:
	_pick_sel = clampi(idx, 0, maxi(0, _pick_gear_ids.size() - 1))
	_refresh()


func select_item_by_id(iid: int) -> void:
	var idx := _item_ids.find(iid)
	if idx >= 0:
		_item_sel = idx
		_refresh()


func select_target_index(idx: int) -> void:
	_party_ids = GameState.active_party_ids()
	_target_sel = clampi(idx, 0, maxi(0, _party_ids.size() - 1))
	_refresh()


func _activate_main() -> void:
	AudioManager.play_sfx("confirm")
	match main_label(_sel):
		"Magic":
			_mode = "magic_caster"
			_char_sel = 0
			_refresh()
		"Key Items":
			_mode = "keys"
			_refresh()
		"Items":
			_mode = "items"
			_item_sel = 0
			_refresh()
		"Equip":
			_equip_from_status = false
			_mode = "equip_char"
			_char_sel = 0
			_refresh()
		"Status":
			_mode = "party_status"
			_char_sel = 0
			_refresh()
		"Settings":
			active = false
			visible = false
			request_settings.emit()
		"Talk":
			active = false
			visible = false
			var bscene := GameState.next_banter_scene()
			if not bscene.is_empty():
				request_scene.emit(bscene, false)
			elif GameState.dog_shown():
				request_dialogue.emit("Coldmountain", ["Woof! (He wags his tail", "toward the east road.)"], false)
		"Save":
			active = false
			visible = false
			request_save.emit()
		"Return to Main Menu":
			request_title.emit()
		"Close":
			close_menu()
		"Spire Test":
			_mode = "spire_test"
			warp.row = 0
			_refresh()
		"Mossback Test":
			_mode = "moss_test"
			_refresh()
		"Debug Room", "Leave Room", "Leave Test":
			active = false
			visible = false
			request_debug_room.emit()
		"Rename":
			active = false
			visible = false
			request_rename.emit()


func _use_selected_item() -> void:
	if _item_ids.is_empty():
		return
	_party_ids = GameState.active_party_ids()
	var iid := _item_ids[_item_sel]
	var it := DataStore.get_item(iid)
	var kind := int(it.get("kind", 0))
	var amt := int(it.get("amt", 0))
	if kind == 6:
		AudioManager.play_sfx("cancel")
		active = false
		visible = false
		request_dialogue.emit("", ["Lens Leaves work in battle."], true)
		return
	if kind == 5:
		AudioManager.play_sfx("cancel")
		active = false
		visible = false
		request_dialogue.emit("", ["Reboot Kits work in battle,", "on a friend who is down."], true)
		return
	if kind == 4:
		AudioManager.play_sfx("cancel")
		active = false
		visible = false
		request_dialogue.emit("", ["Sea Shells work in", "battle (%d turns)." % preload("res://scripts/combat_rules.gd").SHELL_TURNS], true)
		return
	if kind == 2:
		# Party heal (e.g. Picnic Basket): require at least one party member below max HP before consuming
		var any_hurt := false
		for mid in _party_ids:
			if GameState.member_alive(mid) and GameState.member_hp(mid) < GameState.member_max_hp(mid):
				any_hurt = true
				break
		if not any_hurt:
			AudioManager.play_sfx("cancel")
			_sub_detail_lbl.text = "Everyone is already at full HP."
			return
		GameState.consume_item(iid)
		AudioManager.play_battle("item_%d" % iid)
		var healed_total := 0
		for mid in _party_ids:
			if not GameState.member_alive(mid): continue
			var before := GameState.member_hp(mid)
			var after := mini(GameState.member_max_hp(mid), before + amt)
			GameState.member_set_hp(mid, after)
			healed_total += (after - before)
		var msg2 := "Party recovers HP!" if _party_ids.size() > 1 else "%d HP to %s." % [healed_total, GameState.hero_name()]
		active = false
		visible = false
		request_dialogue.emit("", ["Used %s." % str(it.get("name", "Item")), msg2], true)
		return
	if kind == 1 or kind == 3:
		# Open target picker (pre-selecting the first ally who needs HP/EN) so Waterys or Hero can be targeted!
		_target_sel = 0
		for i in range(_party_ids.size()):
			var mid := _party_ids[i]
			var needs := (GameState.member_en(mid) < GameState.member_max_en(mid)) if kind == 3 else (GameState.member_hp(mid) < GameState.member_max_hp(mid))
			if needs:
				_target_sel = i
				break
		AudioManager.play_sfx("confirm")
		_mode = "item_target"
		_refresh()
		return


func _confirm_item_target() -> void:
	if _item_ids.is_empty():
		_mode = "items"
		_refresh()
		return
	_party_ids = GameState.active_party_ids()
	var iid := _item_ids[clampi(_item_sel, 0, _item_ids.size() - 1)]
	var it := DataStore.get_item(iid)
	var kind := int(it.get("kind", 0))
	var amt := int(it.get("amt", 0))
	var tid := _party_ids[clampi(_target_sel, 0, maxi(0, _party_ids.size() - 1))]
	if kind == 1:
		var before := GameState.member_hp(tid)
		var mx := GameState.member_max_hp(tid)
		if before >= mx:
			AudioManager.play_sfx("cancel")
			_sub_detail_lbl.text = "%s is already at full HP." % GameState.member_name(tid)
			return
		GameState.consume_item(iid)
		var after := mini(mx, before + amt)
		GameState.member_set_hp(tid, after)
		AudioManager.play_battle("item_%d" % iid)
		active = false
		visible = false
		request_dialogue.emit("", ["Used %s." % str(it.get("name", "Item")), "%d HP to %s." % [after - before, GameState.member_name(tid)]], true)
	elif kind == 3:
		var before := GameState.member_en(tid)
		var mx := GameState.member_max_en(tid)
		if before >= mx:
			AudioManager.play_sfx("cancel")
			_sub_detail_lbl.text = "%s is already at full EN." % GameState.member_name(tid)
			return
		GameState.consume_item(iid)
		var after := mini(mx, before + amt)
		GameState.member_set_en(tid, after)
		AudioManager.play_battle("item_%d" % iid)
		active = false
		visible = false
		request_dialogue.emit("", ["Used %s." % str(it.get("name", "Item")), "%s gets %d EN." % [GameState.member_name(tid), after - before]], true)


func handle_input() -> bool:
	if not active:
		return false
	match _mode:
		"spire_test":
			if Input.is_action_just_pressed("cancel"):
				_mode = "main"
				AudioManager.play_sfx("cancel")
			elif Input.is_action_just_pressed("confirm"):
				step_confirm()
				return true
			elif Input.is_action_just_pressed("move_up") or Input.is_action_just_pressed("move_down"):
				warp.move(-1 if Input.is_action_just_pressed("move_up") else 1)
				AudioManager.play_sfx("move")
			elif Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("move_right"):
				warp.change(-1 if Input.is_action_just_pressed("move_left") else 1)
				AudioManager.play_sfx("move")
			else:
				return true
			_refresh()
		"moss_test":
			if Input.is_action_just_pressed("cancel"):
				_mode = "main"
				AudioManager.play_sfx("cancel")
			elif Input.is_action_just_pressed("confirm"):
				step_confirm()
				return true
			elif Input.is_action_just_pressed("move_up") or Input.is_action_just_pressed("move_left"):
				moss_warp.change(-1)
				AudioManager.play_sfx("move")
			elif Input.is_action_just_pressed("move_down") or Input.is_action_just_pressed("move_right"):
				moss_warp.change(1)
				AudioManager.play_sfx("move")
			else:
				return true
			_refresh()
		"main":
			var index := _options.find(_sel)
			var right := _options.find(SETTINGS_INDEX)
			var target := index
			if Input.is_action_just_pressed("move_up"):
				target = maxi(0,index-1)
			elif Input.is_action_just_pressed("move_down"):
				target = mini(_options.size()-1,index+1)
			elif Input.is_action_just_pressed("move_left") and index >= right:
				target = mini(index-right,right-1)
			elif Input.is_action_just_pressed("move_right") and index < right:
				target = index+right
			if target != index:
				_sel = _options[target]
				AudioManager.play_sfx("move")
				_pause.select(target)
			elif Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("menu"):
				AudioManager.play_sfx("cancel"); close_menu()
			elif Input.is_action_just_pressed("confirm"):
				_activate_main()
		"keys":
			if Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel")
				_mode = "main"
				_refresh()
		"items":
			if Input.is_action_just_pressed("move_up") and _item_sel > 0:
				_item_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _item_sel + 1 < _item_ids.size():
				_item_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel"); _mode = "main"; _refresh()
			elif Input.is_action_just_pressed("confirm"):
				_use_selected_item()
		"item_target":
			if Input.is_action_just_pressed("move_up") and _target_sel > 0:
				_target_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _target_sel + 1 < _party_ids.size():
				_target_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel"); _mode = "items"; _refresh()
			elif Input.is_action_just_pressed("confirm"):
				_confirm_item_target()
		"magic_caster":
			if Input.is_action_just_pressed("move_up") and _char_sel > 0:
				_char_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _char_sel + 1 < _party_ids.size():
				_char_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel"); _mode = "main"; _refresh()
			elif Input.is_action_just_pressed("confirm"):
				AudioManager.play_sfx("confirm"); _skill_sel = 0; _mode = "magic_skill"; _refresh()
		"magic_skill":
			if Input.is_action_just_pressed("move_up") and _skill_sel > 0:
				_skill_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _skill_sel + 1 < _skill_ids.size():
				_skill_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel"); _mode = "magic_caster"; _refresh()
			elif Input.is_action_just_pressed("confirm") and not _skill_ids.is_empty():
				var chk := GameState.can_cast_field_skill(_party_ids[_char_sel], _skill_ids[_skill_sel])
				if bool(chk["ok"]):
					AudioManager.play_sfx("confirm"); _target_sel = 0; _mode = "magic_target"; _refresh()
				else:
					AudioManager.play_sfx("cancel")
		"magic_target":
			var m_caster := _party_ids[_char_sel]
			var m_sk := GameState.skill_for_member(m_caster,_skill_ids[_skill_sel])
			var m_targets := [m_caster] if int(m_sk.get("kind", 0)) == 8 else _party_ids
			if Input.is_action_just_pressed("move_up") and _target_sel > 0:
				_target_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _target_sel + 1 < m_targets.size():
				_target_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel"); _mode = "magic_skill"; _refresh()
			elif Input.is_action_just_pressed("confirm"):
				var sid := _skill_ids[_skill_sel]
				var tid: int = m_targets[clampi(_target_sel, 0, m_targets.size() - 1)]
				var res := GameState.cast_field_skill(m_caster, sid, tid)
				if bool(res["ok"]):
					AudioManager.play_battle("skill_%d" % sid)
					active = false
					visible = false
					request_dialogue.emit("", [str(res["msg1"]), str(res["msg2"])], true)
				else:
					AudioManager.play_sfx("cancel")
		"equip_char":
			if Input.is_action_just_pressed("move_up") and _char_sel > 0:
				_char_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _char_sel + 1 < _party_ids.size():
				_char_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel"); _mode = "main"; _refresh()
			elif Input.is_action_just_pressed("confirm"):
				AudioManager.play_sfx("confirm"); _slot_sel = 0; _mode = "equip_slot"; _refresh()
		"equip_slot":
			if Input.is_action_just_pressed("move_up") and _slot_sel > 0:
				_slot_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _slot_sel + 1 < _member_slots().size():
				_slot_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel")
				_mode = "status" if _equip_from_status else "equip_char"
				_refresh()
			elif Input.is_action_just_pressed("confirm"):
				AudioManager.play_sfx("confirm"); _pick_sel = 0; _mode = "equip_pick"; _refresh()
		"equip_pick":
			if Input.is_action_just_pressed("move_up") and _pick_sel > 0:
				_pick_sel -= 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("move_down") and _pick_sel + 1 < _pick_gear_ids.size():
				_pick_sel += 1; AudioManager.play_sfx("move"); _refresh()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel"); _mode = "equip_slot"; _refresh()
			elif Input.is_action_just_pressed("confirm") and not _pick_gear_ids.is_empty():
				step_confirm()
		"party_status", "status":
			var previous := Input.is_action_just_pressed("move_up") or Input.is_action_just_pressed("move_left")
			var following := Input.is_action_just_pressed("move_down") or Input.is_action_just_pressed("move_right")
			if (previous and _char_sel > 0) or (following and _char_sel+1 < _party_ids.size()):
				_char_sel += -1 if previous and _char_sel > 0 else 1
				AudioManager.play_sfx("move")
				if _mode == "party_status": _status_list.select(_char_sel)
				else: _refresh()
			elif Input.is_action_just_pressed("confirm"):
				step_confirm()
			elif Input.is_action_just_pressed("cancel"):
				AudioManager.play_sfx("cancel")
				_mode = "main" if _mode == "party_status" else "party_status"
				_refresh()
	return true


func _show_row_icon(row: int, id: int, gear: bool) -> void:
	var tex := AssetStore.get_inventory_icon(id,gear)
	_row_icons[row].texture=tex
	_row_icons[row].visible=tex!=null
	_sub_rows[row].position.x=26 if tex!=null else 12
	_sub_rows[row].size.x=274 if tex!=null else 288
