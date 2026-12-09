class_name WorldView
extends Node2D
## Renders Turtle Town and Mossback Woods (Mossback Woods) with seamless 16:9 widescreen framing,
## SNES-faithful pixel movement/corner-sliding, Coldmountain follower, NPCs, vine gate,
## quest Mossling, chests, signs, sparkle clue, and data-driven map transitions.

signal trigger_scenes(scene_ids: Array, action_tag: String)
signal trigger_dynamic(speaker: String, lines: Array, action_tag: String)
signal start_battle(enemy_key: String, slot: int, enemy_pos: Vector2, group_keys: Array)
signal open_start_menu
signal open_travel_menu

const ERA_SCENERY = preload("res://scripts/era_scenery.gd")

const VIEW_W := 384.0
const VIEW_H := 216.0
const WALK_SPEED := 112.0 # ~2 px per SNES 60Hz frame, crisp and responsive

var cave_water: Sprite2D
var map_data: Dictionary = {}
var asset_map: Dictionary = {}
var asset_tiles: Array = []
var asset_sheet: String = ""
var asset_cols: int = 16
var asset_grass_idx: int = -1
var asset_border_idx: int = -1
var rows: Array = []
var map_w: int = 32
var map_h: int = 28
var border_tile: String = "T"

var cam_offset: Vector2 = Vector2.ZERO
var moving: bool = false
var anim_t: float = 0.0
var run_cool: float = 0.0
var _latched_pads: Dictionary = {} # pad_id -> true until hero walks completely clear of the pad rect
var paused: bool = false
# Last frame the world was paused (dialogue/menu). The Confirm press that closes a box must not also interact.
var _paused_frame: int = -10
var in_battle: bool = false
var last_portal_screen_pos: Vector2 = Vector2.ZERO
var _mine_checked: bool = false
var _speaker_index: int = 0


func _ready() -> void:
	if has_node("/root/SettingsManager"):
		SettingsManager.settings_changed.connect(queue_redraw)


func _use_v2_world() -> bool:
	return GameState.map_id in ["town_a", "forest_b", "ruins_c", "coast_g", "cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "shrine_f", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths", "portal_hub", "ow_present", "tea_house", "ow_future", "ow_past", "hollow_b2", "hollow_b3", "past_cave", "deep_hollow", "past_shrine", "past_temple", "past_cove", "old_forest", "village_a", "frozen_town", "warming_hut", "frozen_forest", "buried_ruins", "ice_cave", "snowstorm_tower", "tower_2f", "tower_3f", "boardroom", "locked_shrine", "frozen_coast"] and SettingsManager.art_style == "v2" and AssetStore.has_art_v2


func _use_v2_town() -> bool:
	return GameState.map_id == "town_a" and SettingsManager.art_style == "v2" and AssetStore.has_art_v2


func load_map(new_map_id: String, spawn_px: Vector2 = Vector2(-1, -1)) -> void:
	map_data = DataStore.get_map(new_map_id)
	if map_data.is_empty():
		push_error("WorldView: unknown map %s" % new_map_id)
		return
	GameState.map_id = new_map_id
	GameState.foes_dead.clear()
	_mine_checked = false
	rows = map_data.get("rows", [])
	map_w = int(map_data.get("width", 32))
	map_h = int(map_data.get("height", 28))
	border_tile = str(map_data.get("border_tile", "T"))

	if is_instance_valid(cave_water):
		cave_water.free()
	if (map_data.has("cave_floor") or map_data.has("shrine_floor") or map_data.has("mine_floor")) and "~" in "".join(rows):
		cave_water = load("res://scripts/cave_water.gd").new()
		add_child(cave_water)
		cave_water.configure(rows, map_w, map_h)
	# Bind exported SNES tile sheet & tile indices from assets/maps.json if present
	asset_map = {} if map_data.has("cave_floor") or map_data.has("shrine_floor") or map_data.has("mine_floor") else DataStore.get_asset_map(new_map_id)
	asset_tiles = asset_map.get("tiles", [])
	asset_sheet = str(asset_map.get("sheet", ""))
	asset_cols = int(asset_map.get("sheet_columns", 16))
	asset_grass_idx = -1
	asset_border_idx = -1
	if not asset_tiles.is_empty():
		var tids: Array = asset_map.get("tile_ids", [])
		for i in range(tids.size()):
			if int(tids[i]) == 1537: # SNES GRASS_WORD for opened vine gate
				asset_grass_idx = i
				break
		if asset_grass_idx < 0 and asset_tiles.size() > 9:
			asset_grass_idx = int(asset_tiles[9][14])
		asset_border_idx = int(asset_tiles[0][0])

	if spawn_px.x >= 0.0 and spawn_px.y >= 0.0:
		GameState.px = spawn_px.x
		GameState.py = spawn_px.y
	if map_data.has("spawn_face") and spawn_px == Vector2(float(map_data.get("spawn_px", [-1, -1])[0]), float(map_data.get("spawn_px", [-1, -1])[1])):
		GameState.face = int(map_data["spawn_face"])
	# Saves from before the source crystal relocation can overlap its new feet.
	if GameState.map_id == "mine_e" and not can_stand(GameState.px, GameState.py):
		GameState.px = 28.0
		GameState.py = 95.0
	# The expanded cave retains its old map ID. Move only invalid old-save
	# positions to this floor's safe arrival; retain quest/inventory flags.
	if (map_data.has("cave_floor") or map_data.has("shrine_floor") or map_data.has("mine_floor")) and not can_stand(GameState.px, GameState.py):
		var safe: Array = map_data["spawn_px"]
		GameState.px = float(safe[0])
		GameState.py = float(safe[1])
	_rescue_if_trapped_in_forest()
	GameState.reset_trail()
	_latch_overlapping_pads()
	_update_camera()
	AudioManager.play_music(str(map_data.get("song", "town")))
	queue_redraw()


func _rescue_if_trapped_in_forest() -> void:
	## Old-save safety: if hero loads east of the Mossback Woods dividing wall while the vine gate
	## is still closed (or inside a newly walled tile), place them cleanly on the west road.
	if GameState.map_id != "forest_b":
		return
	var east_while_closed := (not GameState.gate_open and GameState.px >= 112.0)
	var stuck_in_wall := not can_stand(GameState.px, GameState.py)
	if east_while_closed or stuck_in_wall:
		GameState.px = 100.0
		GameState.py = 76.0
		GameState.face = 3


func _hero_feet_rect() -> Rect2:
	return Rect2(GameState.px + 4.0, GameState.py + 10.0, 8.0, 6.0)


func _pad_rect_px(pad: Dictionary) -> Rect2:
	var rt: Array = pad.get("rect_tiles", [0, 0, 3, 3])
	return Rect2(float(rt[0]) * 8.0, float(rt[1]) * 8.0, float(rt[2]) * 8.0, float(rt[3]) * 8.0)


func _latch_overlapping_pads() -> void:
	_latched_pads.clear()
	var feet := _hero_feet_rect()
	for pad in map_data.get("pads", []):
		if feet.intersects(_pad_rect_px(pad)):
			_latched_pads[str(pad.get("id", ""))] = true


func is_pad_latched(pad_id: String) -> bool:
	return _latched_pads.has(pad_id)


func _pad_when_ok(pad: Dictionary) -> bool:
	var expr := str(pad.get("when", "")).strip_edges()
	if expr.is_empty():
		return true
	if expr == "waterys_joined":
		return GameState.waterys_joined
	if expr == "gamersnacks_joined":
		return GameState.gamersnacks_joined
	if expr.begins_with("qstate=="):
		return GameState.qstate == int(expr.substr(8))
	if expr.begins_with("qstate>="):
		return GameState.qstate >= int(expr.substr(8))
	if expr.begins_with("qstate<="):
		return GameState.qstate <= int(expr.substr(8))
	if expr.begins_with("qstate>"):
		return GameState.qstate > int(expr.substr(7))
	if expr.begins_with("qstate<"):
		return GameState.qstate < int(expr.substr(7))
	return true


func feet_tile_x() -> int:
	return int(GameState.px + 8.0) >> 3


func feet_tile_y() -> int:
	return int(GameState.py + 13.0) >> 3


func _tile_char(tx: int, ty: int) -> String:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return border_tile
	var row := str(rows[ty])
	if tx >= row.length():
		return border_tile
	var ch := row.substr(tx, 1)
	if GameState.map_id == "forest_b" and ch == "V" and GameState.gate_open:
		return "."
	if GameState.map_id == "mine_e" and ch == "W" and GameState.flags.has("MELTED"):
		return "_"
	if GameState.map_id == "buried_ruins" and ch == "G" and GameState.flags.has("GOLEM"):
		return "_"
	var gate_flags := {"hollow_b2":{"G":"RIDDLE","J":"ROOTGATE"},"deep_hollow":{"E":"EXEC","G":"CDOOR"},"snowstorm_tower":{"G":"GATE1"},"tower_2f":{"G":"SW_A","J":"SW_B"},"tower_3f":{"G":"PASSWORD"}}
	var map_gates: Dictionary = gate_flags.get(GameState.map_id,{})
	if map_gates.has(ch) and GameState.flags.has(map_gates[ch]):
		if GameState.map_id in ["deep_hollow","hollow_b2"]: return "_"
		return "y" if GameState.map_id=="tower_2f" else "m"
	return ch


func _solid_tile(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return true
	return DataStore.is_tile_solid(_tile_char(tx, ty))


func _obj_blocks(x: float, y: float) -> bool:
	var ix := int(x)
	var iy := int(y)
	for npc in map_data.get("npcs", []):
		var ikind := str(npc.get("interaction", ""))
		if ikind == "waterys" and GameState.waterys_joined:
			continue
		if ikind == "gamersnacks" and GameState.gamersnacks_joined:
			continue
		if not bool(npc.get("solid", true)):
			continue
		var p := _entity_px(npc)
		var ox := int(p.x)
		var oy := int(p.y)
		if ix + 11 >= ox + 4 and ix + 4 <= ox + 11 and iy + 15 >= oy + 9 and iy + 10 <= oy + 15:
			return true
	for chest in map_data.get("chests", []):
		var p := _entity_px(chest)
		var ox := int(p.x)
		var oy := int(p.y)
		if ix + 11 >= ox + 4 and ix + 4 <= ox + 11 and iy + 15 >= oy + 9 and iy + 10 <= oy + 15:
			return true
	return false


func can_stand(x: float, y: float) -> bool:
	var ix := int(x)
	var iy := int(y)
	if ix < 0 or iy < 0 or ix > map_w * 8 - 12 or iy > map_h * 8 - 16:
		return false
	if _solid_tile((ix + 4) >> 3, (iy + 10) >> 3) or _solid_tile((ix + 11) >> 3, (iy + 10) >> 3):
		return false
	if _solid_tile((ix + 4) >> 3, (iy + 15) >> 3) or _solid_tile((ix + 11) >> 3, (iy + 15) >> 3):
		return false
	return not _obj_blocks(x, y)


func _step_x(d: float, holding_y: bool) -> void:
	var nx := GameState.px + d
	if can_stand(nx, GameState.py):
		GameState.px = nx
		return
	if holding_y:
		return
	for k in [2.0, 4.0]:
		if can_stand(nx, GameState.py - k):
			GameState.py -= minf(absf(d), 2.0)
			return
		if can_stand(nx, GameState.py + k):
			GameState.py += minf(absf(d), 2.0)
			return


func _step_y(d: float, holding_x: bool) -> void:
	var ny := GameState.py + d
	if can_stand(GameState.px, ny):
		GameState.py = ny
		return
	if holding_x:
		return
	for k in [2.0, 4.0]:
		if can_stand(GameState.px - k, ny):
			GameState.px -= minf(absf(d), 2.0)
			return
		if can_stand(GameState.px + k, ny):
			GameState.px += minf(absf(d), 2.0)
			return


func _entity_px(ent: Dictionary) -> Vector2:
	if ent.has("px"):
		var a: Array = ent["px"]
		return Vector2(float(a[0]), float(a[1]))
	var t: Array = ent.get("tile", [0, 0])
	return Vector2(float(t[0]) * 8.0 - 4.0, float(t[1]) * 8.0 - 9.0)


func _near(pos: Vector2, radius: float) -> bool:
	return absf(GameState.px - pos.x) < radius and absf(GameState.py - pos.y) < radius


func _update_camera() -> void:
	var world_w := float(map_w * 8)
	var world_h := float(map_h * 8)
	var cx: float
	if world_w <= VIEW_W:
		cx = -(VIEW_W - world_w) * 0.5
	else:
		cx = clampf(GameState.px + 8.0 - VIEW_W * 0.5, 0.0, world_w - VIEW_W)
	var cy: float
	if world_h <= VIEW_H:
		cy = -(VIEW_H - world_h) * 0.5
	else:
		cy = clampf(GameState.py + 8.0 - VIEW_H * 0.5, 0.0, world_h - VIEW_H)
	cam_offset = Vector2(floorf(cx), floorf(cy))


func _process(delta: float) -> void:
	if not visible:
		return
	anim_t += delta
	if run_cool > 0.0:
		run_cool = maxf(0.0, run_cool - delta)
	if paused or in_battle:
		_paused_frame = Engine.get_process_frames()
		moving = false
		queue_redraw()
		return

	if Input.is_action_just_pressed("menu"):
		open_start_menu.emit()
		return

	var vx := Input.get_axis("move_left", "move_right")
	var vy := Input.get_axis("move_up", "move_down")
	moving = false
	var step := WALK_SPEED * delta
	var hold_x := absf(vx) > 0.2
	var hold_y := absf(vy) > 0.2
	if hold_x:
		_step_x(signf(vx) * step, hold_y)
		GameState.face = 2 if vx < 0.0 else 3
		moving = true
	if hold_y:
		_step_y(signf(vy) * step, hold_x)
		if not hold_x:
			GameState.face = 1 if vy < 0.0 else 0
		moving = true

	if moving:
		GameState.push_trail(Vector2(GameState.px, GameState.py))

	_update_camera()

	if Input.is_action_just_pressed("confirm") and Engine.get_process_frames() - _paused_frame > 1:
		try_interact()
		queue_redraw()
		return

	check_world_events()
	queue_redraw()


func check_world_events() -> void:
	if map_data.get("era","")=="past" and not GameState.flags.has("PAST_ARRIVED"):
		if GameState.map_id=="ow_past":
			trigger_scenes.emit(["past_arrive"],"past_arrived")
			return
		GameState.flags["PAST_ARRIVED"]=true
		GameState.save_game()
	if map_data.get("era", "") == "future" and not GameState.flags.has("FUT_ARRIVED"):
		if GameState.map_id == "ow_future":
			trigger_scenes.emit(["fut_arrive"], "future_arrived")
			return
		GameState.flags["FUT_ARRIVED"] = true
		GameState.save_game()
	# Frostcopper Mine arrival guard: pitch dark without Tuck's Lantern -> bounce out; first lit entry sets MINE_LIT (SNES main.c:1508-1509)
	if GameState.map_id == "mine_e" and not _mine_checked:
		_mine_checked = true
		if not GameState.flags.has("LANTERN"):
			trigger_scenes.emit(["mine_dark"], "mine_bounce_out")
			return
		elif not GameState.flags.has("MINE_LIT"):
			GameState.flags["MINE_LIT"] = true
			GameState.save_game()
			trigger_scenes.emit(["mine_lit"], "")
			return

	# BIG walk-on transition pads, ladders, and road exits (no Confirm press, no bounce-back loop)
	var feet := _hero_feet_rect()
	for pad in map_data.get("pads", []):
		var pid := str(pad.get("id", ""))
		var prect := _pad_rect_px(pad)
		var inside := feet.intersects(prect)
		if not inside:
			_latched_pads.erase(pid)
			continue
		var once_flag := str(pad.get("if_not_flag", ""))
		if not once_flag.is_empty() and GameState.flags.has(once_flag):
			continue
		if _latched_pads.has(pid):
			continue
		if not _pad_when_ok(pad):
			_latched_pads[pid] = true
			if pad.has("locked_scene"):
				trigger_scenes.emit([str(pad["locked_scene"])], "")
				return
			continue
		_latched_pads[pid] = true
		var p_interact := str(pad.get("interaction", ""))
		if p_interact == "portal_door":
			if not GameState.flags.has("FOREMAN"):
				trigger_scenes.emit(["portal_closed"], "")
			elif not GameState.flags.has("PORTAL"):
				trigger_scenes.emit(["portal_open"], "portal_enter_hub")
			else:
				AudioManager.play_sfx("door")
				load_map("portal_hub", Vector2(28, 95))
				GameState.save_game()
			return
		var kind := str(pad.get("kind", "pad"))
		if kind == "transition" or kind == "ladder":
			if pad.has("guard_slot"):
				for foe in map_data.get("foes",[]):
					if int(foe.slot)==int(pad.guard_slot) and not _cave_foe_cleared(foe):
						_latched_pads.erase(pid)
						if run_cool > 0: return
						start_battle.emit(str(foe.enemy),int(foe.slot),_entity_px(foe),foe.group)
						return
			var target_map := str(pad.get("target", ""))
			var sp: Array = pad.get("spawn_px", [8, 76])
			AudioManager.play_sfx("door")
			load_map(target_map, Vector2(float(sp[0]), float(sp[1])))
			GameState.save_game()
			return
		elif pad.has("scene"):
			trigger_scenes.emit([str(pad["scene"])], str(pad.get("action", "")))
			return

	# Field enemies
	if run_cool <= 0.0:
		for foe in map_data.get("foes", []):
			var slot := int(foe.get("slot", 0))
			if _cave_foe_cleared(foe):
				continue
			var fp := _foe_patrol_pos(foe)
			if _near(fp, 12.0):
				var ex0 := (maxf(0.0, fp.x - 28.0)) if (fp.x < GameState.px) else (fp.x + 28.0)
				var group: Array = foe.get("group", [])
				start_battle.emit(str(foe.get("enemy", "mossling")), slot, Vector2(ex0, fp.y), group)
				return

	# Story bosses / mini-bosses (proximity trigger -> intro scene -> no-run boss fight, exact SNES main.c:1540!)
	if run_cool <= 0.0:
		for boss in map_data.get("bosses", []):
			var bflag := str(boss.get("flag", ""))
			if not bflag.is_empty() and GameState.flags.has(bflag):
				continue
			var bpos := _entity_px(boss)
			var brad := float(boss.get("radius", 26.0))
			if _near(bpos, brad):
				var intro := str(boss.get("intro_scene", ""))
				var bid := str(boss.get("id", "boss"))
				if not intro.is_empty():
					trigger_scenes.emit([intro], "start_boss:" + bid)
				else:
					var bgroup: Array = boss.get("group", [str(boss.get("enemy", "captain"))])
					start_battle.emit(str(boss.get("enemy", "captain")), 254, bpos, bgroup)
				return

	# Mossback Woods quest triggers (exact SNES coordinates)
	if GameState.map_id == "forest_b":
		var qfoe: Dictionary = map_data.get("quest_foe", {})
		if not qfoe.is_empty() and GameState.gate_open and not GameState.foe_down:
			var qpos := Vector2(float(qfoe["px"][0]), float(qfoe["px"][1]))
			if _near(qpos, float(qfoe.get("radius", 16.0))):
				var qgroup: Array = qfoe.get("group", [])
				start_battle.emit(str(qfoe.get("enemy", "mossling")), 255, Vector2(qpos.x + 28.0, qpos.y), qgroup)
				return
		var clue: Dictionary = map_data.get("clue_sparkle", {})
		if not clue.is_empty() and GameState.foe_down and GameState.qstate == 1:
			if GameState.px > float(clue.get("trigger_x_gt", 200.0)) and GameState.py < float(clue.get("trigger_y_lt", 100.0)):
				trigger_scenes.emit(["grove_clue", "stop_grove_obj"], "clue_found")
				return


func try_interact() -> bool:
	var hxc := GameState.px + 8.0
	var hyc := GameState.py + 13.0

	# 1. NPCs (including Waterys — hidden once she joins the party, matching SNES main.c:1326!)
	for npc in map_data.get("npcs", []):
		var interact_kind := str(npc.get("interaction", ""))
		if interact_kind == "waterys" and GameState.waterys_joined:
			continue
		var np := _entity_px(npc)
		if interact_kind == "waterys":
			if _near(np, 26.0):
				if GameState.qstate == 0:
					trigger_scenes.emit(["q59001_a", "q59001_b", "q59001_c"], "waterys_intro_done")
				elif GameState.qstate == 3:
					trigger_scenes.emit(["q59001_turnin"], "coat_pick")
				elif GameState.qstate >= 4:
					trigger_scenes.emit(["waterys_join"], "waterys_joined")
				else:
					trigger_scenes.emit(["hub_hint"], "")
				return true
		elif interact_kind == "deified":
			if _near(np, 26.0):
				if GameState.flags.has("SUNDER"):
					trigger_scenes.emit(["deified_again"], "")
				else:
					trigger_scenes.emit(["deified_hello"], "deified_teach")
				return true
		elif interact_kind == "gamersnacks":
			if GameState.gamersnacks_joined:
				continue
			if _near(np, 26.0):
				if not GameState.flags.has("GULLS"):
					trigger_scenes.emit(["gulls_intro"], "start_boss:gulls")
				else:
					trigger_scenes.emit(["gamer_join"], "gamersnacks_joined")
				return true
		else:
			var ox := np.x + 8.0
			var oy := np.y + 12.0
			if absf(hxc - ox) < 20.0 and absf(hyc - oy) < 22.0:
				if interact_kind.begins_with("past:"):
					_talk_past(interact_kind.trim_prefix("past:"))
				elif interact_kind.begins_with("future:"):
					_talk_future(interact_kind.trim_prefix("future:"))
				elif interact_kind == "pip":
					trigger_scenes.emit(["pip_hello"], "pip_hint")
				elif interact_kind == "tuck":
					if not GameState.flags.has("TUCK"):
						trigger_scenes.emit(["tuck_intro"], "tuck_met")
					elif GameState.flags.has("FOREMAN"):
						trigger_scenes.emit(["tuck_done"], "")
					elif GameState.flags.has("LANTERN") and GameState.flags.has("EMBER"):
						trigger_scenes.emit(["tuck_ready"], "")
					else:
						trigger_scenes.emit(["tuck_wait"], "")
				elif interact_kind == "smith":
					trigger_scenes.emit(["smith_hello"], "open_shop:brindle")
				elif interact_kind == "meril":
					trigger_scenes.emit(["meril_hello"], "open_shop:meril")
				elif interact_kind == "crystal":
					GameState.save_game()
					AudioManager.play_sfx("heal")
					trigger_scenes.emit(["crystal_saved"], "")
				elif interact_kind == "mabel":
					var scenes: Array = ["mabel_hello"]
					if not GameState.flags.has("MABEL_BREWS_GIVEN"):
						if int(GameState.inv.get(1, 0)) <= 6:
							GameState.give_item(1, 3)
							GameState.flags["MABEL_BREWS_GIVEN"] = true
							GameState.save_game()
							scenes.append("mabel_gift")
						else:
							scenes.append("mabel_gift_full")
					trigger_scenes.emit(scenes, "mabel_main")
				elif interact_kind == "akhir":
					if not GameState.flags.has("AKHIR_MET"):
						GameState.flags["AKHIR_MET"] = true
						trigger_scenes.emit(["akhir_hello"], "akhir_main")
					else:
						trigger_scenes.emit([], "akhir_main")
				else:
					trigger_scenes.emit([str(npc.get("scene", "nothing"))], "")
				return true

	# 2. Chests
	for chest in map_data.get("chests", []):
		var cp := _entity_px(chest)
		var ox := cp.x + 8.0
		var oy := cp.y + 12.0
		if absf(hxc - ox) < 18.0 and absf(hyc - oy) < 20.0:
			var cid := int(chest.get("id", 0))
			if GameState.chests_open.has(cid):
				trigger_dynamic.emit("", ["The chest is empty."], "")
			else:
				_open_chest(chest)
			return true

	# 3. Signs
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 8.0, float(sign_obj["tile"][1]) * 8.0)
		if _near(sp, 22.0):
			trigger_scenes.emit([str(sign_obj.get("scene", "hub_sign2"))], "")
			return true

	if GameState.map_id == "buried_ruins" and not GameState.flags.has("GOLEM") and _near(Vector2(168,104),22):
		trigger_scenes.emit(["look_paywall"], "")
		return true

	# 4. Vine gate in Mossback Woods
	if GameState.map_id == "forest_b" and not GameState.gate_open and map_data.has("vine_gate"):
		var vg: Dictionary = map_data["vine_gate"]
		var vpos := Vector2(float(vg["center_px"][0]), float(vg["center_px"][1]))
		if _near(vpos, float(vg.get("radius", 34.0))):
			if GameState.qstate < 1:
				trigger_scenes.emit(["gate_locked"], "")
			else:
				var gate_scene := str(DataStore.get_class_data(GameState.hero_class).get("gate_scene", "gate_mage"))
				trigger_scenes.emit([gate_scene], "open_vine_gate")
			return true

	# 5. Tile in front of the player (doors + look reactions)
	var bx := feet_tile_x()
	var by := feet_tile_y()
	match GameState.face:
		0: by += 1
		1: by -= 1
		2: bx -= 1
		3: bx += 1
	var ch := _tile_char(bx, by)
	if GameState.face == 1 and ch != "D" and ch != "W" and ch != "Y":
		var ch2 := _tile_char(bx, by - 1)
		if ch2 == "D" or ch2 == "W" or ch2 == "Y":
			ch = ch2
			by -= 1
	if GameState.map_id=="hollow_b2" and ch in ["G","J"]:
		if ch=="G": trigger_scenes.emit(["look_roots"],"")
		else: trigger_scenes.emit(["rootgate_open" if GameState.flags.has("ROOTKEY") else "rootgate_locked"],"past_flag:ROOTGATE" if GameState.flags.has("ROOTKEY") else "")
		return true
	if GameState.map_id=="deep_hollow" and ch in ["E","G"]:
		if ch=="E": trigger_scenes.emit(["look_seal"],"")
		else: trigger_scenes.emit(["cdoor_open" if GameState.flags.has("CONTRACT") else "cdoor_locked"],"past_flag:CDOOR" if GameState.flags.has("CONTRACT") else "")
		return true
	if GameState.map_id=="past_temple" and ch=="Y":
		trigger_scenes.emit(["altar_lit" if GameState.flags.has("WRAITH") else "altar_dim"],"")
		return true
	if map_data.get("era","")=="future":
		if ch=="Y" and GameState.map_id=="locked_shrine":
			trigger_scenes.emit(["altar_future_warm" if GameState.flags.has("EXEC") else "altar_future"],"")
			return true
		if ch in ["G","J"]:
			if GameState.map_id=="snowstorm_tower":
				trigger_scenes.emit(["tower_gate_swipe" if GameState.flags.has("HRSHADE") else "tower_gate_locked"],"future_flag:GATE1" if GameState.flags.has("HRSHADE") else "")
			else:
				trigger_scenes.emit(["look_paywall" if GameState.map_id=="buried_ruins" else ("look_server_door" if GameState.map_id=="tower_3f" else "look_laser")],"")
			return true
		var look := ""
		if ch=="d": look="look_desk"
		elif ch=="S": look="look_cabinet" if GameState.map_id=="ice_cave" else "look_server"
		elif ch=="C" and GameState.map_id=="boardroom": look="look_table"
		elif ch=="L" and GameState.map_id in ["snowstorm_tower","tower_2f","tower_3f","boardroom"]: look="look_towerwall"
		if not look.is_empty():
			trigger_scenes.emit([look],"")
			return true
	if GameState.map_id == "mine_e" and ch == "W":
		if GameState.flags.has("EMBER"):
			trigger_scenes.emit(["icewall_melt"], "melt_icewall")
		else:
			trigger_scenes.emit(["look_icewall"], "")
		return true
	if str(map_data.get("dungeon_family", GameState.map_id)) == "shrine_f" and ch == "Y":
		if GameState.flags.has("WARDEN") and not GameState.flags.has("EMBER"):
			AudioManager.play_sfx("chest")
			trigger_scenes.emit(["altar_ember"], "got_ember")
		else:
			trigger_scenes.emit(["look_altar"], "")
		return true
	for door in map_data.get("doors", []):
		var dt: Array = door.get("tile", [-1, -1])
		if int(dt[0]) == bx and int(dt[1]) == by:
			if str(door.get("action", "")) == "rest_house":
				load_map("tea_house", Vector2(116, 127))
				GameState.save_game()
				return true
			trigger_scenes.emit([str(door.get("scene", "look_door"))], "")
			return true

	# Look reactions (trees, water, house walls): ONLY fire when hero is actually facing
	# and right up against (<= 3px, movement blocked by) an in-bounds solid tile — never in open grass!
	var probe_x := GameState.px + 8.0
	var probe_y := GameState.py + 13.0
	var step_dx := 0.0
	var step_dy := 0.0
	match GameState.face:
		0: probe_y = GameState.py + 18.0; step_dy = 3.0
		1: probe_y = GameState.py + 7.0; step_dy = -3.0
		2: probe_x = GameState.px + 1.0; step_dx = -3.0
		3: probe_x = GameState.px + 14.0; step_dx = 3.0
	var ptx := int(floorf(probe_x / 8.0))
	var pty := int(floorf(probe_y / 8.0))
	if ptx >= 0 and pty >= 0 and ptx < map_w and pty < map_h:
		var probe_ch := _tile_char(ptx, pty)
		var look_sid := DataStore.look_scene_for(probe_ch)
		if not look_sid.is_empty() and DataStore.is_tile_solid(probe_ch) and not can_stand(GameState.px + step_dx, GameState.py + step_dy):
			trigger_scenes.emit([look_sid], "")
			return true
	return false


