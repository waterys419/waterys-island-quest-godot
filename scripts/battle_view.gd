class_name BattleView
extends Control
## SNES-faithful turn-based battle right on the field (Chrono Trigger style).
## Party battles: every living ally picks an action, then every foe acts. Supports up to
## three foes, ally/foe targeting, Sunder, shell buffs, Guard, items, run, XP/gold/levels.

signal battle_ended(outcome: String, slot: int) # "win", "run", "lose"

const GUARD_CODE := 23
const ITEM_CODE := 100
const RUN_CODE := 101

var active: bool = false
var party_ids: Array[int] = [0]
var foes: Array[Dictionary] = []
var enemy_slot: int = 255 # 255 = quest Mossling, 254 = story boss
var _item_icons: Array[TextureRect] = []
var active_boss_id: String = ""
var exec_phase_two: bool = false
var no_run: bool = false
var b_turn: int = 0

# Legacy single-foe mirrors (kept for BattleStage/smoke and for the primary visual).
var enemy_key: String = "mossling"
var enemy_name: String = "Soggy Mossling"
var enemy_hp: int = 14
var enemy_max_hp: int = 14
var enemy_atk: int = 4
var enemy_def: int = 0
var enemy_xp: int = 5
var enemy_gold: int = 3
var enemy_drop: int = 0
var enemy_drop_gear: int = -1
var enemy_drop_pct: int = 0
var enemy_weak: int = 0

# Per-member battle buffs, keyed by member id.
var guard_by: Dictionary = {}
var pep_by: Dictionary = {}
var shell_by: Dictionary = {}
var shell_turns_by: Dictionary = {}
var sanctuary_turns: int = 0

# State machine: "msg", "menu", "target", "items", "win", "lose", "run"
var bstate: String = "msg"
var b_after: String = "menu"
var menu_list: Array[int] = []
var menu_sel: int = 0
var item_ids: Array[int] = []
var item_sel: int = 0
var target_mode: String = "foe" # "foe" or "ally"
var target_ids: Array[int] = []
var target_sel: int = 0
var pending_code: int = 0
var pending_item: int = -1
var actor_mid: int = 0
var turn_pos: int = 0
var enemy_turn_pos: int = 0
var win_step: int = 0
var drop_item_won: int = 0
var drop_gear_won: int = -1

var msg1: String = ""
var msg2: String = ""
var anim_t: float = 0.0
var enemy_flash: float = 0.0
var hero_flash: float = 0.0
var enemy_draw_pos: Vector2 = Vector2(236, 84)
var hero_draw_pos: Vector2 = Vector2(132, 84)

# Legacy globals used by very old callers/tests; mirrored from the current actor.
var guard_mode: int = 0
var pep_active: bool = false
var shell_kind: int = 0
var shell_turns: int = 0

const MENU_COLS := 2
const MENU_VISIBLE_ROWS := 3
const MENU_VISIBLE_SLOTS := 6

var _panel: Panel
var _party_lbl: Label
var _foe_lbl: Label
var _content_lbl: Label
var _opt_labels: Array[Label] = []
var _scroll_up_lbl: Label
var _scroll_dn_lbl: Label
var _menu_scroll_row: int = 0
var _item_scroll_row: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	_panel = Panel.new()
	_panel.position = Vector2(10, 114)
	_panel.size = Vector2(364, 98)
	_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	add_child(_panel)

	_party_lbl = UiTheme.make_label("", 8, UiTheme.COL_GOLD)
	_party_lbl.position = Vector2(8, 3)
	_party_lbl.size = Vector2(188, 37)
	_party_lbl.add_theme_constant_override("line_spacing", 0)
	_party_lbl.clip_text = true
	_panel.add_child(_party_lbl)

	_foe_lbl = UiTheme.make_label("", 8, UiTheme.COL_ACCENT)
	_foe_lbl.position = Vector2(198, 3)
	_foe_lbl.size = Vector2(158, 37)
	_foe_lbl.add_theme_constant_override("line_spacing", 0)
	_foe_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_foe_lbl.clip_text = true
	_panel.add_child(_foe_lbl)

	var sep := ColorRect.new()
	sep.position = Vector2(8, 42)
	sep.size = Vector2(348, 1)
	sep.color = Color("#8fb0f0", 0.6)
	_panel.add_child(sep)

	_content_lbl = UiTheme.make_label("", 8, UiTheme.COL_TEXT)
	_content_lbl.position = Vector2(12, 48)
	_content_lbl.size = Vector2(340, 44)
	_content_lbl.add_theme_constant_override("line_spacing", 4)
	_panel.add_child(_content_lbl)

	# Spacious 2-col x 3-row scrollable option grid (native 8px bitmap font = 12px height, 16px row pitch = 4px clear gap!)
	for i in range(MENU_VISIBLE_SLOTS):
		var lbl := UiTheme.make_label("", 8, UiTheme.COL_TEXT)
		var row := i / MENU_COLS
		var col := i % MENU_COLS
		lbl.position = Vector2(12 + col * 168, 46 + row * 16)
		lbl.size = Vector2(162, 13)
		lbl.clip_text = true
		_panel.add_child(lbl)
		_opt_labels.append(lbl)
		_item_icons.append(UiTheme.make_inventory_icon(_panel,Vector2(12+col*168,46+row*16)))

	_scroll_up_lbl = UiTheme.make_label("^", 8, UiTheme.COL_GOLD)
	_scroll_up_lbl.position = Vector2(348, 46)
	_scroll_up_lbl.size = Vector2(10, 13)
	_scroll_up_lbl.visible = false
	_panel.add_child(_scroll_up_lbl)

	_scroll_dn_lbl = UiTheme.make_label("v", 8, UiTheme.COL_GOLD)
	_scroll_dn_lbl.position = Vector2(348, 78)
	_scroll_dn_lbl.size = Vector2(10, 13)
	_scroll_dn_lbl.visible = false
	_panel.add_child(_scroll_dn_lbl)


func begin_battle(key: String, slot: int) -> void:
	begin_battle_group([key], slot)


func begin_battle_group(keys: Array, slot: int, boss_id: String = "") -> void:
	foes.clear()
	active_boss_id = boss_id
	exec_phase_two = false
	b_turn = 0
	var keys_use: Array = keys.duplicate()
	if keys_use.is_empty():
		keys_use = ["mossling"]
	var counts: Dictionary = {}
	for k in keys_use:
		var ks := str(k)
		counts[ks] = int(counts.get(ks, 0)) + 1
	var seen: Dictionary = {}
	for k in keys_use:
		var ks := str(k)
		var edata := DataStore.get_enemy(ks)
		if edata.is_empty():
			edata = DataStore.get_enemy("mossling")
			ks = "mossling"
		var label := str(edata.get("name", "Foe"))
		if int(counts.get(ks, 1)) > 1:
			var idx := int(seen.get(ks, 0))
			seen[ks] = idx + 1
			label += " " + char(65 + idx)
		var starting_hp := EnemyHealth.starting_hp(edata)
		foes.append({
			"key": ks,
			"name": label,
			"hp": starting_hp,
			"max_hp": starting_hp,
			"atk": int(edata.get("atk", 4)),
			"def": int(edata.get("def", 0)),
			"xp": int(edata.get("xp", 5)),
			"gold": int(edata.get("gold", 3)),
			"drop_item": int(edata.get("drop_item", 0)),
			"drop_gear": int(edata.get("drop_gear", -1)),
			"drop_pct": int(edata.get("drop_pct", 0)),
			"behaviour": int(edata.get("behaviour", 0)),
			"big": int(edata.get("big", 0)),
			"no_run": bool(edata.get("no_run", false)),
			"weak": 0,
			"sunder_user": -1,
			"sunder_turns": 0,
			"flash": 0.0
		})
	_sync_primary_foe()

	enemy_slot = slot
	no_run = (slot == 255 or not boss_id.is_empty())
	for f in foes:
		if bool(f.get("no_run", false)):
			no_run = true
	party_ids = GameState.active_party_ids()
	if party_ids.is_empty():
		party_ids = [0]
	guard_by.clear()
	pep_by.clear()
	shell_by.clear()
	shell_turns_by.clear()
	sanctuary_turns = 0
	win_step = 0
	drop_item_won = 0
	drop_gear_won = -1
	enemy_flash = 0.0
	hero_flash = 0.0
	anim_t = 0.0
	active = true
	visible = true
	turn_pos = 0
	enemy_turn_pos = 0
	bstate = "msg"
	AudioManager.play_music("battle")
	AudioManager.play_sfx("hit")
	_show_msg(_foe_intro(), "", "begin_party")


