extends Node
## GameState: party stats, quest flags, inventory, slotted equipment (exact SNES gear numbers),
## field magic casting, map position, and JSON save/load.
##
## Member 0 keeps the original hero fields (lv/xp/hp/en) so existing menu/smoke callers stay
## source-compatible. Waterys is member 1 and lives in `member_state`; every stat helper takes
## an optional member id. Shellstone Ruins extras are bootstrapped here because this job's allowed edit
## list deliberately leaves DataStore untouched.

const LEGACY_SAVE_PATH := "user://waterys_quest_save.json"
const DEFAULT_SAVE_PATH := "user://waterys_quest_save_1.json"
const SLOT_COUNT := 3
const WATERYS_MEMBER := 1
const GAMER_MEMBER := 2
const WARLOCK_MEMBER := 3
const WARLOCK_CLASS := 4
const COAT_NAMES := ["Brown", "Snowy White", "Sunset Gold"]

const Leveling = preload("res://scripts/leveling_rules.gd")
var xp_fractions: Dictionary = {}
var known_level_skills: Dictionary = {}
var last_level_rewards: Dictionary = {}

const UltimateCharge = preload("res://scripts/ultimate_charge.gd")
const SpireStateScript = preload("res://scripts/spire_state.gd")
var spire := SpireStateScript.new()
var ultimate_charge: Dictionary = {0:0,1:0,2:0}
var debug_epoch := 0
var god_mode := false # Any debug option active; normal saves stay paused.
var debug_room_active := false # Inside the Debug Room: nothing is ever written (see debug_room.gd).
# Only populated inside the Debug Room snapshot. Never part of a slot payload.
var _spire_test_checkpoint: Dictionary = {}
var moss_test := false # Debug Room tour of the Mossback Woods (shares the Spire test's in-memory checkpoint)
var debug_invincible := false
var debug_damage := 1
var debug_infinite_en := false
var _debug_snapshot: Dictionary = {}
var _debug_foes: Dictionary = {}

func debug_label() -> String:
	var options: Array[String] = []
	if debug_invincible: options.append("Invincible")
	if debug_damage != 1: options.append("Damage %dx" % debug_damage)
	if debug_infinite_en: options.append("Infinite EN")
	return "DEBUG: " + " / ".join(options) + " · saves paused"

func set_debug_option(key: String, value: Variant) -> void:
	match key:
		"invincible": debug_invincible = bool(value)
		"damage": debug_damage = int(value) if int(value) in [1,2,5,10] else 1
		"infinite_en": debug_infinite_en = bool(value)
	set_god_mode(debug_invincible or debug_damage != 1 or debug_infinite_en)

func set_god_mode(enabled: bool) -> void:
	if enabled == god_mode: return
	if enabled:
		debug_epoch += 1
		_debug_snapshot = _save_payload().duplicate(true)
		_debug_foes = foes_dead.duplicate(true)
		god_mode = true
	else:
		god_mode = false
		debug_invincible = false
		debug_damage = 1
		debug_infinite_en = false
		if not _debug_snapshot.is_empty():
			_apply_save_payload(_debug_snapshot)
			foes_dead = _debug_foes.duplicate(true)
		_debug_snapshot.clear()
		_debug_foes.clear()

var active_slot := 1
var play_seconds := 0.0
var clock_min := 480.0 # visual time of day in minutes (scripts/day_night.gd); saved, never affects gameplay
var _first_path := DEFAULT_SAVE_PATH
var save_path: String:
	get: return slot_path(active_slot)
	set(value):
		_first_path = value
		active_slot = 1

var hero_class: int = 0
var custom_hero_name: String = ""
const HERO_NAME_LIMIT := 7

func clean_hero_name(value: String) -> String:
	var cleaned := ""
	for character in value.strip_edges():
		if character in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 '-":
			cleaned += character
	return cleaned.left(HERO_NAME_LIMIT).strip_edges()

# Content switch, never serialized. Retain old quest stages for relocation.
var coldmountain_enabled := false
var qstate: int = 0            # 0=start, 1=talked to Waterys, 2=Ruins clue, 3=finale seen, 4=coat picked + Waterys joined
var gate_open: bool = false
var foe_down: bool = false     # Quest Mossling defeated
var map_id: String = "town_a"
var px: float = 120.0
var py: float = 200.0
var face: int = 0              # 0=down, 1=up, 2=left, 3=right

# Hero (member 0) legacy fields
var lv: int = 1
var xp: int = 0
var hp: int = 23
var en: int = 12
var gold: int = 10
var inv: Dictionary = {}         # item_id (int) -> count (int)
var gear_owned: Dictionary = {}  # gear_id (int) -> true
var equipped: Dictionary = {}    # member_id (int) -> Dictionary(slot_key -> gear_id or -1)
var explored: Dictionary = {} # map ID -> packed discovery bits
var chests_open: Dictionary = {} # chest_id (int) -> true
var foes_dead: Dictionary = {}   # slot (int) -> true (resets on map change)

# Party / chapter state
var waterys_joined: bool = false
var gamersnacks_joined: bool = false
var party_ids: Array[int] = [0]
var coat: int = 0
var flags: Dictionary = {}       # "SUNDER", "GULLS", "MEND_W", ... -> true
var member_state: Dictionary = {} # member_id -> {lv, xp, hp, en}
var waterys_template: Dictionary = {}
var gamer_template: Dictionary = {}
var banter_step: int = 0
var run_cool_after_battle: bool = false

var trail: Array[Vector2] = []


func _ready() -> void:
	if not migrate_legacy_save():
		push_warning("Could not copy legacy progress to slot 1. Original save retained.")
	_bootstrap_ruins_data()
	for skill in Leveling.data.skills: DataStore.skills[int(skill.id)]=skill


