extends Node

# Opt-in runtime evidence for the private consolidated art sweep.
var audit_fallbacks_enabled := false
var audit_fallbacks: Dictionary = {}

## AssetStore: loads DeepSeek's real SNES PNG sheets from res://assets/ (per export/CONTRACT.md)
## with safe cached horizontal flips (no negative-width Rect2 artifacts), bespoke pixel-art
## vine gate & walk-on pad/road-exit art, and procedural fallbacks for any unexported sprites.

var _cache: Dictionary = {}
var _sheets: Dictionary = {}
var _flipped: Dictionary = {}
var using_external_assets: bool = false
var has_art_v2: bool = false
var art_v2_manifest: Dictionary = {}
var _v2_meta_by_file: Dictionary = {}

const C_CLEAR := Color(0, 0, 0, 0)
const C_OUTLINE := Color("#161922")
const C_GRASS_A := Color("#4ea44c")
const C_GRASS_B := Color("#3e8c40")
const C_GRASS_HI := Color("#72c45e")
const C_FLOWER_Y := Color("#f7dc6f")
const C_FLOWER_P := Color("#f28ca8")
const C_PATH_A := Color("#d7b57c")
const C_PATH_B := Color("#be9860")
const C_TREE_DK := Color("#1f5734")
const C_TREE_MD := Color("#2e7a43")
const C_TREE_HI := Color("#4da356")
const C_TRUNK := Color("#6b4428")
const C_WATER_A := Color("#2b7ec9")
const C_WATER_B := Color("#4ca3e3")
const C_WATER_HI := Color("#a5defa")
const C_ROOF_A := Color("#a63c3c")
const C_ROOF_B := Color("#cc5747")
const C_WALL_A := Color("#e5d7b8")
const C_WALL_B := Color("#c4b28e")
const C_DOOR := Color("#5c3a21")
const C_VINE_DK := Color("#1c4a24")
const C_VINE_MD := Color("#3a9138")
const C_VINE_HI := Color("#7ad656")
const C_VINE_FL := Color("#ffe67a")
const C_VINE_PK := Color("#f598b5")
const C_STONE_DK := Color("#4b5463")
const C_STONE_MD := Color("#7b8799")
const C_STONE_HI := Color("#b8c4d4")
const C_SKIN := Color("#f7cfa4")
const C_SKIN_SH := Color("#d9a273")
const C_GOLD := Color("#f4cf47")
const C_PORTAL_A := Color("#522ea3")
const C_PORTAL_B := Color("#9b6ff2")

const HERO_ROW := {"mage": 0, "warrior": 1, "rogue": 2, "priest": 3}


func _ready() -> void:
	using_external_assets = _load_sheet("res://assets/sprites/heroes.png") != null
	_load_art_v2_manifest()


func _load_art_v2_manifest() -> void:
	var mpath := "res://assets/art_v2/MANIFEST.json"
	if not FileAccess.file_exists(mpath):
		has_art_v2 = false
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(mpath))
	if parsed is Dictionary:
		art_v2_manifest = parsed
		_v2_meta_by_file.clear()
		for a in art_v2_manifest.get("assets", []):
			if a is Dictionary and a.has("file"):
				_v2_meta_by_file[str(a["file"])] = a
		has_art_v2 = _load_sheet("res://assets/art_v2/terrain/grass.png") != null and _load_sheet("res://assets/art_v2/characters/hero.png") != null


func get_v2_asset_meta(rel_file: String) -> Dictionary:
	return _v2_meta_by_file.get(rel_file, {})


func get_v2_town_manifest() -> Dictionary:
	return art_v2_manifest.get("town_a", {})


func get_v2_tex(rel_path: String) -> Texture2D:
	return _load_sheet("res://assets/art_v2/" + rel_path)


func get_v2_grass_variant(variant_idx: int) -> Texture2D:
	var v := posmod(variant_idx, 6)
	var key := "v2_grass_var:%d" % v
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("terrain/grass-variants.png")
	if sheet != null:
		var tex := _atlas(sheet, Rect2(v * 32, 0, 32, 32))
		_cache[key] = tex
		return tex
	return get_v2_tex("terrain/grass.png")


func get_v2_path_tile(mask: int) -> Texture2D:
	var m := clampi(mask, 0, 15)
	var key := "v2_path_ov:%d" % m
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("terrain/path-overlay-atlas.png")
	if sheet == null:
		sheet = get_v2_tex("terrain/path-atlas.png")
	if sheet == null:
		return null
	var col := m % 4
	var row := m / 4
	var tex := _atlas(sheet, Rect2(col * 32, row * 32, 32, 32))
	_cache[key] = tex
	return tex


func get_v2_pond_frame(frame: int) -> Texture2D:
	var f := posmod(frame, 4)
	var key := "v2_pond:%d" % f
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("terrain/pond.png")
	if sheet == null:
		return null
	var tex := _atlas(sheet, Rect2(f * 64, 0, 64, 64))
	_cache[key] = tex
	return tex


func get_v2_pond_lilies_tex() -> Texture2D:
	## 64x64 transparent overlay of crisp art-v2 pixel lily pads (one with a pink water-lily blossom)
	## floating cleanly inside the Turtle Town stone-rimmed pond.
	var key := "v2_custom:pond_lilies"
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var c_out := Color("#153322")
	var c_sh := Color(0.04, 0.16, 0.28, 0.50)
	var c_dk := Color("#266b2d")
	var c_md := Color("#4aa63c")
	var c_hi := Color("#88d954")
	var c_pk := Color("#f58ab0")
	var c_lt := Color("#ffd6e6")
	var c_gd := Color("#ffe978")

	# 4 notched round lily pads positioned inside the stone rim (x=10..53, y=10..53)
	var pads: Array = [
		{"cx": 18.0, "cy": 18.0, "rx": 6.0, "ry": 5.0, "notch": 1, "bloom": true},
		{"cx": 46.0, "cy": 22.0, "rx": 5.0, "ry": 4.0, "notch": -1, "bloom": false},
		{"cx": 21.0, "cy": 45.0, "rx": 5.5, "ry": 4.5, "notch": 1, "bloom": false},
		{"cx": 44.0, "cy": 46.0, "rx": 6.0, "ry": 5.0, "notch": -1, "bloom": true},
	]
	for p in pads:
		var cx: float = p["cx"]
		var cy: float = p["cy"]
		var rx: float = p["rx"]
		var ry: float = p["ry"]
		var n_dir: int = int(p["notch"])
		# Subtle water shadow beneath pad
		for y in range(int(cy - ry), int(cy + ry) + 3):
			for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
				var dx := (float(x) - cx) / rx
				var dy := (float(y) - (cy + 1.5)) / ry
				if dx * dx + dy * dy <= 1.05:
					img.set_pixel(x, y, c_sh)
		# Crisp outlined notched lily pad leaf
		for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
			for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
				var dx := (float(x) - cx) / rx
				var dy := (float(y) - cy) / ry
				var d2 := dx * dx + dy * dy
				if d2 > 1.25:
					continue
				# Classic V-notch slice on one side of the lily pad
				if (float(x) - cx) * float(n_dir) > 0.5 and absf(float(y) - cy) <= 1.1:
					continue
				if d2 > 0.78:
					img.set_pixel(x, y, c_out)
				elif dy < -0.25 or dx < -0.25:
					img.set_pixel(x, y, c_hi if (dx + dy < -0.55) else c_md)
				elif dy > 0.35:
					img.set_pixel(x, y, c_dk)
				else:
					img.set_pixel(x, y, c_md)
		# Tiny pink water-lily blossom on two pads
		if bool(p["bloom"]):
			var bx := int(cx) - n_dir
			var by := int(cy) - 1
			_fill_rect(img, bx - 2, by - 1, 5, 3, c_pk)
			_fill_rect(img, bx - 1, by - 2, 3, 5, c_pk)
			img.set_pixel(bx - 1, by - 1, c_lt)
			img.set_pixel(bx + 1, by - 1, c_lt)
			img.set_pixel(bx, by, c_gd)

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_v2_grove_floor_variant(idx: int) -> Texture2D:
	var v := posmod(idx, 6)
	var key := "v2_grove_floor:%d" % v
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("forest/grove-floor.png")
	if sheet != null and sheet.get_width() >= 192:
		var tex := _atlas(sheet, Rect2(v * 32, 0, 32, 32))
		_cache[key] = tex
		return tex
	return get_v2_grass_variant(v)


func get_v2_grove_path_tile(mask: int) -> Texture2D:
	var m := clampi(mask, 0, 15)
	var key := "v2_grove_path:%d" % m
	if _cache.has(key):
		return _cache[key]
	var atlas_tex := get_v2_tex("forest/grove-path.png")
	if atlas_tex != null and atlas_tex.get_width() >= 128 and atlas_tex.get_height() >= 128:
		var col := m % 4
		var row := m / 4
		var tex := _atlas(atlas_tex, Rect2(col * 32, row * 32, 32, 32))
		_cache[key] = tex
		return tex
	return get_v2_path_tile(m)


func get_v2_forest_exit_tex(dir: String) -> Texture2D:
	var fname := "forest/exit-west.png" if dir == "west" else "forest/exit-east.png"
	var ext := get_v2_tex(fname)
	if ext != null:
		return ext
	return get_v2_west_signpost_tex() if dir == "west" else get_v2_east_signpost_tex()


func get_v2_lookout_sparkle_tex() -> Texture2D:
	return get_v2_tex("forest/lookout-sparkle.png")


func get_v2_char_frame(role: String, dir: int = 0, walk_step: int = 0, is_moving: bool = false) -> Texture2D:
	# dir uses GameState.face: 0=down, 1=up, 2=left, 3=right
	# Besty's MANIFEST row order: 0=down, 1=left, 2=right, 3=up; cols: 0=idle, 1=step_a, 2=step_b
	var row := 0
	match dir:
		0: row = 0 # down
		2: row = 1 # left
		3: row = 2 # right
		1: row = 3 # up
	var seq: Array[int] = [1, 0, 2, 0]
	var col := seq[posmod(walk_step, 4)] if is_moving else 0

	var file := ""
	var multi := false
	match role:
		"hero", "warrior":
			file = "characters/hero.png"; multi = true
		"mage":
			file = "characters/mage.png"; multi = true
		"warlock":
			file = "characters/warlock.png"; multi = true
		"rogue":
			file = "characters/rogue.png"; multi = true
		"priest":
			file = "characters/priest.png"; multi = true
		"waterys":
			file = "characters/waterys.png"; multi = true
		"smith":
			file = "characters/smith.png"; multi = true
		"tuck":
			file = "characters/foreman.png"
		"meril":
			file = "characters/apron-girl.png"
		"mabel", "nell", "brindleold", "dot", "pipold", "gus", "tilly", "wade", "rowan", "fenna", "moss", "bram", "wren", "tamsin", "ysolde":
			file = "characters/" + role + ".png"; multi = true
		"pip":
			file = "characters/child.png"
		"deified":
			file = "characters/deified.png"; multi = true
		"gamer", "gamersnacks":
			file = "characters/gamersnacks.png"; multi = true
		"akhir":
			file = "characters/akhir.png"; multi = true
		_:
			return null

	var sheet := get_v2_tex(file)
	if sheet == null:
		if role == "gamer" or role == "gamersnacks":
			return _get_placeholder_v2_gamer_frame(dir, col)
		if role == "akhir":
			return _get_placeholder_v2_akhir()
		return null
	if not multi or sheet.get_width() < 96 or sheet.get_height() < 128:
		return sheet
	var cols := maxi(1, sheet.get_width() / 48)
	var rows_cnt := maxi(1, sheet.get_height() / 64)
	var c := clampi(col, 0, cols - 1)
	var r := clampi(row, 0, rows_cnt - 1)
	var key := "v2_char:%s:%d:%d" % [file, r, c]
	if _cache.has(key):
		return _cache[key]
	var tex := _atlas(sheet, Rect2(c * 48, r * 64, 48, 64))
	_cache[key] = tex
	return tex


func get_v2_dog_frame(dir: int = 3, walk_step: int = 0, is_moving: bool = false, coat_override: int = -1) -> Texture2D:
	## Loads Coldmountain's art-v2 sheet matching the chosen coat color (0=Brown, 1=Snowy White, 2=Sunset Gold).
	var coat_idx := coat_override if coat_override >= 0 else (GameState.coat if has_node("/root/GameState") else 0)
	coat_idx = clampi(coat_idx, 0, 2)
	var coat_files: Array[String] = [
		"characters/coldmountain-brown.png",
		"characters/coldmountain-snowy-white.png",
		"characters/coldmountain-sunset-gold.png",
	]
	var rel := coat_files[coat_idx]
	var sheet := get_v2_tex(rel)
	if sheet == null:
		rel = "characters/coldmountain.png"
		sheet = get_v2_tex(rel)
	if sheet == null:
		rel = "characters/dog.png"
		sheet = get_v2_tex(rel)
	if sheet == null:
		return null
	var fw := 48
	var fh := 64
	var meta := get_v2_asset_meta(rel)
	if not meta.is_empty() and meta.has("frame_size"):
		var fs: Array = meta["frame_size"]
		fw = int(fs[0])
		fh = int(fs[1])
	var cols := maxi(1, sheet.get_width() / fw)
	var rows_cnt := maxi(1, sheet.get_height() / fh)
	var row := 0
	if rows_cnt >= 4:
		match dir:
			0: row = 0
			2: row = 1
			3: row = 2
			1: row = 3
	var seq: Array[int] = [1, 0, 2, 0]
	var col := (seq[posmod(walk_step, 4)] % cols) if (is_moving and cols > 1) else 0
	var key := "v2_dog:%d:%d:%d" % [coat_idx, row, col]
	if _cache.has(key):
		return _cache[key]
	var tex := _atlas(sheet, Rect2(col * fw, row * fh, fw, fh))
	_cache[key] = tex
	return tex


