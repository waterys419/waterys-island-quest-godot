class_name WorldView
extends Node2D
## Renders Turtle Town and Mossback Woods (Mossback Woods) with seamless 16:9 widescreen framing,
## SNES-faithful pixel movement/corner-sliding, Coldmountain follower, NPCs, vine gate,
## quest Mossling, chests, signs, sparkle clue, and data-driven map transitions.

signal trigger_scenes(scene_ids: Array, action_tag: String)
signal trigger_dynamic(speaker: String, lines: Array, action_tag: String)
signal challenge(boss_id: String)
signal start_battle(enemy_key: String, slot: int, enemy_pos: Vector2, group_keys: Array)
signal open_start_menu
signal open_travel_menu
signal debug_room_action(action: String) # Debug Room: "fight" (dummy) or "leave" (exit portal)

const MOONPAW = preload("res://scripts/moonpaw.gd")
const ERA_SCENERY = preload("res://scripts/era_scenery.gd")

const GATE_FLAGS := {"hollow_b2":{"G":"RIDDLE","J":"ROOTGATE"},"deep_hollow":{"E":"EXEC","G":"CDOOR"},"snowstorm_tower":{"G":"GATE1"},"tower_2f":{"G":"SW_A","J":"SW_B"},"tower_3f":{"G":"PASSWORD"},"locked_shrine":{"G":"LOCKED_SHRINE_OPEN"}}

const VIEW_W := 384.0
const VIEW_H := 216.0
const WALK_SPEED := 112.0 # ~2 px per SNES 60Hz frame, crisp and responsive

var _terrain_tiles: Dictionary = {}
var _geometry_key := 0
var _geometry_valid := false
var _pillar_cells: Array[Vector2i] = []
var _cave_minimap: ImageTexture
var _map_image: Image
const DungeonFog = preload("res://scripts/dungeon_fog.gd")
const WATER := preload("res://scripts/water_tiles.gd")
var _fog: DungeonFog

const DungeonTerrain = preload("res://scripts/dungeon_terrain.gd")
var _terrain: DungeonTerrain
var cave_water: Sprite2D
var map_data: Dictionary = {}
var floor_title := preload("res://scripts/floor_title.gd").new()
var _passage := Rect2i()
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
var secret = preload("res://scripts/secret_island.gd").new()
var gear_floor := preload("res://scripts/gearworks_floor.gd").new()
var spire_room := preload("res://scripts/spire_room.gd").new()
var lens := preload("res://scripts/horizon_lens.gd").new()
var moss = preload("res://scripts/mossback.gd").new() # Mossback Woods rhythms (breathing, heartbeat, tremors)
## Dungeon floor changes fade through black so the map load happens off screen. Off under the headless
## display (tests stay instant) and with TB_NO_FADE=1; fade_mode 1 forces it on, -1 forces it off.
const FADE_OUT := 0.15
const FADE_IN := 0.2
static var fade_mode := 0
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _fade_phase := 0 # 0 none, 1 darkening, 2 black (load next frame), 3 brightening
var _fade_t := 0.0
var _fade_go := Callable()
var run_cool: float = 0.0
var _latched_pads: Dictionary = {} # pad_id -> true until hero walks completely clear of the pad rect
var paused: bool = false
# Last frame the world was paused (dialogue/menu). The Confirm press that closes a box must not also interact.
var _paused_frame: int = -10
var in_battle: bool = false
var king_bat_bowing := false
var king_exit_time := -1.0
var king_exit_start := Vector2.ZERO
var king_exit_action := ""
var moonpaw_wake_t := -1.0
var moonpaw_snore_t := 0.0
var moonpaw_stir_t := 0.0
var era_render_audit_enabled:=false
var era_render_audit:Dictionary={}
const ERA_RENDER=preload("res://scripts/era_render_rules.gd")

var last_portal_screen_pos: Vector2 = Vector2.ZERO
var _mine_checked: bool = false
var _speaker_index: int = 0
var ambient: AmbientLayer # clouds, birds and water life on outdoor maps (scripts/ambient_layer.gd)


func _ready() -> void:
	if has_node("/root/SettingsManager"):
		SettingsManager.settings_changed.connect(queue_redraw)
	ambient = AmbientLayer.new()
	add_child(ambient)


func _use_v2_world() -> bool:
	return (map_data.get("indoor",false) or map_data.has("spire_floor") or map_data.has("mossback_floor") or GameState.map_id in ["town_a", "smithy", "pip_house", "forest_b", "ruins_c", "coast_g", "cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "shrine_f", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths", "portal_hub", "ow_present", "tea_house", "ow_future", "ow_past", "hollow_b2", "hollow_b3", "past_cave", "deep_hollow", "past_shrine", "past_temple", "past_cove", "old_forest", "village_a", "frozen_town", "warming_hut", "frozen_forest", "buried_ruins", "ice_cave", "snowstorm_tower", "tower_2f", "tower_3f", "boardroom", "locked_shrine", "locked_shrine_b1", "locked_shrine_b2", "locked_shrine_b3", "locked_shrine_b4", "frozen_coast"]) and SettingsManager.art_style == "v2" and AssetStore.has_art_v2


func _use_v2_town() -> bool:
	return GameState.map_id == "town_a" and SettingsManager.art_style == "v2" and AssetStore.has_art_v2


# Keep quest data intact for relocation. Both renderers and contact checks use
# this same view, including on a return from the Debug Room.
func _playable_map(mid: String) -> Dictionary:
	var source := DataStore.get_map(mid)
	if GameState.coldmountain_enabled or source.is_empty() or mid not in ["forest_b","ruins_c"]:
		return source
	var room := source.duplicate(true)
	match mid:
		"forest_b":
			room.erase("quest_foe")
			room.erase("clue_sparkle")
			for pad in room.pads:
				if pad.id == "forest_east_road":
					pad.erase("when")
					pad.erase("locked_scene")
		"ruins_c":
			room.pads = room.pads.filter(func(p): return p.id not in ["ruins_arrival","ruins_finale"])
	return room


func load_map(new_map_id: String, spawn_px: Vector2 = Vector2(-1, -1)) -> void:
	_end_fade()
	king_bat_bowing = false
	king_exit_time = -1.0
	king_exit_action = ""
	moonpaw_wake_t = -1.0
	moonpaw_snore_t = 0.0
	moonpaw_stir_t = 0.0
	if map_data.get("id", "") != new_map_id:
		floor_title.elapsed = 0.0
	map_data = _playable_map(new_map_id)
	if map_data.is_empty():
		push_error("WorldView: unknown map %s" % new_map_id)
		return
	GameState.map_id = new_map_id
	GameState.foes_dead.clear()
	_mine_checked = false
	_bind_map_tiles()
	if map_data.has("spire_floor"):
		# Flee immunity and its all-foes blink belong to the previous room.
		run_cool = 0.0
		if spawn_px == Vector2(-1, -1) and new_map_id.begins_with("spire_f"):
			var arrival: Array = map_data.spawn_px
			spawn_px = Vector2(arrival[0], arrival[1])
		# An old position can be inside a new wall or stranded beyond a closed gate.
		# Re-enter a revised layout once. Keep permanent keys, chests and boss flags.
		var revision := int(map_data.get("spire_layout_revision", 0))
		var fresh := revision > 0 and int(GameState.spire.get_room_state(new_map_id).get("layout_revision", 0)) < revision
		if fresh:
			GameState.spire.clear_room_state(new_map_id)
		spire_room.load_from_map(new_map_id, map_data)
		if fresh:
			spawn_px = spire_room.cell_center_px(spire_room.entry_at)
			spire_room.persist_room_state()

	if spawn_px.x >= 0.0 and spawn_px.y >= 0.0:
		GameState.px = spawn_px.x
		GameState.py = spawn_px.y
	if map_data.has("spawn_face") and spawn_px == Vector2(float(map_data.get("spawn_px", [-1, -1])[0]), float(map_data.get("spawn_px", [-1, -1])[1])):
		GameState.face = int(map_data["spawn_face"])
	if new_map_id.begins_with("spire_f") and not can_stand(GameState.px, GameState.py):
		# Recover an invalid save at the nearest clear cell in the restored era.
		var origin := Vector2(GameState.px, GameState.py)
		var best := INF
		var nearest := Vector2(map_data.spawn_px[0], map_data.spawn_px[1])
		for y in range(1, map_h / spire_room.cell_scale - 1):
			for x in range(1, map_w / spire_room.cell_scale - 1):
				var point := spire_room.cell_center_px(Vector2i(x, y))
				var distance := point.distance_squared_to(origin)
				if distance < best and can_stand(point.x, point.y):
					best = distance
					nearest = point
		GameState.px = nearest.x
		GameState.py = nearest.y
	# The new cottage covers formerly open grass.
	if new_map_id == "town_a" and _hero_feet_rect().intersects(Rect2(56,152,40,24)) and not can_stand(GameState.px,GameState.py):
		GameState.px = 68
		GameState.py = 171
	# Saves from before the source crystal relocation can overlap its new feet.
	if GameState.map_id == "mine_e" and not can_stand(GameState.px, GameState.py):
		GameState.px = 28.0
		GameState.py = 95.0
	# The expanded cave retains its old map ID. Move only invalid old-save
	# positions to this floor's safe arrival; retain quest/inventory flags.
	if (new_map_id == "ruins_c" or map_data.has("cave_floor") or map_data.has("shrine_floor") or map_data.has("mine_floor") or map_data.has("mossback_floor")) and not can_stand(GameState.px, GameState.py):
		var safe: Array = map_data["spawn_px"]
		GameState.px = float(safe[0])
		GameState.py = float(safe[1])
	_rescue_if_trapped_in_forest()
	GameState.reset_trail()
	gear_floor.regroup()
	if map_data.has("spire_floor"):
		gear_floor.arrive(self)
	_latch_overlapping_pads()
	if map_data.has("mossback_floor"):
		moss.enter(self)
	_update_camera()
	AudioManager.play_music(str(map_data.get("song", "town")))
	secret.setup(self)
	if is_instance_valid(ambient):
		ambient.configure(new_map_id, map_data, rows)
	queue_redraw()


func _bind_map_tiles() -> void:
	## Tiles, geometry, cave water and the SNES asset sheet for map_data (no gameplay side effects).
	rows = map_data.get("rows", [])
	var passage: Array = map_data.get("passage", [0,0,0,0])
	_passage = Rect2i(passage[0], passage[1], passage[2], passage[3])
	map_w = int(map_data.get("width", 32))
	map_h = int(map_data.get("height", 28))
	border_tile = str(map_data.get("border_tile", "T"))
	invalidate_geometry_cache()
	_fog = null
	if map_data.has("cave_floor") or map_data.has("mine_floor") or map_data.has("shrine_floor") or map_data.has("reliquary_floor") or map_data.has("spire_floor") or map_data.has("mossback_floor"):
		floor_title.bind(map_data)
		_fog = DungeonFog.new(GameState.map_id, Vector2i(map_w,map_h), 11 if map_data.has("mossback_floor") else DungeonFog.RADIUS)
	if map_data.has("cave_floor"):
		_ensure_geometry_cache()

	if is_instance_valid(_terrain):
		_terrain.free()
	if map_data.has("cave_floor") or map_data.has("mine_floor") or map_data.has("shrine_floor") or GameState.map_id=="ruins_c":
		_terrain = DungeonTerrain.new()
		add_child(_terrain)
	if is_instance_valid(cave_water):
		cave_water.free()
	if (map_data.has("cave_floor") or map_data.has("shrine_floor") or map_data.has("reliquary_floor") or map_data.has("mine_floor")) and "~" in "".join(rows):
		cave_water = load("res://scripts/cave_water.gd").new()
		add_child(cave_water)
		cave_water.configure(rows, map_w, map_h)
	# Bind exported SNES tile sheet & tile indices from assets/maps.json if present
	asset_map = {} if GameState.map_id == "ruins_c" or map_data.has("mossback_floor") or map_data.has("cave_floor") or map_data.has("shrine_floor") or map_data.has("reliquary_floor") or map_data.has("mine_floor") or map_data.has("spire_floor") else DataStore.get_asset_map(GameState.map_id)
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


func rebind_after_debug_room(map_id: String) -> void:
	## Debug Room exit: show the original map again WITHOUT load_map's side effects. Field foes, the Spire room and its
	## timers, the follower trail, latched pads, the secret island state and the music all stay exactly as they were.
	map_data = _playable_map(map_id)
	GameState.map_id = map_id
	_bind_map_tiles()
	if is_instance_valid(ambient):
		ambient.configure(map_id, map_data, rows) # clouds/birds back on for outdoor maps (the room had none)
	_update_camera()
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
	if expr.begins_with("flag:"):
		return GameState.flags.has(expr.substr(5))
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
	return terrain_char(GameState.map_id, ch)


