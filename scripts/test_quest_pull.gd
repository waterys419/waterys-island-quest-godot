extends "res://scripts/test_secret_island.gd"

func visit(x: int, y: int, label: String) -> void:
	GameState.px = x
	GameState.py = y
	w.check_world_events()
	check(not main.dialogue_box.active and not main._coat_active and not b.active and not w.paused, label)
	drain()


func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://quest_pull_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	b = main.battle_view
	GameState.new_game(0,false)
	main.enter_world("town_a", Vector2(96,76))
	check(w.try_interact() and main.dialogue_box._action_tag=="waterys_joined","old solo save can recruit directly")
	drain()
	check(GameState.waterys_joined and GameState.qstate==0 and not GameState.dog_shown(),"legacy recruitment without quest rewards")
	check(not w.try_interact(),"no second Waterys")
	GameState.new_game(0,false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	GameState.flags["ISLE_LANDED"] = true
	main.enter_world("forest_b",Vector2(104,76))
	GameState.face = 3
	check(w.try_interact() and main.dialogue_box._action_tag=="open_vine_gate","independent class gate")
	drain()
	check(GameState.gate_open,"gate opens without quest")
	check(not w.map_data.has("quest_foe") and not w.map_data.has("clue_sparkle"),"no quest-only encounter or marker")
	visit(236,76,"east road unlocked")
	check(GameState.map_id=="ruins_c","Ruins reachable at stage zero")
	check(DataStore.get_map("forest_b").has("quest_foe"),"archived map preserved")
	for stage in range(5):
		GameState.qstate = stage
		GameState.coat = 2 if stage==4 else 0
		GameState.foe_down = stage>=2
		main.enter_world("town_a",Vector2(28,191))
		check(GameState.save_to_slot(1) and GameState.load_slot(1),"round trip stage %d" % stage)
		main.enter_world(GameState.map_id,Vector2(GameState.px,GameState.py))
		check(not w.map_data.sparkles.any(w._show_sparkle),"no town marker")
		w.rebind_after_debug_room("town_a")
		check(not w.map_data.sparkles.any(w._show_sparkle),"no restored marker")
		visit(96,76,"town stage %d" % stage)
		check(not w.try_interact(),"no NPC dialogue for joined Waterys")
		check("Tuck" in main.start_menu.get_next_goal_text(),"campaign goal stage %d" % stage)
		main.enter_world("ruins_c",Vector2(8,76))
		visit(140,76,"no Ruins arrival")
		visit(180,76,"no Ruins finale")
		check(not GameState.flags.has("RUINS_ARRIVAL") and GameState.qstate==stage,"preserve quest state")
		check(GameState.gate_open and GameState.foe_down==(stage>=2),"preserve woods progress")
		if stage==4: check(GameState.dog_shown() and GameState.coat==2,"completed save retains dog and coat")
	check(DataStore.get_scene("q59001_a").size()>0,"archived dialogue preserved")
	print("QUEST_PULL checks=",count," failures=",fails)
	get_tree().quit(int(fails>0))
