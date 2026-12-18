extends "res://scripts/test_spire_checkpoint.gd"
## Headless at the sanctuary curve, all classes, no debug/gear/ults or crit bonus.
const Patrol = preload("res://scripts/spire_encounters.gd")

func _ready() -> void:
	AudioManager._headless = true
	for skill in DataStore.skills.values(): skill.crit_chance = 0.0
	SettingsManager.battle_animation = "off"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	var counts := {}
	var total := 0
	for mid in DataStore.maps:
		if not str(mid).begins_with("spire_f"): continue
		var room := DataStore.get_map(mid)
		var n := int(room.spire_floor)
		if n % 5 == 0:
			check(room.foes.is_empty(), "boss floor "+mid)
			continue
		var slots := {}
		for pack in room.foes:
			var slot := int(pack.slot)
			check(not slots.has(slot) and slot >= 0 and slot < 12, "unique respawn slot "+mid)
			slots[slot] = true
			check(pack.stationary and pack.enemy == pack.group[0], "field identity "+mid)
			for key in pack.group:
				check(not DataStore.get_enemy(key).is_empty() and AssetStore.get_v2_foe_frame(key) != null and AssetStore.get_v2_battle_foe_frame(key) != null, "art "+key)
			counts[n] = counts.get(n,0)+1
			total += 1
			for cls in DataStore.classes.size():
				simulate(mid, n, pack, cls)
	for n in range(1,31):
		if n%5 != 0:
			check(counts.get(n,0) in (range(5,7) if n <= 2 else range(8,13)), "floor count "+str(n))
	print("SPIRE_ENCOUNTERS groups=",total," checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

func simulate(mid: String, n: int, pack: Dictionary, cls: int) -> void:
	var lv := Patrol.level_for(n)
	var slot := int(pack.slot)
	seed(10000*n + 100*slot + cls)
	GameState.new_game(cls, false)
	GameState.lv = lv
	GameState.join_waterys(lv)
	GameState.join_gamersnacks(lv)
	GameState.heal_all()
	GameState.flags["ERA_LENS"] = true
	var p := Vector2(pack.px[0], pack.px[1])
	main.enter_world(mid, p)
	# A reachable cell may be behind a puzzle gate. No terrain mutation is needed.
	GameState.px = p.x
	GameState.py = p.y
	w.run_cool = 0
	check(not w._cave_foe_cleared(pack), "respawns on re-entry "+mid)
	w.check_world_events()
	var b := main.battle_view
	if not check(b.active and b.enemy_slot == slot and not b.no_run and b.foes.size() == pack.group.size(), "field contact "+mid+" "+str(p)): return
	b.step_confirm()
	check(b.foes[0].name == Patrol.NAMES[pack.enemy], "themed patrol "+mid)
	var hp := 0
	for member in b.party_ids: hp += GameState.member_hp(member)
	var rounds := 0
	var spent := 0
	for turn in 24:
		rounds += 1
		for member in b.party_ids:
			if not GameState.member_alive(member) or b._all_foes_dead(): continue
			b.actor_mid = member
			b._attack_multiplier = 1.0
			var target := 0
			while int(b.foes[target].hp) <= 0: target += 1
			var used := false
			if turn == 0:
				for sid in GameState.member_learned_skills(member):
					var sk := GameState.skill_for_member(member, sid)
					if int(sk.kind) != 0 or int(sk.cost) <= 0 or int(sk.cost) > GameState.member_en(member): continue
					var before := GameState.member_en(member)
					b._execute_skill(sk, target)
					spent += before - GameState.member_en(member)
					used = true
					break
			if not used: b._damage_foe(target, 0, false)
		if b._all_foes_dead(): break
		for i in b.foes.size():
			if int(b.foes[i].hp) > 0 and not b._all_party_down():
				b.enemy_turn_pos = i
				b._enemy_act()
		if b._all_party_down(): break
		b._end_round()
	var left := 0
	var down := 0
	for member in b.party_ids:
		left += GameState.member_hp(member)
		if not GameState.member_alive(member): down += 1
	print("PATROL ",mid," ",slot," ",cls," ",lv," ",rounds," ",hp-left," ",hp," ",spent," ",down," ",int(b._all_foes_dead()))
	if not check(b._all_foes_dead(), "survive "+mid): return
	check(left < hp or spent > 0, "some resource use "+mid)
	if b.win_step == 0: b._advance_win()
	for i in b._victory_card.pages.size(): b.step_confirm()
	check(w._cave_foe_cleared(pack) and not b.active, "ordinary victory "+mid)