func _foe_intro() -> String:
	if foes.size() == 1:
		return "%s blocks the way!" % str(foes[0].get("name", "Foe"))
	return "%d foes block the way!" % foes.size()


func _sync_primary_foe() -> void:
	if foes.is_empty():
		return
	var f: Dictionary = foes[0]
	enemy_key = str(f.get("key", "mossling"))
	enemy_name = str(f.get("name", "Foe"))
	enemy_hp = int(f.get("hp", 0))
	enemy_max_hp = int(f.get("max_hp", 1))
	enemy_atk = int(f.get("atk", 4))
	enemy_def = int(f.get("def", 0))
	enemy_xp = int(f.get("xp", 0))
	enemy_gold = int(f.get("gold", 0))
	enemy_drop = int(f.get("drop_item", 0))
	enemy_drop_gear = int(f.get("drop_gear", -1))
	enemy_drop_pct = int(f.get("drop_pct", 0))
	enemy_weak = int(f.get("weak", 0))


func _actor_name() -> String:
	return GameState.member_name(actor_mid)


func _actor_hp() -> int:
	return GameState.member_hp(actor_mid)


func _build_menu() -> void:
	menu_list.clear()
	for sid in GameState.member_learned_skills(actor_mid):
		menu_list.append(int(sid))
	menu_list.append(GUARD_CODE)
	menu_list.append(ITEM_CODE)
	menu_list.append(RUN_CODE)


func _show_msg(a: String, b: String, after: String) -> void:
	msg1 = a
	msg2 = b
	b_after = after
	bstate = "msg"
	_refresh_ui()


func _show_menu() -> void:
	bstate = "menu"
	_build_menu()
	menu_sel = 0
	_sync_actor_legacy()
	_refresh_ui()


func _sync_actor_legacy() -> void:
	guard_mode = int(guard_by.get(actor_mid, 0))
	pep_active = bool(pep_by.get(actor_mid, false))
	shell_kind = int(shell_by.get(actor_mid, 0))
	shell_turns = int(shell_turns_by.get(actor_mid, 0))


func _refresh_ui() -> void:
	var plines: Array[String] = []
	for mid in party_ids:
		var alive := GameState.member_alive(mid)
		var mark := ">" if mid == actor_mid and (bstate == "menu" or bstate == "target" or bstate == "items") else " "
		var hp_txt := "DOWN" if not alive else "%d/%d" % [GameState.member_hp(mid), GameState.member_max_hp(mid)]
		if party_ids.size() <= 2:
			plines.append("%s%-7s %s E%d" % [mark, GameState.member_name(mid).left(7), hp_txt, GameState.member_en(mid)])
		elif plines.size() < 3:
			plines.append("%s%-7s %s" % [mark, GameState.member_name(mid).left(7), hp_txt])
	_party_lbl.text = "\n".join(plines)

	var flines: Array[String] = []
	for i in range(foes.size()):
		var f: Dictionary = foes[i]
		var hp := int(f.get("hp", 0))
		if hp > 0:
			flines.append("%s %d" % [str(f.get("name", "Foe")).left(15), hp])
	_foe_lbl.text = "\n".join(flines)

	var is_list := (bstate == "menu" or bstate == "items" or bstate == "target")
	_content_lbl.visible = not is_list
	_scroll_up_lbl.visible = false
	_scroll_dn_lbl.visible = false
	for i in range(MENU_VISIBLE_SLOTS):
		_opt_labels[i].visible = false
		_opt_labels[i].position.x=12+(i%MENU_COLS)*168
		_opt_labels[i].size.x=162
		_item_icons[i].visible=false

	if bstate == "menu":
		var total_rows := (menu_list.size() + MENU_COLS - 1) / MENU_COLS
		var sel_row := menu_sel / MENU_COLS
		if sel_row < _menu_scroll_row:
			_menu_scroll_row = sel_row
		elif sel_row >= _menu_scroll_row + MENU_VISIBLE_ROWS:
			_menu_scroll_row = sel_row - MENU_VISIBLE_ROWS + 1
		_menu_scroll_row = clampi(_menu_scroll_row, 0, maxi(0, total_rows - MENU_VISIBLE_ROWS))
		_scroll_up_lbl.visible = _menu_scroll_row > 0
		_scroll_dn_lbl.visible = (_menu_scroll_row + MENU_VISIBLE_ROWS) < total_rows
		for slot in range(MENU_VISIBLE_SLOTS):
			var idx := _menu_scroll_row * MENU_COLS + slot
			if idx >= menu_list.size():
				continue
			var code := menu_list[idx]
			var txt := ""
			if code == ITEM_CODE:
				txt = "Item"
			elif code == RUN_CODE:
				txt = "Run"
			elif code == GUARD_CODE:
				txt = "Guard"
			else:
				var sk := DataStore.get_skill(code)
				var cost := int(sk.get("cost", 0))
				txt = str(sk.get("name", ""))
				if cost > 0:
					txt += " (%d)" % cost
			var mark := "> " if idx == menu_sel else "  "
			_opt_labels[slot].visible = true
			_opt_labels[slot].text = mark + txt
			_opt_labels[slot].add_theme_color_override("font_color", UiTheme.COL_GOLD if idx == menu_sel else UiTheme.COL_TEXT)
	elif bstate == "items":
		if item_ids.is_empty():
			_content_lbl.visible = true
			_content_lbl.text = "The bag is empty."
		else:
			var total_rows := (item_ids.size() + MENU_COLS - 1) / MENU_COLS
			var sel_row := item_sel / MENU_COLS
			if sel_row < _item_scroll_row:
				_item_scroll_row = sel_row
			elif sel_row >= _item_scroll_row + MENU_VISIBLE_ROWS:
				_item_scroll_row = sel_row - MENU_VISIBLE_ROWS + 1
			_item_scroll_row = clampi(_item_scroll_row, 0, maxi(0, total_rows - MENU_VISIBLE_ROWS))
			_scroll_up_lbl.visible = _item_scroll_row > 0
			_scroll_dn_lbl.visible = (_item_scroll_row + MENU_VISIBLE_ROWS) < total_rows
			for slot in range(MENU_VISIBLE_SLOTS):
				var idx := _item_scroll_row * MENU_COLS + slot
				if idx >= item_ids.size():
					continue
				var iid := item_ids[idx]
				var icon_tex := AssetStore.get_inventory_icon(iid)
				_item_icons[slot].texture=icon_tex
				_item_icons[slot].visible=icon_tex!=null
				if icon_tex!=null:
					_opt_labels[slot].position.x+=14
					_opt_labels[slot].size.x-=14
				var it := DataStore.get_item(iid)
				var mark := "" if icon_tex!=null else ("> " if idx == item_sel else "  ")
				_opt_labels[slot].visible = true
				_opt_labels[slot].text = "%s%s x%d" % [mark, str(it.get("name", "")), int(GameState.inv.get(iid, 0))]
				_opt_labels[slot].add_theme_color_override("font_color", UiTheme.COL_GOLD if idx == item_sel else UiTheme.COL_TEXT)
	elif bstate == "target":
		# Crisp 1-column spacious target list (row 0 = prompt hint, rows 1..3 = up to 3 foes/allies, or 2-col if >3)
		for idx in range(mini(target_ids.size(), MENU_VISIBLE_SLOTS)):
			var slot := (idx * MENU_COLS) if target_ids.size() <= MENU_VISIBLE_ROWS else idx
			var mark := "> " if idx == target_sel else "  "
			var label_txt := ""
			if target_mode == "foe":
				var f: Dictionary = foes[target_ids[idx]]
				label_txt = "%s%s  HP %d" % [mark, str(f.get("name", "Foe")), int(f.get("hp", 0))]
			else:
				var mid := target_ids[idx]
				var hp := GameState.member_hp(mid)
				var hp_s := "DOWN" if hp <= 0 else "%d/%d" % [hp, GameState.member_max_hp(mid)]
				label_txt = "%s%s  HP %s" % [mark, GameState.member_name(mid), hp_s]
			_opt_labels[slot].visible = true
			_opt_labels[slot].text = label_txt
			_opt_labels[slot].add_theme_color_override("font_color", UiTheme.COL_GOLD if idx == target_sel else UiTheme.COL_TEXT)
	else:
		_content_lbl.text = msg1 if msg2.is_empty() else (msg1 + "\n" + msg2)
	queue_redraw()