func _bootstrap_ruins_data() -> void:
	preload("res://scripts/gearworks.gd").register_content()
	## Job file list excludes data_store.gd, so merge the new data into the existing autoload here.
	var extra := _read_json_dict("res://data/enemies.json")
	if extra.has("enemies") and typeof(extra["enemies"]) == TYPE_DICTIONARY:
		for k in extra["enemies"].keys():
			DataStore.enemies[str(k)] = extra["enemies"][k]
	if extra.has("skills") and typeof(extra["skills"]) == TYPE_ARRAY:
		for s in extra["skills"]:
			if typeof(s) == TYPE_DICTIONARY and s.has("id"):
				DataStore.skills[int(s["id"])] = s
	if extra.has("waterys") and typeof(extra["waterys"]) == TYPE_DICTIONARY:
		waterys_template = extra["waterys"]
	if extra.has("gamersnacks") and typeof(extra["gamersnacks"]) == TYPE_DICTIONARY:
		gamer_template = extra["gamersnacks"]
	if extra.has("goals") and typeof(extra["goals"]) == TYPE_ARRAY:
		for g in extra["goals"]:
			if typeof(g) != TYPE_DICTIONARY:
				continue
			var q := int(g.get("qstate", -1))
			var exists := false
			for old in DataStore.goals:
				if int(old.get("qstate", -2)) == q:
					exists = true
					break
			if not exists:
				DataStore.goals.append(g)
	for extra_map in ["mossback_f1", "mossback_f2", "mossback_f3", "mossback_f4", "mossback_f5", "ruins_c", "coast_g", "cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "shrine_f", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths", "portal_hub", "ow_present", "tea_house", "ow_future", "ow_past", "hollow_b2", "hollow_b3", "past_cave", "deep_hollow", "past_shrine", "past_temple", "past_cove", "old_forest", "village_a", "frozen_town", "warming_hut", "frozen_forest", "buried_ruins", "ice_cave", "snowstorm_tower", "tower_2f", "tower_3f", "boardroom", "locked_shrine", "locked_shrine_b1", "locked_shrine_b2", "locked_shrine_b3", "locked_shrine_b4", "frozen_coast", "spire_base", "spire_f01", "spire_f02", "spire_f03", "spire_f03_r2", "spire_f04", "spire_f05", "spire_f05_arena", "spire_f06", "spire_f06_r2", "spire_f07", "spire_f07_r2", "spire_f08", "spire_f09", "spire_f09_r2", "spire_f10", "spire_f10_arena", "spire_f11", "spire_f12", "spire_f13", "spire_f14", "spire_f15", "spire_f15_arena", "spire_f16", "spire_f17", "spire_f17_r2", "spire_f18", "spire_f19", "spire_f20", "spire_f20_arena", "debug_room"]:
		var md := _read_json_dict("res://data/maps/%s.json" % extra_map)
		if not md.is_empty():
			DataStore.maps[extra_map] = md
	preload("res://scripts/spire_encounters.gd").register(_read_json_dict("res://data/spire_encounters.json"))
	for extra_dlg_path in ["res://data/dialogue_ruins.json", "res://data/dialogue_coast.json", "res://data/dialogue_ch2.json", "res://data/dialogue_future.json", "res://data/dialogue_past.json", "res://data/dialogue_spire.json", "res://data/dialogue_mossback.json"]:
		var edlg := _read_json_dict(extra_dlg_path)
		if edlg.has("scenes") and typeof(edlg["scenes"]) == TYPE_DICTIONARY:
			for sid in edlg["scenes"].keys():
				DataStore.scenes[str(sid)] = edlg["scenes"][sid]
	if waterys_template.is_empty():
		waterys_template = {
			"id": 1, "key": "waterys", "name": "Waterys",
			"base_hp": 24, "base_en": 14, "base_atk": 3, "base_def": 1,
			"gr_hp": 8, "gr_en": 4, "gr_atk": 2, "gr_def": 1,
			"skills": [16, 17], "learned": []
		}
	if gamer_template.is_empty():
		gamer_template = {
			"id": 2, "key": "gamer", "name": "Gamersnacks",
			"base_hp": 38, "base_en": 6, "base_atk": 5, "base_def": 2,
			"gr_hp": 12, "gr_en": 2, "gr_atk": 3, "gr_def": 2,
			"skills": [20, 21], "learned": [{"flag": "SUNDER", "skill": 22}]
		}


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _init_empty_equipment() -> void:
	equipped.clear()
	equipped[0] = {}
	for slot_def in DataStore.equipment_slots:
		equipped[0][str(slot_def["key"])] = -1


func _ensure_member_slots(member_id: int) -> void:
	if not equipped.has(member_id):
		equipped[member_id] = {}
		for slot_def in DataStore.equipment_slots:
			equipped[member_id][str(slot_def["key"])] = -1


func new_game(cls_id: int, persist := true) -> void:
	play_seconds = 0.0
	clock_min = DayNight.START_MINUTES
	spire.reset()
	xp_fractions.clear();known_level_skills.clear();last_level_rewards.clear()
	ultimate_charge = UltimateCharge.clean({})
	hero_class = clampi(cls_id, 0, DataStore.classes.size() - 1)
	custom_hero_name = ""
	qstate = 0
	gate_open = false
	foe_down = false
	map_id = "town_a"
	var m := DataStore.get_map("town_a")
	var sp: Array = m.get("spawn_px", [120, 200])
	px = float(sp[0])
	py = float(sp[1])
	face = 0

	lv = 1
	xp = 0
	gold = 10
	inv = {1: 2} # 2 Sea Brews, matching SNES newParty()
	gear_owned.clear()
	_init_empty_equipment()
	explored.clear()
	chests_open.clear()
	foes_dead.clear()
	waterys_joined = false
	gamersnacks_joined = false
	party_ids = [0]
	coat = 0
	flags.clear()
	member_state.clear()
	banter_step = 0
	heal_all()
	reset_trail()
	if persist:
		save_game()


func reset_trail() -> void:
	trail.clear()
	for _i in range(32):
		trail.append(Vector2(px, py))


func push_trail(pos: Vector2) -> void:
	if trail.is_empty():
		reset_trail()
	if trail[0].distance_squared_to(pos) > 0.25:
		trail.push_front(pos)
		if trail.size() > 32:
			trail.pop_back()


# TODO(story): call this from the chosen pact scene. The Debug Room uses its own snapshot.
func recruit_warlock() -> void:
	flags["WARLOCK_JOINED"] = true
	_ensure_member_slots(WARLOCK_MEMBER)
	_ensure_member_state(WARLOCK_MEMBER)
	if not ultimate_charge.has(WARLOCK_MEMBER):
		ultimate_charge[WARLOCK_MEMBER] = 0
	active_party_ids()


func warlock_joined() -> bool:
	return bool(flags.get("WARLOCK_JOINED", false))


func active_party_ids() -> Array[int]:
	var out: Array[int] = [0]
	if waterys_joined:
		out.append(WATERYS_MEMBER)
	if warlock_joined():
		out.append(WARLOCK_MEMBER)
	elif gamersnacks_joined:
		out.append(GAMER_MEMBER)
	party_ids = out
	return party_ids.duplicate()


func hero_name() -> String:
	if not custom_hero_name.is_empty():
		return custom_hero_name
	return str(DataStore.get_class_data(hero_class).get("name", "HERO"))


func member_name(member_id: int) -> String:
	if member_id == WARLOCK_MEMBER: return str(_member_template(member_id).recruit_name)
	if member_id == WATERYS_MEMBER:
		return str(waterys_template.get("name", "Waterys"))
	if member_id == GAMER_MEMBER:
		return str(gamer_template.get("name", "Gamersnacks"))
	if member_id == 0:
		return hero_name()
	return "ALLY"


func member_role(member_id: int) -> String:
	if member_id == WARLOCK_MEMBER: return "warlock"
	if member_id == WATERYS_MEMBER:
		return "waterys"
	if member_id == GAMER_MEMBER:
		return "gamer"
	return str(DataStore.get_class_data(hero_class).get("key", "mage"))


func _waterys_data() -> Dictionary:
	if waterys_template.is_empty():
		waterys_template = {
			"name": "Waterys", "base_hp": 24, "base_en": 14, "base_atk": 3,
			"base_def": 1, "gr_hp": 8, "gr_en": 4, "gr_atk": 2, "gr_def": 1,
			"skills": [16, 17], "learned": []
		}
	return waterys_template