func get_v2_drazkul_frame(frame: int = 0) -> Texture2D:
	## Loads Besty's 80x96 two-headed Drazkul sheet (frame 0=idle, 1=talk, anchor [40, 92]).
	var f := posmod(frame, 2)
	var key := "v2_drazkul:%d" % f
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("characters/drazkul.png")
	if sheet == null or sheet.get_width() < 160 or sheet.get_height() < 96:
		return null
	var tex := _atlas(sheet, Rect2(f * 80, 0, 80, 96))
	_cache[key] = tex
	return tex


func warlock_battle_frame(phase: float) -> Texture2D:
	var col := 0 if phase <= -0.94 or phase >= 0.66 else (1 if phase < -0.25 else 2)
	var key := "morrow_cast_%d" % col
	if not _cache.has(key):
		_cache[key] = _atlas(get_v2_tex("characters/warlock_cast.png"), Rect2(col*48,0,48,64))
	return _cache[key]


func get_v2_waterys_battle_frame(is_casting: bool = false) -> Texture2D:
	## Loads Besty's newly drawn 96x128 battle/waterys-ruins.png (frame 0=ready, 1=cast, anchor [48, 120]).
	var f := 1 if is_casting else 0
	var key := "v2_waterys_battle:%d" % f
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("battle/waterys-ruins.png")
	if sheet != null and sheet.get_width() >= 192 and sheet.get_height() >= 128:
		var tex := _atlas(sheet, Rect2(f * 96, 0, 96, 128))
		_cache[key] = tex
		return tex
	return get_v2_char_frame("waterys", 3, 0, false)


func get_v2_ruins_tile_variant(kind: String, idx: int) -> Texture2D:
	## Loads 32x32 Ruins terrain variants from ruins/{floor,path,sand,wall}-variants.png (3 frames across).
	var v := posmod(idx, 3)
	var key := "v2_ruins_tile:%s:%d" % [kind, v]
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("ruins/%s-variants.png" % kind)
	if sheet == null or sheet.get_width() < 96 or sheet.get_height() < 32:
		return null
	var tex := _atlas(sheet, Rect2(v * 32, 0, 32, 32))
	_cache[key] = tex
	return tex


func get_v2_ch2_tile_variant(zone: String, kind: String, idx: int) -> Dictionary:
	## Loads 32x32 Chapter 2 terrain variants (96x32, 3x 32x32 frames across at x=0,32,64) with
	## automatic fallback to ruins/{floor,wall}-variants.png (tinted by WorldView only when is_custom==false).
	var v := posmod(idx, 3)
	var candidates: Array[String] = []
	match zone:
		"cave_d":
			candidates = ["cave/%s-variants.png" % kind]
		"cave_d_b2":
			candidates = ["past/cave/%s-variants.png" % kind]
		"cave_d_b3":
			candidates = ["future/cave/%s-variants.png" % kind]
		"cave_d_b4":
			candidates = ["past/hollow/%s-variants.png" % kind]
		"mine_e":
			candidates = ["mine/%s-variants.png" % kind]
		"mine_depths":
			candidates = ["mine/depths-%s-variants.png" % kind, "mine/%s-variants.png" % kind]
		"shrine_f":
			candidates = ["shrine/%s-variants.png" % kind]
		"portal_hub":
			candidates = ["hub/%s-variants.png" % kind]
	for rel in candidates:
		var sheet := get_v2_tex(rel)
		if sheet != null and sheet.get_width() >= 96 and sheet.get_height() >= 32:
			var ckey := "v2_ch2_tile:%s:%d" % [rel, v]
			if not _cache.has(ckey):
				_cache[ckey] = _atlas(sheet, Rect2(v * 32, 0, 32, 32))
			return {"tex": _cache[ckey], "is_custom": true}
	return {"tex": get_v2_ruins_tile_variant(kind, v), "is_custom": false}


func get_v2_mine_metal_block_tex() -> Texture2D:
	## Optional 32x32 industrial hazard/metal block for Frostcopper Depths 'L' tiles (drop-in mine/metal-block.png).
	var ext := get_v2_tex("mine/metal-block.png")
	if ext != null and ext.get_width() >= 32 and ext.get_height() >= 32:
		return ext
	return null


func get_v2_zone_pillar_tex(zone: String) -> Texture2D:
	## Optional 48x80 zone pillar (anchor [24,76]): shrine/pillar.png or mine/pillar.png; falls back to ruins/pillar.png.
	if zone == "shrine_f":
		var sp := get_v2_tex("shrine/pillar.png")
		if sp != null:
			return sp
	elif zone == "mine_depths" or zone == "mine_e":
		var mp := get_v2_tex("mine/pillar.png")
		if mp != null:
			return mp
	return get_v2_tex("ruins/pillar.png")


func get_v2_shrine_altar_tex(lit: bool) -> Texture2D:
	## Optional 128x64 (2x 64x64: col 0=dim, col 1=Warm Ember lit) or single 64x64 shrine/altar.png; falls back to ruins/altar.png.
	var sheet := get_v2_tex("shrine/altar.png")
	if sheet != null and sheet.get_width() >= 128 and sheet.get_height() >= 64:
		var col := 1 if lit else 0
		var key := "v2_shrine_altar:%d" % col
		if not _cache.has(key):
			_cache[key] = _atlas(sheet, Rect2(col * 64, 0, 64, 64))
		return _cache[key]
	if sheet != null:
		return sheet
	return get_v2_tex("ruins/altar.png")


func get_v2_hub_era_pad_tex(era_idx: int) -> Texture2D:
	## Optional 192x64 (3x 64x64: col 0=Past, col 1=Present, col 2=Future) hub/era-pads.png; falls back to objects/portal-pad.png.
	var col := clampi(era_idx, 0, 2)
	var sheet := get_v2_tex("hub/era-pads.png")
	if sheet != null and sheet.get_width() >= 192 and sheet.get_height() >= 64:
		var key := "v2_hub_era_pad:%d" % col
		if not _cache.has(key):
			_cache[key] = _atlas(sheet, Rect2(col * 64, 0, 64, 64))
		return _cache[key]
	return get_v2_tex("objects/portal-pad.png")


func get_v2_ruins_sand_edge_tile(mask: int, variant: int, sub_x: int = 0, sub_y: int = 0) -> Texture2D:
	## Soft wind-blown golden sand autotile (16x16 exact 1:1 sub-crop of Besty's 32x32 sand-variants.png)
	## with undulating feathered edges + scattered sand grains on non-sand sides to hide square boundaries!
	var m := clampi(mask, 0, 15)
	var v := posmod(variant, 3)
	var sx := posmod(sub_x, 2)
	var sy := posmod(sub_y, 2)
	var key := "v2_ruins_sand_edge:%d:%d:%d:%d" % [m, v, sx, sy]
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("ruins/sand-variants.png")
	if sheet == null or sheet.get_width() < 96 or sheet.get_height() < 32:
		return null
	var src_img := sheet.get_image()
	var out := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var ox := v * 32 + sx * 16
	var oy := sy * 16
	var has_n := (m & 1) != 0
	var has_e := (m & 2) != 0
	var has_s := (m & 4) != 0
	var has_w := (m & 8) != 0
	for y in range(16):
		for x in range(16):
			var c := src_img.get_pixel(ox + x, oy + y)
			var dist := 99.0
			if not has_n:
				dist = minf(dist, float(y))
			if not has_s:
				dist = minf(dist, float(15 - y))
			if not has_w:
				dist = minf(dist, float(x))
			if not has_e:
				dist = minf(dist, float(15 - x))
			# Soft rounded outer corner fade when two adjacent sides are open
			if not has_n and not has_w:
				dist = minf(dist, Vector2(float(x) - 5.5, float(y) - 5.5).length() - 5.5 + 5.5)
				dist = minf(dist, float(x + y) * 0.58)
			if not has_n and not has_e:
				dist = minf(dist, float((15 - x) + y) * 0.58)
			if not has_s and not has_w:
				dist = minf(dist, float(x + (15 - y)) * 0.58)
			if not has_s and not has_e:
				dist = minf(dist, float((15 - x) + (15 - y)) * 0.58)
			var wave := 2.1 * sin(float(x + sx * 16) * 0.34 + float(y + sy * 16) * 0.28 + float(v) * 1.9) + 0.9 * cos(float(x - y) * 0.45 + float(m))
			var eff := dist + wave
			var grain := posmod(x * 37 + y * 53 + v * 17 + m * 11, 13)
			var a := 1.0
			if eff < 1.8:
				a = 0.0 if grain > 2 else 0.42
			elif eff < 3.6:
				a = 0.32 if grain > 5 else 0.68
			elif eff < 5.6:
				a = 0.68 if grain > 8 else 0.92
			if a <= 0.01:
				out.set_pixel(x, y, C_CLEAR)
			else:
				var warm := 0.95 if a < 0.78 else 1.0
				out.set_pixel(x, y, Color(c.r * warm, c.g * warm, c.b * 0.92, a))
	var tex := ImageTexture.create_from_image(out)
	_cache[key] = tex
	return tex


func get_v2_foe_field_meta(enemy_key: String) -> Dictionary:
	## Manifest entry of a monster's party-scale field sheet (field/<key>.png), or {} when it still uses the old 32x32 art.
	if get_v2_tex("field/%s.png" % enemy_key) == null:
		return {}
	return get_v2_asset_meta("field/%s.png" % enemy_key)


func get_v2_foe_foot(enemy_key: String, tex: Texture2D) -> Vector2:
	## Where the feet sit inside a field frame: the manifest anchor of a field sheet; old 32x32 art keeps its 4 px drop.
	var meta := get_v2_foe_field_meta(enemy_key)
	if not meta.is_empty() and meta.has("anchor"):
		var a: Array = meta["anchor"]
		return Vector2(float(a[0]), float(a[1]))
	var sz := Vector2(32.0, 32.0) if tex == null else Vector2(tex.get_width(), tex.get_height())
	return Vector2(sz.x * 0.5, sz.y - 4.0)


func get_v2_foe_frame(enemy_key: String, frame: int = 0, facing_right: bool = false, blink: bool = false) -> Texture2D:
	## Auto-loads the field sheets: field/<key>.png (48x48 cells, row 0 faces left, row 1 right, 4 walk frames and a blink
	## frame), else Besty's older art-v2 overworld sheets (32x32 forest|ruins|coast/*.png, one facing).
	if enemy_key == "the_placeholder" and get_v2_tex("field/the_placeholder.png") == null:
		var ph := get_v2_tex("spire/the_placeholder.png")
		if ph != null:
			return ph
		var mim := GameState.spire.last_enemy if GameState != null and GameState.spire != null else "mossling"
		if mim == "the_placeholder" or mim.is_empty():
			mim = "mossling"
		return get_v2_foe_frame(mim, frame, facing_right, blink)
	if enemy_key == "clockwork_concierge" and get_v2_tex("field/clockwork_concierge.png") == null:
		var cc := get_v2_tex("spire/clockwork_concierge.png")
		if cc != null:
			return cc
		return get_v2_foe_frame("warden", frame, facing_right, blink)
	if enemy_key == "overdue_librarian" and get_v2_tex("field/overdue_librarian.png") == null:
		var ol := get_v2_tex("spire/wing2/overdue_librarian.png")
		if ol != null:
			return ol
		return get_v2_foe_frame("hr_shade", frame, facing_right, blink)
	if enemy_key == "tidebinder" and get_v2_tex("field/tidebinder.png") == null:
		var tb_key := "tidebinder_future" if (GameState != null and GameState.spire != null and GameState.spire.era == 2) else "tidebinder_past"
		if get_v2_tex("field/%s.png" % tb_key) != null:
			return get_v2_foe_frame(tb_key, frame, facing_right, blink)
		return get_v2_foe_frame("frost_wraith", frame, facing_right, blink)
	var rels: Array[String] = [
		"field/%s.png" % enemy_key,
		"coast/%s.png" % enemy_key,
		"dungeon/%s.png" % enemy_key,
		"ruins/%s.png" % enemy_key,
		"forest/%s.png" % enemy_key,
		"characters/%s.png" % enemy_key,
		"objects/%s.png" % enemy_key,
		"enemies/%s.png" % enemy_key,
	]
	for rel in rels:
		var sheet := get_v2_tex(rel)
		if sheet == null:
			continue
		var meta := get_v2_asset_meta(rel)
		var fw := sheet.get_width()
		var fh := sheet.get_height()
		var frames := 1
		if not meta.is_empty() and meta.has("frame_size"):
			var fs: Array = meta["frame_size"]
			fw = int(fs[0])
			fh = int(fs[1])
			frames = maxi(1, int(meta.get("frames", sheet.get_width() / maxi(1, fw))))
		elif sheet.get_width() >= sheet.get_height() * 2:
			fw = sheet.get_height()
			frames = maxi(1, sheet.get_width() / maxi(1, fw))
		var col := posmod(frame, frames)
		var row := 0
		if not meta.is_empty():
			if blink and meta.has("blink_frame"):
				col = int(meta["blink_frame"])
			var dirs: Array = meta.get("directions", [])
			if facing_right and dirs.size() >= 2:
				row = 1
		var key := "v2_foe:%s:%d:%d" % [rel, col, row]
		if _cache.has(key):
			return _cache[key]
		var tex := _atlas(sheet, Rect2(col * fw, row * fh, fw, fh))
		_cache[key] = tex
		return tex
	if enemy_key == "gull":
		return _get_placeholder_v2_gull(32, frame % 2 == 1, false)
	if enemy_key == "captain":
		return _get_placeholder_v2_gull(48, frame % 2 == 1, true)
	if enemy_key in ["shade", "mole", "drone", "wisp", "kingbat", "warden", "foreman"]:
		return _get_placeholder_v2_dungeon_foe(enemy_key, 48 if enemy_key in ["kingbat", "warden", "foreman"] else 32, frame % 2 == 1)
	return null


