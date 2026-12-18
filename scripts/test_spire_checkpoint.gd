extends "res://scripts/test_gearworks.gd"
## Run via tools/run_test.sh test_spire_checkpoint. Never call a boss victory handler directly.
func _ready() -> void:
	AudioManager._headless = true
	SettingsManager.battle_animation = "off"
	SettingsManager.attack_timing = "normal"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	w = main.world_view
	w.trigger_scenes.connect(func(s,a): events.append([s,a]))
	check_arrivals()
	party(15)
	check(BattleView.CombatRules.hits_weakness(DataStore.get_skill(0).element,DataStore.get_enemy("tidebinder").weak_to),"Spark matches Tidebinder weakness")
	main.enter_world("spire_f10_arena",Vector2(-1, -1))
	check(GameState.save_game(),"sanctuary checkpoint")
	for mid in DataStore.maps:
		if not str(mid).begins_with("spire_f") or str(mid).ends_with("_arena"): continue
		var data: Dictionary = DataStore.get_map(mid)
		if int(data.spire_floor) not in range(11,31): continue
		main.enter_world(mid,Vector2(data.spawn_px[0],data.spawn_px[1]))
		check(not GameState.save_to_slot(2) and not GameState.save_game(),"puzzle cannot overwrite checkpoint "+mid)
		check(GameState.load_game() and GameState.map_id=="spire_f10_arena","reload sanctuary from "+mid)
	tide_rounds()
	tide_balance()
	for n in [15,20,25,30]:
		checkpoint(n)
	print("SPIRE_CHECKPOINT checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

func check_arrivals() -> void:
	party(15)
	for id in DataStore.maps:
		var mid := str(id)
		if not mid.begins_with("spire_f"): continue
		main.enter_world(mid, Vector2(-1,-1))
		check(w.map_w >= 48 and w.map_h >= 27, "full viewport " + mid)
		check(w.spire_room.timers.is_empty(), "untimed " + mid)
		check_formation(mid)
		if not mid.ends_with("_arena"): continue
		var old := GameState._save_payload()
		old.erase("spire_expanded")
		old.px = 32
		old.py = 60
		check(GameState._apply_save_payload(old), "legacy sanctuary " + mid)
		main.enter_world(mid, Vector2(GameState.px, GameState.py))
		check(Vector2(GameState.px, GameState.py) == Vector2(w.map_data.spawn_px[0], w.map_data.spawn_px[1]), "migrated entrance " + mid)
		check_formation(mid)

func check_formation(mid: String) -> void:
	var previous := Vector2(GameState.px, GameState.py)
	if w.spire_room.has_puzzle:
		check(w.gear_floor.visible_slots(w.spire_room) == 3, "three visible followers " + mid)
	for slot in range(1,4):
		var pos := w.gear_floor.follower(w.spire_room,slot) if w.spire_room.has_puzzle else GameState.trail[6*slot]
		check(is_equal_approx(previous.distance_to(pos),16.0) and w.can_stand(pos.x,pos.y), "connected party " + mid)
		previous = pos

func approach(boss: Dictionary) -> void:
	events.clear()
	Input.action_press("move_right")
	for i in 120:
		w._process(1.0/60.0)
		if main.dialogue_box.active: break
	Input.action_release("move_right")
	check(events==[[[boss.intro_scene],"start_boss:"+boss.id]],"intro "+str(events))
	finish()
	check(main.battle_view.active and main._active_boss_def.id==boss.id,"start "+boss.id)

func play(b: BattleView, adapt: bool) -> bool:
	for i in 800:
		match b.bstate:
			"menu":
				var code: int = b.menu_list[0]
				if adapt:
					if b.is_tidebinder_battle() and not b.tidebinder_shifted_this_turn and maxi(b.tidebinder_past_tide,b.tidebinder_future_tide)>=60:
						code = b.ERA_SHIFT_CODE
					elif b.is_librarian_battle() and b.librarian_noise>=2:
						code = b.GUARD_CODE
					elif not b.workshop.accepted and (b.workshop.filed or b.workshop.phase==2):
						code = b.GUARD_CODE
				b.menu_sel = b.menu_list.find(code)
				b.step_confirm()
			"timing":
				var t = b.attack_timing
				if t.gap_left > 0: b.advance_attack_timing(t.GAP)
				b.advance_attack_timing(t.IMPACT)
				t.release()
				t.press()
				b.advance_attack_timing(0.5)
			"win","lose":
				var result := b.bstate=="win"
				if result:
					for page_index in b._victory_card.pages.size(): b.step_confirm()
				else:
					b.step_confirm()
				return result
			_: b.step_confirm()
	check(false,"combat stalled")
	return false

func checkpoint(n: int) -> void:
	seed(4281)
	party({15:15,20:18,25:22,30:26}[n])
	var mid := "spire_f%d"%n
	main.enter_world(mid+"_arena",Vector2(-1, -1))
	var boss: Dictionary = w.map_data.bosses[0]
	var shards := GameState.spire.shards
	var amount: int = {15:40,20:75,25:55,30:100}[n]
	var gear: int = {15:29,20:28,25:30,30:31}[n]
	check(GameState.save_game(),"save "+mid)
	approach(boss)
	for id in GameState.party_ids: GameState.member_set_hp(id,1)
	check(not play(main.battle_view,false),"loss "+mid)
	check(GameState.map_id==mid+"_arena" and not GameState.flags.has(boss.flag) and not GameState.spire.has_key(mid) and GameState.spire.shards==shards,"loss reload "+mid)
	check_formation(mid)
	approach(boss)
	if not check(play(main.battle_view,true),"win "+mid): return
	check(main.dialogue_box.active and GameState.flags.has(boss.flag),"after "+mid)
	# Reload the actual file while the after-scene is still waiting for input.
	check(GameState.load_game() and GameState.flags.has(boss.flag),"saved win "+mid)
	check(GameState.spire.has_key(mid) and GameState.spire.shards==shards+amount and GameState.gear_owned.has(gear),"saved reward before dialogue "+mid)
	finish()
	main._on_dialogue_finished(boss.after_action)
	check(GameState.load_game() and GameState.spire.shards==shards+amount,"single payout "+mid)
	main.enter_world(GameState.map_id,Vector2(GameState.px,GameState.py))
	events.clear()
	w._process(0.1)
	check(events.is_empty() and not main.battle_view.active,"no retrigger "+mid)
	print(mid," checkpoint complete")

func tide_rounds() -> void:
	party(15)
	var b := BattleView.new()
	add_child(b)
	b.begin_battle_group(["tidebinder"],254)
	for round_no in 2:
		for i in 40:
			if b.bstate=="menu" and b.b_turn==round_no: break
			b.step_confirm()
		check(b.bstate=="menu" and b.b_turn==round_no,"reach next menu")
		b.choose_menu_index(b.menu_list.find(b.ERA_SHIFT_CODE))
		check(b.tidebinder_era==(2 if round_no==0 else 0),"one free shift each round")
		b.step_confirm()
		b.choose_menu_index(b.menu_list.find(b.ERA_SHIFT_CODE))
		check(b.tidebinder_era==(2 if round_no==0 else 0),"no second shift this round")
		for i in 36:
			if b.b_turn!=round_no: break
			if b.bstate=="menu": b.menu_sel=b.menu_list.find(b.GUARD_CODE)
			b.step_confirm()
	b.queue_free()

func tide_balance() -> void:
	var b := BattleView.new()
	add_child(b)
	for level in [15,18]:
		var wins := [0,0]
		for i in 16:
			for adapt in [false,true]:
				party(level)
				seed(4280+i)
				b._crit_random.seed = 4280+i
				b._qte_random.seed = 4280+i
				b.begin_battle_group(["tidebinder"],254,"boss_tidebinder")
				if play(b,adapt):
					wins[int(adapt)] += 1
					if not adapt: print("No shift win ",4280+i," turn ",b.b_turn)
		print("Tidebinder L",level," ignore/adapt ",wins)
		check(wins[0]==0 and wins[1]>=15,"Tidebinder requires shifting at level %d"%level)
	b.queue_free()