# The lens checks the destination without loading it or mutating the active map.
static func terrain_char(mid: String, ch: String) -> String:
	if mid == "secret_loft" and ch == "O" and GameState.flags.has("ISLE_OARS"):
		return "."
	if mid == "forest_b" and ch == "V" and GameState.gate_open:
		return "."
	if mid == "mine_e" and ch == "W" and GameState.flags.has("MELTED"):
		return "_"
	if mid == "buried_ruins" and ch == "G" and GameState.flags.has("GOLEM"):
		return "_"
	if not GATE_FLAGS.has(mid): return ch
	var map_gates: Dictionary = GATE_FLAGS[mid]
	if map_gates.has(ch) and GameState.flags.has(map_gates[ch]):
		if mid in ["deep_hollow","hollow_b2","locked_shrine"]: return "_"
		return "y" if mid=="tower_2f" else "m"
	return ch


func _raw_tile_char(tx: int, ty: int) -> String:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return border_tile
	var row := str(rows[ty])
	if tx >= row.length():
		return border_tile
	return row.substr(tx, 1)


func _solid_tile(tx: int, ty: int, walking := false) -> bool:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return true
	if map_data.has("spire_floor"):
		return spire_room.is_tile_solid_for_era(_raw_tile_char(tx, ty), Vector2i(tx, ty), Vector2i(feet_tile_x(), feet_tile_y()))
	if map_data.has("mossback_floor"):
		return moss.is_solid_at(tx, ty, _tile_char(tx, ty))
	# Only the marked false wall admits feet. The masonry stays intact.
	if walking and _passage.has_point(Vector2i(tx,ty)) and _raw_tile_char(tx,ty) == "O":
		return false
	return DataStore.is_tile_solid(_tile_char(tx, ty))


func _obj_blocks(x: float, y: float) -> bool:
	if GameState.map_id == MOONPAW.ID:
		return MOONPAW.blocks(Vector2(x,y))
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
	if _solid_tile((ix + 4) >> 3, (iy + 10) >> 3, true) or _solid_tile((ix + 11) >> 3, (iy + 10) >> 3, true):
		return false
	if _solid_tile((ix + 4) >> 3, (iy + 15) >> 3, true) or _solid_tile((ix + 11) >> 3, (iy + 15) >> 3, true):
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


static func is_dungeon_floor(id: String) -> bool:
	var md := DataStore.get_map(id)
	return id == "ruins_c" or md.has("cave_floor") or md.has("shrine_floor") or md.has("mine_floor") or md.has("mossback_floor")


## Fade when either side of a pad is one of the dungeon floors.
func fades_floor(from_id: String, to_id: String) -> bool:
	if fade_mode < 0 or (fade_mode == 0 and (DisplayServer.get_name() == "headless" or OS.get_environment("TB_NO_FADE") == "1")):
		return false
	return is_dungeon_floor(from_id) or is_dungeon_floor(to_id)


func fading() -> bool:
	return _fade_phase != 0


func _start_fade(go: Callable) -> void:
	if _fade_layer == null:
		_fade_layer = CanvasLayer.new()
		_fade_layer.layer = 90
		_fade_rect = ColorRect.new()
		_fade_rect.color = Color(0, 0, 0, 0)
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade_layer.add_child(_fade_rect)
		add_child(_fade_layer)
	_fade_go = go
	_fade_phase = 1
	_fade_t = 0.0
	_fade_rect.color.a = 0.0
	_fade_layer.visible = true
	moving = false


func _end_fade() -> void:
	_fade_phase = 0
	if _fade_layer != null:
		_fade_layer.visible = false


## Runs the fade; true while it holds the field still.
func _fade_tick(delta: float) -> bool:
	if _fade_phase == 0:
		return false
	# The load frame is long: never let it jump the fade-in.
	_fade_t += minf(delta, 1.0 / 30.0)
	if _fade_phase == 1:
		_fade_rect.color.a = clampf(_fade_t / FADE_OUT, 0.0, 1.0)
		if _fade_t >= FADE_OUT:
			_fade_rect.color.a = 1.0
			_fade_phase = 2
	elif _fade_phase == 2:
		# Fully black was drawn last frame: load now, behind it.
		var go := _fade_go
		_fade_go = Callable()
		go.call()
		_fade_phase = 3
		_fade_t = 0.0
		_fade_layer.visible = true
	else:
		_fade_rect.color.a = 1.0 - clampf(_fade_t / FADE_IN, 0.0, 1.0)
		if _fade_t >= FADE_IN:
			_end_fade()
	queue_redraw()
	return true


func _near(pos: Vector2, radius: float) -> bool:
	return absf(GameState.px - pos.x) < radius and absf(GameState.py - pos.y) < radius


func _update_camera() -> void:
	var world_w := float(map_w * 8)
	var world_h := float(map_h * 8)
	var cx: float
	if world_w <= VIEW_W:
		cx = -(VIEW_W - world_w) * 0.5
	else:
		cx = clampf(gear_floor.visual().x + 8.0 - VIEW_W * 0.5, 0.0, world_w - VIEW_W)
	var cy: float
	if world_h <= VIEW_H:
		cy = -(VIEW_H - world_h) * 0.5
	else:
		cy = clampf(gear_floor.visual().y + 8.0 - VIEW_H * 0.5, 0.0, world_h - VIEW_H)
	cam_offset = Vector2(floorf(cx), floorf(cy))
	if is_instance_valid(_terrain):
		_terrain.sync(self)
	if _fog:
		_fog.visit(Vector2i(feet_tile_x(),feet_tile_y()))


func _process(delta: float) -> void:
	if not visible:
		return
	anim_t += delta
	if _fade_tick(delta):
		return
	lens.tick(delta)
	secret.tick(self,delta)
	if run_cool > 0.0:
		run_cool = maxf(0.0, run_cool - delta)
	if paused or in_battle:
		if is_instance_valid(_terrain): _terrain.sync(self)
		_paused_frame = Engine.get_process_frames()
		moving = false
		queue_redraw()
		return

	if _fog != null:
		floor_title.elapsed += delta

	if map_data.has("mossback_floor") and moss.tick(self, delta):
		_update_camera()
		queue_redraw()
		return

	if GameState.map_id == MOONPAW.ID and MOONPAW.tick(self, delta):
		moving = false
		queue_redraw()
		return

	if Input.is_action_just_pressed("menu"):
		open_start_menu.emit()
		return

	if map_data.has("spire_floor"):
		spire_room.tick(delta)
	if Engine.get_process_frames() - _paused_frame > 1:
		var direction := int(Input.is_action_just_pressed("era_shift")) - int(Input.is_action_just_pressed("era_shift_prev"))
		if direction != 0:
			if map_data.has("spire_floor"):
				if spire_room.shift_available():
					spire_room.try_era_shift(self, -1, direction)
					queue_redraw()
					return
			elif not lens.destination(direction).is_empty():
				lens.shift(self, direction)
				return

	var vx := Input.get_axis("move_left", "move_right")
	var vy := Input.get_axis("move_up", "move_down")
	moving = false
	var step := minf(4.0, 76.0*delta) if secret.here() else WALK_SPEED * delta
	var puzzle := map_data.has("spire_floor") and spire_room.has_puzzle
	if puzzle and (gear_floor.needs_step(self, Vector2(vx, vy)) or gear_floor.remaining > 0):
		if Input.is_action_just_pressed("confirm") and Engine.get_process_frames() - _paused_frame > 1:
			try_interact()
			queue_redraw()
			return
		moving = gear_floor.travel(self,vx,vy,delta)
		if paused: return
	elif map_data.has("spire_floor") and spire_room.sliding:
		var sdx := float(spire_room.slide_dir.x) * step * 1.15
		var sdy := float(spire_room.slide_dir.y) * step * 1.15
		var prev_p := Vector2(GameState.px, GameState.py)
		if sdx != 0.0:
			_step_x(sdx, true)
		if sdy != 0.0:
			_step_y(sdy, true)
		var cur_t := Vector2i(feet_tile_x(), feet_tile_y())
		if Vector2(GameState.px, GameState.py).distance_to(prev_p) < 0.05 or not spire_room.is_ice_tile(_raw_tile_char(cur_t.x, cur_t.y), cur_t):
			# Land at the centre along the slide axis, clear of the bank on turns.
			var landing := spire_room.cell_center_px(spire_room.hero_cell(self))
			if sdx != 0 and can_stand(landing.x, GameState.py):
				GameState.px = landing.x
			if sdy != 0 and can_stand(GameState.px, landing.y):
				GameState.py = landing.y
			spire_room.sliding = false
			spire_room.slide_dir = Vector2i.ZERO
		moving = true
	else:
		var hold_x := absf(vx) > 0.2
		var hold_y := absf(vy) > 0.2
		if hold_x:
			var before_x := GameState.px
			_step_x(signf(vx) * step, hold_y)
			GameState.face = 2 if vx < 0.0 else 3
			moving = true
			if map_data.has("spire_floor") and absf(GameState.px - before_x) < 0.05:
				var dx_i := -1 if vx < 0.0 else 1
				if spire_room.try_push_block(self, Vector2i(feet_tile_x() + dx_i, feet_tile_y()), Vector2i(dx_i, 0)):
					_step_x(signf(vx) * step, hold_y)
			elif map_data.has("mossback_floor") and absf(GameState.px - before_x) < 0.05:
				if vx < 0.0 and moss.try_lookout_hop(self):
					queue_redraw()
					return
				moss.try_push(self, Vector2i(feet_tile_x() + (-1 if vx < 0.0 else 1), feet_tile_y()), Vector2i(-1 if vx < 0.0 else 1, 0))
		if hold_y:
			var before_y := GameState.py
			_step_y(signf(vy) * step, hold_x)
			if not hold_x:
				GameState.face = 1 if vy < 0.0 else 0
			moving = true
			if map_data.has("spire_floor") and absf(GameState.py - before_y) < 0.05:
				var dy_i := -1 if vy < 0.0 else 1
				if spire_room.try_push_block(self, Vector2i(feet_tile_x(), feet_tile_y() + dy_i), Vector2i(0, dy_i)):
					_step_y(signf(vy) * step, hold_x)
			elif map_data.has("mossback_floor") and absf(GameState.py - before_y) < 0.05:
				moss.try_push(self, Vector2i(feet_tile_x(), feet_tile_y() + (-1 if vy < 0.0 else 1)), Vector2i(0, -1 if vy < 0.0 else 1))
		if map_data.has("spire_floor") and moving:
			var ft := Vector2i(feet_tile_x(), feet_tile_y())
			if spire_room.is_ice_tile(_raw_tile_char(ft.x, ft.y), ft):
				var sd := Vector2i(-1 if vx < -0.2 else (1 if vx > 0.2 else 0), -1 if vy < -0.2 else (1 if vy > 0.2 else 0))
				if sd.x != 0 and sd.y != 0:
					sd.y = 0
				if sd != Vector2i.ZERO:
					spire_room.sliding = true
					spire_room.slide_dir = sd

	if puzzle:
		gear_floor.record(spire_room.cell_scale * 8.0)
	elif moving:
		GameState.push_trail(Vector2(GameState.px, GameState.py))

	_update_camera()

	if Input.is_action_just_pressed("confirm") and Engine.get_process_frames() - _paused_frame > 1:
		try_interact()
		queue_redraw()
		return

	check_world_events()
	queue_redraw()