func _open_chest(chest: Dictionary) -> void:
	var cid := int(chest.get("id", 0))
	GameState.chests_open[cid] = true
	AudioManager.play_sfx("chest")
	var kind := str(chest.get("kind", "item"))
	var lines: Array = ["You found:"]
	if kind == "item":
		var iid := int(chest.get("item_id", 1))
		var amt := int(chest.get("amount", 1))
		GameState.give_item(iid, amt)
		var nm := str(DataStore.get_item(iid).get("name", "Item"))
		lines.append("%s x%d" % [nm, amt] if amt > 1 else nm)
	elif kind == "gear":
		var gid := int(chest.get("gear_id", 7))
		GameState.give_gear(gid)
		var g := DataStore.get_gear(gid)
		lines.append(str(g.get("name", "Gear")))
		lines.append(str(g.get("desc", "")))
	elif kind == "gold":
		var amount := int(chest.get("gold", chest.get("amount", 0)))
		GameState.gold = mini(9999, GameState.gold + amount)
		lines.append("%d gold." % amount)
	elif kind == "flag":
		var fkey := str(chest.get("flag", ""))
		if not fkey.is_empty():
			GameState.flags[fkey] = true
		lines.append(str(chest.get("label", "Key Item")))
	GameState.save_game()
	trigger_dynamic.emit("", lines, "")


func _cave_foe_cleared(foe: Dictionary) -> bool:
	return GameState.foes_dead.has(int(foe.get("slot",0))) or (foe.has("guard_flag") and (GameState.flags.has(str(foe.guard_flag)) or GameState.flags.has(str(foe.get("guard_clear_boss","KINGBAT")))))


func _foe_patrol_pos(foe: Dictionary) -> Vector2:
	if bool(foe.get("stationary",false)):
		return _entity_px(foe)
	var t: Array = foe.get("tile", [0, 0])
	var slot := int(foe.get("slot", 0))
	var phase := fmod(anim_t * 15.0 + float(slot * 7), 32.0)
	var w := phase if phase < 16.0 else (31.0 - phase)
	return Vector2(float(t[0]) * 8.0 - 12.0 + w, float(t[1]) * 8.0 - 9.0)


func _wing_tile_idx(tx: int, ty: int) -> int:
	# Intentional 16:9 scenic extension outside the 32x28 playable map using verified SNES tiles:
	# continues east/west dirt roads smoothly and blends organic forest glades + 2x2 trees into the wings.
	if GameState.map_id == "town_a":
		if tx >= map_w and ty == 13:
			return 96 if (tx % 2 == 0) else 97
		if tx >= map_w and (ty == 12 or ty == 14):
			return 48 if ((tx + ty) % 2 == 0) else 49
		# Top/bottom outer frame trees
		if ty <= 0 or ty >= map_h - 1:
			return 0 if (posmod(tx, 2) == 0) else 1
		# Organic woodland border blending into sunlit wildflower clearings
		var bx := int(floorf(float(tx) / 2.0))
		var by := int(floorf(float(ty) / 2.0))
		var dist_out := (-tx) if tx < 0 else (tx - map_w + 1)
		var h := posmod(bx * 73 + by * 41, 17)
		var near_road := (tx >= map_w and absi(ty - 13) <= 2)
		if (not near_road) and (dist_out >= 5 or (dist_out <= 2 and h < 10) or h < 6):
			var lx := posmod(tx, 2)
			var ly := posmod(ty, 2)
			if ly == 0:
				return 122 if lx == 0 else 123
			return 131 if lx == 0 else 132
		var fh := posmod(tx * 29 + ty * 53, 19)
		if fh < 3:
			var fl_t: Array[int] = [89, 103, 104, 109]
			return fl_t[posmod(tx + ty, fl_t.size())]
		var grass_t: Array[int] = [48, 49, 52, 90]
		return grass_t[posmod(tx * 5 + ty * 7, grass_t.size())]
	else:
		# forest_b: continue the 2-row dirt road cleanly out both west and east 16:9 wings
		if (tx < 0 or tx >= map_w) and ty == 10:
			return 118 if (posmod(tx, 2) == 0) else 119
		if (tx < 0 or tx >= map_w) and ty == 11:
			return 124 if (posmod(tx, 2) == 0) else 125
		if (tx < 0 or tx >= map_w) and (ty == 9 or ty == 12):
			return 48 if (posmod(tx, 2) == 0) else 49
		# Organic 2x2 forest canopy trees ([[0, 1], [22, 23]]) mixed with emerald clearings
		var bx := int(floorf(float(tx) / 2.0))
		var by := int(floorf(float(ty) / 2.0))
		var dist_out := (-tx) if tx < 0 else (tx - map_w + 1)
		var h := posmod(bx * 67 + by * 37, 13)
		var near_road := absi(ty - 10) <= 2
		if (not near_road) and (ty <= 1 or ty >= map_h - 4 or dist_out >= 4 or (dist_out <= 2 and h < 9) or h < 7):
			var lx := posmod(tx, 2)
			var ly := posmod(ty, 2)
			if ly == 0:
				return 0 if lx == 0 else 1
			return 22 if lx == 0 else 23
		var fh := posmod(tx * 31 + ty * 47, 17)
		if fh < 2:
			var fl_f: Array[int] = [66, 72, 75]
			return fl_f[posmod(tx + ty, fl_f.size())]
		var grass_f: Array[int] = [43, 48, 49, 65]
		return grass_f[posmod(tx * 3 + ty * 11, grass_f.size())]


func _draw() -> void:
	last_portal_screen_pos = Vector2.ZERO
	if rows.is_empty():
		return
	if _use_v2_world():
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if map_data.has("mine_floor"):
			preload("res://scripts/mine_expansion.gd").draw(self)
		elif GameState.map_id in ["ow_present", "ow_future", "ow_past"]:
			_draw_overworld_v2()
		elif GameState.map_id in ["hollow_b2", "hollow_b3", "past_cave", "deep_hollow", "past_shrine", "past_temple", "past_cove", "old_forest", "village_a", "frozen_town", "warming_hut", "frozen_forest", "buried_ruins", "ice_cave", "snowstorm_tower", "tower_2f", "tower_3f", "boardroom", "locked_shrine", "frozen_coast"]:
			_draw_era_local_v2()
		elif GameState.map_id == "tea_house":
			_draw_tea_house_v2()
		elif GameState.map_id == "forest_b":
			_draw_forest_b_v2()
		elif GameState.map_id == "ruins_c":
			_draw_ruins_c_v2()
		elif GameState.map_id == "coast_g":
			_draw_coast_g_v2()
		elif map_data.has("shrine_floor"):
			load("res://scripts/shrine_expansion_draw.gd").draw_world(self)
		elif GameState.map_id == "shrine_f":
			_draw_shrine_f_v2()
		elif GameState.map_id == "portal_hub":
			_draw_portal_hub_v2()
		elif GameState.map_id in ["cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths"]:
			_draw_dungeon_v2()
		else:
			_draw_town_a_v2()
		return
	# Classic SNES mode renders at exact 2x integer pixel scale on the 768x432 base viewport
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
	_draw_classic()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _is_v2_path_tile(tx: int, ty: int) -> bool:
	# East exit road extends smoothly through the 16:9 east forest wing
	if tx >= map_w and ty == 13:
		return true
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return false
	var ch := str(rows[ty]).substr(tx, 1)
	return ch == "=" or ch == "D"


