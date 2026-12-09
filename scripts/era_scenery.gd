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

static func draw_edges(w: Node2D, offset: Vector2, overworld: bool = false) -> void:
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
			if wall and not overworld:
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
			if not overworld and ch not in ["R", "H", "D", "T", "f", "p", "~"]:
				if is_wall(w._tile_char(x, y - 1)):
					w.draw_rect(Rect2(p, Vector2(16, 4)), Color(0.05, 0.08, 0.13, 0.24))
				if is_wall(w._tile_char(x - 1, y)):
					w.draw_rect(Rect2(p, Vector2(3, 16)), Color(0.05, 0.08, 0.13, 0.18))
			var water: bool = ch == "~" or (overworld and cold and ch == "I")
			if water:
				var edge := Color("b5d6df") if cold else Color("a4c6af")
				for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var neighbor: String = w._tile_char(x + direction.x, y + direction.y)
					if neighbor == "~" or (overworld and cold and neighbor == "I"): continue
					var start := p + Vector2(0, 2)
					var end := p + Vector2(16, 2)
					if direction == Vector2i.DOWN: start = p + Vector2(0, 14); end = p + Vector2(16, 14)
					elif direction == Vector2i.LEFT: start = p + Vector2(2, 0); end = p + Vector2(2, 16)
					elif direction == Vector2i.RIGHT: start = p + Vector2(14, 0); end = p + Vector2(14, 16)
					w.draw_line(start, end, Color(0.03, 0.15, 0.20, 0.55), 4)
					w.draw_line(start, end, edge, 1)
			if not overworld and ch in ["s", "m", "."] and GameState.map_id in TOWNS + ["old_forest", "frozen_forest"]:
				var edge_color := Color(0.35, 0.46, 0.52, 0.4) if cold else Color(0.29, 0.32, 0.16, 0.38)
				if w._tile_char(x - 1, y) in [",", "n"]: w.draw_line(p, p + Vector2(0, 16), edge_color, 2)
				if w._tile_char(x + 1, y) in [",", "n"]: w.draw_line(p + Vector2(15, 0), p + Vector2(15, 16), edge_color, 2)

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
					drawables.append({"y": foot.y, "pos": foot, "era_building": true})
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

static func draw_frozen_house(w: Node2D, foot: Vector2) -> void:
	# Build depth from the delivered frozen-town stone and roof cells.
	# The seven-tile footprint and doorway center remain exactly source-aligned.
	var left := foot - Vector2(56, 0)
	w.draw_rect(Rect2(left + Vector2(-2, -34), Vector2(116, 36)), Color("27333e"))
	for col in range(7):
		var wall := AssetStore.get_present_terrain("future/town/wall-variants.png", col % 3)
		var roof := AssetStore.get_present_terrain("future/town/roof-variants.png", col % 3)
		if wall != null: w.draw_texture_rect(wall, Rect2(left + Vector2(col * 16, -32), Vector2(16, 32)), false)
		if roof != null: w.draw_texture_rect(roof, Rect2(left + Vector2(col * 16, -72), Vector2(16, 40)), false)
		w.draw_rect(Rect2(left + Vector2(col * 16, -72), Vector2(16, 3 + col % 3)), Color("dbe9ed"))
		if col % 2 == 0:
			w.draw_rect(Rect2(left + Vector2(col * 16 + 3, -34), Vector2(3, 6 + col % 3)), Color("b6d3e3"))
	w.draw_rect(Rect2(left + Vector2(-2, -34), Vector2(116, 3)), Color("4c6577"))
	for wx in [16, 80]:
		w.draw_rect(Rect2(left + Vector2(wx, -25), Vector2(16, 16)), Color("273746"))
		w.draw_rect(Rect2(left + Vector2(wx + 2, -23), Vector2(12, 11)), Color("a7bbc5"))
		w.draw_line(left + Vector2(wx + 8, -23), left + Vector2(wx + 8, -12), Color("4c6577"), 2)
		w.draw_rect(Rect2(left + Vector2(wx - 1, -9), Vector2(18, 3)), Color("dbe9ed"))
	var door := AssetStore.get_contract_frame("future/door.png")
	if door != null: w.draw_texture_rect(door, Rect2(foot - Vector2(12, 32), Vector2(24, 32)), false)