func check_world_events() -> void:
	if secret.here():
		secret.events(self)
		return
	if GameState.coldmountain_enabled and GameState.map_id=="town_a" and GameState.flags.has("ISLE_LANDED") and GameState.waterys_joined:
		if GameState.qstate==0:
			trigger_scenes.emit(["isle_town","q59001_a","q59001_b","q59001_c"],"waterys_intro_done")
			return
		if GameState.qstate==3:
			trigger_scenes.emit(["q59001_turnin"],"coat_pick")
			return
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
	# Final act opener: back in the Present after Founder Frost escaped, the sleeping woods stir once.
	if GameState.flags.has("FOUNDER") and not GameState.flags.has("MOSS_OPEN") and GameState.map_id in ["ow_present", "town_a"]:
		trigger_scenes.emit(["moss_tremor"], "moss:open")
		return
	if map_data.has("mossback_floor") and not GameState.flags.has("MOSS_INSIDE"):
		trigger_scenes.emit(["moss_enter"], "moss:inside")
		return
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

	if map_data.has("spire_floor"):
		var pickup_scene := spire_room.check_pickups(self)
		if not pickup_scene.is_empty():
			trigger_scenes.emit([pickup_scene], "")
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
			# The last action can be a shift while standing on the stairs (Foyer and Archive).
			# Keep locked prompts latched until the puzzle actually becomes solved.
			if not (pad.get("is_spire_stairs", false) and spire_room.is_goal_cell(spire_room.hero_cell(self))):
				continue
		if not _pad_when_ok(pad):
			_latched_pads[pid] = true
			if pad.has("locked_scene"):
				trigger_scenes.emit([str(pad["locked_scene"])], "")
				return
			continue
		_latched_pads[pid] = true
		if str(pad.get("kind", "")) == "debug_room":
			debug_room_action.emit(str(pad.get("action", "")))
			return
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
			if bool(pad.get("is_spire_stairs", false)) and spire_room.has_puzzle:
				var sready := spire_room.is_stairs_ready(self)
				if not bool(sready.get("ready", false)):
					if str(sready.get("reason", "")) == "spire_key_needed":
						trigger_scenes.emit(["spire_key_needed"], "")
					return
			if pad.has("requires_flag") and not GameState.flags.has(str(pad["requires_flag"])):
				trigger_scenes.emit([str(pad.get("locked_scene", "spire_boss_locked"))], "")
				return
			if bool(pad.get("requires_spire_key", false)) and not GameState.spire.has_key(str(pad.get("floor_key_id", GameState.map_id))):
				trigger_scenes.emit(["spire_key_needed"], "")
				return
			var guard := _active_pad_guard(pad)
			if not guard.is_empty():
				_latched_pads.erase(pid)
				if run_cool > 0: return
				start_battle.emit(str(guard.enemy), int(guard.slot), _entity_px(guard), guard.group)
				return
			var target_map := str(pad.get("target", ""))
			var sp: Array = pad.get("spawn_px", [8, 76])
			AudioManager.play_sfx("door")
			if GameState.moss_test and not target_map.begins_with("mossback_f"):
				debug_room_action.emit("leave") # The tour ends at the woods' edge: back to the real game.
				return
			var go := func() -> void:
				load_map(target_map, Vector2(float(sp[0]), float(sp[1])))
				# Spire rule (DESIGN §1): Rest & saves ONLY on F5, F10, and Base Lobby (no auto-save on puzzle floors!)
				if not (target_map.begins_with("spire_f") and not target_map.ends_with("_arena")):
					GameState.save_game()
			if fades_floor(GameState.map_id, target_map):
				_start_fade(go)
			else:
				go.call()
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
			# A Spire encounter only triggers inside its cell, never while
			# gliding or sliding through a neighbouring puzzle action.
			if map_data.has("spire_room") and (spire_room.sliding or gear_floor.remaining > 0):
				continue
			if _near(fp, 8.0 if map_data.has("spire_room") else 12.0):
				var ex0 := (maxf(0.0, fp.x - 28.0)) if (fp.x < GameState.px) else (fp.x + 28.0)
				var group: Array = foe.get("group", [])
				start_battle.emit(str(foe.get("enemy", "mossling")), slot, Vector2(ex0, fp.y), group)
				return

	# Story bosses / mini-bosses (proximity trigger -> intro scene -> no-run boss fight, exact SNES main.c:1540!)
	if run_cool <= 0.0:
		for boss in map_data.get("bosses", []):
			var wflag := str(boss.get("when_flag", ""))
			if not wflag.is_empty() and not GameState.flags.has(wflag):
				continue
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


func _room_variant() -> String:
	var flag := str(map_data.get("display_flag",""))
	return GameState.map_id + ("_after" if not flag.is_empty() and GameState.flags.has(flag) else "")

func try_interact() -> bool:
	if MOONPAW.interact(self): return true
	if gear_floor.remaining > 0:
		gear_floor.regroup()
		_update_camera()
	if map_data.has("display_flag") and _hero_feet_rect().grow(15).intersects(Rect2(112,80,32,8)):
		trigger_scenes.emit([_room_variant()], "")
		return true
	if secret.here(): return secret.interact(self)
	if secret.near_wreck():
		secret.say(self,"wreck")
		return true
	if map_data.has("mossback_floor") and moss.interact(self):
		return true
	if map_data.has("debug_room"):
		return _debug_room_interact()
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
				if not GameState.coldmountain_enabled:
					# Pre-island saves still need to recruit the healer.
					trigger_scenes.emit(["waterys_join"], "waterys_joined")
				elif GameState.qstate == 0:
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
				elif interact_kind == "scene" and npc.id == "pip":
					trigger_scenes.emit(["pip_lookout","pip_hello"], "pip_hint")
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
				elif interact_kind == "spire_elevator":
					if GameState.flags.has("SPIRE_F10_BOSS") or GameState.spire.unlocked_wing > 0:
						trigger_scenes.emit(["spire_elevator_hello"], "spire_elevator")
					else:
						trigger_scenes.emit(["spire_elevator_locked"], "")
				elif interact_kind == "spire_exchange":
					trigger_scenes.emit([], "spire_exchange")
				elif interact_kind == "last_tester_f25":
					GameState.flags["SPIRE_TESTER_F25"] = true
					trigger_scenes.emit(["tester25_after" if GameState.flags.has("SPIRE_F25_BOSS") else "tester25_intro"], "")
				elif interact_kind == "last_tester_f5":
					GameState.flags["SPIRE_TESTER_F5"] = true
					trigger_scenes.emit(["spire_tester_f5_after" if GameState.flags.has("SPIRE_F5_BOSS") else "spire_tester_f5_intro"], "")
				elif interact_kind == "last_tester_f15":
					GameState.flags["SPIRE_TESTER_F15"] = true
					trigger_scenes.emit(["spire_tester_f15_after" if GameState.flags.has("SPIRE_F15_BOSS") else "spire_tester_f15_intro"], "")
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

	# 2.5 Spire puzzle objects (switches, seeds, chests, mirrors, blocks, brazier) before signs!
	if map_data.has("spire_floor"):
		var sbx := feet_tile_x()
		var sby := feet_tile_y()
		match GameState.face:
			0: sby += 1
			1: sby -= 1
			2: sbx -= 1
			3: sbx += 1
		var sres_hi := spire_room.try_interact(self, Vector2i(sbx, sby), false)
		if bool(sres_hi.get("handled", false)):
			invalidate_geometry_cache()
			var ssc_hi := str(sres_hi.get("scene", ""))
			if not ssc_hi.is_empty():
				trigger_scenes.emit([ssc_hi], str(sres_hi.get("action", "")))
			return true

	# 3. Signs
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 8.0, float(sign_obj["tile"][1]) * 8.0)
		if _near(sp, 22.0):
			var scene := str(sign_obj.get("scene", "hub_sign2"))
			if sign_obj.has("after_flag") and GameState.flags.has(sign_obj.after_flag):
				scene = sign_obj.after_scene
			trigger_scenes.emit([scene], "")
			return true

	if GameState.map_id == "buried_ruins" and not GameState.flags.has("GOLEM") and _near(Vector2(168,104),22):
		trigger_scenes.emit(["look_paywall"], "")
		return true

	# 4. Vine gate in Mossback Woods
	if GameState.map_id == "forest_b" and not GameState.gate_open and map_data.has("vine_gate"):
		var vg: Dictionary = map_data["vine_gate"]
		var vpos := Vector2(float(vg["center_px"][0]), float(vg["center_px"][1]))
		if _near(vpos, float(vg.get("radius", 34.0))):
			if GameState.coldmountain_enabled and GameState.qstate < 1:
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
	if map_data.has("spire_floor"):
		var sres := spire_room.try_interact(self, Vector2i(bx, by))
		if bool(sres.get("handled", false)):
			var ssc := str(sres.get("scene", ""))
			if not ssc.is_empty():
				trigger_scenes.emit([ssc], str(sres.get("action", "")))
			return true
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
			if GameState.flags.has("AKHIR_TAPER") and not GameState.flags.has("LOCKED_SHRINE_OPEN"):
				trigger_scenes.emit(["locked_shrine_unlock"], "unlock_locked_shrine")
			elif GameState.flags.has("CINDERKEEPER"):
				GameState.heal_all()
				GameState.save_game()
				AudioManager.play_sfx("heal")
				trigger_scenes.emit(["altar_future_brazier"], "")
			else:
				trigger_scenes.emit(["altar_future_warm" if GameState.flags.has("EXEC") else "altar_future"],"")
			return true
		if ch=="Y" and GameState.map_id=="locked_shrine_b4":
			if GameState.flags.has("CINDERKEEPER"):
				GameState.heal_all()
				GameState.save_game()
				AudioManager.play_sfx("heal")
				trigger_scenes.emit(["reliquary_brazier_warm"], "")
			else:
				trigger_scenes.emit(["reliquary_brazier_cold"], "")
			return true
		if ch in ["G","J"]:
			if GameState.map_id=="locked_shrine":
				trigger_scenes.emit(["locked_shrine_unlock" if GameState.flags.has("AKHIR_TAPER") else "altar_future"], "unlock_locked_shrine" if GameState.flags.has("AKHIR_TAPER") else "")
			elif GameState.map_id=="snowstorm_tower":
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
			if door.get("action") == "enter":
				load_map(door.target, Vector2(120,125))
				GameState.save_game()
				return true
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
		var blocks := DataStore.is_tile_solid(probe_ch)
		if map_data.has("mossback_floor"):
			look_sid = moss.look_scene(map_data, ptx, pty, probe_ch)
			blocks = moss.is_solid_at(ptx, pty, probe_ch)
		if not look_sid.is_empty() and blocks and not can_stand(GameState.px + step_dx, GameState.py + step_dy):
			trigger_scenes.emit([look_sid], "")
			return true
	return false


func _open_chest(chest: Dictionary) -> void:
	var cid := int(chest.get("id", 0))
	if chest.get("kind") == "mimic":
		# Reserve the chest ID as a battle slot. Only victory consumes it.
		start_battle.emit("mimic", cid, _entity_px(chest), ["mimic"])
		return
	# A full bag (9 max) leaves the chest closed, so nothing is lost.
	if str(chest.get("kind", "item")) == "item" and int(GameState.inv.get(int(chest.get("item_id", 1)), 0)) + int(chest.get("amount", 1)) > 9:
		AudioManager.play_sfx("cancel")
		trigger_dynamic.emit("", ["Your bag can't hold more (9 max)."], "")
		return
	GameState.chests_open[cid] = true
	AudioManager.play_sfx("chest")
	var kind := str(chest.get("kind", "item"))
	var lines: Array = ["You found:"]
	if kind == "joke":
		lines = chest.lines
	elif kind == "item":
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
	elif kind == "shards":
		var samount := int(chest.get("amount", 10))
		GameState.spire.add_shards(samount)
		lines.append("%d Spire Shards!" % samount)
	elif kind == "flag":
		var fkey := str(chest.get("flag", ""))
		if not fkey.is_empty():
			GameState.flags[fkey] = true
		lines.append(str(chest.get("label", "Key Item")))
	GameState.save_game()
	trigger_dynamic.emit("", lines, "")


# Ladder labels and walk-on battles must agree, including on a reloaded save.
func _active_pad_guard(pad: Dictionary) -> Dictionary:
	if pad.has("guard_slot"):
		for foe in map_data.get("foes", []):
			if int(foe.slot) == int(pad.guard_slot) and not _cave_foe_cleared(foe):
				return foe
	return {}


func _cave_foe_cleared(foe: Dictionary) -> bool:
	# A crate pushed off the witness route takes priority over an optional foe.
	if map_data.has("spire_room") and foe.has("px"):
		var cell := Vector2i(int(foe.px[0])/16, (int(foe.px[1])+5)/16)
		if spire_room.block_at_cell(cell) >= 0:
			return true
	return GameState.foes_dead.has(int(foe.get("slot",0))) or (foe.has("guard_flag") and (GameState.flags.has(str(foe.guard_flag)) or GameState.flags.has(str(foe.get("guard_clear_boss","KINGBAT")))))


func _foe_anim_frame(slot: int) -> int:
	## Walk frame of a field foe: 6 frames a second, offset per slot so a group does not step in unison.
	## Old 1- and 2-frame sheets wrap it with posmod in AssetStore.get_v2_foe_frame.
	return int(anim_t * 6.0) + slot


func _foe_blinks(slot: int) -> bool:
	## A short blink about every 3.4 s, offset per slot.
	return fmod(anim_t + float(slot) * 1.3, 3.4) < 0.14


func _foe_faces_right(foe: Dictionary) -> bool:
	## A patrolling foe faces the way it walks (_foe_patrol_pos: right on the first half of its 32-step loop);
	## a stationary one faces the hero.
	if bool(foe.get("stationary", false)):
		return float(GameState.px) > _entity_px(foe).x
	var slot := int(foe.get("slot", 0))
	return fmod(anim_t * 15.0 + float(slot * 7), 32.0) < 16.0


func _foe_shadow(enemy_key: String, foot: Vector2, legacy: Rect2) -> Rect2:
	## Field sheets size their shadow from the manifest and centre it under the feet; old art keeps its rectangle.
	var meta := AssetStore.get_v2_foe_field_meta(enemy_key)
	if meta.is_empty():
		return legacy
	var w := float(meta.get("shadow_w", 30))
	return Rect2(foot.x - w * 0.5, foot.y - 5.0, w, 11.0)


func _field_foe_drawable(enemy_key: String, foot: Vector2, slot: int, facing_right: bool) -> Dictionary:
	## A foe or boss that has a field sheet (field/<key>.png): walk frame, facing row, blink, feet on the manifest
	## anchor, manifest-sized shadow. Empty when the key only has old art, so the caller keeps drawing it the old way.
	if AssetStore.get_v2_foe_field_meta(enemy_key).is_empty():
		return {}
	var tex := AssetStore.get_v2_foe_frame(enemy_key, _foe_anim_frame(slot), facing_right, _foe_blinks(slot))
	if tex == null:
		return {}
	var anc := AssetStore.get_v2_foe_foot(enemy_key, tex)
	return {"y": foot.y, "pos": foot - anc, "size": Vector2(tex.get_width(), tex.get_height()), "tex": tex,
		"shadow": _foe_shadow(enemy_key, foot, Rect2())}