func get_v2_battle_foe_frame(enemy_key: String, is_hit: bool = false) -> Texture2D:
	## Auto-loads Besty's 64x64+ battle/*.png (frame 0=idle, 1=hit); falls back to clear Style-2 placeholders.
	var rel := "battle/%s.png" % enemy_key
	var sheet := get_v2_tex(rel)
	if sheet == null:
		if enemy_key == "overdue_librarian":
			return get_v2_battle_foe_frame("hr_shade", is_hit)
		if enemy_key in ["tidebinder", "tidebinder_past", "tidebinder_future"]:
			var tb := get_v2_tex("battle/tidebinder.png")
			if tb != null and enemy_key != "tidebinder":
				return get_v2_battle_foe_frame("tidebinder", is_hit)
			return get_v2_battle_foe_frame("frost_wraith", is_hit)
	if sheet != null and sheet.get_width() >= 128 and sheet.get_height() >= 64:
		var col := 1 if is_hit else 0
		var key := "v2_bfoe:%s:%d" % [enemy_key, col]
		if _cache.has(key):
			return _cache[key]
		var fw := sheet.get_width() / 2
		var fh := sheet.get_height()
		var tex := _atlas(sheet, Rect2(col * fw, 0, fw, fh))
		_cache[key] = tex
		return tex
	if enemy_key == "gull":
		return _get_placeholder_v2_gull(64, is_hit, false)
	if enemy_key == "captain":
		return _get_placeholder_v2_gull(80, is_hit, true)
	if enemy_key == "foreman":
		return _get_placeholder_v2_dungeon_foe(enemy_key, 96, is_hit)
	if enemy_key in ["kingbat", "warden"]:
		return _get_placeholder_v2_dungeon_foe(enemy_key, 80, is_hit)
	if enemy_key in ["shade", "mole", "drone", "wisp"]:
		return _get_placeholder_v2_dungeon_foe(enemy_key, 64, is_hit)
	_record_art_fallback("battle-to-field:"+enemy_key)
	return get_v2_foe_frame(enemy_key, 1 if is_hit else 0)


func get_battle_dungeon_family(map_id: String) -> String:
	# Expanded floors share their dungeon's indoor art and missing-art fallback.
	if map_id == "cave_d" or map_id.begins_with("cave_d_"):
		return "cave"
	if map_id == "shrine_f" or map_id.begins_with("shrine_f_") or map_id == "locked_shrine" or map_id.begins_with("locked_shrine_") or map_id.begins_with("spire_"):
		return "shrine"
	if map_id == "mine_e" or map_id == "mine_depths" or map_id.begins_with("mine_b"):
		return "mine"
	return ""


func get_v2_battle_bg_tex(map_id: String = "") -> Texture2D:
	if map_id == "moonpaw": return get_v2_tex("moonpaw/lake.png")
	var dungeon_family := get_battle_dungeon_family(map_id)
	if not dungeon_family.is_empty():
		return get_v2_tex("battle/" + dungeon_family + "-background.png")
	if map_id.begins_with("mossback_f"):
		var moss_bg := get_v2_tex("battle/mossback-%s-background.png" % ("canopy" if map_id in ["mossback_f1", "mossback_f2"] else "heart"))
		if moss_bg != null:
			return moss_bg
	if map_id=="locked_shrine":
		return get_v2_tex("battle/future-shrine-background.png")
	if map_id=="frozen_coast":
		return get_v2_tex("battle/future-coast-background.png")
	if map_id in ["snowstorm_tower","tower_2f","tower_3f","boardroom"]:
		return get_v2_tex("battle/future-tower-background.png")
	if map_id == "buried_ruins":
		return get_v2_tex("battle/future-ruins-background.png")
	if map_id == "ice_cave":
		return get_v2_tex("battle/future-cave-background.png")
	if map_id in ["ow_past","village_a"]: return get_v2_tex("battle/past-world-background.png")
	if map_id in ["ow_future","frozen_town","warming_hut"]: return get_v2_tex("battle/future-world-background.png")
	if map_id in ["deep_hollow","hollow_b2","hollow_b3"]: return get_v2_tex("battle/past-hollow-background.png")
	if map_id in ["past_cave","past_shrine","past_temple","past_cove"]:
		return get_v2_tex("battle/"+map_id.replace("_","-")+"-background.png")
	if map_id == "old_forest":
		return get_v2_tex("battle/past-forest-background.png")
	if map_id == "frozen_forest":
		return get_v2_tex("battle/future-forest-background.png")
	if map_id in ["coast_g","secret_island"]:
		return get_v2_tex("battle/coast-background.png")
	if map_id == "portal_hub":
		return get_v2_tex("battle/hub-background.png")
	var rels: Array[String] = []
	if map_id == "ruins_c":
		rels.append("battle/ruins-background.png")
	rels.append_array([
		"battle/grove-background.png",
		"battle/grove-bg.png",
		"backgrounds/grove-battle.png",
		"terrain/grove-battle-bg.png",
	])
	for rel in rels:
		var tex := get_v2_tex(rel)
		if tex != null:
			return tex
	return null


