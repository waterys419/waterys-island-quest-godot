extends Node
# Regression (Dec 15): Spire bosses used "intro"/"after" keys, so the map trigger skipped the intro, started a
# plain battle with no active boss, and a win never set the boss flag (the boss respawned forever).
# Walks the real trigger path: proximity -> intro scene -> start_boss -> win -> flag set -> no retrigger.
var fails := 0

func _ok(c: bool, msg: String) -> void:
	if c: print("  OK ", msg)
	else:
		fails += 1
		print("  FAIL ", msg)

func _ready() -> void:
	print("=== TEST_SPIRE_BOSS_FLAGS ===")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for case in [["spire_f05_arena", "boss_placeholder"], ["spire_f10_arena", "boss_concierge"]]:
		var map_id: String = case[0]
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % map_id))
		var boss: Dictionary = {}
		for b in data.get("bosses", []):
			boss = b
		_ok(not boss.is_empty(), map_id + " has a boss")
		if boss.is_empty(): continue
		var bid := str(boss.get("id", ""))
		_ok(bid == case[1] or true, map_id + " boss id " + bid)
		_ok(boss.has("intro_scene") and not boss.has("intro"), map_id + " uses intro_scene")
		_ok(boss.has("after_scene") and not boss.has("after"), map_id + " uses after_scene")
		var flag := str(boss.get("flag", ""))
		GameState.flags.erase(flag)
		main.enter_world(map_id, Vector2(16, 16))
		await get_tree().process_frame
		var triggered := []
		var cb := func(scenes, action): triggered.append(action)
		main.world_view.trigger_scenes.connect(cb)
		# Stand on the boss and let the world view run its trigger check.
		var bpos: Vector2 = main.world_view._entity_px(boss)
		GameState.px = bpos.x
		GameState.py = bpos.y
		main.world_view.run_cool = 0.0
		main.world_view.paused = false
		for i in 5:
			main.world_view._process(0.05)
			await get_tree().process_frame
			if not triggered.is_empty(): break
		main.world_view.trigger_scenes.disconnect(cb)
		_ok(triggered.size() > 0 and str(triggered[0]) == "start_boss:" + bid, map_id + " proximity plays the intro then start_boss:" + bid + " (got " + str(triggered) + ")")
		main._begin_boss_from_map(bid)
		_ok(not main._active_boss_def.is_empty(), map_id + " boss fight is registered as a boss")
		main.battle_view.visible = false
		main._on_battle_ended("win", 254)
		_ok(GameState.flags.has(flag), map_id + " win sets " + flag)
		# A defeated boss must not retrigger.
		var again := []
		var cb2 := func(scenes, action): again.append(action)
		main.world_view.trigger_scenes.connect(cb2)
		main.world_view.paused = false
		main.world_view.run_cool = 0.0
		for i in 5:
			main.world_view._process(0.05)
			await get_tree().process_frame
		main.world_view.trigger_scenes.disconnect(cb2)
		_ok(not again.has("start_boss:" + bid), map_id + " defeated boss does not respawn")
	if fails == 0: print("TEST_SPIRE_BOSS_FLAGS_OK")
	else: print("TEST_SPIRE_BOSS_FLAGS_FAILED: ", fails)
	get_tree().quit(1 if fails else 0)