func _boss_faces_right(boss: Dictionary) -> bool:
	## Bosses stand still and face the hero.
	return float(GameState.px) > _entity_px(boss).x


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


func begin_king_exit(action: String) -> bool:
	king_bat_bowing = false
	for boss in map_data.get("bosses",[]):
		if boss.get("id") != "kingbat": continue
		king_exit_start = _entity_px(boss)+BattleView.KingBat.BOW_OFFSET-cam_offset-Vector2(0,14)
		king_exit_time = 0
		king_exit_action = action
		paused = true
		queue_redraw()
		return true
	return false


func _draw_king_exit() -> void:
	if king_exit_time<0: return
	draw_set_transform(Vector2.ZERO,0,Vector2(2,2))
	BattleView.KingBat.draw_exit(self,king_exit_start,king_exit_time)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if GameState.map_id == MOONPAW.ID:
		MOONPAW.draw(self)
		return
	if secret.here():
		secret.draw(self)
		lens.draw(self)
		return
	last_portal_screen_pos = Vector2.ZERO
	if rows.is_empty():
		return
	if map_data.has("debug_room"):
		preload("res://scripts/debug_room_draw.gd").draw_world(self)
		return
	if _use_v2_world() or secret.phase=="land":
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if map_data.has("spire_floor"):
			load("res://scripts/spire_draw.gd").draw_world(self)
		elif map_data.has("mine_floor"):
			preload("res://scripts/mine_expansion.gd").draw(self)
		elif map_data.has("mossback_floor"):
			preload("res://scripts/mossback_draw.gd").draw_world(self)
		elif GameState.map_id in ["ow_present", "ow_future", "ow_past"]:
			_draw_overworld_v2()
		elif GameState.map_id in ["hollow_b2", "hollow_b3", "past_cave", "deep_hollow", "past_shrine", "past_temple", "past_cove", "old_forest", "village_a", "frozen_town", "warming_hut", "frozen_forest", "buried_ruins", "ice_cave", "snowstorm_tower", "tower_2f", "tower_3f", "boardroom", "locked_shrine", "frozen_coast"]:
			_draw_era_local_v2()
		elif map_data.get("indoor",false) or GameState.map_id in ["tea_house", "smithy", "pip_house"]:
			_draw_tea_house_v2()
		elif GameState.map_id == "forest_b":
			_draw_forest_b_v2()
		elif GameState.map_id == "ruins_c":
			_draw_ruins_c_v2()
		elif GameState.map_id == "coast_g":
			_draw_coast_g_v2()
		elif map_data.has("reliquary_floor"):
			load("res://scripts/frozen_reliquary_draw.gd").draw_world(self)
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
		_draw_king_exit()
		lens.draw(self)
		return
	# Classic SNES mode renders at exact 2x integer pixel scale on the 768x432 base viewport
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
	_draw_classic()
	_draw_king_exit()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	MOONPAW.trail(self)
	lens.draw(self)


func _is_v2_path_tile(tx: int, ty: int) -> bool:
	# East exit road extends smoothly through the 16:9 east forest wing
	if tx >= map_w and ty == 13:
		return true
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return false
	var ch := str(rows[ty]).substr(tx, 1)
	return ch == "=" or ch == "D"


func _show_sparkle(spk: Dictionary) -> bool:
	if spk.get("id") == "waterys_hint" and not GameState.coldmountain_enabled: return false
	return spk.get("show_when", "") != "qstate==0" or GameState.qstate == 0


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
		if pid in ["tea_house_door", "smithy_door", "pip_house_door"]:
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

	var cottage := AssetStore.get_v2_tex("house/lookout.png")
	if cottage:
		drawables.append({"y":353.0+oy,"pos":Vector2(96+ox,264+oy),"size":Vector2(112,96),"tex":cottage})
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
		if not _show_sparkle(spk):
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
	var puzzle := map_data.has("spire_floor") and spire_room.has_puzzle
	var slots := gear_floor.visible_slots(spire_room) if puzzle else 3
	if GameState.waterys_joined and slot_k <= slots:
		var widx := mini(GameState.trail.size() - 1, 6 * slot_k)
		var wpos := (gear_floor.follower(spire_room, slot_k) if puzzle else GameState.trail[widx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)) * S + Vector2(ox, oy)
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
	if (GameState.warlock_joined() or GameState.gamersnacks_joined) and slot_k <= slots:
		var gidx := mini(GameState.trail.size() - 1, 6 * slot_k)
		var gpos := (gear_floor.follower(spire_room, slot_k) if puzzle else GameState.trail[gidx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)) * S + Vector2(ox, oy)
		var gfoot := gpos + Vector2(16.0, 30.0)
		var gtex := AssetStore.get_v2_char_frame("warlock" if GameState.warlock_joined() else "gamer", GameState.face, walk_step, moving)
		var gsz := Vector2(48.0, 64.0)
		var ganc := Vector2(24.0, 60.0)
		if gtex == null:
			gtex = AssetStore.get_character_frame("warlock" if GameState.warlock_joined() else "gamer", GameState.face, int(anim_t * 7.0) % 2 if moving else 0)["tex"]
			gsz = Vector2(32.0, 64.0)
			ganc = Vector2(16.0, 60.0)
		drawables.append({"y": gfoot.y - 0.55, "pos": gfoot - ganc, "size": gsz, "tex": gtex, "shadow": Rect2(gfoot.x - 10.0, gfoot.y - 6.0, 42.0, 16.0)})
		slot_k += 1
	if GameState.dog_shown() and not hide_dog and slot_k <= slots:
		var idx := mini(GameState.trail.size() - 1, 6 * slot_k + 2)
		var dpos := (gear_floor.follower(spire_room, slot_k) if puzzle else GameState.trail[idx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)) * S + Vector2(ox, oy)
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
	var hpos := gear_floor.visual() * S + Vector2(ox, oy)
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

	MOONPAW.trail(self)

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
		if tx != 13 and t_bot["tex"] != null:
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
		var qfield := not AssetStore.get_v2_foe_field_meta("mossling").is_empty()
		# A field sheet animates its own bob; the old 32x32 art is bounced here.
		var bob := 0.0 if qfield else (2.0 if (int(anim_t * 4.0) % 2 == 1) else 0.0)
		var qright := float(GameState.px) > float(qp[0])
		var mtex := AssetStore.get_v2_foe_frame("mossling", _foe_anim_frame(0), qright, _foe_blinks(0))
		var msz := Vector2(mtex.get_width(), mtex.get_height()) if mtex != null else Vector2(32.0, 32.0)
		if mtex == null:
			mtex = AssetStore.get_prop_sprite("mossling", int(anim_t * 4.0) % 2)
		var manc := AssetStore.get_v2_foe_foot("mossling", mtex)
		drawables.append({"y": qfoot.y, "pos": qfoot - Vector2(manc.x, manc.y - bob), "size": msz, "tex": mtex, "shadow": _foe_shadow("mossling", qfoot, Rect2(qfoot.x - 12.0, qfoot.y - 5.0, 36.0, 12.0))})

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
			var fdraw := _field_foe_drawable(ekey, ffoot, slot, _foe_faces_right(foe))
			if not fdraw.is_empty():
				drawables.append(fdraw)
				continue
			var ftex := AssetStore.get_v2_foe_frame(ekey, _foe_anim_frame(slot), _foe_faces_right(foe), _foe_blinks(slot))
			var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(32.0, 32.0)
			if ftex == null:
				ftex = AssetStore.get_prop_sprite(ekey, int(anim_t * 4.0) % 2)
			var fanc := AssetStore.get_v2_foe_foot(ekey, ftex)
			drawables.append({"y": ffoot.y, "pos": ffoot - fanc, "size": fsz, "tex": ftex, "shadow": _foe_shadow(ekey, ffoot, Rect2(ffoot.x - 10.0, ffoot.y - 5.0, 32.0, 11.0))})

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
	if tx <= 2 or ty < 1 or tx >= map_w - 1 or ty >= map_h or _tile_char(tx, ty) == "O":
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


func _ruins_terrain(canvas: Node2D, area: Rect2i) -> void:
	# Sample each quarter of the 32 px masonry atlas separately so even
	# one-tile jambs and the open west road match the collision grid.
	var min_ty := area.position.y
	var max_ty := area.end.y
	for ty in range(min_ty, max_ty):
		for tx in range(area.position.x, area.end.x):
			var wall := _tile_char(tx, ty) == "O"
			var gx := floori(tx / 2.0)
			var gy := floori(ty / 2.0)
			var variant := posmod(gx * 5 + gy * 7 + (gx ^ gy), 3)
			var tex := AssetStore.get_v2_ruins_tile_variant("wall" if wall else "floor", variant)
			if tex != null:
				var dest := Rect2(tx * 16, ty * 16, 16, 16)
				var src := Rect2(posmod(tx, 2) * 16, posmod(ty, 2) * 16, 16, 16)
				canvas.draw_texture_rect_region(tex, dest, src)

	# 3. Irregular wind-blown golden sand drifts with soft feathered edges over weathered limestone!
	for ty in range(min_ty, max_ty):
		for tx in range(maxi(1,area.position.x), mini(map_w-1,area.end.x)):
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
				canvas.draw_texture_rect(stex, Rect2(float(tx) * 16.0, float(ty) * 16.0, 16.0, 16.0), false)


func _draw_ruins_c_v2() -> void:
	const S := 2.0 # 1 logical SNES px -> 2 viewport px (768x432)
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()

	_draw_prologue_paths(Vector2(ox, oy))
	_draw_prologue_exits(Vector2(ox, oy))

	# 3b. Low walkable stone rubble & wind-scoured debris breaking up the sand clearing (drawn flush on floor!)
	var rub_tex := AssetStore.get_v2_tex("ruins/rubble.png")
	if rub_tex != null:
		for srp in [Vector2(10.6, 8.6), Vector2(16.6, 13.0), Vector2(21.0, 8.8), Vector2(7.0, 11.4)]:
			var srf := Vector2(srp.x * 16.0 + ox, srp.y * 16.0 + oy)
			draw_texture_rect(rub_tex, Rect2(srf - Vector2(20.0, 28.0), Vector2(40.0, 32.0)), false, Color(1.0, 0.96, 0.90, 0.92))

	# 4. In-world landmark & west exit signpost (no flat rectangles!)
	for pad in map_data.pads:
		if pad.id not in ["ruins_overworld_pad", "ruins_return"]:
			continue
		var center := _pad_rect_px(pad).get_center() * S + Vector2(ox, oy)
		var shortcut: bool = pad.id == "ruins_return"
		var tex := AssetStore.get_v2_ladder_tex() if shortcut else AssetStore.get_v2_stone_x_pad_tex()
		if tex != null:
			draw_texture_rect(tex, Rect2(center - Vector2(24,24), Vector2(48,48)), false)
		if shortcut:
			draw_string(ThemeDB.fallback_font, center + Vector2(-40,38), "Entrance", HORIZONTAL_ALIGNMENT_CENTER, 80, 13)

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
		for cell in _pillar_cells:
			var pf := Vector2((cell.x + 0.5) * 16.0 + ox, (cell.y + 0.9) * 16.0 + oy)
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
	if GameState.coldmountain_enabled and GameState.qstate >= 2:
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
			var fdraw := _field_foe_drawable(ekey, ffoot, slot, _foe_faces_right(foe))
			if not fdraw.is_empty():
				drawables.append(fdraw)
				continue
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
	var sea: PackedVector2Array = []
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
			WATER.draw_base(self, "coast", Rect2(wx, wy, 16.0, 16.0), Vector2(tx, ty) * 16.0, anim_t)
			sea.append(Vector2(tx, ty) * 16.0)
	for at: Vector2 in sea:
		WATER.draw_crests(self, "coast", Rect2(at + Vector2(ox, oy), Vector2(16, 16)), at, anim_t)
	# Foam last, over the neighbouring water.
	for ty in range(1, map_h - 1):
		for tx in range(maxi(1, min_tx), mini(map_w - 1, max_tx)):
			if str(rows[ty])[tx] != "~": continue
			var land := [str(rows[ty - 1])[tx] != "~" and ty > 1, false, str(rows[ty + 1])[tx] != "~" and ty < map_h - 2, str(rows[ty])[tx - 1] != "~"]
			if true in land:
				WATER.foam(self, Vector2(tx, ty) * 16.0 + Vector2(ox, oy), Vector2(tx, ty) * 16.0, land, anim_t)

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
			var bdraw := _field_foe_drawable(str(boss.get("enemy", "captain")), bfoot, 0, _boss_faces_right(boss))
			if not bdraw.is_empty():
				drawables.append(bdraw)
				continue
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
			var fdraw := _field_foe_drawable(ekey, ffoot, slot, _foe_faces_right(foe))
			if not fdraw.is_empty():
				drawables.append(fdraw)
				continue
			var ftex := AssetStore.get_v2_foe_frame(ekey, int(anim_t * 4.5) % 2)
			var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(32.0, 32.0)
			if ftex == null:
				ftex = AssetStore.get_prop_sprite(ekey, int(anim_t * 4.0) % 2)
			var bob := (3.5 * sin(anim_t * 5.5 + float(slot))) if ekey == "gull" else 0.0
			drawables.append({"y": ffoot.y, "pos": ffoot - Vector2(fsz.x * 0.5, fsz.y - 4.0 + bob), "size": fsz, "tex": ftex, "shadow": Rect2(ffoot.x - 10.0, ffoot.y - 5.0, 32.0, 11.0)})

	last_portal_screen_pos = Vector2.ZERO
	if secret.wreck_visible():
		var seat:Vector2 = secret.WRECK + Vector2(ox,oy)
		var wreck:Texture2D = preload("res://assets/art_v2/secret/broken.png")
		drawables.append({"y":seat.y+14,"pos":seat-Vector2(49,24),"size":wreck.get_size(),"tex":wreck})
		drawables.append({"y":seat.y+15,"pos":seat+Vector2(-37,-3),"size":secret.REEF.get_size(),"tex":secret.REEF})
	if secret.phase!="land":
		_append_party_v2(drawables, ox, oy, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)
	if secret.phase=="land":
		secret.draw_landing(self)


