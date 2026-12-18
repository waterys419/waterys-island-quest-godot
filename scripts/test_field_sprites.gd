extends Node
## The party-scale field sheets (art_v2/field/<key>.png): 48x48 frames, a left and a right row, four walk frames, a blink
## frame, feet on the manifest anchor, and a field foe that faces the way it patrols.

var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error("FIELD_SPRITES_FAIL: " + message)

func _ready() -> void:
	call_deferred("run")

func _same(a: Image, b: Image) -> bool:
	## Visible pixels only: the importer's alpha-border fix tints fully transparent pixels from their neighbours.
	if a == null or b == null or a.get_size() != b.get_size():
		return false
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if ca.a == 0.0 and cb.a == 0.0:
				continue
			if not ca.is_equal_approx(cb):
				return false
	return true

func _img(tex: Texture2D) -> Image:
	return tex.get_image() if tex != null else null

func _field_keys() -> Array[String]:
	var keys: Array[String] = []
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art_v2/MANIFEST.json"))
	for a in man.get("assets", []):
		var file := str(a.get("file", ""))
		if file.begins_with("field/"):
			keys.append(file.get_file().get_basename())
	return keys

func _map_enemy_keys() -> Dictionary:
	## Every enemy key placed on a map as a field foe or a boss -> the first map it is on.
	var out := {}
	for f in DirAccess.get_files_at("res://data/maps"):
		if not f.ends_with(".json"):
			continue
		var m = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/" + f))
		if typeof(m) != TYPE_DICTIONARY:
			continue
		for coll in ["foes", "bosses"]:
			for e in m.get(coll, []):
				var k := str(e.get("enemy", ""))
				if not k.is_empty() and not out.has(k):
					out[k] = f.get_basename()
	return out

func _lowest_row(img: Image) -> int:
	for y in range(img.get_height() - 1, -1, -1):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.5:
				return y
	return -1

func run() -> void:
	var keys := _field_keys()
	check(keys.size() >= 36, "monster field sheets registered (got %d)" % keys.size())
	for key in keys:
		var meta := AssetStore.get_v2_foe_field_meta(key)
		check(not meta.is_empty(), key + ": field sheet registered in the manifest")
		var fs: Array = meta.get("frame_size", [0, 0])
		var cell := int(fs[0])
		check(cell in [48, 64, 96] and int(fs[1]) == cell, key + ": square 48/64/96 cell (got %s)" % str(fs))
		var f0 := AssetStore.get_v2_foe_frame(key, 0)
		check(f0 != null and f0.get_width() == cell and f0.get_height() == cell, key + ": frame matches the cell")
		if f0 == null:
			continue
		var walk: Array[Image] = []
		for i in range(4):
			walk.append(_img(AssetStore.get_v2_foe_frame(key, i)))
		var moving := false
		for i in range(1, 4):
			if not _same(walk[i], walk[0]):
				moving = true
		check(moving, key + ": the walk frames are not all the same")
		check(_same(_img(AssetStore.get_v2_foe_frame(key, 4)), walk[0]), key + ": the walk loop wraps after four frames")
		var right := _img(AssetStore.get_v2_foe_frame(key, 0, true))
		var mirrored: Image = walk[0].duplicate()
		mirrored.flip_x()
		check(_same(right, mirrored), key + ": the right row mirrors the left row")
		var blink := _img(AssetStore.get_v2_foe_frame(key, 0, false, true))
		check(not _same(blink, walk[0]), key + ": the blink frame differs")
		var anc: Array = meta.get("anchor", [0, 0])
		var foot := AssetStore.get_v2_foe_foot(key, f0)
		check(foot == Vector2(float(anc[0]), float(anc[1])) and int(anc[0]) == cell / 2, key + ": feet anchor centred from the manifest")
		var low := -1
		for w in walk:
			low = maxi(low, _lowest_row(w))
		check(low <= int(anc[1]), key + ": nothing is drawn below the feet (lowest row %d, anchor %d)" % [low, int(anc[1])])
	# every monster on a map draws: its field sheet, or (held back) its old art
	var placed := _map_enemy_keys()
	var missing := []
	for k in placed:
		check(AssetStore.get_v2_foe_frame(k, 0) != null, "%s (on %s) has art on the field" % [k, placed[k]])
		if not keys.has(k):
			missing.append(k)
	print("FIELD_SPRITES_OLD_ART: ", missing)
	# a ground walker stands on its anchor row
	for k in ["mossling", "crab", "mole", "captain", "foreman"]:
		var w0 := _img(AssetStore.get_v2_foe_frame(k, 0))
		check(_lowest_row(w0) == int(AssetStore.get_v2_foe_foot(k, AssetStore.get_v2_foe_frame(k, 0)).y), k + ": feet on the anchor row")
	# old art without a field sheet keeps its old frame and 4 px drop
	var old := AssetStore.get_v2_foe_frame("picnic", 0)
	check(old != null and AssetStore.get_v2_foe_field_meta("picnic").is_empty(), "picnic: still old art")
	if old != null:
		check(AssetStore.get_v2_foe_foot("picnic", old) == Vector2(old.get_width() * 0.5, old.get_height() - 4.0), "picnic: old anchor kept")
	# the field drawable puts the anchor on the foot; bosses and patrolling foes face the right way
	var wv = load("res://scripts/world_view.gd").new()
	var d: Dictionary = wv._field_foe_drawable("foreman", Vector2(300, 200), 0, false)
	check(not d.is_empty() and d["pos"] == Vector2(300, 200) - Vector2(48, 93) and d["size"] == Vector2(96, 96), "foreman: 96x96 drawable with its feet on the foot point")
	check(wv._field_foe_drawable("picnic", Vector2(0, 0), 0, false).is_empty(), "old art falls back to the old drawing")
	GameState.px = 10.0
	check(wv._boss_faces_right({"px": [0, 0]}) and not wv._boss_faces_right({"px": [50, 0]}), "a boss faces the hero")
	var foe := {"tile": [8, 17], "slot": 0}
	wv.anim_t = 0.2
	var a: Vector2 = wv._foe_patrol_pos(foe)
	wv.anim_t = 0.3
	var b: Vector2 = wv._foe_patrol_pos(foe)
	check(b.x > a.x and wv._foe_faces_right(foe), "a foe walking right faces right")
	wv.anim_t = 1.5
	a = wv._foe_patrol_pos(foe)
	wv.anim_t = 1.6
	b = wv._foe_patrol_pos(foe)
	check(b.x < a.x and not wv._foe_faces_right(foe), "a foe walking left faces left")
	wv.free()
	if failures.is_empty():
		print("FIELD_SPRITES_OK: %d field sheets, every map monster drawn, facing rows, walk loop, blink, feet anchors, boss and patrol facing" % keys.size())
	get_tree().quit(1 if not failures.is_empty() else 0)