func _gamer_data() -> Dictionary:
	if gamer_template.is_empty():
		gamer_template = {
			"name": "Gamersnacks", "base_hp": 38, "base_en": 6, "base_atk": 5,
			"base_def": 2, "gr_hp": 12, "gr_en": 2, "gr_atk": 3, "gr_def": 2,
			"skills": [20, 21], "learned": [{"flag": "SUNDER", "skill": 22}]
		}
	return gamer_template


func _ensure_member_state(member_id: int) -> void:
	if member_id == 0 or member_state.has(member_id):
		return
	var start_lv := maxi(1, lv)
	member_state[member_id] = {
		"lv": start_lv,
		"xp": 0,
		"hp": 0,
		"en": 0
	}
	# Fill after state exists so member_max_hp can read lv.
	member_state[member_id]["hp"] = member_max_hp(member_id)
	member_state[member_id]["en"] = member_max_en(member_id)


func _ensure_waterys_state() -> void:
	_ensure_member_state(WATERYS_MEMBER)


func member_lv(member_id: int) -> int:
	if member_id in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		_ensure_member_state(member_id)
		return int(member_state[member_id].get("lv", maxi(1, lv)))
	return lv


func member_xp(member_id: int) -> int:
	if member_id in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		_ensure_member_state(member_id)
		return int(member_state[member_id].get("xp", 0))
	return xp


func member_hp(member_id: int) -> int:
	if member_id in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		_ensure_member_state(member_id)
		return clampi(int(member_state[member_id].get("hp", 0)), 0, member_max_hp(member_id))
	return hp


func member_en(member_id: int) -> int:
	if debug_infinite_en: return member_max_en(member_id)
	if member_id in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		_ensure_member_state(member_id)
		return clampi(int(member_state[member_id].get("en", 0)), 0, member_max_en(member_id))
	return en


func _member_template(member_id: int) -> Dictionary:
	if member_id == WARLOCK_MEMBER: return DataStore.get_class_data(WARLOCK_CLASS)
	return _waterys_data() if member_id==WATERYS_MEMBER else (_gamer_data() if member_id==GAMER_MEMBER else DataStore.get_class_data(hero_class))
func _grown_stat(member_id: int, key: String) -> int:
	return Leveling.stat(int(_member_template(member_id).get("base_"+key,0)),float(Leveling.data.growth[member_role(member_id)][key]),member_lv(member_id))
func spire_set_pieces_equipped() -> int:
	var count := 0
	for mid in active_party_ids():
		if not equipped.has(mid):
			continue
		for sk in equipped[mid].keys():
			var gid := int(equipped[mid][sk])
			if gid >= 0 and str(DataStore.get_gear(gid).get("set", "")) == "spire":
				count += 1
	return count


func has_pocketwatch_equipped() -> bool:
	for mid in active_party_ids():
		if not equipped.has(mid):
			continue
		for sk in equipped[mid].keys():
			if int(equipped[mid][sk]) == 25:
				return true
	return false


func has_tidebinder_shawl_equipped() -> bool:
	if not equipped.has(WATERYS_MEMBER):
		return false
	for sk in equipped[WATERYS_MEMBER].keys():
		if int(equipped[WATERYS_MEMBER][sk]) == 28:
			return true
	return false


func spire_timing_bonus() -> float:
	return 0.08 if spire_set_pieces_equipped() >= 4 else 0.0


func member_max_hp(member_id: int) -> int:
	var base_hp := _grown_stat(member_id, "hp")
	if spire_set_pieces_equipped() >= 2:
		base_hp += 15
	return base_hp
func member_max_en(member_id: int) -> int:return _grown_stat(member_id,"en")
func member_atk(member_id: int) -> int:return _grown_stat(member_id,"atk")+gear_bonus(0,member_id)
func member_def(member_id: int) -> int:return _grown_stat(member_id,"def")+gear_bonus(1,member_id)


func member_set_hp(member_id: int, value: int) -> void:
	if member_id in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		_ensure_member_state(member_id)
		member_state[member_id]["hp"] = clampi(value, 0, member_max_hp(member_id))
	else:
		hp = clampi(value, 0, max_hp())


func member_set_en(member_id: int, value: int) -> void:
	if member_id in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		_ensure_member_state(member_id)
		member_state[member_id]["en"] = clampi(value, 0, member_max_en(member_id))
	else:
		en = clampi(value, 0, max_en())


func member_alive(member_id: int) -> bool:
	return member_hp(member_id) > 0


func member_learned_skills(member_id: int) -> Array[int]:
	var out: Array[int] = []
	if member_id == WARLOCK_MEMBER:
		for sid in _member_template(member_id).skills:
			out.append(int(sid))
		return _with_level_skills(member_id, out)
	if member_id == WATERYS_MEMBER:
		var w := _waterys_data()
		for sid in w.get("skills", []):
			out.append(int(sid))
		for entry in w.get("learned", []):
			if typeof(entry) == TYPE_DICTIONARY and flags.has(str(entry.get("flag", ""))):
				var sid := int(entry.get("skill", -1))
				if sid >= 0 and not out.has(sid):
					out.append(sid)
		return _with_level_skills(member_id,out)
	if member_id == GAMER_MEMBER:
		var g := _gamer_data()
		for sid in g.get("skills", []):
			out.append(int(sid))
		for entry in g.get("learned", []):
			if typeof(entry) == TYPE_DICTIONARY and flags.has(str(entry.get("flag", ""))):
				var sid := int(entry.get("skill", -1))
				if sid >= 0 and not out.has(sid):
					out.append(sid)
		return _with_level_skills(member_id,out)
	var c := DataStore.get_class_data(hero_class)
	for sid in c.get("skills", []):
		out.append(int(sid))
	if flags.has("SUNDER") and not out.has(22):
		out.append(22)
	if flags.has("DAWN") and not out.has(28):
		out.append(28)
	if hero_class == 3 and flags.has("KIND_H") and not out.has(19):
		out.append(19)
	return _with_level_skills(member_id,out)


func get_equipped(member_id: int, slot_key: String) -> int:
	if not equipped.has(member_id):
		return -1
	return int(equipped[member_id].get(slot_key, -1))


func equip_gear(member_id: int, slot_key: String, gear_id: int) -> bool:
	_ensure_member_slots(member_id)
	if gear_id < 0:
		equipped[member_id][slot_key] = -1
		return true
	if not gear_owned.has(gear_id):
		return false
	var g := DataStore.get_gear(gear_id)
	var sdef := DataStore.get_slot_def(slot_key)
	if g.is_empty() or sdef.is_empty() or int(g.get("member", -1)) != member_id:
		return false
	if not DataStore.slot_accepts_gear(sdef, g):
		return false
	# Prevent the same item id from occupying both trinket_1/2 or ring_1/2 simultaneously
	for other_key in equipped[member_id].keys():
		if str(other_key) != slot_key and int(equipped[member_id][other_key]) == gear_id:
			equipped[member_id][other_key] = -1
	equipped[member_id][slot_key] = gear_id
	return true


