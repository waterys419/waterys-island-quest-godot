extends RefCounted
## Field travel never changes SpireState. Columns follow SpireState.ERA_NAMES.
const PLACES := [
	["ow_past", "ow_present", "ow_future"],
	["village_a", "town_a", "frozen_town"],
	["old_forest", "forest_b", "frozen_forest"],
	["past_temple", "ruins_c", "buried_ruins"],
	["past_cave", "cave_d", "ice_cave"],
	["deep_hollow", "mine_e", "snowstorm_tower"],
	["past_shrine", "shrine_f", "locked_shrine"],
	["past_cove", "coast_g", "frozen_coast"],
]
const COLORS := [Color("#f7cb5e"), Color("#7de0d4"), Color("#9bf0ff")]
const RECHARGE := 2.0
const NONE := Vector2(-1, -1)
var cooldown := 0.0
var shimmer := 0.0
var message := ""
var toast_time := 0.0

func tick(delta: float) -> void:
	cooldown = maxf(0, cooldown - delta)
	if cooldown < 0.000001:
		cooldown = 0.0
	shimmer = maxf(0, shimmer - delta)
	toast_time = maxf(0, toast_time - delta)

func place(mid: String) -> Array:
	for row in PLACES:
		if mid in row:
			return row
	return []

func unlocked(era: int) -> bool:
	if era == SpireState.ERA_PAST:
		return GameState.flags.has("PAST_ARRIVED")
	if era == SpireState.ERA_FUTURE:
		return GameState.flags.has("FUT_ARRIVED")
	return true

# Unlocks are per direction. A valid route can still lack safe landing terrain.
func destination(direction: int) -> String:
	if not GameState.flags.has("HORIZON_LENS") or direction not in [-1,1]:
		return ""
	if not GameState.flags.has("FOREMAN") or not GameState.flags.has("PORTAL"):
		return ""
	var row := place(GameState.map_id)
	var current := row.find(GameState.map_id)
	if current < 0 or not unlocked(current): return ""
	var target := posmod(current + direction,3)
	if not unlocked(target): return ""
	if row[target] == "mine_e" and not (GameState.flags.has("LANTERN") and GameState.flags.has("MINE_LIT")):
		return ""
	return row[target]


func available() -> bool:
	return destination(1) != "" or destination(-1) != ""


func shift(w, direction: int) -> bool:
	if not w.visible or w.paused or w.in_battle or w.map_data.has("spire_floor") or GameState.map_id == "spire_base":
		return false
	var mid := destination(direction)
	if mid.is_empty(): return false
	if cooldown > 0:
		AudioManager.play_sfx("move")
		return false
	var target := place(mid).find(mid)
	var era := GameState.spire.era_name(target)
	# Changing eras never moves you across the island. If the other era's zone is entered from a
	# different spot (Turtle Town Woods vs the old forest where Mossback now lies), land on that
	# era's overworld at this zone's own spot instead.
	var dest := mid
	var origin := Vector2(GameState.px, GameState.py)
	var here := spot(GameState.map_id, place(GameState.map_id).find(GameState.map_id))
	var there := spot(mid, target)
	if here != NONE and (there == NONE or here.distance_to(there) > 24.0):
		dest = PLACES[0][target]
		origin = here - Vector2(8, 13)
	var landing := anchor(w, dest, target, origin)
	if landing == NONE:
		message = "Nothing to anchor to in the " + era
		toast_time = 1.6
		AudioManager.play_sfx("cancel")
		w.queue_redraw()
		return false
	w.moving = false
	w.load_map(dest, landing)
	cooldown = RECHARGE
	shimmer = 0.40
	message = "Shifted to " + era
	toast_time = 1.3
	AudioManager.play_sfx("heal")
	GameState.save_game()
	return true

## Where a zone sits on its era's overworld (pixel centre of the pad into it, else where its own way
## out lands). NONE for the overworlds themselves.
func spot(mid: String, era: int) -> Vector2:
	var ow: String = PLACES[0][era]
	if mid == ow:
		return NONE
	for pad in DataStore.get_map(ow).get("pads", []):
		if pad.get("target") == mid:
			var r: Array = pad.rect_tiles
			return Vector2(float(r[0]) + float(r[2]) * 0.5, float(r[1]) + float(r[3]) * 0.5) * 8.0
	for pad in DataStore.get_map(mid).get("pads", []):
		if pad.get("target") == ow and pad.has("spawn_px"):
			return Vector2(float(pad.spawn_px[0]), float(pad.spawn_px[1])) + Vector2(8, 13)
	return NONE