func _append_common_dungeon_entities_v2(drawables: Array, ox: float, oy: float, high_fx: bool) -> void:
	const S := 2.0
	# Keep a generous margin for tall sprites, shadows and crystal glows.
	const VISIBLE_FEET := Rect2(-128,-128,1024,688)
	var is_spire_sign := map_data.has("spire_floor")
	var sign_path := "house/tea-sign.png" if GameState.map_id == "tea_house" else "ruins/signpost.png"
	if is_spire_sign:
		sign_path = "objects/signpost.png"
		if spire_room.floor_num >= 11:
			var wing := 2 if spire_room.floor_num <= 20 else 3
			var era: String = ["past", "present", "future"][spire_room.current_era()]
			sign_path = "spire/wing%d-notice-%s.png" % [wing, era]
	var sign_tex := AssetStore.get_v2_tex(sign_path)
	if sign_tex == null:
		sign_tex = AssetStore.get_v2_tex("objects/signpost.png")
	for sign_obj in map_data.get("signs", []):
		var sp := Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])) * S + Vector2(ox, oy) if sign_obj.has("px") else Vector2(float(sign_obj["tile"][0]) * 16.0 + ox, float(sign_obj["tile"][1]) * 16.0 + oy)
		var foot := sp + Vector2(16.0, 28.0)
		if not VISIBLE_FEET.has_point(foot): continue
		var stex := sign_tex if sign_tex != null else AssetStore.get_prop_sprite("sign", 0)
		if is_spire_sign and sign_tex != null:
			drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 39.0), "size": Vector2(40.0, 42.0), "tex": stex, "shadow": Rect2(foot.x - 8.0, foot.y - 4.0, 32.0, 12.0)})
		else:
			drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": stex, "shadow": Rect2(foot.x - 6.0, foot.y - 5.0, 32.0, 14.0)})

	var ch_open := AssetStore.get_v2_tex("objects/chest-open.png")
	var ch_closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	for chest in map_data.get("chests", []):
		var cid := int(chest.get("id", 0))
		var cp := _entity_px(chest) * S + Vector2(ox, oy)
		var foot := cp + Vector2(16.0, 28.0)
		if not VISIBLE_FEET.has_point(foot): continue
		var ctex: Texture2D = (ch_open if GameState.chests_open.has(cid) else ch_closed)
		if ctex == null:
			ctex = AssetStore.get_prop_sprite("chest_open" if GameState.chests_open.has(cid) else "chest_closed", 0)
		drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 44.0), "size": Vector2(40.0, 48.0), "tex": ctex, "shadow": Rect2(foot.x - 8.0, foot.y - 5.0, 38.0, 15.0)})

	for npc in map_data.get("npcs", []):
		var np := _entity_px(npc) * S + Vector2(ox, oy)
		var foot := np + Vector2(16.0, 30.0)
		if not VISIBLE_FEET.has_point(foot): continue
		var role := str(npc.get("sprite", "akhir"))
		if role == "crystal":
			var ctex := AssetStore.get_v2_save_crystal_tex(int(anim_t * 3.0) % 2)
			if high_fx:
				var cglow := AssetStore.get_radial_glow_texture(Color(0.28, 0.82, 1.0, 0.50), "save_crystal_glow")
				draw_texture_rect(cglow, Rect2(foot - Vector2(36.0, 52.0), Vector2(72.0, 72.0)), false)
			drawables.append({"y": foot.y, "pos": foot - Vector2(16.0, 38.0), "size": Vector2(32.0, 40.0), "tex": ctex, "shadow": Rect2(foot.x - 10.0, foot.y - 5.0, 34.0, 12.0)})
		elif role == "terminal":
			var ttex := AssetStore.get_v2_tex("spire/terminal.png")
			if ttex == null:
				ttex = AssetStore.get_v2_tex("future/terminal.png")
			drawables.append({"y": foot.y, "pos": foot - Vector2(20.0, 48.0), "size": Vector2(40.0, 52.0), "tex": ttex, "shadow": Rect2(foot.x - 12.0, foot.y - 5.0, 40.0, 14.0)})
		else:
			var lookup_role := role
			if role == "last_tester" and AssetStore.get_v2_char_frame("last_tester", 0, 0, false) == null:
				var lt_tex := AssetStore.get_v2_tex("spire/last_tester.png")
				if lt_tex != null:
					drawables.append({"y": foot.y, "pos": foot - Vector2(24.0, 60.0), "size": Vector2(48.0, 64.0), "tex": lt_tex, "shadow": Rect2(foot.x - 10.0, foot.y - 6.0, 42.0, 16.0)})
					continue
				lookup_role = "wade"
			var ntex := AssetStore.get_v2_char_frame(lookup_role, 0, 0, false)
			var nsz := Vector2(48.0, 64.0)
			var anc := Vector2(24.0, 60.0)
			if ntex == null:
				ntex = AssetStore.get_character_frame(lookup_role, 0, 0)["tex"]
				nsz = Vector2(32.0, 64.0)
				anc = Vector2(16.0, 60.0)
			drawables.append({"y": foot.y, "pos": foot - anc, "size": nsz, "tex": ntex, "shadow": Rect2(foot.x - 10.0, foot.y - 6.0, 42.0, 16.0)})

	if not in_battle:
		for boss in map_data.get("bosses", []):
			var wflag := str(boss.get("when_flag", ""))
			if not wflag.is_empty() and not GameState.flags.has(wflag):
				continue
			if king_bat_bowing and boss.get("id") == "kingbat":
				var foot := (_entity_px(boss) + BattleView.KingBat.BOW_OFFSET) * S + Vector2(ox, oy)
				drawables.append({"y": foot.y, "pos": foot - Vector2(32,60),
					"size": Vector2(64,64), "tex": BattleView.KingBat.FIELD})
				continue
			var bflag := str(boss.get("flag", ""))
			if (not bflag.is_empty() and GameState.flags.has(bflag)) or boss.get("unseen", false):
				continue
			var bp := _entity_px(boss) * S + Vector2(ox, oy)
			var bfoot := bp + Vector2(16.0, 30.0)
			if not VISIBLE_FEET.has_point(bfoot): continue
			var bekey := str(boss.get("enemy", "kingbat"))
			var bdraw := _field_foe_drawable(bekey, bfoot, 0, _boss_faces_right(boss))
			if not bdraw.is_empty():
				drawables.append(bdraw)
				continue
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
			if run_cool > 0.0 and not foe.has("guard_flag") and int(anim_t * 16.0) % 2 == 0:
				continue
			var fp := _foe_patrol_pos(foe) * S + Vector2(ox, oy)
			var ffoot := fp + Vector2(16.0, 28.0)
			if not VISIBLE_FEET.has_point(ffoot): continue
			var ekey := str(foe.get("enemy", "bat"))
			var fdraw := _field_foe_drawable(ekey, ffoot, slot, _foe_faces_right(foe))
			if not fdraw.is_empty():
				drawables.append(fdraw)
				continue
			var ftex := AssetStore.get_v2_foe_frame(ekey, int(anim_t * 4.0) % 2)
			var fsz := Vector2(ftex.get_width(), ftex.get_height()) if ftex != null else Vector2(32.0, 32.0)
			if ftex == null:
				ftex = AssetStore.get_prop_sprite(ekey, int(anim_t * 4.0) % 2)
			var bob := (3.0 * sin(anim_t * 5.5 + float(slot))) if ekey in ["bat", "wisp", "shade", "drone"] else 0.0
			drawables.append({"y": ffoot.y, "pos": ffoot - Vector2(fsz.x * 0.5, fsz.y - 4.0 + bob), "size": fsz, "tex": ftex, "shadow": Rect2(ffoot.x - 10.0, ffoot.y - 5.0, 32.0, 11.0)})


func _cave_terrain(canvas: Node2D, area: Rect2i) -> void:
	var level := int(map_data.cave_floor)
	var floor_tint := Color("#efd2bd") if level==3 else Color(str(map_data.visual_palette[0]))
	var wall_tint: Color = [Color("#b09a83"),Color("#968b7b"),Color("#555a85"),Color("#92796a")][level]
	var metal_tex := AssetStore.get_v2_mine_metal_block_tex()
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var tile := _tile_char(x,y)
			var pos := Vector2(x*16,y*16)
			if tile == "~": continue
			if tile == "O":
				_draw_cave_wall(canvas,x,y,pos,wall_tint)
				continue
			if level == 1:
				_draw_cave_dock(canvas,x,y,pos)
				continue
			var gx := x/2
			var gy := y/2
			var variant := posmod(gx*5+gy*11+(gx^gy),3)
			var tex: Texture2D = _cached_dungeon_tile_variant(GameState.map_id,"floor",variant).tex
			var rect := Rect2(pos,Vector2(16,16))
			var src := Rect2(x%2*16,y%2*16,16,16)
			if tex: canvas.draw_texture_rect_region(tex,rect,src,floor_tint)
			else: canvas.draw_rect(rect,floor_tint)
			if tile=="L":
				if metal_tex: canvas.draw_texture_rect_region(metal_tex,rect,src)
				else:
					canvas.draw_rect(Rect2(pos+Vector2(1,1),Vector2(14,14)),Color("#364559"))
					canvas.draw_rect(Rect2(pos+Vector2(2,2),Vector2(12,5)),Color("#637d99"))
					canvas.draw_rect(Rect2(pos+Vector2(3,11),Vector2(10,2)),Color("#e6b830"))
	_draw_cave_details(canvas,area)


