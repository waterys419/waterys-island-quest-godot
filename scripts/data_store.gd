extends Node
## DataStore: loads game data from res://data/*.json plus DeepSeek's exported SNES
## res://assets/dialogue.json and res://assets/maps.json when present.

const CombatRules = preload("res://scripts/combat_rules.gd")

var classes: Array = []
var equipment_slots: Array = []
var skills: Dictionary = {}
var items: Dictionary = {}
var gear: Dictionary = {}
var enemies: Dictionary = {}
var goals: Array = []
var scenes: Dictionary = {}
var maps: Dictionary = {}
var island: Dictionary = {}
var asset_maps: Dictionary = {}

const SOLID_TILES := {
	"T": true, "~": true, "H": true, "R": true, "D": true,
	"P": true, "V": true, "O": true, "F": true, "M": true,
	"f": true, "I": true, "L": true, "p": true, "K": true,
	"Y": true, "C": true, "W": true, "G": true, "J": true,
	"d": true, "S": true, "E": true
}

const LOOK_SCENES := {
	"~": "look_water",
	"T": "look_tree",
	"R": "look_house",
	"H": "look_house",
	"D": "look_door"
}


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	var gd: Dictionary = _load_json("res://data/game_data.json")
	classes = gd.get("classes", [])
	equipment_slots = gd.get("equipment_slots", [])
	skills.clear()
	for s in gd.get("skills", []):
		skills[int(s["id"])] = s
	items.clear()
	for it in gd.get("items", []):
		# Resolve once for battle, field inventory and shops.
		it.desc = str(it.desc).format({
			"amt": int(it.amt), "turns": CombatRules.SHELL_TURNS,
			"power": CombatRules.SHELL_POWER, "healing": CombatRules.SHELL_HEALING,
			"block": CombatRules.SHELL_BLOCK, "dodge": CombatRules.SHELL_DODGE_TENTHS * 10,
		})
		items[int(it["id"])] = it
	gear.clear()
	if FileAccess.file_exists("res://data/gear.json"):
		var raw_gear := FileAccess.get_file_as_string("res://data/gear.json")
		var parsed_gear: Variant = JSON.parse_string(raw_gear)
		if typeof(parsed_gear) == TYPE_ARRAY:
			for g in parsed_gear:
				if typeof(g) == TYPE_DICTIONARY:
					var norm := _normalize_gear(g)
					gear[int(norm["id"])] = norm
	if gear.is_empty():
		for g in gd.get("gear", []):
			var norm := _normalize_gear(g)
			gear[int(norm["id"])] = norm
	enemies = gd.get("enemies", {})
	goals = gd.get("goals", [])

	# Load fallback/slice scenes first, then overlay exact SNES exported dialogue.json
	scenes.clear()
	island = _load_json("res://data/dialogue_secret_island.json")
	scenes.merge(island.scenes, true)
	gear[108].name = island.cog
	gear[108].desc = island.description
	var dlg_local: Dictionary = _load_json("res://data/dialogue.json")
	for k in dlg_local.get("scenes", {}).keys():
		scenes[str(k)] = dlg_local["scenes"][k]
	if FileAccess.file_exists("res://assets/dialogue.json"):
		var dlg_ext: Dictionary = _load_json("res://assets/dialogue.json")
		for k in dlg_ext.keys():
			if typeof(dlg_ext[k]) == TYPE_ARRAY:
				scenes[str(k)] = dlg_ext[k]

	# Load gameplay map definitions (rows, NPCs, chests, triggers)
	maps.clear()
	for map_name in ["town_a", "smithy", "pip_house", "hq", "nell_shop", "forge", "dot_home", "rowan_home", "kitchen", "fenna_shop", "wren_home", "forest_b", "moonpaw", "secret_island", "secret_home", "secret_loft"]:
		var m: Dictionary = _load_json("res://data/maps/%s.json" % map_name)
		if not m.is_empty():
			if map_name.begins_with("secret_"): m.name = island.place
			maps[str(m.get("id", map_name))] = m

	# Load exported SNES tile-index maps from res://assets/maps.json
	asset_maps.clear()
	if FileAccess.file_exists("res://assets/maps.json"):
		var am: Dictionary = _load_json("res://assets/maps.json")
		for entry in am.get("maps", []):
			if typeof(entry) == TYPE_DICTIONARY and entry.has("id"):
				asset_maps[str(entry["id"])] = entry


func _normalize_gear(raw: Dictionary) -> Dictionary:
	var g := raw.duplicate()
	if g.has("owner") and not g.has("member"):
		var own := str(g["owner"]).to_lower()
		g["member"] = 0 if own == "hero" else (1 if own == "waterys" else 2)
	if typeof(g.get("stat", 0)) == TYPE_STRING:
		g["stat"] = 0 if str(g["stat"]).to_lower() == "atk" else 1
	return g


func slot_accepts_gear(slot_def: Dictionary, gear_item: Dictionary) -> bool:
	var gslot := str(gear_item.get("slot", ""))
	var accepts: Array = slot_def.get("accepts", [str(slot_def.get("key", ""))])
	return gslot in accepts


func get_slot_def(slot_key: String) -> Dictionary:
	for s in equipment_slots:
		if str(s.get("key", "")) == slot_key:
			return s
	return {}


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataStore: missing JSON file %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DataStore: invalid JSON in %s" % path)
		return {}
	return parsed


func get_class_data(cls_id: int) -> Dictionary:
	for c in classes:
		if int(c["id"]) == cls_id:
			return c
	return classes[0] if classes.size() > 0 else {}


func get_skill(skill_id: int) -> Dictionary:
	return skills.get(skill_id, {})


func get_item(item_id: int) -> Dictionary:
	return items.get(item_id, {})


func get_gear(gear_id: int) -> Dictionary:
	return gear.get(gear_id, {})


func get_enemy(enemy_key: String) -> Dictionary:
	return enemies.get(enemy_key, {})


func get_scene(scene_id: String) -> Array:
	return scenes.get(scene_id, [])


func get_map(map_id: String) -> Dictionary:
	return maps.get(map_id, {})


func get_asset_map(map_id: String) -> Dictionary:
	return asset_maps.get(map_id, {})


func get_goal(qstate: int) -> Dictionary:
	var best: Dictionary = {"line1": "Explore Tortuga.", "line2": ""}
	for g in goals:
		if int(g.get("qstate", -1)) == qstate:
			return g
		if int(g.get("qstate", -1)) <= qstate:
			best = g
	return best


func is_tile_solid(ch: String) -> bool:
	return SOLID_TILES.has(ch)


func look_scene_for(ch: String) -> String:
	return LOOK_SCENES.get(ch, "")
