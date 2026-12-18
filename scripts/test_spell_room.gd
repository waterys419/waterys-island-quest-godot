extends Node

var battle: BattleView
var casts := 0
var sounds: Array[String] = []
var failures := 0

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)

func key(code: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.shift_pressed = shift
	battle._unhandled_key_input(event)

func cast(code: int, mid: int) -> void:
	GameState.member_set_hp(mid, GameState.member_max_hp(mid))
	battle.turn_pos = battle.party_ids.find(mid)
	battle._start_ally_turn()
	var fallen: bool = DataStore.get_skill(code).get("target", "") == "fallen"
	if battle.solo and DataStore.get_skill(code).get("target", "") in ["ally", "fallen"]:
		check(battle._unavailable(code) == "needs Full party (F8)", "Missing solo hint")
		battle._begin_skill_action(GameState.skill_for_member(mid, code))
		check(battle.msg1 == "needs Full party (F8)" and battle.b_after == "menu", "Solo ally move consumed turn")
		return
	if fallen: key(KEY_F6)
	if code not in battle.menu_list:
		var category := battle.SKILLS_CODE if code in battle._category_entries(battle.SKILLS_CODE) else battle.MAGIC_CODE
		battle.choose_menu_index(battle.menu_list.find(category))
	var label := "%s / %s / %d" % [GameState.member_role(0), GameState.member_role(mid), code]
	check(code in battle.menu_list and battle._unavailable(code) == "", "Unavailable " + label)
	sounds.clear()
	var expected := "ultimate_" + battle.ultimate_role() if code == battle.ULTIMATE_CODE else "skill_%d" % code
	battle.choose_menu_index(battle.menu_list.find(code))
	if battle.bstate == "target": battle.step_confirm()
	for tick in range(200):
		if battle.bstate != "timing": break
		battle.advance_attack_timing(0.1)
	check(battle.bstate == "msg" and battle.b_after == "after_ally", "Did not resolve " + label + battle.msg1)
	if fallen: check(GameState.member_alive(battle.party_ids[(battle.turn_pos + 1) % 3]), "Revive failed " + label)
	if code == battle.ULTIMATE_CODE:
		check(battle.ultimate_ledger.spent.has(mid), "Ultimate failed " + label)
	check(sounds.count(expected) == 1, "Expected one " + expected + " for " + label)
	casts += 1

func _ready() -> void:
	AudioManager.set_sfx_volume(80)
	AudioManager.sfx_requested.connect(func(sound): sounds.append(sound))
	var enemies := DataStore.enemies.duplicate(true)
	var skills := DataStore.skills.duplicate(true)
	GameState.save_path = "user://spell-test-%d.json" % Time.get_ticks_usec()
	SettingsManager.attack_timing = "auto"
	SettingsManager.battle_animation = "off"
	var room := preload("res://scenes/debug_spell_room.tscn").instantiate()
	battle = room.get_node("Battle")
	add_child(room)
	await get_tree().process_frame
	check(battle.solo and battle.party_ids == [0], "Not solo by default")
	for choice in range(8):
		battle._show_menu()
		key(KEY_F9 if choice == 7 else KEY_F1 + choice % 4, choice in [4,5,6])
		var mid := choice - 3 if choice in [4,5,6] else 0
		check(battle.solo and battle.party_ids == [mid] and battle.actor_mid == mid, "Wrong solo actor")
		key(KEY_F6)
		check(GameState.member_alive(mid) and battle.msg1 == "needs Full party (F8)", "Solo F6 knocked out player")
		battle.step_confirm()
		for sid in skills: cast(sid, mid)
		cast(battle.ULTIMATE_CODE, mid)
		battle.foes[0].erase("skip") # Test the tap independently of control spells.
		battle._after_ally()
		check(battle.msg1 == "Practice Bag taps", "Solo added ally turn")
		battle.step_confirm()
		check(battle.actor_mid == mid and battle.bstate == "menu", "Solo did not return to chosen actor")
		key(KEY_F8)
		check(not battle.solo and battle.party_ids == [0,1,3 if mid == 3 else 2], "Full party toggle failed")
		key(KEY_F8)
		check(battle.solo and battle.party_ids == [mid], "Solo selection lost")
	key(KEY_F8)
	for cls in DataStore.classes.size():
		key(KEY_F9 if cls == GameState.WARLOCK_CLASS else KEY_F1 + cls)
		check(GameState.hero_class == cls and battle.party_ids == [0,1,2], "Wrong party")
		check(battle.foes.size() == 1 and battle.enemy_hp == 100000 and battle.enemy_max_hp == 100000, "Wrong bag")
		for mid in battle.party_ids:
			for sid in skills:
				cast(sid, mid)
			var tested := {}
			for i in range(7):
				tested[battle.ultimate_ability().name] = true
				cast(battle.ULTIMATE_CODE, mid)
				cast(battle.ULTIMATE_CODE, mid)
				battle._show_menu()
				key(KEY_F7)
			check(tested.size() == 7, "Missing ultimate")
			key(KEY_F5)
			battle.guard_by[mid] = 2
			battle.sanctuary_turns = 1
			battle.foes[0].sunder_user = mid
			battle.foes[0].sunder_turns = 1
			GameState.member_set_hp(mid, 2)
			battle.foes[0].erase("skip")
			battle._start_enemy_phase()
			check(GameState.member_hp(mid) == 1, "Wrong damage")
			battle.step_confirm()
			check(GameState.member_hp(mid) > 1, "No recovery")
		battle.foes[0].hp = 0
		battle._after_ally()
		check(battle.foes[0].hp == 100000 and GameState.xp == 0 and GameState.gold == 10, "Reward leak")
		battle.step_confirm()
	GameState.save_game()
	check(GameState.god_mode and not GameState.has_save(), "Save written")
	check(enemies == DataStore.enemies and skills == DataStore.skills, "Changed tables")
	print("SPELL_ROOM casts=", casts, " failures=", failures)
	get_tree().quit(int(failures > 0))
