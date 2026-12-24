extends Node
## Debug Room: pause-menu entry from a map, practice fights, exit portal back to the exact spot with the real party and
## world untouched, save blocking, no rewards, Spire puzzle state kept, title entry/exit. `-- --capture` also writes
## screenshots of the room to out/debug-portal/.

const OUT := "/home/waterys/tbots-dev/out/debug-portal"
var checks := 0
var failures: Array[String] = []
var main
var room

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("DEBUG_ROOM_FAIL: " + message)

func _ready() -> void:
	call_deferred("run")

func frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func wait_fx() -> void:
	for i in range(240):
		if not room.busy():
			break
		await get_tree().process_frame
	await frames(2)

func shot(label: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args():
		return
	await frames(6)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(OUT)
	check(img != null and img.save_png(OUT + "/" + label + ".png") == OK, "screenshot " + label)

func gs_vars() -> Dictionary:
	var d := {}
	for prop in GameState.get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and not GameState.get(prop.name) is Object and prop.name != "debug_room_active":
			var v = GameState.get(prop.name)
			d[prop.name] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	d["spire"] = GameState.spire.serialize()
	d.erase("play_seconds") # checked separately: the clock keeps running after leaving
	d.erase("clock_min")    # time of day also keeps running after leaving (it is restored, then ticks on)
	return d

func obj_vars(o: Object) -> Dictionary:
	var d := {}
	for prop in o.get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v = o.get(prop.name)
			if v is Object: continue
			d[prop.name] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	return d

func diff(a: Dictionary, b: Dictionary) -> String:
	var out: Array[String] = []
	for k in a:
		if not b.has(k) or str(a[k]) != str(b[k]): out.append(str(k))
	for k in b:
		if not a.has(k): out.append(str(k))
	return ",".join(out)

func key(code: Key, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.shift_pressed = shift
	room.battle._unhandled_key_input(ev)

func walk_onto(pad_id: String) -> void:
	var w = main.world_view
	for pad in w.map_data.get("pads", []):
		if pad.id == pad_id:
			var r: Rect2 = w._pad_rect_px(pad)
			GameState.px = r.get_center().x - 8.0
			GameState.py = r.position.y - 10.0 + 1.0
	w._latched_pads.clear()
	w.check_world_events()

func save_file() -> String:
	return FileAccess.get_file_as_string(GameState.save_path) if FileAccess.file_exists(GameState.save_path) else "<none>"

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://debug_room_test_save.json"
	SettingsManager.set_config_path("user://debug_room_test_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.attack_timing = "auto"
	SettingsManager.battle_animation = "off"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(2)
	room = main.debug_room
	check(room != null, "DebugRoom node")

	# ---- room data
	var rm := DataStore.get_map("debug_room")
	check(not rm.is_empty() and rm.get("debug_room", false) and rm.get("indoor", false), "room map loaded")
	check(rm.npcs.size() == 2 and rm.npcs[1].sprite == "warlock" and rm.npcs[0].sprite == "practice_dummy", "one practice dummy")
	check(rm.signs.size() == 1 and "F5" in " ".join(rm.signs[0].lines) and "F10" in " ".join(rm.signs[0].lines), "sign lists the F-keys")
	for tex in ["dummy", "torch", "portal", "sign", "stone"]:
		check(AssetStore.get_v2_tex("debug_room/%s.png" % tex) != null, "art " + tex)

	# ---- a real game in progress on Turtle Town
	GameState.new_game(1)
	GameState.join_waterys(4)
	GameState.lv = 4
	GameState.xp = 77
	GameState.gold = 321
	GameState.give_item(1, 2)
	GameState.flags["DEBUG_TEST_FLAG"] = true
	GameState.member_set_hp(0, maxi(1, GameState.member_max_hp(0) - 5))
	GameState.ultimate_charge[0] = 3
	GameState.play_seconds = 1234.5
	check(GameState.save_game(), "baseline save")
	main.enter_world("town_a", Vector2(GameState.px, GameState.py))
	GameState.foes_dead = {"7": true}
	GameState.face = 2
	for i in range(8): GameState.push_trail(Vector2(GameState.px - i, GameState.py))
	main.world_view.run_cool = 30.0
	var before := gs_vars()
	var file_before := save_file()
	var pos_before := Vector2(GameState.px, GameState.py)

	# ---- pause menu: 12 possible commands; enter
	var sm = main.start_menu
	main._on_open_start_menu()
	check(sm.MAIN_OPTS.size() == 12 and sm.MAIN_OPTS[sm.SETTINGS_INDEX] == "Settings" and sm.MAIN_OPTS.find("Debug Room") >= 0, "pause menu option and settings shortcut")
	check(sm.main_label(sm.MAIN_OPTS.find("Debug Room")) == "Debug Room", "label outside")
	sm.select_main_by_name("Debug Room")
	check(room.busy() and room.fx.visible, "portal swirl plays")
	await frames(3)
	check(GameState.map_id == "town_a", "warp waits for the swirl midpoint")
	if "--capture" in OS.get_cmdline_user_args():
		await frames(10)
		await shot("debug-portal-swirl")
	await wait_fx()
	check(GameState.map_id == "debug_room" and main.world_view.map_data.get("debug_room", false), "in the room")
	check(GameState.debug_room_active and room.active and main.mode == main.Mode.WORLD and not main.world_view.paused, "room active and walkable")
	check(Vector2(GameState.px, GameState.py) == room._room_px("spawn_px"), "arrival spot")
	check(GameState.lv == 4 and GameState.gold == 321 and GameState.xp == 77, "real party walks in the room")
	await shot("debug-room")
	main._on_open_start_menu()
	check(sm.main_label(sm.MAIN_OPTS.find("Debug Room")) == "Leave Room", "label inside")
	await shot("debug-room-menu")
	sm.close_menu()

	# ---- saving is blocked, autosave writes nothing
	main._on_save_requested()
	check(main.dialogue_box.visible and not main.slot_menu.visible, "save request shows a message, not the slots")
	check("Can't save in the Debug Room." in str(main.dialogue_box._full_text), "save message text: " + str(main.dialogue_box._full_text))
	main.dialogue_box.advance(); main.dialogue_box.advance()
	sm.close_menu()
	check(GameState.save_game() and not GameState.save_to_slot(1) and not GameState.save_to_slot(2), "save calls write nothing")
	check(save_file() == file_before, "save file untouched in the room")
	check(not FileAccess.file_exists(GameState.slot_path(2)), "no new slot file")

	# ---- the sign
	GameState.px = 84; GameState.py = 66
	check(main.world_view.try_interact() and main.dialogue_box.visible and "F1 Mage" in str(main.dialogue_box._boxes), "sign lists the keys")
	for i in range(6): main.dialogue_box.advance()
	main.world_view.paused = false

	# ---- walk into the dummy -> practice battle
	walk_onto("debug_dummy_bump")
	check(room.fighting and main.mode == main.Mode.BATTLE and main.world_view.in_battle, "bumping the dummy starts the fight")
	var b = room.battle
	check(b.active and b.embedded and b.foes.size() == 1 and int(b.foes[0].hp) == 100000 and str(b.foes[0].name) == "Practice Bag", "100,000 HP bag")
	check(int(b.foes[0].xp) == 0 and int(b.foes[0].gold) == 0 and int(b.foes[0].drop_pct) == 0, "bag gives nothing")
	check(b.selected_class == 1 and GameState.hero_class == 1, "starts with the real hero class")
	check(GameState.known_level_skills[0].size() == DataStore.skills.size(), "all skills unlocked in the fight")
	check(SettingsManager.art_style == "v2" and not b.modern_art() and GameState.god_mode, "classic arena without touching the art setting")
	await frames(3)
	check(room.practice.visible and b.help_label.visible and "F10 Room" in b.help_label.text, "help shows F-keys")
	await shot("debug-room-battle")
	b._show_menu()
	key(KEY_F3)
	check(GameState.hero_class == 2 and b.party_ids == [0], "F3 switches class (solo)")
	key(KEY_F8)
	check(b.party_ids == [0, 1, 2], "F8 full party")
	GameState.member_set_hp(1, 3)
	key(KEY_F5)
	check(GameState.member_hp(1) == GameState.member_max_hp(1), "F5 heals")
	b._enemy_act()
	check(b.msg1 == "Practice Bag taps", "bag taps for 1")
	# beat the bag: no XP / gold / drops, back next to the dummy which respawns
	b.foes[0].hp = 0
	b._advance_win()
	await frames(2)
	check(not room.fighting and not b.active and main.mode == main.Mode.WORLD and not main.world_view.in_battle, "win returns to the room")
	check(GameState.map_id == "debug_room" and Vector2(GameState.px, GameState.py) == room._room_px("return_px"), "back next to the dummy")
	check(room.dummy_pop > 0.0, "dummy respawn pop")
	check(GameState.xp == 77 and GameState.gold == 321 and GameState.lv == 4 and GameState.hero_class == 1, "no rewards, real party back")
	check(SettingsManager.art_style == "v2" and not GameState.god_mode and not GameState.debug_infinite_en, "fight settings restored")
	await shot("debug-room-after-fight")
	for i in range(3): main.dialogue_box.advance()
	check(not main.world_view.paused, "walkable after the respawn line")

	GameState.px = 168; GameState.py = 88
	check(main.world_view.try_interact() and GameState.warlock_joined(), "Recruit Morrow in the room")
	for i in range(3): main.dialogue_box.advance()
	# ---- confirm next to the dummy -> fight, F10 -> room
	GameState.px = 124; GameState.py = 90
	check(main.world_view.try_interact() and room.fighting, "confirm at the dummy starts the fight")
	check(room.battle.selected_class == 2, "practice class remembered between fights")
	check(room.battle.party_ids == [3] and room.battle.actor_mid == 3, "Morrow practices after recruitment")
	key(KEY_F10)
	check(not room.fighting and GameState.map_id == "debug_room" and Vector2(GameState.px, GameState.py) == room._room_px("return_px"), "F10 returns to the room")
	for i in range(3): main.dialogue_box.advance()
	# ---- run
	GameState.px = 124; GameState.py = 90
	main.world_view.try_interact()
	check(room.fighting and not room.battle.no_run, "run allowed in the room")
	room.battle.bstate = "run"
	room.battle.step_confirm()
	check(not room.fighting and GameState.map_id == "debug_room", "fleeing returns to the room")
	for i in range(3): main.dialogue_box.advance()
	# ---- items used in the room are restored on leaving
	GameState.inv.clear()
	GameState.gold = 0
	check(save_file() == file_before, "fights wrote nothing")

	# ---- leave through the exit portal
	walk_onto("debug_exit")
	check(room.busy(), "exit portal swirl")
	await wait_fx()
	check(not room.active and not GameState.debug_room_active, "left the room")
	check(GameState.map_id == "town_a" and main.world_view.map_data == DataStore.get_map("town_a"), "back on the same map")
	var amb = main.world_view.get("ambient")
	if amb != null:
		check(amb.active and not amb.cfg.is_empty(), "ambient clouds/birds back on after the room")
	check(Vector2(GameState.px, GameState.py) == pos_before and GameState.face == 2, "exact position and facing")
	var after := gs_vars()
	check(diff(before, after) == "", "GameState identical after the room: " + diff(before, after))
	check(GameState.play_seconds >= 1234.5 and GameState.play_seconds < 1234.5 + 5.0, "play clock restored: %s" % GameState.play_seconds)
	check(main.world_view.run_cool > 25.0 and main.world_view.run_cool <= 30.0, "encounter cooldown kept: %s" % main.world_view.run_cool)
	check(save_file() == file_before, "save file untouched after the room")
	check(not main.world_view.paused and main.mode == main.Mode.WORLD, "walkable again")
	check(GameState.save_game() and save_file() != file_before and not "debug_room" in save_file(), "normal saving works again, never the room")
	file_before = save_file()

	# ---- from a Spire puzzle floor (era state, puzzle timers) via the menu, leave via "Leave Room"
	main.enter_world("spire_f24", Vector2(-1, -1))
	await frames(2)
	var sr = main.world_view.spire_room
	if not sr.timers.is_empty(): sr.timers[0].remaining = int(sr.timers[0].remaining) - 1
	sr.water_level = 1
	sr.visual_water_level = 1.0   # settled (the visual level eases toward water_level on its own)
	sr.water_prev_level = 1
	var spire_before := obj_vars(sr)
	var gs_spire := gs_vars()
	var spire_pos := Vector2(GameState.px, GameState.py)
	main._on_open_start_menu()
	sm.select_main_by_name("Debug Room")
	await wait_fx()
	check(GameState.map_id == "debug_room", "entered from the Spire")
	main._on_open_start_menu()
	sm.select_main_by_name("Leave Room")
	await wait_fx()
	check(GameState.map_id == "spire_f24" and Vector2(GameState.px, GameState.py) == spire_pos, "back on the Spire floor")
	check(main.world_view.spire_room == sr and diff(spire_before, obj_vars(sr)) == "", "Spire room/timers untouched: " + diff(spire_before, obj_vars(sr)))
	check(diff(gs_spire, gs_vars()) == "", "GameState identical after Spire trip: " + diff(gs_spire, gs_vars()))

	# ---- title screen entry: throwaway party, Leave -> title
	main._show_title()
	await frames(2)
	var title_state := gs_vars()
	var t = main.title_screen
	check("DEBUG ROOM" in t._opts, "title option")
	t.select_option_by_name("DEBUG ROOM")
	await wait_fx()
	check(GameState.map_id == "debug_room" and room.from_title and not t.visible and main.mode == main.Mode.WORLD, "title -> room")
	check(GameState.lv == 1 and GameState.waterys_joined and GameState.gamersnacks_joined and GameState.gold == 10, "throwaway default party")
	await shot("debug-room-from-title")
	walk_onto("debug_dummy_bump")
	check(room.fighting, "title party can fight")
	key(KEY_F10)
	for i in range(3): main.dialogue_box.advance()
	main._on_open_start_menu()
	sm.select_main_by_name("Leave Room")
	await wait_fx()
	check(main.mode == main.Mode.TITLE and t.visible and not main.world_view.visible, "Leave returns to the title")
	check(diff(title_state, gs_vars()) == "", "title GameState restored: " + diff(title_state, gs_vars()))
	check(save_file() == file_before, "title trip wrote nothing")

	# ---- settings debug options are off inside the room
	main.enter_world("town_a", Vector2(-1, -1))
	main._on_open_start_menu(); sm.select_main_by_name("Debug Room"); await wait_fx()
	main._on_menu_settings_requested()
	check(not main.settings_menu.debug_allowed, "no nested debug options in the room")
	main.settings_menu.visible = false; main.settings_menu.active = false
	main._on_open_start_menu(); sm.select_main_by_name("Leave Room"); await wait_fx()
	check(GameState.map_id == "town_a", "left again")

	for path in [GameState.save_path, GameState.slot_path(2), GameState.slot_path(3)]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if failures.is_empty():
		print("DEBUG_ROOM_OK checks=%d" % checks)
	else:
		print("DEBUG_ROOM_FAILED %d/%d: %s" % [failures.size(), checks, " | ".join(failures)])
	get_tree().quit(0 if failures.is_empty() else 1)
