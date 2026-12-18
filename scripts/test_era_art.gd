extends Node

const Scenery = preload("res://scripts/era_scenery.gd")
const Rules = preload("res://scripts/era_render_rules.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _ready() -> void:
	call_deferred("run")

func check_masks(world: WorldView) -> void:
	for mask in range(16):
		world.rows = ["." + ("s" if mask & 1 else ",") + ".", ("s" if mask & 8 else ",") + "s" + ("s" if mask & 2 else ","), "." + ("s" if mask & 4 else ",") + "."]
		check(Scenery.mask_at(world, 1, 1, "s") == mask, "N/E/S/W bits %d" % mask)
	for era in ["past", "future"]:
		for kind in ["path", "coast"]:
			var file: String = "%s/%s-overlay-atlas.png" % [era, kind]
			var tex := AssetStore.get_v2_tex(file)
			check(tex != null and tex.get_size() == Vector2(128,128), file)
			if tex == null: continue
			var image := tex.get_image()
			for mask in range(16):
				var origin := Vector2i(mask % 4, mask / 4) * 32
				var center := origin + Vector2i(16,16)
				check((image.get_pixelv(center).a > 0.5) == (kind == "path"), "Preserve water beneath foam or solid trail center")
				for i in range(4):
					var edge: Vector2i = center + Scenery.DIRECTIONS[i] * 15
					var linked := (mask & (1 << i)) != 0
					check((image.get_pixelv(edge).a > 0.5) == (linked if kind == "path" else not linked), "%s mask %d edge %d" % [file,mask,i])

func run() -> void:
	GameState.save_path = "user://era-art-test.json"
	GameState.new_game(0)
	var world := WorldView.new()
	add_child(world)
	world.hide()
	world.set_process(false)
	check_masks(world)
	var paths := {"village_a":120,"old_forest":83,"frozen_town":117,"frozen_forest":125,"ow_past":688,"ow_future":387}
	var shores := {"village_a":6,"old_forest":8,"past_cove":165,"frozen_coast":274,"ow_past":1468,"ow_future":1449}
	for id in DataStore.maps:
		var counts := [0,0]
		for row in DataStore.maps[id].get("rows",[]):
			for ch in row:
				if ch in Scenery.TRAILS.get(id,""): counts[0] += 1
				if ch == Scenery.SHORES.get(id,""): counts[1] += 1
		check(counts == [paths.get(id,0), shores.get(id,0)], "Road and coastline coverage " + id)
	world.load_map("frozen_town",Vector2(28,95))
	var entries := []
	Scenery.append_scenery(world, entries, Vector2.ZERO)
	var doors := []
	for prop in world.map_data.visual_props:
		if prop.file == "future/door.png": doors.append(Vector2(prop.foot_px[0],prop.foot_px[1])*2)
	check(doors.size() == 5, "Source door count")
	for entry in entries:
		if not entry.has("era_art"): continue
		var foot: Vector2 = entry.pos + Vector2(entry.size.x/2,entry.size.y)
		check(foot in doors and entry.y == foot.y and entry.size.x == 112, "Seven-tile house aligned to door")
		doors.erase(foot)
		check(entry.tex.get_size() == Vector2(144 if entry.era_art == "future/house-1.png" else 176,128), "Native house size")
	check(doors.is_empty(), "All five doors matched")
	var table := AssetStore.get_v2_tex("future/boardroom-table.png")
	check(table.get_size() == Vector2(96,144), "Single 6 x 9 conference table")
	check(Rules.module_file("boardroom","future","C").is_empty(), "No individual desk stamps")
	check(Rules.module_file("boardroom","future","d") == "future/desk.png", "Ordinary desk unchanged")
	var room: Array = DataStore.maps.boardroom.rows
	for y in range(room.size()):
		for x in range(room[y].length()):
			check((room[y][x] == "C") == Rect2i(13,10,6,9).has_point(Vector2i(x,y)), "Table footprint")
	var pillars := 0
	var masts := 0
	for id in DataStore.maps:
		for prop in DataStore.maps[id].get("visual_props",[]):
			var file := Scenery.prop_file(id,prop.file)
			if file == "past/hollow-pillar.png": pillars += 1
			elif file == "past/ship-mast.png": masts += 1
			else: check(file == prop.file,"Unrelated props stay unchanged")
			if file != prop.file: check(AssetStore.get_contract_frame(file) != null, "Prop loads " + file)
	check(pillars == 22 and masts == 1, "22 cavern columns and one ship mast")
	world.free()
	print("ERA_ART_OK checks=%d" % checks if failures == 0 else "ERA_ART_FAILED %d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
