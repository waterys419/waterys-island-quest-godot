extends "res://scripts/test_spire_walk.gd"
## Walk every non-boss, non-rest Spire floor on the normal stair route and through Spire Test,
## asserting its encounter data, live patrol state and on-screen drawable sprites survive room entry.
## F9 is the reported "no monsters" floor: spire_f09 has 5 patrols, spire_f09_r2 has 4.

var groups: Dictionary = {}
var visited: Dictionary = {}
var menu: StartMenu

func _ready() -> void:
	AudioManager._headless = true
	SettingsManager.art_style = "v2"
	SettingsManager.battle_animation = "off"
	SettingsManager.attack_timing = "normal"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	w = main.world_view
	menu = main.start_menu
	groups = GameState._read_json_dict("res://data/spire_encounters.json")
	paths = {}
	for file in ["res://tests/wing1_paths.json", "res://tests/archive_paths.json", "res://tests/gearworks_paths.json"]:
		paths.merge(JSON.parse_string(FileAccess.get_file_as_string(file)))
	# Rest floors are deliberately empty. Every other Spire map has optional patrols.
	for mid in DataStore.maps:
		var id := str(mid)
		if not id.begins_with("spire_f") or id.ends_with("_arena"): continue
		var floor_no := int(DataStore.get_map(id).spire_floor)
		if floor_no % 5 == 0:
			check(groups.get(id, []).is_empty(), "rest floor has no encounters " + id)
		else:
			check(not groups.get(id, []).is_empty(), "patrol table for " + id)
	check(groups.get("spire_f09", []).size() == 5 and groups.get("spire_f09_r2", []).size() == 4, "F9 patrol counts")
	# Normal climb from each floor after a sanctuary; stair pads chain rooms exactly as play does.
	await walk_segment("spire_f01", ["spire_f01", "spire_f02", "spire_f03", "spire_f03_r2", "spire_f04"], "spire_f05")
	await walk_segment("spire_f06", ["spire_f06", "spire_f06_r2", "spire_f07", "spire_f08", "spire_f09", "spire_f09_r2"], "spire_f10")
	await walk_segment("spire_f11", ["spire_f11", "spire_f12", "spire_f13", "spire_f14"], "spire_f15")
	await walk_segment("spire_f16", ["spire_f16", "spire_f17", "spire_f18", "spire_f19"], "spire_f20")
	await walk_segment("spire_f21", ["spire_f21", "spire_f22", "spire_f23", "spire_f24"], "spire_f25")
	await walk_segment("spire_f26", ["spire_f26", "spire_f27", "spire_f28", "spire_f29"], "spire_f30")
	# Optional side rooms are normal map entries too.
	for mid in ["spire_f07_r2", "spire_f17_r2"]:
		party(15)
		var oside: Array = DataStore.get_map(mid).spawn_px
		main.enter_world(mid, Vector2(oside[0], oside[1]))
		await get_tree().process_frame
		await get_tree().process_frame
		check_room(mid)
		await puzzle(mid)
	# Spire Test: the actual Debug Room picker for every floor, no arena (bosses have no field patrols).
	party(18)
	GameState.recruit_warlock()
	main.enter_world("cave_d", Vector2(-1, -1))
	select_item("Debug Room")
	portal()
	for n in range(1, 31):
		warp_to(n)
		var mid := "spire_f%02d" % n
		if n % 5 == 0:
			check_rest(mid)
		else:
			check_room(mid)
	for mid in groups:
		check(visited.has(str(mid)), "walked patrol room " + str(mid))
	check(visited.keys().size() == groups.keys().size(), "walked all %d patrol rooms" % groups.size())
	print("SPIRE_ENEMY_WALK checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))

func walk_segment(start_mid: String, mids: Array, rest_mid: String) -> void:
	party(15)
	var sp: Array = DataStore.get_map(start_mid).spawn_px
	main.enter_world(start_mid, Vector2(sp[0], sp[1]))
	await get_tree().process_frame
	await get_tree().process_frame
	for mid in mids:
		check(GameState.map_id == mid, "normal climb arrives " + mid + " got " + GameState.map_id)
		check_room(mid)
		await puzzle(mid)
	check(GameState.map_id == rest_mid, "climb reaches sanctuary " + rest_mid + " got " + GameState.map_id)
	check_rest(rest_mid)

func check_rest(mid: String) -> void:
	check(GameState.map_id == mid, "sanctuary map " + mid)
	check(groups.get(mid, []).is_empty() and w.map_data.get("foes", []).is_empty(), "sanctuary has no field foes " + mid)

func check_room(mid: String) -> void:
	var expected: Array = groups.get(mid, [])
	visited[mid] = true
	check(GameState.map_id == mid, "room map " + mid + " got " + GameState.map_id)
	check(not expected.is_empty(), "patrols exist on " + mid)
	check(w.map_data.get("foes", []) == expected, "all patrols on " + mid)
	check(GameState.foes_dead.is_empty() and w.run_cool == 0.0 and not w.in_battle, "fresh room state " + mid)
	var ox := -w.cam_offset.x * 2.0
	var oy := -w.cam_offset.y * 2.0
	var objects: Array = []
	w._append_common_dungeon_entities_v2(objects, ox, oy, false)
	var room_rect := Rect2(0, 0, w.map_w * 16.0, w.map_h * 16.0).grow(48.0)
	for foe in expected:
		var slot := int(foe.slot)
		check(not w._cave_foe_cleared(foe), "live slot %d on %s" % [slot, mid])
		check(w._classic_foe_frame(str(foe.enemy)) != null, "classic foe art " + str(foe.enemy))
		var base: Vector2 = w._foe_patrol_pos(foe) * 2.0
		check(room_rect.has_point(base), "patrol inside room %s slot %d at %s" % [mid, slot, base])
		var foot: Vector2 = base + Vector2(ox + 16.0, oy + 28.0)
		var found := false
		for obj in objects:
			if obj.tex == null: continue
			var rect := Rect2(obj.pos, obj.size)
			if rect.grow(6.0).has_point(foot):
				found = true
				break
		check(found, "drawable patrol %s slot %d at %s" % [mid, slot, foot])

func portal() -> void:
	check(main.debug_room.busy(), "debug portal started")
	main.debug_room.fx._process(1.0)

func select_item(label: String) -> void:
	main._on_open_start_menu()
	menu.select_main_by_name(label)

func warp_to(n: int, arena_start := false, era := 1) -> void:
	select_item("Spire Test")
	check(menu.get_mode() == "spire_test", "Spire Test picker")
	menu.warp.floor_no = n
	menu.warp.arena = arena_start
	menu.warp.era = era
	menu._refresh()
	for label in menu._sub_rows:
		check(label.get_minimum_size().x <= 288, "Spire Test row fits: " + label.text)
	menu.step_confirm()
	var mid := "spire_f%02d" % n + ("_arena" if arena_start else "")
	check(GameState.map_id == mid and GameState.in_spire_test() and not w.paused, "Spire Test warp " + mid)
	check(w.can_stand(GameState.px, GameState.py), "valid Spire Test entry " + mid)
	check(GameState.spire.keys.is_empty() and GameState.spire.shards == 0 and GameState.spire.best_floor == n, "fresh Spire Test progress " + mid)
	check(GameState.flags.has("PORTAL") and GameState.flags.has("ERA_LENS"), "Spire Test flags")