func get_layout_audit() -> Dictionary:
	## Smoke-test helper verifying real rendered font bounds: zero vertical/horizontal overlap,
	## >= 3px clear gap between rows, zero text clipping, and 100% enclosed inside _panel!
	var ok := true
	var reason := ""
	var rects: Array[Rect2] = []
	var panel_rect := Rect2(Vector2.ZERO, _panel.size)
	var font := UiTheme.get_pixel_font()
	var line_h := font.get_height(8) if font != null else 12.0
	for lbl in _opt_labels:
		if not lbl.visible:
			continue
		var txt_w := font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x if font != null else float(lbl.text.length() * 8)
		if txt_w > lbl.size.x:
			ok = false
			reason = "clip_x:'%s' w=%.1f > %.1f" % [lbl.text, txt_w, lbl.size.x]
		var r := Rect2(lbl.position, Vector2(lbl.size.x, line_h))
		if not panel_rect.encloses(r):
			ok = false
			reason = "overflow:%s in %s" % [str(r), str(panel_rect)]
		# Inflate vertically by 1.5px on each side to require >= 3px clear vertical breathing room!
		var padded := r.grow_individual(0.0, 1.5, 0.0, 1.5)
		for prev in rects:
			if prev.intersects(padded):
				ok = false
				reason = "squeeze:%s vs %s" % [str(prev), str(r)]
		rects.append(r)
	return {
		"ok": ok,
		"reason": reason,
		"visible_slots": rects.size(),
		"total_choices": menu_list.size() if bstate == "menu" else (item_ids.size() if bstate == "items" else target_ids.size()),
		"scroll_down": _scroll_dn_lbl.visible,
		"scroll_up": _scroll_up_lbl.visible,
	}


func choose_menu_index(idx: int) -> void:
	if bstate != "menu":
		return
	menu_sel = clampi(idx, 0, menu_list.size() - 1)
	_activate_menu()


func move_target_cursor(delta: int) -> void:
	if bstate != "target" or target_ids.is_empty():
		return
	target_sel = posmod(target_sel + delta, target_ids.size())
	AudioManager.play_sfx("move")
	_refresh_ui()


func get_active_target_info() -> Dictionary:
	## Single source of truth for the live stage target arrow (foes, bosses, and allies for heals/items).
	if not active or bstate != "target" or target_ids.is_empty():
		return {"active": false, "mode": "", "slot_index": -1, "target_id": -1}
	var idx := clampi(target_sel, 0, target_ids.size() - 1)
	var tid: int = target_ids[idx]
	if target_mode == "foe":
		if tid < 0 or tid >= foes.size() or int(foes[tid].get("hp", 0)) <= 0:
			return {"active": false, "mode": "foe", "slot_index": -1, "target_id": tid}
		return {"active": true, "mode": "foe", "slot_index": tid, "target_id": tid}
	var slot_idx := party_ids.find(tid)
	if slot_idx < 0:
		return {"active": false, "mode": "ally", "slot_index": -1, "target_id": tid}
	return {"active": true, "mode": "ally", "slot_index": slot_idx, "target_id": tid}


func get_classic_target_arrow_rect() -> Rect2:
	## Computes the 16x16 Classic stage target arrow rect directly above the active target sprite.
	var info := get_active_target_info()
	if not bool(info["active"]):
		return Rect2()
	var slot_idx := int(info["slot_index"])
	var arrow_bob := roundf(sin(anim_t * 8.0) * 2.0)
	if str(info["mode"]) == "foe":
		var foe_xs: Array[float] = [248.0, 292.0, 334.0]
		var foe_ys: Array[float] = [84.0, 70.0, 98.0]
		if slot_idx < 0 or slot_idx >= foe_xs.size() or slot_idx >= foes.size():
			return Rect2()
		var fsize := 24.0 if int(foes[slot_idx].get("big", 0)) > 0 else 20.0
		var ax: float = foe_xs[slot_idx] + fsize * 0.5 - 8.0
		var ay: float = maxf(2.0, foe_ys[slot_idx] - 18.0 + arrow_bob)
		return Rect2(ax, ay, 16.0, 16.0)
	var slots: Array[Vector2] = [Vector2(76, 84), Vector2(124, 88), Vector2(168, 82)]
	if slot_idx < 0 or slot_idx >= slots.size():
		return Rect2()
	var posv: Vector2 = slots[slot_idx]
	return Rect2(posv.x, maxf(2.0, posv.y - 34.0 + arrow_bob), 16.0, 16.0)


func _activate_menu() -> void:
	var code := menu_list[menu_sel]
	if code == ITEM_CODE:
		item_ids.clear()
		var keys := GameState.inv.keys()
		keys.sort()
		for k in keys:
			if int(GameState.inv[k]) > 0:
				item_ids.append(int(k))
		if item_ids.is_empty():
			AudioManager.play_sfx("cancel")
			_show_msg("The bag is empty.", "", "after_ally")
			return
		item_sel = 0
		bstate = "items"
		AudioManager.play_sfx("confirm")
		_refresh_ui()
		return

	if code == RUN_CODE:
		if no_run:
			AudioManager.play_sfx("cancel")
			_show_msg("No running from this one!", "", "after_ally")
			return
		if randi() % 10 < 7:
			AudioManager.play_sfx("confirm")
			msg1 = "You got away!"
			msg2 = ""
			bstate = "run"
			_refresh_ui()
			return
		AudioManager.play_sfx("cancel")
		_show_msg("Couldn't get away!", "", "after_ally")
		return

	if code == GUARD_CODE:
		guard_by[actor_mid] = 1
		_show_msg("%s guards." % _actor_name(), "Half damage this round.", "after_ally")
		AudioManager.play_sfx("confirm")
		return

	var sk := DataStore.get_skill(code)
	var cost := int(sk.get("cost", 0))
	if GameState.member_en(actor_mid) < cost:
		AudioManager.play_sfx("cancel")
		_show_msg("Not enough EN!", "Pick something else.", "menu")
		return
	AudioManager.play_sfx("confirm")
	_begin_skill_action(sk)


