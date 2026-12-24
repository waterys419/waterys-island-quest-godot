extends Node

# In story order. A later dungeon must survive every earlier guard and boss flag.
const DUNGEONS := [
	["CAVE", "KINGBAT", ["cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4"]],
	["SHRINE", "WARDEN", ["shrine_f", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4"]],
	["MINE", "FOREMAN", ["mine_e", "mine_b2", "mine_b3", "mine_depths"]],
	["RELIQUARY", "CINDERKEEPER", ["locked_shrine_b1", "locked_shrine_b2", "locked_shrine_b3", "locked_shrine_b4"]],
]
var failures := 0
var checks := 0
var starts: Array = []

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func _ready() -> void:
	call_deferred("run")

func at_ladder(w, pad: Dictionary) -> void:
	var center: Vector2 = w._pad_rect_px(pad).get_center()
	GameState.px = center.x - 8
	GameState.py = center.y - 13
	w._latched_pads.clear()
	w.check_world_events()

func visible_guard(w, center: Vector2) -> bool:
	# Use the field renderer's real sprite list with the pad in view, even headless.
	var objects: Array = []
	var screen_center := Vector2(384, 208)
	var offset := screen_center - center * 2
	w._append_common_dungeon_entities_v2(objects, offset.x, offset.y, false)
	for obj in objects:
		if obj.get("tex") != null and absf(obj.y - (screen_center.y + 2)) < 0.1 and Rect2(obj.pos, obj.size).has_point(screen_center - Vector2(0, 6)):
			return true
	return false

func run() -> void:
	GameState.save_path = "user://ladder-guards.json"
	SettingsManager.set_config_path("user://ladder-guards.cfg")
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.set_process(false)
	GameState.new_game(0)
	main.enter_world("cave_d", Vector2(28, 95))
	var w = main.world_view
	w.paused = true
	w.start_battle.disconnect(main._on_start_battle)
	w.start_battle.connect(func(key, slot, _pos, group): starts.append([key, slot, group]))
	var tested := {}
	for late in [false, true]:
		GameState.new_game(0)
		for dungeon in DUNGEONS:
			var floors: Array = dungeon[2]
			for i in floors.size():
				var id: String = floors[i]
				var m := DataStore.get_map(id)
				w.load_map(id, Vector2(m.spawn_px[0], m.spawn_px[1]))
				var down: Array = m.pads.filter(func(p): return p.get("label") == "DOWN")
				check(down.size() == int(i < floors.size() - 1), id + " descent count")
				for p in m.pads:
					if p not in down:
						check(not p.has("guard_slot"), id + " free return " + p.id)
				if down.is_empty(): continue
				var pad: Dictionary = down[0]
				tested[pad.id] = true
				var flag := "%s_GUARD_%d" % [dungeon[0], i]
				var guards: Array = m.foes.filter(func(f): return f.slot == pad.get("guard_slot", -1))
				check(guards.size() == 1, id + " one guard")
				if guards.size() != 1: continue
				var foe: Dictionary = guards[0]
				check(foe.guard_flag == flag and foe.get("guard_clear_boss", "KINGBAT") == dungeon[1], id + " persistence keys")
				var center: Vector2 = w._pad_rect_px(pad).get_center()
				check(foe.stationary and w._foe_patrol_pos(foe) + Vector2(8,13) == center, id + " guard centered on ladder")
				w.run_cool = 0
				check(w._active_pad_guard(pad) == foe and visible_guard(w, center), id + " visible before victory")
				GameState.flags[dungeon[1]] = true
				check(w._active_pad_guard(pad).is_empty() and not visible_guard(w, center), id + " completed dungeon stays clear")
				GameState.flags.erase(dungeon[1])
				for key in ["LANTERN", "MINE_LIT", "MELTED", "FUT_ARRIVED"]: GameState.flags[key] = true
				starts.clear()
				at_ladder(w, pad)
				check(GameState.map_id == id and starts == [[foe.enemy, int(foe.slot), foe.group]], id + " starts guard battle")
				if not late: continue
				w.run_cool = 1
				w.anim_t = 0
				w.check_world_events()
				check(GameState.map_id == id and starts.size() == 1 and visible_guard(w, center), id + " cooldown keeps guard and blocks descent")
				main.battle_view.enemy_slot = int(foe.slot)
				main.battle_view.win_step = 1
				main.battle_view._advance_win()
				check(GameState.flags.has(flag) and GameState.load_game(), id + " victory saved")
				w.load_map(id, Vector2(m.spawn_px[0], m.spawn_px[1]))
				w.run_cool = 0
				check(w._active_pad_guard(pad).is_empty() and not visible_guard(w, center), id + " stays clear after reload")
				at_ladder(w, pad)
				check(GameState.map_id == floors[i+1] and starts.size() == 1, id + " descends after victory")
			if late: GameState.flags[dungeon[1]] = true
	for m in DataStore.maps.values():
		for pad in m.get("pads", []):
			if pad.has("guard_slot"):
				check(tested.has(pad.id), "uncovered guard " + pad.id)
	print("LADDER_GUARDS checks=%d failures=%d" % [checks, failures])
	get_tree().quit(int(failures > 0))
