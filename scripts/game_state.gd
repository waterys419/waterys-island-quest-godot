extends Node
## GameState: party stats, quest flags, inventory, slotted equipment (exact SNES gear numbers),
## field magic casting, map position, and JSON save/load.
##
## Member 0 keeps the original hero fields (lv/xp/hp/en) so existing menu/smoke callers stay
## source-compatible. Waterys is member 1 and lives in `member_state`; every stat helper takes
## an optional member id. Shellstone Ruins extras are bootstrapped here because this job's allowed edit
## list deliberately leaves DataStore untouched.

const DEFAULT_SAVE_PATH := "user://waterys_quest_save.json"
const WATERYS_MEMBER := 1
const GAMER_MEMBER := 2
const COAT_NAMES := ["Brown", "Snowy White", "Sunset Gold"]

var god_mode := false # Any debug option active; normal saves stay paused.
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

var save_path: String = DEFAULT_SAVE_PATH

var hero_class: int = 0
var custom_hero_name: String = ""
const HERO_NAME_LIMIT := 7

func clean_hero_name(value: String) -> String:
	var cleaned := ""
	for character in value.strip_edges():
		if character in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 '-":
			cleaned += character
	return cleaned.left(HERO_NAME_LIMIT).strip_edges()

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
	_bootstrap_ruins_data()


func _bootstrap_ruins_data() -> void:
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
	for extra_map in ["ruins_c", "coast_g", "cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "shrine_f", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths", "portal_hub", "ow_present", "tea_house", "ow_future", "ow_past", "hollow_b2", "hollow_b3", "past_cave", "deep_hollow", "past_shrine", "past_temple", "past_cove", "old_forest", "village_a", "frozen_town", "warming_hut", "frozen_forest", "buried_ruins", "ice_cave", "snowstorm_tower", "tower_2f", "tower_3f", "boardroom", "locked_shrine", "frozen_coast"]:
		var md := _read_json_dict("res://data/maps/%s.json" % extra_map)
		if not md.is_empty():
			DataStore.maps[extra_map] = md
	for extra_dlg_path in ["res://data/dialogue_ruins.json", "res://data/dialogue_coast.json", "res://data/dialogue_ch2.json", "res://data/dialogue_future.json", "res://data/dialogue_past.json"]:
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


func new_game(cls_id: int) -> void:
	hero_class = clampi(cls_id, 0, 3)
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


func active_party_ids() -> Array[int]:
	var out: Array[int] = [0]
	if waterys_joined:
		out.append(WATERYS_MEMBER)
	if gamersnacks_joined:
		out.append(GAMER_MEMBER)
	party_ids = out
	return party_ids.duplicate()


func hero_name() -> String:
	if not custom_hero_name.is_empty():
		return custom_hero_name
	return str(DataStore.get_class_data(hero_class).get("name", "HERO"))


func member_name(member_id: int) -> String:
	if member_id == WATERYS_MEMBER:
		return str(waterys_template.get("name", "Waterys"))
	if member_id == GAMER_MEMBER:
		return str(gamer_template.get("name", "Gamersnacks"))
	if member_id == 0:
		return hero_name()
	return "ALLY"


func member_role(member_id: int) -> String:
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
	if member_id == WATERYS_MEMBER or member_id == GAMER_MEMBER:
		_ensure_member_state(member_id)
		return int(member_state[member_id].get("lv", maxi(1, lv)))
	return lv


func member_xp(member_id: int) -> int:
	if member_id == WATERYS_MEMBER or member_id == GAMER_MEMBER:
		_ensure_member_state(member_id)
		return int(member_state[member_id].get("xp", 0))
	return xp


func member_hp(member_id: int) -> int:
	if member_id == WATERYS_MEMBER or member_id == GAMER_MEMBER:
		_ensure_member_state(member_id)
		return clampi(int(member_state[member_id].get("hp", 0)), 0, member_max_hp(member_id))
	return hp