# Start at the actual island entrance, never on the far side of a locked
# door. Only walk the connected floor. A latched arrival pad can be exited.
func anchor(w, mid: String, era: int, origin: Vector2) -> Vector2:
	var data := DataStore.get_map(mid)
	if data.is_empty():
		return NONE
	var spawn: Array = data.get("spawn_px", [])
	if mid != PLACES[0][era]:
		spawn = []
		var has_pad := false
		for pad in DataStore.get_map(PLACES[0][era]).get("pads", []):
			if pad.get("target") == mid:
				has_pad = true
				if w._pad_when_ok(pad):
					spawn = pad.spawn_px
					break
		# Turtle Town Woods (forest_b) is reached from Turtle Town's east road, not from the overworld.
		if not has_pad:
			spawn = data.get("spawn_px", [])
	if spawn.size() != 2:
		return NONE
	var start := Vector2i((int(spawn[0])+8)>>3, (int(spawn[1])+13)>>3)
	var blocked := {}
	var hazards: Array[Rect2] = []
	var boss_zones: Array[Rect2] = []
	for group in ["npcs", "chests", "foes", "bosses"]:
		for obj in data.get(group, []):
			var p: Vector2 = w._entity_px(obj)
			if group == "bosses":
				if not GameState.flags.has(str(obj.get("flag",""))):
					var radius := float(obj.get("radius", 26))
					boss_zones.append(Rect2(p, Vector2.ZERO).grow(radius))
			elif group == "foes":
				hazards.append(Rect2(p, Vector2.ZERO).grow(13 if obj.get("stationary", false) else 21))
			else:
				# Mark every cell intersecting the object's feet.
				for x in range((int(p.x)+4)>>3, ((int(p.x)+11)>>3)+1):
					for y in range((int(p.y)+9)>>3, ((int(p.y)+15)>>3)+1):
						blocked[Vector2i(x,y)] = true
	var pads: Array[Rect2] = []
	for pad in data.get("pads", []):
		var rect: Rect2 = w._pad_rect_px(pad)
		pads.append(rect)
		if not rect.has_point(Vector2(start)*8 + Vector2(4,4)):
			for x in range(int(rect.position.x/8), int(rect.end.x/8)):
				for y in range(int(rect.position.y/8), int(rect.end.y/8)):
					blocked[Vector2i(x,y)] = true
	var todo: Array[Vector2i] = [start]
	var reached := {}
	var best := NONE
	var distance := INF
	while not todo.is_empty():
		var cell: Vector2i = todo.pop_back()
		if reached.has(cell) or blocked.has(cell):
			continue
		if cell.x < 1 or cell.y < 2 or cell.x >= data.width or cell.y >= data.height:
			continue
		var tile := str(data.rows[cell.y]).substr(cell.x, 1)
		if tile.is_empty() or DataStore.is_tile_solid(w.terrain_char(mid, tile)):
			continue
		var point := Vector2(cell)*8 - Vector2(4,9)
		if mid == "forest_b" and not GameState.gate_open and point.x >= 112:
			continue
		# The landing path must not go through a mandatory boss intro.
		if not outside_encounters(point, boss_zones):
			continue
		reached[cell] = true
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			todo.append(cell + offset)
		var d := point.distance_squared_to(origin)
		if d < distance and safe(point, pads, hazards):
			best = point
			distance = d
	if reached.size() < 2:
		return NONE
	# Preserve sub-tile coordinates only if the entire feet rectangle fits.
	if origin.x >= 0 and origin.y >= 0 and origin.x <= data.width*8-12 and origin.y <= data.height*8-16 and safe(origin, pads, hazards) and outside_encounters(origin, boss_zones):
		for dx in [4,11]:
			for dy in [10,15]:
				var foot := Vector2i((int(origin.x)+dx)>>3, (int(origin.y)+dy)>>3)
				if not reached.has(foot):
					return best
		return origin
	return best

func safe(point: Vector2, pads: Array[Rect2], hazards: Array[Rect2]) -> bool:
	for rect in pads:
		if rect.intersects(Rect2(point + Vector2(4,10), Vector2(8,6))):
			return false
	return outside_encounters(point, hazards)

func outside_encounters(point: Vector2, hazards: Array[Rect2]) -> bool:
	for rect in hazards:
		if rect.has_point(point):
			return false
	return true

func draw(w) -> void:
	if not available() or w.map_data.has("spire_floor") or GameState.map_id == "spire_base" or w.paused or w.in_battle:
		return
	var row := place(GameState.map_id)
	var font := ThemeDB.fallback_font
	if not row.is_empty():
		var era := row.find(GameState.map_id)
		var color: Color = COLORS[era]
		preload("res://scripts/spire_draw.gd").draw_shimmer(w, shimmer, color)
	if toast_time > 0:
		var width := font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x + 36
		w.draw_style_box(UiTheme.make_panel_style(), Rect2(384-width/2,366,width,38))
		w.draw_string(font, Vector2(384-width/2,391), message, HORIZONTAL_ALIGNMENT_CENTER, width,16,UiTheme.COL_GOLD)
