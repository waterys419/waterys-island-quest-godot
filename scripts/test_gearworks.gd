extends Node
## Run with tools/run_test.sh test_gearworks. All saves go to the runner's temporary home.
var failures := 0
var checks := 0
var main: MainController
var w: WorldView
var events := []

func check(value: bool, text: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error("GEAR_FAIL " + text)
	return value

func party(level: int) -> void:
	GameState.new_game(0, false)
	GameState.waterys_joined = true
	GameState.gamersnacks_joined = true
	GameState.party_ids = [0,1,2]
	GameState.lv = level
	for mid in [1,2]:
		GameState.member_state[mid] = {"lv":level, "xp":0, "hp":1, "en":1}
	for row in [[0,0,"weapon"],[1,0,"robes"],[26,1,"robes"],[27,2,"ring_1"]]:
		GameState.give_gear(row[0])
		GameState.equip_gear(row[1],row[2],row[0])
	GameState.flags["ERA_LENS"] = true
	GameState.heal_all()

func finish() -> void:
	for i in 60:
		if not main.dialogue_box.active: return
		main.dialogue_box.advance()
	check(false,"dialogue stalled")

func fight(b: BattleView, adapt: bool) -> bool:
	var won := false
	for step in 500:
		if not b.active: return won
		match b.bstate:
			"menu":
				var appeal := adapt and not b.workshop.accepted and (b.workshop.filed or b.workshop.phase == 2)
				b.menu_sel = b.menu_list.find(b.GUARD_CODE) if appeal else 0
				b.step_confirm()
			"timing":
				var timing = b.attack_timing
				if timing.gap_left > 0: b.advance_attack_timing(timing.GAP)
				b.advance_attack_timing(timing.IMPACT)
				timing.release()
				timing.press()
				b.advance_attack_timing(0.5)
			"win":
				won = true
				b.step_confirm()
			"lose": return false
			_: b.step_confirm()
	return false

func balance() -> void:
	var b := BattleView.new()
	add_child(b)
	for boss in ["quality_assurance","the_patch_notes"]:
		var wins := [0,0]
		for i in 32:
			for adapt in [false,true]:
				seed(4280+i)
				party(22 if boss == "quality_assurance" else 26)
				b.begin_battle_group([boss],254,boss)
				if fight(b,adapt): wins[int(adapt)] += 1
		print(boss," ignored/adapted ",wins)
		check(wins[0]==0 and wins[1]>=30,boss+" balance")
	b.queue_free()

func equipment() -> void:
	party(26)
	var b := BattleView.new()
	add_child(b)
	b.begin_battle_group(["quality_assurance"],254)
	check(not b.workshop.bugged.is_empty(),"QA selects a learned skill")
	for mid in b.workshop.bugged:
		var sk := GameState.skill_for_member(mid,b.workshop.bugged[mid])
		check(b.workshop.cost(mid,sk)==2*int(sk.cost),"double cost")
	b.begin_battle_group(["the_patch_notes"],254)
	var f: Dictionary = b.foes[0]
	check(b.workshop.damage(f,20,"fire",false)==10,"v3.0 halves fire")
	b._damage_foe(0,9999,false)
	check(b.workshop.phase==2,"phase damage capped")
	var hp := int(f.hp)
	GameState.member_set_hp(0,7)
	b._heal_hp(0,20)
	check(GameState.member_hp(0)==7 and f.hp==hp+20,"v3.1 heals redirected")
	b._show_menu()
	b.choose_menu_index(b.menu_list.find(b.GUARD_CODE))
	b.step_confirm()
	b._damage_foe(0,9999,false)
	check(b.workshop.phase==3,"phase three")
	b._queue_skill(GameState.skill_for_member(0,b.menu_list[0]),0)
	check(b.attack_timing.count==2,"two rings")
	hp = int(f.hp)
	b.advance_attack_timing(1.5)
	b.advance_attack_timing(0.2)
	b.advance_attack_timing(1.5)
	check(int(f.hp)==hp,"misses cannot damage final phase")
	b.begin_battle_group(["drone"],0)
	check(b.workshop.bugged.is_empty(),"ticket ends with combat")
	b.queue_free()

func movement() -> void:
	party(22)
	main.enter_world("spire_f24", Vector2(-1,-1))
	var offset := w.spire_room.entry_at - Vector2i(1,7)
	var origin := Vector2(offset) * 16
	var room := w.spire_room
	var motion := w.gear_floor
	w.paused = false
	check(not motion.needs_step(w), "untimed corridor walks freely")
	check(room.timers.is_empty(), "no countdown")
	# A parcel resting against a stop keeps movement in machinery mode.
	var stop: Vector2i = room.blocks[0].init
	room.conveyors.append({"at":stop, "eras":[1], "dir":"up"})
	room.belt_map["1:%d,%d" % [stop.x, stop.y]] = "up"
	check(motion.needs_step(w), "loaded conveyor needs cell steps")
	motion.travel(w,1,0,0)
	check(room.hero_cell(w)==offset + Vector2i(2,7) and motion.visual()==origin + Vector2(16,107), "logic commits before glide")
	motion.travel(w,0,0,0.065)
	check(motion.visual().is_equal_approx(origin + Vector2(24,107)), "midpoint of tap")
	motion.travel(w,0,0,0.065)
	motion.travel(w,0,0,0.3)
	check(room.hero_cell(w)==offset + Vector2i(2,7), "released tap moves one cell")
	motion.travel(w,1,0,0)
	motion.travel(w,1,0,0.159)
	check(room.hero_cell(w)==offset + Vector2i(3,7), "no early repeat")
	motion.travel(w,1,0,0.001)
	check(room.hero_cell(w)==offset + Vector2i(4,7), "first repeat at 160 ms")
	motion.travel(w,1,0,0.13)
	check(room.hero_cell(w)==offset + Vector2i(5,7), "repeat at 130 ms")
	motion.travel(w,0,0,0.065)
	motion.record(16)
	check(motion.follower(room,1).is_equal_approx(origin + Vector2(56,107)), "follower glides with hero")
	motion.travel(w,0,0,0.065)
	check(motion.visible_slots(room)==3, "all three followers visible on clear floor")
	for slot in range(1,4):
		check(motion.follower(room,slot)==room.cell_center_px(offset + Vector2i(5-slot,7)), "snake slot %d" % slot)
	room.plates.append({"at":offset + Vector2i(3,7)})
	check(motion.visible_slots(room)==1, "party tucks in before a plate")
	room.plates.pop_back()
	motion.travel(w,1,0,0)
	motion.travel(w,0,-1,0.03)
	motion.travel(w,0,0,0.1)
	check(room.hero_cell(w)==offset + Vector2i(6,6), "brief turn during glide is buffered")
	motion.travel(w,0,0,0.3)
	check(room.hero_cell(w)==offset + Vector2i(6,6), "buffer consumed once")
	room.conveyors.pop_back()
	room.belt_map.erase("1:%d,%d" % [stop.x, stop.y])
	room.reset_room(w)
	check(motion.visible_slots(room)==0 and motion.remaining==0, "reset regroups")
	var belt: Vector2i = room.conveyors[0].at
	var approach := room.cell_center_px(belt + Vector2i.LEFT)
	GameState.px = approach.x
	GameState.py = approach.y
	check(motion.needs_step(w,Vector2.RIGHT) and motion.visible_slots(room)==0, "teleport to belt regroups")
	motion.travel(w,1,0,0)
	motion.travel(w,0,0,0.065)
	check(motion.visual()==room.cell_center_px(belt) and room.hero_cell(w)==belt+Vector2i.DOWN, "belt via intermediate cell")
	motion.travel(w,0,0,0.065)
	check(motion.visible_slots(room)==0, "belt landing regroups")
	main.enter_world("spire_f27",Vector2(-1, -1))
	motion.travel(w,1,0,0)
	check(room.try_era_shift(w,0) and motion.remaining==0 and motion.visible_slots(room)==0, "shift regroups")
	main.enter_world("spire_f22",Vector2(-1, -1))
	w.paused = false
	Input.action_press("move_right")
	w._process(0.025)
	Input.action_release("move_right")
	check(is_equal_approx(GameState.px,w.map_data.spawn_px[0] + 2.8), "untimed puzzle uses free walking")

func _ready() -> void:
	AudioManager._headless = true
	SettingsManager.battle_animation = "off"
	SettingsManager.attack_timing = "normal"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	w = main.world_view
	w.trigger_scenes.connect(func(s,a): events.append([s,a]))
	equipment()
	movement()
	var args := OS.get_cmdline_user_args()
	if not "--route" in args: balance()
	if not "--balance" in args: await route()
	print("GEARWORKS checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

func pad(index: int) -> void:
	var p: Dictionary = w.map_data.pads[index]
	var c := w._pad_rect_px(p).get_center()
	GameState.px = c.x - 8
	GameState.py = c.y - 13
	w._latched_pads.erase(p.id)
	w.paused = false
	w.check_world_events()

func use_at(x: int,y: int,below: int,expected: String) -> void:
	GameState.px = x*8 - 4
	GameState.py = y*8 - 9 + below
	GameState.face = 1
	w.paused = false
	events.clear()
	check(w.try_interact() and not events.is_empty() and events[0][0]==[expected],"interaction "+expected+" got "+str(events))
	finish()

func arena(n: int) -> bool:
	var mid := "spire_f%d" % n
	var flag := "SPIRE_F%d_BOSS" % n
	var boss: Dictionary = w.map_data.bosses[0]
	pad(2)
	check(GameState.map_id==mid+"_arena" and main.dialogue_box.active,"boss lock "+mid)
	finish()
	if n==25: use_at(w.map_data.npcs[1].tile[0],w.map_data.npcs[1].tile[1],14,"tester25_intro")
	GameState.member_set_hp(0,2)
	use_at(w.spire_room.brazier_tile.x,w.spire_room.brazier_tile.y,0,"spire_brazier_rest")
	check(GameState.member_hp(0)==GameState.member_max_hp(0),"brazier "+mid)
	use_at(w.map_data.npcs[0].tile[0],w.map_data.npcs[0].tile[1],14,"crystal_saved")
	var saved := GameState.spire.serialize()
	GameState.spire.reset()
	check(GameState.load_game() and GameState.map_id==mid+"_arena" and JSON.parse_string(JSON.stringify(GameState.spire.serialize()))==JSON.parse_string(JSON.stringify(saved)),"save/load "+mid)
	var pos := w._entity_px(boss)
	GameState.px = pos.x
	GameState.py = pos.y
	w.run_cool = 0
	w.paused = false
	events.clear()
	w.check_world_events()
	if not check(events==[[[boss.intro_scene],"start_boss:"+boss.id]],"boss intro "+mid+" "+str(events)): return false
	finish()
	var before := GameState.spire.shards
	if not check(main.battle_view.active and main._active_boss_def.id==boss.id,"registered "+mid): return false
	if not check(fight(main.battle_view,true),"actual win "+mid): return false
	check(GameState.spire.has_key(mid),"key persists before dialogue "+mid)
	check(GameState.flags.has(flag) and main.dialogue_box.active,"victory dialogue "+mid)
	finish()
	var award := 55 if n==25 else 100
	check(GameState.spire.shards==before+award and GameState.spire.has_key(mid) and GameState.gear_owned.has(30 if n==25 else 31),"reward "+mid)
	main._on_dialogue_finished(boss.after_action)
	check(GameState.spire.shards==before+award,"reward once "+mid)
	w.run_cool = 0
	w.paused = false
	events.clear()
	w.check_world_events()
	check(events.is_empty() and not main.battle_view.active,"no respawn "+mid)
	if n==25: use_at(w.map_data.npcs[1].tile[0],w.map_data.npcs[1].tile[1],14,"tester25_after")
	pad(2)
	return check(GameState.map_id==("spire_f26" if n==25 else "spire_base"),"boss stairs "+mid)

func route() -> void:
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/gearworks_paths.json"))
	party(22)
	main.enter_world("spire_f21",Vector2(-1, -1))
	for n in range(21,31):
		var mid := "spire_f%d" % n
		if not check(GameState.map_id==mid, "arrive "+mid+" got "+GameState.map_id):return
		var sr := w.spire_room
		w.queue_redraw()
		await get_tree().process_frame
		var elite_count := 0
		check(not sr.floor_open_cell(sr.doors[0].at,sr.hero_cell(w)),"closed gate "+mid)
		w._ensure_geometry_cache(true)
		check(w._cave_minimap!=null,"minimap "+mid)
		check(sr.brazier_tile==Vector2i(-1,-1) and w.map_data.npcs.is_empty(),"no rest "+mid)
		check(not GameState.save_game(), "no puzzle saves "+mid)
		var start := sr.cell_center_px(sr.hero_cell(w))
		pad(0)
		check(GameState.map_id==mid and main.dialogue_box.active,"stairs lock "+mid)
		finish()
		GameState.px = start.x
		GameState.py = start.y
		w.check_world_events()
		for action in paths[mid]:
			var parts: PackedStringArray = action.split(" ")
			var ok := false
			w.paused = false
			w.run_cool = 0
			match parts[0]:
				"move":
					var input_name := "move_" + parts[1]
					var old_pos := sr.hero_cell(w)
					Input.action_press(input_name)
					# Replay a cell of normal walking or one complete machinery step.
					w._process(16.0 / w.WALK_SPEED)
					Input.action_release(input_name)
					while sr.sliding: w._process(0.017)
					if w.gear_floor.remaining > 0:
						w._process(w.gear_floor.GLIDE)
					ok = GameState.map_id != mid or sr.hero_cell(w) != old_pos
				"shift":
					ok = sr.try_era_shift(w,["past","present","future"].find(parts[1]))
				_:
					ok = w.try_interact()
			if not check(ok,"%s %s at %s" % [mid,action,sr.hero_cell(w)]): return
			finish()
			if parts[0] != "move": w.check_world_events()
			finish()
			if main.battle_view.active:
				elite_count += 1
				check(fight(main.battle_view,true),"elite "+mid)
				finish()
		check( elite_count == 0, "solution stays clear of optional fights "+mid)
		print("Traversed ",mid," -> ",GameState.map_id)
		if n in [25,30]:
			if not check(GameState.map_id==mid+"_arena","enter arena "+mid) or not arena(n): return
		else:
			check(GameState.spire.has_key(mid),"floor key "+mid)
	if not check(GameState.spire.unlocked_wing==3,"Wing III elevator unlocked"):return
	for stop in 3:
		main.enter_world("spire_base",Vector2(120,152))
		use_at(22,12,14,"spire_elevator_hello")
		check(main.choice_menu.active and main.choice_menu.options.size()==4,"lift menu")
		main.choice_menu.choose(3)
		check(main.choice_menu.active and main.choice_menu.options.size()==4,"upper stops")
		main.choice_menu.choose(stop)
		check(GameState.map_id==["spire_f20_arena","spire_f25_arena","spire_f30_arena"][stop],"upper stop "+str(stop))
	check(GameState.equip_gear(0,"shoes",30),"equip boots")
	check(GameState.equip_gear(0,"trinket_1",31),"equip lanyard")
	var b := main.battle_view
	for i in 2:
		b.begin_battle_group(["drone"],0)
		GameState.member_set_hp(1,1)
		b._hurt_member(b.foes[0],1,500)
		check(GameState.member_hp(1)==roundi(GameState.member_max_hp(1)*0.25),"lanyard quarter HP")
		b._hurt_member(b.foes[0],1,500)
		check(not GameState.member_alive(1),"lanyard once")
		GameState.heal_all()
