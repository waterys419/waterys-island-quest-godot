extends Node

const Status := preload("res://scripts/party_status.gd")
var menu: StartMenu
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


# Compare native pixels against the atlas foreground, including the holes in e/a.
func check_text(text: String, origin: Vector2i, ink: Color, panel = menu._status_list) -> void:
	var font := UiTheme.get_pixel_font()
	var atlas := Status.FONT.get_image()
	var strokes := {}
	var advance := 0
	for i in text.length():
		var code := text.unicode_at(i)
		var uv := Rect2i(font.get_glyph_uv_rect(0, Vector2i(8,0), code))
		var left := advance + int(font.get_glyph_offset(0, Vector2i(8,0), code).x)
		for y in uv.size.y:
			for x in uv.size.x:
				var pixel := atlas.get_pixelv(uv.position + Vector2i(x,y))
				if pixel.a > 0.5 and pixel.r > 0.5:
					strokes[Vector2i(left+x,y)] = true
		advance += int(font.get_glyph_advance(0,8,code).x)
	var errors := 0
	for y in 24:
		for x in 2*advance:
			var drawn: Color = panel.frame.get_pixelv(2*origin + Vector2i(x,y))
			if (drawn == ink) != strokes.has(Vector2i(x/2,y/2)): errors += 1
	check(errors == 0, "%s has %d incorrect text pixels" % [text,errors])


func capture(label: String, panel = menu._status_list) -> void:
	var dir := OS.get_environment("STATUS_SHOTS")
	if dir.is_empty(): return
	check(panel.frame.save_png(dir.path_join(label+".png")) == OK, "Capture " + label)


func tap(action: String, pad := false) -> void:
	for binding in InputMap.action_get_events(action):
		if (pad and binding is InputEventJoypadButton) or (not pad and binding is InputEventKey):
			for pressed in [true,false]:
				var event := binding.duplicate()
				event.pressed = pressed
				Input.parse_input_event(event)
				await get_tree().process_frame
				menu.handle_input()
				await get_tree().process_frame
			return
	check(false,"No input binding for "+action)


func check_pause() -> void:
	var page := menu._pause
	check(page.visible and page.frame.get_size()==Vector2i(768,432),"Pause layout on native grid")
	check(page.party.size()==3 and page.party[2].name=="Gamersnacks" and page.reserve.is_empty(),"Three active, no reserve")
	check(page.party[0].hp==72 and page.party[1].mp==32,"Pause shows live HP and EN")
	check_text("Magic",Vector2i(24,6),Status.GOLD,page)
	check_text("Use a field skill.",Vector2i(10,198),Status.IVORY,page)
	var old_map := GameState.map_id
	for pair in [["town_a","Tortuga / Present"],["village_a","Elderroot / Past"],["frozen_town","Gearhaven / Future"]]:
		GameState.map_id = pair[0]
		check(page.location()[1]==pair[1],"Island and era "+pair[1])
	for mid in DataStore.maps:
		GameState.map_id = mid
		var area := page.location()
		check(UiTheme.wrap_display_lines([area[0]],134).size()<=3 and page._width(area[1])<=134,"Location fits "+mid)
	GameState.map_id = old_map
	GameState.play_seconds = 13620
	GameState.gold = 12345
	menu._refresh()
	check_text("03:47",Vector2i(117-page._width("03:47"),117),Status.IVORY,page)
	check_text("12,345",Vector2i(117-page._width("12,345"),130),Status.IVORY,page)
	var pad := InputEventJoypadButton.new()
	pad.pressed = true
	InputPrompts.observe(pad,"DualSense")
	check(page.hints==["X","O"],"PlayStation buttons on pause")
	for i in range(1,page.commands.size()):
		await tap("move_down",i%2==0)
		check(page.selected==i and page.commands[i]==menu.main_label(menu._sel),"Command "+str(i))
		check(page.first<=i and i<page.first+page.PAGE,"Cursor stays in view")
	check(page.commands[page.selected]=="Close","Last command reachable")
	for i in range(page.commands.size()-1): await tap("move_up")
	check(page.first==0 and page.selected==0 and not InputPrompts.last_pad,"Keyboard returns to top")