func owned_gear_for_slot(member_id: int, slot_key: String) -> Array[int]:
	var res: Array[int] = []
	var sdef := DataStore.get_slot_def(slot_key)
	if sdef.is_empty():
		return res
	var keys := gear_owned.keys()
	keys.sort()
	for k in keys:
		var gid := int(k)
		var g := DataStore.get_gear(gid)
		if not g.is_empty() and int(g.get("member", -1)) == member_id and DataStore.slot_accepts_gear(sdef, g):
			res.append(gid)
	return res


func gear_bonus(stat_kind: int, member_id: int = 0) -> int:
	var total := 0
	if not equipped.has(member_id):
		return 0
	var slots: Dictionary = equipped[member_id]
	for slot_key in slots.keys():
		var gid := int(slots[slot_key])
		if gid < 0:
			continue
		var g := DataStore.get_gear(gid)
		if int(g.get("member", -1)) == member_id and int(g.get("stat", -1)) == stat_kind:
			total += int(g.get("amt", 0))
	return total


func preview_stats_with_gear(member_id: int, slot_key: String, candidate_gear_id: int) -> Dictionary:
	var atk_before := member_atk(member_id)
	var def_before := member_def(member_id)
	# Simulate equipping candidate_gear_id cleanly (accounting for dual-slot moves)
	var saved: Dictionary = equipped.get(member_id, {}).duplicate()
	var atk_after := atk_before
	var def_after := def_before
	if candidate_gear_id < 0 or gear_owned.has(candidate_gear_id):
		if equip_gear(member_id, slot_key, candidate_gear_id):
			atk_after = member_atk(member_id)
			def_after = member_def(member_id)
	equipped[member_id] = saved
	return {
		"atk_before": atk_before,
		"atk_after": atk_after,
		"def_before": def_before,
		"def_after": def_after
	}


func base_atk_val(member_id: int = 0) -> int:
	return member_atk(member_id) - gear_bonus(0, member_id)


func base_def_val(member_id: int = 0) -> int:
	return member_def(member_id) - gear_bonus(1, member_id)


func max_hp(member_id: int = 0) -> int:
	return member_max_hp(member_id)


func max_en(member_id: int = 0) -> int:
	return member_max_en(member_id)


func atk(member_id: int = 0) -> int:
	return member_atk(member_id)


func def_stat(member_id: int = 0) -> int:
	return member_def(member_id)


func need_xp(member_id: int = 0) -> int:
	var level := member_lv(member_id)
	return Leveling.threshold(level)


func heal_all() -> void:
	hp = max_hp()
	en = max_en()
	for mid in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		var joined := warlock_joined() if mid == WARLOCK_MEMBER else (waterys_joined if mid == WATERYS_MEMBER else gamersnacks_joined)
		if joined or member_state.has(mid):
			_ensure_member_state(mid)
			member_state[mid]["hp"] = member_max_hp(mid)
			member_state[mid]["en"] = member_max_en(mid)


func can_cast_field_skill(caster_id: int, skill_id: int) -> Dictionary:
	var sk := skill_for_member(caster_id,skill_id)
	if sk.is_empty() or not member_alive(caster_id):
		return {"ok": false, "reason": "Unavailable"}
	if not bool(sk.get("field", false)):
		return {"ok": false, "reason": "Battle only"}
	var cost := int(sk.get("cost", 0))
	if member_en(caster_id) < cost:
		return {"ok": false, "reason": "Low EN"}
	var kind := int(sk.get("kind", 0))
	if kind == 1 or kind == 5 or kind == 10:
		for mid in active_party_ids():
			if member_hp(mid) < member_max_hp(mid) and (kind==10 or member_alive(mid)):
				return {"ok": true, "reason": ""}
		return {"ok": false, "reason": "Full HP"}
	if member_hp(caster_id) >= member_max_hp(caster_id):
		return {"ok": false, "reason": "Full HP"}
	return {"ok": true, "reason": ""}


func cast_field_skill(caster_id: int, skill_id: int, target_id: int) -> Dictionary:
	var chk := can_cast_field_skill(caster_id, skill_id)
	if not bool(chk["ok"]):
		return {"ok": false, "msg1": "Cannot cast.", "msg2": str(chk["reason"])}
	var sk := skill_for_member(caster_id,skill_id)
	if int(sk.get("kind",0))==1 and not member_alive(target_id):
		return {"ok":false,"msg1":"Cannot cast.","msg2":"Choose a living ally."}
	member_set_en(caster_id, member_en(caster_id) - int(sk.get("cost", 0)))
	# Exact SNES healing formula (src/main.c:587,590): skPow[sk] + atkOf(m)/2
	var heal_amt := skill_healing(caster_id,target_id if target_id>=0 else caster_id,sk)
	var kind := int(sk.get("kind", 0))
	var healed := 0
	if kind == 5 or kind == 10:
		for mid in active_party_ids():
			if kind!=10 and not member_alive(mid):continue
			var before := member_hp(mid)
			if kind == 10 and before <= 0:
				before = 0
			member_set_hp(mid, before + skill_healing(caster_id,mid,sk))
			healed += member_hp(mid) - before
		return {
			"ok": true,
			"msg1": "%s: %s!" % [member_name(caster_id), str(sk.get("name", ""))],
			"msg2": "The party recovers %d HP." % healed
		}
	var tid := target_id if target_id in active_party_ids() else caster_id
	var before2 := member_hp(tid)
	member_set_hp(tid, before2 + heal_amt)
	healed = member_hp(tid) - before2
	return {
		"ok": true,
		"msg1": "%s: %s!" % [member_name(caster_id), str(sk.get("name", ""))],
		"msg2": "%d HP to %s." % [healed, member_name(tid)]
	}


func damage_member(member_id: int, amount: int) -> int:
	if debug_invincible: return 0
	var before := member_hp(member_id)
	member_set_hp(member_id, before - maxi(0, amount))
	return before - member_hp(member_id)


func award_xp(member_id: int, amount: int) -> int:
	last_level_rewards.erase(member_id)
	if not member_alive(member_id) or amount<=0 or member_lv(member_id)>=int(Leveling.data.cap): return 0
	var before_level:=member_lv(member_id)
	var before_stats: Array=[member_max_hp(member_id),member_max_en(member_id),member_atk(member_id),member_def(member_id)]
	var before_skills:=member_learned_skills(member_id)
	var progress:=float(member_xp(member_id))+float(xp_fractions.get(member_id,0.0))+amount
	var level:=before_level
	while level<int(Leveling.data.cap) and progress>=Leveling.threshold(level):
		progress-=Leveling.threshold(level);level+=1
	if level==int(Leveling.data.cap):progress=0
	if member_id==0:lv=level;xp=int(progress)
	else:member_state[member_id].lv=level;member_state[member_id].xp=int(progress)
	xp_fractions[member_id]=progress-int(progress)
	var gains:Array=[member_max_hp(member_id)-int(before_stats[0]),member_max_en(member_id)-int(before_stats[1]),member_atk(member_id)-int(before_stats[2]),member_def(member_id)-int(before_stats[3])]
	member_set_hp(member_id,member_hp(member_id)+int(gains[0]))
	member_set_en(member_id,member_en(member_id)+int(gains[1]))
	var new_skills:Array=[]
	for sid in member_learned_skills(member_id):
		if sid not in before_skills:new_skills.append(sid)
	var milestones:Array=[]
	for gate in [5,10,15]:
		if before_level<gate and level>=gate:milestones.append(gate)
	if level>before_level:last_level_rewards[member_id]={"from":before_level,"level":level,"gains":gains,"skills":new_skills,"milestones":milestones,"next":Leveling.next_skill(member_role(member_id),level)}
	return level-before_level