func _begin_skill_action(sk: Dictionary) -> void:
	var kind := int(sk.get("kind", 0))
	if kind == 7 or kind == 5 or kind == 10 or kind == 11:
		_execute_skill(sk, -1)
		return
	if kind == 6:
		_begin_target("foe", int(sk.get("id", 0)), -1)
		return
	if kind == 0 or kind == 3:
		_begin_target("foe", int(sk.get("id", 0)), -1)
		return
	if kind == 1 or kind == 4:
		_begin_target("ally", int(sk.get("id", 0)), -1)
		return
	# Shield Up / Smoke Puff / Guard-like self skills
	_execute_skill(sk, actor_mid)


func _begin_target(mode: String, code: int, item_id: int) -> void:
	target_mode = mode
	pending_code = code
	pending_item = item_id
	target_ids.clear()
	if mode == "foe":
		for i in range(foes.size()):
			if int(foes[i].get("hp", 0)) > 0:
				target_ids.append(i)
		if target_ids.is_empty():
			_after_ally()
			return
	else:
		for mid in party_ids:
			if GameState.member_alive(mid):
				target_ids.append(mid)
		if target_ids.is_empty():
			_after_ally()
			return
	target_sel = 0
	bstate = "target"
	AudioManager.play_sfx("move")
	_refresh_ui()


func _confirm_target() -> void:
	if target_ids.is_empty():
		return
	var target := target_ids[target_sel]
	AudioManager.play_sfx("confirm")
	if pending_item >= 0:
		_execute_item(pending_item, target)
		return
	var sk := DataStore.get_skill(pending_code)
	_execute_skill(sk, target)


func _select_item() -> void:
	if item_ids.is_empty():
		bstate = "menu"
		_refresh_ui()
		return
	var iid := item_ids[item_sel]
	var it := DataStore.get_item(iid)
	var kind := int(it.get("kind", 0))
	if kind == 5:
		for mid in party_ids:
			if not GameState.member_alive(mid):
				_execute_item(iid, mid)
				return
		_show_msg("Nobody is down right now.", "", "menu")
		return
	if kind == 2:
		_execute_item(iid, -1)
		return
	if kind == 1 or kind == 3 or kind == 4:
		_begin_target("ally", ITEM_CODE, iid)
		return
	_execute_item(iid, actor_mid)


func _execute_skill(sk: Dictionary, target: int) -> void:
	var cost := int(sk.get("cost", 0))
	if GameState.member_en(actor_mid) < cost:
		_show_msg("Not enough EN!", "", "menu")
		return
	GameState.member_set_en(actor_mid, GameState.member_en(actor_mid) - cost)
	var kind := int(sk.get("kind", 0))
	var spow := int(sk.get("pow", 0))
	var magic := bool(sk.get("magic", false))
	var title := "%s: %s!" % [_actor_name(), str(sk.get("name", ""))]
	var detail := ""

	match kind:
		0, 3, 7:
			var targets: Array[int] = []
			if kind == 7:
				for i in range(foes.size()):
					if int(foes[i].get("hp", 0)) > 0:
						targets.append(i)
			else:
				targets = [target]
			var total := 0
			for ti in targets:
				var res := _damage_foe(ti, spow, magic)
				total += int(res["dmg"])
				if bool(res["killed"]):
					detail += " Down!"
				elif kind == 3:
					foes[ti]["weak"] = 2
					detail += " Sluggish!"
			detail = ("%d damage!" % total) + detail
			AudioManager.play_sfx("hit")
		1, 8:
			var healed := _heal_hp(target, spow + GameState.member_atk(actor_mid) / 2)
			detail = "%d HP to %s." % [healed, GameState.member_name(target)]
			AudioManager.play_sfx("heal")
		2:
			guard_by[actor_mid] = spow
			detail = "Vanishes in smoke!" if spow == 2 else "Braces for the next hit."
			AudioManager.play_sfx("confirm")
		4:
			pep_by[target] = true
			detail = "%s feels pumped!" % GameState.member_name(target)
			AudioManager.play_sfx("confirm")
		5:
			var healed := 0
			for mid in party_ids:
				if GameState.member_alive(mid):
					var before5 := GameState.member_hp(mid)
					GameState.member_set_hp(mid, before5 + spow + GameState.member_atk(actor_mid) / 2)
					healed += GameState.member_hp(mid) - before5
			detail = "The party recovers %d HP." % healed
			AudioManager.play_sfx("heal")
		6:
			if target >= 0 and target < foes.size():
				foes[target]["sunder_user"] = actor_mid
				foes[target]["sunder_turns"] = 6
				detail = "%s must attack %s for 6 turns." % [foes[target]["name"], _actor_name()]
			AudioManager.play_sfx("confirm")
		9:
			guard_by[actor_mid] = 1
			detail = "Guards. Half damage."
			AudioManager.play_sfx("confirm")
		10:
			var revived := 0
			for mid in party_ids:
				var before10 := GameState.member_hp(mid)
				if before10 <= 0:
					revived += 1
				GameState.member_set_hp(mid, before10 + spow + GameState.member_atk(actor_mid) / 2)
			detail = "Spring rain heals all.%s" % (" %d revived!" % revived if revived > 0 else "")
			AudioManager.play_sfx("heal")
		11:
			sanctuary_turns = 1
			detail = "A gentle ward covers the party."
			AudioManager.play_sfx("confirm")

	_after_skill_message(title, detail)


func _damage_foe(fi: int, spow: int, magic: bool) -> Dictionary:
	if fi < 0 or fi >= foes.size():
		return {"dmg": 0, "killed": false}
	var f: Dictionary = foes[fi]
	if int(f.get("hp", 0)) <= 0:
		return {"dmg": 0, "killed": false}
	var dmg := spow + GameState.member_atk(actor_mid) + (randi() % 3)
	if int(shell_turns_by.get(actor_mid, 0)) > 0:
		if int(shell_by.get(actor_mid, 0)) == 4 and magic:
			dmg += 4
		if int(shell_by.get(actor_mid, 0)) == 6 and not magic:
			dmg += 4
	if bool(pep_by.get(actor_mid, false)):
		dmg += dmg / 2
		pep_by[actor_mid] = false
	var mighty := (randi() % 16 == 0) or (int(shell_turns_by.get(actor_mid, 0)) > 0 and int(shell_by.get(actor_mid, 0)) == 9 and randi() % 10 < 3)
	if mighty:
		dmg += dmg / 2
	dmg = maxi(1, dmg - int(f.get("def", 0)))
	dmg *= GameState.debug_damage
	dmg = mini(dmg, int(f.get("hp", 0)))
	f["hp"] = int(f.get("hp", 0)) - dmg
	f["flash"] = 0.25
	enemy_flash = 0.25
	_sync_primary_foe()
	return {"dmg": dmg, "killed": int(f.get("hp", 0)) <= 0}