func member_en(member_id: int) -> int:
	if debug_infinite_en: return member_max_en(member_id)
	if member_id == WATERYS_MEMBER or member_id == GAMER_MEMBER:
		_ensure_member_state(member_id)
		return clampi(int(member_state[member_id].get("en", 0)), 0, member_max_en(member_id))
	return en


func member_max_hp(member_id: int) -> int:
	if member_id == WATERYS_MEMBER:
		var w := _waterys_data()
		return int(w.get("base_hp", 24)) + int(w.get("gr_hp", 8)) * (member_lv(member_id) - 1) / 2
	if member_id == GAMER_MEMBER:
		var g := _gamer_data()
		return int(g.get("base_hp", 38)) + int(g.get("gr_hp", 12)) * (member_lv(member_id) - 1) / 2
	var c := DataStore.get_class_data(hero_class)
	return int(c.get("base_hp", 25)) + int(c.get("gr_hp", 8)) * (lv - 1) / 2


func member_max_en(member_id: int) -> int:
	if member_id == WATERYS_MEMBER:
		var w := _waterys_data()
		return int(w.get("base_en", 14)) + int(w.get("gr_en", 4)) * (member_lv(member_id) - 1) / 2
	if member_id == GAMER_MEMBER:
		var g := _gamer_data()
		return int(g.get("base_en", 6)) + int(g.get("gr_en", 2)) * (member_lv(member_id) - 1) / 2
	var c := DataStore.get_class_data(hero_class)
	return int(c.get("base_en", 10)) + int(c.get("gr_en", 3)) * (lv - 1) / 2


func member_atk(member_id: int) -> int:
	if member_id == WATERYS_MEMBER:
		var w := _waterys_data()
		return int(w.get("base_atk", 3)) + int(w.get("gr_atk", 2)) * (member_lv(member_id) - 1) / 2 + gear_bonus(0, member_id)
	if member_id == GAMER_MEMBER:
		var g := _gamer_data()
		return int(g.get("base_atk", 5)) + int(g.get("gr_atk", 3)) * (member_lv(member_id) - 1) / 2 + gear_bonus(0, member_id)
	var c := DataStore.get_class_data(hero_class)
	return int(c.get("base_atk", 4)) + int(c.get("gr_atk", 3)) * (lv - 1) / 2 + gear_bonus(0, member_id)


func member_def(member_id: int) -> int:
	if member_id == WATERYS_MEMBER:
		var w := _waterys_data()
		return int(w.get("base_def", 1)) + int(w.get("gr_def", 1)) * (member_lv(member_id) - 1) / 2 + gear_bonus(1, member_id)
	if member_id == GAMER_MEMBER:
		var g := _gamer_data()
		return int(g.get("base_def", 2)) + int(g.get("gr_def", 2)) * (member_lv(member_id) - 1) / 2 + gear_bonus(1, member_id)
	var c := DataStore.get_class_data(hero_class)
	return int(c.get("base_def", 1)) + int(c.get("gr_def", 1)) * (lv - 1) / 2 + gear_bonus(1, member_id)


func member_set_hp(member_id: int, value: int) -> void:
	if member_id == WATERYS_MEMBER or member_id == GAMER_MEMBER:
		_ensure_member_state(member_id)
		member_state[member_id]["hp"] = clampi(value, 0, member_max_hp(member_id))
	else:
		hp = clampi(value, 0, max_hp())


func member_set_en(member_id: int, value: int) -> void:
	if member_id == WATERYS_MEMBER or member_id == GAMER_MEMBER:
		_ensure_member_state(member_id)
		member_state[member_id]["en"] = clampi(value, 0, member_max_en(member_id))
	else:
		en = clampi(value, 0, max_en())


func member_alive(member_id: int) -> bool:
	return member_hp(member_id) > 0