const SHELL_WARD_SKILL := 33


func _with_level_skills(mid: int, skills: Array[int]) -> Array[int]:
	for sid in Leveling.learned(member_role(mid),member_lv(mid))+known_level_skills.get(mid,[]):
		if DataStore.skills.has(int(sid)) and int(sid) not in skills:skills.append(int(sid))
	# Old Mossback's gift: the whole party learns Shell Ward.
	if flags.has("SHELL_WARD") and DataStore.skills.has(SHELL_WARD_SKILL) and SHELL_WARD_SKILL not in skills:
		skills.append(SHELL_WARD_SKILL)
	return skills

func skill_for_member(mid: int, sid: int) -> Dictionary:
	return Leveling.effective(DataStore.get_skill(sid),member_role(mid),member_lv(mid))

func skill_healing(caster: int, target: int, sk: Dictionary) -> int:
	var legacy:=int(sk.get("pow",0))+member_atk(caster)/2
	var ratio:=float(sk.get("heal_ratio",Leveling.data.healing_ratio))
	return maxi(legacy,roundi(member_max_hp(target)*ratio))

func _migrate_leveling(raw: Dictionary) -> Dictionary:
	var d:=raw.duplicate(true)
	if int(d.get("leveling_version",0))>=1:return d
	var cls:=clampi(int(d.get("hero_class",0)),0,DataStore.classes.size()-1)
	var templates:Dictionary={0:DataStore.get_class_data(cls),1:_waterys_data(),2:_gamer_data()}
	var fractions:Dictionary={}
	var members:Dictionary=d.get("members",{})
	for mid in [0,1,2]:
		var row:Dictionary=d if mid==0 else members.get(str(mid),members.get(mid,{}))
		if row.is_empty():continue
		var level:=clampi(int(row.get("lv",1)),1,40)
		var role:=str(templates[mid].get("key","mage")) if mid==0 else ("waterys" if mid==1 else "gamer")
		var progress:=Leveling.migrated_progress(float(row.get("xp",0)),level) if level<40 else 0.0
		row.xp=int(progress);fractions[str(mid)]=progress-int(progress)
		for stat in ["hp","en"]:
			var base:=int(templates[mid].get("base_"+stat,1))
			var old_max:=base+int(int(templates[mid].get("gr_"+stat,0))*(level-1)/2)
			var new_max:=Leveling.stat(base,float(Leveling.data.growth[role][stat]),level)
			row[stat]=Leveling.proportional(int(row.get(stat,old_max)),old_max,new_max)
		if mid!=0:members[str(mid)]=row
	d.members=members;d.xp_fractions=fractions;d.leveling_version=1
	return d



func join_waterys(level_override: int = -1) -> void:
	if not waterys_joined: ultimate_charge[WATERYS_MEMBER]=0
	waterys_joined = true
	var join_lv := level_override if level_override > 0 else maxi(1, lv)
	member_state[WATERYS_MEMBER] = {
		"lv": clampi(join_lv, 1, 40),
		"xp": 0,
		"hp": 0,
		"en": 0
	}
	_ensure_member_slots(WATERYS_MEMBER)
	member_state[WATERYS_MEMBER]["hp"] = member_max_hp(WATERYS_MEMBER)
	member_state[WATERYS_MEMBER]["en"] = member_max_en(WATERYS_MEMBER)
	active_party_ids()
	flags["WATERYS_JOINED"] = true


func join_gamersnacks(level_override: int = -1) -> void:
	## Exact SNES main.c:1396 (act 20): hasG=1, lv=hero lv, xp=0, full HP/EN, levelup SFX.
	if not gamersnacks_joined: ultimate_charge[GAMER_MEMBER]=0
	gamersnacks_joined = true
	var join_lv := level_override if level_override > 0 else maxi(1, lv)
	member_state[GAMER_MEMBER] = {
		"lv": clampi(join_lv, 1, 40),
		"xp": 0,
		"hp": 0,
		"en": 0
	}
	_ensure_member_slots(GAMER_MEMBER)
	member_state[GAMER_MEMBER]["hp"] = member_max_hp(GAMER_MEMBER)
	member_state[GAMER_MEMBER]["en"] = member_max_en(GAMER_MEMBER)
	active_party_ids()
	flags["GAMER_JOINED"] = true
	AudioManager.play_sfx("levelup")


func can_talk() -> bool:
	return map_id.begins_with("secret_") or waterys_joined or gamersnacks_joined or dog_shown()


func next_banter_scene() -> String:
	if map_id.begins_with("secret_"):
		if flags.has("ISLE_BOAT"): return "isle_row_talk"
		banter_step+=1
		return "isle_talk" if banter_step%2==1 else "isle_quiet_talk"
	## Exact SNES main.c:1209-1212 banter router (duo every 5th when both joined; else alternating).
	if not waterys_joined and not gamersnacks_joined:
		return ""
	var step := banter_step
	banter_step += 1
	if waterys_joined and gamersnacks_joined:
		if step % 5 == 4:
			return "duo_talk"
		if step % 2 == 0:
			return "wban_%d" % ((step / 2) % 6)
		return "gban_%d" % ((step / 2) % 6)
	if waterys_joined:
		return "wban_%d" % (step % 6)
	return "gban_%d" % (step % 6)


func revive_party_after_win() -> void:
	for mid in active_party_ids():
		if member_hp(mid) <= 0:
			member_set_hp(mid, 1)


func give_item(item_id: int, amount: int) -> void:
	var cur := int(inv.get(item_id, 0))
	inv[item_id] = mini(9, cur + amount)


func consume_item(item_id: int) -> bool:
	var cur := int(inv.get(item_id, 0))
	if cur <= 0:
		return false
	if cur == 1:
		inv.erase(item_id)
	else:
		inv[item_id] = cur - 1
	return true


func give_gear(gear_id: int) -> void:
	gear_owned[gear_id] = true
	var g := DataStore.get_gear(gear_id)
	if g.is_empty():
		return
	var m := int(g.get("member", 0))
	_ensure_member_slots(m)
	# GEAR.md rule: auto-equip into an empty compatible slot, or replace an equipped piece
	# if strictly better (higher amt for same owner + stat); old piece stays in inventory.
	var compat_keys: Array[String] = []
	for sdef in DataStore.equipment_slots:
		if DataStore.slot_accepts_gear(sdef, g):
			compat_keys.append(str(sdef["key"]))
	for sk in compat_keys:
		if get_equipped(m, sk) < 0:
			equip_gear(m, sk, gear_id)
			return
	var new_stat := int(g.get("stat", -1))
	var new_amt := int(g.get("amt", 0))
	var best_replace_slot := ""
	var weakest_amt := new_amt
	for sk in compat_keys:
		var cur_gid := get_equipped(m, sk)
		if cur_gid < 0 or cur_gid == gear_id:
			continue
		var cg := DataStore.get_gear(cur_gid)
		if int(cg.get("stat", -2)) == new_stat and int(cg.get("amt", 0)) < weakest_amt:
			weakest_amt = int(cg.get("amt", 0))
			best_replace_slot = sk
	if not best_replace_slot.is_empty():
		equip_gear(m, best_replace_slot, gear_id)