func _execute_item(iid: int, target: int) -> void:
	var it := DataStore.get_item(iid)
	if int(GameState.inv.get(iid, 0)) <= 0:
		_show_msg("The bag is empty.", "", "after_ally")
		return
	GameState.consume_item(iid)
	var kind := int(it.get("kind", 0))
	var amt := int(it.get("amt", 0))
	var title := "Used %s." % str(it.get("name", "Item"))
	var detail := ""
	if kind == 1 and target >= 0:
		var healed := _heal_hp(target, amt)
		detail = "%d HP to %s." % [healed, GameState.member_name(target)]
		AudioManager.play_sfx("heal")
	elif kind == 2:
		var healed := 0
		for mid in party_ids:
			if GameState.member_alive(mid):
				healed += _heal_hp(mid, amt)
		detail = "Everyone recovers %d HP." % healed
		AudioManager.play_sfx("heal")
	elif kind == 3 and target >= 0:
		GameState.member_set_en(target, GameState.member_en(target) + amt)
		detail = "%s gets %d EN." % [GameState.member_name(target), amt]
		AudioManager.play_sfx("heal")
	elif kind == 5 and target >= 0:
		_heal_hp(target, amt)
		detail = "%s is back up!" % GameState.member_name(target)
		AudioManager.play_sfx("heal")
	elif kind == 4 and target >= 0:
		shell_by[target] = iid
		shell_turns_by[target] = 4
		detail = "The shell glows! (4 turns)"
		AudioManager.play_sfx("chest")
	_after_skill_message(title, detail)


func _after_skill_message(title: String, detail: String) -> void:
	_sync_primary_foe()
	if _begin_exec_transform(): return
	if _all_foes_dead():
		_advance_win()
		return
	_show_msg(title, detail, "after_ally")


func _start_round() -> void:
	turn_pos = 0
	_start_ally_turn()


func _start_ally_turn() -> void:
	while turn_pos < party_ids.size() and not GameState.member_alive(party_ids[turn_pos]):
		turn_pos += 1
	if turn_pos >= party_ids.size():
		if _all_party_down():
			_lose_battle()
		else:
			_start_enemy_phase()
		return
	actor_mid = party_ids[turn_pos]
	_sync_actor_legacy()
	_show_menu()


func _after_ally() -> void:
	if _begin_exec_transform(): return
	if _all_foes_dead():
		_advance_win()
		return
	if _all_party_down():
		_lose_battle()
		return
	turn_pos += 1
	_start_ally_turn()


func _start_enemy_phase() -> void:
	enemy_turn_pos = 0
	_enemy_step()


func _enemy_step() -> void:
	if _all_party_down():
		_lose_battle()
		return
	while enemy_turn_pos < foes.size() and int(foes[enemy_turn_pos].get("hp", 0)) <= 0:
		enemy_turn_pos += 1
	if enemy_turn_pos >= foes.size():
		_end_round()
		return
	_enemy_act()


func _summon_foe(ekey: String) -> bool:
	## Exact SNES summon() (main.c:683-689): fills the first dead or empty foe slot up to 3 foes.
	var slot_idx := -1
	for i in range(3):
		if i >= foes.size() or int(foes[i].get("hp", 0)) <= 0:
			slot_idx = i
			break
	if slot_idx < 0:
		return false
	var edata := DataStore.get_enemy(ekey)
	if edata.is_empty():
		return false
	var starting_hp := EnemyHealth.starting_hp(edata, 12)
	var entry := {
		"key": ekey,
		"name": str(edata.get("name", "Foe")),
		"hp": starting_hp,
		"max_hp": starting_hp,
		"atk": int(edata.get("atk", 4)),
		"def": int(edata.get("def", 0)),
		"xp": int(edata.get("xp", 5)),
		"gold": int(edata.get("gold", 3)),
		"drop_item": int(edata.get("drop_item", 0)),
		"drop_gear": int(edata.get("drop_gear", -1)),
		"drop_pct": int(edata.get("drop_pct", 0)),
		"behaviour": int(edata.get("behaviour", 0)),
		"big": int(edata.get("big", 0)),
		"no_run": bool(edata.get("no_run", false)),
		"weak": 0,
		"sunder_user": -1,
		"sunder_turns": 0,
		"flash": 0.0
	}
	if slot_idx < foes.size():
		foes[slot_idx] = entry
	else:
		foes.append(entry)
	return true


# Return actual HP lost, or -1 for a dodge. Multi-target moves consume one
# weakening charge per living target, in the same order as ordinary hits.
func _hurt_member(foe: Dictionary, mid: int, extra: int = 0) -> int:
	var damage := int(foe.get("atk", 4)) + extra + (randi() % 3)
	if int(foe.get("weak", 0)) > 0:
		damage = damage / 2
		foe["weak"] = int(foe["weak"]) - 1
	var shell := int(shell_by.get(mid, 0))
	var shell_active := int(shell_turns_by.get(mid, 0)) > 0
	if shell_active and shell == 7:
		damage = maxi(1, damage - 3)
	damage = maxi(1, damage - (GameState.member_def(mid) / 2))
	if int(guard_by.get(mid, 0)) == 2 or (shell_active and shell == 8 and randi() % 10 < 3):
		return -1
	if int(guard_by.get(mid, 0)) == 1 or sanctuary_turns > 0:
		damage = (damage + 1) / 2
	return GameState.damage_member(mid, maxi(1, damage))


