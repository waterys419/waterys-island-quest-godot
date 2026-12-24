extends Node

# Membership frozen from the approved tables, independent of live skill data.
const ROSTERS = [
	[0, 1, 2, 3, 32, 22, 28, 1000, 1001, 1002, 1003, 1004, 1005],
	[4, 5, 6, 7, 22, 28, 1006, 1007, 1008, 1009, 1010, 1011],
	[8, 9, 10, 11, 22, 28, 1012, 1013, 1014, 1015, 1016, 1017],
	[12, 13, 14, 15, 22, 28, 19, 1018, 1019, 1020, 1021, 1022, 1023],
	[16, 17, 18, 19, 24, 25, 29, 1024, 1025, 1026, 1027, 1028, 1029],
	[20, 21, 22, 26, 27, 30, 31, 1030, 1031, 1032, 1033, 1034, 1035],
	[1100, 1101, 1108, 1102, 1105, 1106, 1103, 1104, 1107, 1109, 1111, 1110],
	[1100, 1101, 1108, 1102, 22, 28, 1105, 1106, 1103, 1104, 1107, 1109, 1111, 1110],
]
const MAGIC = [1,3,13,15,18,19,24,25,29,32,1000,1001,1002,1003,1004,1005,1018,1019,1020,1021,1022,1023,1024,1025,1026,1027,1028,1029,1101,1102,1103,1104,1105,1106,1107,1108,1109,1110,1111]
var checks := 0
var failed := 0
var b

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(note)