## Rewards that an after-battle talk used to hand out. They come with the
## victory flag, so closing the game during that talk can never lose them.
## Safe to call again: each reward is given once.
func settle_boss_rewards() -> void:
	if flags.has("SPIRE_F5_BOSS") and not spire.has_key("spire_f05"):
		give_gear(26)
		spire.add_shards(25)
		spire.grant_key("spire_f05")
	if flags.has("SPIRE_F10_BOSS") and not spire.has_key("spire_f10"):
		give_gear(25)
		spire.add_shards(50)
		spire.unlocked_wing = maxi(1, spire.unlocked_wing)
		spire.grant_key("spire_f10")
		flags["SPIRE_ELEVATOR_W1"] = true
	if flags.has("MOSS_BORER") and not flags.has("MOSS_BORER_GEAR"):
		flags["MOSS_BORER_GEAR"] = true
		give_gear(35)


func dog_shown() -> bool:
	return qstate >= 4 or (coldmountain_enabled and qstate >= 1)


func island_missing() -> String:
	var parts: Array[String] = []
	for key in DataStore.island.parts:
		if not flags.has("ISLE_"+key): parts.append(DataStore.island.parts[key])
	return ", ".join(parts)

func get_current_goal() -> Dictionary:
	var goal := ""
	if map_id.begins_with("secret_"):
		if not flags.has("ISLE_CRABS"): goal = "shore"
		elif not flags.has("ISLE_VIEW"): goal = "home"
		elif island_missing() != "": goal = "parts"
		elif not flags.has("ISLE_BOAT"): goal = "ready"
		else: goal = "leave"
	elif flags.has("ISLE_LANDED") and qstate==0 and (coldmountain_enabled or not gamersnacks_joined):
		goal = "town" if gamersnacks_joined else "gamer"
	if goal != "":
		var text:Array = DataStore.island.goals[goal]
		return {"line1":text[0],"line2":str(text[1]).replace("{parts}",island_missing())}
	## Exact SNES main.c:378-390 goal progression (Turtle Town -> Mossback Woods -> Shellstone Ruins -> Waterys -> Snackwreck Beach -> Tuck -> Lantern -> Ember -> Foreman -> Portal).
	if coldmountain_enabled:
		if qstate == 0:
			return {"line1": "Talk to Waterys in", "line2": "the middle of Turtle Town."}
		if qstate == 1:
			return {"line1": "Find Coldmountain in", "line2": "Turtle Town Woods (east exit)."}
		if qstate == 2:
			return {"line1": "Follow the clue to", "line2": "Shellstone Ruins (east of Turtle Town Woods)."}
		if qstate == 3:
			return {"line1": "Tell Waterys what", "line2": "happened (Turtle Town)."}
	if not waterys_joined:
		return {"line1": "Talk to Waterys in", "line2": "Turtle Town."}
	if not gamersnacks_joined:
		return {"line1": "A picnic at Snackwreck Beach", "line2": "(south-west) needs help!"}
	if not flags.has("TUCK"):
		return {"line1": "Talk to Foreman Tuck", "line2": "in Turtle Town."}
	if not flags.has("LANTERN"):
		return {"line1": "Get Tuck's lantern in", "line2": "King Bat's Grotto (north-west)."}
	if not flags.has("EMBER"):
		return {"line1": "Get the Warm Ember in", "line2": "Tortuga Temple (north)."}
	if not flags.has("FOREMAN"):
		return {"line1": "Stop the drilling in", "line2": "Frostcopper Mine (north-east)."}
	if not flags.has("PORTAL"):
		return {"line1": "The portal door in", "line2": "Turtle Town is open!"}
	if flags.has("FUT_ARRIVED"):
		if not flags.has("PIP_MET"):
			return {"line1": "Find people in Frozen", "line2": "Turtle Town (NW Gearhaven)."}
		if not flags.has("OVERSEER"):
			return {"line1": "Get the Heat Coil in", "line2": "Frozen Mossback Woods (north-east)"}
		if not flags.has("HEARTH"):
			return {"line1": "Put the Heat Coil in the", "line2": "Hearth (Frozen Turtle Town)."}
		if not flags.has("RECORDS") and not flags.has("HRSHADE"):
			return {"line1": "Search the records in", "line2": "Buried Shellstone Ruins (south-east)."}
		if not flags.has("HRSHADE"):
			return {"line1": "Get the keycard from HR in", "line2": "Ice Grotto (north-west)."}
		if not flags.has("PIP_CARD"):
			return {"line1": "Show Pip the keycard", "line2": "(Frozen Turtle Town)."}
		if not flags.has("GATE1"):
			return {"line1": "Swipe the keycard at", "line2": "Snowstorm Tower, north-east."}
		if not flags.has("SW_B"):
			return {"line1": "Find the two switches on", "line2": "Tower 2F."}
		if not flags.has("PASSWORD"):
			return {"line1": "Unlock the server room", "line2": "on Tower 3F (password?)."}
		if not flags.has("EXEC"):
			return {"line1": "Stop VP Frostbyte at the", "line2": "top of Snowstorm Tower!"}
		if not flags.has("SITE0"):
			return {"line1": "Go to the Past: the door", "line2": "in Frostroot Cavern is open."}
		if not flags.has("ROWAN_MET"):
			return {"line1": "Ask about SITE 0 in", "line2": "Elderroot's Turtleberry Hollow."}
		if not flags.has("THORNHORN"):
			return {"line1": "Calm the wild boar in", "line2": "Old Mossback Woods (north-east)."}
		if not flags.has("GRUDGE"):
			return {"line1": "Find the white ship at", "line2": "Pearlscale Inlet (south-west)."}
		if not flags.has("WRAITH"):
			return {"line1": "Save the sun flame in", "line2": "Shellspire Temple (south-east)."}
		if not flags.has("CONTRACT"):
			return {"line1": "Bring the 3 Pact Shards", "line2": "to Elder Rowan."}
		if not flags.has("CDOOR"):
			return {"line1": "Open the Contract Door", "line2": "in Frostroot Cavern."}
		if not flags.has("FOUNDER"):
			return {"line1": "Find the Frost Seed, deep", "line2": "under Frostroot Cavern."}
		if not flags.has("MOSS_INSIDE"):
			return {"line1": "Something is wrong with", "line2": "Mossback Woods (north-east)."}
		if not flags.has("MOSS_GIANT"):
			return {"line1": "Calm the Sleeping Giant", "line2": "in Mossback Woods."}
		return {"line1": "To be continued: the", "line2": "final act! (next update)"}
	return {"line1": "Explore the Past and", "line2": "the Future (portal)."}