func member_learned_skills(member_id: int) -> Array[int]:
	var out: Array[int] = []
	if member_id == WATERYS_MEMBER:
		var w := _waterys_data()
		for sid in w.get("skills", []):
			out.append(int(sid))
		for entry in w.get("learned", []):
			if typeof(entry) == TYPE_DICTIONARY and flags.has(str(entry.get("flag", ""))):
				var sid := int(entry.get("skill", -1))
				if sid >= 0 and not out.has(sid):
					out.append(sid)
		return out
	if member_id == GAMER_MEMBER:
		var g := _gamer_data()
		for sid in g.get("skills", []):
			out.append(int(sid))
		for entry in g.get("learned", []):
			if typeof(entry) == TYPE_DICTIONARY and flags.has(str(entry.get("flag", ""))):
				var sid := int(entry.get("skill", -1))
				if sid >= 0 and not out.has(sid):
					out.append(sid)
		return out
	var c := DataStore.get_class_data(hero_class)
	for sid in c.get("skills", []):
		out.append(int(sid))
	if flags.has("SUNDER") and not out.has(22):
		out.append(22)
	if flags.has("DAWN") and not out.has(28):
		out.append(28)
	if hero_class == 3 and flags.has("KIND_H") and not out.has(19):
		out.append(19)
	return out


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
	return 8 + level * level * 4


func heal_all() -> void:
	hp = max_hp()
	en = max_en()
	for mid in [WATERYS_MEMBER, GAMER_MEMBER]:
		var joined := (waterys_joined if mid == WATERYS_MEMBER else gamersnacks_joined)
		if joined or member_state.has(mid):
			_ensure_member_state(mid)
			member_state[mid]["hp"] = member_max_hp(mid)
			member_state[mid]["en"] = member_max_en(mid)


func can_cast_field_skill(caster_id: int, skill_id: int) -> Dictionary:
	var sk := DataStore.get_skill(skill_id)
	if sk.is_empty():
		return {"ok": false, "reason": "Unknown"}
	if not bool(sk.get("field", false)):
		return {"ok": false, "reason": "Battle only"}
	var cost := int(sk.get("cost", 0))
	if member_en(caster_id) < cost:
		return {"ok": false, "reason": "Low EN"}
	var kind := int(sk.get("kind", 0))
	if kind == 1 or kind == 5 or kind == 10:
		for mid in active_party_ids():
			if member_hp(mid) < member_max_hp(mid):
				return {"ok": true, "reason": ""}
		return {"ok": false, "reason": "Full HP"}
	if member_hp(caster_id) >= member_max_hp(caster_id):
		return {"ok": false, "reason": "Full HP"}
	return {"ok": true, "reason": ""}


func cast_field_skill(caster_id: int, skill_id: int, target_id: int) -> Dictionary:
	var chk := can_cast_field_skill(caster_id, skill_id)
	if not bool(chk["ok"]):
		return {"ok": false, "msg1": "Cannot cast.", "msg2": str(chk["reason"])}
	var sk := DataStore.get_skill(skill_id)
	member_set_en(caster_id, member_en(caster_id) - int(sk.get("cost", 0)))
	# Exact SNES healing formula (src/main.c:587,590): skPow[sk] + atkOf(m)/2
	var heal_amt := int(sk.get("pow", 0)) + member_atk(caster_id) / 2
	var kind := int(sk.get("kind", 0))
	var healed := 0
	if kind == 5 or kind == 10:
		for mid in active_party_ids():
			var before := member_hp(mid)
			if kind == 10 and before <= 0:
				before = 0
			member_set_hp(mid, before + heal_amt)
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
	var levelups := 0
	if member_id == WATERYS_MEMBER or member_id == GAMER_MEMBER:
		_ensure_member_state(member_id)
		member_state[member_id]["xp"] = member_xp(member_id) + amount
		while member_lv(member_id) < 40 and member_xp(member_id) >= need_xp(member_id):
			member_state[member_id]["xp"] = member_xp(member_id) - need_xp(member_id)
			member_state[member_id]["lv"] = member_lv(member_id) + 1
			member_state[member_id]["hp"] = mini(member_max_hp(member_id), member_hp(member_id) + 2)
			member_state[member_id]["en"] = mini(member_max_en(member_id), member_en(member_id) + 1)
			levelups += 1
	else:
		xp += amount
		while lv < 40 and xp >= need_xp():
			xp -= need_xp()
			lv += 1
			hp = mini(max_hp(), hp + 2)
			en = mini(max_en(), en + 1)
			levelups += 1
	return levelups