func _ready() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://status_fixture_%d.json" % Time.get_ticks_usec()
	GameState.new_game(0,false)
	GameState.lv = 26
	GameState.xp = 1150
	GameState.custom_hero_name = "Audrey"
	GameState.join_waterys(23)
	GameState.join_gamersnacks(22)
	GameState.heal_all()
	GameState.member_set_hp(0,72)
	GameState.member_set_en(1,32)
	GameState.member_set_hp(2,134)
	menu = StartMenu.new()
	add_child(menu)
	menu.open_menu()
	check(not menu._top_panel.visible and not menu._bot_panel.visible,"Main pause replaces stacked panels")
	await check_pause()
	menu.select_main_by_name("Status")
	var screen := menu._status_list
	check(screen.visible and not menu._bot_panel.visible and not menu._top_panel.visible,"List replaces old panels")
	check(screen.frame.get_size() == Vector2i(768,432) and screen.size == Vector2(384,216),"Native and UI grid sizes")
	check(screen.members.size() == 3 and screen.members[2].name == "Gamersnacks","Live party names")
	check(screen.members[0].exp == 13050 and screen.members[0].remaining == 262,"Cumulative EXP and next level")
	check(screen.members[1].mp == GameState.member_en(1),"MP shows existing energy")
	check(Status.number(1234567) == "1,234,567" and Status.number(0) == "0","Digit grouping")
	check(screen.display_name("Gamersnacks") == "Gamersnacks","Full companion name")
	var long_name := screen.display_name("W".repeat(40))
	check(long_name.ends_with("...") and screen._width(long_name) <= 124,"Long name fits before LV")
	check(screen._width("9,999/9,999") <= 80,"Four-digit pair fits between colon and edge")
	capture("party")
	# In the three-member layout Waterys is the middle card, centered at y=104.
	check_text("Waterys", Vector2i(79,81), Status.IVORY)
	check_text("Next", Vector2i(211,115), Status.MUTED)
	check_text(Status.HELP, Vector2i(25,196), Status.IVORY)

	GameState.give_gear(0)
	GameState.give_gear(26)
	GameState.give_gear(27)
	for mid in [0,1,2]:
		var pad: bool = mid == 1
		if mid > 0: await tap("move_down",pad)
		check(screen.selected == mid and menu._char_sel == mid,"Selection follows input")
		await tap("confirm",pad)
		var detail = menu._status_detail
		check(menu.get_mode() == "status" and detail.visible and not screen.visible and not menu._top_panel.visible and not menu._bot_panel.visible,"Dedicated full-screen detail")
		check(detail.row.name == GameState.member_name(mid) and detail.row.role == GameState.member_role(mid),"Selected portrait and name")
		check(detail.slots.size() == (9 if mid == 0 else 8),"Member-specific slots")
		if mid == 0:
			check(detail.row.remaining == 262 and detail.progress == 1150,"Current XP within level")
			await tap("move_right")
			check(detail.row.name == "Waterys","Switch in detail")
			await tap("move_left")
			check(detail.row.name == "Audrey","Return to hero")
		capture("detail-"+str(mid),detail)
		await tap("confirm",pad)
		check(menu.get_mode() == "equip_slot" and menu._char_sel == mid,"Equipment shortcut")
		check(menu._member_slots().any(func(slot): return slot.key == "weapon") == (mid == 0),"Weapon allowed only for hero")
		var key: String = ["weapon","robes","ring_1"][mid]
		menu.select_equip_slot_by_key(key)
		menu.step_confirm()
		menu.select_equip_pick_index(0)
		menu.step_confirm()
		check(GameState.get_equipped(mid,key) == -1,"Unequip correct slot")
		menu.step_confirm()
		menu.select_equip_pick_index(1)
		menu.step_confirm()
		check(GameState.get_equipped(mid,key) == [0,26,27][mid],"Equip correct slot")
		if mid != 0: check(GameState.get_equipped(mid,"weapon") == -1,"Unarmed companion")
		await tap("cancel",pad)
		check(menu.get_mode() == "status","Back to stats")
		check(detail.gear_names.has(DataStore.get_gear([0,26,27][mid]).name),"Equipment refreshes after changes")
		capture("equipped-"+str(mid),detail)
		if mid == 0:
			check_text("+2",Vector2i(47,175),Status.MINT,detail)
			GameState.give_gear(25)
			check(GameState.equip_gear(0,"trinket_1",25),"Equip long trinket")
			menu._refresh()
			check_text("Pocketwatch",Vector2i(365-detail._width("Pocketwatch"),103),Status.IVORY,detail)
			check_text("Ring 2",Vector2i(165,139),Status.MUTED,detail)
			capture("long-item",detail)
		await tap("cancel",pad)
		check(screen.visible and screen.selected == mid,"Back to highlighted member")
	await tap("cancel")
	check(menu.get_mode() == "main" and menu._pause.visible,"Back to pause menu")
	menu.select_main_by_name("Equip")
	menu.step_confirm()
	await tap("cancel")
	check(menu.get_mode() == "equip_char","Regular Equip keeps its own back path")
	menu.select_main_by_name("Status")
	var rows := screen.members.duplicate(true)
	for role in ["rogue","warrior","priest"]:
		var extra: Dictionary = rows[0].duplicate()
		extra.role = role
		extra.name = role.capitalize()
		rows.append(extra)
	rows[0].name = "Alexandria Silverwind"
	rows[0].hp = 1234
	rows[0].max_hp = 9876
	rows[0].mp = 3456
	rows[0].max_mp = 4321
	rows[1].level = 40
	rows[1].exp = 42952
	check(Status.next_text(rows[1]) == "--","No XP target at cap")
	for row in rows:
		check(ResourceLoader.exists("res://assets/art_v2/portraits/"+row.role+".png") and Status.MARKS.has(row.role),"Portrait and role badge for "+row.role)
	screen.set_party(rows.slice(0,4),1)
	check(screen.first == 0 and screen.selected == 1,"Four fit at once")
	check(screen.frame.get_pixel(722,400) != Status.GOLD,"No down arrow on full page")
	capture("four")
	# Fixture extends only the presentation. No changes to the live party or save.
	menu._party_ids.assign([0,1,2,3,4,5])
	screen.set_party(rows,0)
	check(screen.frame.get_pixel(722,400) == Status.GOLD,"More members below")
	capture("six-top")
	for i in range(1,6):
		await tap("move_down",i%2==0)
		check(screen.first == maxi(0,i-3) and screen.selected == i,"Four-row scroll "+str(i))
	check(screen.frame.get_pixel(688,402) == Status.GOLD and screen.frame.get_pixel(722,400) != Status.GOLD,"Only up arrow on last page")
	capture("six-bottom")
	for i in range(5): await tap("move_up",true)
	check(screen.first == 0 and screen.selected == 0,"Scroll back to first")
	# The third active slot now points at member 3, not the benched member 2.
	GameState.hero_class = GameState.WARLOCK_CLASS
	GameState.recruit_warlock()
	menu.open_menu()
	check(menu._pause.party[2].name=="Morrow" and menu._pause.reserve.size()==1,"Active Warlock and one reserve")
	check_text("Gamersnacks",Vector2i(287,25),Status.IVORY,menu._pause)
	GameState.member_set_hp(GameState.WARLOCK_MEMBER,12)
	menu.select_main_by_name("Status")
	check(screen.members.size()==3 and screen.members[2].name=="Morrow" and screen.members[2].role=="warlock","Recruited Warlock card")
	check(screen.members[0].role == "warlock" and screen.members[0].name == "Audrey", "Warlock hero card alongside Morrow")
	check(screen.members[2].hp==12 and Status.MARKS.has("warlock") and ResourceLoader.exists("res://assets/art_v2/portraits/warlock.png"),"Morrow stats, badge and portrait")
	await tap("move_down")
	await tap("move_down")
	capture("morrow")
	await tap("confirm")
	check(menu.get_mode()=="status" and menu._status_detail.row.name=="Morrow","Morrow details")
	await tap("confirm")
	check(menu.get_mode()=="equip_slot" and menu._sub_title_lbl.text.contains("Morrow"),"Morrow equipment")
	await tap("cancel")
	await tap("cancel")
	check(screen.visible and screen.selected==2,"Back to Morrow's card")
	GameState.new_game(3,false)
	menu.open_menu()
	check(menu._pause.party.size()==1 and menu._pause.reserve.is_empty(),"No stale reserve after new game")
	GameState.lv = int(GameState.Leveling.data.cap)
	GameState.heal_all()
	menu.select_main_by_name("Status")
	check(screen.members.size()==1 and Status.next_text(screen.members[0])=="--" and screen.members[0].exp==42952,"Max-level solo")
	capture("solo")
	await tap("confirm")
	var solo = menu._status_detail
	check(solo.capped and solo.next_skill.is_empty(),"No more targets at cap")
	capture("cap",solo)
	GameState.join_waterys(2)
	menu._refresh()
	await tap("move_right")
	check(solo.next_skill == "Brew Mist" and solo.next_level == 3,"Waterys next skill")
	var keyboard = solo.frame.duplicate()
	var event := InputEventJoypadButton.new()
	event.pressed = true
	InputPrompts.observe(event,"DualSense")
	check(solo.hints == ["X","O"] and solo.frame.get_data()!=keyboard.get_data(),"Live PS glyphs")
	capture("after",solo)
	InputPrompts.observe(event,"Nintendo Switch Pro")
	check(solo.hints == ["B","A"],"Nintendo hints")
	InputPrompts.observe(event,"Xbox")
	check(solo.hints == ["A","B"],"Xbox hints")
	await tap("move_left")
	check(solo.hints[0] == InputPrompts.confirm_glyph() and not InputPrompts.last_pad,"Keyboard hints return")
	print("PARTY_STATUS checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