func slot_path(slot: int) -> String:
	if slot < 1 or slot > SLOT_COUNT:
		return ""
	if slot == 1:
		return _first_path
	if _first_path == DEFAULT_SAVE_PATH:
		return "user://waterys_quest_save_%d.json" % slot
	# Test scenes and captures supply their own isolated save path.
	return _first_path.get_basename() + "_%d.json" % slot


func migrate_legacy_save(legacy: String = LEGACY_SAVE_PATH) -> bool:
	var target := slot_path(1)
	if FileAccess.file_exists(target) or not FileAccess.file_exists(legacy):
		return true
	var temp := target + ".migrating"
	if DirAccess.copy_absolute(legacy, temp) != OK:
		return false
	if FileAccess.get_sha256(legacy) != FileAccess.get_sha256(temp):
		return false
	if FileAccess.file_exists(target):
		return true
	return DirAccess.rename_absolute(temp, target) == OK


func has_any_save() -> bool:
	for slot in range(1, SLOT_COUNT + 1):
		if FileAccess.file_exists(slot_path(slot)):
			return true
	return false


func _read_slot(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if not data.has("hero_class") or not data.has("map_id"):
		return {}
	for key in ["hero_class", "lv", "xp", "hp", "en", "gold", "face", "px", "py", "qstate", "coat", "leveling_version"]:
		if data.has(key) and typeof(data[key]) not in [TYPE_FLOAT, TYPE_INT]:
			return {}
	for key in ["members", "inv", "equipped", "xp_fractions", "known_skills"]:
		if not data.get(key, {}) is Dictionary:
			return {}
	for key in ["members", "equipped"]:
		for member in data.get(key, {}).values():
			if not member is Dictionary:
				return {}
	for skills in data.get("known_skills", {}).values():
		if not skills is Array:
			return {}
	for key in ["gear", "chests", "party_ids"]:
		if not data.get(key, []) is Array:
			return {}
	return data


func _play_seconds(data: Dictionary) -> float:
	var seconds: Variant = data.get("play_seconds", data.get("play_time_seconds", data.get("play_time", 0)))
	return maxf(0, float(seconds)) if typeof(seconds) in [TYPE_INT, TYPE_FLOAT] else 0.0


func slot_summary(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var data := _read_slot(path)
	if data.is_empty():
		return {"invalid": true}
	var label := clean_hero_name(str(data.get("hero_name", "")))
	if label.is_empty():
		label = str(DataStore.get_class_data(int(data.hero_class)).get("name", "HERO"))
	var area := str(DataStore.get_map(str(data.map_id)).get("name", "Turtle Town"))
	var stamp := FileAccess.get_modified_time(path)
	if slot == 1 and _first_path == DEFAULT_SAVE_PATH and FileAccess.file_exists(LEGACY_SAVE_PATH) and FileAccess.get_sha256(path) == FileAccess.get_sha256(LEGACY_SAVE_PATH):
		stamp = FileAccess.get_modified_time(LEGACY_SAVE_PATH)
	var date := Time.get_date_string_from_unix_time(stamp + int(Time.get_time_zone_from_system().bias) * 60)
	var seconds := int(_play_seconds(data))
	var elapsed := ""
	if seconds > 0 or data.has("play_seconds"):
		elapsed = "%02d:%02d" % [floori(seconds / 3600.0), floori(seconds / 60.0) % 60]
	return {"name": label, "area": area, "level": int(data.get("lv", 1)), "date": date, "time": elapsed}


func save_to_slot(slot: int) -> bool:
	if god_mode or debug_room_active or slot_path(slot).is_empty():
		return false
	var previous := active_slot
	active_slot = slot
	if save_game():
		return true
	active_slot = previous
	return false


func load_slot(slot: int) -> bool:
	var data := _read_slot(slot_path(slot))
	if data.is_empty() or not _apply_save_payload(data):
		return false
	active_slot = slot
	return true


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


func _save_payload() -> Dictionary:
	var fractions_out:Dictionary={}
	var known_out:Dictionary={}
	for mid in [0,1,2,3]:
		fractions_out[str(mid)]=float(xp_fractions.get(mid,0.0))
		known_out[str(mid)]=member_learned_skills(mid) if mid in active_party_ids() else known_level_skills.get(mid,[]).duplicate()
	var inv_str: Dictionary = {}
	for k in inv.keys():
		inv_str[str(k)] = int(inv[k])
	var gear_arr: Array = []
	for k in gear_owned.keys():
		gear_arr.append(int(k))
	var chest_arr: Array = []
	for k in chests_open.keys():
		chest_arr.append(int(k))
	var eq_out: Dictionary = {}
	for mid in equipped.keys():
		eq_out[str(mid)] = equipped[mid]
	var members_out: Dictionary = {}
	for mid in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		if member_state.has(mid):
			members_out[str(mid)] = member_state[mid].duplicate()

	var discovery := {}
	for id in explored:
		discovery[id] = Marshalls.raw_to_base64(explored[id])
	var payload := {
		"explored": discovery,
		"version": 6,
		"play_seconds": play_seconds,
		"clock_min": clock_min,
		"leveling_version": 1,
		"xp_fractions": fractions_out,
		"known_skills": known_out,
		"ultimate_charge": UltimateCharge.clean(ultimate_charge),
		"hero_class": hero_class,
		"hero_name": custom_hero_name,
		"qstate": qstate,
		"gate_open": gate_open,
		"foe_down": foe_down,
		"map_id": map_id,
		"layout_version": DataStore.get_map(map_id).get("layout_version", 0),
		"px": px,
		"py": py,
		"face": face,
		"lv": lv,
		"xp": xp,
		"hp": hp,
		"en": en,
		"gold": gold,
		"inv": inv_str,
		"gear": gear_arr,
		"equipped": eq_out,
		"chests": chest_arr,
		"waterys_joined": waterys_joined,
		"gamersnacks_joined": gamersnacks_joined,
		"party_ids": active_party_ids(),
		"coat": coat,
		"flags": flags,
		"members": members_out,
		"spire_expanded": true,
		"spire": spire.serialize()
	}
	return payload


func in_phase2_spire_puzzle() -> bool:
	return map_id.begins_with("spire_f") and not map_id.ends_with("_arena") and int(DataStore.get_map(map_id).get("spire_floor",0)) in range(11,31)


func in_spire_test() -> bool:
	return debug_room_active and not _spire_test_checkpoint.is_empty()


func checkpoint_spire_test() -> void:
	if debug_room_active:
		_spire_test_checkpoint = _save_payload().duplicate(true)


func save_game() -> bool:
	if in_phase2_spire_puzzle(): return false
	if in_spire_test():
		checkpoint_spire_test()
		return true
	if god_mode: return true # Testing never writes normal progression.
	if debug_room_active: return true # Autosaves skip the Debug Room; the real game state is restored on leaving.
	var path := save_path
	if path.is_empty() or path == LEGACY_SAVE_PATH:
		return false
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var contents := JSON.stringify(_save_payload(), "\t")
	file.store_string(contents)
	file.close()
	if FileAccess.get_file_as_string(temp) != contents:
		return false
	return DirAccess.rename_absolute(temp, path) == OK


func load_game() -> bool:
	if in_spire_test():
		return _apply_save_payload(_spire_test_checkpoint.duplicate(true))
	return load_slot(active_slot)


func _apply_save_payload(d: Dictionary) -> bool:
	d=_migrate_leveling(d)
	explored.clear()
	if d.get("explored") is Dictionary:
		for id in d.explored:
			if d.explored[id] is String:
				explored[id] = Marshalls.base64_to_raw(d.explored[id])
	play_seconds = _play_seconds(d)
	clock_min = DayNight.wrap_min(float(d.get("clock_min", DayNight.START_MINUTES))) if (d.get("clock_min", 0) is float or d.get("clock_min", 0) is int) else DayNight.START_MINUTES
	spire.deserialize(d.get("spire", {}))
	xp_fractions.clear();known_level_skills.clear();last_level_rewards.clear()
	for mid in [0,1,2,3]:
		xp_fractions[mid]=clampf(float(d.get("xp_fractions",{}).get(str(mid),d.get("xp_fractions",{}).get(mid,0))),0.0,0.999999999)
		known_level_skills[mid]=d.get("known_skills",{}).get(str(mid),d.get("known_skills",{}).get(mid,[])).duplicate()
	ultimate_charge = UltimateCharge.clean(d.get("ultimate_charge",{}))
	hero_class = clampi(int(d.get("hero_class", 0)), 0, DataStore.classes.size() - 1)
	custom_hero_name = clean_hero_name(str(d.get("hero_name", ""))) if d.get("hero_name", "") is String else ""
	qstate = int(d.get("qstate", 0))
	gate_open = bool(d.get("gate_open", false))
	foe_down = bool(d.get("foe_down", false))
	map_id = str(d.get("map_id", "town_a"))
	if DataStore.get_map(map_id).is_empty():
		map_id = "town_a"
	px = float(d.get("px", 120.0))
	py = float(d.get("py", 200.0))
	# Relocated rooms can leave a formerly legal position behind a gate.
	# Only migrate saves from an earlier layout, keeping the current floor.
	var floor_data := DataStore.get_map(map_id)
	if int(d.get("layout_version", 0)) < int(floor_data.get("layout_version", 0)):
		px = float(floor_data.spawn_px[0])
		py = float(floor_data.spawn_px[1])
	if not d.get("spire_expanded", false) and map_id.begins_with("spire_f"):
		var arena := DataStore.get_map(map_id)
		if arena.has("spire_aisle"):
			# Preserve the checkpoint's offset from the old sanctuary entrance.
			px += 48
			py += (int(arena.spire_aisle) - 8) * 8
	face = clampi(int(d.get("face", 0)), 0, 3)
	lv = clampi(int(d.get("lv", 1)), 1, 40)
	xp = maxi(0, int(d.get("xp", 0)))
	gold = clampi(int(d.get("gold", 10)), 0, 9999)

	inv.clear()
	var inv_raw: Dictionary = d.get("inv", {})
	for k in inv_raw.keys():
		var cnt := int(inv_raw[k])
		if cnt > 0:
			inv[int(k)] = mini(9, cnt)

	gear_owned.clear()
	_init_empty_equipment()
	for gid in d.get("gear", []):
		gear_owned[int(gid)] = true

	waterys_joined = bool(d.get("waterys_joined", false))
	gamersnacks_joined = bool(d.get("gamersnacks_joined", false))
	coat = clampi(int(d.get("coat", 0)), 0, 2)
	flags.clear()
	if d.has("flags") and typeof(d["flags"]) == TYPE_DICTIONARY:
		for k in d["flags"].keys():
			flags[str(k)] = d["flags"][k]
	if flags.has("ISLE_LANDED") and not flags.has("BOAT_WRECKED"):
		flags["BOAT_WRECKED"] = true
	# Older F30 victories predate the field lens. Never replay the gear/shard award.
	if flags.has("SPIRE_F30_BOSS"):
		flags["HORIZON_LENS"] = true
	if flags.has("GAMER_JOINED"):
		gamersnacks_joined = true
	party_ids = [0]
	if d.has("party_ids") and typeof(d["party_ids"]) == TYPE_ARRAY:
		for mid in d["party_ids"]:
			if not party_ids.has(int(mid)):
				party_ids.append(int(mid))
	if waterys_joined and not party_ids.has(WATERYS_MEMBER):
		party_ids.append(WATERYS_MEMBER)
	if gamersnacks_joined and not party_ids.has(GAMER_MEMBER):
		party_ids.append(GAMER_MEMBER)
	member_state.clear()
	if d.has("members") and typeof(d["members"]) == TYPE_DICTIONARY:
		for k in d["members"].keys():
			var md: Dictionary = d["members"][k]
			member_state[int(k)] = {
				"lv": clampi(int(md.get("lv", 1)), 1, 40),
				"xp": maxi(0, int(md.get("xp", 0))),
				"hp": maxi(0, int(md.get("hp", 0))),
				"en": maxi(0, int(md.get("en", 0)))
			}
	if waterys_joined and not member_state.has(WATERYS_MEMBER):
		join_waterys()
	if warlock_joined(): recruit_warlock()
	if gamersnacks_joined and not member_state.has(GAMER_MEMBER):
		join_gamersnacks()
	if d.has("equipped") and typeof(d["equipped"]) == TYPE_DICTIONARY:
		var eq_in: Dictionary = d["equipped"]
		for mid_str in eq_in.keys():
			var mid := int(mid_str)
			_ensure_member_slots(mid)
			var slots_in: Dictionary = eq_in[mid_str]
			for sk in slots_in.keys():
				var gid := int(slots_in[sk])
				if gid < 0 or gear_owned.has(gid):
					equipped[mid][str(sk)] = gid
	else:
		# Upgrade v1 saves: auto-equip owned gear via data-driven slot rules
		for gid in gear_owned.keys():
			give_gear(int(gid))

	# Clamp after the gear is back: Spire set pieces raise max HP.
	for mid in [WATERYS_MEMBER, GAMER_MEMBER, WARLOCK_MEMBER]:
		var joined := warlock_joined() if mid == WARLOCK_MEMBER else (waterys_joined if mid == WATERYS_MEMBER else gamersnacks_joined)
		if joined:
			_ensure_member_slots(mid)
			member_state[mid]["hp"] = clampi(member_hp(mid), 0, member_max_hp(mid))
			member_state[mid]["en"] = clampi(member_en(mid), 0, member_max_en(mid))

	chests_open.clear()
	for cid in d.get("chests", []):
		chests_open[int(cid)] = true

	hp = clampi(int(d.get("hp", max_hp())), 0, max_hp())
	en = clampi(int(d.get("en", max_en())), 0, max_en())
	foes_dead.clear()
	reset_trail()
	settle_boss_rewards() # Repairs saves made during an older after-battle talk.
	return true