func _draw_town_a_v2() -> void:
	const S := 2.0 # 1 logical SNES px -> 2 viewport px (768x432)
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()
	var town_m := AssetStore.get_v2_town_manifest()

	# 1. Six interchangeable 32x32 grass variants from Besty's MANIFEST.json grass_cells (zero tiling seam!)
	var grass_cells: Array = town_m.get("grass_cells", [])
	if not grass_cells.is_empty():
		for gc in grass_cells:
			var cell: Array = gc["cell"]
			var vidx := int(gc.get("variant", 0))
			var gtex := AssetStore.get_v2_grass_variant(vidx)
			if gtex != null:
				draw_texture_rect(gtex, Rect2(float(cell[0]) * 32.0, float(cell[1]) * 32.0 + oy, 32.0, 32.0), false)
		# Extra bottom row so vertical camera scroll (up to 16px) never exposes blank edge
		for gx in range(24):
			var gtex := AssetStore.get_v2_grass_variant(posmod(gx * 5 + 3, 6))
			if gtex != null:
				draw_texture_rect(gtex, Rect2(float(gx) * 32.0, 14.0 * 32.0 + oy, 32.0, 32.0), false)
	else:
		var grass_tex := AssetStore.get_v2_tex("terrain/grass.png")
		for gy in range(-1, 15):
			for gx in range(-1, 26):
				if grass_tex != null:
					draw_texture_rect(grass_tex, Rect2(float(gx * 32), float(gy * 32) + oy, 32.0, 32.0), false)

	_draw_prologue_paths(Vector2(ox, oy))
	_draw_prologue_exits(Vector2(ox, oy))

	# 3. Besty's explicit meadow-accent & non-bush ground decorations (red/orange/white flowers, grass tufts, rocks)
	var placements: Array = town_m.get("placements", [])
	for pl in placements:
		var kind := str(pl.get("kind", ""))
		if kind != "meadow-accent" and kind != "decoration":
			continue
		var fpath := str(pl.get("file", ""))
		if "bush-" in fpath:
			continue # interior bushes placed at exact gameplay TT collision footprints below
		var ptex := AssetStore.get_v2_tex(fpath)
		if ptex == null:
			continue
		if bool(pl.get("flip_h", false)):
			ptex = AssetStore.get_flipped(ptex)
		var meta := AssetStore.get_v2_asset_meta(fpath)
		var fsz: Array = meta.get("frame_size", [ptex.get_width(), ptex.get_height()])
		var anc: Array = meta.get("anchor", [int(fsz[0]) / 2, int(fsz[1])])
		var pos: Array = pl["position"]
		# Skip decorative rock that would sit right on top of the clear bottom-left stone X waystone pad
		if "rocks" in fpath and float(pos[0]) < 240.0 and float(pos[1]) > 330.0:
			continue
		var draw_p := Vector2(float(pos[0]) - float(anc[0]), float(pos[1]) - float(anc[1]) + oy)
		draw_texture_rect(ptex, Rect2(draw_p, Vector2(float(fsz[0]), float(fsz[1]))), false)

	# 4. Animated stone-rimmed pond at EXACT 1:1 64x64 manifest size + floating lily pads + water sparkles!
	var pond_rect := Rect2(3.0 * 16.0 + ox, 17.0 * 16.0 + oy - 8.0, 64.0, 64.0)
	var pond_f := int(anim_t * 4.0) % 4
	var pond_tex := AssetStore.get_v2_pond_frame(pond_f)
	if pond_tex != null:
		draw_texture_rect(pond_tex, pond_rect, false)
	var lilies_tex := AssetStore.get_v2_pond_lilies_tex()
	if lilies_tex != null:
		var lbob := 1.0 if (pond_f == 1 or pond_f == 2) else 0.0
		draw_texture_rect(lilies_tex, Rect2(pond_rect.position + Vector2(0.0, lbob), pond_rect.size), false)
	if high_fx:
		# Crisp twinkling sunlit water sparkles dancing across the pond surface
		var sp_pts: Array[Vector2] = [
			Vector2(0.24, 0.28), Vector2(0.68, 0.30), Vector2(0.42, 0.56),
			Vector2(0.74, 0.68), Vector2(0.28, 0.72), Vector2(0.55, 0.24),
		]
		for si in range(sp_pts.size()):
			var phase := 0.5 + 0.5 * sin(anim_t * 3.4 + float(si) * 1.15)
			if phase > 0.45:
				var sa := clampf((phase - 0.45) / 0.55, 0.0, 1.0)
				var sx := pond_rect.position.x + pond_rect.size.x * sp_pts[si].x
				var sy := pond_rect.position.y + pond_rect.size.y * sp_pts[si].y
				draw_rect(Rect2(sx - 3.0, sy, 7.0, 1.0), Color(0.84, 0.96, 1.0, sa * 0.75))
				draw_rect(Rect2(sx, sy - 3.0, 1.0, 7.0), Color(0.84, 0.96, 1.0, sa * 0.75))
				draw_rect(Rect2(sx - 1.0, sy - 1.0, 3.0, 3.0), Color(1.0, 1.0, 1.0, sa * 0.98))

	# 6. Pads: Besty's ornate portal-pad.png (64x64) & in-world carved stone 'X' waystone pad (48x48)
	var portal_center := Vector2.ZERO
	var east_sign_pos := Vector2.ZERO
	for pad in map_data.get("pads", []):
		var pid := str(pad.get("id", ""))
		if not str(pad.get("when", "")).is_empty() and pid != "town_overworld_pad":
			continue # arrival/finale are invisible story triggers, not travel pads
		var pr := _pad_rect_px(pad)
		var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
		if pid == "tea_house_door":
			continue # Door art is on the house; no duplicate overworld stone.
		if pid == "town_east_road":
			# Plant in-world east trailhead signpost on the grassy verge just north of the east road
			east_sign_pos = Vector2(29.0 * 16.0 + ox, 12.6 * 16.0 + oy)
		elif "portal" in pid:
			portal_center = center
			var pptex := AssetStore.get_v2_tex("objects/portal-pad.png")
			if high_fx:
				var pulse := 0.88 + 0.12 * sin(anim_t * 3.4)
				var glow := AssetStore.get_radial_glow_texture(Color(0.54, 0.20, 0.96, 0.58 * pulse), "portal_outer_v2")
				draw_texture_rect(glow, Rect2(center - Vector2(54, 54), Vector2(108, 108)), false)
			if pptex != null:
				draw_texture_rect(pptex, Rect2(center - Vector2(32, 32), Vector2(64, 64)), false)
		else:
			var xtex := AssetStore.get_v2_stone_x_pad_tex()
			draw_texture_rect(xtex, Rect2(center - Vector2(24, 24), Vector2(48, 48)), false)
	last_portal_screen_pos = portal_center

	# 7. Depth-sorted world objects at EXACT 1:1 art-v2 manifest sizes (ZERO overlap with houses!)
	var drawables: Array = []

	# Two red-roofed cottages at EXACT 1:1 manifest size anchored at y=116 so full roofs stay uncut at top!
	var h1_tex := AssetStore.get_v2_tex("objects/house-1.png")
	if h1_tex != null:
		var anchor1 := Vector2(5.5 * 16.0 + ox, 116.0 + oy)
		drawables.append({"y": 102.0 + oy, "pos": anchor1 - Vector2(72.0, 124.0), "size": Vector2(144.0, 128.0), "tex": h1_tex, "shadow": Rect2(anchor1.x - 48.0, anchor1.y - 16.0, 160.0, 40.0)})
	var h2_tex := AssetStore.get_v2_tex("objects/house-2.png")
	if h2_tex != null:
		var anchor2 := Vector2(22.5 * 16.0 + ox, 116.0 + oy)
		drawables.append({"y": 102.0 + oy, "pos": anchor2 - Vector2(88.0, 124.0), "size": Vector2(176.0, 128.0), "tex": h2_tex, "shadow": Rect2(anchor2.x - 64.0, anchor2.y - 16.0, 192.0, 40.0)})

	# In-world wooden east trailhead signpost pointing along the east road to Mossback Woods
	if east_sign_pos != Vector2.ZERO:
		var etex := AssetStore.get_v2_east_signpost_tex()
		drawables.append({"y": east_sign_pos.y, "pos": east_sign_pos - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": etex, "shadow": Rect2(east_sign_pos.x - 4.0, east_sign_pos.y - 4.0, 36.0, 15.0)})

	# Interior flowering / berry bush clusters at EXACT 1:1 48x40 manifest size on Turtle Town TT spots
	var b_fl := AssetStore.get_v2_tex("objects/bush-flowers.png")
	var b_br := AssetStore.get_v2_tex("objects/bush-berries.png")
	var bush_spots := [
		{"tile": Vector2(5.5, 12.6), "tex": b_fl},
		{"tile": Vector2(25.5, 17.6), "tex": b_fl},
		{"tile": Vector2(24.5, 23.8), "tex": b_br},
	]
	for bs in bush_spots:
		var bt: Texture2D = bs["tex"]
		if bt != null:
			var bp := Vector2(bs["tile"].x * 16.0 + ox, bs["tile"].y * 16.0 + oy)
			drawables.append({"y": bp.y, "pos": bp - Vector2(24.0, 36.0), "size": Vector2(48.0, 40.0), "tex": bt, "shadow": Rect2(bp.x - 12.0, bp.y - 6.0, 58.0, 20.0)})

	# Lush rounded forest ring at EXACT 1:1 manifest size from MANIFEST.json["town_a"]["placements"]
	var has_manifest_forest := false
	for pl in placements:
		if str(pl.get("kind", "")) != "forest":
			continue
		has_manifest_forest = true
		var fpath := str(pl.get("file", ""))
		var tt := AssetStore.get_v2_tex(fpath)
		if tt == null:
			continue
		if bool(pl.get("flip_h", false)):
			tt = AssetStore.get_flipped(tt)
		var meta := AssetStore.get_v2_asset_meta(fpath)
		var fsz: Array = meta.get("frame_size", [tt.get_width(), tt.get_height()])
		var anc: Array = meta.get("anchor", [int(fsz[0]) / 2, int(fsz[1]) - 4])
		var pos: Array = pl["position"]
		var tw := float(fsz[0])
		var th := float(fsz[1])
		var ax := float(anc[0])
		var ay := float(anc[1])
		var foot := Vector2(float(pos[0]), float(pos[1]) + oy)
		# Preserve east exit road opening (y around 195..265 on right side)
		if foot.x > 610.0 and foot.y > 195.0 and foot.y < 265.0:
			continue
		drawables.append({
			"y": foot.y,
			"pos": foot - Vector2(ax, ay),
			"size": Vector2(tw, th),
			"tex": tt,
			"shadow": Rect2(foot.x - 16.0, foot.y - 10.0, tw * 0.85, 28.0)
		})
	# Thicker, lush multi-layered forest ring framing Turtle Town toward mockup-2-pixel-modern.png (exact 1:1!)
	var t_oak_m := AssetStore.get_v2_tex("objects/tree-oak.png")
	var t_tall_m := AssetStore.get_v2_tex("objects/tree-tall.png")
	var t_gold_m := AssetStore.get_v2_tex("objects/tree-golden.png")
	if t_oak_m != null and t_gold_m != null and t_tall_m != null:
		var extra_ring: Array = [
			# Sunlit upper-left golden canopy cascade (catching diagonal golden-hour rays!)
			{"x": 44.0,  "y": 54.0,  "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			{"x": 92.0,  "y": 40.0,  "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			{"x": 68.0,  "y": 116.0, "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			{"x": 54.0,  "y": 184.0, "t": t_oak_m,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 62.0,  "y": 258.0, "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			{"x": 52.0,  "y": 334.0, "t": t_oak_m,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 66.0,  "y": 398.0, "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			# Thick rear canopy tucked behind both cottages (lush leafy crowns framing the top edge like mockup-2!)
			{"x": 248.0, "y": 24.0,  "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			{"x": 296.0, "y": 32.0,  "t": t_oak_m,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 356.0, "y": 30.0,  "t": t_tall_m, "sz": Vector2(96, 128), "anc": Vector2(48, 124)},
			{"x": 414.0, "y": 26.0,  "t": t_oak_m,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 584.0, "y": 28.0,  "t": t_oak_m,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 632.0, "y": 36.0,  "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			{"x": 684.0, "y": 46.0,  "t": t_tall_m, "sz": Vector2(96, 128), "anc": Vector2(48, 124)},
			# Thick right forest wing (leaving east exit road y=195..265 cleanly open!)
			{"x": 706.0, "y": 122.0, "t": t_oak_m,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 718.0, "y": 176.0, "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
			{"x": 714.0, "y": 304.0, "t": t_oak_m,  "sz": Vector2(96, 112), "anc": Vector2(48, 108)},
			{"x": 702.0, "y": 374.0, "t": t_tall_m, "sz": Vector2(96, 128), "anc": Vector2(48, 124)},
			{"x": 674.0, "y": 418.0, "t": t_gold_m, "sz": Vector2(80, 96),  "anc": Vector2(40, 92)},
		]
		for et in extra_ring:
			var ef := Vector2(float(et["x"]), float(et["y"]) + oy)
			var esz: Vector2 = et["sz"]
			var eanc: Vector2 = et["anc"]
			drawables.append({
				"y": ef.y,
				"pos": ef - eanc,
				"size": esz,
				"tex": et["t"],
				"shadow": Rect2(ef.x - 14.0, ef.y - 10.0, esz.x * 0.90, 30.0)
			})
	if not has_manifest_forest:
		var t_oak := AssetStore.get_v2_tex("objects/tree-oak.png")
		if t_oak != null:
			for tx in range(-8, map_w + 10, 3):
				var tp := Vector2(float(tx) * 16.0 + ox, 0.9 * 16.0 + oy)
				drawables.append({"y": tp.y, "pos": tp - Vector2(48.0, 108.0), "size": Vector2(96.0, 112.0), "tex": t_oak})

	# Signpost at EXACT 1:1 40x48 manifest size
	var sign_v2 := AssetStore.get_v2_tex("objects/signpost.png")
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) * S + Vector2(ox, oy)
		var foot := sp + Vector2(16.0, 28.0)
		var stex := sign_v2 if sign_v2 != null else AssetStore.get_prop_sprite("sign", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": stex, "shadow": Rect2(foot.x - 6.0, foot.y - 5.0, 32.0, 14.0)})

	# Chests at EXACT 1:1 40x48 manifest size
	var ch_open := AssetStore.get_v2_tex("objects/chest-open.png")
	var ch_closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	for chest in map_data.get("chests", []):
		var cid := int(chest.get("id", 0))
		var cp := _entity_px(chest) * S + Vector2(ox, oy)
		var foot := cp + Vector2(16.0, 28.0)
		var ctex: Texture2D = (ch_open if GameState.chests_open.has(cid) else ch_closed)
		if ctex == null:
			ctex = AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(cid) else "chest_closed", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": ctex, "shadow": Rect2(foot.x - 8.0, foot.y - 5.0, 38.0, 15.0)})

	# Sparkle hint (qstate == 0)
	var spk_tex := AssetStore.get_prop_sprite("sparkle", int(anim_t * 4.0) % 2)
	for spk in map_data.get("sparkles", []):
		if str(spk.get("show_when", "")) == "qstate==0" and GameState.qstate != 0:
			continue
		var pos := Vector2(float(spk["px"][0]), float(spk["px"][1])) * S + Vector2(ox, oy)
		drawables.append({"y": pos.y + 16.0, "pos": pos, "size": Vector2(32.0, 32.0), "tex": spk_tex})

	# NPCs at EXACT 1:1 48x64 manifest size (anchor [24, 60] — hide standing Waterys once she joins the party!)
	for npc in map_data.get("npcs", []):
		if str(npc.get("interaction", "")) == "waterys" and GameState.waterys_joined:
			continue
		var np := _entity_px(npc) * S + Vector2(ox, oy)
		var foot := np + Vector2(16.0, 30.0)
		var role := str(npc.get("sprite", "waterys"))
		var ntex := AssetStore.get_v2_char_frame(role, 0, 0, false)
		var nsz := Vector2(48.0, 64.0)
		var anc := Vector2(24.0, 60.0)
		if ntex == null:
			ntex = AssetStore.get_character_frame(role, 0, 0)["tex"]
			nsz = Vector2(32.0, 64.0)
			anc = Vector2(16.0, 60.0)
		drawables.append({"y": foot.y, "pos": foot - anc, "size": nsz, "tex": ntex, "shadow": Rect2(foot.x - 10.0, foot.y - 6.0, 42.0, 16.0)})

	# Party followers (Waterys -> Gamersnacks -> Coldmountain snake) + Hero
	_append_party_v2(drawables, ox, oy, false)

	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)


func _append_party_v2(drawables: Array, ox: float, oy: float, hide_dog: bool) -> void:
	## Exact SNES party snake (main.c:1574-1579): Hero -> Waterys -> Gamersnacks -> Coldmountain!
	if in_battle:
		return
	const S := 2.0
	var walk_step := int(anim_t * 7.0) % 4
	var slot_k := 1
	if GameState.waterys_joined:
		var widx := mini(GameState.trail.size() - 1, 6 * slot_k)
		var wpos := (GameState.trail[widx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)) * S + Vector2(ox, oy)
		var wfoot := wpos + Vector2(16.0, 30.0)
		var wtex := AssetStore.get_v2_char_frame("waterys", GameState.face, walk_step, moving)
		var wsz := Vector2(48.0, 64.0)
		var wanc := Vector2(24.0, 60.0)
		if wtex == null:
			wtex = AssetStore.get_character_frame("waterys", GameState.face, int(anim_t * 7.0) % 2 if moving else 0)["tex"]
			wsz = Vector2(32.0, 64.0)
			wanc = Vector2(16.0, 60.0)
		drawables.append({"y": wfoot.y - 0.6, "pos": wfoot - wanc, "size": wsz, "tex": wtex, "shadow": Rect2(wfoot.x - 10.0, wfoot.y - 6.0, 42.0, 16.0)})
		slot_k += 1
	if GameState.gamersnacks_joined:
		var gidx := mini(GameState.trail.size() - 1, 6 * slot_k)
		var gpos := (GameState.trail[gidx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)) * S + Vector2(ox, oy)
		var gfoot := gpos + Vector2(16.0, 30.0)
		var gtex := AssetStore.get_v2_char_frame("gamer", GameState.face, walk_step, moving)
		var gsz := Vector2(48.0, 64.0)
		var ganc := Vector2(24.0, 60.0)
		if gtex == null:
			gtex = AssetStore.get_character_frame("gamer", GameState.face, int(anim_t * 7.0) % 2 if moving else 0)["tex"]
			gsz = Vector2(32.0, 64.0)
			ganc = Vector2(16.0, 60.0)
		drawables.append({"y": gfoot.y - 0.55, "pos": gfoot - ganc, "size": gsz, "tex": gtex, "shadow": Rect2(gfoot.x - 10.0, gfoot.y - 6.0, 42.0, 16.0)})
		slot_k += 1
	if GameState.dog_shown() and not hide_dog:
		var idx := mini(GameState.trail.size() - 1, 6 * slot_k + 2)
		var dpos := (GameState.trail[idx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)) * S + Vector2(ox, oy)
		var dfoot := dpos + Vector2(16.0, 28.0)
		var dtex := AssetStore.get_v2_dog_frame(GameState.face, walk_step, moving)
		var dsz := Vector2(dtex.get_width(), dtex.get_height()) if dtex != null else Vector2(32.0, 32.0)
		var ddraw_pos := dfoot - Vector2(dsz.x * 0.5, dsz.y - 4.0)
		if dtex == null:
			var dframe := (int(anim_t * 7.0) % 2) if moving else 0
			dtex = AssetStore.get_prop_sprite("dog", dframe)
			if GameState.face == 2:
				dtex = AssetStore.get_flipped(dtex)
			ddraw_pos = dpos
		drawables.append({"y": dfoot.y - 0.5, "pos": ddraw_pos, "size": dsz, "tex": dtex, "shadow": Rect2(dfoot.x - 8.0, dfoot.y - 4.0, 32.0, 12.0)})
	var hpos := Vector2(GameState.px, GameState.py) * S + Vector2(ox, oy)
	var hfoot := hpos + Vector2(16.0, 30.0)
	var role := str(DataStore.get_class_data(GameState.hero_class).get("key", "mage"))
	var htex := AssetStore.get_v2_char_frame(role, GameState.face, walk_step, moving)
	var hsz := Vector2(48.0, 64.0)
	var hanc := Vector2(24.0, 60.0)
	if htex == null:
		htex = AssetStore.get_character_frame(role, GameState.face, int(anim_t * 7.0) % 2 if moving else 0)["tex"]
		hsz = Vector2(32.0, 64.0)
		hanc = Vector2(16.0, 60.0)
	drawables.append({"y": hfoot.y, "pos": hfoot - hanc, "size": hsz, "tex": htex, "shadow": Rect2(hfoot.x - 10.0, hfoot.y - 6.0, 42.0, 16.0)})


func _is_forest_v2_path_tile(tx: int, ty: int) -> bool:
	if (tx < 0 or tx >= map_w) and (ty == 10 or ty == 11):
		return true
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return false
	return str(rows[ty]).substr(tx, 1) == "="


func _draw_forest_b_v2() -> void:
	const S := 2.0 # 1 logical SNES px -> 2 viewport px (768x432)
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()
	var sparkle_f := int(anim_t * 4.0) % 2

	# 1. Six seamless shaded 32x32 Mossback Woods grass variants (Besty's forest/grove-floor.png)
	for gy in range(-1, 15):
		for gx in range(0, 24):
			var vidx := posmod(gx * 5 + gy * 11 + (gx ^ gy), 6)
			var gtex := AssetStore.get_v2_grove_floor_variant(vidx)
			if gtex != null:
				draw_texture_rect(gtex, Rect2(float(gx * 32), float(gy * 32) + oy, 32.0, 32.0), false)

	_draw_prologue_paths(Vector2(ox, oy))
	_draw_prologue_exits(Vector2(ox, oy))

	# 3. Cozy forest floor wildflowers, tufts, and mossy rocks (exact 1:1 manifest sizes, visual only)
	var fl_w := AssetStore.get_v2_tex("objects/flowers-white.png")
	var fl_ws := AssetStore.get_v2_tex("objects/flowers-white-small.png")
	var fl_r := AssetStore.get_v2_tex("objects/flowers-red-small.png")
	var fl_o := AssetStore.get_v2_tex("objects/flowers-orange-small.png")
	var tuft_s := AssetStore.get_v2_tex("objects/grass-tuft-small.png")
	var rock_tex := AssetStore.get_v2_tex("objects/rocks.png")
	for ty in range(2, map_h - 3):
		for tx in range(2, map_w - 2):
			var ch := str(rows[ty]).substr(tx, 1)
			if ch == ",":
				var ftex: Texture2D = fl_w if ((tx + ty) % 3 == 0) else (fl_o if ((tx + ty) % 3 == 1) else fl_r)
				if ftex != null:
					draw_texture_rect(ftex, Rect2(float(tx) * 16.0 + ox, float(ty) * 16.0 + oy - 4.0, float(ftex.get_width()), float(ftex.get_height())), false)
			elif ch == ".":
				var h := posmod(tx * 43 + ty * 79, 29)
				if h == 0 and tuft_s != null:
					draw_texture_rect(tuft_s, Rect2(float(tx) * 16.0 + ox + 2.0, float(ty) * 16.0 + oy, 12.0, 12.0), false)
				elif h == 1 and fl_ws != null:
					draw_texture_rect(fl_ws, Rect2(float(tx) * 16.0 + ox + 2.0, float(ty) * 16.0 + oy, 12.0, 14.0), false)
	if rock_tex != null:
		for rpos in [Vector2(7.0, 13.5), Vector2(19.5, 6.2), Vector2(26.5, 13.8)]:
			draw_texture_rect(rock_tex, Rect2(rpos.x * 16.0 + ox, rpos.y * 16.0 + oy, 40.0, 32.0), false)

	# 4. In-world exits & X waystone pad: open sunlit road gaps + wooden trailhead signposts (no stamped road arrow tiles!)
	var west_sign_pos := Vector2.ZERO
	var east_sign_pos := Vector2.ZERO
	for pad in map_data.get("pads", []):
		if not str(pad.get("when", "")).is_empty():
			continue
		var pid := str(pad.get("id", ""))
		var pr := _pad_rect_px(pad)
		var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
		if pid == "forest_west_road":
			# Plant west trailhead signpost on the grassy south verge so it stays 100% clear of the X pad above!
			west_sign_pos = Vector2(1.8 * 16.0 + ox, 13.4 * 16.0 + oy)
		elif pid == "forest_east_road":
			east_sign_pos = Vector2(30.0 * 16.0 + ox, 9.6 * 16.0 + oy)
		else:
			# Overworld X waystone pad at [1, 5, 3, 3] — Besty's 48x48 mossy stone X pad!
			var xtex := AssetStore.get_v2_stone_x_pad_tex()
			draw_texture_rect(xtex, Rect2(center - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false)

	# 5. Depth-sorted world objects at EXACT 1:1 sizes
	var drawables: Array = []

	# In-world wooden west & east trailhead signposts beside the open road exits (matching Turtle Town's signpost!)
	if west_sign_pos != Vector2.ZERO:
		var wtex := AssetStore.get_v2_west_signpost_tex()
		drawables.append({"y": west_sign_pos.y, "pos": west_sign_pos - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": wtex, "shadow": Rect2(west_sign_pos.x - 6.0, west_sign_pos.y - 5.0, 32.0, 14.0)})
	if east_sign_pos != Vector2.ZERO:
		var etex := AssetStore.get_v2_east_signpost_tex()
		drawables.append({"y": east_sign_pos.y, "pos": east_sign_pos - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": etex, "shadow": Rect2(east_sign_pos.x - 6.0, east_sign_pos.y - 5.0, 32.0, 14.0)})

	# Lush outer Mossback Woods canopy & 16:9 forest wings (exact 1:1 tree-oak / tree-tall / tree-golden!)
	var t_oak := AssetStore.get_v2_tex("objects/tree-oak.png")
	var t_tall := AssetStore.get_v2_tex("objects/tree-tall.png")
	var t_gold := AssetStore.get_v2_tex("objects/tree-golden.png")
	var grove_trees: Array = [
		{"tex": t_oak,  "sz": Vector2(96.0, 112.0), "anc": Vector2(48.0, 108.0)},
		{"tex": t_tall, "sz": Vector2(96.0, 128.0), "anc": Vector2(48.0, 124.0)},
		{"tex": t_gold, "sz": Vector2(80.0, 96.0),  "anc": Vector2(40.0, 92.0)},
	]
	# Top & bottom outer forest borders across full 768px width
	for tx in range(-7, map_w + 9, 4):
		var t_top: Dictionary = grove_trees[posmod(tx * 5 + 1, 3)]
		if t_top["tex"] != null:
			var fp := Vector2(float(tx) * 16.0 + ox + float(posmod(tx * 13, 9) - 4), 2.1 * 16.0 + oy + float(posmod(tx * 7, 7) - 3))
			drawables.append({"y": fp.y, "pos": fp - t_top["anc"], "size": t_top["sz"], "tex": t_top["tex"], "shadow": Rect2(fp.x - 16.0, fp.y - 10.0, t_top["sz"].x * 0.85, 26.0)})
		var t_bot: Dictionary = grove_trees[posmod(tx * 7 + 2, 2)] # deeper oak/tall on south edge
		if t_bot["tex"] != null:
			var by_tile := 26.8 if (tx >= 8 and tx <= 22) else 25.0
			var fp := Vector2(float(tx) * 16.0 + ox + float(posmod(tx * 11, 9) - 4), by_tile * 16.0 + oy + float(posmod(tx * 5, 7) - 3))
			drawables.append({"y": fp.y, "pos": fp - t_bot["anc"], "size": t_bot["sz"], "tex": t_bot["tex"], "shadow": Rect2(fp.x - 16.0, fp.y - 10.0, t_bot["sz"].x * 0.85, 26.0)})

	# Left & right 16:9 forest wings (keeping west/east road & arrow pads 100% unobstructed!)
	for ty in [4, 7, 17, 20, 24]:
		for tx in [-6, -3]:
			var td: Dictionary = grove_trees[posmod(tx * 7 + ty * 13, 3)]
			if td["tex"] != null:
				var fp := Vector2(float(tx) * 16.0 + ox, float(ty) * 16.0 + oy)
				drawables.append({"y": fp.y, "pos": fp - td["anc"], "size": td["sz"], "tex": td["tex"], "shadow": Rect2(fp.x - 16.0, fp.y - 10.0, td["sz"].x * 0.85, 26.0)})
		for tx in [map_w + 2, map_w + 5]:
			var td: Dictionary = grove_trees[posmod(tx * 11 + ty * 7, 2)]
			if td["tex"] != null:
				var fp := Vector2(float(tx) * 16.0 + ox, float(ty) * 16.0 + oy)
				drawables.append({"y": fp.y, "pos": fp - td["anc"], "size": td["sz"], "tex": td["tex"], "shadow": Rect2(fp.x - 16.0, fp.y - 10.0, td["sz"].x * 0.85, 26.0)})

	# Interior glade flowering & berry bushes matching Mossback Woods's interior TT collision clusters (zero overlap with sign/foes!)
	var b_fl := AssetStore.get_v2_tex("objects/bush-flowers.png")
	var b_br := AssetStore.get_v2_tex("objects/bush-berries.png")
	var glade_bushes := [
		{"t": Vector2(3.0, 3.8),   "b": b_fl},
		{"t": Vector2(10.5, 8.6),  "b": b_fl},
		{"t": Vector2(20.0, 8.6),  "b": b_br},
		{"t": Vector2(25.0, 8.6),  "b": b_fl},
		{"t": Vector2(4.0, 15.6),  "b": b_br},
		{"t": Vector2(20.0, 15.6), "b": b_fl},
		{"t": Vector2(7.0, 19.6),  "b": b_fl},
		{"t": Vector2(21.0, 21.6), "b": b_fl},
	]
	for gb in glade_bushes:
		var bt: Texture2D = gb["b"]
		if bt != null:
			var bp := Vector2(gb["t"].x * 16.0 + ox, gb["t"].y * 16.0 + oy)
			drawables.append({"y": bp.y, "pos": bp - Vector2(24.0, 36.0), "size": Vector2(48.0, 40.0), "tex": bt, "shadow": Rect2(bp.x - 14.0, bp.y - 7.0, 52.0, 18.0)})

	# Continuous Besty 1:1 hedge barrier & vine doorway along tx=15..16 (top border -> gate -> bottom border!)
	# forest/hedge-gate.png (64x192, open_passage=[0,70,64,52]) centered on pebble road y=160..192 -> y=80..272
	# forest/hedge-wall.png (64x96, 12px vertical overlap per MANIFEST forest_gate_revision) above & below!
	var vg_center := Vector2(16.0 * 16.0 + ox, 176.0 + oy)
	var hedge_wall_tex := AssetStore.get_v2_hedge_wall_tex()
	var hedge_gate_tex := AssetStore.get_v2_hedge_gate_frame(GameState.gate_open)
	if hedge_gate_tex != null and hedge_wall_tex != null:
		var wall_x := vg_center.x - 32.0
		# North continuous hedge wall overlapping top 12px of hedge-gate (y=-88..8, y=-4..92)
		for wy in [-88.0, -4.0]:
			drawables.append({
				"y": wy + 86.0 + oy,
				"pos": Vector2(wall_x, wy + oy),
				"size": Vector2(64.0, 96.0),
				"tex": hedge_wall_tex,
				"shadow": Rect2(wall_x + 12.0, wy + 78.0 + oy, 62.0, 22.0)
			})
		# Center hedge gate (64x192 at y=80..272; open passage y=150..202 cleanly frames the y=160..192 road!)
		var gate_y := 80.0 + oy
		if not GameState.gate_open:
			drawables.append({
				"y": 200.0 + oy,
				"pos": Vector2(wall_x, gate_y),
				"size": Vector2(64.0, 192.0),
				"tex": hedge_gate_tex,
				"shadow": Rect2(wall_x + 14.0, gate_y + 172.0, 62.0, 22.0)
			})
		else:
			# Split open hedge doorway into north jaw (y=80..150, behind hero) and south jaw (y=202..272, in front of road edge)
			var hg_sheet := AssetStore.get_v2_tex("forest/hedge-gate.png")
			var north_jaw := AssetStore._atlas(hg_sheet, Rect2(64, 0, 64, 70))
			var south_jaw := AssetStore._atlas(hg_sheet, Rect2(64, 122, 64, 70))
			drawables.append({
				"y": 148.0 + oy,
				"pos": Vector2(wall_x, gate_y),
				"size": Vector2(64.0, 70.0),
				"tex": north_jaw,
				"shadow": Rect2(wall_x + 10.0, gate_y + 58.0, 60.0, 16.0)
			})
			drawables.append({
				"y": 212.0 + oy,
				"pos": Vector2(wall_x, gate_y + 122.0),
				"size": Vector2(64.0, 70.0),
				"tex": south_jaw,
				"shadow": Rect2(wall_x + 14.0, gate_y + 174.0, 62.0, 22.0)
			})
		# South continuous hedge wall overlapping bottom 12px of hedge-gate straight into the bottom treeline (y=260..356, y=344..440)
		for wy in [260.0, 344.0]:
			drawables.append({
				"y": wy + 86.0 + oy,
				"pos": Vector2(wall_x, wy + oy),
				"size": Vector2(64.0, 96.0),
				"tex": hedge_wall_tex,
				"shadow": Rect2(wall_x + 14.0, wy + 78.0 + oy, 62.0, 22.0)
			})
	else:
		# Fallback if hedge-gate.png is absent
		var vg_tex := AssetStore.get_v2_vine_gate_tex(GameState.gate_open, sparkle_f)
		var vg_pos := Vector2(vg_center.x - float(vg_tex.get_width()) * 0.5, 116.0 + oy)
		drawables.append({"y": 14.9 * 16.0 + oy if not GameState.gate_open else 9.1 * 16.0 + oy, "pos": vg_pos, "size": Vector2(float(vg_tex.get_width()), float(vg_tex.get_height())), "tex": vg_tex})

	# Mossback Woods signpost (exact 1:1 40x48)
	var sign_v2 := AssetStore.get_v2_tex("objects/signpost.png")
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) * S + Vector2(ox, oy) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 16.0 + ox, float(sign_obj["tile"][1]) * 16.0 + oy)
		var foot := sp + Vector2(16.0, 28.0)
		var stex := sign_v2 if sign_v2 != null else AssetStore.get_prop_sprite("sign", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": stex, "shadow": Rect2(foot.x - 6.0, foot.y - 5.0, 32.0, 14.0)})

	# Mossback Woods 3 Chests (exact 1:1 40x48)
	var ch_open := AssetStore.get_v2_tex("objects/chest-open.png")
	var ch_closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	for chest in map_data.get("chests", []):
		var cid := int(chest.get("id", 0))
		var cp := _entity_px(chest) * S + Vector2(ox, oy)
		var foot := cp + Vector2(16.0, 28.0)
		var ctex: Texture2D = (ch_open if GameState.chests_open.has(cid) else ch_closed)
		if ctex == null:
			ctex = AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(cid) else "chest_closed", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": ctex, "shadow": Rect2(foot.x - 8.0, foot.y - 5.0, 38.0, 15.0)})

	# Carved Lookout Medallion / Clue Sparkle (Besty's 48x48 forest/lookout-sparkle.png, clear of east exit pad!)
	var focus_glow := vg_center if not GameState.gate_open else Vector2.ZERO
	if map_data.has("clue_sparkle"):
		var scenter := Vector2(27.8 * 16.0 + ox, 7.2 * 16.0 + oy)
		var lookout_tex := AssetStore.get_v2_lookout_sparkle_tex()
		if lookout_tex != null:
			draw_texture_rect(lookout_tex, Rect2(scenter - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false)
		if GameState.foe_down and GameState.qstate == 1:
			var spk_tex := AssetStore.get_prop_sprite("sparkle", sparkle_f)
			drawables.append({"y": scenter.y + 4.0, "pos": scenter - Vector2(16.0, 16.0), "size": Vector2(32.0, 32.0), "tex": spk_tex})
			focus_glow = scenter
	last_portal_screen_pos = focus_glow

	# Quest Mossling (visible once gate_open and not foe_down)
	if GameState.gate_open and not GameState.foe_down and not in_battle and map_data.has("quest_foe"):
		var qp: Array = map_data["quest_foe"]["px"]
		var qpos := Vector2(float(qp[0]), float(qp[1])) * S + Vector2(ox, oy)
		var qfoot := qpos + Vector2(16.0, 28.0)
		var bob := 2.0 if (int(anim_t * 4.0) % 2 == 1) else 0.0
		var mtex := AssetStore.get_v2_foe_frame("mossling", int(anim_t * 4.0) % 2)
		var msz := Vector2(mtex.get_width(), mtex.get_height()) if mtex != null else Vector2(32.0, 32.0)
		if mtex == null:
			mtex = AssetStore.get_prop_sprite("mossling", int(anim_t * 4.0) % 2)
		drawables.append({"y": qfoot.y, "pos": qfoot - Vector2(msz.x * 0.5, msz.y - 4.0 - bob), "size": msz, "tex": mtex, "shadow": Rect2(qfoot.x - 12.0, qfoot.y - 5.0, 36.0, 12.0)})

	# Patrolling field foes (Mossling & Sprouts)
	if not in_battle:
		for foe in map_data.get("foes", []):
			var slot := int(foe.get("slot", 0))
			if _cave_foe_cleared(foe):
				continue
			if run_cool > 0.0 and int(anim_t * 16.0) % 2 == 0:
				continue
			var fp := _foe_patrol_pos(foe) * S + Vector2(ox, oy)
			var ffoot := fp + Vector2(16.0, 28.0)
			var ekey := str(foe.get("enemy", "mossling"))
			var ftex := AssetStore.get_v2_foe_frame(ekey, int(anim_t * 4.0) % 2)
			var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(32.0, 32.0)
			if ftex == null:
				ftex = AssetStore.get_prop_sprite(ekey, int(anim_t * 4.0) % 2)
			drawables.append({"y": ffoot.y, "pos": ffoot - Vector2(fsz.x * 0.5, fsz.y - 4.0), "size": fsz, "tex": ftex, "shadow": Rect2(ffoot.x - 10.0, ffoot.y - 5.0, 32.0, 11.0)})

	# Party followers (Waterys -> Gamersnacks -> Coldmountain snake) + Hero
	_append_party_v2(drawables, ox, oy, false)

	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)


func _is_ruins_visual_sand(tx: int, ty: int) -> bool:
	## Organic irregular visual sand mask over Shellstone Ruins's stone courtyard (breaks up the strict rectangle
	## & removes the vertical west-entrance sand strip so the entrance stays clean weathered stone; zero collision change!).
	if tx <= 2 or ty < 1 or tx >= map_w - 1 or ty >= 24:
		return false
	# Taper the west edge of the courtyard sand organically on rows 10..11 (no vertical wall strip!)
	if tx == 3:
		return ty == 10 or ty == 11
	# Organic wind-blown sand tongues spilling naturally beyond the central courtyard
	if ty == 7 and ((tx >= 10 and tx <= 14) or (tx >= 18 and tx <= 21)):
		return true
	if ty == 14 and ((tx >= 11 and tx <= 16) or (tx >= 19 and tx <= 22)):
		return true
	if (tx == 24 and ty >= 9 and ty <= 12) or (tx == 25 and (ty == 10 or ty == 11)):
		return true
	if (tx >= 5 and tx <= 7 and ty == 9) or (tx >= 4 and tx <= 6 and ty == 12):
		return true
	# Round off the 4 hard corners of the central 8..23 x 8..13 sand block
	if (tx == 8 and (ty == 8 or ty == 13)) or (tx == 9 and ty == 8):
		return false
	if (tx == 23 and (ty == 8 or ty == 13)) or (tx == 22 and ty == 13):
		return false
	# Weathered stone flagstone islands peeking organically through the sand clearing
	if (tx == 13 or tx == 14) and ty == 10:
		return false
	if tx == 19 and (ty == 11 or ty == 12):
		return false
	return str(rows[ty]).substr(tx, 1) == "s"


func _draw_ruins_c_v2() -> void:
	const S := 2.0 # 1 logical SNES px -> 2 viewport px (768x432)
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()

	# 1. Weathered limestone courtyard floor (32x32 variants) + chipped masonry outer borders & 16:9 side wings
	for gy in range(-1, 15):
		for gx in range(0, 24):
			var vidx := posmod(gx * 5 + gy * 7 + (gx ^ gy), 3)
			var ftex := AssetStore.get_v2_ruins_tile_variant("floor", vidx)
			if ftex != null:
				draw_texture_rect(ftex, Rect2(float(gx * 32), float(gy * 32) + oy, 32.0, 32.0), false)

	# Chipped masonry stone walls along outer ruin perimeter & 16:9 wings (keeping west entry rows 8..13 open!)
	var min_tx := int(floorf(cam_offset.x / 8.0)) - 2
	var max_tx := int(ceilf((cam_offset.x + VIEW_W) / 8.0)) + 2
	for ty in range(0, map_h, 2):
		for tx in range(min_tx, max_tx, 2):
			var is_west_entry := (tx <= 0 and ty >= 8 and ty <= 13)
			var is_wall := false
			if is_west_entry:
				is_wall = false
			elif tx < 0 or tx >= map_w - 1 or ty <= 0 or ty >= 24:
				is_wall = true
			if is_wall:
				var wv := posmod(tx * 3 + ty * 11, 3)
				var wtex := AssetStore.get_v2_ruins_tile_variant("wall", wv)
				if wtex != null:
					draw_texture_rect(wtex, Rect2(float(tx) * 16.0 + ox, float(ty) * 16.0 + oy, 32.0, 32.0), false)

	# 2. West entrance corridor (rows 8..13) stays clean weathered limestone flagstones matching the courtyard
	#    (no harsh orange cobbled strip; masonry walls above/below + west trailhead signpost clearly frame the exit!)

	# 3. Irregular wind-blown golden sand drifts with soft feathered edges over weathered limestone!
	for ty in range(1, 24):
		for tx in range(1, map_w - 1):
			if not _is_ruins_visual_sand(tx, ty):
				continue
			var mask := 0
			if _is_ruins_visual_sand(tx, ty - 1): mask |= 1
			if _is_ruins_visual_sand(tx + 1, ty): mask |= 2
			if _is_ruins_visual_sand(tx, ty + 1): mask |= 4
			if _is_ruins_visual_sand(tx - 1, ty): mask |= 8
			var sv := posmod((tx / 2) * 5 + (ty / 2) * 7, 3)
			var stex := AssetStore.get_v2_ruins_sand_edge_tile(mask, sv, tx % 2, ty % 2)
			if stex != null:
				draw_texture_rect(stex, Rect2(float(tx) * 16.0 + ox, float(ty) * 16.0 + oy, 16.0, 16.0), false)

	_draw_prologue_paths(Vector2(ox, oy))
	_draw_prologue_exits(Vector2(ox, oy))

	# 3b. Low walkable stone rubble & wind-scoured debris breaking up the sand clearing (drawn flush on floor!)
	var rub_tex := AssetStore.get_v2_tex("ruins/rubble.png")
	if rub_tex != null:
		for srp in [Vector2(10.6, 8.6), Vector2(16.6, 13.0), Vector2(21.0, 8.8), Vector2(7.0, 11.4)]:
			var srf := Vector2(srp.x * 16.0 + ox, srp.y * 16.0 + oy)
			draw_texture_rect(rub_tex, Rect2(srf - Vector2(20.0, 28.0), Vector2(40.0, 32.0)), false, Color(1.0, 0.96, 0.90, 0.92))

	# 4. In-world landmark & west exit signpost (no flat rectangles!)
	# Carved stone X landmark positioned cleanly clear of pillar [4, 2] & west signpost
	var xtex := AssetStore.get_v2_stone_x_pad_tex()
	if xtex != null:
		var xcenter := Vector2(2.3 * 16.0 + ox, 4.6 * 16.0 + oy)
		draw_texture_rect(xtex, Rect2(xcenter - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false)

	# 5. Depth-sorted 1:1 Ruins props, NPCs, foes, and party (with soft directional cast shadows!)
	var drawables: Array = []

	# West exit wooden trailhead signpost pointing back toward Mossback Woods (open archway gap on rows 8..13)
	var west_sign := Vector2(1.4 * 16.0 + ox, 7.6 * 16.0 + oy)
	var wsign_tex := AssetStore.get_v2_west_signpost_tex()
	if wsign_tex != null:
		drawables.append({"y": west_sign.y, "pos": west_sign - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": wsign_tex, "shadow": Rect2(west_sign.x - 6.0, west_sign.y - 5.0, 32.0, 14.0)})

	# Source weathered stone pillars at every 'P' tile in ruins_c.json (exact 1:1 48x80, anchor [24, 76])
	var pil_tex := AssetStore.get_v2_tex("ruins/pillar.png")
	if pil_tex != null:
		for ty in range(map_h):
			var rstr := str(rows[ty])
			for tx in range(mini(map_w, rstr.length())):
				if rstr.substr(tx, 1) == "P":
					var pf := Vector2((float(tx) + 0.5) * 16.0 + ox, (float(ty) + 0.9) * 16.0 + oy)
					drawables.append({"y": pf.y, "pos": pf - Vector2(24.0, 76.0), "size": Vector2(48.0, 80.0), "tex": pil_tex, "shadow": Rect2(pf.x - 10.0, pf.y - 7.0, 46.0, 18.0)})

	# Decorative Ruins architecture (south arch clear of Sand Crab, broken walls, rubble, glowing altar brazier — zero collision!)
	var arch_tex := AssetStore.get_v2_tex("ruins/arch.png")
	if arch_tex != null:
		var af := Vector2(18.0 * 16.0 + ox, 25.6 * 16.0 + oy)
		drawables.append({"y": af.y, "pos": af - Vector2(48.0, 108.0), "size": Vector2(96.0, 112.0), "tex": arch_tex, "shadow": Rect2(af.x - 28.0, af.y - 10.0, 84.0, 22.0)})
	var bwall_tex := AssetStore.get_v2_tex("ruins/broken-wall.png")
	if bwall_tex != null:
		for wp in [Vector2(22.0, 2.4), Vector2(5.2, 25.4)]:
			var wf := Vector2(wp.x * 16.0 + ox, wp.y * 16.0 + oy)
			drawables.append({"y": wf.y, "pos": wf - Vector2(48.0, 60.0), "size": Vector2(96.0, 64.0), "tex": bwall_tex, "shadow": Rect2(wf.x - 32.0, wf.y - 8.0, 88.0, 20.0)})
	if rub_tex != null:
		for rp in [Vector2(20.0, 4.6), Vector2(6.2, 17.4), Vector2(26.8, 19.4)]:
			var rf := Vector2(rp.x * 16.0 + ox, rp.y * 16.0 + oy)
			drawables.append({"y": rf.y, "pos": rf - Vector2(20.0, 28.0), "size": Vector2(40.0, 32.0), "tex": rub_tex, "shadow": Rect2(rf.x - 12.0, rf.y - 5.0, 36.0, 12.0)})

	# Ancient stone brazier altar (64x64, anchor [32, 60]) cleanly clear of south pillars with warm flickering embers!
	var altar_focus := Vector2.ZERO
	var altar_tex := AssetStore.get_v2_tex("ruins/altar.png")
	if altar_tex != null:
		var altar_f := Vector2(25.4 * 16.0 + ox, 15.2 * 16.0 + oy)
		altar_focus = altar_f - Vector2(0.0, 34.0)
		if high_fx:
			var pulse := 0.86 + 0.14 * sin(anim_t * 6.2)
			var aglow := AssetStore.get_radial_glow_texture(Color(1.0, 0.56, 0.14, 0.54 * pulse), "ruins_brazier_glow")
			draw_texture_rect(aglow, Rect2(altar_focus - Vector2(46.0, 46.0), Vector2(92.0, 92.0)), false)
		drawables.append({"y": altar_f.y, "pos": altar_f - Vector2(32.0, 60.0), "size": Vector2(64.0, 64.0), "tex": altar_tex, "shadow": Rect2(altar_f.x - 20.0, altar_f.y - 8.0, 60.0, 18.0)})
	last_portal_screen_pos = altar_focus

	# Ruins signpost (exact 1:1 40x48 ruins/signpost.png)
	var rsign_tex := AssetStore.get_v2_tex("ruins/signpost.png")
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) * S + Vector2(ox, oy) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 16.0 + ox, float(sign_obj["tile"][1]) * 16.0 + oy)
		var foot := sp + Vector2(16.0, 28.0)
		var stex := rsign_tex if rsign_tex != null else AssetStore.get_prop_sprite("sign", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": stex, "shadow": Rect2(foot.x - 6.0, foot.y - 5.0, 32.0, 14.0)})

	# Ruins Gold Chest (exact 1:1 40x48)
	var ch_open := AssetStore.get_v2_tex("objects/chest-open.png")
	var ch_closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	for chest in map_data.get("chests", []):
		var cid := int(chest.get("id", 0))
		var cp := _entity_px(chest) * S + Vector2(ox, oy)
		var foot := cp + Vector2(16.0, 28.0)
		var ctex: Texture2D = (ch_open if GameState.chests_open.has(cid) else ch_closed)
		if ctex == null:
			ctex = AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(cid) else "chest_closed", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": ctex, "shadow": Rect2(foot.x - 8.0, foot.y - 5.0, 38.0, 15.0)})

	# NPCs (Deified at [8, 21] using Besty's 48x64 characters/deified.png!)
	for npc in map_data.get("npcs", []):
		var np := _entity_px(npc) * S + Vector2(ox, oy)
		var foot := np + Vector2(16.0, 30.0)
		var role := str(npc.get("sprite", "deified"))
		var ntex := AssetStore.get_v2_char_frame(role, 0, 0, false)
		var nsz := Vector2(48.0, 64.0)
		var anc := Vector2(24.0, 60.0)
		if ntex == null:
			ntex = AssetStore.get_character_frame(role, 0, 0)["tex"]
			nsz = Vector2(32.0, 64.0)
			anc = Vector2(16.0, 60.0)
		drawables.append({"y": foot.y, "pos": foot - anc, "size": nsz, "tex": ntex, "shadow": Rect2(foot.x - 10.0, foot.y - 6.0, 42.0, 16.0)})

	# Two-headed Drazkul at the east sand courtyard finale landmark (legacy 192, 80 -> 80x96 anchor [40, 92]!)
	if GameState.qstate >= 2:
		var draz_frame := (int(anim_t * 3.5) % 2) if paused else 0
		var draz_tex := AssetStore.get_v2_drazkul_frame(draz_frame)
		if draz_tex != null:
			var df := Vector2(192.0 * S + ox, 84.0 * S + oy)
			drawables.append({"y": df.y, "pos": df - Vector2(40.0, 92.0), "size": Vector2(80.0, 96.0), "tex": draz_tex, "shadow": Rect2(df.x - 24.0, df.y - 8.0, 72.0, 20.0)})
		# When qstate == 3 (Coldmountain staying with Drazkul before Waterys turn-in), show Coldmountain by Drazkul!
		if GameState.qstate == 3:
			var cd_tex := AssetStore.get_v2_dog_frame(0, 0, false)
			if cd_tex != null:
				var cdf := Vector2(192.0 * S + ox, 102.0 * S + oy)
				drawables.append({"y": cdf.y, "pos": cdf - Vector2(24.0, 60.0), "size": Vector2(48.0, 64.0), "tex": cd_tex, "shadow": Rect2(cdf.x - 8.0, cdf.y - 4.0, 32.0, 12.0)})

	# Patrolling Ruins foes (32x32 ruins/bat.png & ruins/crab.png!)
	if not in_battle:
		for foe in map_data.get("foes", []):
			var slot := int(foe.get("slot", 0))
			if _cave_foe_cleared(foe):
				continue
			if run_cool > 0.0 and int(anim_t * 16.0) % 2 == 0:
				continue
			var fp := _foe_patrol_pos(foe) * S + Vector2(ox, oy)
			var ffoot := fp + Vector2(16.0, 28.0)
			var ekey := str(foe.get("enemy", "bat"))
			var ftex := AssetStore.get_v2_foe_frame(ekey, int(anim_t * 4.0) % 2)
			var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(32.0, 32.0)
			if ftex == null:
				ftex = AssetStore.get_prop_sprite(ekey, int(anim_t * 4.0) % 2)
			var bob := (3.0 * sin(anim_t * 6.0 + float(slot))) if ekey == "bat" else 0.0
			drawables.append({"y": ffoot.y, "pos": ffoot - Vector2(fsz.x * 0.5, fsz.y - 4.0 + bob), "size": fsz, "tex": ftex, "shadow": Rect2(ffoot.x - 10.0, ffoot.y - 5.0, 32.0, 11.0)})

	# Party followers (hide Coldmountain behind hero when staying with Drazkul at qstate == 3!) + Hero
	_append_party_v2(drawables, ox, oy, GameState.qstate == 3)

	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)


func _draw_coast_g_v2() -> void:
	## Sunny Snackwreck Beach (Present map 17): Style-2 golden beach sand, animated turquoise shoreline,
	## sunlit coastal forest ring, checkered picnic spot, Gamersnacks, Gull Captain boss & coast foes!
	const S := 2.0
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()
	var water_f := int(anim_t * 3.5) % 4
	var water_tex := AssetStore.get_v2_coast_water_frame(water_f)

	# 1. Golden beach sand across the full 768x432 frame (exact 1:1 32x32 Besty sand-variants.png!)
	for gy in range(-1, 15):
		for gx in range(0, 24):
			var sv := posmod(gx * 5 + gy * 7 + (gx ^ gy), 3)
			var stex := AssetStore.get_v2_ruins_tile_variant("sand", sv)
			if stex != null:
				draw_texture_rect(stex, Rect2(float(gx * 32), float(gy * 32) + oy, 32.0, 32.0), false)
			else:
				draw_rect(Rect2(float(gx * 32), float(gy * 32) + oy, 32.0, 32.0), Color("#e6c47a"))

	# 2. Sparkling turquoise ocean along the sinuous eastern shoreline + 16:9 east ocean wing + gentle foam edge!
	var min_tx := int(floorf(cam_offset.x / 8.0)) - 2
	var max_tx := int(ceilf((cam_offset.x + VIEW_W) / 8.0)) + 2
	for ty in range(0, map_h):
		for tx in range(min_tx, max_tx):
			var is_sea := false
			if tx >= map_w - 1:
				is_sea = (ty >= 1 and ty < map_h - 1)
			elif tx >= 0 and ty >= 0 and tx < map_w and ty < map_h:
				is_sea = (str(rows[ty]).substr(tx, 1) == "~")
			if not is_sea:
				continue
			var wx := float(tx) * 16.0 + ox
			var wy := float(ty) * 16.0 + oy
			if water_tex != null:
				var src_x := float(posmod(tx, 2) * 16)
				var src_y := float(posmod(ty, 2) * 16)
				draw_texture_rect_region(water_tex, Rect2(wx, wy, 16.0, 16.0), Rect2(src_x, src_y, 16.0, 16.0))
			else:
				draw_rect(Rect2(wx, wy, 16.0, 16.0), Color("#1f8cc7"))
			# Animated white sea-foam where ocean laps onto sandy shore
			if tx > 0 and tx < map_w and str(rows[ty]).substr(tx - 1, 1) != "~":
				var foam_shift := 2.0 * sin(anim_t * 2.8 + float(ty) * 0.55)
				draw_rect(Rect2(wx - 3.0 + foam_shift, wy, 5.0, 16.0), Color(0.92, 0.98, 1.0, 0.72))
				draw_rect(Rect2(wx + 2.0 + foam_shift, wy, 3.0, 16.0), Color(0.62, 0.90, 0.98, 0.45))

	# 3. Cozy seaside picnic blanket + wicker basket + chips right beside Gamersnacks!
	var picnic_tex := AssetStore.get_v2_coast_picnic_tex()
	if picnic_tex != null:
		var p_center := Vector2(13.6 * 16.0 + ox, 13.4 * 16.0 + oy)
		draw_texture_rect(picnic_tex, Rect2(p_center - Vector2(32.0, 24.0), Vector2(64.0, 48.0)), false)

	# 4. Carved mossy stone X exit pad back to Turtle Town (on [1, 12, 3, 3]!)
	for pad in map_data.get("pads", []):
		var pr := _pad_rect_px(pad)
		var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
		var xtex := AssetStore.get_v2_stone_x_pad_tex()
		if xtex != null:
			draw_texture_rect(xtex, Rect2(center - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false)

	# 5. Depth-sorted coastal trees, props, chests, sign, Gamersnacks, Gull Captain boss, foes & party!
	var drawables: Array = []
	var t_oak := AssetStore.get_v2_tex("objects/tree-oak.png")
	var t_tall := AssetStore.get_v2_tex("objects/tree-tall.png")
	var t_gold := AssetStore.get_v2_tex("objects/tree-golden.png")
	var coast_trees: Array = [
		{"tex": t_gold, "sz": Vector2(80.0, 96.0),  "anc": Vector2(40.0, 92.0)},
		{"tex": t_oak,  "sz": Vector2(96.0, 112.0), "anc": Vector2(48.0, 108.0)},
		{"tex": t_tall, "sz": Vector2(96.0, 128.0), "anc": Vector2(48.0, 124.0)},
	]
	# Top & bottom coastal tree borders (stopping before the open ocean on the east!)
	for tx in range(-7, 23, 4):
		var t_top: Dictionary = coast_trees[posmod(tx * 5 + 1, 3)]
		if t_top["tex"] != null:
			var fp := Vector2(float(tx) * 16.0 + ox, 1.5 * 16.0 + oy)
			drawables.append({"y": fp.y, "pos": fp - t_top["anc"], "size": t_top["sz"], "tex": t_top["tex"], "shadow": Rect2(fp.x - 16.0, fp.y - 10.0, t_top["sz"].x * 0.85, 26.0)})
		var t_bot: Dictionary = coast_trees[posmod(tx * 7 + 2, 3)]
		if t_bot["tex"] != null:
			var fp := Vector2(float(tx) * 16.0 + ox, 27.6 * 16.0 + oy)
			drawables.append({"y": fp.y, "pos": fp - t_bot["anc"], "size": t_bot["sz"], "tex": t_bot["tex"], "shadow": Rect2(fp.x - 16.0, fp.y - 10.0, t_bot["sz"].x * 0.85, 26.0)})
	# West 16:9 coastal woodland wing (leaving west X exit clear!)
	for ty in [4, 8, 18, 22, 26]:
		for tx in [-6, -3]:
			var td: Dictionary = coast_trees[posmod(tx * 7 + ty * 11, 3)]
			if td["tex"] != null:
				var fp := Vector2(float(tx) * 16.0 + ox, float(ty) * 16.0 + oy)
				drawables.append({"y": fp.y, "pos": fp - td["anc"], "size": td["sz"], "tex": td["tex"], "shadow": Rect2(fp.x - 16.0, fp.y - 10.0, td["sz"].x * 0.85, 26.0)})

	# Coast signpost
	var sign_v2 := AssetStore.get_v2_tex("objects/signpost.png")
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) * S + Vector2(ox, oy) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 16.0 + ox, float(sign_obj["tile"][1]) * 16.0 + oy)
		var foot := sp + Vector2(16.0, 28.0)
		var stex := sign_v2 if sign_v2 != null else AssetStore.get_prop_sprite("sign", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": stex, "shadow": Rect2(foot.x - 6.0, foot.y - 5.0, 32.0, 14.0)})

	# Coast chests (Agility Shell & 15 gold)
	var ch_open := AssetStore.get_v2_tex("objects/chest-open.png")
	var ch_closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	for chest in map_data.get("chests", []):
		var cid := int(chest.get("id", 0))
		var cp := _entity_px(chest) * S + Vector2(ox, oy)
		var foot := cp + Vector2(16.0, 28.0)
		var ctex: Texture2D = (ch_open if GameState.chests_open.has(cid) else ch_closed)
		if ctex == null:
			ctex = AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(cid) else "chest_closed", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": ctex, "shadow": Rect2(foot.x - 8.0, foot.y - 5.0, 38.0, 15.0)})

	# Gamersnacks waiting at the picnic spot (hidden once he joins the party!)
	for npc in map_data.get("npcs", []):
		if str(npc.get("interaction", "")) == "gamersnacks" and GameState.gamersnacks_joined:
			continue
		var np := _entity_px(npc) * S + Vector2(ox, oy)
		var foot := np + Vector2(16.0, 30.0)
		var role := str(npc.get("sprite", "gamer"))
		var ntex := AssetStore.get_v2_char_frame(role, 2, 0, false)
		var nsz := Vector2(48.0, 64.0)
		var anc := Vector2(24.0, 60.0)
		if ntex == null:
			ntex = AssetStore.get_character_frame(role, 2, 0)["tex"]
			nsz = Vector2(32.0, 64.0)
			anc = Vector2(16.0, 60.0)
		drawables.append({"y": foot.y, "pos": foot - anc, "size": nsz, "tex": ntex, "shadow": Rect2(foot.x - 10.0, foot.y - 6.0, 42.0, 16.0)})

	# Gull Captain boss hovering menacingly over the picnic (while not GULLS defeated!)
	if not in_battle:
		for boss in map_data.get("bosses", []):
			var bflag := str(boss.get("flag", ""))
			if not bflag.is_empty() and GameState.flags.has(bflag):
				continue
			var bp := _entity_px(boss) * S + Vector2(ox, oy)
			var bfoot := bp + Vector2(16.0, 30.0)
			var btex := AssetStore.get_v2_foe_frame(str(boss.get("enemy", "captain")), int(anim_t * 4.5) % 2)
			var bsz := Vector2(btex.get_width(), btex.get_height()) if btex != null else Vector2(48.0, 48.0)
			var bob := 4.0 * sin(anim_t * 5.0)
			drawables.append({"y": bfoot.y, "pos": bfoot - Vector2(bsz.x * 0.5, bsz.y - 4.0 + bob), "size": bsz, "tex": btex, "shadow": Rect2(bfoot.x - 16.0, bfoot.y - 6.0, 44.0, 14.0)})

	# Patrolling Coast foes (Sand Crab & Sky Gulls)
	if not in_battle:
		for foe in map_data.get("foes", []):
			var slot := int(foe.get("slot", 0))
			if _cave_foe_cleared(foe):
				continue
			if run_cool > 0.0 and int(anim_t * 16.0) % 2 == 0:
				continue
			var fp := _foe_patrol_pos(foe) * S + Vector2(ox, oy)
			var ffoot := fp + Vector2(16.0, 28.0)
			var ekey := str(foe.get("enemy", "crab"))
			var ftex := AssetStore.get_v2_foe_frame(ekey, int(anim_t * 4.5) % 2)
			var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(32.0, 32.0)
			if ftex == null:
				ftex = AssetStore.get_prop_sprite(ekey, int(anim_t * 4.0) % 2)
			var bob := (3.5 * sin(anim_t * 5.5 + float(slot))) if ekey == "gull" else 0.0
			drawables.append({"y": ffoot.y, "pos": ffoot - Vector2(fsz.x * 0.5, fsz.y - 4.0 + bob), "size": fsz, "tex": ftex, "shadow": Rect2(ffoot.x - 10.0, ffoot.y - 5.0, 32.0, 11.0)})

	last_portal_screen_pos = Vector2.ZERO
	_append_party_v2(drawables, ox, oy, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)


func _append_common_dungeon_entities_v2(drawables: Array, ox: float, oy: float, high_fx: bool) -> void:
	const S := 2.0
	var sign_tex := AssetStore.get_v2_tex("house/tea-sign.png" if GameState.map_id == "tea_house" else "ruins/signpost.png")
	if sign_tex == null:
		sign_tex = AssetStore.get_v2_tex("objects/signpost.png")
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) * S + Vector2(ox, oy) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 16.0 + ox, float(sign_obj["tile"][1]) * 16.0 + oy)
		var foot := sp + Vector2(16.0, 28.0)
		var stex := sign_tex if sign_tex != null else AssetStore.get_prop_sprite("sign", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": stex, "shadow": Rect2(foot.x - 6.0, foot.y - 5.0, 32.0, 14.0)})

	var ch_open := AssetStore.get_v2_tex("objects/chest-open.png")
	var ch_closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	for chest in map_data.get("chests", []):
		var cid := int(chest.get("id", 0))
		var cp := _entity_px(chest) * S + Vector2(ox, oy)
		var foot := cp + Vector2(16.0, 28.0)
		var ctex: Texture2D = (ch_open if GameState.chests_open.has(cid) else ch_closed)
		if ctex == null:
			ctex = AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(cid) else "chest_closed", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": ctex, "shadow": Rect2(foot.x - 8.0, foot.y - 5.0, 38.0, 15.0)})

	for npc in map_data.get("npcs", []):
		var np := _entity_px(npc) * S + Vector2(ox, oy)
		var foot := np + Vector2(16.0, 30.0)
		var role := str(npc.get("sprite", "akhir"))
		if role == "crystal":
			var ctex := AssetStore.get_v2_save_crystal_tex(int(anim_t * 3.0) % 2)
			if high_fx:
				var cglow := AssetStore.get_radial_glow_texture(Color(0.28, 0.82, 1.0, 0.50), "save_crystal_glow")
				draw_texture_rect(cglow, Rect2(foot - Vector2(36.0, 52.0), Vector2(72.0, 72.0)), false)
			drawables.append({"y": foot.y, "pos": foot - Vector2(16.0, 38.0), "size": Vector2(32.0, 40.0), "tex": ctex, "shadow": Rect2(foot.x - 10.0, foot.y - 5.0, 34.0, 12.0)})
		else:
			var ntex := AssetStore.get_v2_char_frame(role, 0, 0, false)
			var nsz := Vector2(48.0, 64.0)
			var anc := Vector2(24.0, 60.0)
			if ntex == null:
				ntex = AssetStore.get_character_frame(role, 0, 0)["tex"]
				nsz = Vector2(32.0, 64.0)
				anc = Vector2(16.0, 60.0)
			drawables.append({"y": foot.y, "pos": foot - anc, "size": nsz, "tex": ntex, "shadow": Rect2(foot.x - 10.0, foot.y - 6.0, 42.0, 16.0)})

	if not in_battle:
		for boss in map_data.get("bosses", []):
			var bflag := str(boss.get("flag", ""))
			if not bflag.is_empty() and GameState.flags.has(bflag):
				continue
			var bp := _entity_px(boss) * S + Vector2(ox, oy)
			var bfoot := bp + Vector2(16.0, 30.0)
			var bekey := str(boss.get("enemy", "kingbat"))
			var btex := AssetStore.get_v2_foe_frame(bekey, int(anim_t * 4.0) % 2)
			var bsz := Vector2(btex.get_width(), btex.get_height()) if btex != null else Vector2(48.0, 48.0)
			if bekey == "foreman":
				bsz = Vector2(maxf(bsz.x, 64.0), maxf(bsz.y, 64.0))
			var bob := (3.5 * sin(anim_t * 4.5)) if bekey in ["kingbat", "warden"] else 0.0
			drawables.append({"y": bfoot.y, "pos": bfoot - Vector2(bsz.x * 0.5, bsz.y - 6.0 + bob), "size": bsz, "tex": btex, "shadow": Rect2(bfoot.x - bsz.x * 0.36, bfoot.y - 6.0, bsz.x * 0.9, 16.0)})

		for foe in map_data.get("foes", []):
			var slot := int(foe.get("slot", 0))
			if _cave_foe_cleared(foe):
				continue
			if run_cool > 0.0 and int(anim_t * 16.0) % 2 == 0:
				continue
			var fp := _foe_patrol_pos(foe) * S + Vector2(ox, oy)
			var ffoot := fp + Vector2(16.0, 28.0)
			var ekey := str(foe.get("enemy", "bat"))
			var ftex := AssetStore.get_v2_foe_frame(ekey, int(anim_t * 4.0) % 2)
			var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(32.0, 32.0)
			if ftex == null:
				ftex = AssetStore.get_prop_sprite(ekey, int(anim_t * 4.0) % 2)
			var bob := (3.0 * sin(anim_t * 5.5 + float(slot))) if ekey in ["bat", "wisp", "shade", "drone"] else 0.0
			drawables.append({"y": ffoot.y, "pos": ffoot - Vector2(fsz.x * 0.5, fsz.y - 4.0 + bob), "size": fsz, "tex": ftex, "shadow": Rect2(ffoot.x - 10.0, ffoot.y - 5.0, 32.0, 11.0)})


func _draw_dungeon_v2() -> void:
	## Style-2 cavern renderer for King Bat's Grotto (warm slate), Frostcopper Mine (frozen crystal blue), and Frostcopper Depths (iron boss hall).
	const S := 2.0
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()
	var floor_tint := Color("#8a8fa6")
	var wall_tint := Color("#4e536b")
	var bg_col := Color("#161824")
	if GameState.map_id == "mine_e":
		floor_tint = Color("#8cb8d6")
		wall_tint = Color("#4a6b8c")
		bg_col = Color("#111e2e")
	elif GameState.map_id == "mine_depths":
		floor_tint = Color("#7e7b94")
		wall_tint = Color("#3f3c54")
		bg_col = Color("#12111f")

	var expanded := map_data.has("cave_floor")
	if expanded:
		floor_tint = Color(str(map_data["visual_palette"][0]))
		if int(map_data.cave_floor) == 3: floor_tint = Color("#efd2bd")
		wall_tint = Color(str(map_data["visual_palette"][1]))
		bg_col = wall_tint.darkened(0.78)
		wall_tint = [Color("#b09a83"), Color("#968b7b"), Color("#555a85"), Color("#92796a")][int(map_data["cave_floor"])]
	if not expanded:
		draw_rect(Rect2(0.0, 0.0, 768.0, 432.0), bg_col)
	if is_instance_valid(cave_water):
		cave_water.visible = true
		cave_water.position = Vector2(ox, oy)
		cave_water.material.set_shader_parameter("water_time", anim_t)
	var min_tx := int(floorf(cam_offset.x / 8.0)) - 2
	var max_tx := int(ceilf((cam_offset.x + VIEW_W) / 8.0)) + 2
	var metal_tex := AssetStore.get_v2_mine_metal_block_tex()
	for ty in range(0, map_h):
		var gy := int(floorf(float(ty) / 2.0))
		for tx in range(min_tx, max_tx):
			var gx := int(floorf(float(tx) / 2.0))
			var ch := _tile_char(tx, ty)
			var wx := float(tx) * 16.0 + ox
			var wy := float(ty) * 16.0 + oy
			var src_rect := Rect2(float(posmod(tx, 2) * 16), float(posmod(ty, 2) * 16), 16.0, 16.0)
			if expanded and ch == "~": continue
			if ch == "O":
				if expanded:
					_draw_cave_wall(tx, ty, Vector2(wx, wy), wall_tint)
					continue
				var winfo := AssetStore.get_v2_ch2_tile_variant(GameState.map_id, "wall", posmod(gx * 3 + gy * 7, 3))
				var wtex: Texture2D = winfo["tex"]
				if wtex != null:
					draw_texture_rect_region(wtex, Rect2(wx, wy, 16.0, 16.0), src_rect, wall_tint if expanded or not bool(winfo["is_custom"]) else Color.WHITE)
				else:
					draw_rect(Rect2(wx, wy, 16.0, 16.0), wall_tint)
			else:
				if expanded and int(map_data.cave_floor) == 1:
					_draw_cave_dock(tx,ty,Vector2(wx,wy))
					continue
				var finfo := AssetStore.get_v2_ch2_tile_variant(GameState.map_id, "floor", posmod(gx * 5 + gy * 11 + (gx ^ gy), 3))
				var ftex: Texture2D = finfo["tex"]
				if ftex != null:
					draw_texture_rect_region(ftex, Rect2(wx, wy, 16.0, 16.0), src_rect, floor_tint if expanded or not bool(finfo["is_custom"]) else Color.WHITE)
				else:
					draw_rect(Rect2(wx, wy, 16.0, 16.0), floor_tint)
				if ch == "L":
					if metal_tex != null:
						draw_texture_rect_region(metal_tex, Rect2(wx, wy, 16.0, 16.0), src_rect)
					else:
						draw_rect(Rect2(wx + 1.0, wy + 1.0, 14.0, 14.0), Color("#364559"))
						draw_rect(Rect2(wx + 2.0, wy + 2.0, 12.0, 5.0), Color("#637d99"))
						draw_rect(Rect2(wx + 3.0, wy + 11.0, 10.0, 2.0), Color("#e6b830"))

	if expanded:
		_draw_cave_details(ox, oy)

	# Carved stone X pads & wooden cave ladders
	var xtex := AssetStore.get_v2_stone_x_pad_tex()
	var lad_tex := AssetStore.get_v2_ladder_tex()
	for pad in map_data.get("pads", []):
		var pr := _pad_rect_px(pad)
		var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
		if str(pad.get("kind", "")) == "ladder" and lad_tex != null:
			draw_texture_rect(lad_tex, Rect2(center - Vector2(16.0, 16.0), Vector2(32.0, 32.0)), false)
		elif xtex != null:
			draw_texture_rect(xtex, Rect2(center - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false)

	if expanded:
		for pad in map_data.get("pads", []):
			if str(pad.get("kind", "")) != "ladder": continue
			var pr := _pad_rect_px(pad)
			var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
			draw_rect(Rect2(center + Vector2(-23, 18), Vector2(46, 17)), Color("#131823"))
			draw_string(ThemeDB.fallback_font, center + Vector2(-20, 31), str(pad.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f7e2b0"))
			if pad.has("guard_slot") and not GameState.flags.has("CAVE_GUARD_"+str(int(map_data.cave_floor))) and not GameState.flags.has("KINGBAT"):
				draw_rect(Rect2(center+Vector2(-55,-39),Vector2(110,18)),Color("#241b29"))
				draw_string(ThemeDB.fallback_font,center+Vector2(-50,-26),"Guarded descent",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#ffd093"))
	var drawables: Array = []
	# Frostcopper Mine Ice Wall across [15..17, 10] while not MELTED
	if GameState.map_id == "mine_e" and not GameState.flags.has("MELTED"):
		var ice_tex := AssetStore.get_v2_ice_wall_tex()
		var icenter := Vector2(16.5 * 16.0 + ox, 10.8 * 16.0 + oy)
		if high_fx:
			var iglow := AssetStore.get_radial_glow_texture(Color(0.45, 0.86, 1.0, 0.45), "ice_wall_glow")
			draw_texture_rect(iglow, Rect2(icenter - Vector2(44.0, 48.0), Vector2(88.0, 88.0)), false)
		drawables.append({"y": icenter.y, "pos": icenter - Vector2(24.0, 40.0), "size": Vector2(48.0, 48.0), "tex": ice_tex, "shadow": Rect2(icenter.x - 22.0, icenter.y - 6.0, 48.0, 14.0)})

	# Stone/industrial pillars in Frostcopper Depths
	var pil_tex := AssetStore.get_v2_zone_pillar_tex(GameState.map_id)
	if pil_tex != null:
		for ty in range(map_h):
			var rstr := str(rows[ty])
			for tx in range(mini(map_w, rstr.length())):
				if rstr.substr(tx, 1) == "P":
					var pf := Vector2((float(tx) + 0.5) * 16.0 + ox, (float(ty) + 0.9) * 16.0 + oy)
					drawables.append({"y": pf.y, "pos": pf - Vector2(24.0, 76.0), "size": Vector2(48.0, 80.0), "tex": pil_tex, "shadow": Rect2(pf.x - 10.0, pf.y - 7.0, 46.0, 18.0)})

	last_portal_screen_pos = Vector2.ZERO
	_append_common_dungeon_entities_v2(drawables, ox, oy, high_fx)
	_append_party_v2(drawables, ox, oy, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)

	if expanded:
		_draw_cave_map_panel()


func _draw_dark_cave_wall(x: int, y: int, pos: Vector2) -> void:
	var neutral := int(map_data.cave_floor) == 0
	var info := AssetStore.get_v2_ch2_tile_variant("mine_e","wall",posmod(x/2+y/2,3))
	var tex: Texture2D = info["tex"]
	draw_rect(Rect2(pos,Vector2(16,16)),(Color("#101010") if neutral else Color("#090d17")))
	if tex != null:
		draw_texture_rect_region(tex,Rect2(pos,Vector2(16,16)),Rect2(posmod(x,2)*16,posmod(y,2)*16,16,16),(Color(0.23,0.17,0.12) if neutral else Color(0.12,0.13,0.17)))
	if _tile_char(x,y+1) != "O":
		draw_rect(Rect2(pos+Vector2(0,5),Vector2(16,11)),(Color("#191919") if neutral else Color("#111723")))
		draw_line(pos+Vector2(0,5),pos+Vector2(16,5),(Color("#555555") if neutral else Color("#47515d")),2)
		draw_rect(Rect2(pos+Vector2(0,13),Vector2(16,3)),(Color("#090909") if neutral else Color("#060912")))
	if _tile_char(x,y-1) != "O": draw_line(pos,pos+Vector2(16,0),(Color("#404040") if neutral else Color("#333d49")),2)
	if _tile_char(x-1,y) != "O": draw_rect(Rect2(pos,Vector2(2,16)),(Color("#3b3b3b") if neutral else Color("#303946")))
	if _tile_char(x+1,y) != "O": draw_rect(Rect2(pos+Vector2(14,0),Vector2(2,16)),(Color("#0d0d0d") if neutral else Color("#080d17")))


func _draw_cave_dock(x: int, y: int, pos: Vector2) -> void:
	for board in range(2):
		var tone := Color("#92724d") if posmod(y*2+board,3)==0 else Color("#806346")
		draw_rect(Rect2(pos+Vector2(0,board*8),Vector2(16,8)),tone)
		draw_line(pos+Vector2(0,board*8),pos+Vector2(16,board*8),Color("#b39467"),1)
		draw_line(pos+Vector2(0,board*8+7),pos+Vector2(16,board*8+7),Color("#493c33"),1)
		draw_line(pos+Vector2(0,board*8+3),pos+Vector2(16,board*8+3),Color(0.25,0.18,0.12,0.22),1)
		if posmod(x+y*2+board*2,4)==0: draw_line(pos+Vector2(1,board*8),pos+Vector2(1,board*8+7),Color("#514133"),1)
	for side in [Vector2i(0,-1),Vector2i(0,1),Vector2i(-1,0),Vector2i(1,0)]:
		if _tile_char(x+side.x,y+side.y) != "~": continue
		var a := pos+Vector2(0 if side.x<=0 else 13,0 if side.y<=0 else 12)
		var size := Vector2(16,4) if side.x==0 else Vector2(3,16)
		draw_rect(Rect2(a,size),Color("#45382c"))
		draw_line(a,a+Vector2(size.x,0),Color("#c0a275"),1)
		if posmod(x+y,4)==0:
			var post := a+Vector2(4,0) if side.x==0 else a+Vector2(0,4)
			draw_rect(Rect2(post+Vector2(-1,-3),Vector2(5,8)),Color("#392d25"))
			draw_rect(Rect2(post+Vector2(-1,-3),Vector2(5,3)),Color("#ba9a68"))


func _draw_cave_wall(x: int, y: int, pos: Vector2, tint: Color) -> void:
	if int(map_data.cave_floor) in [0,3]:
		_draw_dark_cave_wall(x,y,pos)
		return
	# Solid rock has broad strata, a lit cap and a continuous vertical face.
	var info := AssetStore.get_v2_ch2_tile_variant("mine_e" if int(map_data.cave_floor) == 2 else "cave_d_b2", "wall", posmod(x / 2 + y / 2, 3))
	var tex: Texture2D = info["tex"]
	draw_rect(Rect2(pos, Vector2(16,16)), tint.darkened(0.25))
	if tex != null:
		draw_texture_rect_region(tex, Rect2(pos, Vector2(16,16)), Rect2(posmod(x,2)*16,posmod(y,2)*16,16,16),tint.lightened(0.15))
	if _tile_char(x,y+1) != "O":
		draw_rect(Rect2(pos+Vector2(0,5),Vector2(16,11)),tint.darkened(0.38))
		draw_line(pos+Vector2(0,5),pos+Vector2(16,5),tint.lightened(0.26),2)
		draw_rect(Rect2(pos+Vector2(0,13),Vector2(16,3)),tint.darkened(0.65))
		for i in range(4):
			draw_rect(Rect2(pos+Vector2(0,16+i*2),Vector2(16,2)),Color(0.02,0.03,0.06,0.20-float(i)*0.04))
	if _tile_char(x,y-1) != "O":
		draw_line(pos,pos+Vector2(16,0),tint.lightened(0.2),2)
	if _tile_char(x-1,y) != "O":
		draw_rect(Rect2(pos,Vector2(2,16)),tint.lightened(0.12))
	if _tile_char(x+1,y) != "O":
		draw_rect(Rect2(pos+Vector2(14,0),Vector2(2,16)),tint.darkened(0.55))


func _draw_cave_details(ox: float, oy: float) -> void:
	for y in range(maxi(0, int(cam_offset.y / 8) - 2), mini(map_h, int((cam_offset.y + VIEW_H) / 8) + 3)):
		for x in range(maxi(0, int(cam_offset.x / 8) - 2), mini(map_w, int((cam_offset.x + VIEW_W) / 8) + 3)):
			if _tile_char(x,y) != "O" and _tile_char(x,y) != "~" and _tile_char(x,y-1) == "O":
				for i in range(4):
					draw_rect(Rect2(Vector2(x*16+ox,y*16+oy+i*2),Vector2(16,2)),Color(0.02,0.03,0.06,0.26-float(i)*0.05))
			if int(map_data.cave_floor) == 1: continue
			if _tile_char(x,y) != "=": continue
			var pos := Vector2(x * 16 + ox, y * 16 + oy)
			draw_rect(Rect2(pos,Vector2(16,16)),Color("#8a7757"))
			for k in [2,7,12]: draw_line(pos+Vector2(1,k),pos+Vector2(15,k),Color("#4b4c47"),1)
			draw_line(pos+Vector2(1,0),pos+Vector2(1,16),Color("#c0b18a"),2)


func _draw_cave_map_panel() -> void:
	# A readable whole-floor map makes the longer routes navigable, while
	# leaving the main viewport at its existing pixel scale.
	var origin := Vector2(612, 299)
	draw_rect(Rect2(origin-Vector2(7,7), Vector2(154,129)), Color(0.04,0.06,0.10,0.92))
	for y in range(map_h):
		for x in range(map_w):
			var tile := _tile_char(x,y)
			if tile == "O": continue
			draw_rect(Rect2(origin+Vector2(x*2,y*2),Vector2(2,2)),Color("#244555") if tile == "~" else Color("#9eabb3"))
	for pad in map_data.get("pads", []):
		var r := _pad_rect_px(pad)
		draw_rect(Rect2(origin+(r.position+r.size*0.5)*0.25-Vector2(2,2),Vector2(4,4)),Color("#f2ca79"))
	draw_circle(origin+Vector2(GameState.px+8,GameState.py+13)*0.25,3,Color("#fff7df"))
	draw_rect(Rect2(12,40,410,27),Color(0.04,0.06,0.10,0.88))
	draw_string(ThemeDB.fallback_font,Vector2(22,59),str(map_data["subtitle"]),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("#ead9ba"))

func _draw_shrine_f_v2() -> void:
	## Style-2 sanctuary for Tortuga Temple: emerald meadow perimeter, weathered stone sanctuary floor,
	## 6 pillars, glowing Warm Ember 2x2 altar, Akhir, Save Crystal, Shade Warden boss & foes.
	const S := 2.0
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()

	# 1. Lush emerald sanctuary grass across full 768x432
	for gy in range(-1, 15):
		for gx in range(0, 24):
			var gtex := AssetStore.get_v2_grove_floor_variant(posmod(gx * 5 + gy * 7, 6))
			if gtex != null:
				draw_texture_rect(gtex, Rect2(float(gx * 32), float(gy * 32) + oy, 32.0, 32.0), false)

	# 2. Outer stone wall border + inner weathered sanctuary flagstones
	for ty in range(0, map_h):
		var gy := int(floorf(float(ty) / 2.0))
		for tx in range(0, map_w):
			var gx := int(floorf(float(tx) / 2.0))
			var ch := _tile_char(tx, ty)
			var wx := float(tx) * 16.0 + ox
			var wy := float(ty) * 16.0 + oy
			var src_rect := Rect2(float(posmod(tx, 2) * 16), float(posmod(ty, 2) * 16), 16.0, 16.0)
			if ch == "O":
				var winfo := AssetStore.get_v2_ch2_tile_variant("shrine_f", "wall", posmod(gx * 3 + gy * 7, 3))
				var wtex: Texture2D = winfo["tex"]
				if wtex != null:
					draw_texture_rect_region(wtex, Rect2(wx, wy, 16.0, 16.0), src_rect, Color.WHITE if bool(winfo["is_custom"]) else Color("#7d877a"))
			elif ch in ["_", "P", "Y", "X"]:
				var finfo := AssetStore.get_v2_ch2_tile_variant("shrine_f", "floor", posmod(gx * 5 + gy * 11 + (gx ^ gy), 3))
				var ftex: Texture2D = finfo["tex"]
				if ftex != null:
					draw_texture_rect_region(ftex, Rect2(wx, wy, 16.0, 16.0), src_rect, Color.WHITE if bool(finfo["is_custom"]) else Color("#dcd7c8"))

	# 3. Carved stone X exit pad
	var xtex := AssetStore.get_v2_stone_x_pad_tex()
	for pad in map_data.get("pads", []):
		var pr := _pad_rect_px(pad)
		var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
		if xtex != null:
			draw_texture_rect(xtex, Rect2(center - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false)

	var drawables: Array = []
	# 4. Six sanctuary pillars (shrine/pillar.png drop-in hook, fallback ruins/pillar.png)
	var pil_tex := AssetStore.get_v2_zone_pillar_tex("shrine_f")
	if pil_tex != null:
		for ty in range(map_h):
			var rstr := str(rows[ty])
			for tx in range(mini(map_w, rstr.length())):
				if rstr.substr(tx, 1) == "P":
					var pf := Vector2((float(tx) + 0.5) * 16.0 + ox, (float(ty) + 0.9) * 16.0 + oy)
					drawables.append({"y": pf.y, "pos": pf - Vector2(24.0, 76.0), "size": Vector2(48.0, 80.0), "tex": pil_tex, "shadow": Rect2(pf.x - 10.0, pf.y - 7.0, 46.0, 18.0)})

	# 5. Centerpiece 2x2 Warm Ember altar at (15..16, 8..9) (shrine/altar.png drop-in hook, fallback ruins/altar.png)
	var altar_f := Vector2(16.0 * 16.0 + ox, 9.8 * 16.0 + oy)
	var altar_focus := altar_f - Vector2(0.0, 32.0)
	var altar_lit := GameState.flags.has("WARDEN")
	var altar_tex := AssetStore.get_v2_shrine_altar_tex(altar_lit)
	if high_fx and (GameState.flags.has("WARDEN") or not GameState.flags.has("EMBER")):
		var pulse := 0.86 + 0.14 * sin(anim_t * 5.2)
		var gcol := Color(1.0, 0.58, 0.18, 0.62 * pulse) if GameState.flags.has("WARDEN") else Color(0.56, 0.44, 0.92, 0.42 * pulse)
		var aglow := AssetStore.get_radial_glow_texture(gcol, "shrine_ember_glow" if GameState.flags.has("WARDEN") else "shrine_dim_glow")
		draw_texture_rect(aglow, Rect2(altar_focus - Vector2(54.0, 54.0), Vector2(108.0, 108.0)), false)
	if altar_tex != null:
		drawables.append({"y": altar_f.y, "pos": altar_f - Vector2(32.0, 60.0), "size": Vector2(64.0, 64.0), "tex": altar_tex, "shadow": Rect2(altar_f.x - 20.0, altar_f.y - 8.0, 60.0, 18.0)})
	last_portal_screen_pos = altar_focus

	_append_common_dungeon_entities_v2(drawables, ox, oy, high_fx)
	_append_party_v2(drawables, ox, oy, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)


func _draw_portal_hub_v2() -> void:
	## Cosmic Time Portal Hub with 3 glowing Past/Present/Future era pads and Turtle Town return waystone.
	const S := 2.0
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()

	draw_rect(Rect2(0.0, 0.0, 768.0, 432.0), Color("#110e24"))
	for ty in range(0, map_h):
		var gy := int(floorf(float(ty) / 2.0))
		for tx in range(0, map_w):
			var gx := int(floorf(float(tx) / 2.0))
			var ch := _tile_char(tx, ty)
			var wx := float(tx) * 16.0 + ox
			var wy := float(ty) * 16.0 + oy
			var src_rect := Rect2(float(posmod(tx, 2) * 16), float(posmod(ty, 2) * 16), 16.0, 16.0)
			if ch == "O":
				var winfo := AssetStore.get_v2_ch2_tile_variant("portal_hub", "wall", posmod(gx * 3 + gy * 7, 3))
				var wtex: Texture2D = winfo["tex"]
				if wtex != null:
					draw_texture_rect_region(wtex, Rect2(wx, wy, 16.0, 16.0), src_rect, Color.WHITE if bool(winfo["is_custom"]) else Color("#463973"))
			else:
				var finfo := AssetStore.get_v2_ch2_tile_variant("portal_hub", "floor", posmod(gx * 5 + gy * 11 + (gx ^ gy), 3))
				var ftex: Texture2D = finfo["tex"]
				if ftex != null:
					draw_texture_rect_region(ftex, Rect2(wx, wy, 16.0, 16.0), src_rect, Color.WHITE if bool(finfo["is_custom"]) else Color("#7064a6"))

	var xtex := AssetStore.get_v2_stone_x_pad_tex()
	var focus_center := Vector2.ZERO
	for pad in map_data.get("pads", []):
		var pid := str(pad.get("id", ""))
		var pr := _pad_rect_px(pad)
		var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
		if pid == "hub_exit_x":
			if xtex != null:
				draw_texture_rect(xtex, Rect2(center - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false)
		else:
			var era_idx := 0 if "past" in pid else (1 if "present" in pid else 2)
			var gcol := Color(0.95, 0.72, 0.25, 0.55) if era_idx == 0 else (Color(0.28, 0.92, 0.74, 0.55) if era_idx == 1 else Color(0.58, 0.34, 0.98, 0.58))
			if era_idx == 1:
				focus_center = center
			if high_fx:
				var pulse := 0.86 + 0.14 * sin(anim_t * 3.6)
				var glow := AssetStore.get_radial_glow_texture(Color(gcol.r, gcol.g, gcol.b, gcol.a * pulse), "hub_pad_" + pid)
				draw_texture_rect(glow, Rect2(center - Vector2(54.0, 54.0), Vector2(108.0, 108.0)), false)
			var pptex := AssetStore.get_v2_hub_era_pad_tex(era_idx)
			if pptex != null:
				draw_texture_rect(pptex, Rect2(center - Vector2(32.0, 32.0), Vector2(64.0, 64.0)), false)
	last_portal_screen_pos = focus_center

	var drawables: Array = []
	_append_common_dungeon_entities_v2(drawables, ox, oy, high_fx)
	_append_party_v2(drawables, ox, oy, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)


func _draw_classic() -> void:
	var flower_f := int(anim_t * 3.0) % 2
	var water_f := int(anim_t * 5.0) % 3
	var sparkle_f := int(anim_t * 4.0) % 2

	# Seamless 16:9 widescreen scenic extension + real SNES map tiles
	var min_tx := int(floorf(cam_offset.x / 8.0)) - 1
	var max_tx := int(ceilf((cam_offset.x + VIEW_W) / 8.0)) + 1
	var min_ty := int(floorf(cam_offset.y / 8.0)) - 1
	var max_ty := int(ceilf((cam_offset.y + VIEW_H) / 8.0)) + 1
	var use_sheet := (not asset_tiles.is_empty()) and (not asset_sheet.is_empty())
	for ty in range(min_ty, max_ty):
		for tx in range(min_tx, max_tx):
			var tex: Texture2D = null
			if use_sheet:
				var idx := asset_border_idx
				if tx >= 0 and ty >= 0 and tx < map_w and ty < map_h:
					var raw_ch := str(rows[ty]).substr(tx, 1)
					if GameState.map_id == "forest_b" and raw_ch == "V" and GameState.gate_open and asset_grass_idx >= 0:
						idx = asset_grass_idx
					else:
						idx = int(asset_tiles[ty][tx])
				else:
					idx = _wing_tile_idx(tx, ty)
				tex = AssetStore.get_map_sheet_tile(GameState.map_id, idx, asset_sheet, asset_cols)
			if tex == null:
				var ch := _tile_char(tx, ty)
				var af := water_f if ch == "~" else (flower_f if (ch == "," or ch == "Q") else 0)
				tex = AssetStore.get_tile(ch, af, GameState.map_id)
			draw_texture_rect(tex, Rect2(tx * 8.0 - cam_offset.x, ty * 8.0 - cam_offset.y, 8, 8), false)

	# Real pixel-art walk-on pads & road-exit signifiers (NO flat debug rectangles!)
	var pad_f := int(anim_t * 2.5) % 2
	var bob_x := 2.0 if (int(anim_t * 4.0) % 2 == 1) else 0.0
	for pad in map_data.get("pads", []):
		var pid := str(pad.get("id", ""))
		if not str(pad.get("when", "")).is_empty() and pid != "town_overworld_pad":
			continue # arrival/finale are invisible story triggers, not travel pads
		var kind := str(pad.get("kind", "pad"))
		var pr := _pad_rect_px(pad)
		var center := pr.position + pr.size * 0.5 - cam_offset
		if kind == "transition" and pid != "town_overworld_pad" and pid != "coast_exit_pad":
			var is_east := pr.position.x > float(map_w * 4)
			var atex := AssetStore.get_road_arrow_art(is_east, pad_f)
			var ax := center.x + (bob_x if is_east else -bob_x) - 7.0
			draw_texture_rect(atex, Rect2(ax, center.y - 6.0, 14, 12), false)
		elif kind == "ladder":
			var ltex := AssetStore.get_pad_art("ladder", pad_f)
			draw_texture_rect(ltex, Rect2(center.x - 10.0, center.y - 10.0, 20, 20), false)
		else:
			var art_kind := "portal" if ("portal" in pid) else "exit"
			var ptex := AssetStore.get_pad_art(art_kind, pad_f)
			draw_texture_rect(ptex, Rect2(center.x - 10.0, center.y - 10.0, 20, 20), false)

	# Mossback Woods unmistakable pixel-art Vine Gate (mossy stone posts + thick braided vines/blossoms)
	if GameState.map_id == "forest_b":
		var vg_tex := AssetStore.get_vine_gate_texture(GameState.gate_open, sparkle_f)
		draw_texture_rect(vg_tex, Rect2(Vector2(112.0, 68.0) - cam_offset, Vector2(24, 56)), false)

	# Signs
	var sign_tex := AssetStore.get_prop_sprite("sign", 0)
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 8.0, float(sign_obj["tile"][1]) * 8.0)
		draw_texture_rect(sign_tex, Rect2(sp - cam_offset, Vector2(16, 16)), false)

	# Turtle Town sparkle hint (qstate == 0)
	var spk_tex := AssetStore.get_prop_sprite("sparkle", sparkle_f)
	for spk in map_data.get("sparkles", []):
		if str(spk.get("show_when", "")) == "qstate==0" and GameState.qstate != 0:
			continue
		var pos := Vector2(float(spk["px"][0]), float(spk["px"][1]))
		draw_texture_rect(spk_tex, Rect2(pos - cam_offset, Vector2(16, 16)), false)

	# Mossback Woods sparkle clue (after quest Mossling is down, while qstate == 1)
	if GameState.map_id == "forest_b" and GameState.foe_down and GameState.qstate == 1 and map_data.has("clue_sparkle"):
		var cp: Array = map_data["clue_sparkle"]["px"]
		draw_texture_rect(spk_tex, Rect2(Vector2(float(cp[0]), float(cp[1])) - cam_offset, Vector2(16, 16)), false)

	# Chests
	for chest in map_data.get("chests", []):
		var cid := int(chest.get("id", 0))
		var ctex := AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(cid) else "chest_closed", 0)
		draw_texture_rect(ctex, Rect2(_entity_px(chest) - cam_offset, Vector2(16, 16)), false)

	# NPCs (sorted by y with hero/dog for clean depth; hide standing Waterys & Gamersnacks once joined!)
	var drawables: Array = []
	for npc in map_data.get("npcs", []):
		var ikind := str(npc.get("interaction", ""))
		if ikind == "waterys" and GameState.waterys_joined:
			continue
		if ikind == "gamersnacks" and GameState.gamersnacks_joined:
			continue
		var np := _entity_px(npc)
		var role := str(npc.get("sprite", "waterys"))
		if role == "crystal":
			var ctex := AssetStore.get_prop_sprite("crystal", int(anim_t * 3.0) % 2)
			drawables.append({"y": np.y, "pos": np, "size": Vector2(16, 16), "tex": ctex, "flip_h": false})
		else:
			var fi := AssetStore.get_character_frame(role, 0, 0)
			drawables.append({"y": np.y, "pos": np + Vector2(0, -16), "size": Vector2(16, 32), "tex": fi["tex"], "flip_h": fi["flip_h"]})

	# Story bosses in Classic mode (e.g. Gull Captain on Snackwreck Beach)
	if not in_battle:
		for boss in map_data.get("bosses", []):
			var bflag := str(boss.get("flag", ""))
			if not bflag.is_empty() and GameState.flags.has(bflag):
				continue
			var bp := _entity_px(boss)
			var bob := 2.0 if (int(anim_t * 4.0) % 2 == 1) else 0.0
			var btex := AssetStore.get_prop_sprite(str(boss.get("enemy", "captain")), int(anim_t * 4.0) % 2)
			drawables.append({"y": bp.y, "pos": Vector2(bp.x - 4.0, bp.y - 8.0 + bob), "size": Vector2(24, 24), "tex": btex, "flip_h": false})

	# Two-headed Drazkul in Shellstone Ruins finale courtyard (classic mode parity with v2!)
	if GameState.map_id == "ruins_c" and GameState.qstate >= 2:
		var draz_f := (int(anim_t * 3.5) % 2) if paused else 0
		var draz_tex := AssetStore.get_classic_drazkul_sprite(draz_f)
		drawables.append({"y": 84.0, "pos": Vector2(192.0 - 16.0, 84.0 - 38.0), "size": Vector2(32, 40), "tex": draz_tex, "flip_h": false})
		if GameState.qstate == 3:
			var cd_tex := AssetStore.get_classic_dog_sprite(0)
			drawables.append({"y": 102.0, "pos": Vector2(184.0, 90.0), "size": Vector2(16, 16), "tex": cd_tex, "flip_h": false})

	# Quest Mossling (visible when gate_open && !foe_down, not hidden if in battle)
	if GameState.map_id == "forest_b" and GameState.gate_open and not GameState.foe_down and not in_battle and map_data.has("quest_foe"):
		var qp: Array = map_data["quest_foe"]["px"]
		var bob := 1.0 if (int(anim_t * 4.0) % 2 == 1) else 0.0
		var mtex := AssetStore.get_prop_sprite("mossling", int(anim_t * 4.0) % 2)
		drawables.append({"y": float(qp[1]), "pos": Vector2(float(qp[0]), float(qp[1]) + bob), "size": Vector2(16, 16), "tex": mtex, "flip_h": false})

	# Patrolling field foes
	if not in_battle:
		for foe in map_data.get("foes", []):
			var slot := int(foe.get("slot", 0))
			if _cave_foe_cleared(foe):
				continue
			if run_cool > 0.0 and int(anim_t * 16.0) % 2 == 0:
				continue
			var fp := _foe_patrol_pos(foe)
			var ftex := AssetStore.get_prop_sprite(str(foe.get("enemy", "mossling")), int(anim_t * 4.0) % 2)
			drawables.append({"y": fp.y, "pos": fp, "size": Vector2(16, 16), "tex": ftex, "flip_h": false})

	# Party snake in Classic mode (Waterys -> Gamersnacks -> Coldmountain -> Hero)
	if not in_battle:
		var slot_k := 1
		if GameState.waterys_joined:
			var widx := mini(GameState.trail.size() - 1, 6 * slot_k)
			var wpos := GameState.trail[widx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)
			var wframe := (int(anim_t * 7.0) % 2) if moving else 0
			var wfi := AssetStore.get_character_frame("waterys", GameState.face, wframe)
			drawables.append({"y": wpos.y - 0.6, "pos": Vector2(wpos.x, wpos.y - 16.0), "size": Vector2(16, 32), "tex": wfi["tex"]})
			slot_k += 1
		if GameState.gamersnacks_joined:
			var gidx := mini(GameState.trail.size() - 1, 6 * slot_k)
			var gpos := GameState.trail[gidx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)
			var gframe := (int(anim_t * 7.0) % 2) if moving else 0
			var gfi := AssetStore.get_character_frame("gamer", GameState.face, gframe)
			drawables.append({"y": gpos.y - 0.55, "pos": Vector2(gpos.x, gpos.y - 16.0), "size": Vector2(16, 32), "tex": gfi["tex"]})
			slot_k += 1
		if GameState.dog_shown() and not (GameState.map_id == "ruins_c" and GameState.qstate == 3):
			var idx := mini(GameState.trail.size() - 1, 6 * slot_k + 2)
			var dpos := GameState.trail[idx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)
			var dframe := (int(anim_t * 7.0) % 2) if moving else 0
			var dtex := AssetStore.get_classic_dog_sprite(dframe)
			if GameState.face == 2:
				dtex = AssetStore.get_flipped(dtex)
			drawables.append({"y": dpos.y - 0.5, "pos": dpos, "size": Vector2(16, 16), "tex": dtex})
		var role := str(DataStore.get_class_data(GameState.hero_class).get("key", "mage"))
		var step := (int(anim_t * 7.0) % 2) if moving else 0
		var hfi := AssetStore.get_character_frame(role, GameState.face, step)
		drawables.append({"y": GameState.py, "pos": Vector2(GameState.px, GameState.py - 16.0), "size": Vector2(16, 32), "tex": hfi["tex"]})

	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		var sz: Vector2 = d["size"]
		var dp: Vector2 = d["pos"] - cam_offset
		draw_texture_rect(d["tex"], Rect2(dp, sz), false)


func overworld_label_lines(label: String) -> Array[String]:
	var lines: Array[String] = []
	var line := ""
	for word in label.split(" ", false):
		var candidate := word if line.is_empty() else line + " " + word
		if not line.is_empty() and ThemeDB.fallback_font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > 136.0:
			lines.append(line)
			line = word
		else:
			line = candidate
	lines.append(line)
	return lines


func overworld_label_rect(pad: Dictionary) -> Rect2:
	var lines := overworld_label_lines(str(pad.get("label", "")))
	var width := 0.0
	for line in lines:
		width = maxf(width, ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	var center := _pad_rect_px(pad).get_center() * 2.0
	var size := Vector2(width + 8.0, lines.size() * 14.0 + 4.0)
	return Rect2(center - Vector2(size.x / 2.0, 18.0 + size.y), size)


func _draw_overworld_v2() -> void:
	var offset := -cam_offset * 2.0
	var first_x := int(floorf(cam_offset.x / 8.0)) - 1
	var first_y := int(floorf(cam_offset.y / 8.0)) - 1
	for ty in range(first_y, first_y + 30):
		for tx in range(first_x, first_x + 51):
			var ch := _tile_char(tx, ty)
			var variant := posmod((tx / 2) * 5 + (ty / 2) * 7, 3)
			var tex: Texture2D
			var terrain := "water" if ch == "~" else ("path" if ch == "=" else ("sand" if ch == "s" else "grass"))
			var future := GameState.map_id == "ow_future"
			var past := GameState.map_id == "ow_past"
			var prefix := "future/overworld/" if future else ("past/overworld/" if past else "overworld/")
			if past and terrain=="grass": terrain="ground"
			if future:
				terrain = "water" if ch == "I" else ("path" if ch == "m" else "ground")
			tex = AssetStore.get_present_terrain(prefix + terrain + "-variants.png", variant)
			var pos := Vector2(tx * 16, ty * 16) + offset
			if tex != null:
				draw_texture_rect_region(tex, Rect2(pos, Vector2(16, 16)), Rect2(posmod(tx, 2) * 16, posmod(ty, 2) * 16, 16, 16))
			if tex == null:
				draw_rect(Rect2(pos, Vector2(16,16)), Color("9bbdce") if ch == "I" else (Color("4c606f") if ch == "L" else (Color("9faeb9") if ch == "m" else Color("d9e5ec"))))
			# Solid source metal fence stays visible even after ground art loads.
			if future and ch == "L":
				draw_rect(Rect2(pos, Vector2(16,16)),Color("4c606f"))
			if ch in ["T", "M", "f", "p"]:
				var overlay := AssetStore.get_v2_tex(prefix + ("mountain.png" if ch == "M" else ("tree.png" if future or past else "forest.png")))
				if overlay != null:
					draw_texture_rect(overlay, Rect2(pos + Vector2(-8, -12), Vector2(32, 32)), false)
				else:
					draw_rect(Rect2(pos + Vector2(2,2), Vector2(12,12)), Color("536e7b"))
	if GameState.map_id in ["ow_past", "ow_future"]:
		ERA_SCENERY.draw_edges(self, offset, true)
	for pad in map_data.get("pads", []):
		var rect := _pad_rect_px(pad)
		var center := rect.get_center() * 2.0 + offset
		var icon := AssetStore.get_present_terrain(str(map_data.get("era","present"))+"/overworld/entrances.png" if GameState.map_id in ["ow_future","ow_past"] else "overworld/entrances.png", int(pad.get("icon", 0)), 8 if GameState.map_id in ["ow_future","ow_past"] else 7)
		if icon == null:
			icon = AssetStore.get_v2_tex("objects/exit-pad.png")
		if icon == null:
			icon = AssetStore.get_pad_art("exit", 0)
		draw_texture_rect(icon, Rect2(center - Vector2(16, 16), Vector2(32, 32)), false)
		var label_rect := overworld_label_rect(pad)
		label_rect.position += offset
		draw_rect(label_rect, Color(0.04, 0.07, 0.10, 0.88))
		var label_lines := overworld_label_lines(str(pad.get("label", "")))
		for i in range(label_lines.size()):
			draw_string(ThemeDB.fallback_font, label_rect.position + Vector2(4, 13 + i * 14), label_lines[i], HORIZONTAL_ALIGNMENT_CENTER, label_rect.size.x - 8, 12, Color.WHITE)
	var drawables: Array = []
	_append_party_v2(drawables, offset.x, offset.y, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for entry in drawables:
		if entry.get("tex") != null:
			draw_texture_rect(entry["tex"], Rect2(entry["pos"], entry["size"]), false)


func _draw_tea_house_v2() -> void:
	var offset := -cam_offset * 2.0
	draw_rect(Rect2(0, 0, 768, 432), Color("#201c29"))
	for ty in range(map_h):
		for tx in range(map_w):
			var ch := _tile_char(tx, ty)
			if ch == "O":
				continue
			var pos := Vector2(tx * 16, ty * 16) + offset
			var wall := ch == "H"
			var gx := tx / 2
			var gy := ty / 2
			var tex := AssetStore.get_present_terrain("house/wall-variants.png" if wall else "house/floor-variants.png", posmod(gx * 5 + gy * 7, 3))
			if tex != null:
				draw_texture_rect_region(tex, Rect2(pos, Vector2(16, 16)), Rect2(posmod(tx, 2) * 16, posmod(ty, 2) * 16, 16, 16))
			else:
				draw_rect(Rect2(pos, Vector2(16, 16)), Color("#785b48") if wall else Color("#c49a70"))
				draw_line(pos, pos + Vector2(16, 0), Color("#96714e"))
	var threshold := AssetStore.get_v2_tex("house/exit-threshold.png")
	if threshold != null:
		var frame := 0
		for pad in map_data.get("pads", []):
			if str(pad.get("id", "")) == "tea_house_exit" and _pad_rect_px(pad).intersects(_hero_feet_rect()):
				frame = 1
		# One threshold spans source X tiles[15,19]/[16,19], under actors.
		draw_texture_rect_region(threshold, Rect2(Vector2(240, 304) + offset, Vector2(32, 16)), Rect2(frame * 32, 0, 32, 16))
	var drawables: Array = []
	for tx in range(12, 20, 2):
		var frame := 0 if tx == 12 else (2 if tx == 18 else 1)
		var counter := AssetStore.get_present_terrain("house/counter.png", frame)
		drawables.append({"y": 192.0 + offset.y, "pos": Vector2(tx * 16, 160) + offset, "size": Vector2(32, 32), "tex": counter})
	_append_common_dungeon_entities_v2(drawables, offset.x, offset.y, SettingsManager.high_quality())
	_append_party_v2(drawables, offset.x, offset.y, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for entry in drawables:
		if entry.get("tex") != null:
			draw_texture_rect(entry["tex"], Rect2(entry["pos"], entry["size"]), false)


func _prologue_road_cell(gx: int, gy: int) -> bool:
	if GameState.map_id == "forest_b":
		return gy == 5
	if GameState.map_id == "ruins_c":
		return gy == 5 and gx <= 3
	for dy in range(2):
		for dx in range(2):
			if _is_v2_path_tile(gx * 2 + dx, gy * 2 + dy):
				return true
	return false


func _draw_prologue_paths(offset: Vector2) -> void:
	var sheet := AssetStore.get_v2_tex("terrain/prologue-road.png")
	if sheet == null:
		return
	var first := int(floorf(cam_offset.x / 16.0)) - 1
	for gy in range(14):
		for gx in range(first, first + 26):
			if not _prologue_road_cell(gx, gy):
				continue
			var mask := 0
			if _prologue_road_cell(gx, gy - 1): mask |= 1
			if _prologue_road_cell(gx + 1, gy): mask |= 2
			if _prologue_road_cell(gx, gy + 1): mask |= 4
			if _prologue_road_cell(gx - 1, gy): mask |= 8
			draw_texture_rect_region(sheet, Rect2(Vector2(gx * 32, gy * 32) + offset, Vector2(32, 32)), Rect2((mask % 4) * 32, (mask / 4) * 32, 32, 32))


func _draw_prologue_exits(offset: Vector2) -> void:
	var sheet := AssetStore.get_v2_tex("objects/prologue-road-exit.png")
	if sheet == null:
		return
	for pad in map_data.get("pads", []):
		var id := str(pad.get("id", ""))
		if "road" not in id and id != "ruins_west_exit":
			continue
		var rect := _pad_rect_px(pad)
		var frame := 1 if rect.intersects(_hero_feet_rect()) else 0
		var foot := rect.get_center() * 2.0 + offset
		draw_texture_rect_region(sheet, Rect2(foot - Vector2(24, 40), Vector2(48, 48)), Rect2(frame * 48, 0, 48, 48))


func _talk_future(who: String) -> void:
	# Source main.c:1052-1084; preserve first-true priority and post-dialogue rewards.
	var f := GameState.flags
	var scene := ""
	var action := ""
	match who:
		"pipold":
			if not f.has("PIP_MET"):
				trigger_scenes.emit(["pip_intro", "pip_intro2"], "future_flag:PIP_MET")
				return
			if not f.has("OVERSEER"): scene = "pip_wait1"
			elif not f.has("HEARTH"): scene = "pip_coil"
			elif not f.has("RECORDS") and not f.has("HRSHADE"): scene = "pip_q2"
			elif not f.has("HRSHADE"): scene = "pip_q3"
			elif not f.has("PIP_CARD"):
				scene = "pip_card"; action = "future_flag:PIP_CARD"
			elif not f.has("EXEC"): scene = "pip_tower"
			else: scene = "pip_after"
		"nell", "tilly":
			var flag := "NELL_MET" if who == "nell" else "TILLY_MET"
			if not f.has(flag):
				f[flag] = true
				scene = who + "_hello"
			action = who + "_main"
		"brindleold":
			if not f.has("HEARTH"): scene = "brindle_cold"
			elif not f.has("BRINDLE"):
				scene = "brindle_gift"; action = "future_flag:BRINDLE"
			else: scene = "brindle_end" if f.has("EXEC") else "brindle_after"
		"hearth":
			if f.has("HEARTH"): scene = "hearth_warm"
			elif f.has("OVERSEER"):
				scene = "hearth_fix"; action = "future_flag:HEARTH"
			else: scene = "hearth_cold"
		"dot":
			scene = "dot_" + str(3 if f.has("EXEC") else (2 if f.has("HRSHADE") else (1 if f.has("HEARTH") else 0)))
		"gus":
			scene = "gus_" + str(4 if f.has("EXEC") else (3 if f.has("HRSHADE") else (2 if f.has("GOLEM") else (1 if f.has("OVERSEER") else 0))))
		"wade":
			if not f.has("WADE"):
				scene="wade_gift";action="future_flag:WADE"
			else: scene="wade_"+str(3 if f.has("EXEC") else (2 if f.has("HRSHADE") else (1 if f.has("HEARTH") else 0)))
		"deskbot":
			scene="deskbot_"+str(2 if f.has("EXEC") else (1 if f.has("GATE1") else 0))
		"switch_a", "switch_b":
			var flag := "SW_A" if who=="switch_a" else "SW_B"
			scene="lever_done" if f.has(flag) else ("lever_a" if who=="switch_a" else "lever_b")
			if not f.has(flag): action="future_flag:"+flag
		"note": scene="note_read"
		"terminal":
			scene="pw_done" if f.has("PASSWORD") else "terminal_hello"
			if not f.has("PASSWORD"): action="terminal_main"
		"records":
			scene = "records_again" if f.has("RECORDS") else "records_read"
			if not f.has("RECORDS"): action = "future_records"
		"speaker":
			scene = "speaker_off" if f.has("EXEC") else "speaker_" + str(_speaker_index % 8)
			_speaker_index += 1
	trigger_scenes.emit([] if scene.is_empty() else [scene], action)


func _draw_era_local_v2() -> void:
	# Source collision grid is unchanged; delivered art is drawn over its visual floor.
	var offset := -cam_offset * 2.0
	var era := str(map_data.get("era","future"))
	var colors := {"n": Color("dce9ed"), "k": Color("d1e1e7"), "I": Color("91adbe"), "f": Color("405d69"), "H": Color("667e91"), "R": Color("526877"), "D": Color("594732"), "m": Color("b0bcc5"), "w": Color("b89466"), "C": Color("69513a"), "O": Color("26303b"), "X": Color("dfba73")}
	for ty in range(int(cam_offset.y / 8) - 1, int(cam_offset.y / 8) + 29):
		for tx in range(int(cam_offset.x / 8) - 1, int(cam_offset.x / 8) + 50):
			var ch := _tile_char(tx, ty)
			var pos := Vector2(tx * 16, ty * 16) + offset
			draw_rect(Rect2(pos, Vector2(16,16)), colors.get(ch, Color("c0d0d7")))
			var folder := str({"hollow_b2":"past/hollow/","hollow_b3":"past/hollow/","past_cave":"past/cave/","deep_hollow":"past/hollow/","past_shrine":"past/shrine/","past_temple":"past/temple/","past_cove":"past/cove/","old_forest":"past/forest/","village_a":"past/village/","warming_hut":"future/hut/","frozen_forest":"future/forest/","buried_ruins":"future/ruins/","ice_cave":"future/cave/","snowstorm_tower":"future/tower/","tower_2f":"future/tower/","tower_3f":"future/tower/","boardroom":"future/tower/","locked_shrine":"future/shrine/","frozen_coast":"future/coast/"}.get(GameState.map_id,"future/town/"))
			var terrain := "ground" if GameState.map_id in ["old_forest","village_a","frozen_town","frozen_forest"] else "floor"
			if ch in ["H","L","O"]: terrain="wall"
			elif ch=="y": terrain="carpet"
			elif ch=="R": terrain="roof"
			elif ch in ["m","k","s","."] and GameState.map_id in ["old_forest","village_a","frozen_town","frozen_forest"]: terrain="path"
			if GameState.map_id=="hollow_b3" and terrain=="floor": terrain="roots-floor"
			if GameState.map_id=="past_cove": terrain="deck" if ch=="w" else "sand"
			if GameState.map_id=="frozen_coast": terrain="ice" if ch=="I" else "sand"
			var tex := AssetStore.get_present_terrain(folder+terrain+"-variants.png",posmod((tx/2)*5+(ty/2)*7,3))
			if ch=="~": tex=AssetStore.get_present_terrain(era+"/overworld/water-variants.png",int(anim_t*3)%3)
			tex = ERA_SCENERY.ground_texture(self, ch, tx, ty, tex)
			if tex!=null:
				draw_texture_rect_region(tex,Rect2(pos,Vector2(16,16)),Rect2(posmod(tx,2)*16,posmod(ty,2)*16,16,16))
			var module := ""
			if era=="future":
				module=str({"I":"ice-block","L":"metal-block","d":"desk","C":"desk","S":"cabinet"}.get(ch,""))
			elif ch=="F": module="rail"
			if not module.is_empty():
				var block := AssetStore.get_contract_frame(era+"/"+module+".png")
				if block!=null: draw_texture_rect_region(block,Rect2(pos,Vector2(16,16)),Rect2(posmod(tx,2)*16,posmod(ty,2)*16,16,16))

	ERA_SCENERY.draw_edges(self, offset)
	ERA_SCENERY.draw_ground_details(self, offset)
	var drawables: Array = []
	ERA_SCENERY.append_scenery(self, drawables, offset)
	for prop in map_data.get("visual_props",[]):
		if GameState.map_id in ERA_SCENERY.TOWNS and str(prop.file).ends_with("/door.png"): continue
		var state := int(GameState.flags.has(str(prop.flag))) if not str(prop.flag).is_empty() else int(prop.get("state",0))
		_append_contract_prop(drawables,str(prop.file),Vector2(prop.foot_px[0],prop.foot_px[1])*2+offset,state)
	for npc in map_data.get("npcs", []):
		var role := str(npc.sprite)
		var foot := _entity_px(npc)*2+offset+Vector2(16,30)
		var props := {"site0":"mural","shrine_stone":"stone","switch_a":"lever","switch_b":"lever"}
		var prop_role := str(props.get(role,role))
		var state := 0
		if role=="hearth": state=int(GameState.flags.has("HEARTH"))
		elif role=="spring": state=int(GameState.flags.has("THORNHORN"))
		elif role=="firepit": state=int(anim_t*4)%2
		elif role=="switch_a": state=int(GameState.flags.has("SW_A"))
		elif role=="switch_b": state=int(GameState.flags.has("SW_B"))
		if _append_contract_prop(drawables,era+"/"+prop_role+".png",foot,state): continue
		if role=="crystal":
			var crystal := AssetStore.get_v2_save_crystal_tex(int(anim_t*4)%2)
			drawables.append({"y":foot.y,"pos":foot-Vector2(16,36),"size":Vector2(32,40),"tex":crystal})
			continue
		var tex := AssetStore.get_v2_char_frame(role,0,0,false)
		if tex!=null: drawables.append({"y":foot.y,"pos":foot-Vector2(24,60),"size":Vector2(48,64),"tex":tex})
	for sign_obj in map_data.get("signs", []):
		_append_contract_prop(drawables,era+"/sign.png",Vector2(sign_obj.tile[0]*16+8,sign_obj.tile[1]*16+16)+offset)
	for chest in map_data.get("chests", []):
		var pos := _entity_px(chest) * 2 + offset
		draw_texture_rect(AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(int(chest.id)) else "chest_closed",0),Rect2(pos,Vector2(32,32)),false)
	# Source field foes and bosses remain visible with labelled silhouettes until art arrives.
	var enemies: Array = []
	for foe in map_data.get("foes", []):
		if not GameState.foes_dead.has(int(foe.slot)):
			enemies.append({"key": str(foe.enemy), "pos": _foe_patrol_pos(foe)})
	for boss in map_data.get("bosses", []):
		if not GameState.flags.has(str(boss.flag)):
			enemies.append({"key": str(boss.enemy), "pos": _entity_px(boss)})
	for enemy in enemies:
		var foot: Vector2 = enemy.pos * 2 + offset + Vector2(16,30)
		var tex := AssetStore.get_v2_foe_frame(enemy.key, int(anim_t*3)%2)
		if tex != null:
			var meta := AssetStore.get_v2_asset_meta("enemies/"+str(enemy.key)+".png")
			var anchor: Array = meta.get("anchor",[tex.get_width()/2,tex.get_height()-4])
			drawables.append({"y":foot.y,"pos":foot-Vector2(anchor[0],anchor[1]),"size":tex.get_size(),"tex":tex})
		else:
			draw_circle(foot-Vector2(0,12),12,Color("86495b"))
			draw_string(ThemeDB.fallback_font,foot-Vector2(28,30),enemy.key,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color.BLACK)
	_append_party_v2(drawables,offset.x,offset.y,false)
	drawables.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a.y)<float(b.y))
	for entry in drawables:
		if entry.get("era_building", false): ERA_SCENERY.draw_frozen_house(self, entry.pos)
		elif entry.get("tex") != null: draw_texture_rect(entry.tex,Rect2(entry.pos,entry.size),false)


func _talk_past(who: String) -> void:
	var f := GameState.flags
	var shards := int(f.has("THORNHORN"))+int(f.has("GRUDGE"))+int(f.has("WRAITH"))
	var scene := ""
	var action := ""
	match who:
		"rowan":
			if not f.has("SITE0"): scene="rowan_early"
			elif not f.has("ROWAN_MET"):
				trigger_scenes.emit(["rowan_intro","rowan_intro2"],"past_flag:ROWAN_MET")
				return
			elif f.has("FOUNDER"): scene="rowan_after"
			elif f.has("CONTRACT"): scene="rowan_go"
			elif shards==3:
				scene="rowan_contract";action="past_flag:CONTRACT"
			else:
				scene="rowan_wait";action="past_shards"
		"fenna", "moss":
			var flag := "FENNA_MET" if who=="fenna" else "MOSS_MET"
			if not f.has(flag):
				f[flag]=true;scene=who+"_hello"
			action=who+"_main"
		"bram":
			if not f.has("THORNHORN"): scene="bram_0"
			elif not f.has("BRAM"):
				scene="bram_teach";action="past_flag:BRAM"
			else: scene="bram_after"
		"wren": scene="wren_"+str(2 if f.has("FOUNDER") else (1 if shards>0 else 0))
		"tamsin": scene="tamsin_1" if f.has("GRUDGE") else "tamsin_0"
		"riddle":
			scene="riddle_done" if f.has("RIDDLE") else "riddle_hello"
			if not f.has("RIDDLE"): action="riddle_main"
		"site0":
			scene="site0_again" if f.has("SITE0") else "site0"
			if not f.has("SITE0"): action="past_flag:SITE0"
		"shrine_stone": scene="shrine_stone"
		"ysolde":
			if not f.has("KEEPER_MET"):
				scene="ysolde_hello";action="past_flag:KEEPER_MET"
			else: scene="ysolde_after" if f.has("WRAITH") else "ysolde_wait"
		"stance":
			if f.has("DAWN"): scene="stance_again"
			elif f.has("SUNDER"):
				scene="stance";action="past_flag:DAWN"
			else: scene="stance_no"
		"shiplog":
			if not f.has("GRUDGE"): scene="shiplog_locked"
			elif not f.has("LOG"):
				scene="shiplog";action="past_flag:LOG"
			else: scene="shiplog_again"
		"paws": scene="paws"
		"spring": scene="spring_flow" if f.has("THORNHORN") else "spring_frozen"
		"statue", "firepit": scene=who
	trigger_scenes.emit([] if scene.is_empty() else [scene],action)


func _append_contract_prop(drawables: Array, file: String, foot: Vector2, state: int = 0) -> bool:
	var tex := AssetStore.get_contract_frame(file,state)
	if tex==null: return false
	var meta := AssetStore.get_v2_asset_meta(file)
	var anchor: Array=meta.get("anchor",[tex.get_width()/2,tex.get_height()])
	drawables.append({"y":foot.y,"pos":foot-Vector2(anchor[0],anchor[1]),"size":tex.get_size(),"tex":tex})
	return true