func get_v2_ice_wall_tex() -> Texture2D:
	## 48x48 glittering ice wall barrier for Frostcopper Mine (drop-in hook dungeon/ice-wall.png).
	var key := "v2_ice_wall"
	if _cache.has(key):
		return _cache[key]
	var ext := get_v2_tex("dungeon/ice-wall.png")
	if ext != null:
		_cache[key] = ext
		return ext
	var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	_fill_rect(img, 2, 4, 44, 42, Color("#1f4c73"))
	_fill_rect(img, 4, 6, 40, 38, Color("#56b5e6"))
	_fill_rect(img, 6, 8, 36, 14, Color("#a3e4ff"))
	_fill_rect(img, 10, 10, 8, 28, Color("#d9f6ff"))
	_fill_rect(img, 26, 14, 6, 22, Color("#c2f0ff"))
	_fill_rect(img, 4, 36, 40, 8, Color("#2f7fb0"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_v2_ladder_tex() -> Texture2D:
	## 32x32 cavern wooden ladder for Frostcopper Mine <-> Frostcopper Depths (drop-in hook dungeon/ladder.png).
	var key := "v2_ladder"
	if _cache.has(key):
		return _cache[key]
	var ext := get_v2_tex("dungeon/ladder.png")
	if ext != null:
		_cache[key] = ext
		return ext
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	_fill_rect(img, 4, 2, 24, 28, Color("#17131c"))
	_fill_rect(img, 6, 2, 4, 28, Color("#7a4d24"))
	_fill_rect(img, 22, 2, 4, 28, Color("#7a4d24"))
	for ry in [5, 11, 17, 23]:
		_fill_rect(img, 8, ry, 16, 3, Color("#c9914f"))
		_fill_rect(img, 8, ry, 16, 1, Color("#e8be7d"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_v2_save_crystal_tex(frame: int = 0) -> Texture2D:
	## 32x40 glowing faceted save crystal (drop-in hook dungeon/save-crystal.png).
	var f := posmod(frame, 2)
	var key := "v2_save_crystal:%d" % f
	if _cache.has(key):
		return _cache[key]
	var ext := get_v2_tex("dungeon/save-crystal.png")
	if ext != null:
		_cache[key] = ext
		return ext
	var img := Image.create(32, 40, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var bob := 2 if f == 1 else 0
	var c1 := Color("#38c7f0") if f == 0 else Color("#6be0ff")
	var c2 := Color("#b8f5ff")
	var c3 := Color("#1c6da8")
	for dy in range(0, 26):
		var half := mini(dy + 1, 26 - dy) * 9 / 13
		var w := maxi(2, half * 2)
		var x0 := 16 - half
		_fill_rect(img, x0 - 1, 5 + dy + bob, w + 2, 1, C_OUTLINE)
		_fill_rect(img, x0, 5 + dy + bob, w, 1, c1)
		if half >= 3:
			_fill_rect(img, x0 + 1, 5 + dy + bob, maxi(1, half - 1), 1, c2)
			_fill_rect(img, 16 + half - 2, 5 + dy + bob, 2, 1, c3)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func _get_placeholder_v2_akhir() -> Texture2D:
	_record_art_fallback("_get_placeholder_v2_akhir")
	## Crisp 48x64 Style-2 placeholder for Akhir (anchor [24, 60]: teal & gold healer robes, serene posture).
	var key := "v2_ph_akhir"
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(48, 64, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	_fill_rect(img, 13, 27, 22, 33, C_OUTLINE)
	_fill_rect(img, 15, 29, 18, 29, Color("#2f877d"))
	_fill_rect(img, 21, 29, 6, 29, Color("#f2cf66"))
	_fill_rect(img, 14, 9, 20, 19, C_OUTLINE)
	_fill_rect(img, 16, 11, 16, 15, C_SKIN)
	_fill_rect(img, 15, 8, 18, 6, Color("#e8e4dc"))
	_fill_rect(img, 19, 17, 2, 3, C_OUTLINE)
	_fill_rect(img, 27, 17, 2, 3, C_OUTLINE)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func _get_placeholder_v2_dungeon_foe(ekey: String, sz: int, alt_frame: bool) -> Texture2D:
	_record_art_fallback("_get_placeholder_v2_dungeon_foe")
	## Clear Style-2 pixel placeholders for King Bat's Grotto / Tortuga Temple / Frostcopper Mine foes & bosses until Besty art lands.
	var key := "v2_ph_dfoe:%s:%d:%d" % [ekey, sz, 1 if alt_frame else 0]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var sc := float(sz) / 32.0
	var frect := func(x: float, y: float, w: float, h: float, col: Color) -> void:
		_fill_rect(img, int(round(x * sc)), int(round(y * sc)), maxi(1, int(round(w * sc))), maxi(1, int(round(h * sc))), col)
	var flash := Color("#ffe6d4") if alt_frame else Color.WHITE
	match ekey:
		"kingbat":
			var wing_y := 8.0 if not alt_frame else 13.0
			frect.call(1, wing_y, 11, 10, C_OUTLINE); frect.call(2, wing_y + 1, 9, 8, Color("#56327a").lerp(flash, 0.2 if alt_frame else 0.0))
			frect.call(20, wing_y, 11, 10, C_OUTLINE); frect.call(21, wing_y + 1, 9, 8, Color("#56327a").lerp(flash, 0.2 if alt_frame else 0.0))
			frect.call(9, 8, 14, 17, C_OUTLINE); frect.call(10, 9, 12, 15, Color("#6e3fa0"))
			frect.call(11, 3, 10, 6, C_OUTLINE); frect.call(12, 4, 8, 4, Color("#f2c84b")) # gold crown
			frect.call(12, 13, 3, 3, Color("#ffeb6b")); frect.call(17, 13, 3, 3, Color("#ffeb6b"))
		"warden":
			frect.call(7, 4, 18, 25, C_OUTLINE); frect.call(8, 5, 16, 23, Color("#3e2b66"))
			frect.call(10, 7, 12, 10, Color("#1c1433"))
			frect.call(12, 11, 3, 3, Color("#73f7ff")); frect.call(17, 11, 3, 3, Color("#73f7ff"))
			frect.call(6, 17, 20, 4, Color("#b589f5"))
		"foreman":
			# Huge industrial Snowstorm Drill Foreman mech with spinning drill nose & glowing visor!
			frect.call(4, 6, 24, 22, C_OUTLINE); frect.call(5, 7, 22, 20, Color("#58708a"))
			frect.call(7, 9, 18, 6, Color("#243342")); frect.call(9, 10, 14, 4, Color("#ff5442") if not alt_frame else Color("#ffde59"))
			frect.call(6, 18, 20, 4, Color("#f2c230")) # hazard stripe
			frect.call(1, 14, 7, 8, C_OUTLINE); frect.call(2, 15, 5, 6, Color("#b8d0e8")) # drill head
			frect.call(5, 27, 8, 4, C_OUTLINE); frect.call(19, 27, 8, 4, C_OUTLINE)
		"shade":
			frect.call(8, 5, 16, 22, C_OUTLINE); frect.call(9, 6, 14, 20, Color("#4c3c73"))
			frect.call(11, 11, 3, 3, Color("#9bf6ff")); frect.call(18, 11, 3, 3, Color("#9bf6ff"))
		"mole":
			frect.call(6, 10, 20, 17, C_OUTLINE); frect.call(7, 11, 18, 15, Color("#7d5e42"))
			frect.call(10, 16, 12, 6, Color("#e0b896")); frect.call(12, 14, 2, 2, C_OUTLINE); frect.call(18, 14, 2, 2, C_OUTLINE)
		"drone":
			frect.call(6, 8, 20, 14, C_OUTLINE); frect.call(7, 9, 18, 12, Color("#6fa0c7"))
			frect.call(11, 13, 10, 4, Color("#ff5e5e")); frect.call(14, 4, 4, 4, Color("#a3e4ff"))
		"wisp":
			frect.call(9, 6, 14, 20, C_OUTLINE); frect.call(10, 7, 12, 18, Color("#ff9f2e"))
			frect.call(12, 10, 8, 10, Color("#fff59d"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_v2_coast_water_frame(frame: int = 0) -> Texture2D:
	## 32x32 sunlit turquoise coastal water tile (drop-in hook coast/water-variants.png, else Style-2 procedural water).
	var f := posmod(frame, 4)
	var key := "v2_coast_water:%d" % f
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("coast/water-variants.png")
	if sheet != null and sheet.get_width() >= 128 and sheet.get_height() >= 32:
		var tex := _atlas(sheet, Rect2(f * 32, 0, 32, 32))
		_cache[key] = tex
		return tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var deep := Color("#166da8")
	var mid := Color("#1f8cc7")
	var bright := Color("#42b3e3")
	var crest := Color("#b8f0ff")
	for y in range(32):
		for x in range(32):
			var w := sin(float(x + f * 4) * 0.38 + float(y) * 0.22) + 0.5 * cos(float(y - f * 3) * 0.45)
			var col := mid
			if w > 0.92 and (y % 8 == 2 or y % 8 == 3):
				col = crest
			elif w > 0.35:
				col = bright
			elif w < -0.55:
				col = deep
			img.set_pixel(x, y, col)
	var out_tex := ImageTexture.create_from_image(img)
	_cache[key] = out_tex
	return out_tex


func get_v2_coast_picnic_tex() -> Texture2D:
	## 64x48 sunny coastal picnic blanket + wicker basket + chips (drop-in hook coast/picnic.png).
	var key := "v2_coast_picnic"
	if _cache.has(key):
		return _cache[key]
	var ext := get_v2_tex("coast/picnic.png")
	if ext != null:
		_cache[key] = ext
		return ext
	var img := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	# Soft drop shadow under blanket
	_fill_rect(img, 5, 11, 56, 34, Color(0.18, 0.12, 0.06, 0.30))
	# Red & cream checkered picnic blanket with crisp 1px border
	_fill_rect(img, 4, 10, 54, 32, Color("#6b2a24"))
	for by in range(11, 41):
		for bx in range(5, 57):
			var cx := ((bx - 5) / 6) % 2
			var cy := ((by - 11) / 6) % 2
			var c := Color("#e04638") if ((cx + cy) % 2 == 0) else Color("#fff4dc")
			if cx == 1 and cy == 0:
				c = Color("#f29c8a")
			img.set_pixel(bx, by, c)
	# Wicker picnic basket on upper-left corner of blanket
	_fill_rect(img, 10, 12, 18, 14, C_OUTLINE)
	_fill_rect(img, 11, 13, 16, 12, Color("#b87b3e"))
	_fill_rect(img, 11, 13, 16, 4, Color("#d99c57"))
	_fill_rect(img, 11, 17, 16, 1, Color("#6e431a"))
	_fill_rect(img, 15, 9, 8, 4, C_OUTLINE)
	_fill_rect(img, 16, 10, 6, 2, Color("#d99c57"))
	# Bright yellow-red snack chip bag on right side of blanket
	_fill_rect(img, 36, 18, 12, 14, C_OUTLINE)
	_fill_rect(img, 37, 19, 10, 12, Color("#f5c23b"))
	_fill_rect(img, 37, 23, 10, 4, Color("#d93b2b"))
	_fill_rect(img, 39, 24, 6, 2, Color("#fff4b8"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func _get_placeholder_v2_gamer_frame(dir: int, col: int) -> Texture2D:
	_record_art_fallback("_get_placeholder_v2_gamer_frame")
	## Crisp 48x64 Style-2 placeholder for Gamersnacks (anchor [24, 60]: blue-steel armor, red headband, Crunchblade, chip pouch).
	var key := "v2_ph_gamer:%d:%d" % [dir, col]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(48, 64, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var armor := Color("#466996")
	var armor_hi := Color("#7ba3d4")
	var armor_sh := Color("#2a3f5e")
	var band := Color("#de3b2f")
	var hair := Color("#3b261b")
	var pouch := Color("#d98b34")
	var blade := Color("#d9e4f0")
	var l_off := 2 if col == 1 else 0
	var r_off := 2 if col == 2 else 0
	# Crunchblade sword slung behind shoulder
	_fill_rect(img, 31, 12, 5, 22, C_OUTLINE)
	_fill_rect(img, 32, 13, 3, 20, blade)
	_fill_rect(img, 29, 31, 9, 3, Color("#e8b83a"))
	# Boots & legs (feet end at y=60)
	_fill_rect(img, 15, 48 - l_off, 7, 12, C_OUTLINE)
	_fill_rect(img, 16, 49 - l_off, 5, 10, armor_sh)
	_fill_rect(img, 26, 48 - r_off, 7, 12, C_OUTLINE)
	_fill_rect(img, 27, 49 - r_off, 5, 10, armor_sh)
	# Sturdy armored torso + belt + chip pouch
	_fill_rect(img, 12, 27, 24, 22, C_OUTLINE)
	_fill_rect(img, 14, 29, 20, 18, armor)
	_fill_rect(img, 14, 29, 20, 5, armor_hi)
	_fill_rect(img, 14, 42, 20, 4, Color("#54331d"))
	# Tactical snack chip pouch on hip
	_fill_rect(img, 28, 39, 8, 9, C_OUTLINE)
	_fill_rect(img, 29, 40, 6, 7, pouch)
	_fill_rect(img, 30, 41, 4, 2, Color("#ffe373"))
	# Armored arms
	_fill_rect(img, 8, 29 + l_off, 5, 14, C_OUTLINE)
	_fill_rect(img, 9, 30 + l_off, 3, 10, armor_hi)
	_fill_rect(img, 35, 29 + r_off, 5, 14, C_OUTLINE)
	_fill_rect(img, 36, 30 + r_off, 3, 10, armor_hi)
	# Head + hair + iconic red tactical headband
	_fill_rect(img, 13, 8, 22, 20, C_OUTLINE)
	_fill_rect(img, 15, 10, 18, 16, C_SKIN)
	_fill_rect(img, 15, 23, 18, 3, C_SKIN_SH)
	_fill_rect(img, 14, 7, 20, 7, hair)
	_fill_rect(img, 13, 12, 22, 4, band)
	_fill_rect(img, 34, 13, 5, 3, band) # headband tail
	if dir == 1:
		_fill_rect(img, 15, 14, 18, 12, hair)
	elif dir == 2:
		_fill_rect(img, 17, 18, 3, 4, C_OUTLINE)
		img.set_pixel(17, 18, Color.WHITE)
		_fill_rect(img, 25, 15, 8, 11, hair)
	elif dir == 3:
		_fill_rect(img, 28, 18, 3, 4, C_OUTLINE)
		img.set_pixel(29, 18, Color.WHITE)
		_fill_rect(img, 15, 15, 8, 11, hair)
	else:
		_fill_rect(img, 18, 18, 3, 4, C_OUTLINE)
		_fill_rect(img, 27, 18, 3, 4, C_OUTLINE)
		img.set_pixel(18, 18, Color.WHITE)
		img.set_pixel(27, 18, Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func _get_placeholder_v2_gull(sz: int, alt_frame: bool, is_captain: bool) -> Texture2D:
	_record_art_fallback("_get_placeholder_v2_gull")
	## Clear pixel-art Style-2 placeholder for Sky Gull & Gull Captain (until Besty delivers art-v2 coast/battle PNGs).
	var key := "v2_ph_gull:%d:%s:%s" % [sz, "1" if alt_frame else "0", "cap" if is_captain else "gull"]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var sc := float(sz) / 32.0
	var frect := func(x: float, y: float, w: float, h: float, col: Color) -> void:
		_fill_rect(img, int(round(x * sc)), int(round(y * sc)), maxi(1, int(round(w * sc))), maxi(1, int(round(h * sc))), col)
	var body := Color("#ffffff") if not alt_frame else Color("#ffe8d6")
	var wing := Color("#b8c8db")
	var wing_dk := Color("#667a94")
	var beak := Color("#f5a623")
	var wing_y := 11.0 if not alt_frame else 15.0
	# Wings
	frect.call(2.0, wing_y, 11.0, 6.0, C_OUTLINE)
	frect.call(3.0, wing_y + 1.0, 9.0, 4.0, wing)
	frect.call(3.0, wing_y + 3.0, 9.0, 2.0, wing_dk)
	frect.call(19.0, wing_y, 11.0, 6.0, C_OUTLINE)
	frect.call(20.0, wing_y + 1.0, 9.0, 4.0, wing)
	frect.call(20.0, wing_y + 3.0, 9.0, 2.0, wing_dk)
	# Plump seagull body & feet
	frect.call(9.0, 12.0, 14.0, 13.0, C_OUTLINE)
	frect.call(10.0, 13.0, 12.0, 11.0, body)
	frect.call(11.0, 25.0, 3.0, 4.0, beak)
	frect.call(18.0, 25.0, 3.0, 4.0, beak)
	# Head + bright yellow beak + determined eye
	frect.call(10.0, 6.0, 11.0, 9.0, C_OUTLINE)
	frect.call(11.0, 7.0, 9.0, 7.0, body)
	frect.call(5.0, 10.0, 6.0, 3.0, C_OUTLINE)
	frect.call(6.0, 11.0, 5.0, 1.5, beak)
	frect.call(12.0, 9.0, 2.0, 2.0, C_OUTLINE)
	if is_captain:
		# Navy-and-gold Gull Captain's hat + stolen snack chip pouch
		frect.call(7.0, 2.0, 17.0, 5.0, C_OUTLINE)
		frect.call(8.0, 3.0, 15.0, 3.0, Color("#1f3566"))
		frect.call(10.0, 1.0, 11.0, 3.0, Color("#2c4a8c"))
		frect.call(13.0, 2.0, 5.0, 2.0, Color("#f5cc45"))
		frect.call(15.0, 17.0, 7.0, 7.0, C_OUTLINE)
		frect.call(16.0, 18.0, 5.0, 5.0, Color("#f5c23b"))
		frect.call(16.0, 20.0, 5.0, 2.0, Color("#d93b2b"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_v2_west_signpost_tex() -> Texture2D:
	var key := "v2_custom:west_signpost"
	if _cache.has(key):
		return _cache[key]
	var tex := get_flipped(get_v2_east_signpost_tex())
	_cache[key] = tex
	return tex


func _paint_archway_stone_pillar(img: Image, y0: int, is_north: bool) -> void:
	## Stepped weathered mossy carved stone gatepost matching exit-x-pad.png palette (no chimney hole, no bright box!).
	var c_out := Color("#211d16")
	var c_cap_hi := Color("#c4b898")
	var c_cap_md := Color("#a3977b")
	var c_cap_sh := Color("#7d735d")
	var c_st_md := Color("#8c8168")
	var c_st_sh := Color("#665e4c")
	var c_st_dk := Color("#453f33")
	var c_m_dk := Color("#1f4a1c")
	var c_m_md := Color("#427d2b")
	var c_m_hi := Color("#78bf42")
	var c_rune_hi := Color("#ebd87e")
	var c_rune_md := Color("#b89c4a")

	# Soft ground shadow beneath pillar base
	_fill_rect(img, 15, y0 + 23, 36, 5, Color(0.02, 0.06, 0.04, 0.46))

	# Stepped carved stone finial cap (narrower top x=17..46, y0..y0+8) over sturdy plinth (x=14..49, y0+7..y0+25)
	_fill_rect(img, 18, y0, 28, 9, c_out)
	_fill_rect(img, 16, y0 + 2, 32, 7, c_out)
	_fill_rect(img, 14, y0 + 7, 36, 19, c_out)

	# Upper stepped weathered stone cap (solid beveled top, zero hollow pit!)
	_fill_rect(img, 18, y0 + 2, 28, 7, c_cap_md)
	_fill_rect(img, 19, y0 + 2, 26, 2, c_cap_hi)
	_fill_rect(img, 18, y0 + 3, 3, 5, c_cap_hi)
	_fill_rect(img, 43, y0 + 4, 3, 5, c_cap_sh)
	_fill_rect(img, 18, y0 + 8, 28, 1, c_cap_sh)
	# Subtle weathered stone speckles on cap
	for x in range(21, 43, 6):
		img.set_pixel(x, y0 + 4, c_cap_hi)
		img.set_pixel(x + 2, y0 + 6, c_cap_sh)

	# Collar ledge bevel (y0+9 .. y0+11)
	_fill_rect(img, 16, y0 + 9, 32, 3, c_cap_md)
	_fill_rect(img, 16, y0 + 9, 32, 1, c_cap_hi)
	_fill_rect(img, 16, y0 + 11, 32, 1, c_st_dk)

	# Lower carved stone plinth face (y0+12 .. y0+23)
	_fill_rect(img, 16, y0 + 12, 32, 12, c_st_md)
	_fill_rect(img, 16, y0 + 12, 4, 12, c_cap_md)
	_fill_rect(img, 43, y0 + 13, 5, 11, c_st_sh)
	_fill_rect(img, 16, y0 + 21, 32, 3, c_st_dk)
	# Ashlar stone block joints
	_fill_rect(img, 24, y0 + 12, 1, 9, c_st_sh)
	_fill_rect(img, 39, y0 + 12, 1, 9, c_st_sh)
	_fill_rect(img, 16, y0 + 17, 8, 1, c_st_sh)
	_fill_rect(img, 40, y0 + 17, 8, 1, c_st_sh)

	# Chiseled grove diamond rune recessed in front center
	_fill_rect(img, 29, y0 + 14, 6, 6, c_st_dk)
	_fill_rect(img, 30, y0 + 15, 4, 4, c_st_sh)
	_fill_rect(img, 31, y0 + 16, 2, 2, c_rune_md)
	img.set_pixel(31, y0 + 15, c_rune_hi)
	img.set_pixel(32, y0 + 16, c_rune_hi)

	# Organic emerald moss & overhanging forest ivy draping over the stone ledges
	if is_north:
		_fill_rect(img, 17, y0 + 1, 11, 4, c_m_md)
		_fill_rect(img, 19, y0 + 1, 7, 2, c_m_hi)
		_fill_rect(img, 15, y0 + 7, 9, 4, c_m_md)
		_fill_rect(img, 16, y0 + 11, 6, 3, c_m_dk)
		_fill_rect(img, 40, y0 + 8, 9, 4, c_m_md)
		_fill_rect(img, 42, y0 + 8, 5, 2, c_m_hi)
		_fill_rect(img, 43, y0 + 12, 5, 3, c_m_dk)
	else:
		_fill_rect(img, 16, y0 + 8, 10, 4, c_m_md)
		_fill_rect(img, 18, y0 + 8, 6, 2, c_m_hi)
		_fill_rect(img, 16, y0 + 12, 5, 3, c_m_dk)
		_fill_rect(img, 36, y0 + 1, 10, 4, c_m_md)
		_fill_rect(img, 38, y0 + 1, 6, 2, c_m_hi)
		_fill_rect(img, 39, y0 + 8, 10, 4, c_m_md)
		_fill_rect(img, 42, y0 + 12, 6, 3, c_m_dk)


func get_v2_hedge_wall_tex() -> Texture2D:
	return get_v2_tex("forest/hedge-wall.png")


func get_v2_hedge_gate_frame(opened: bool) -> Texture2D:
	var key := "v2_hedge_gate:%s" % ("open" if opened else "closed")
	if _cache.has(key):
		return _cache[key]
	var sheet := get_v2_tex("forest/hedge-gate.png")
	if sheet == null or sheet.get_width() < 128 or sheet.get_height() < 192:
		return null
	var tex := _atlas(sheet, Rect2(64 if opened else 0, 0, 64, 192))
	_cache[key] = tex
	return tex


func get_v2_vine_gate_tex(opened: bool, frame: int = 0) -> Texture2D:
	## Uses Besty's revised 64x192 forest/hedge-gate.png (closed/open) when present;
	## falls back to legacy vine-gate if absent.
	var hedge_tex := get_v2_hedge_gate_frame(opened)
	if hedge_tex != null:
		return hedge_tex
	var ext_key := "v2_forest_arch_v3:%s" % ("open" if opened else "closed")
	if _cache.has(ext_key):
		return _cache[ext_key]
	var ext_candidates: Array[String] = ["forest/vine-gate-open.png", "objects/vine-gate-open.png"]
	if not opened:
		ext_candidates = ["forest/vine-gate-closed.png", "objects/vine-gate-closed.png"]
	for path in ext_candidates:
		var ext := get_v2_tex(path)
		if ext != null and ext.get_height() >= 180 and ext.get_width() >= 64:
			var src_img := ext.get_image()
			var out := Image.create(64, 120, false, Image.FORMAT_RGBA8)
			out.fill(C_CLEAR)
			if not opened:
				# Blit Besty's continuous braided emerald vines cleanly spanning between the stone gateposts
				out.blit_rect(src_img, Rect2i(0, 58, 64, 74), Vector2i(0, 23))
			else:
				# Short parted trailing vine tendrils curling out from the north & south archway pillars
				out.blit_rect(src_img, Rect2i(0, 40, 64, 14), Vector2i(0, 24))
				out.blit_rect(src_img, Rect2i(0, 138, 64, 14), Vector2i(0, 82))
			# Paint stepped weathered mossy stone archway gateposts cleanly over top & bottom!
			_paint_archway_stone_pillar(out, 0, true)
			_paint_archway_stone_pillar(out, 92, false)
			var comp := ImageTexture.create_from_image(out)
			_cache[ext_key] = comp
			return comp
	var sheet := get_v2_tex("forest/vine-gate.png")
	if sheet == null:
		sheet = get_v2_tex("objects/vine-gate.png")
	if sheet != null and sheet.get_width() >= 96:
		var hw := sheet.get_width() / 2
		var skey := "v2_vg_ext:%s" % ("open" if opened else "closed")
		if not _cache.has(skey):
			_cache[skey] = _atlas(sheet, Rect2(hw if opened else 0, 0, hw, sheet.get_height()))
		return _cache[skey]

	var key := "v2_custom:vine_gate:%s:%d" % ["open" if opened else "closed", frame % 2]
	if _cache.has(key):
		return _cache[key]
	var w := 48
	var h := 112
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)

	var c_out := Color("#1a2018")
	var c_st_hi := Color("#d4ccb2")
	var c_st_md := Color("#9e967e")
	var c_st_sh := Color("#6b6554")
	var c_st_dk := Color("#454238")
	var c_v_dk := Color("#1d4522")
	var c_v_md := Color("#367a34")
	var c_v_hi := Color("#6ec248")
	var c_v_lt := Color("#a8e667")
	var c_bl_pk := Color("#f590b0")
	var c_bl_gd := Color("#ffe97d")

	# Two weathered carved mossy stone gateposts at north (y=2..24) and south (y=86..108)
	for py in [2, 86]:
		_fill_rect(img, 12, py + 19, 26, 6, Color(0.03, 0.07, 0.05, 0.45))
		_fill_rect(img, 12, py, 24, 21, c_out)
		_fill_rect(img, 14, py + 2, 20, 17, c_st_md)
		_fill_rect(img, 14, py + 2, 20, 4, c_st_hi)
		_fill_rect(img, 14, py + 2, 4, 17, c_st_hi)
		_fill_rect(img, 29, py + 4, 5, 15, c_st_sh)
		_fill_rect(img, 14, py + 16, 20, 3, c_st_dk)
		# Carved rune notch in stone pillar
		_fill_rect(img, 21, py + 8, 6, 6, c_st_dk)
		_fill_rect(img, 22, py + 9, 4, 4, c_st_sh)
		# Lush emerald moss drape over pillar cap
		_fill_rect(img, 13, py + 1, 13, 5, c_v_md)
		_fill_rect(img, 15, py + 1, 8, 3, c_v_hi)
		_fill_rect(img, 14, py + 6, 5, 3, c_v_dk)
		_fill_rect(img, 27, py + 2, 7, 4, c_v_md)
		_fill_rect(img, 28, py + 2, 4, 2, c_v_hi)

	if not opened:
		# Directional cast shadow down-right beneath vine barrier
		_fill_rect(img, 28, 23, 10, 64, Color(0.02, 0.06, 0.05, 0.42))
		# Thick woven emerald vine barrier spanning between stone posts (y=22..87)
		_fill_rect(img, 14, 22, 20, 66, c_out)
		_fill_rect(img, 16, 22, 16, 66, c_v_dk)
		for y in range(22, 88):
			var w1 := int(round(sin(float(y) * 0.24) * 4.5))
			var w2 := int(round(cos(float(y) * 0.24) * 4.5))
			_fill_rect(img, 22 + w1, y, 5, 1, c_v_md)
			_fill_rect(img, 23 + w1, y, 2, 1, c_v_hi)
			_fill_rect(img, 22 + w2, y, 4, 1, c_v_hi)
			_fill_rect(img, 23 + w2, y, 2, 1, c_v_lt)
			# Sprouting foliage leaves sticking cleanly out both sides
			if posmod(y, 11) == 2:
				_fill_rect(img, 7, y, 9, 6, c_out)
				_fill_rect(img, 9, y + 1, 6, 4, c_v_md)
				_fill_rect(img, 10, y + 1, 4, 2, c_v_hi)
				_fill_rect(img, 32, y + 4, 9, 6, c_out)
				_fill_rect(img, 33, y + 5, 6, 4, c_v_md)
				_fill_rect(img, 34, y + 5, 4, 2, c_v_hi)
		# Three thick braided horizontal vine cross-bars
		for by in [34, 54, 73]:
			_fill_rect(img, 9, by, 30, 6, c_out)
			_fill_rect(img, 11, by + 1, 26, 4, c_v_md)
			_fill_rect(img, 11, by + 1, 26, 2, c_v_hi)
		# Shimmering magical golden-white center knot & grove blossoms
		var knot := c_bl_gd if (frame % 2 == 0) else Color.WHITE
		_fill_rect(img, 19, 51, 10, 10, c_out)
		_fill_rect(img, 21, 53, 6, 6, c_v_lt)
		_fill_rect(img, 22, 54, 4, 4, knot)
		for bp in [Vector2i(13, 30), Vector2i(31, 44), Vector2i(14, 67), Vector2i(32, 79)]:
			_fill_rect(img, bp.x, bp.y, 3, 3, c_bl_pk if (bp.y % 2 == 0) else c_bl_gd)
			img.set_pixel(bp.x + 1, bp.y + 1, Color.WHITE)
	else:
		# Parted trailing vine tendrils clinging to the open stone posts
		for py in [21, 83]:
			_fill_rect(img, 15, py, 18, 4, c_out)
			_fill_rect(img, 16, py + 1, 16, 2, c_v_md)

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_soft_shadow_texture() -> Texture2D:
	var key := "fx:soft_shadow_dir3"
	if _cache.has(key):
		return _cache[key]
	# Richer, softer directional cast shadow (deep cool contact core, smooth elongated feather down-right away from upper-left sun)
	var w := 56
	var h := 28
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var nx := (float(x) + 0.5) / float(w)
			var ny := (float(y) + 0.5) / float(h)
			var sx := (nx - 0.5 - (ny - 0.5) * 0.48) / 0.47
			var sy := (ny - 0.5) / 0.45
			var d2 := sx * sx + sy * sy
			var a := exp(-d2 * 2.15) * clampf(1.0 - d2 * 0.85, 0.0, 1.0)
			var grad := clampf(1.26 - (nx * 0.40 + ny * 0.24), 0.48, 1.18)
			a = a * 0.78 * grad
			img.set_pixel(x, y, Color(0.02, 0.06, 0.07, clampf(a, 0.0, 0.78)))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_v2_stone_x_pad_tex() -> Texture2D:
	## Auto-uses Besty's 48x48 forest/exit-x-pad.png carved mossy stone X pad; fallback procedural.
	var ext := get_v2_tex("forest/exit-x-pad.png")
	if ext != null:
		return ext
	var key := "v2_custom:stone_x_pad"
	if _cache.has(key):
		return _cache[key]
	var w := 48
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)

	var c_out := Color("#26221c")
	var c_st_hi := Color("#d8cfb4")
	var c_st_md := Color("#afa488")
	var c_st_sh := Color("#7d735e")
	var c_st_dk := Color("#4f483b")
	var c_moss_hi := Color("#6ca844")
	var c_moss_dk := Color("#356628")
	var c_x_hi := Color("#fff0a8")
	var c_x_md := Color("#e2b44b")
	var c_x_sh := Color("#8a6220")

	# Ground drop shadow rim
	_fill_rect(img, 5, 8, 38, 36, Color(0.05, 0.08, 0.05, 0.35))
	# Rounded octagonal stone slab body (40x38)
	for y in range(5, 43):
		for x in range(4, 44):
			var dx := absf(float(x) - 23.5)
			var dy := absf(float(y) - 23.5)
			if dx + dy > 34.5:
				continue
			if dx > 18.5 or dy > 17.5 or dx + dy > 32.5:
				img.set_pixel(x, y, c_out)
			elif y <= 8 or x <= 7:
				img.set_pixel(x, y, c_st_hi)
			elif y >= 39 or x >= 40:
				img.set_pixel(x, y, c_st_dk)
			elif y >= 36 or x >= 37:
				img.set_pixel(x, y, c_st_sh)
			else:
				var grain := posmod(x * 13 + y * 29, 11)
				var col := c_st_hi if grain == 0 else (c_st_sh if grain >= 9 else c_st_md)
				img.set_pixel(x, y, col)

	# Carved stone flagstone seam lines & inner recessed square frame
	for x in range(11, 37):
		img.set_pixel(x, 11, c_st_dk)
		img.set_pixel(x, 12, c_st_hi)
		img.set_pixel(x, 36, c_st_hi)
		img.set_pixel(x, 35, c_st_dk)
	for y in range(11, 37):
		img.set_pixel(11, y, c_st_dk)
		img.set_pixel(12, y, c_st_hi)
		img.set_pixel(36, y, c_st_hi)
		img.set_pixel(35, y, c_st_dk)
	# Inner recessed stone dish (slightly darker warm stone)
	for y in range(13, 35):
		for x in range(13, 35):
			var g := posmod(x * 7 + y * 19, 9)
			img.set_pixel(x, y, Color("#8f856d") if g > 1 else Color("#9e947b"))

	# Crisp carved warm-gold 'X' waystone emblem with chiseled dark bevel
	for t in range(-8, 9):
		var ax: int = 24 + t
		var ay1: int = 24 + t
		var ay2: int = 24 - t
		for o in range(-2, 3):
			for ox in range(-1, 2):
				var px1: int = ax + ox
				var py1: int = ay1 + o
				var px2: int = ax + ox
				var py2: int = ay2 + o
				if absi(o) == 2 or absi(ox) == 1:
					if img.get_pixel(px1, py1) != c_x_md and img.get_pixel(px1, py1) != c_x_hi:
						img.set_pixel(px1, py1, c_x_sh)
					if img.get_pixel(px2, py2) != c_x_md and img.get_pixel(px2, py2) != c_x_hi:
						img.set_pixel(px2, py2, c_x_sh)
		_fill_rect(img, ax - 1, ay1 - 1, 3, 2, c_x_md)
		_fill_rect(img, ax - 1, ay2 - 1, 3, 2, c_x_md)
		img.set_pixel(ax, ay1 - 1, c_x_hi)
		img.set_pixel(ax, ay2 - 1, c_x_hi)
	# Center diamond highlight
	_fill_rect(img, 23, 23, 2, 2, c_x_hi)

	# Mossy stone corner tufts tying it organically into the Turtle Town grass
	for mp in [Vector2i(7, 8), Vector2i(8, 7), Vector2i(9, 8), Vector2i(37, 36), Vector2i(38, 37), Vector2i(36, 38)]:
		img.set_pixel(mp.x, mp.y, c_moss_hi)
		img.set_pixel(mp.x, mp.y + 1, c_moss_dk)

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_v2_east_signpost_tex() -> Texture2D:
	## 40x48 in-world wooden trailhead signpost with an east-pointing arrow plaque matching art-v2
	var key := "v2_custom:east_signpost"
	if _cache.has(key):
		return _cache[key]
	var w := 40
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)

	var c_out := Color("#231810")
	var c_wd_hi := Color("#d89c56")
	var c_wd_md := Color("#ad6f36")
	var c_wd_sh := Color("#7a4820")
	var c_wd_dk := Color("#4f2c12")
	var c_nail := Color("#d6dce6")
	var c_chev := Color("#fff2b5")
	var c_moss_hi := Color("#6ca844")
	var c_moss_dk := Color("#336226")

	# Wooden vertical post (centered x=17..22, y=10..44)
	_fill_rect(img, 16, 10, 8, 35, c_out)
	_fill_rect(img, 17, 11, 6, 33, c_wd_md)
	_fill_rect(img, 17, 11, 2, 33, c_wd_hi)
	_fill_rect(img, 21, 11, 2, 33, c_wd_sh)
	# Post cap highlight
	_fill_rect(img, 17, 11, 6, 2, c_wd_hi)

	# East-pointing arrow wooden sign board (x=7..35, y=14..28)
	_fill_rect(img, 6, 14, 23, 15, c_out)
	for dy in range(-8, 9):
		var tip_x := 36 - absi(dy)
		if tip_x >= 28:
			_fill_rect(img, 28, 21 + dy, tip_x - 27, 1, c_out)
	# Inner plank fill
	_fill_rect(img, 7, 15, 22, 13, c_wd_md)
	_fill_rect(img, 7, 15, 22, 2, c_wd_hi)
	_fill_rect(img, 7, 26, 22, 2, c_wd_sh)
	for dy in range(-6, 7):
		var tip_x := 34 - absi(dy)
		if tip_x >= 28:
			var col := c_wd_hi if dy <= -4 else (c_wd_sh if dy >= 4 else c_wd_md)
			_fill_rect(img, 28, 21 + dy, tip_x - 27, 1, col)
	# Wood plank grain line
	_fill_rect(img, 8, 21, 23, 1, c_wd_dk)
	# Two iron rivets holding board to post
	img.set_pixel(18, 17, c_nail)
	img.set_pixel(21, 17, c_nail)
	img.set_pixel(18, 24, c_nail)
	img.set_pixel(21, 24, c_nail)
	# Subtle painted cream/gold directional arrow engraved on the board
	_fill_rect(img, 10, 20, 14, 2, c_chev)
	for dy in range(-3, 4):
		var span := 4 - absi(dy)
		_fill_rect(img, 24, 21 + dy, span, 1, c_chev)

	# Small grass/moss tuft around post base
	_fill_rect(img, 14, 42, 4, 3, c_moss_dk)
	_fill_rect(img, 15, 41, 2, 2, c_moss_hi)
	_fill_rect(img, 22, 42, 4, 3, c_moss_dk)
	_fill_rect(img, 23, 41, 2, 2, c_moss_hi)

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_radial_glow_texture(tint: Color, tag: String) -> Texture2D:
	var key := "fx:glow:" + tag
	if _cache.has(key):
		return _cache[key]
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) + 0.5 - float(sz) * 0.5) / (float(sz) * 0.5)
			var dy := (float(y) + 0.5 - float(sz) * 0.5) / (float(sz) * 0.5)
			var dist := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - dist, 0.0, 1.0)
			a = a * a * tint.a
			img.set_pixel(x, y, Color(tint.r, tint.g, tint.b, a))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex



func get_forest_vignette_texture() -> Texture2D:
	var key := "fx:forest_vignette"
	if _cache.has(key):
		return _cache[key]
	# Soft darkened atmospheric edge frame matching mockup-2-pixel-modern.png forest depth
	var w := 192
	var h := 108
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var nx := absf((float(x) + 0.5) / float(w) - 0.5) * 2.0 # 0 center .. 1 edge
			var ny := absf((float(y) + 0.5) / float(h) - 0.5) * 2.0
			var edge_x := clampf((nx - 0.64) / 0.36, 0.0, 1.0)
			var edge_y := clampf((ny - 0.76) / 0.24, 0.0, 1.0)
			var v := maxf(edge_x, edge_y)
			# Extra corner darkening
			var corner := clampf((sqrt(nx * nx * 0.85 + ny * ny * 0.85) - 0.82) / 0.42, 0.0, 1.0)
			var strength := clampf(maxf(v * v * 0.58, corner * corner * 0.65), 0.0, 0.72)
			img.set_pixel(x, y, Color(0.02, 0.06, 0.04, strength))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex



func _load_sheet(path: String) -> Texture2D:
	if _sheets.has(path):
		return _sheets[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			tex = res
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_sheets[path] = tex
	if tex != null:
		using_external_assets = true
	return tex


func _atlas(sheet: Texture2D, region: Rect2) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = region
	return at


func get_flipped(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var id := tex.get_instance_id()
	if _flipped.has(id):
		return _flipped[id]
	var img := tex.get_image()
	if img == null or img.is_empty():
		return tex
	var copy := img.duplicate() as Image
	copy.flip_x()
	var out := ImageTexture.create_from_image(copy)
	_flipped[id] = out
	return out


func get_ui_panel_texture() -> Texture2D:
	return _load_sheet("res://assets/ui/panel.png")


func get_map_sheet_tile(map_id: String, tile_idx: int, sheet_rel: String, cols: int) -> Texture2D:
	var key := "sheet:%s:%d" % [map_id, tile_idx]
	if _cache.has(key):
		return _cache[key]
	var sheet := _load_sheet("res://assets/" + sheet_rel)
	if sheet == null:
		return null
	var col := tile_idx % maxi(1, cols)
	var row := tile_idx / maxi(1, cols)
	var tex := _atlas(sheet, Rect2(col * 8, row * 8, 8, 8))
	_cache[key] = tex
	return tex


func get_character_frame(role: String, dir: int = 0, step: int = 0) -> Dictionary:
	if role == "warlock":
		return {"tex": get_v2_char_frame(role, dir, step, true), "flip_h": false}
	# Prefer per-file exported SNES sprites when present (already oriented per direction!)
	var dir_names: Array[String] = ["down", "up", "left", "right"]
	var dir_name: String = dir_names[clampi(dir, 0, 3)]
	var per_file := _load_sheet("res://assets/sprites/%s_%s_%d.png" % [role, dir_name, step % 2])
	if per_file != null:
		return {"tex": per_file, "flip_h": false}

	# Fallback to sprite sheets (heroes.png / waterys.png)
	var col_base := 0
	var flip_h := false
	match dir:
		0: col_base = 0
		1: col_base = 2
		2: col_base = 4; flip_h = false
		3: col_base = 4; flip_h = true
	var col := col_base + (step % 2)

	if HERO_ROW.has(role):
		var hsheet := _load_sheet("res://assets/sprites/heroes.png")
		if hsheet != null:
			var rkey := "hero_ext:%s:%d" % [role, col]
			if not _cache.has(rkey):
				var row := int(HERO_ROW[role])
				_cache[rkey] = _atlas(hsheet, Rect2(col * 16, row * 32, 16, 32))
			var tex: Texture2D = _cache[rkey]
			return {"tex": get_flipped(tex) if flip_h else tex, "flip_h": false}

	if role == "waterys":
		var wsheet := _load_sheet("res://assets/sprites/waterys.png")
		if wsheet != null:
			var wkey := "waterys_ext:%d" % col
			if not _cache.has(wkey):
				_cache[wkey] = _atlas(wsheet, Rect2(col * 16, 0, 16, 32))
			var tex: Texture2D = _cache[wkey]
			return {"tex": get_flipped(tex) if flip_h else tex, "flip_h": false}

	return {"tex": get_character_sprite(role, dir, step), "flip_h": false}


func get_classic_dog_sprite(frame: int = 0, coat_override: int = -1) -> Texture2D:
	## Coat-aware 16x16 classic Coldmountain sprite (0=Brown, 1=Snowy White, 2=Sunset Gold).
	var coat_idx := coat_override if coat_override >= 0 else (GameState.coat if has_node("/root/GameState") else 0)
	coat_idx = clampi(coat_idx, 0, 2)
	var f := posmod(frame, 2)
	var key := "classic_dog:%d:%d" % [coat_idx, f]
	if _cache.has(key):
		return _cache[key]
	var base_key := "classic_dog:base:%d" % f
	var base_tex: Texture2D = _cache.get(base_key, null)
	if base_tex == null:
		base_tex = _load_sheet("res://assets/sprites/dog_%d.png" % f)
		if base_tex == null:
			var dsheet := _load_sheet("res://assets/sprites/dog.png")
			if dsheet != null and dsheet.get_width() >= 32:
				base_tex = _atlas(dsheet, Rect2(f * 16, 0, 16, 16))
		if base_tex == null:
			var fb := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			fb.fill(C_CLEAR)
			_paint_dog(fb, f)
			base_tex = ImageTexture.create_from_image(fb)
		_cache[base_key] = base_tex
	if coat_idx == 0:
		_cache[key] = base_tex
		return base_tex
	var src_img := base_tex.get_image()
	if src_img == null or src_img.is_empty():
		_cache[key] = base_tex
		return base_tex
	var img := src_img.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var c := img.get_pixel(x, y)
			if c.a < 0.05:
				continue
			var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			# Preserve dark outlines, eyes, and nose
			if lum < 0.16:
				continue
			if coat_idx == 1:
				# Snowy White coat: crisp white highlight, soft ice-silver mid, cool slate shadow
				if lum > 0.54:
					img.set_pixel(x, y, Color(0.97, 0.99, 1.0, c.a))
				elif lum > 0.34:
					img.set_pixel(x, y, Color(0.84, 0.89, 0.95, c.a))
				else:
					img.set_pixel(x, y, Color(0.58, 0.65, 0.75, c.a))
			else:
				# Sunset Gold coat: bright golden highlight, rich amber-gold mid, warm bronze shadow
				if lum > 0.54:
					img.set_pixel(x, y, Color(1.0, 0.91, 0.44, c.a))
				elif lum > 0.34:
					img.set_pixel(x, y, Color(0.95, 0.64, 0.16, c.a))
				else:
					img.set_pixel(x, y, Color(0.68, 0.36, 0.09, c.a))
	var out_tex := ImageTexture.create_from_image(img)
	_cache[key] = out_tex
	return out_tex


func get_classic_drazkul_sprite(frame: int = 0) -> Texture2D:
	## Crisp 32x40 classic pixel-art two-headed Drazkul for Shellstone Ruins finale in Classic mode.
	var f := posmod(frame, 2)
	var key := "classic_drazkul:%d" % f
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(32, 40, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var skin := Color("#8c96b8")
	var skin_sh := Color("#5f688a")
	var hair := Color("#231c30")
	var robe := Color("#632973")
	var robe_sh := Color("#40184d")
	var gold := Color("#f2c84b")
	var sash := Color("#2d8c7d")
	# Ground shadow
	_fill_rect(img, 5, 36, 22, 3, Color(0.05, 0.06, 0.10, 0.45))
	# Sandals & broad purple royal robe with gold trim and teal sash
	_fill_rect(img, 8, 34, 5, 3, C_OUTLINE)
	_fill_rect(img, 19, 34, 5, 3, C_OUTLINE)
	_fill_rect(img, 9, 35, 3, 1, gold)
	_fill_rect(img, 20, 35, 3, 1, gold)
	_fill_rect(img, 5, 16, 22, 19, C_OUTLINE)
	_fill_rect(img, 6, 17, 20, 17, robe)
	_fill_rect(img, 6, 28, 20, 6, robe_sh)
	_fill_rect(img, 6, 32, 20, 2, gold)
	_fill_rect(img, 14, 17, 4, 15, gold)
	_fill_rect(img, 6, 24, 20, 3, sash)
	# Muscular arms & gold cuffs
	_fill_rect(img, 2, 16, 4, 12, C_OUTLINE)
	_fill_rect(img, 3, 17, 2, 10, skin)
	_fill_rect(img, 3, 24, 2, 2, gold)
	_fill_rect(img, 26, 16, 4, 12, C_OUTLINE)
	_fill_rect(img, 27, 17, 2, 10, skin)
	_fill_rect(img, 27, 24, 2, 2, gold)
	# Two side-by-side heads with dark topknots
	for hx in [6, 17]:
		_fill_rect(img, hx, 5, 9, 10, C_OUTLINE)
		_fill_rect(img, hx + 1, 6, 7, 8, skin)
		_fill_rect(img, hx + 1, 12, 7, 2, skin_sh)
		_fill_rect(img, hx + 2, 3, 5, 3, hair)
		# Eyes
		img.set_pixel(hx + 2, 9, C_OUTLINE)
		img.set_pixel(hx + 6, 9, C_OUTLINE)
		# Mouth (animates open on talk frame)
		if f == 1:
			_fill_rect(img, hx + 3, 11, 3, 2, C_OUTLINE)
		else:
			_fill_rect(img, hx + 3, 12, 3, 1, C_OUTLINE)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_prop_sprite(prop_name: String, frame: int = 0) -> Texture2D:
	if prop_name == "mimic":
		return get_v2_battle_foe_frame("mimic", frame % 2 == 1)
	if prop_name == "dog":
		return get_classic_dog_sprite(frame)
	if prop_name == "drazkul":
		return get_classic_drazkul_sprite(frame)
	var key := "prop:%s:%d" % [prop_name, frame]
	if _cache.has(key):
		return _cache[key]

	match prop_name:
		"mossling":
			var mf := _load_sheet("res://assets/sprites/mossling_%d.png" % (frame % 2))
			if mf != null:
				_cache[key] = mf
				return mf
			var msheet := _load_sheet("res://assets/sprites/mossling.png")
			if msheet != null and msheet.get_width() >= 32:
				var tex := _atlas(msheet, Rect2((frame % 2) * 16, 0, 16, 16))
				_cache[key] = tex
				return tex
		"sprout":
			var spt := _load_sheet("res://assets/sprites/sprout_%d.png" % (frame % 2))
			if spt != null:
				_cache[key] = spt
				return spt
		"bat":
			var bf := _load_sheet("res://assets/sprites/bat_%d.png" % (frame % 2))
			if bf != null:
				_cache[key] = bf
				return bf
		"crab":
			var cf := _load_sheet("res://assets/sprites/crab_%d.png" % (frame % 2))
			if cf != null:
				_cache[key] = cf
				return cf
		"sparkle":
			var sf := _load_sheet("res://assets/sprites/sparkle_%d.png" % (frame % 2))
			if sf != null:
				_cache[key] = sf
				return sf
			var ssheet := _load_sheet("res://assets/sprites/sparkle.png")
			if ssheet != null and ssheet.get_width() >= 32:
				var tex := _atlas(ssheet, Rect2((frame % 2) * 16, 0, 16, 16))
				_cache[key] = tex
				return tex
		"sign":
			var gsheet := _load_sheet("res://assets/sprites/sign.png")
			if gsheet != null:
				_cache[key] = gsheet
				return gsheet

	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	match prop_name:
		"dog": _paint_dog(img, frame)
		"mossling": _paint_mossling(img, frame)
		"sprout": _paint_sprout(img, frame)
		"sign": _paint_sign(img)
		"sparkle": _paint_sparkle(img, frame)
		"chest_closed": _paint_chest(img, false)
		"chest_open": _paint_chest(img, true)
		"gull":
			return _get_placeholder_v2_gull(16, frame % 2 == 1, false)
		"captain":
			return _get_placeholder_v2_gull(24, frame % 2 == 1, true)
		"shade":
			_fill_rect(img, 3, 2, 10, 12, C_OUTLINE); _fill_rect(img, 4, 3, 8, 10, Color("#56487a"))
			_fill_rect(img, 6, 6, 2, 2, Color("#9bf6ff")); _fill_rect(img, 9, 6, 2, 2, Color("#9bf6ff"))
		"mole":
			_fill_rect(img, 2, 5, 12, 9, C_OUTLINE); _fill_rect(img, 3, 6, 10, 7, Color("#7d624a"))
			_fill_rect(img, 5, 9, 6, 3, Color("#e0b896"))
		"drone":
			_fill_rect(img, 3, 4, 10, 8, C_OUTLINE); _fill_rect(img, 4, 5, 8, 6, Color("#7aa9c9"))
			_fill_rect(img, 6, 7, 4, 2, Color("#ff6b6b"))
		"wisp":
			_fill_rect(img, 4, 3, 8, 10, C_OUTLINE); _fill_rect(img, 5, 4, 6, 8, Color("#ffae33"))
			_fill_rect(img, 6, 5, 4, 4, Color("#fff59d"))
		"kingbat", "warden", "foreman":
			return _get_placeholder_v2_dungeon_foe(prop_name, 24, frame % 2 == 1)
		"crystal":
			return get_v2_save_crystal_tex(frame)
		_: _fill_rect(img, 2, 2, 12, 12, Color.MAGENTA)
	var ptex := ImageTexture.create_from_image(img)
	_cache[key] = ptex
	return ptex


func get_vine_gate_texture(opened: bool, frame: int = 0) -> Texture2D:
	var key := "vine_gate:%s:%d" % ["open" if opened else "closed", frame % 2]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(24, 56, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)

	# Carved mossy stone gateposts at top (y=1..10) and bottom (y=44..54)
	for py in [1, 44]:
		# Ground shadow
		_fill_rect(img, 6, py + 9, 14, 3, Color(0.05, 0.1, 0.06, 0.45))
		# Stone pillar body
		_fill_rect(img, 6, py, 12, 10, C_OUTLINE)
		_fill_rect(img, 7, py + 1, 10, 8, C_STONE_MD)
		_fill_rect(img, 7, py + 1, 10, 2, C_STONE_HI)
		_fill_rect(img, 14, py + 2, 3, 7, C_STONE_DK)
		# Moss cap on top of each stone post
		_fill_rect(img, 7, py + 1, 5, 2, C_VINE_MD)
		_fill_rect(img, 8, py + 1, 3, 1, C_VINE_HI)
		img.set_pixel(11, py + 3, C_VINE_MD)

	if not opened:
		# Soft ground shadow beneath the vine barrier
		_fill_rect(img, 14, 11, 5, 34, Color(0.05, 0.12, 0.06, 0.42))
		# Thick braided vertical/woven emerald vine wall between posts (y=10..44)
		_fill_rect(img, 7, 10, 10, 35, C_OUTLINE)
		_fill_rect(img, 8, 10, 8, 35, C_VINE_DK)
		for y in range(10, 45):
			var wave1 := int(round(sin(float(y) * 0.45) * 2.4))
			var wave2 := int(round(cos(float(y) * 0.45) * 2.4))
			_fill_rect(img, 11 + wave1, y, 2, 1, C_VINE_MD)
			_fill_rect(img, 11 + wave2, y, 2, 1, C_VINE_HI)
			# Leaf tufts sprouting sideways past the trunk so silhouette clearly reads as vines
			if (y % 6) == 1:
				_fill_rect(img, 4, y, 4, 3, C_OUTLINE)
				_fill_rect(img, 5, y + 1, 3, 1, C_VINE_HI)
				_fill_rect(img, 16, y + 2, 4, 3, C_OUTLINE)
				_fill_rect(img, 16, y + 3, 3, 1, C_VINE_MD)
		# Horizontal vine cross-bars tying the gate shut
		for bar_y in [16, 27, 37]:
			_fill_rect(img, 5, bar_y, 14, 3, C_OUTLINE)
			_fill_rect(img, 6, bar_y + 1, 12, 1, C_VINE_HI)
		# Blossoms & magical center knot shimmer
		var knot_col := C_VINE_FL if (frame % 2 == 0) else Color.WHITE
		_fill_rect(img, 10, 26, 4, 4, C_OUTLINE)
		_fill_rect(img, 11, 27, 2, 2, knot_col)
		img.set_pixel(7, 14, C_VINE_PK)
		img.set_pixel(15, 20, C_VINE_FL)
		img.set_pixel(8, 34, C_VINE_FL)
		img.set_pixel(15, 40, C_VINE_PK)

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex



func get_pad_art(kind: String, frame: int = 0) -> Texture2D:
	var key := "pad_art:%s:%d" % [kind, frame % 2]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)

	if kind == "portal":
		# 20x20 ornate mystical purple portal rune pad
		_fill_rect(img, 1, 1, 18, 18, C_OUTLINE)
		_fill_rect(img, 2, 2, 16, 16, C_STONE_DK)
		_fill_rect(img, 3, 3, 14, 14, C_PORTAL_A)
		var ring := C_PORTAL_B if (frame % 2 == 0) else Color("#c9adff")
		_fill_rect(img, 5, 5, 10, 10, ring)
		_fill_rect(img, 7, 7, 6, 6, C_PORTAL_A)
		_fill_rect(img, 8, 8, 4, 4, Color("#f2e8ff"))
		# Corner gold studs
		for pt in [Vector2i(3, 3), Vector2i(16, 3), Vector2i(3, 16), Vector2i(16, 16)]:
			img.set_pixel(pt.x, pt.y, C_GOLD)
	elif kind == "ladder":
		# 20x20 wooden ladder over stone landing
		_fill_rect(img, 2, 1, 16, 18, C_OUTLINE)
		_fill_rect(img, 3, 2, 14, 16, Color("#242029"))
		_fill_rect(img, 5, 2, 2, 16, C_TRUNK)
		_fill_rect(img, 13, 2, 2, 16, C_TRUNK)
		for ry in [4, 8, 12, 16]:
			_fill_rect(img, 5, ry, 10, 2, Color("#c79154"))
	else:
		# "exit" / overworld travel stone pad: carved stone slab with bright golden compass arrow
		_fill_rect(img, 1, 2, 18, 16, C_OUTLINE)
		_fill_rect(img, 2, 3, 16, 14, C_STONE_MD)
		_fill_rect(img, 2, 3, 16, 2, C_STONE_HI)
		_fill_rect(img, 2, 15, 16, 2, C_STONE_DK)
		_fill_rect(img, 4, 5, 12, 10, Color("#3a4e8c"))
		var glow := C_GOLD if (frame % 2 == 0) else Color("#fff4b3")
		# Upward travel arrow in center
		_fill_rect(img, 9, 6, 2, 8, glow)
		_fill_rect(img, 7, 8, 6, 2, glow)
		_fill_rect(img, 8, 7, 4, 1, glow)
		# Corner rivets
		for pt in [Vector2i(3, 4), Vector2i(16, 4), Vector2i(3, 14), Vector2i(16, 14)]:
			img.set_pixel(pt.x, pt.y, C_GOLD)

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex



func get_road_arrow_art(right_dir: bool, frame: int = 0) -> Texture2D:
	var key := "road_arrow:%s:%d" % ["r" if right_dir else "l", frame % 2]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(14, 12, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var col := C_GOLD if (frame % 2 == 0) else Color("#fff4b8")
	var hi := Color("#fff8d6")
	# Crisp bold SNES right-pointing arrow (->) with 1px dark outline
	_fill_rect(img, 1, 4, 7, 4, C_OUTLINE)
	for dy in range(-5, 6):
		var span: int = 6 - absi(dy)
		_fill_rect(img, 7, 6 + dy, span, 1, C_OUTLINE)
	# Golden interior
	_fill_rect(img, 2, 5, 6, 2, col)
	for dy in range(-3, 4):
		var span: int = 4 - absi(dy)
		_fill_rect(img, 8, 6 + dy, span, 1, col)
	# Bright top bevel highlight
	_fill_rect(img, 2, 5, 6, 1, hi)
	img.set_pixel(8, 4, hi)
	img.set_pixel(9, 5, hi)
	if not right_dir:
		img.flip_x()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func get_battle_target_arrow_tex(is_ally: bool = false, frame: int = 0) -> Texture2D:
	## Crisp 16x16 downward-pointing pixel target arrow with dark outline (gold for foes, mint-gold for ally heals/items).
	var f := posmod(frame, 2)
	var key := "battle_target_arrow:%s:%d" % ["ally" if is_ally else "foe", f]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	var fill := (Color("#69f09e") if f == 0 else Color("#a6ffd0")) if is_ally else (Color("#ffd644") if f == 0 else Color("#fff28c"))
	var hi := Color("#e8fff2") if is_ally else Color("#fffbe0")
	var sh := Color("#2a9e5e") if is_ally else Color("#d98218")
	# Bold 1px dark outline for stem (x=5..10, y=1..6) and downward triangle head (y=6..14)
	_fill_rect(img, 5, 1, 6, 6, C_OUTLINE)
	for dy in range(0, 9):
		var half := 6 - ((dy * 6) / 8)
		var x0 := clampi(8 - half - 1, 1, 14)
		var w := clampi((half + 1) * 2, 2, 14)
		_fill_rect(img, x0, 6 + dy, w, 1, C_OUTLINE)
	# Bright interior stem
	_fill_rect(img, 6, 2, 4, 5, fill)
	_fill_rect(img, 6, 2, 4, 1, hi)
	_fill_rect(img, 9, 2, 1, 5, sh)
	# Downward triangle interior
	for dy in range(0, 7):
		var half := 5 - ((dy * 5) / 6)
		var x0 := clampi(8 - half, 2, 13)
		var w := clampi(half * 2, 2, 12)
		_fill_rect(img, x0, 7 + dy, w, 1, fill)
		if dy == 0:
			_fill_rect(img, x0, 7, w, 1, hi)
		elif w >= 2:
			img.set_pixel(x0 + w - 1, 7 + dy, sh)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex



func get_tile(ch: String, anim_frame: int = 0, map_id: String = "") -> Texture2D:
	var key := "tile:%s:%d:%s" % [ch, anim_frame, map_id]
	if _cache.has(key):
		return _cache[key]
	# Shellstone Ruins uses DeepSeek's exported 8x8 placeholder tiles when present.
	if map_id == "ruins_c":
		var slug := ""
		match ch:
			"s": slug = "ruins_sand"
			"_": slug = "ruins_floor"
			"P": slug = "ruins_pillar"
			"O": slug = "ruins_wall"
			"=": slug = "ruins_path"
			"X": slug = "ruins_exit"
		if not slug.is_empty():
			# Art-v2 ruins can drop in later without touching code; exported placeholders are the fallback.
			var v2rt := get_v2_tex("ruins/%s.png" % slug)
			if v2rt != null:
				_cache[key] = v2rt
				return v2rt
			var rt := _load_sheet("res://assets/tiles/%s.png" % slug)
			if rt != null:
				_cache[key] = rt
				return rt
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	_paint_tile(img, ch, anim_frame)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex



func _paint_tile(img: Image, ch: String, anim_frame: int) -> void:
	match ch:
		".":
			img.fill(C_GRASS_A)
			img.set_pixel(1, 2, C_GRASS_B)
			img.set_pixel(5, 6, C_GRASS_B)
			img.set_pixel(6, 1, C_GRASS_HI)
			img.set_pixel(2, 5, C_GRASS_HI)
		",":
			img.fill(C_GRASS_A)
			img.set_pixel(1, 6, C_GRASS_B)
			img.set_pixel(6, 5, C_GRASS_B)
			var fc := C_FLOWER_Y if (anim_frame % 2 == 0) else C_FLOWER_P
			img.set_pixel(2, 2, fc)
			img.set_pixel(3, 2, Color.WHITE)
			img.set_pixel(5, 4, C_FLOWER_P if (anim_frame % 2 == 0) else C_FLOWER_Y)
			img.set_pixel(6, 4, Color.WHITE)
		"=":
			img.fill(C_PATH_A)
			for x in range(8):
				if (x % 3) == 0:
					img.set_pixel(x, 0, C_PATH_B)
					img.set_pixel((x + 1) % 8, 7, C_PATH_B)
			img.set_pixel(2, 3, C_PATH_B)
			img.set_pixel(5, 5, C_PATH_B)
		"T":
			img.fill(C_GRASS_B)
			_fill_rect(img, 3, 5, 2, 3, C_TRUNK)
			_fill_rect(img, 1, 1, 6, 5, C_TREE_DK)
			_fill_rect(img, 2, 0, 4, 5, C_TREE_MD)
			_fill_rect(img, 2, 1, 3, 2, C_TREE_HI)
		"~":
			img.fill(C_WATER_A)
			var off := (anim_frame % 3) * 2
			for x in range(8):
				if ((x + off) % 4) < 2:
					img.set_pixel(x, 2, C_WATER_B)
					img.set_pixel((x + 2) % 8, 5, C_WATER_B)
				if ((x + off) % 6) == 0:
					img.set_pixel(x, 2, C_WATER_HI)
		"R":
			img.fill(C_ROOF_A)
			for y in range(0, 8, 2):
				for x in range(8):
					if ((x + y) % 2) == 0:
						img.set_pixel(x, y, C_ROOF_B)
			_fill_rect(img, 0, 7, 8, 1, C_OUTLINE)
		"H":
			img.fill(C_WALL_A)
			_fill_rect(img, 0, 0, 8, 1, C_WALL_B)
			_fill_rect(img, 0, 7, 8, 1, C_OUTLINE)
			_fill_rect(img, 2, 2, 4, 3, Color("#6ea4d6"))
		"D":
			img.fill(C_WALL_A)
			_fill_rect(img, 1, 1, 6, 7, C_DOOR)
			_fill_rect(img, 2, 2, 4, 5, Color("#7a4d2c"))
			img.set_pixel(5, 4, C_GOLD)
		"V":
			img.fill(C_GRASS_B)
			for y in range(8):
				img.set_pixel(1 + (y % 2), y, C_VINE_DK)
				img.set_pixel(3 + ((y + 1) % 2), y, C_VINE_MD)
				img.set_pixel(6 - (y % 2), y, C_VINE_DK)
			img.set_pixel(2, 2, C_VINE_FL)
			img.set_pixel(5, 5, C_VINE_FL)
		"X":
			img.fill(C_PATH_A)
			_fill_rect(img, 1, 1, 6, 6, C_PATH_B)
			for i in range(6):
				img.set_pixel(1 + i, 1 + i, Color("#fff3c4"))
				img.set_pixel(6 - i, 1 + i, Color("#fff3c4"))
		"Q":
			img.fill(C_PORTAL_A)
			_fill_rect(img, 2, 2, 4, 4, C_PORTAL_B)
			_fill_rect(img, 3, 3, 2, 2, Color.WHITE)
		_:
			img.fill(C_GRASS_A)


func get_character_sprite(role: String, dir: int = 0, step: int = 0) -> Texture2D:
	var key := "char:%s:%d:%d" % [role, dir, step]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	_paint_humanoid(img, role, dir, step)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex



func _paint_humanoid(img: Image, role: String, dir: int, step: int) -> void:
	var outfit := Color("#3f72d9")
	var accent := Color("#f4cf47")
	var hair := Color("#543622")
	var hat_color := Color(0, 0, 0, 0)
	match role:
		"mage":
			outfit = Color("#3a63d6"); accent = Color("#f7d559"); hair = Color("#3a2342"); hat_color = Color("#2846a8")
		"warrior":
			outfit = Color("#c7443a"); accent = Color("#cfd6e0"); hair = Color("#6e3f1d"); hat_color = Color("#9aa4b2")
		"rogue":
			outfit = Color("#2e8554"); accent = Color("#20242c"); hair = Color("#2c2520"); hat_color = Color("#236640")
		"priest":
			outfit = Color("#ebe8df"); accent = Color("#e8b938"); hair = Color("#c98a38")
		"waterys":
			outfit = Color("#7c44b8"); accent = Color("#f5d664"); hair = Color("#4a2769"); hat_color = Color("#5d2d94")
		"gamer", "gamersnacks":
			outfit = Color("#466996"); accent = Color("#e8b83a"); hair = Color("#3b261b"); hat_color = Color("#de3b2f")
		"akhir":
			outfit = Color("#2f877d"); accent = Color("#f2cf66"); hair = Color("#e8e4dc")
		"meril":
			outfit = Color("#46a89c"); accent = Color("#f4d06f"); hair = Color("#a84c6b")
		"tuck":
			outfit = Color("#8f6236"); accent = Color("#d9a236"); hair = Color("#523a26"); hat_color = Color("#d9a236")
		"smith":
			outfit = Color("#545b66"); accent = Color("#cf5d36"); hair = Color("#332924")
		"pip":
			outfit = Color("#d97834"); accent = Color("#ffe373"); hair = Color("#87461d")

	_fill_rect(img, 3, 29, 10, 2, Color(0.05, 0.08, 0.08, 0.45))
	var l_off := 1 if (step == 1) else 0
	var r_off := 0 if (step == 1) else 1
	_fill_rect(img, 4, 24 - l_off, 3, 6, C_OUTLINE)
	_fill_rect(img, 5, 24 - l_off, 2, 5, Color("#3a3240"))
	_fill_rect(img, 9, 24 - r_off, 3, 6, C_OUTLINE)
	_fill_rect(img, 9, 24 - r_off, 2, 5, Color("#3a3240"))
	_fill_rect(img, 3, 14, 10, 11, C_OUTLINE)
	_fill_rect(img, 4, 15, 8, 9, outfit)
	_fill_rect(img, 4, 21, 8, 2, accent)
	_fill_rect(img, 2, 15 + l_off, 2, 6, outfit)
	_fill_rect(img, 12, 15 + r_off, 2, 6, outfit)
	img.set_pixel(2, 20 + l_off, C_SKIN)
	img.set_pixel(13, 20 + r_off, C_SKIN)
	_fill_rect(img, 3, 5, 10, 10, C_OUTLINE)
	_fill_rect(img, 4, 6, 8, 8, C_SKIN)
	_fill_rect(img, 4, 12, 8, 2, C_SKIN_SH)
	_fill_rect(img, 4, 5, 8, 3, hair)
	if hat_color.a > 0.1:
		_fill_rect(img, 2, 4, 12, 3, C_OUTLINE)
		_fill_rect(img, 3, 4, 10, 2, hat_color)
		_fill_rect(img, 5, 2, 6, 2, hat_color)
	if dir == 1:
		_fill_rect(img, 4, 6, 8, 7, hair)
	elif dir == 2:
		_fill_rect(img, 5, 9, 2, 2, C_OUTLINE)
		img.set_pixel(5, 9, Color.WHITE)
		_fill_rect(img, 9, 6, 3, 7, hair)
	elif dir == 3:
		_fill_rect(img, 9, 9, 2, 2, C_OUTLINE)
		img.set_pixel(10, 9, Color.WHITE)
		_fill_rect(img, 4, 6, 3, 7, hair)
	else:
		_fill_rect(img, 5, 9, 2, 2, C_OUTLINE)
		_fill_rect(img, 9, 9, 2, 2, C_OUTLINE)
		img.set_pixel(5, 9, Color.WHITE)
		img.set_pixel(9, 9, Color.WHITE)


func _paint_dog(img: Image, frame: int) -> void:
	var fur := Color("#a86a38")
	var fur_hi := Color("#cc8c52")
	var ear := Color("#633b1d")
	_fill_rect(img, 3, 13, 10, 2, Color(0, 0, 0, 0.35))
	_fill_rect(img, 3, 7, 9, 5, C_OUTLINE)
	_fill_rect(img, 4, 8, 7, 3, fur)
	_fill_rect(img, 9, 4, 6, 6, C_OUTLINE)
	_fill_rect(img, 10, 5, 4, 4, fur_hi)
	_fill_rect(img, 9, 5, 2, 3, ear)
	img.set_pixel(13, 6, C_OUTLINE)
	img.set_pixel(14, 7, C_OUTLINE)
	_fill_rect(img, 1, 5 if (frame % 2 == 0) else 6, 3, 2, fur_hi)
	var step := frame % 2
	_fill_rect(img, 4 + step, 12, 2, 3, ear)
	_fill_rect(img, 9 - step, 12, 2, 3, ear)


func _paint_mossling(img: Image, frame: int) -> void:
	var bob := frame % 2
	_fill_rect(img, 2, 13, 12, 2, Color(0, 0, 0, 0.4))
	_fill_rect(img, 2, 4 + bob, 12, 9 - bob, C_OUTLINE)
	_fill_rect(img, 3, 5 + bob, 10, 7 - bob, Color("#3e8f48"))
	_fill_rect(img, 4, 4 + bob, 8, 4, Color("#6ec25a"))
	_fill_rect(img, 5, 8 + bob, 2, 2, Color.WHITE)
	_fill_rect(img, 9, 8 + bob, 2, 2, Color.WHITE)
	img.set_pixel(6, 9 + bob, C_OUTLINE)
	img.set_pixel(10, 9 + bob, C_OUTLINE)


func _paint_sprout(img: Image, frame: int) -> void:
	var bob := frame % 2
	_fill_rect(img, 4, 13, 8, 2, Color(0, 0, 0, 0.4))
	_fill_rect(img, 4, 6 + bob, 8, 7 - bob, C_OUTLINE)
	_fill_rect(img, 5, 7 + bob, 6, 5 - bob, Color("#579438"))
	_fill_rect(img, 3, 3 + bob, 4, 3, Color("#96d44a"))
	_fill_rect(img, 9, 3 + bob, 4, 3, Color("#96d44a"))
	img.set_pixel(6, 9 + bob, Color("#ffe96b"))
	img.set_pixel(9, 9 + bob, Color("#ffe96b"))


func _paint_sign(img: Image) -> void:
	_fill_rect(img, 6, 10, 4, 5, C_OUTLINE)
	_fill_rect(img, 7, 10, 2, 4, C_TRUNK)
	_fill_rect(img, 2, 3, 12, 8, C_OUTLINE)
	_fill_rect(img, 3, 4, 10, 6, Color("#b88248"))


func _paint_sparkle(img: Image, frame: int) -> void:
	var col := Color("#fff59d") if (frame % 2 == 0) else Color("#9bf6ff")
	var arm := 5 if (frame % 2 == 0) else 3
	for i in range(-arm, arm + 1):
		img.set_pixel(8 + i, 8, col)
		img.set_pixel(8, 8 + i, col)
	_fill_rect(img, 7, 7, 3, 3, Color.WHITE)


func _paint_chest(img: Image, opened: bool) -> void:
	_fill_rect(img, 2, 5, 12, 9, C_OUTLINE)
	_fill_rect(img, 3, 6, 10, 7, Color("#9c5d28"))
	_fill_rect(img, 3, 8, 10, 1, C_GOLD)
	_fill_rect(img, 7, 7, 2, 3, C_GOLD)
	if opened:
		_fill_rect(img, 3, 6, 10, 3, Color("#241812"))


func _fill_rect(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	for yy in range(maxi(0, y), mini(img.get_height(), y + h)):
		for xx in range(maxi(0, x), mini(img.get_width(), x + w)):
			img.set_pixel(xx, yy, color)


func get_present_terrain(path: String, variant: int, columns: int = 3) -> Texture2D:
	var sheet := get_v2_tex(path)
	if sheet == null or sheet.get_width() != columns * 32 or sheet.get_height() != 32:
		return null
	var index := posmod(variant, columns)
	var key := "present_tile:%s:%d" % [path, index]
	if not _cache.has(key):
		_cache[key] = _atlas(sheet, Rect2(index * 32, 0, 32, 32))
	return _cache[key]


func get_contract_frame(rel_file: String, state: int = 0) -> Texture2D:
	var sheet := get_v2_tex(rel_file)
	if sheet==null: return null
	var meta := get_v2_asset_meta(rel_file)
	var dims: Array = meta.get("frame_size",[sheet.get_width(),sheet.get_height()])
	var frames := maxi(1,sheet.get_width()/int(dims[0]))
	var index := clampi(state,0,frames-1)
	var key := "contract:%s:%d" % [rel_file,index]
	if not _cache.has(key): _cache[key]=_atlas(sheet,Rect2(index*int(dims[0]),0,int(dims[0]),int(dims[1])))
	return _cache[key]


func get_inventory_icon(id: int, gear: bool = false) -> Texture2D:
	if SettingsManager.art_style!="v2" or id<0: return null
	if gear and id == 31: return get_v2_tex("spire/developers-lanyard-icon.png")
	return get_v2_tex(("items/gear-%03d.png" if gear else "items/item-%02d.png") % id)


func _record_art_fallback(key: String) -> void:
	if audit_fallbacks_enabled: audit_fallbacks[key]=int(audit_fallbacks.get(key,0))+1