func _draw_dungeon_v2() -> void:
	const S := 2.0
	var ox := -cam_offset.x * S
	var oy := -cam_offset.y * S
	var high_fx := SettingsManager.high_quality()
	var shadow_tex := AssetStore.get_soft_shadow_texture()
	if is_instance_valid(cave_water):
		cave_water.visible = true
		cave_water.position = Vector2(ox,oy)
		cave_water.material.set_shader_parameter("water_time",anim_t)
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

	for pad in map_data.get("pads", []):
		if str(pad.get("kind", "")) != "ladder": continue
		var pr := _pad_rect_px(pad)
		var center := (pr.position + pr.size * 0.5) * S + Vector2(ox, oy)
		draw_rect(Rect2(center + Vector2(-23, 18), Vector2(46, 17)), Color("#131823"))
		draw_string(ThemeDB.fallback_font, center + Vector2(-20, 31), str(pad.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f7e2b0"))
		if not _active_pad_guard(pad).is_empty():
			draw_rect(Rect2(center+Vector2(-55,-39),Vector2(110,18)),Color("#241b29"))
			draw_string(ThemeDB.fallback_font,center+Vector2(-50,-26),"Guarded descent",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#ffd093"))
	var drawables: Array = []
	var pil_tex := AssetStore.get_v2_zone_pillar_tex(GameState.map_id)
	if pil_tex != null:
		for cell in _pillar_cells:
			var pf := Vector2((float(cell.x) + 0.5) * 16.0 + ox, (float(cell.y) + 0.9) * 16.0 + oy)
			drawables.append({"y": pf.y, "pos": pf - Vector2(24.0, 76.0), "size": Vector2(48.0, 80.0), "tex": pil_tex, "shadow": Rect2(pf.x - 10.0, pf.y - 7.0, 46.0, 18.0)})

	last_portal_screen_pos = Vector2.ZERO
	_append_common_dungeon_entities_v2(drawables, ox, oy, high_fx)
	_append_party_v2(drawables, ox, oy, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for d in drawables:
		if high_fx and d.has("shadow") and shadow_tex != null:
			draw_texture_rect(shadow_tex, d["shadow"], false)
		draw_texture_rect(d["tex"], Rect2(d["pos"], d["size"]), false)

	_draw_cave_map_panel()


func _draw_dark_cave_wall(canvas: Node2D, x: int, y: int, pos: Vector2) -> void:
	var neutral := int(map_data.cave_floor) == 0
	var info := _cached_dungeon_tile_variant("mine_e","wall",posmod(x/2+y/2,3))
	var tex: Texture2D = info["tex"]
	canvas.draw_rect(Rect2(pos,Vector2(16,16)),(Color("#101010") if neutral else Color("#090d17")))
	if tex != null:
		canvas.draw_texture_rect_region(tex,Rect2(pos,Vector2(16,16)),Rect2(posmod(x,2)*16,posmod(y,2)*16,16,16),(Color(0.23,0.17,0.12) if neutral else Color(0.12,0.13,0.17)))
	if _tile_char(x,y+1) != "O":
		canvas.draw_rect(Rect2(pos+Vector2(0,5),Vector2(16,11)),(Color("#191919") if neutral else Color("#111723")))
		canvas.draw_line(pos+Vector2(0,5),pos+Vector2(16,5),(Color("#555555") if neutral else Color("#47515d")),2)
		canvas.draw_rect(Rect2(pos+Vector2(0,13),Vector2(16,3)),(Color("#090909") if neutral else Color("#060912")))
	if _tile_char(x,y-1) != "O": canvas.draw_line(pos,pos+Vector2(16,0),(Color("#404040") if neutral else Color("#333d49")),2)
	if _tile_char(x-1,y) != "O": canvas.draw_rect(Rect2(pos,Vector2(2,16)),(Color("#3b3b3b") if neutral else Color("#303946")))
	if _tile_char(x+1,y) != "O": canvas.draw_rect(Rect2(pos+Vector2(14,0),Vector2(2,16)),(Color("#0d0d0d") if neutral else Color("#080d17")))


func _draw_cave_dock(canvas: Node2D, x: int, y: int, pos: Vector2) -> void:
	for board in range(2):
		var tone := Color("#92724d") if posmod(y*2+board,3)==0 else Color("#806346")
		canvas.draw_rect(Rect2(pos+Vector2(0,board*8),Vector2(16,8)),tone)
		canvas.draw_line(pos+Vector2(0,board*8),pos+Vector2(16,board*8),Color("#b39467"),1)
		canvas.draw_line(pos+Vector2(0,board*8+7),pos+Vector2(16,board*8+7),Color("#493c33"),1)
		canvas.draw_line(pos+Vector2(0,board*8+3),pos+Vector2(16,board*8+3),Color(0.25,0.18,0.12,0.22),1)
		if posmod(x+y*2+board*2,4)==0: canvas.draw_line(pos+Vector2(1,board*8),pos+Vector2(1,board*8+7),Color("#514133"),1)
	for side in [Vector2i(0,-1),Vector2i(0,1),Vector2i(-1,0),Vector2i(1,0)]:
		if _tile_char(x+side.x,y+side.y) != "~": continue
		var a := pos+Vector2(0 if side.x<=0 else 13,0 if side.y<=0 else 12)
		var size := Vector2(16,4) if side.x==0 else Vector2(3,16)
		canvas.draw_rect(Rect2(a,size),Color("#45382c"))
		canvas.draw_line(a,a+Vector2(size.x,0),Color("#c0a275"),1)
		if posmod(x+y,4)==0:
			var post := a+Vector2(4,0) if side.x==0 else a+Vector2(0,4)
			canvas.draw_rect(Rect2(post+Vector2(-1,-3),Vector2(5,8)),Color("#392d25"))
			canvas.draw_rect(Rect2(post+Vector2(-1,-3),Vector2(5,3)),Color("#ba9a68"))


func _draw_cave_wall(canvas: Node2D, x: int, y: int, pos: Vector2, tint: Color) -> void:
	if int(map_data.cave_floor) in [0,3]:
		_draw_dark_cave_wall(canvas,x,y,pos)
		return
	# Solid rock has broad strata, a lit cap and a continuous vertical face.
	var info := _cached_dungeon_tile_variant("mine_e" if int(map_data.cave_floor) == 2 else "cave_d_b2", "wall", posmod(x / 2 + y / 2, 3))
	var tex: Texture2D = info["tex"]
	canvas.draw_rect(Rect2(pos, Vector2(16,16)), tint.darkened(0.25))
	if tex != null:
		canvas.draw_texture_rect_region(tex, Rect2(pos, Vector2(16,16)), Rect2(posmod(x,2)*16,posmod(y,2)*16,16,16),tint.lightened(0.15))
	if _tile_char(x,y+1) != "O":
		canvas.draw_rect(Rect2(pos+Vector2(0,5),Vector2(16,11)),tint.darkened(0.38))
		canvas.draw_line(pos+Vector2(0,5),pos+Vector2(16,5),tint.lightened(0.26),2)
		canvas.draw_rect(Rect2(pos+Vector2(0,13),Vector2(16,3)),tint.darkened(0.65))
		for i in range(4):
			canvas.draw_rect(Rect2(pos+Vector2(0,16+i*2),Vector2(16,2)),Color(0.02,0.03,0.06,0.20-float(i)*0.04))
	if _tile_char(x,y-1) != "O":
		canvas.draw_line(pos,pos+Vector2(16,0),tint.lightened(0.2),2)
	if _tile_char(x-1,y) != "O":
		canvas.draw_rect(Rect2(pos,Vector2(2,16)),tint.lightened(0.12))
	if _tile_char(x+1,y) != "O":
		canvas.draw_rect(Rect2(pos+Vector2(14,0),Vector2(2,16)),tint.darkened(0.55))


func _draw_cave_details(canvas: Node2D, area: Rect2i) -> void:
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			if _tile_char(x,y) != "O" and _tile_char(x,y) != "~" and _tile_char(x,y-1) == "O":
				for i in range(4):
					canvas.draw_rect(Rect2(Vector2(x*16,y*16+i*2),Vector2(16,2)),Color(0.02,0.03,0.06,0.26-float(i)*0.05))
			if int(map_data.cave_floor) == 1: continue
			if _tile_char(x,y) != "=": continue
			var pos := Vector2(x * 16, y * 16)
			canvas.draw_rect(Rect2(pos,Vector2(16,16)),Color("#8a7757"))
			for k in [2,7,12]: canvas.draw_line(pos+Vector2(1,k),pos+Vector2(15,k),Color("#4b4c47"),1)
			canvas.draw_line(pos+Vector2(1,0),pos+Vector2(1,16),Color("#c0b18a"),2)


func _cached_dungeon_tile_variant(zone: String, kind: String, index: int) -> Dictionary:
	if not _terrain_tiles.has(zone): _terrain_tiles[zone] = {}
	if not _terrain_tiles[zone].has(kind):
		var variants: Array = []
		for i in range(3): variants.append(AssetStore.get_v2_ch2_tile_variant(zone, kind, i))
		_terrain_tiles[zone][kind] = variants
	return _terrain_tiles[zone][kind][posmod(index, 3)]


func invalidate_geometry_cache() -> void:
	_geometry_valid = false
	if is_instance_valid(_terrain):
		_terrain.geometry_key = -1


func _ensure_geometry_cache(need_map: bool = false) -> void:
	# A cheap content hash also catches in-place edits to rows by future events.
	# Include live gate state, not the entire inventory/quest state.
	var key := hash(rows) ^ hash(Vector2i(map_w, map_h)) ^ hash(GameState.map_id)
	if GATE_FLAGS.has(GameState.map_id):
		for flag in GATE_FLAGS[GameState.map_id].values():
			key = hash([key, GameState.flags.has(flag)])
	if GameState.map_id == "mine_e":
		key = hash([key, GameState.flags.has("MELTED")])
	if map_data.has("spire_floor"):
		var s_sig: Array = [spire_room.current_era(), spire_room.room_key_taken, spire_room.water_level]
		for b in spire_room.blocks:
			s_sig.append(b["pos"][spire_room.current_era()])
		for sw in spire_room.switches:
			s_sig.append(sw["timeline"][spire_room.current_era()])
		for mirror in spire_room.mirrors:
			s_sig.append(mirror.timeline[spire_room.current_era()])
		for sd in spire_room.seeds:
			s_sig.append(sd["planted"])
		for tm in spire_room.timers:
			s_sig.append(int(tm["remaining"]) > 0)
		key = hash([key, s_sig])
	if _geometry_valid and key == _geometry_key and (not need_map or _cave_minimap != null): return
	_geometry_key = key
	_geometry_valid = true
	_pillar_cells.clear()
	_cave_minimap = null
	var image: Image
	if need_map or map_data.has("cave_floor") or map_data.has("spire_floor"):
		image = Image.create(map_w * 2, map_h * 2, false, Image.FORMAT_RGBA8)
	var is_spire_puz: bool = map_data.has("spire_floor") and spire_room.has_puzzle
	var hero_t := Vector2i(feet_tile_x(), feet_tile_y())
	for y in range(map_h):
		for x in range(map_w):
			var tile := _tile_char(x, y)
			if tile == "P": _pillar_cells.append(Vector2i(x, y))
			if image != null:
				if is_spire_puz:
					var cell := spire_room.tile_to_cell(x, y)
					var ct := spire_room.terrain_at(cell, spire_room.current_era())
					if ct == "~":
						image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("#237ea5"))
					elif not spire_room.is_tile_solid_for_era(tile, Vector2i(x, y), hero_t):
						image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("#9eabb3"))
				elif map_data.has("spire_floor"):
					if tile == "~":
						image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("#237ea5"))
					elif not spire_room.is_tile_solid_for_era(tile, Vector2i(x, y), hero_t):
						image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("#9eabb3"))
				elif map_data.has("mossback_floor"):
					# Mossback: open moss and floors; ridges, curtains, gates and other puzzle tiles in amber.
					if tile in [".", ",", ":", "_", "q", "x", "a"]:
						image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("#9eabb3"))
					elif tile in ["=", "F", "M", "W", "R", "I", "o", "p", "P", "H"]:
						image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("#c9a46a"))
					else:
						# Explored walls, chasm and sea stay visible, so black only ever means "not seen yet".
						image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color({"T": "#2f5232", "#": "#4a3424", "~": "#2a1c16", "S": "#1d4a66"}.get(tile, "#4a3424")))
				elif tile == "~" or not DataStore.is_tile_solid(tile):
					image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("#237ea5") if tile == "~" else Color("#9eabb3"))
	_map_image = image
	if image != null:
		_cave_minimap = ImageTexture.create_from_image(image)


func _spire_map_offset() -> Vector2:
	# Keep the trunk vents and the den ladder visible on the east side of Mossback.
	if GameState.map_id in ["mossback_f2", "mossback_f3"] and cam_offset.x > (map_w * 8 - VIEW_W) * 0.5:
		return Vector2(-596, 0)
	if map_data.has("spire_room"):
		var feet := (gear_floor.visual() + Vector2(8, 13) - cam_offset) * 2
		# Leave the entire vertical mirror path visible, including the lower receiver.
		if GameState.map_id == "spire_f15" and spire_room.current_era() == SpireRoom.ERA_FUTURE:
			return Vector2(-595,-218) if feet.x > 200 else Vector2(-215,0)
		var stairs := Vector2(spire_room.stairs_at) * 32 + Vector2(16,16) - cam_offset * 2
		if (feet.x > 548 and feet.y > 244) or (stairs.x > 512 and stairs.y > 252 and feet.y > 188):
			return Vector2(0, -236)
	return Vector2.ZERO


func _minimap_rect() -> Rect2:
	# Preserve the 72x56 layout and shrink larger floors uniformly.
	var area := Rect2(612, 299, 144, 112)
	area.position += _spire_map_offset()
	var size := Vector2(map_w, map_h) * 2.0
	size *= minf(1.0, minf(area.size.x / size.x, area.size.y / size.y))
	return Rect2(area.get_center() - size * 0.5, size)


func _visible_minimap() -> Texture2D:
	_ensure_geometry_cache(true)
	return _fog.render(_map_image)


func _explored_at(pos: Vector2) -> bool:
	return _fog.known(Vector2i(pos/8))


func _draw_spire_minimap_panel() -> void:
	_draw_minimap(true)


func _draw_cave_map_panel() -> void:
	_draw_minimap(false)
	floor_title.draw_banner(self, false)


func minimap_panel() -> Rect2:
	return Rect2(Vector2(605,292) + _spire_map_offset(), Vector2(154,129))