func join_waterys(level_override: int = -1) -> void:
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


func next_banter_scene() -> String:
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


func dog_shown() -> bool:
	return qstate >= 1


func get_current_goal() -> Dictionary:
	## Exact SNES main.c:378-390 goal progression (Turtle Town -> Mossback Woods -> Shellstone Ruins -> Waterys -> Snackwreck Beach -> Tuck -> Lantern -> Ember -> Foreman -> Portal).
	if qstate == 0:
		return {"line1": "Talk to Waterys in", "line2": "the middle of Turtle Town."}
	if qstate == 1:
		return {"line1": "Find Coldmountain in", "line2": "Mossback Woods (east exit)."}
	if qstate == 2:
		return {"line1": "Follow the clue to", "line2": "Shellstone Ruins (east of Mossback Woods)."}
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
			return {"line1": "Find people in Frozen", "line2": "Turtle Town (Future, north-west)."}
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
			return {"line1": "Ask about SITE 0 in", "line2": "Turtleberry Hollow (Past)."}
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
		return {"line1": "To be continued: the", "line2": "final act! (next update)"}
	return {"line1": "Explore the Past and", "line2": "the Future (portal)."}


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


func _save_payload() -> Dictionary:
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
	for mid in [WATERYS_MEMBER, GAMER_MEMBER]:
		if member_state.has(mid):
			members_out[str(mid)] = member_state[mid].duplicate()

	var payload := {
		"version": 4,
		"hero_class": hero_class,
		"hero_name": custom_hero_name,
		"qstate": qstate,
		"gate_open": gate_open,
		"foe_down": foe_down,
		"map_id": map_id,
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
		"members": members_out
	}
	return payload


func save_game() -> bool:
	if god_mode: return true # Testing never writes normal progression.
	var payload := _save_payload()
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_error("GameState: could not write save file %s" % save_path)
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var raw := FileAccess.get_file_as_string(save_path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	return _apply_save_payload(parsed)


func _apply_save_payload(d: Dictionary) -> bool:
	hero_class = clampi(int(d.get("hero_class", 0)), 0, 3)
	custom_hero_name = clean_hero_name(str(d.get("hero_name", ""))) if d.get("hero_name", "") is String else ""
	qstate = int(d.get("qstate", 0))
	gate_open = bool(d.get("gate_open", false))
	foe_down = bool(d.get("foe_down", false))
	map_id = str(d.get("map_id", "town_a"))
	if DataStore.get_map(map_id).is_empty():
		map_id = "town_a"
	px = float(d.get("px", 120.0))
	py = float(d.get("py", 200.0))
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
	if gamersnacks_joined and not member_state.has(GAMER_MEMBER):
		join_gamersnacks()
	for mid in [WATERYS_MEMBER, GAMER_MEMBER]:
		var joined := (waterys_joined if mid == WATERYS_MEMBER else gamersnacks_joined)
		if joined:
			_ensure_member_slots(mid)
			member_state[mid]["hp"] = clampi(member_hp(mid), 0, member_max_hp(mid))
			member_state[mid]["en"] = clampi(member_en(mid), 0, member_max_en(mid))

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

	chests_open.clear()
	for cid in d.get("chests", []):
		chests_open[int(cid)] = true

	hp = clampi(int(d.get("hp", max_hp())), 1, max_hp())
	en = clampi(int(d.get("en", max_en())), 0, max_en())
	foes_dead.clear()
	reset_trail()
	return true