func _enemy_act() -> void:
	var f: Dictionary = foes[enemy_turn_pos]
	var beh := int(f.get("behaviour", 0))
	var fname := str(f.get("name", "Foe"))
	if _pattern_enemy_act(f, beh):
		return
	if str(f.get("key","")) == "kingbat":
		var phase := b_turn % 4
		if phase == 1:
			_show_msg("King Bat draws a deep breath!", "Sonic Shriek next turn — Guard!", "next_enemy")
			return
		if phase == 2:
			var total := 0
			for mid in party_ids:
				if GameState.member_alive(mid):
					var braced := int(guard_by.get(mid,0)) == 1 or sanctuary_turns > 0
					total += maxi(0,_hurt_member(f,mid,-2 if braced else 10))
			AudioManager.play_sfx("hit")
			_show_msg("King Bat unleashes Sonic Shriek!", "%d party damage. Guard muffles the blast." % total, "next_enemy")
			return
		if phase == 3:
			var helpers := 0
			for helper in foes:
				if str(helper.get("key",""))=="bat" and int(helper.get("hp",0))>0: helpers+=1
			if helpers<2 and _summon_foe("bat"):
				AudioManager.play_sfx("move")
				_show_msg("King Bat calls the roost!", "A Grumpy Bat joins the fight.", "next_enemy")
				return
	# Exact SNES main.c:800: Gull Captain (beh 4) whistles for another Sky Gull every 3rd turn when a slot is free!
	if beh == 4 and (b_turn % 3) == 2 and _summon_foe("gull"):
		AudioManager.play_sfx("move")
		_show_msg("%s whistles!" % fname, "Another gull dives in.", "next_enemy")
		return
	# Exact SNES main.c:800: Shade Warden (beh 7) summons a Candle Wisp every 3rd turn when a slot is free!
	if beh == 7 and (b_turn % 3) == 2 and _summon_foe("wisp"):
		AudioManager.play_sfx("move")
		_show_msg("%s calls a wisp!" % fname, "A Candle Wisp floats in.", "next_enemy")
		return
	# Exact SNES main.c:693-711: Drill Foreman (beh 5) 4-turn boss pattern!
	var foreman_drill := false
	if beh == 5:
		var phase := b_turn & 3
		if phase == 1:
			AudioManager.play_sfx("move")
			_show_msg("%s winds up!" % fname, "(Guard now!)", "next_enemy")
			return
		elif phase == 2:
			var total_dmg := 0
			var hit_any := false
			for mid in party_ids:
				if not GameState.member_alive(mid):
					continue
				var loss := _hurt_member(f, mid, 3)
				if loss >= 0:
					total_dmg += loss
					hit_any = true
			if hit_any:
				hero_flash = 0.28
				AudioManager.play_sfx("hit")
			_show_msg("MEGA DRILL!", "Hits everyone! (%d total)" % total_dmg, "next_enemy")
			return
		elif phase == 3 and _summon_foe("drone"):
			AudioManager.play_sfx("move")
			_show_msg("%s deploys a drone!" % fname, "A Frost Drone hovers in.", "next_enemy")
			return
		foreman_drill = true
	# Exact SNES main.c:802-803: Wisp (beh 3) heals an injured ally below 50% HP
	if beh == 3:
		for j in range(foes.size()):
			if j != enemy_turn_pos and int(foes[j].get("hp", 0)) > 0 and int(foes[j].get("hp", 0)) < int(foes[j].get("max_hp", 1)) / 2:
				foes[j]["hp"] = mini(int(foes[j].get("max_hp", 1)), int(foes[j].get("hp", 0)) + 10)
				AudioManager.play_sfx("heal")
				_show_msg("%s heals a friend!" % fname, "%s +10 HP." % str(foes[j].get("name", "Foe")), "next_enemy")
				return

	var target_mid := _pick_enemy_target(f)
	if target_mid < 0:
		_lose_battle()
		return
	if beh == 6 and randi() % 10 < 3:
		GameState.member_set_en(target_mid, maxi(0, GameState.member_en(target_mid) - 2))
		_show_msg(fname + " files a complaint!", GameState.member_name(target_mid) + " loses 2 EN.", "next_enemy")
		return

	# Exact SNES main.c:805: Sky Gull (beh 1) has a 30% chance to snatch 2..5 gold!
	if beh == 1 and GameState.gold > 0 and (randi() % 10) < 3:
		var stolen := mini(GameState.gold, 2 + (randi() % 4))
		GameState.gold -= stolen
		AudioManager.play_sfx("cancel")
		_show_msg("%s snatches gold!" % fname, "It took %d gold!" % stolen, "next_enemy")
		return

	var dmg := _hurt_member(f, target_mid, 4 if foreman_drill else 0)
	if dmg < 0:
		_show_msg("%s attacks!" % fname, "%s dodges!" % GameState.member_name(target_mid), "next_enemy")
		return
	if target_mid == 0:
		hero_flash = 0.25
	AudioManager.play_sfx("hit")

	var suffix := "." if GameState.member_hp(target_mid) > 0 else "! Down!"
	if (beh == 2 or beh == 7) and dmg > 0:
		f["hp"] = mini(int(f.get("max_hp", 1)), int(f.get("hp", 0)) + dmg / 2)
		suffix += " Drained!"
	var atk_title := ("%s uses Drill!" % fname) if foreman_drill else ("%s attacks!" % fname)
	_show_msg(atk_title, "%d to %s%s" % [dmg, GameState.member_name(target_mid), suffix], "next_enemy")


func _enemy_after() -> void:
	if _all_party_down():
		_lose_battle()
		return
	enemy_turn_pos += 1
	if enemy_turn_pos >= foes.size():
		_end_round()
	else:
		_enemy_step()


func _end_round() -> void:
	b_turn += 1
	for mid in party_ids:
		guard_by[mid] = 0
		if GameState.member_alive(mid) and GameState.member_en(mid) < GameState.member_max_en(mid):
			GameState.member_set_en(mid, GameState.member_en(mid) + 1)
		if int(shell_turns_by.get(mid, 0)) > 0:
			shell_turns_by[mid] = int(shell_turns_by.get(mid, 0)) - 1
	if sanctuary_turns > 0:
		sanctuary_turns -= 1
	turn_pos = 0
	_start_ally_turn()


func _all_foes_dead() -> bool:
	for f in foes:
		if int(f.get("hp", 0)) > 0:
			return false
	return true


func _all_party_down() -> bool:
	for mid in party_ids:
		if GameState.member_alive(mid):
			return false
	return true


func _lose_battle() -> void:
	AudioManager.play_sfx("cancel")
	msg1 = "The party is worn out..."
	msg2 = "Confirm: retry from last save"
	bstate = "lose"
	_refresh_ui()


func _advance_win() -> void:
	if win_step == 0:
		msg1 = "Victory!"
		msg2 = ""
		win_step = 1
		bstate = "win"
		AudioManager.play_sfx("levelup")
		_refresh_ui()
		return
	if win_step == 1:
		var total_xp := 0
		var total_gold := 0
		drop_item_won = 0
		drop_gear_won = -1
		for f in foes:
			total_xp += int(f.get("xp", 0))
			total_gold += int(f.get("gold", 0))
			if (randi() % 100) < int(f.get("drop_pct", 0)):
				var dg := int(f.get("drop_gear", -1))
				var di := int(f.get("drop_item", 0))
				if dg >= 0 and not GameState.gear_owned.has(dg):
					drop_gear_won = dg
				elif di > 0:
					drop_item_won = di
		GameState.gold = mini(9999, GameState.gold + total_gold)
		for mid in party_ids:
			if GameState.member_alive(mid):
				GameState.award_xp(mid, total_xp)
		GameState.revive_party_after_win()
		msg1 = "Got %d XP and %d gold." % [total_xp, total_gold]
		msg2 = ""
		win_step = 2
		AudioManager.play_sfx("levelup")
		_refresh_ui()
		return
	if win_step == 2:
		win_step = 3
		if drop_gear_won >= 0:
			GameState.give_gear(drop_gear_won)
			var gd := DataStore.get_gear(drop_gear_won)
			msg1 = "The foe dropped"
			msg2 = "%s!" % str(gd.get("name", "Gear"))
			AudioManager.play_sfx("chest")
			_refresh_ui()
			return
		if drop_item_won > 0 and int(GameState.inv.get(drop_item_won, 0)) < 9:
			GameState.give_item(drop_item_won, 1)
			msg1 = "The foe dropped"
			msg2 = "%s!" % str(DataStore.get_item(drop_item_won).get("name", "Item"))
			AudioManager.play_sfx("chest")
			_refresh_ui()
			return
	# Done -> back to world
	if enemy_slot == 255:
		GameState.foe_down = true
	else:
		GameState.foes_dead[enemy_slot] = true
		for foe in DataStore.get_map(GameState.map_id).get("foes",[]):
			if int(foe.get("slot",-1))==enemy_slot and foe.has("guard_flag"):
				GameState.flags[str(foe.guard_flag)] = true
	GameState.save_game()
	active = false
	visible = false
	battle_ended.emit("win", enemy_slot)