func _draw_minimap(spire: bool) -> void:
	var panel := minimap_panel()
	draw_rect(panel, floor_title.PANEL_COLOR)
	floor_title.draw_label(self, panel)
	var rect := _minimap_rect()
	var scale_px := rect.size / (Vector2(map_w,map_h)*8.0)
	draw_texture_rect(_visible_minimap(),rect,false)
	if spire:
		for foe in map_data.get("foes", []):
			if _cave_foe_cleared(foe): continue
			var pos := _foe_patrol_pos(foe) + Vector2(8,8)
			if not _explored_at(pos): continue
			var dot := rect.position + pos*scale_px
			draw_circle(dot,2.5,Color("#32182a"))
			draw_circle(dot,1.5,Color("#ff786c"))
	for pad in map_data.get("pads", []):
		var center := _pad_rect_px(pad).get_center()
		if not _explored_at(center): continue
		draw_rect(Rect2(rect.position + center*scale_px - Vector2(2,2),Vector2(4,4)),Color("#f2ca79"))
	var marker := rect.position + Vector2(GameState.px+8,GameState.py+13)*scale_px
	draw_circle(marker,4,Color("#182533"))
	draw_circle(marker,3,Color("#fff7df"))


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
		elif pid == "portal_pad_spire":
			var spire_on := GameState.flags.has("PORTAL")
			var htex := AssetStore.get_v2_tex("spire/hub-pad.png")
			if htex != null:
				draw_texture_rect(htex, Rect2(center - Vector2(24.0, 24.0), Vector2(48.0, 48.0)), false, Color.WHITE if spire_on else Color(0.35, 0.35, 0.42, 0.85))
			else:
				if spire_on and high_fx:
					var spulse := 0.85 + 0.15 * sin(anim_t * 4.2)
					var sglow := AssetStore.get_radial_glow_texture(Color(0.95, 0.55, 0.98, 0.60 * spulse), "hub_pad_spire")
					draw_texture_rect(sglow, Rect2(center - Vector2(54.0, 54.0), Vector2(108.0, 108.0)), false)
				draw_circle(center, 22.0, Color("#242236") if not spire_on else Color("#6e449e"))
				draw_circle(center, 15.0, Color("#36334a") if not spire_on else Color("#e6b8ff"))
			draw_string(ThemeDB.fallback_font, center + Vector2(-42.0, 34.0), "ENDLESS SPIRE" if spire_on else "DARK PAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ffe9a8") if spire_on else Color("#7d7894"))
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


func _classic_foe_frame(key: String) -> Texture2D:
	var frame := int(anim_t * 4.0) % 2
	if map_data.has("spire_floor"):
		return AssetStore.get_v2_foe_frame(key, frame)
	return AssetStore.get_prop_sprite(key, frame)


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
		if not _show_sparkle(spk):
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
			if king_bat_bowing and boss.get("id") == "kingbat":
				var foot := _entity_px(boss) + BattleView.KingBat.BOW_OFFSET
				drawables.append({"y": foot.y, "pos": foot - Vector2(16,30),
					"size": Vector2(32,32), "tex": BattleView.KingBat.FIELD, "flip_h": false})
				continue
			var bflag := str(boss.get("flag", ""))
			if not bflag.is_empty() and GameState.flags.has(bflag):
				continue
			var bp := _entity_px(boss)
			var bob := 2.0 if (int(anim_t * 4.0) % 2 == 1) else 0.0
			var btex := _classic_foe_frame(str(boss.get("enemy", "captain")))
			drawables.append({"y": bp.y, "pos": Vector2(bp.x - 4.0, bp.y - 8.0 + bob), "size": Vector2(24, 24), "tex": btex, "flip_h": false})

	# Two-headed Drazkul in Shellstone Ruins finale courtyard (classic mode parity with v2!)
	if GameState.map_id == "ruins_c" and GameState.coldmountain_enabled and GameState.qstate >= 2:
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
			var ftex := _classic_foe_frame(str(foe.get("enemy", "mossling")))
			drawables.append({"y": fp.y, "pos": fp, "size": Vector2(16, 16), "tex": ftex, "flip_h": false})

	if secret.wreck_visible():
		var wreck:Texture2D = preload("res://assets/art_v2/secret/broken.png")
		drawables.append({"y":secret.WRECK.y/2+7,"pos":(secret.WRECK-Vector2(49,24))/2,"size":wreck.get_size()/2,"tex":wreck})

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
		if GameState.warlock_joined() or GameState.gamersnacks_joined:
			var gidx := mini(GameState.trail.size() - 1, 6 * slot_k)
			var gpos := GameState.trail[gidx] if not GameState.trail.is_empty() else Vector2(GameState.px, GameState.py)
			var gframe := (int(anim_t * 7.0) % 2) if moving else 0
			var gfi := AssetStore.get_character_frame("warlock" if GameState.warlock_joined() else "gamer", GameState.face, gframe)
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


func _overworld_label_font() -> Font:
	return UiTheme.get_pixel_font() if GameState.map_id in ["ow_past","ow_future"] else ThemeDB.fallback_font
func _overworld_label_font_size() -> int:
	return 8 if GameState.map_id in ["ow_past","ow_future"] else 12

func overworld_label_lines(label: String) -> Array[String]:
	var lines: Array[String] = []
	var line := ""
	for word in label.split(" ", false):
		var candidate := word if line.is_empty() else line + " " + word
		if not line.is_empty() and _overworld_label_font().get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, _overworld_label_font_size()).x > 136.0:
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
		width = maxf(width, _overworld_label_font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, _overworld_label_font_size()).x)
	var center := _pad_rect_px(pad).get_center() * 2.0
	var size := Vector2(width + 8.0, lines.size() * 14.0 + 4.0)
	if GameState.map_id in ["ow_past","ow_future"] or pad.get("label_below", false):
		return Rect2(center + Vector2(-size.x/2.0,30),size)
	return Rect2(center - Vector2(size.x / 2.0, 18.0 + size.y), size)


func _draw_overworld_v2() -> void:
	if era_render_audit_enabled:era_render_audit={"shadows":0,"pads":[],"glows":[],"modules":{},"terrain":{}}
	var offset := -cam_offset * 2.0
	var first_x := int(floorf(cam_offset.x / 8.0)) - 1
	var first_y := int(floorf(cam_offset.y / 8.0)) - 1
	var paths: String = ERA_SCENERY.TRAILS.get(GameState.map_id, "")
	var shore: String = ERA_SCENERY.SHORES.get(GameState.map_id, "")
	# Each terrain plate follows its own 64 × 56 grid at 16 screen pixels per cell.
	# Retain the tile pass for missing art and terrain audits.
	var era_dir := "past/overworld/" if GameState.map_id == "ow_past" else ("future/overworld/" if GameState.map_id == "ow_future" else "")
	var island: Texture2D = AssetStore.get_v2_tex("overworld/present-island.png") if GameState.map_id == "ow_present" else AssetStore.get_v2_tex(era_dir + "island.png")
	if island != null and island.get_size() != Vector2(1024, 896):
		island = null
	if island == null or era_render_audit_enabled:
		for ty in range(first_y, first_y + 30):
			for tx in range(first_x, first_x + 51):
				var ch := _tile_char(tx, ty)
				var variant := posmod((tx / 2) * 5 + (ty / 2) * 7, 3)
				var tex: Texture2D
				var terrain := ERA_RENDER.overworld_terrain(GameState.map_id,ch)
				var future := GameState.map_id == "ow_future"
				var past := GameState.map_id == "ow_past"
				var prefix := "future/overworld/" if future else ("past/overworld/" if past else "overworld/")
				tex = AssetStore.get_present_terrain(prefix + ("ground" if terrain == "path" and (past or future) else terrain) + "-variants.png", variant)
				if era_render_audit_enabled:era_render_audit.terrain[terrain]=int(era_render_audit.terrain.get(terrain,0))+1
				var pos := Vector2(tx * 16, ty * 16) + offset
				if tex != null:
					draw_texture_rect_region(tex, Rect2(pos, Vector2(16, 16)), Rect2(posmod(tx, 2) * 16, posmod(ty, 2) * 16, 16, 16))
				if tex == null:
					draw_rect(Rect2(pos, Vector2(16,16)), Color("9bbdce") if ch == "I" else (Color("4c606f") if ch == "L" else (Color("9faeb9") if ch == "m" else Color("d9e5ec"))))
				if past or future:
					ERA_SCENERY.overlay(self, tx, ty, pos, ch, paths, shore)
				# Solid source metal fence stays visible even after ground art loads.
				if future and ch == "L":
					var fence:=AssetStore.get_v2_tex("future/metal-block.png")
					if era_render_audit_enabled:era_render_audit.modules["future/metal-block.png"]=int(era_render_audit.modules.get("future/metal-block.png",0))+1
					if fence!=null:draw_texture_rect_region(fence,Rect2(pos,Vector2(16,16)),Rect2(posmod(tx,2)*16,posmod(ty,2)*16,16,16))
				if ch in ["T", "M", "f", "p"]:
					var overlay := AssetStore.get_v2_tex(prefix + ("mountain.png" if ch == "M" else ("tree.png" if future or past else "forest.png")))
					if overlay != null:
						if future or past:_draw_era_shadow(Rect2(pos+Vector2(-3,11),Vector2(24,10)))
						draw_texture_rect(overlay, Rect2(pos + Vector2(-8, -12), Vector2(32, 32)), false)
					else:
						draw_rect(Rect2(pos + Vector2(2,2), Vector2(12,12)), Color("536e7b"))
	if island != null:
		draw_texture(island, offset)
	if GameState.map_id == "ow_present" and GameState.flags.has("MOSS_GIANT"):
		preload("res://scripts/mossback_draw.gd").overworld_breath(self, offset)
	# Present labels sit above their 64 × 48 icons. Past and Future labels
	# sit below, leaving room for 64 × 64 art at the same pad centers.
	var era_landmarks: Texture2D = AssetStore.get_v2_tex(era_dir + "landmarks.png") if not era_dir.is_empty() else null
	var landmarks: Texture2D = AssetStore.get_v2_tex("overworld/present-landmarks.png") if GameState.map_id == "ow_present" else null
	for pad in map_data.get("pads", []):
		var rect := _pad_rect_px(pad)
		var center := rect.get_center() * 2.0 + offset
		var slot := int(pad.get("icon", -1))
		if landmarks != null and landmarks.get_size() == Vector2(448, 48) and slot >= 0 and slot < 7:
			draw_texture_rect_region(landmarks, Rect2(center - Vector2(32, 20), Vector2(64, 48)), Rect2(slot * 64, 0, 64, 48))
		elif era_landmarks != null and era_landmarks.get_size() == Vector2(512, 64) and slot >= 0 and slot < 8:
			_draw_era_shadow(Rect2(center + Vector2(-21, 6), Vector2(42, 14)))
			draw_texture_rect_region(era_landmarks, Rect2(center - Vector2(32, 32), Vector2(64, 64)), Rect2(slot * 64, 0, 64, 64))
		else:
			var icon := AssetStore.get_present_terrain(str(map_data.get("era","present"))+"/overworld/entrances.png" if GameState.map_id in ["ow_future","ow_past"] else "overworld/entrances.png", int(pad.get("icon", 0)), 8 if GameState.map_id in ["ow_future","ow_past"] else 7)
			if icon == null:
				icon = AssetStore.get_v2_tex("objects/exit-pad.png")
			if icon == null:
				icon = AssetStore.get_pad_art("exit", 0)
			if GameState.map_id in ["ow_past","ow_future"]:_draw_era_shadow(Rect2(center+Vector2(-12,8),Vector2(24,10)))
			draw_texture_rect(icon, Rect2(center - Vector2(16, 16), Vector2(32, 32)), false)
	var drawables: Array = []
	_append_party_v2(drawables, offset.x, offset.y, false)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
	for entry in drawables:
		if entry.get("tex") != null:
			if GameState.map_id in ["ow_past","ow_future"] and entry.has("shadow"):_draw_era_shadow(entry.shadow)
			draw_texture_rect(entry["tex"], Rect2(entry["pos"], entry["size"]), false)
	# Names are foreground UI. Draw after the party so a tall sprite cannot erase a name.
	for pad in map_data.get("pads", []):
		var label_rect := overworld_label_rect(pad)
		label_rect.position += offset
		var center := _pad_rect_px(pad).get_center() * 2.0 + offset
		if not Rect2(0,0,768,432).has_point(center): continue
		# Keep complete names on screen while their landmarks are visible.
		label_rect.position.x = clampf(label_rect.position.x, 36, 732 - label_rect.size.x)
		var below := center.y + 34
		var above := center.y - label_rect.size.y - 36
		var alternate := below if label_rect.position.y < center.y else above
		for actor in drawables:
			if label_rect.intersects(Rect2(actor.pos,actor.size)):
				label_rect.position.y = alternate
				break
		label_rect.position.y = clampf(label_rect.position.y, 38, 404 - label_rect.size.y)
		if GameState.map_id in ["ow_past","ow_future"]:draw_style_box(UiTheme.make_panel_style(),label_rect)
		else:draw_rect(label_rect, Color(0.04, 0.07, 0.10, 0.88))
		var label_lines := overworld_label_lines(str(pad.get("label", "")))
		for i in range(label_lines.size()):
			draw_string(_overworld_label_font(), label_rect.position + Vector2(4, 13 + i * 14), label_lines[i], HORIZONTAL_ALIGNMENT_CENTER, label_rect.size.x - 8, _overworld_label_font_size(), UiTheme.COL_TEXT)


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
			if pad.get("kind") == "transition" and _pad_rect_px(pad).intersects(_hero_feet_rect()):
				frame = 1
		# One threshold spans source X tiles[15,19]/[16,19], under actors.
		draw_texture_rect_region(threshold, Rect2(Vector2(240, 304) + offset, Vector2(32, 16)), Rect2(frame * 32, 0, 32, 16))
	var drawables: Array = []
	if GameState.map_id != "tea_house":
		var furnishings := AssetStore.get_v2_tex("house/" + _room_variant() + ".png")
		if furnishings:
			draw_texture(furnishings, offset)
	for tx in range(12, 20 if map_data.get("counter",GameState.map_id != "pip_house") else 12, 2):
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
	if era_render_audit_enabled:era_render_audit={"shadows":0,"pads":[],"glows":[],"modules":{},"terrain":{}}
	var table_origin := Vector2i(-1, -1)
	# Source collision grid is unchanged; delivered art is drawn over its visual floor.
	var offset := -cam_offset * 2.0
	var era := str(map_data.get("era","future"))
	draw_rect(Rect2(0,0,768,432),Color("201c29"))
	var colors := {"n": Color("dce9ed"), "k": Color("d1e1e7"), "I": Color("91adbe"), "f": Color("405d69"), "H": Color("667e91"), "R": Color("526877"), "D": Color("594732"), "m": Color("b0bcc5"), "w": Color("b89466"), "C": Color("69513a"), "O": Color("26303b"), "X": Color("dfba73")}
	for ty in range(int(cam_offset.y / 8) - 1, int(cam_offset.y / 8) + 29):
		for tx in range(int(cam_offset.x / 8) - 1, int(cam_offset.x / 8) + 50):
			var ch := _tile_char(tx, ty)
			var pos := Vector2(tx * 16, ty * 16) + offset
			if GameState.map_id=="warming_hut" and ch=="O":continue
			if (tx<0 or ty<0 or tx>=map_w or ty>=map_h) and border_tile in ["L","O"]:
				var margin_file:=ERA_RENDER.margin_texture(GameState.map_id)
				if GameState.map_id == "frozen_coast":
					WATER.draw(self, "frozen", Rect2(pos, Vector2(16, 16)), Vector2(tx, ty) * 16.0, anim_t)
				elif not margin_file.is_empty():
					var margin:=AssetStore.get_present_terrain(margin_file,posmod(tx+ty,3))
					if margin!=null:draw_texture_rect_region(margin,Rect2(pos,Vector2(16,16)),Rect2(posmod(tx,2)*16,posmod(ty,2)*16,16,16))
				continue
			draw_rect(Rect2(pos, Vector2(16,16)), colors.get(ch, Color("c0d0d7")))
			var folder := str({"hollow_b2":"past/hollow/","hollow_b3":"past/hollow/","past_cave":"past/cave/","deep_hollow":"past/hollow/","past_shrine":"past/shrine/","past_temple":"past/temple/","past_cove":"past/cove/","old_forest":"past/forest/","village_a":"past/village/","warming_hut":"future/hut/","frozen_forest":"future/forest/","buried_ruins":"future/ruins/","ice_cave":"future/cave/","snowstorm_tower":"future/tower/","tower_2f":"future/tower/","tower_3f":"future/tower/","boardroom":"future/tower/","locked_shrine":"future/shrine/","frozen_coast":"future/coast/"}.get(GameState.map_id,"future/town/"))
			var terrain := "ground" if GameState.map_id in ["old_forest","village_a","frozen_town","frozen_forest"] else "floor"
			if ch in ["H","L","O"]: terrain="wall"
			elif ch=="y": terrain="carpet"
			elif ch=="R": terrain="roof"
			elif GameState.map_id == "boardroom" and ch == "C":
				terrain = "carpet"
				if _tile_char(tx-1, ty) != "C" and _tile_char(tx, ty-1) != "C":
					table_origin = Vector2i(tx, ty)
			if GameState.map_id=="hollow_b3" and terrain=="floor": terrain="roots-floor"
			if GameState.map_id=="past_cove": terrain="deck" if ch=="w" else "sand"
			if GameState.map_id=="frozen_coast": terrain="ice" if ch=="I" else "sand"
			var tex := AssetStore.get_present_terrain(folder+terrain+"-variants.png",posmod((tx/2)*5+(ty/2)*7,3))
			tex = ERA_SCENERY.ground_texture(self, ch, tx, ty, tex)
			var water_kind := "past" if ch == "~" else ("frozen" if GameState.map_id == "frozen_coast" and ch == "I" else "")
			if not water_kind.is_empty():
				WATER.draw(self, water_kind, Rect2(pos, Vector2(16, 16)), Vector2(tx, ty) * 16.0, anim_t)
			elif tex!=null:
				draw_texture_rect_region(tex,Rect2(pos,Vector2(16,16)),Rect2(posmod(tx,2)*16,posmod(ty,2)*16,16,16))
			var module_file:=ERA_RENDER.module_file(GameState.map_id,era,ch)
			if not module_file.is_empty():
				if era_render_audit_enabled:era_render_audit.modules[module_file]=int(era_render_audit.modules.get(module_file,0))+1
				var block:=AssetStore.get_contract_frame(module_file)
				if block!=null:
					var source:=ERA_RENDER.module_region(module_file,tx,ty,_tile_char(tx-1,ty),_tile_char(tx+1,ty))
					draw_texture_rect_region(block,Rect2(pos,Vector2(16,16)),source)

	ERA_SCENERY.draw_edges(self, offset)
	ERA_SCENERY.draw_ground_details(self, offset)
	if table_origin.x >= 0:
		var table := AssetStore.get_v2_tex("future/boardroom-table.png")
		if table != null:
			draw_texture(table, Vector2(table_origin) * 16 + offset)
			if era_render_audit_enabled: era_render_audit.modules["future/boardroom-table.png"] = 1
	for pad_visual in era_pad_visuals(offset):
		draw_texture_rect(pad_visual.tex,pad_visual.rect,false)
		if era_render_audit_enabled:era_render_audit.pads.append(pad_visual.id)
	if GameState.map_id == "locked_shrine":
		var arch_center := Vector2(16.0 * 16.0, 5.0 * 16.0) + offset
		if GameState.flags.has("LOCKED_SHRINE_OPEN"):
			var stex := AssetStore.get_v2_ladder_tex()
			if stex != null:
				draw_texture_rect(stex, Rect2(arch_center - Vector2(18, 18), Vector2(36, 36)), false)
			var aglow := AssetStore.get_radial_glow_texture(Color(1.0, 0.68, 0.25, 0.52), "locked_shrine_open_glow")
			draw_texture_rect(aglow, Rect2(Vector2(128.0 * 2.0, 62.0 * 2.0) + offset - Vector2(68, 68), Vector2(136, 136)), false)
		else:
			var gtex := AssetStore.get_v2_tex("future/gate.png")
			if gtex != null:
				draw_texture_rect(gtex, Rect2(Vector2(15.0 * 16.0, 4.0 * 16.0) + offset, Vector2(32, 16)), false)
	_draw_era_glows(offset)
	var drawables: Array = []
	ERA_SCENERY.append_scenery(self, drawables, offset)
	for prop in map_data.get("visual_props",[]):
		if GameState.map_id in ERA_SCENERY.TOWNS and str(prop.file).ends_with("/door.png"): continue
		var state := int(GameState.flags.has(str(prop.flag))) if not str(prop.flag).is_empty() else int(prop.get("state",0))
		var file := ERA_SCENERY.prop_file(GameState.map_id, str(prop.file))
		if _append_contract_prop(drawables,file,Vector2(prop.foot_px[0],prop.foot_px[1])*2+offset,state) and file != prop.file:
			drawables.back()["era_art"] = file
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
	_append_era_chests_v2(drawables, offset)
	# Source field foes and bosses remain visible with labelled silhouettes until art arrives.
	var enemies: Array = []
	for foe in map_data.get("foes", []):
		if not GameState.foes_dead.has(int(foe.slot)):
			enemies.append({"key": str(foe.enemy), "pos": _foe_patrol_pos(foe), "slot": int(foe.slot), "right": _foe_faces_right(foe)})
	for boss in map_data.get("bosses", []):
		if not GameState.flags.has(str(boss.flag)):
			enemies.append({"key": str(boss.enemy), "pos": _entity_px(boss), "slot": 0, "right": _boss_faces_right(boss)})
	for enemy in enemies:
		var foot: Vector2 = enemy.pos * 2 + offset + Vector2(16,30)
		var edraw := _field_foe_drawable(str(enemy.key), foot, int(enemy.slot), bool(enemy.right))
		if not edraw.is_empty():
			drawables.append(edraw)
			continue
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
		ERA_RENDER.ensure_shadow(entry)
		if entry.has("shadow"):_draw_era_shadow(entry.shadow)
		if entry.get("tex") != null:
			draw_texture_rect(entry.tex,Rect2(entry.pos,entry.size),false)
			if era_render_audit_enabled and entry.has("era_art"):
				era_render_audit.modules[entry.era_art] = int(era_render_audit.modules.get(entry.era_art, 0)) + 1