func layout() -> void:
	var panel:Rect2=b._panel.get_rect()
	check(panel.position.y>=119 and panel.end.y<b._party_panel.position.y,"Menu clears stage and strip")
	if b.bstate=="menu" and b.menu_layer==0:
		check(panel.get_area()+b._party_panel.get_rect().get_area()<384*216*0.25,"Split command coverage")
	check(b._heading.visible==(b.bstate=="menu" and b.menu_layer==0),"Heading only on root menu")
	if b.force_classic:
		check(not panel.intersects(Rect2(334,100,24,24)),"Clears lowest classic enemy during bob")
	else:
		for foot in BattleStage.FOE_FEET:
			check(panel.position.y>foot.y/2+3,"Clears HD enemy including bob")
	var controls := []
	for cell in b._opt_labels + [b._heading,b._ultimate_caption, b._scroll_up_lbl, b._scroll_dn_lbl]:
		if not cell.visible: continue
		var rect: Rect2 = cell.get_rect()
		var end_x := 0.0
		check(Rect2(Vector2.ZERO,b._panel.size).encloses(rect), "Panel overflow "+cell.text)
		if cell.title.is_empty():
			check(cell.text in ["^","v"], "Scroll marker")
		for native in [true,false]:
			if cell.title.is_empty(): continue
			end_x = 0.0
			for part in cell.runs(native):
				var run: Rect2 = cell.run_rect(part)
				check(Rect2(Vector2.ZERO,rect.size).encloses(run) and run.position.x >= end_x, "Clipped or overlapping "+cell.text+" "+str(run))
				end_x = run.end.x
		for other in controls:
			check(not rect.intersects(other), "Overlap "+cell.text)
		controls.append(rect)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	GameState.save_path = "user://battle-menu-test.json"
	b = load("res://scripts/battle_view.gd").new()
	add_child(b)
	b.set_process(false)
	var seen := {23:true}
	check(DataStore.get_skill(23).menu_category == "skills", "Guard category")
	for role in ROSTERS.size():
		var mid := role-3 if role in [4,5,6] else 0
		var basic: int = ROSTERS[role][0]
		GameState.new_game(GameState.WARLOCK_CLASS if role == 7 else (0 if mid else role))
		GameState.lv = 18
		GameState.join_waterys()
		GameState.join_gamersnacks()
		if role == 6: GameState.recruit_warlock()
		for flag in "SUNDER DAWN KIND_H MEND_W KIND_W RECORDS HRSHADE WRAITH OVERSEER BRINDLE BRAM THORNHORN".split(" "):
			GameState.flags[flag] = true
		GameState.heal_all()
		b.begin_battle_group(["mossling","mossling"],7)
		b.step_confirm()
		b.actor_mid = mid
		b._show_menu()
		await get_tree().process_frame
		layout()
		b._cancel_current()
		check(b.menu_list == [basic,b.SKILLS_CODE,b.MAGIC_CODE,b.ITEM_CODE,23,b.RUN_CODE] and b.menu_sel == 0,"Root")
		var expected := [[],[]]
		expected[1 if role in [0,3,4,6,7] else 0].append(b.ULTIMATE_CODE)
		for sid in ROSTERS[role]:
			seen[sid] = true
			var category := "attack" if sid == basic else ("magic" if sid in MAGIC else "skills")
			check(DataStore.get_skill(sid).get("menu_category") == category,"Category "+str(sid))
			if sid != basic: expected[int(sid in MAGIC)].append(sid)
		for index in [1,2]:
			b.choose_menu_index(index)
			if expected[index-1].is_empty():
				check(b.bstate == "msg" and b.msg1 == "No abilities learned","Empty category")
				b._cancel_current()
				continue
			check(b.menu_list == expected[index-1],"Role %d actual %s expected %s"%[role,b.menu_list,expected[index-1]])
			for i in range(b.menu_list.size()):
				b.menu_sel = i
				b._refresh_ui()
				layout()
			b._cancel_current()
			check(b.menu_sel == index and b.menu_layer == 0,"Back to root")
		if role == 0:
			b.choose_menu_index(2)
			check(b.menu_list[b.menu_sel] == 1005,"Remember selection")
			b.choose_menu_index(b.menu_list.find(1003))
			check(b.bstate == "target","Prism target")
			layout()
			var scroll: int = b._menu_scroll_row
			b._cancel_current()
			check(b.menu_list[b.menu_sel] == 1003 and scroll > 0 and b._menu_scroll_row == scroll,"Restore Prism")
			b.choose_menu_index(0)
			check(b.bstate == "msg" and b.menu_layer == b.MAGIC_CODE,"Charging")
			b.step_confirm()
			b._cancel_current()
			GameState.inv.clear()
			b.choose_menu_index(3)
			check(b.bstate == "msg" and b.b_after == "menu","Empty Items")
			b._cancel_current()
			for iid in range(1,17): GameState.give_item(iid,9)
			b.choose_menu_index(3)
			for i in range(b.item_ids.size()):
				b.item_sel = i
				b._refresh_ui()
				layout()
			b.item_sel = 0
			b._refresh_ui()
			b._select_item()
			check(b.bstate == "target","Item target")
			layout()
			b._cancel_current()
			check(b.bstate == "items" and GameState.inv[1] == 9,"No consumption")
			b._cancel_current()
			check(b.menu_sel == 3,"Items origin")
		if role == 3:
			b.choose_menu_index(2)
			b.choose_menu_index(b.menu_list.find(1021))
			check(b.bstate == "msg" and b.b_after == "menu","No fallen ally")
			b._cancel_current()
			b._cancel_current()
		GameState.member_set_en(mid,0)
		if role == 0:
			b.choose_menu_index(2)
			b.choose_menu_index(b.menu_list.find(1))
			b.step_confirm()
			check(b.bstate == "menu" and b.menu_list[b.menu_sel] == 1 and b.actor_mid == mid,"Low EN returns")
			b._cancel_current()
		b.choose_menu_index(0)
		check(b.bstate == "target","Direct attack")
		b._cancel_current()
		check(b.menu_sel == 0 and b.menu_layer == 0,"Back to attack")
		b.choose_menu_index(0)
		b._confirm_target()
		check(b.bstate == "timing" and b.attack_timing.count == (2 if role == 1 else 1),"Basic timing "+str(role))
	GameState.new_game(0)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	for key in ["clockwork_concierge","tidebinder","the_placeholder"]:
		b.begin_battle_group([key],254)
		b.step_confirm()
		b._show_menu()
		b.menu_sel=5
		b._refresh_ui()
		layout()
		check(b._panel.get_rect()==Rect2(230,119,148,57),"Commands bottom right")
		check(b._opt_labels[5].title==("Run" if key=="the_placeholder" else "Era Shift"),"Boss command")
		check(b._enemy_bars.entries[0].boss and b._enemy_bars.entries[0].box.end.x==758,"Boss frame stays on right")
	b.force_classic=true
	b.begin_battle_group(["mossling","mossling","mossling"],7)
	b.step_confirm()
	b._show_menu()
	layout()
	check(b._panel.position.x==230,"Classic trio keeps bottom-right commands")
	b.choose_menu_index(0)
	layout()
	b.bstate="msg"
	b.msg1="Waterys takes 8 damage."
	b.msg2=""
	b._refresh_ui()
	await get_tree().process_frame
	layout()
	check(b._panel.get_rect()==Rect2(80,156,224,20) and b._content_lbl.visible,"Short message replaces commands")
	for cell in b._opt_labels:check(not cell.visible,"Commands hidden during message")
	b.msg1="This long battle message has enough words to wrap onto a second line."
	b.msg2="Waterys takes 8 damage."
	b._refresh_ui()
	await get_tree().process_frame
	layout()
	check(b._content_lbl.get_line_count()==3 and Rect2(Vector2.ZERO,b._panel.size).encloses(b._content_lbl.get_rect()),"Wrapped message fits")
	b.msg2=b.msg1
	b._refresh_ui()
	await get_tree().process_frame
	layout()
	check(b._content_lbl.get_line_count()==4 and Rect2(Vector2.ZERO,b._panel.size).encloses(b._content_lbl.get_rect()),"Two wrapped messages fit")
	check(seen.size() == 81,"Full roster")
	print("BATTLE_MENU checks=",checks," failed=",failed)
	if not failed: print("BATTLE_MENU_OK")
	get_tree().quit(int(failed > 0))