func step_confirm() -> void:
	if not active:
		return
	if bstate == "menu":
		_activate_menu()
	elif bstate == "items":
		_select_item()
	elif bstate == "target":
		_confirm_target()
	elif bstate == "msg":
		match b_after:
			"exec_transform":
				_summon_foe("the_winter_root" if active_boss_id=="founder" else "frostbyte_ex")
				_sync_primary_foe()
				if active_boss_id=="founder": _show_msg("He leaps into the seed:","THE WINTER ROOT wakes!","after_ally")
				else: _show_msg("He climbs into the Q4", "Mech: FROSTBYTE EX!", "after_ally")
			"begin_party":
				_start_round()
			"menu":
				_show_menu()
			"after_ally":
				_after_ally()
			"next_enemy":
				_enemy_after()
			"round_end":
				_end_round()
			_:
				_show_menu()
	elif bstate == "win":
		_advance_win()
	elif bstate == "run":
		active = false
		visible = false
		battle_ended.emit("run", enemy_slot)
	elif bstate == "lose":
		active = false
		visible = false
		battle_ended.emit("lose", enemy_slot)


func _cancel_current() -> void:
	if bstate == "target":
		bstate = "menu"
		AudioManager.play_sfx("cancel")
		_refresh_ui()
	elif bstate == "items":
		bstate = "menu"
		AudioManager.play_sfx("cancel")
		_refresh_ui()
	elif bstate == "msg" and b_after == "menu":
		bstate = "menu"
		_refresh_ui()


func _process(delta: float) -> void:
	if not active:
		return
	anim_t += delta
	if enemy_flash > 0.0:
		enemy_flash = maxf(0.0, enemy_flash - delta)
	if hero_flash > 0.0:
		hero_flash = maxf(0.0, hero_flash - delta)
	for f in foes:
		if float(f.get("flash", 0.0)) > 0.0:
			f["flash"] = maxf(0.0, float(f["flash"]) - delta)
	queue_redraw()


func _draw() -> void:
	if not active:
		return
	# When Modern Pixel v2 BattleStage is active on layer 0, BattleView only renders the crisp UI panel on UILayer!
	if SettingsManager.art_style == "v2" and AssetStore.has_art_v2:
		return
	# Subtle battle arena tint over the live classic field
	draw_rect(Rect2(0, 0, 384, 126), Color(0.04, 0.08, 0.14, 0.25))

	# Party on the left, facing right.
	var slots := [Vector2(76, 84), Vector2(124, 88), Vector2(168, 82)]
	for i in range(mini(party_ids.size(), 3)):
		var mid := party_ids[i]
		if not GameState.member_alive(mid):
			continue
		var flash: float = hero_flash if mid == 0 else 0.0
		if flash > 0.0 and int(anim_t * 24.0) % 2 == 0:
			continue
		var posv: Vector2 = slots[i]
		var fi := AssetStore.get_character_frame(GameState.member_role(mid), 3, int(anim_t * 3.0) % 2)
		draw_texture_rect(fi["tex"], Rect2(posv.x, posv.y - 16.0, 16.0, 32.0), false)
	if GameState.dog_shown():
		var dtex := AssetStore.get_prop_sprite("dog", int(anim_t * 4.0) % 2)
		draw_texture_rect(dtex, Rect2(52, 90, 16, 16), false)

	# Foe groups on the right.
	var foe_xs := [248.0, 292.0, 334.0]
	var foe_ys := [84.0, 70.0, 98.0]
	for i in range(mini(foes.size(), 3)):
		var f: Dictionary = foes[i]
		if int(f.get("hp", 0)) <= 0:
			continue
		var is_hit := float(f.get("flash", 0.0)) > 0.0
		if is_hit and int(anim_t * 24.0) % 2 == 0:
			continue
		var bob := 2.0 if (int(anim_t * 4.0) % 2 == 1 and not is_hit) else 0.0
		var fsize := 24.0 if int(f.get("big", 0)) > 0 else 20.0
		var ftex := AssetStore.get_prop_sprite(str(f.get("key", "mossling")), int(anim_t * 4.0) % 2)
		draw_texture_rect(ftex, Rect2(foe_xs[i], foe_ys[i] + bob, fsize, fsize), false)

	# Live animated target arrow over whoever is currently targeted on the Classic stage (foes, bosses, or allies!)
	var arrow_rect := get_classic_target_arrow_rect()
	if arrow_rect.size.x > 0.0:
		var is_ally := (target_mode == "ally")
		var atex := AssetStore.get_battle_target_arrow_tex(is_ally, int(anim_t * 6.0) % 2)
		if atex != null:
			draw_texture_rect(atex, arrow_rect, false)


func handle_input() -> bool:
	if not active:
		return false
	if bstate == "menu":
		if Input.is_action_just_pressed("move_up") and menu_sel >= MENU_COLS:
			menu_sel -= MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_down") and menu_sel + MENU_COLS < menu_list.size():
			menu_sel += MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_left") and (menu_sel % MENU_COLS) > 0:
			menu_sel -= 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_right") and (menu_sel % MENU_COLS) + 1 < MENU_COLS and menu_sel + 1 < menu_list.size():
			menu_sel += 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("confirm"):
			step_confirm()
	elif bstate == "items":
		if Input.is_action_just_pressed("move_up") and item_sel >= MENU_COLS:
			item_sel -= MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_down") and item_sel + MENU_COLS < item_ids.size():
			item_sel += MENU_COLS
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_left") and (item_sel % MENU_COLS) > 0:
			item_sel -= 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("move_right") and (item_sel % MENU_COLS) + 1 < MENU_COLS and item_sel + 1 < item_ids.size():
			item_sel += 1
			AudioManager.play_sfx("move")
			_refresh_ui()
		elif Input.is_action_just_pressed("cancel"):
			_cancel_current()
		elif Input.is_action_just_pressed("confirm"):
			step_confirm()
	elif bstate == "target":
		if Input.is_action_just_pressed("move_up") or Input.is_action_just_pressed("move_left"):
			move_target_cursor(-1)
		elif Input.is_action_just_pressed("move_down") or Input.is_action_just_pressed("move_right"):
			move_target_cursor(1)
		elif Input.is_action_just_pressed("cancel"):
			_cancel_current()
		elif Input.is_action_just_pressed("confirm"):
			step_confirm()
	else:
		if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("cancel"):
			step_confirm()
	return true