func _append_era_chests_v2(drawables: Array, offset: Vector2) -> void:
	# Past/Future share this renderer. Match Present's size, foot anchor and shadow;
	# retain its null-texture fallback without changing interaction/collision data.
	var closed := AssetStore.get_v2_tex("objects/chest-closed.png")
	var opened := AssetStore.get_v2_tex("objects/chest-open.png")
	for chest in map_data.get("chests", []):
		var is_open := GameState.chests_open.has(int(chest.get("id", 0)))
		var tex: Texture2D = opened if is_open else closed
		if tex == null:
			tex = AssetStore.get_prop_sprite("chest_open" if is_open else "chest_closed", 0)
		var foot := _entity_px(chest)*2.0 + offset + Vector2(16,28)
		drawables.append({"era_chest":true, "y":foot.y, "pos":foot-Vector2(20,44), "size":Vector2(40,48), "tex":tex, "shadow":Rect2(foot.x-8,foot.y-5,38,15)})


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


func _draw_era_shadow(rect:Rect2)->void:
	if not SettingsManager.high_quality():return
	var shadow:=AssetStore.get_soft_shadow_texture()
	if shadow!=null:
		draw_texture_rect(shadow,rect,false)
		if era_render_audit_enabled:era_render_audit.shadows=int(era_render_audit.get("shadows",0))+1

func era_pad_visuals(offset:Vector2)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for pad in map_data.get("pads",[]):
		if str(pad.get("kind",""))=="ladder":continue # Existing stairs already mark these.
		var center:=_pad_rect_px(pad).get_center()*2+offset
		var threshold:=bool(pad.get("threshold",false)) or str(pad.get("id","")).begins_with("warming_hut_")
		var tex:Texture2D
		var extent:=Vector2(40,40)
		if threshold:
			tex=AssetStore.get_contract_frame("house/exit-threshold.png",int(_pad_rect_px(pad).intersects(_hero_feet_rect())))
			extent=Vector2(32,16)
		else:tex=AssetStore.get_v2_stone_x_pad_tex()
		if tex!=null:result.append({"id":str(pad.get("id","")),"tex":tex,"rect":Rect2(center-extent/2,extent)})
	return result

func era_glow_entries(offset:Vector2)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for npc in map_data.get("npcs",[]):
		var role:=str(npc.get("sprite",""))
		if role not in ["crystal","firepit","hearth","spring"]:continue
		if role=="hearth" and not GameState.flags.has("HEARTH"):continue
		if role=="spring" and not GameState.flags.has("THORNHORN"):continue
		result.append({"kind":role,"center":_entity_px(npc)*2+offset+Vector2(16,10)})
	for prop in map_data.get("visual_props",[]):
		if str(prop.get("file","")).ends_with("/altar.png"):
			result.append({"kind":"altar","center":Vector2(prop.foot_px[0],prop.foot_px[1])*2+offset+Vector2(0,-20)})
	return result

func _draw_era_glows(offset:Vector2)->void:
	last_portal_screen_pos=Vector2.ZERO
	if not SettingsManager.high_quality():return
	var closest:=INF
	for entry in era_glow_entries(offset):
		if era_render_audit_enabled:era_render_audit.glows.append(entry.kind)
		var cool:bool=entry.kind in ["crystal","spring"]
		var color:=Color(0.28,0.82,1.0,0.50) if cool else Color(1.0,0.56,0.14,0.5)
		var glow:=AssetStore.get_radial_glow_texture(color,"era_cool" if cool else "era_warm")
		var center:Vector2=entry.center
		draw_texture_rect(glow,Rect2(center-Vector2(36,36),Vector2(72,72)),false)
		if Rect2(0,0,768,432).has_point(center) and center.distance_squared_to(Vector2(384,216))<closest:
			closest=center.distance_squared_to(Vector2(384,216));last_portal_screen_pos=center


func _debug_room_interact() -> bool:
	## Confirm in the Debug Room: the dummy starts a practice fight, the sign lists the keys, the portal leaves.
	for npc in map_data.get("npcs", []):
		if _near(_entity_px(npc), 22.0):
			if npc.get("sprite") == "warlock":
				if GameState.warlock_joined(): continue
				GameState.recruit_warlock()
				trigger_dynamic.emit("Morrow", ["I only borrow them. They always go back.", "Try the dummy. I'll take the next turn."], "")
			else:
				debug_room_action.emit("fight")
			return true
	for sign_obj in map_data.get("signs", []):
		if _near(Vector2(float(sign_obj["px"][0]), float(sign_obj["px"][1])), 22.0):
			trigger_dynamic.emit(str(sign_obj.get("speaker", "")), sign_obj.get("lines", []), "")
			return true
	for pad in map_data.get("pads", []):
		if str(pad.get("action", "")) == "leave" and _hero_feet_rect().grow(10.0).intersects(_pad_rect_px(pad)):
			debug_room_action.emit("leave")
			return true
	return false
