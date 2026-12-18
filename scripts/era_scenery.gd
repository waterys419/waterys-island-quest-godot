extends RefCounted
## Visual-only staging for the two era islands. Never changes map or save data.
## Existing approved textures, deterministic placements, and source collision footprints.
const CAVES := ["past_cave", "deep_hollow", "hollow_b2", "hollow_b3", "ice_cave"]
const GARDENS := ["village_a", "old_forest"]
const TOWNS := ["village_a", "frozen_town"]

static func is_wall(ch: String) -> bool:
	return ch in ["O", "L", "H"]

static func ground_texture(w: Node2D, ch: String, tx: int, ty: int, original: Texture2D) -> Texture2D:
	# Six approved meadow cells replace the dense three-cell era grass repetition.
	if GameState.map_id in GARDENS and ch in [",", "T", "p", "R", "H", "D"]:
		return AssetStore.get_v2_grass_variant(posmod((tx / 2) * 5 + (ty / 2) * 11, 6))
	if GameState.map_id == "frozen_town" and ch in ["R", "H", "D"]:
		return AssetStore.get_present_terrain("future/town/ground-variants.png", posmod(tx / 2 + ty / 2, 3))
	return original

# Mask bits match Present's 4x4 atlas: N=1, E=2, S=4, W=8.
const TRAILS := {"village_a":"s.", "old_forest":".", "frozen_town":"mk", "frozen_forest":"k", "ow_past":".=", "ow_future":"m"}
const SHORES := {"village_a":"~", "old_forest":"~", "past_cove":"~", "ow_past":"~", "frozen_coast":"I", "ow_future":"I"}
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

static func mask_at(w: Node2D, x: int, y: int, neighbors: String) -> int:
	var mask := 0
	for i in range(4):
		var dir: Vector2i = DIRECTIONS[i]
		if w._tile_char(x + dir.x, y + dir.y) in neighbors:
			mask |= 1 << i
	return mask

static func overlay(w: Node2D, x: int, y: int, pos: Vector2, ch: String, paths: String, shore: String) -> void:
	var coast := ch == shore
	if not coast and ch not in paths: return
	var mask := mask_at(w, x, y, shore if coast else paths)
	if coast and mask == 15: return # open water
	var file := str(w.map_data.era) + ("/coast-overlay-atlas.png" if coast else "/path-overlay-atlas.png")
	var sheet := AssetStore.get_v2_tex(file)
	if sheet == null: return
	var cell := Rect2(mask % 4 * 32, mask / 4 * 32, 32, 32)
	w.draw_texture_rect_region(sheet, Rect2(pos, Vector2(16, 16)), cell)
	if w.era_render_audit_enabled:
		w.era_render_audit.modules[file] = int(w.era_render_audit.modules.get(file, 0)) + 1

static func prop_file(id: String, file: String) -> String:
	if file == "past/pillar.png":
		if id == "past_cove": return "past/ship-mast.png"
		if id in ["deep_hollow", "hollow_b2", "hollow_b3"]: return "past/hollow-pillar.png"
	return file

static func draw_edges(w: Node2D, offset: Vector2) -> void:
	var paths: String = TRAILS.get(GameState.map_id, "")
	var shore: String = SHORES.get(GameState.map_id, "")
	var cold: bool = str(w.map_data.get("era", "")) == "future"
	var cavern: bool = GameState.map_id in CAVES
	var first_x := maxi(0, int(floorf(w.cam_offset.x / 8.0)) - 1)
	var first_y := maxi(0, int(floorf(w.cam_offset.y / 8.0)) - 1)
	for y in range(first_y, mini(w.map_h, first_y + 30)):
		for x in range(first_x, mini(w.map_w, first_x + 51)):
			var ch: String = w._tile_char(x, y)
			var p := Vector2(x * 16, y * 16) + offset
			var hash_value := posmod(x * 73 + y * 139 + x * y * 17, 101)
			var wall: bool = is_wall(ch) and not (GameState.map_id in TOWNS and ch == "H")
			if wall:
				# Shadow the wall mass, leaving the walkable footprint unchanged.
				w.draw_rect(Rect2(p, Vector2(16, 16)), Color(0.04, 0.06, 0.10, 0.28 if cavern else 0.16))
				var rim := Color("8dadaf") if cold else Color("b39a72")
				var face := Color("526c83") if cold else Color("64513e")
				if not is_wall(w._tile_char(x, y + 1)):
					w.draw_rect(Rect2(p + Vector2(0, 8), Vector2(16, 8)), face)
					w.draw_line(p + Vector2(0, 8), p + Vector2(16, 8), rim, 2)
					w.draw_line(p + Vector2(0, 15), p + Vector2(16, 15), Color("202735"), 2)
					if hash_value % 3 == 0:
						w.draw_line(p + Vector2(6, 10), p + Vector2(6, 14), Color(0.08, 0.1, 0.15, 0.5), 1)
				if not is_wall(w._tile_char(x - 1, y)):
					w.draw_line(p, p + Vector2(0, 16), rim, 2)
				if not is_wall(w._tile_char(x + 1, y)):
					w.draw_line(p + Vector2(15, 0), p + Vector2(15, 16), Color("26313e"), 2)
				continue
			if ch not in ["R", "H", "D", "T", "f", "p", "~"]:
				if is_wall(w._tile_char(x, y - 1)):
					w.draw_rect(Rect2(p, Vector2(16, 4)), Color(0.05, 0.08, 0.13, 0.24))
				if is_wall(w._tile_char(x - 1, y)):
					w.draw_rect(Rect2(p, Vector2(3, 16)), Color(0.05, 0.08, 0.13, 0.18))
			if not paths.is_empty() or not shore.is_empty():
				overlay(w, x, y, p, ch, paths, shore)