# Source main.c enemyAct phases 6/7. Return false only for an ordinary attack.
func _pattern_enemy_act(f: Dictionary, beh: int) -> bool:
	var name := str(f.get("name", "Foe"))
	var phase3 := b_turn % 3
	var phase4 := b_turn & 3
	match beh:
		8:
			if phase3 == 0:
				var mid := _pick_enemy_target(f)
				f["marked_member"] = mid
				_show_msg(name + " scans...", GameState.member_name(mid) + " is locked on!", "next_enemy")
			elif phase3 == 1:
				var mid := int(f.get("marked_member", -1))
				if mid not in party_ids or not GameState.member_alive(mid):
					mid = _pick_enemy_target(f)
				f.erase("marked_member")
				_pattern_hit(f, name + ": LASER!", 8, mid)
			elif not _pattern_summon("drone", name + ": backup!", "A Frost Drone flies in."):
				return false
		9:
			if phase4 == 1 and int(f.hp) < int(f.max_hp):
				f.hp = mini(int(f.max_hp), int(f.hp) + 30)
				AudioManager.play_sfx("heal")
				_show_msg(name + " buys a Pass!", "It heals 30 HP.", "next_enemy")
			elif phase4 == 2:
				_show_msg(name + ": FINALE soon!", "(Guard now!)", "next_enemy")
			elif phase4 == 3:
				_pattern_party_hit(f, name + ": SEASON FINALE!", 6)
			else:
				_pattern_hit(f, name + ": Gift Slam!", 2)
		10:
			if phase3 == 1:
				_pattern_party_hit(f, name + ": REVIEW TIME!", 0, 3, true)
			elif phase3 != 2 or not _pattern_summon("manager", name + " calls a manager!", "A Middle Manager joins."):
				_pattern_hit(f, name + ": Cold Memo!", 2, -1, true)
		11:
			if phase3 == 0:
				_pattern_hit(f, name + ": Cost Cutting!", 3, -1, false, true)
			elif phase3 == 2:
				if not _pattern_summon("secbot", name + ": Security!", "A Security Bot rolls in."):
					_pattern_party_hit(f, name + ": Q3 FREEZE!", 0)
			else:
				return false
		12:
			if phase4 == 1:
				_show_msg(name + " charges up!", "Q4 PROJECTION next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit(f, name + ": Q4 PROJECTION!", 8)
			elif phase4 == 3:
				_pattern_hit(f, name + ": Layoff Laser!", 4, _weakest_enemy_target(f))
			else:
				_pattern_hit(f, name + ": Takeover!", 5)
		13:
			if phase4 == 1:
				_show_msg(name + " paws the ground!", "STAMPEDE next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit(f, name + ": STAMPEDE!", 7)
			elif phase4 != 3 or not _pattern_summon("thornling", name + " roars!", "A Frost Thornling sprouts."):
				_pattern_hit(f, name + ": Gore!", 5)
		14:
			if phase4 == 0 and GameState.gold > 0:
				var loss := mini(GameState.gold, 5 + randi() % 6)
				GameState.gold -= loss
				_show_msg(name + ": AUDIT!", "He takes %d gold as a fee!" % loss, "next_enemy")
			elif phase4 == 1:
				_show_msg("Grudge raises the anchor!", "ANCHOR DROP next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit(f, "Grudge: ANCHOR DROP!", 8)
			elif phase4 != 3 or not _pattern_summon("deckhand", "Grudge: All hands!", "A Deckhand runs in."):
				_pattern_hit(f, "Grudge: Tusk Jab!", 6)
		15:
			if phase4 == 1:
				_show_msg(name + " breathes in...", "FROST NOVA next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit(f, name + ": FROST NOVA!", 4, 2)
			elif phase4 != 3 or not _pattern_summon("rimewisp", name + " calls a wisp!", "A Rime Wisp floats in."):
				_pattern_hit(f, name + ": Chill Touch!", 1, -1, true)
		16:
			if phase3 == 0:
				_pattern_hit(f, name + ": Fine Print!", 4, -1, false, true)
			elif phase3 == 1:
				if not _pattern_summon("deckhand", name + ": You're hired!", "A Deckhand runs in."):
					_pattern_hit(f, name + ": Golden Pen!", 8)
			else:
				_pattern_hit(f, "Founder: HOSTILE TAKEOVER!", 6, _weakest_enemy_target(f))
		17:
			if phase4 == 1:
				_show_msg("The seed glows white!", "ETERNAL WINTER next! Guard!", "next_enemy")
			elif phase4 == 2:
				_pattern_party_hit(f, "ETERNAL WINTER!", 8)
			elif phase4 == 3:
				f.hp = mini(int(f.max_hp), int(f.hp) + 30)
				_pattern_hit(f, name + ": Thaw Theft!", 4, -1, false, false, " +30 HP")
			else:
				_pattern_hit(f, name + ": Root Lash!", 6, -1, true, false, "", false)
		_:
			return false
	return true


func _pick_enemy_target(f: Dictionary) -> int:
	if int(f.get("sunder_turns", 0)) > 0:
		f.sunder_turns = int(f.sunder_turns) - 1
		var mid := int(f.get("sunder_user", -1))
		if mid in party_ids and GameState.member_alive(mid):
			return mid
	var living: Array[int] = []
	for mid in party_ids:
		if GameState.member_alive(mid):
			living.append(mid)
	return living[randi() % living.size()] if not living.is_empty() else -1


func _weakest_enemy_target(f: Dictionary) -> int:
	# Source consumes pickTarget/Sunder before overriding it with lowest absolute HP.
	var target := _pick_enemy_target(f)
	var hp := 999
	for mid in party_ids:
		if GameState.member_alive(mid) and GameState.member_hp(mid) < hp:
			hp = GameState.member_hp(mid)
			target = mid
	return target


func _pattern_summon(key: String, title: String, detail: String) -> bool:
	if not _summon_foe(key):
		return false
	_show_msg(title, detail, "next_enemy")
	return true


func _pattern_hit(f: Dictionary, title: String, extra: int, target: int = -1, drain: bool = false, cut_shell: bool = false, suffix: String = "", show_drain: bool = true) -> void:
	if target < 0:
		target = _pick_enemy_target(f)
	var loss := _hurt_member(f, target, extra)
	var detail := GameState.member_name(target) + " dodges!" if loss < 0 else "%d to %s%s" % [loss, GameState.member_name(target), "." if GameState.member_alive(target) else "! Down!"]
	if drain and loss > 0:
		f.hp = mini(int(f.max_hp), int(f.hp) + loss / 2)
		if show_drain:
			detail += " Drained!"
	if cut_shell:
		var had_shell := false
		for mid in party_ids:
			had_shell = had_shell or int(shell_turns_by.get(mid, 0)) > 0
			shell_turns_by[mid] = 0
		if had_shell:
			detail += " Shell cut!"
	if loss >= 0:
		hero_flash = 0.28
		AudioManager.play_sfx("hit")
	_show_msg(title, detail + suffix, "next_enemy")


func _pattern_party_hit(f: Dictionary, title: String, extra: int, en_loss: int = 0, review: bool = false) -> void:
	var total := 0
	for mid in party_ids:
		if not GameState.member_alive(mid):
			continue
		if en_loss > 0:
			GameState.member_set_en(mid, maxi(0, GameState.member_en(mid) - en_loss))
		var loss := _hurt_member(f, mid, extra)
		if loss >= 0:
			# Source REVIEW's displayed tally is half loss+1, but actual damage is full hurt().
			total += loss / 2 + 1 if review else loss
	var detail := "%d damage to the party!" % total
	if review:
		detail = "Everyone -3 EN, %d dmg." % total
	elif en_loss > 0:
		detail = "%d dmg, everyone -2 EN." % total
	hero_flash = 0.28
	AudioManager.play_sfx("hit")
	_show_msg(title, detail, "next_enemy")


func _begin_exec_transform() -> bool:
	# Source main.c:871-880: transform body slot0 once, before awarding victory,
	# even while security adds survive. Keep the same battle and party resources.
	if active_boss_id not in ["exec","founder"] or exec_phase_two or foes.is_empty() or _all_party_down(): return false
	if str(foes[0].key)!=("founder_frost" if active_boss_id=="founder" else "vp_frostbyte") or int(foes[0].hp)>0: return false
	exec_phase_two=true
	if active_boss_id=="founder": _show_msg("Founder Frost: You can't","cancel a CONTRACT!","exec_transform")
	else: _show_msg("VP Frostbyte: Fine. Let's", "take this OFFLINE!", "exec_transform")
	return true


func _heal_hp(target: int, amount: int) -> int:
	# SNES healOne: cap after Spirit Shell +6; caller decides revival eligibility.
	if int(shell_by.get(target,0))==5 and int(shell_turns_by.get(target,0))>0:
		amount+=6
	var before := GameState.member_hp(target)
	GameState.member_set_hp(target,before+amount)
	return GameState.member_hp(target)-before