static func safe_detail(w: Node2D, center: Vector2) -> bool:
	# Keep decorations away from interactive objects and source transition pads.
	for collection in ["npcs", "foes", "bosses", "chests", "signs"]:
		for obj in w.map_data.get(collection, []):
			if center.distance_to(w._entity_px(obj)) < 22: return false
	for pad in w.map_data.get("pads", []):
		if w._pad_rect_px(pad).grow(12).has_point(center): return false
	return true

static func draw_ground_details(w: Node2D, offset: Vector2) -> void:
	var garden: bool = GameState.map_id in GARDENS
	var cold: bool = str(w.map_data.get("era", "")) == "future"
	var cavern: bool = GameState.map_id in CAVES
	var coast: bool = GameState.map_id in ["past_cove", "frozen_coast"]
	for y in range(2, w.map_h - 2, 2):
		for x in range(2, w.map_w - 2, 2):
			var ch: String = w._tile_char(x, y)
			if ch not in [",", "n", "_", "s"]: continue
			var h := posmod(x * 53 + y * 97 + x * y * 7, 113)
			if h > (43 if garden else 18): continue
			var center := Vector2(x * 8 + 4, y * 8 + 4)
			if not safe_detail(w, center): continue
			var file := "objects/grass-tuft-small.png"
			var size := Vector2(12, 12)
			var tint := Color.WHITE
			if garden:
				file = ["objects/grass-tuft-small.png", "objects/flowers-white-small.png", "objects/flowers-orange-small.png"][h % 3]
			elif cavern or coast:
				file = "ruins/rubble.png" if cavern else "objects/rocks.png"
				size = Vector2(18, 10) # low ground fragments, not new tall obstacles
				tint = Color(0.72, 0.88, 1.0, 0.85) if cold else Color(0.80, 0.76, 0.64, 0.8)
			elif cold and ch == "n":
				file = "objects/grass-tuft-small.png"
				tint = Color(0.64, 0.79, 0.87, 0.65)
			else: continue
			var tex := AssetStore.get_v2_tex(file)
			if tex != null:
				w.draw_texture_rect(tex, Rect2(center * 2 + offset - size * 0.5, size), false, tint)

static func append_scenery(w: Node2D, drawables: Array, offset: Vector2) -> void:
	if GameState.map_id in TOWNS:
		# Roof runs describe the original seven-tile building footprints.
		for y in range(w.map_h):
			for x in range(w.map_w):
				if w._tile_char(x, y) != "R" or w._tile_char(x - 1, y) == "R" or w._tile_char(x, y - 1) == "R": continue
				var foot := Vector2(x * 16 + 56, (y + 3) * 16) + offset
				if GameState.map_id == "village_a":
					var tex := AssetStore.get_v2_tex("objects/house-1.png" if x < 15 else "objects/house-2.png")
					drawables.append({"y": foot.y, "pos": foot - Vector2(56, 100), "size": Vector2(112, 100), "tex": tex})
				else:
					var file := "future/house-1.png" if x < 15 else "future/house-2.png"
					var size := Vector2(112, 82)
					drawables.append({"y": foot.y, "pos": foot - Vector2(56, size.y), "size": size, "tex": AssetStore.get_v2_tex(file), "era_art": file})
	var tree := AssetStore.get_v2_tex("future/tree.png")
	for y in range(0, w.map_h, 2):
		for x in range(0, w.map_w, 2):
			if w._tile_char(x, y) not in ["T", "f", "p"]: continue
			var past: bool = str(w.map_data.get("era", "")) == "past"
			var size := Vector2(64, 96)
			var tex: Texture2D = tree
			if past:
				tex = AssetStore.get_v2_tex("objects/tree-oak.png" if posmod(x * 7 + y * 3, 5) < 3 else "objects/tree-golden.png")
				size = Vector2(72, 84) if posmod(x * 7 + y * 3, 5) < 3 else Vector2(64, 78)
			var foot := Vector2(x * 16 + 16, y * 16 + 32) + offset
			if tex != null: drawables.append({"y": foot.y, "pos": foot - Vector2(size.x / 2, size.y - 8), "size": size, "tex": tex})
