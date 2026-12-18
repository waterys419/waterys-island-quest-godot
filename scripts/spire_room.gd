class_name SpireRoom
extends RefCounted
## Runtime puzzle & Era Lens engine for The Endless Spire (FORMAT.md v1 + FORMAT-v2.md + DESIGN.md §2).
## Implements Beavis's FORMAT v1 AND Astra's FORMAT v2 contracts bit-for-bit:
##   - Explicit per-era terrain grids (# . = o ~ I)
##   - Forward-only causal timelines for blocks (born), switches, and mirrors
##   - Full condition grammar (bool, plate, switch, seed, receiver, key, water_level, timer, powered, all, any, not)
##   - Past->Present->Future seed growth (seedling -> solid tree + root bridge -> passable stump)
##   - Ice sliding for player (blocks move 1 tile even on ice, never slide)
##   - Wing II (v2): global water_level (0/1/2), water thresholds, valves, floating platforms, Past floating books/crates
##   - Wing III (v2): conveyors (single post-move belt pass), Future-conducting power cables, action-countdown timers
##   - Deterministic apply_action(label, hero_cell) API matching spire_solver.py v1 & v2 bit-for-bit.

const ERA_PAST := 0
const ERA_PRESENT := 1
const ERA_FUTURE := 2
const ERA_NAMES := ["past", "present", "future"]
const WATER_LEVEL_NAMES := ["LOW", "MID", "HIGH"]
const WATER_ANIM_DURATION := 0.70
const DIRS := {
	"up": Vector2i(0, -1),
	"right": Vector2i(1, 0),
	"down": Vector2i(0, 1),
	"left": Vector2i(-1, 0),
}

var map_id: String = ""
var floor_num: int = 0
var has_puzzle: bool = false
var is_v2: bool = false
var cell_scale: int = 1
var w: int = 0
var h: int = 0
var era_locked: bool = false
var awards_floor_key: bool = false
var floor_key_id: String = ""

var shimmer_t: float = 0.0
var toast_text: String = ""
var toast_t: float = 0.0

# FORMAT v1 + v2 data
var room_cfg: Dictionary = {}
var layout_revision := 0
var grids: Array = [[], [], []]         # grids[era][y] = String of length w
var entry_at: Vector2i = Vector2i(1, 1)
var entry_era: int = ERA_PRESENT
var entry_lens: bool = false

var blocks: Array = []                  # {"id", "born": int, "init": V2i, "pos": [V2i, V2i, V2i]}
var plates: Array = []                  # {"id", "at": V2i, "eras": Array[int]}
var doors: Array = []                   # {"id", "at": V2i, "eras": Array[int], "open_when": Variant}
var switches: Array = []                # {"id", "at": V2i, "eras": Array[int], "initial": bool, "timeline": [bool,bool,bool]}
var seeds: Array = []                   # {"id", "at": V2i, "bridge": Array[V2i], "planted": bool}
var mirrors: Array = []                 # {"id", "at": V2i, "eras": Array[int], "initial": bool, "timeline": [bool,bool,bool]}
var emitters: Array = []                # {"id", "at": V2i, "dir": String, "eras": Array[int], "enabled_when": Variant}
var receivers: Array = []               # {"id", "at": V2i, "eras": Array[int]}
var chests: Array = []                  # {"id", "at": V2i, "eras": Array[int], "open_when": Variant, "reward": Dictionary}

# FORMAT v2 Wing II & III data
var initial_water_level: int = 0
var water_level: int = 0
var visual_water_level: float = 0.0
var water_prev_level: int = 0
var water_anim_t: float = 0.0
var water_anim_dir: int = 0
var water_thresholds: Dictionary = {}   # Vector2i -> int (0/1/2)
var valves: Array = []                  # {"id", "at": V2i, "level": int, "eras": Array[int]}
var platforms: Array = []               # {"id", "positions": [V2i, V2i, V2i], "eras": Array[int]}
var floats: Array = []                  # {"id", "at": V2i, "kind": String}
var conveyors: Array = []               # {"id", "at": V2i, "dir": String, "eras": Array[int]}
var belt_map: Dictionary = {}           # "era:x,y" -> String dir
var cables: Array = []                  # {"id", "at": V2i, "enabled_when": Variant}
var timers: Array = []                  # {"id", "at": V2i, "actions": int, "eras": Array[int], "remaining": int}

var has_key_obj: bool = false
var key_at: Vector2i = Vector2i(-1, -1)
var key_eras: Array = [0, 1, 2]
var has_lens_obj: bool = false
var lens_at: Vector2i = Vector2i(-1, -1)
var lens_eras: Array = [0, 1, 2]
var has_stairs_obj: bool = false
var stairs_at: Vector2i = Vector2i(-1, -1)
var stairs_eras: Array = [0, 1, 2]
var stairs_open_when: Variant = true
var has_reset_obj: bool = false
var reset_at: Vector2i = Vector2i(-1, -1)
var reset_eras: Array = [0, 1, 2]

var id_map: Dictionary = {}             # id -> {"kind": String, "idx": int}
var forbidden_block: Dictionary = {}    # Vector2i -> true
var brazier_tile: Vector2i = Vector2i(-1, -1)

# Room-local mutable flags
var room_key_taken: bool = false
var room_lens: bool = false

# Real-time WorldView movement helpers
var sliding: bool = false
var slide_dir: Vector2i = Vector2i.ZERO
var _push_cooldown: float = 0.0
var _last_hero_cell: Vector2i = Vector2i(-1, -1)


static func _era_idx(name_or_int: Variant) -> int:
	if typeof(name_or_int) == TYPE_INT or typeof(name_or_int) == TYPE_FLOAT:
		return clampi(int(name_or_int), 0, 2)
	var s := str(name_or_int).to_lower()
	var idx := ERA_NAMES.find(s)
	return idx if idx >= 0 else ERA_PRESENT


static func _era_list(arr: Variant, default_list: Array = [0, 1, 2]) -> Array:
	if typeof(arr) != TYPE_ARRAY or arr.is_empty():
		return default_list.duplicate()
	var out: Array = []
	for x in arr:
		var ei := _era_idx(x)
		if ei not in out:
			out.append(ei)
	return out


static func _v2i(arr: Variant) -> Vector2i:
	if typeof(arr) == TYPE_ARRAY and arr.size() >= 2:
		return Vector2i(int(arr[0]), int(arr[1]))
	return Vector2i(-1, -1)


static func water_level_name(lv: int) -> String:
	return WATER_LEVEL_NAMES[clampi(lv, 0, 2)]


func is_archive_floor() -> bool:
	return floor_num >= 11 and floor_num <= 20


func has_water_mechanics() -> bool:
	if not has_puzzle:
		return false
	if is_archive_floor():
		return true
	return is_v2 and (not valves.is_empty() or not water_thresholds.is_empty() or not platforms.is_empty() or not floats.is_empty())


func describe_water_change(old_lv: int, new_lv: int) -> String:
	# The same level controls different things in each part of the Archive.
	match map_id:
		"spire_f11": return "Water lowered to LOW. The middle shelves are dry. Walk right to the lever."
		"spire_f15": return "LOW powers the Future lamp. Skate right along its beam and turn the mirror."
		"spire_f16": return "Water lowered to MID. The upper shelves on the left are dry." if new_lv == 1 else "LOW dries the right crossing. Leave the crate on the plate for the left drawer."
		"spire_f17": return "MID aligned the raft below. Shift to Past to walk across."
		"spire_f17_r2": return "LOW releases one lock. The Past seal releases the other. Skate across in Future."
		"spire_f18": return "MID aligned the raft on the right. Cross in Present for the receipt."
		"spire_f19": return "MID aligned the middle raft. Walk right in Present, then skate in Future."
		"spire_f20": return "MID dries the crossing and sets the stairs. The left drawer needs LOW." if new_lv == 1 else "LOW keeps the crossing dry. The Future lever and LOW open the left drawer."
	return "Water %s to %s." % ["raised" if new_lv > old_lv else "lowered", water_level_name(new_lv)]


func _switch_feedback(id: String, on: bool) -> String:
	if on:
		match id:
			"catalogue_release":
				var date := "Present" if floor_num == 11 else ("Past" if floor_num == 14 else "Future")
				return "Catalogue open. Return to the left drawer in %s." % date
			"shipping_receipt": return "Receipt signed. Your key is in the left drawer in Present."
			"exam_seal": return "Exam sealed. Retrace the crossings for the Future key on the left."
			"future_tide": return "Set LOW for the left drawer. Restore MID in Past for the stairs."
			"repair_approved": return "Repair approved. The Future stairs are ready."
	return "%s %s" % [id.replace("_", " ").capitalize(), "ON" if on else "OFF"]


func load_from_map(mid: String, map_data: Dictionary) -> void:
	map_id = mid
	toast_t = 0.0
	toast_text = ""
	floor_num = int(map_data.get("spire_floor", 0))
	era_locked = bool(map_data.get("era_locked", false))
	awards_floor_key = bool(map_data.get("awards_floor_key", false))
	floor_key_id = str(map_data.get("floor_key_id", mid))
	layout_revision = int(map_data.get("spire_layout_revision", 0))
	room_cfg = map_data.get("spire_room", {})
	has_puzzle = typeof(room_cfg) == TYPE_DICTIONARY and room_cfg.has("eras")
	cell_scale = int(map_data.get("spire_cell_scale", 2 if has_puzzle else 1))
	sliding = false
	slide_dir = Vector2i.ZERO
	_push_cooldown = 0.0
	_last_hero_cell = Vector2i(-1, -1)
	brazier_tile = Vector2i(-1, -1)
	if map_data.has("brazier_tile"):
		brazier_tile = _v2i(map_data["brazier_tile"])

	if floor_num > 0:
		GameState.spire.record_floor(floor_num)

	_init_from_room_cfg(map_data)
	var restored := _restore_saved_room_state()
	if not restored:
		if has_puzzle:
			GameState.spire.era = entry_era
			_auto_collect(entry_at, entry_era)
		elif era_locked and map_data.has("fixed_era"):
			GameState.spire.era = clampi(int(map_data["fixed_era"]), 0, 2)

	if mid == "spire_f11" and water_level == 1:
		show_toast("Press Confirm beside LOW to dry the middle shelves. Water stays set across eras.", 8.0)
	elif mid == "spire_f17" and water_level == 0:
		show_toast("Set MID in Present. The raft appears in Past.", 6.0)

func load_from_format_dict(d: Dictionary) -> void:
	## Direct loader for FORMAT.md v1 / FORMAT-v2.md solver JSON (used by automated conformance tests).
	map_id = str(d.get("id", "test_room"))
	floor_num = int(d.get("floor", 0))
	era_locked = bool(d.get("era_locked", false))
	awards_floor_key = false
	floor_key_id = map_id
	layout_revision = 0
	room_cfg = d
	has_puzzle = true
	cell_scale = 2
	brazier_tile = Vector2i(-1, -1)
	sliding = false
	slide_dir = Vector2i.ZERO
	_push_cooldown = 0.0
	_last_hero_cell = Vector2i(-1, -1)
	_init_from_room_cfg({})
	GameState.spire.era = entry_era
	_auto_collect(entry_at, entry_era)


func _init_from_room_cfg(map_data: Dictionary) -> void:
	grids = [[], [], []]
	blocks.clear()
	plates.clear()
	doors.clear()
	switches.clear()
	seeds.clear()
	mirrors.clear()
	emitters.clear()
	receivers.clear()
	chests.clear()
	water_thresholds.clear()
	valves.clear()
	platforms.clear()
	floats.clear()
	conveyors.clear()
	belt_map.clear()
	cables.clear()
	timers.clear()
	id_map.clear()
	forbidden_block.clear()
	is_v2 = false
	initial_water_level = 0
	water_level = 0
	visual_water_level = 0.0
	water_prev_level = 0
	water_anim_t = 0.0
	water_anim_dir = 0
	has_key_obj = false
	key_at = Vector2i(-1, -1)
	key_eras = [0, 1, 2]
	has_lens_obj = false
	lens_at = Vector2i(-1, -1)
	lens_eras = [0, 1, 2]
	has_stairs_obj = false
	stairs_at = Vector2i(-1, -1)
	stairs_eras = [0, 1, 2]
	stairs_open_when = true
	has_reset_obj = false
	reset_at = Vector2i(-1, -1)
	reset_eras = [0, 1, 2]
	room_key_taken = false
	room_lens = false

	if not has_puzzle:
		w = 0
		h = 0
		return

	is_v2 = int(room_cfg.get("version", 1)) >= 2
	era_locked = bool(room_cfg.get("era_locked", era_locked))
	initial_water_level = clampi(int(room_cfg.get("water_level", 0)), 0, 2)
	water_level = initial_water_level
	visual_water_level = float(water_level)
	water_prev_level = water_level
	water_anim_t = 0.0
	water_anim_dir = 0

	var eras_d: Dictionary = room_cfg.get("eras", {})
	for e in range(3):
		var rows_e: Array = eras_d.get(ERA_NAMES[e], [])
		var copied: Array = []
		for r in rows_e:
			copied.append(str(r))
		grids[e] = copied
	h = grids[0].size()
	w = str(grids[0][0]).length() if h > 0 else 0

	var ent: Dictionary = room_cfg.get("entry", {})
	entry_at = _v2i(ent.get("at", [1, 1]))
	entry_era = _era_idx(ent.get("era", "present"))
	entry_lens = bool(ent.get("lens", false))
	room_lens = entry_lens

	for b in room_cfg.get("blocks", []):
		var bid := str(b.get("id", ""))
		var born := _era_idx(b.get("born", "past"))
		var at := _v2i(b.get("at", [1, 1]))
		var pos_arr: Array = [Vector2i(-1, -1), Vector2i(-1, -1), Vector2i(-1, -1)]
		for e in range(born, 3):
			pos_arr[e] = at
		id_map[bid] = {"kind": "blocks", "idx": blocks.size()}
		blocks.append({"id": bid, "born": born, "init": at, "pos": pos_arr})

	for p in room_cfg.get("plates", []):
		var pid := str(p.get("id", ""))
		id_map[pid] = {"kind": "plates", "idx": plates.size()}
		plates.append({"id": pid, "at": _v2i(p.get("at")), "eras": _era_list(p.get("eras"))})

	for d in room_cfg.get("doors", []):
		var did := str(d.get("id", ""))
		var at := _v2i(d.get("at"))
		forbidden_block[at] = true
		id_map[did] = {"kind": "doors", "idx": doors.size()}
		doors.append({"id": did, "at": at, "eras": _era_list(d.get("eras")), "open_when": d.get("open_when", true)})

	for s in room_cfg.get("switches", []):
		var sid := str(s.get("id", ""))
		var init_v := bool(s.get("initial", false))
		id_map[sid] = {"kind": "switches", "idx": switches.size()}
		switches.append({
			"id": sid,
			"at": _v2i(s.get("at")),
			"eras": _era_list(s.get("eras")),
			"initial": init_v,
			"timeline": [init_v, init_v, init_v],
		})

	for sd in room_cfg.get("seeds", []):
		var sdid := str(sd.get("id", ""))
		var at := _v2i(sd.get("at"))
		forbidden_block[at] = true
		var br: Array = []
		for bc in sd.get("bridge", []):
			var bv := _v2i(bc)
			br.append(bv)
			forbidden_block[bv] = true
		id_map[sdid] = {"kind": "seeds", "idx": seeds.size()}
		seeds.append({"id": sdid, "at": at, "bridge": br, "planted": false})

	for m in room_cfg.get("mirrors", []):
		var mid_s := str(m.get("id", ""))
		var init_bs := str(m.get("initial", "/")) == "\\"
		id_map[mid_s] = {"kind": "mirrors", "idx": mirrors.size()}
		mirrors.append({
			"id": mid_s,
			"at": _v2i(m.get("at")),
			"eras": _era_list(m.get("eras")),
			"initial": init_bs,
			"timeline": [init_bs, init_bs, init_bs],
		})

	for em in room_cfg.get("emitters", []):
		var emid := str(em.get("id", ""))
		id_map[emid] = {"kind": "emitters", "idx": emitters.size()}
		emitters.append({
			"id": emid,
			"at": _v2i(em.get("at")),
			"dir": str(em.get("direction", "right")),
			"eras": _era_list(em.get("eras")),
			"enabled_when": em.get("enabled_when", true),
		})

	for r in room_cfg.get("receivers", []):
		var rid := str(r.get("id", ""))
		id_map[rid] = {"kind": "receivers", "idx": receivers.size()}
		receivers.append({"id": rid, "at": _v2i(r.get("at")), "eras": _era_list(r.get("eras"))})

	# FORMAT-v2 Wing II & III objects
	if is_v2:
		for wr in room_cfg.get("water", []):
			water_thresholds[_v2i(wr.get("at"))] = clampi(int(wr.get("level", 0)), 0, 2)
		for vl in room_cfg.get("valves", []):
			var vid := str(vl.get("id", ""))
			id_map[vid] = {"kind": "valves", "idx": valves.size()}
			valves.append({
				"id": vid,
				"at": _v2i(vl.get("at")),
				"level": clampi(int(vl.get("level", 0)), 0, 2),
				"eras": _era_list(vl.get("eras")),
			})
		for pl in room_cfg.get("platforms", []):
			var plid := str(pl.get("id", ""))
			var pos_raw: Array = pl.get("positions", [])
			var pos_list: Array = [
				_v2i(pos_raw[0]) if pos_raw.size() > 0 else Vector2i(-1, -1),
				_v2i(pos_raw[1]) if pos_raw.size() > 1 else Vector2i(-1, -1),
				_v2i(pos_raw[2]) if pos_raw.size() > 2 else Vector2i(-1, -1),
			]
			id_map[plid] = {"kind": "platforms", "idx": platforms.size()}
			platforms.append({
				"id": plid,
				"positions": pos_list,
				"eras": _era_list(pl.get("eras"), [0, 1]),
			})
		for fl in room_cfg.get("floats", []):
			var flid := str(fl.get("id", ""))
			id_map[flid] = {"kind": "floats", "idx": floats.size()}
			floats.append({
				"id": flid,
				"at": _v2i(fl.get("at")),
				"kind": str(fl.get("kind", "book")),
			})
		for cv in room_cfg.get("conveyors", []):
			var cvid := str(cv.get("id", ""))
			var cv_at := _v2i(cv.get("at"))
			var cv_dir := str(cv.get("direction", "right"))
			var cv_eras := _era_list(cv.get("eras"))
			id_map[cvid] = {"kind": "conveyors", "idx": conveyors.size()}
			conveyors.append({"id": cvid, "at": cv_at, "dir": cv_dir, "eras": cv_eras})
			for ce in cv_eras:
				belt_map["%d:%d,%d" % [ce, cv_at.x, cv_at.y]] = cv_dir
		for cb in room_cfg.get("cables", []):
			var cbid := str(cb.get("id", ""))
			id_map[cbid] = {"kind": "cables", "idx": cables.size()}
			cables.append({
				"id": cbid,
				"at": _v2i(cb.get("at")),
				"enabled_when": cb.get("enabled_when", true),
			})
		# Only standalone FORMAT-v2 fixtures can load legacy countdowns.
		for tm in room_cfg.get("timers", []) if map_data.is_empty() else []:
			var tmid := str(tm.get("id", ""))
			id_map[tmid] = {"kind": "timers", "idx": timers.size()}
			timers.append({
				"id": tmid,
				"at": _v2i(tm.get("at")),
				"actions": clampi(int(tm.get("actions", 1)), 1, 32),
				"eras": _era_list(tm.get("eras")),
				"remaining": 0,
			})

	var chest_rewards: Dictionary = map_data.get("spire_chest_rewards", {})
	for c in room_cfg.get("chests", []):
		var cid := str(c.get("id", ""))
		chests.append({
			"id": cid,
			"at": _v2i(c.get("at")),
			"eras": _era_list(c.get("eras")),
			"open_when": c.get("open_when", true),
			"reward": chest_rewards.get(cid, {"kind": "shards", "amount": 25}),
		})

	if room_cfg.has("key") and typeof(room_cfg["key"]) == TYPE_DICTIONARY:
		has_key_obj = true
		key_at = _v2i(room_cfg["key"].get("at"))
		key_eras = _era_list(room_cfg["key"].get("eras"))

	if room_cfg.has("lens") and typeof(room_cfg["lens"]) == TYPE_DICTIONARY:
		has_lens_obj = true
		lens_at = _v2i(room_cfg["lens"].get("at"))
		lens_eras = _era_list(room_cfg["lens"].get("eras"))

	if room_cfg.has("stairs") and typeof(room_cfg["stairs"]) == TYPE_DICTIONARY:
		has_stairs_obj = true
		stairs_at = _v2i(room_cfg["stairs"].get("at"))
		stairs_eras = _era_list(room_cfg["stairs"].get("eras"))
		stairs_open_when = room_cfg["stairs"].get("open_when", true)

	if room_cfg.has("reset") and typeof(room_cfg["reset"]) == TYPE_DICTIONARY:
		has_reset_obj = true
		reset_at = _v2i(room_cfg["reset"].get("at"))
		reset_eras = _era_list(room_cfg["reset"].get("eras"))


func _restore_saved_room_state() -> bool:
	if map_id.is_empty() or not has_puzzle:
		return false
	if not GameState.spire.rooms.has(map_id):
		return false
	var saved: Dictionary = GameState.spire.get_room_state(map_id)
	if saved.is_empty():
		return false
	if layout_revision >= 4:
		GameState.spire.era = clampi(int(saved.get("era",entry_era)), 0, 2)
	var sb: Variant = saved.get("blocks", {})
	if typeof(sb) == TYPE_DICTIONARY:
		for b in blocks:
			if sb.has(b["id"]):
				var arr: Array = sb[b["id"]]
				if arr.size() == 3:
					for e in range(3):
						b["pos"][e] = Vector2i(int(arr[e][0]), int(arr[e][1]))
	var ssw: Variant = saved.get("switches", {})
	if typeof(ssw) == TYPE_DICTIONARY:
		for s in switches:
			if ssw.has(s["id"]):
				var arr: Variant = ssw[s["id"]]
				if typeof(arr) == TYPE_ARRAY and arr.size() == 3:
					s["timeline"] = [bool(arr[0]), bool(arr[1]), bool(arr[2])]
	var ssd: Variant = saved.get("seeds", {})
	if typeof(ssd) == TYPE_DICTIONARY:
		for sd in seeds:
			if ssd.has(sd["id"]):
				sd["planted"] = bool(ssd[sd["id"]])
	var smi: Variant = saved.get("mirrors", {})
	if typeof(smi) == TYPE_DICTIONARY:
		for m in mirrors:
			if smi.has(m["id"]):
				var arr: Variant = smi[m["id"]]
				if typeof(arr) == TYPE_ARRAY and arr.size() == 3:
					m["timeline"] = [bool(arr[0]), bool(arr[1]), bool(arr[2])]
	if saved.has("water_level"):
		water_level = clampi(int(saved["water_level"]), 0, 2)
		visual_water_level = float(water_level)
		water_prev_level = water_level
		water_anim_t = 0.0
		water_anim_dir = 0
	var stm: Variant = saved.get("timers", {})
	if typeof(stm) == TYPE_DICTIONARY:
		for tm in timers:
			if stm.has(tm["id"]):
				tm["remaining"] = maxi(0, int(stm[tm["id"]]))
	room_key_taken = bool(saved.get("room_key_taken", false))
	room_lens = bool(saved.get("room_lens", entry_lens)) or GameState.flags.has("ERA_LENS")
	return true


func persist_room_state() -> void:
	if map_id.is_empty() or not has_puzzle:
		return
	var sb := {}
	for b in blocks:
		sb[b["id"]] = [
			[b["pos"][0].x, b["pos"][0].y],
			[b["pos"][1].x, b["pos"][1].y],
			[b["pos"][2].x, b["pos"][2].y],
		]
	var ssw := {}
	for s in switches:
		ssw[s["id"]] = [bool(s["timeline"][0]), bool(s["timeline"][1]), bool(s["timeline"][2])]
	var ssd := {}
	for sd in seeds:
		ssd[sd["id"]] = bool(sd["planted"])
	var smi := {}
	for m in mirrors:
		smi[m["id"]] = [bool(m["timeline"][0]), bool(m["timeline"][1]), bool(m["timeline"][2])]
	var stm := {}
	for tm in timers:
		stm[tm["id"]] = int(tm["remaining"])
	var progress := {
		"blocks": sb,
		"switches": ssw,
		"seeds": ssd,
		"mirrors": smi,
		"water_level": water_level,
		"timers": stm,
		"room_key_taken": room_key_taken,
		"room_lens": room_lens,
	}
	if layout_revision > 0:
		progress["layout_revision"] = layout_revision
		progress["era"] = current_era()
	GameState.spire.set_room_state(map_id, progress)


func reset_room(world = null) -> void:
	## Restores exact FORMAT v1/v2 entry state (blocks, switches, seeds, mirrors, water_level, timers, era, room key/lens).
	## Never resets persistent Spire Keys, Shards, opened persistent chests, or defeated boss flags!
	if not map_id.is_empty():
		GameState.spire.clear_room_state(map_id)
	var preserved_map_data: Dictionary = world.map_data if world != null else {}
	_init_from_room_cfg(preserved_map_data)
	GameState.spire.era = entry_era
	room_lens = entry_lens or (GameState.flags.has("ERA_LENS") and entry_lens)
	_auto_collect(entry_at, entry_era)
	sliding = false
	slide_dir = Vector2i.ZERO
	_last_hero_cell = entry_at
	if world != null:
		var ep := cell_center_px(entry_at)
		GameState.px = ep.x
		GameState.py = ep.y
		GameState.reset_trail()
		world.gear_floor.regroup()
		world.queue_redraw()
	persist_room_state()


func tick(delta: float) -> void:
	if shimmer_t > 0.0:
		shimmer_t = maxf(0.0, shimmer_t - delta)
	if toast_t > 0.0:
		toast_t = maxf(0.0, toast_t - delta)
	if _push_cooldown > 0.0:
		_push_cooldown = maxf(0.0, _push_cooldown - delta)
	if water_anim_t > 0.0:
		water_anim_t = maxf(0.0, water_anim_t - delta)
		if water_anim_t <= 0.0:
			water_anim_dir = 0
	var target_w := float(water_level)
	if not is_equal_approx(visual_water_level, target_w):
		visual_water_level = move_toward(visual_water_level, target_w, delta * 2.2)


func show_toast(msg: String, duration: float = 1.9) -> void:
	toast_text = msg
	toast_t = duration


func current_era() -> int:
	return GameState.spire.era


func has_lens_ability() -> bool:
	return room_lens or GameState.flags.has("ERA_LENS")


func tile_to_cell(tx: int, ty: int) -> Vector2i:
	if cell_scale <= 1:
		return Vector2i(tx, ty)
	return Vector2i(int(floor(float(tx) / float(cell_scale))), int(floor(float(ty) / float(cell_scale))))


func hero_cell(world) -> Vector2i:
	return tile_to_cell(world.feet_tile_x(), world.feet_tile_y())


func cell_center_px(cell: Vector2i) -> Vector2:
	if cell_scale == 2:
		return Vector2(float(cell.x) * 16.0, float(cell.y) * 16.0 - 5.0)
	return Vector2(float(cell.x) * 8.0, float(cell.y) * 8.0 - 4.0)


func block_at_cell(cell: Vector2i, era: int = -1) -> int:
	var e := current_era() if era < 0 else era
	for i in range(blocks.size()):
		if blocks[i]["pos"][e] == cell:
			return i
	return -1


func seed_at_cell(cell: Vector2i) -> int:
	for i in range(seeds.size()):
		if seeds[i]["at"] == cell:
			return i
	return -1


func is_seed_bridge_active(cell: Vector2i, era: int = -1) -> bool:
	var e := current_era() if era < 0 else era
	if e != ERA_PRESENT:
		return false
	for sd in seeds:
		if bool(sd["planted"]) and cell in sd["bridge"]:
			return true
	return false


func is_water_dry(cell: Vector2i) -> bool:
	return is_v2 and int(water_thresholds.get(cell, 0)) > water_level


func has_platform_at(cell: Vector2i, era: int = -1) -> bool:
	if not is_v2:
		return false
	var e := current_era() if era < 0 else era
	for pl in platforms:
		if (e in pl["eras"]) and pl["positions"][water_level] == cell:
			return true
	return false


func has_float_at(cell: Vector2i, era: int = -1) -> bool:
	if not is_v2:
		return false
	var e := current_era() if era < 0 else era
	if e != ERA_PAST:
		return false
	for fl in floats:
		if fl["at"] == cell:
			return true
	return false


func raw_grid_char(cell: Vector2i, era: int = -1) -> String:
	var e := current_era() if era < 0 else era
	if not has_puzzle or cell.x < 0 or cell.y < 0 or cell.x >= w or cell.y >= h:
		return "#"
	return str(grids[e][cell.y]).substr(cell.x, 1)


func terrain_at(cell: Vector2i, era: int = -1) -> String:
	var e := current_era() if era < 0 else era
	if not has_puzzle or cell.x < 0 or cell.y < 0 or cell.x >= w or cell.y >= h:
		return "#"
	if e == ERA_PRESENT:
		for sd in seeds:
			if bool(sd["planted"]):
				if sd["at"] == cell:
					return "#"
				if cell in sd["bridge"]:
					return "."
	var tile := str(grids[e][cell.y]).substr(cell.x, 1)
	if tile == "~" and is_v2:
		if int(water_thresholds.get(cell, 0)) > water_level:
			return "."
		if e == ERA_PAST and has_float_at(cell, e):
			return "."
		if has_platform_at(cell, e):
			return "."
	return tile


func is_stable_for_block(cell: Vector2i, born: int) -> bool:
	if forbidden_block.has(cell):
		return false
	if cell.x <= 0 or cell.y <= 0 or cell.x >= w - 1 or cell.y >= h - 1:
		return false
	for e in range(born, 3):
		var ch := raw_grid_char(cell, e)
		if ch not in [".", "=", "I"]:
			return false
	return true


func compute_light(era: int = -1, hero_c: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	var e := current_era() if era < 0 else era
	var lit := {}
	if emitters.is_empty():
		return lit
	var occ := {}
	for i in range(blocks.size()):
		if blocks[i]["pos"][e] != Vector2i(-1, -1):
			occ[blocks[i]["pos"][e]] = i
	var mir_map := {}
	for i in range(mirrors.size()):
		if e in mirrors[i]["eras"]:
			mir_map[mirrors[i]["at"]] = i
	var rec_map := {}
	for i in range(receivers.size()):
		if e in receivers[i]["eras"]:
			var rp: Vector2i = receivers[i]["at"]
			if not rec_map.has(rp):
				rec_map[rp] = []
			rec_map[rp].append(i)
	for em in emitters:
		if e not in em["eras"]:
			continue
		if not eval_cond(em["enabled_when"], hero_c, e, {}):
			continue
		var cur: Vector2i = em["at"]
		var d: Vector2i = DIRS.get(str(em["dir"]), Vector2i(1, 0))
		var seen := {}
		while true:
			cur += d
			if cur.x < 0 or cur.y < 0 or cur.x >= w or cur.y >= h:
				break
			var tok := "%d,%d,%d,%d" % [cur.x, cur.y, d.x, d.y]
			if seen.has(tok) or terrain_at(cur, e) == "#" or occ.has(cur):
				break
			seen[tok] = true
			if rec_map.has(cur):
				for ri in rec_map[cur]:
					lit[ri] = true
			if mir_map.has(cur):
				var mi: int = mir_map[cur]
				if bool(mirrors[mi]["timeline"][e]):
					d = Vector2i(d.y, d.x)
				else:
					d = Vector2i(-d.y, -d.x)
	return lit


func eval_cond(cond: Variant, hero_c: Vector2i, era: int = -1, lit: Dictionary = {}) -> bool:
	var e := current_era() if era < 0 else era
	if typeof(cond) == TYPE_BOOL:
		return bool(cond)
	if typeof(cond) != TYPE_DICTIONARY or cond.is_empty():
		return true
	var op: String = str(cond.keys()[0])
	var val: Variant = cond[op]
	match op:
		"all":
			for child in val:
				if not eval_cond(child, hero_c, e, lit):
					return false
			return true
		"any":
			for child in val:
				if eval_cond(child, hero_c, e, lit):
					return true
			return false
		"not":
			return not eval_cond(val, hero_c, e, lit)
		"key":
			return room_key_taken
		"water_level":
			return water_level == int(val)
		"timer":
			if not id_map.has(val):
				return false
			return int(timers[id_map[val]["idx"]]["remaining"]) > 0
		"powered":
			if not id_map.has(val):
				return false
			var cb: Dictionary = cables[id_map[val]["idx"]]
			return e == ERA_FUTURE and eval_cond(cb["enabled_when"], hero_c, e, {})
		"plate":
			if not id_map.has(val):
				return false
			var p: Dictionary = plates[id_map[val]["idx"]]
			return (e in p["eras"]) and (hero_c == p["at"] or block_at_cell(p["at"], e) >= 0)
		"switch":
			if not id_map.has(val):
				return false
			var s: Dictionary = switches[id_map[val]["idx"]]
			return bool(s["timeline"][e])
		"seed":
			if not id_map.has(val):
				return false
			var sd: Dictionary = seeds[id_map[val]["idx"]]
			return bool(sd["planted"])
		"receiver":
			if not id_map.has(val):
				return false
			return lit.has(id_map[val]["idx"])
	return false


func is_plate_pressed(plate: Dictionary, hero_c: Vector2i, era: int = -1) -> bool:
	var e := current_era() if era < 0 else era
	return (e in plate["eras"]) and (hero_c == plate["at"] or block_at_cell(plate["at"], e) >= 0)


func floor_open_cell(cell: Vector2i, hero_c: Vector2i, era: int = -1, lit_in: Variant = null) -> bool:
	var e := current_era() if era < 0 else era
	var t := terrain_at(cell, e)
	if t not in [".", "=", "I"]:
		return false
	var lit: Dictionary = compute_light(e, hero_c) if lit_in == null else lit_in
	for d in doors:
		if (e in d["eras"]) and d["at"] == cell:
			if not eval_cond(d["open_when"], hero_c, e, lit):
				return false
	return true


func is_state_valid(hero_c: Vector2i, era: int = -1) -> bool:
	var e := current_era() if era < 0 else era
	for te in range(3):
		var seen := {}
		for b in blocks:
			var bp: Vector2i = b["pos"][te]
			if bp != Vector2i(-1, -1):
				if seen.has(bp):
					return false
				seen[bp] = true
	if block_at_cell(hero_c, e) >= 0:
		return false
	var lit := compute_light(e, hero_c)
	if not floor_open_cell(hero_c, hero_c, e, lit):
		return false
	for b in blocks:
		var bp: Vector2i = b["pos"][e]
		if bp != Vector2i(-1, -1) and not floor_open_cell(bp, hero_c, e, lit):
			return false
	return true


func is_tile_solid_for_era(raw_ch: String, tile: Vector2i, hero_tile: Vector2i, era: int = -1, include_blocks: bool = true) -> bool:
	var e := current_era() if era < 0 else era
	if not has_puzzle:
		return raw_ch in ["O", "#", "P", "K", "~", "W", "o"]
	var cell := tile_to_cell(tile.x, tile.y)
	var hc := tile_to_cell(hero_tile.x, hero_tile.y)
	if include_blocks and block_at_cell(cell, e) >= 0:
		return true
	return not floor_open_cell(cell, hc, e)


func is_ice_tile(raw_ch: String, tile: Vector2i, era: int = -1) -> bool:
	var e := current_era() if era < 0 else era
	if not has_puzzle:
		return false
	var cell := tile_to_cell(tile.x, tile.y)
	return terrain_at(cell, e) == "I" and block_at_cell(cell, e) < 0


func _auto_collect(cell: Vector2i, era: int) -> Dictionary:
	var got_lens := false
	var got_key := false
	if has_key_obj and not room_key_taken and cell == key_at and (era in key_eras):
		room_key_taken = true
		got_key = true
		if awards_floor_key and not GameState.spire.has_key(floor_key_id):
			GameState.spire.grant_key(floor_key_id)
	if has_lens_obj and not room_lens and cell == lens_at and (era in lens_eras):
		room_lens = true
		got_lens = true
		if not GameState.flags.has("ERA_LENS"):
			GameState.flags["ERA_LENS"] = true
	return {"lens": got_lens, "key": got_key}


func is_goal_cell(hero_c: Vector2i, era: int = -1) -> bool:
	if not has_puzzle or not has_stairs_obj:
		return false
	var e := current_era() if era < 0 else era
	if not room_key_taken or hero_c != stairs_at or (e not in stairs_eras):
		return false
	return eval_cond(stairs_open_when, hero_c, e, compute_light(e, hero_c))


func is_stairs_ready(world) -> Dictionary:
	if not has_puzzle or not has_stairs_obj:
		return {"ready": true, "reason": ""}
	var e := current_era()
	var hc := hero_cell(world)
	if not room_key_taken:
		return {"ready": false, "reason": "spire_key_needed"}
	if e not in stairs_eras:
		var need_names: Array = []
		for se in stairs_eras:
			need_names.append(GameState.spire.era_name(se))
		show_toast("Stairs only align in: %s!" % "/".join(need_names))
		return {"ready": false, "reason": "wrong_era"}
	if not eval_cond(stairs_open_when, hc, e, compute_light(e, hc)):
		show_toast("The exit stairs are still sealed!")
		return {"ready": false, "reason": "sealed"}
	return {"ready": true, "reason": ""}


func can_shift_to(world, target_era: int) -> bool:
	if not has_puzzle:
		return true
	var hc := hero_cell(world)
	return is_state_valid(hc, target_era)


func try_era_shift(world, target_era: int = -1, step_dir: int = 1) -> bool:
	world.gear_floor.regroup()
	world._update_camera()
	if not has_lens_ability():
		show_toast("You haven't found the Era Lens yet.")
		AudioManager.play_sfx("cancel")
		return false
	if era_locked:
		show_toast("Era-locked room! The Era Lens flickers.")
		AudioManager.play_sfx("cancel")
		return false
	var cur := current_era()
	var next_e := ((cur + step_dir + 3) % 3) if target_era < 0 else clampi(target_era, 0, 2)
	if next_e == cur:
		return false
	if not can_shift_to(world, next_e):
		show_toast("Blocked in the %s!" % GameState.spire.era_name(next_e))
		AudioManager.play_sfx("cancel")
		return false
	var snap := _snapshot_state()
	GameState.spire.era = next_e
	sliding = false
	slide_dir = Vector2i.ZERO
	shimmer_t = 0.40
	var hc := hero_cell(world)
	var picked := _auto_collect(hc, next_e)
	if not _tick_timers_and_validate(hc, -1):
		_restore_snapshot(snap)
		show_toast("The gate would close on you!")
		AudioManager.play_sfx("cancel")
		return false
	if has_puzzle and not is_state_valid(hc, next_e):
		_restore_snapshot(snap)
		return false
	persist_room_state()
	show_toast("Shifted to %s" % GameState.spire.era_name(next_e), 1.3)
	AudioManager.play_sfx("heal")
	world.queue_redraw()
	if bool(picked["lens"]) or bool(picked["key"]):
		AudioManager.play_sfx("chest")
	return true


func try_push_block(world, block_tile: Vector2i, dir: Vector2i) -> bool:
	if _push_cooldown > 0.0 or not has_puzzle:
		return false
	var e := current_era()
	var bc := tile_to_cell(block_tile.x, block_tile.y)
	var idx := block_at_cell(bc, e)
	if idx < 0:
		return false
	var target := bc + dir
	if not is_stable_for_block(target, int(blocks[idx]["born"])):
		show_toast("Can't push there — unstable ground across eras!")
		return false
	if block_at_cell(target, e) >= 0:
		return false
	var snap := _snapshot_state()
	for te in range(e, 3):
		blocks[idx]["pos"][te] = target
	if not is_state_valid(bc, e):
		_restore_snapshot(snap)
		show_toast("Blocked in a later era!")
		return false
	# Apply conveyor pass for pushed block if on a v2 belt!
	if is_v2 and not belt_map.is_empty():
		var bk := "%d:%d,%d" % [e, target.x, target.y]
		if belt_map.has(bk):
			var bdir: Vector2i = DIRS[belt_map[bk]]
			var bdest := target + bdir
			if is_stable_for_block(bdest, int(blocks[idx]["born"])):
				var bsnap := _snapshot_state()
				for te in range(e, 3):
					blocks[idx]["pos"][te] = bdest
				if not is_state_valid(bc, e):
					_restore_snapshot(bsnap)
	_push_cooldown = 0.16
	persist_room_state()
	AudioManager.play_sfx("move")
	world.queue_redraw()
	return true


func check_pickups(world) -> String:
	if not has_puzzle:
		return ""
	var hc := hero_cell(world)
	var e := current_era()
	var had_global_lens := GameState.flags.has("ERA_LENS")
	var had_floor_key := awards_floor_key and GameState.spire.has_key(floor_key_id)
	var picked := _auto_collect(hc, e)
	if bool(picked["lens"]):
		persist_room_state()
		AudioManager.play_sfx("chest")
		if not had_global_lens:
			return "spire_era_lens_found"
	if bool(picked["key"]):
		persist_room_state()
		AudioManager.play_sfx("chest")
		if awards_floor_key and not had_floor_key:
			return "spire_key_got"
		elif awards_floor_key:
			show_toast("Room key collected!", 1.4)
		else:
			show_toast("Room exit token collected!", 1.4)
	return ""


func _is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) <= 1


func try_interact(world, target_tile: Vector2i, allow_reset: bool = true) -> Dictionary:
	var e := current_era()
	# 1. Rest brazier (ONLY on F5/F10/F15/F20 sanctuary maps!)
	if brazier_tile != Vector2i(-1, -1):
		var hero_t := Vector2i(world.feet_tile_x(), world.feet_tile_y())
		if brazier_tile.distance_to(Vector2(target_tile)) <= 1.6 or brazier_tile.distance_to(Vector2(hero_t)) <= 1.8:
			GameState.heal_all()
			GameState.save_game()
			AudioManager.play_sfx("heal")
			return {"handled": true, "scene": "spire_brazier_rest", "action": ""}

	if not has_puzzle:
		return {"handled": false, "scene": "", "action": ""}

	var hc := hero_cell(world)
	var fc := tile_to_cell(target_tile.x, target_tile.y)
	var lit := compute_light(e, hc)

	# 2. Optional FORMAT v1/v2 puzzle chests (persistent reward once across resets!)
	for c in chests:
		if _is_adjacent(hc, c["at"]):
			var cid := str(c["id"])
			var flag_key := "SPIRE_CHEST_" + cid
			if GameState.flags.has(flag_key):
				show_toast("Already claimed this bonus chest.")
				return {"handled": true, "scene": "", "action": ""}
			if e not in c["eras"]:
				show_toast("This chest is sealed in the %s." % GameState.spire.era_name(e))
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			if not eval_cond(c["open_when"], hc, e, lit):
				show_toast("Bonus chest locked — solve all mechanisms!")
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			GameState.flags[flag_key] = true
			var rw: Dictionary = c.get("reward", {"kind": "shards", "amount": 25})
			var rmsg := _grant_chest_reward(rw)
			AudioManager.play_sfx("chest")
			show_toast(rmsg, 2.6)
			world.queue_redraw()
			return {"handled": true, "scene": "spire_f07_bonus_opened" if cid == "f07_bonus" else "", "action": ""}

	# 3. Wing II Valves (FORMAT-v2: set global water_level 0/1/2)
	for vl in valves:
		if _is_adjacent(hc, vl["at"]):
			if e not in vl["eras"]:
				show_toast("Valve jammed in %s — shift to another era!" % GameState.spire.era_name(e))
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			var target_lv: int = vl["level"]
			if water_level == target_lv:
				if map_id != "spire_f14":
					show_toast("Water is already %s." % water_level_name(target_lv))
				return {"handled": true, "scene": "", "action": ""}
			var old_lv := water_level
			var snap := _snapshot_state()
			water_level = target_lv
			if not _tick_timers_and_validate(hc, -1):
				_restore_snapshot(snap)
				show_toast("Can't turn valve — %s water would flood your tile!" % water_level_name(target_lv))
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			water_prev_level = old_lv
			water_anim_dir = signi(water_level - old_lv)
			water_anim_t = WATER_ANIM_DURATION
			persist_room_state()
			AudioManager.play_sfx("door")
			if map_id != "spire_f14":
				show_toast(describe_water_change(old_lv, water_level), 3.4)
			world.queue_redraw()
			return {"handled": true, "scene": "", "action": ""}

	# 5. Switches (same cell or Manhattan distance 1 in listed eras, forward timeline write!)
	for s in switches:
		if _is_adjacent(hc, s["at"]):
			var hint: Dictionary = world.map_data.get("spire_switch_hint", {})
			var marked := str(hint.get("id", "")) == str(s["id"])
			if e not in s["eras"]:
				show_toast("Shift to Past to flip the approval lever." if marked else "Switch inactive in %s — try another era!" % GameState.spire.era_name(e))
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			var snap := _snapshot_state()
			var new_val := not bool(s["timeline"][e])
			for te in range(e, 3):
				s["timeline"][te] = new_val
			if not _tick_timers_and_validate(hc, -1):
				_restore_snapshot(snap)
				show_toast("Can't flip — a door would shut on someone!")
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			persist_room_state()
			AudioManager.play_sfx("door")
			show_toast(str(hint["on" if new_val else "off"]) if marked else _switch_feedback(s.id, new_val), 3.5)
			world.queue_redraw()
			return {"handled": true, "scene": "", "action": ""}

	# 6. Seeds (plant in Past only -> solid tree + root bridge in Present -> passable stump in Future)
	for sd in seeds:
		if _is_adjacent(hc, sd["at"]):
			if bool(sd["planted"]):
				var state_str := "Tiny seedling (Past)." if e == ERA_PAST else ("Grown tree & root bridge (Present)." if e == ERA_PRESENT else "Passable old stump (Future).")
				show_toast(state_str)
				return {"handled": true, "scene": "", "action": ""}
			if e != ERA_PAST:
				show_toast("Too late to plant — shift to the Past!")
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			var snap := _snapshot_state()
			sd["planted"] = true
			if not _tick_timers_and_validate(hc, -1):
				_restore_snapshot(snap)
				show_toast("Can't plant here right now.")
				AudioManager.play_sfx("cancel")
				return {"handled": true, "scene": "", "action": ""}
			persist_room_state()
			AudioManager.play_sfx("heal")
			show_toast("Planted seed in the Past! Check Present & Future.")
			world.queue_redraw()
			return {"handled": true, "scene": "", "action": ""}

	# 7. Mirrors (optional FORMAT v1/v2 optics)
	for m in mirrors:
		if _is_adjacent(hc, m["at"]) and (e in m["eras"]):
			var snap := _snapshot_state()
			var new_val := not bool(m["timeline"][e])
			for te in range(e, 3):
				m["timeline"][te] = new_val
			if not _tick_timers_and_validate(hc, -1):
				_restore_snapshot(snap)
				return {"handled": true, "scene": "", "action": ""}
			persist_room_state()
			if map_id == "spire_f15":
				show_toast("Receiver lit. The island drawer is open." if compute_light(e,hc).has(0) else "Aim the lamp down toward the receiver.", 3.5)
			AudioManager.play_sfx("door")
			world.queue_redraw()
			return {"handled": true, "scene": "", "action": ""}

	# 8. Push block via Confirm button when facing it
	if block_at_cell(fc, e) >= 0:
		var dir := Vector2i(0, 1)
		match GameState.face:
			0: dir = Vector2i(0, 1)
			1: dir = Vector2i(0, -1)
			2: dir = Vector2i(-1, 0)
			3: dir = Vector2i(1, 0)
		if try_push_block(world, target_tile, dir):
			return {"handled": true, "scene": "", "action": ""}

	# 9. Reset lever (restores exact entry state without removing persistent loot!)
	if allow_reset and has_reset_obj and (e in reset_eras) and _is_adjacent(hc, reset_at):
		reset_room(world)
		AudioManager.play_sfx("door")
		return {"handled": true, "scene": "spire_reset_done", "action": ""}

	return {"handled": false, "scene": "", "action": ""}


func _grant_chest_reward(rw: Dictionary) -> String:
	var kind := str(rw.get("kind", "shards"))
	if kind == "shards":
		var amt := int(rw.get("amount", 25))
		GameState.spire.add_shards(amt)
		return "Bonus! +%d Spire Shards!" % amt
	elif kind == "gear":
		var gid := int(rw.get("gear_id", 27))
		GameState.give_gear(gid)
		var gname := str(DataStore.get_gear(gid).get("name", "Spire Gear"))
		var extra_shards := int(rw.get("shards", 0))
		if extra_shards > 0:
			GameState.spire.add_shards(extra_shards)
			return "Found %s + %d Spire Shards!" % [gname, extra_shards]
		return "Found %s!" % gname
	elif kind == "item":
		var iid := int(rw.get("item_id", 1))
		var qty := int(rw.get("qty", 2))
		GameState.give_item(iid, qty)
		return "Found %dx %s!" % [qty, str(DataStore.get_item(iid).get("name", "Item"))]
	return "Opened chest!"


# ------------------------------------------------------------------------------
# Exact FORMAT v1 + FORMAT v2 deterministic action runner (for solver conformance!)
# ------------------------------------------------------------------------------
func _snapshot_state() -> Dictionary:
	var blk: Array = []
	for b in blocks:
		blk.append(b["pos"].duplicate())
	var sw: Array = []
	for s in switches:
		sw.append(s["timeline"].duplicate())
	var sd: Array = []
	for x in seeds:
		sd.append(bool(x["planted"]))
	var mr: Array = []
	for m in mirrors:
		mr.append(m["timeline"].duplicate())
	var tm: Array = []
	for t in timers:
		tm.append(int(t["remaining"]))
	return {
		"era": current_era(),
		"water_level": water_level,
		"key": room_key_taken,
		"lens": room_lens,
		"blocks": blk,
		"switches": sw,
		"seeds": sd,
		"mirrors": mr,
		"timers": tm,
	}


func _restore_snapshot(snap: Dictionary) -> void:
	GameState.spire.era = int(snap["era"])
	water_level = int(snap["water_level"])
	room_key_taken = bool(snap["key"])
	room_lens = bool(snap["lens"])
	for i in range(blocks.size()):
		blocks[i]["pos"] = snap["blocks"][i].duplicate()
	for i in range(switches.size()):
		switches[i]["timeline"] = snap["switches"][i].duplicate()
	for i in range(seeds.size()):
		seeds[i]["planted"] = bool(snap["seeds"][i])
	for i in range(mirrors.size()):
		mirrors[i]["timeline"] = snap["mirrors"][i].duplicate()
	for i in range(timers.size()):
		timers[i]["remaining"] = int(snap["timers"][i])


func _tick_timers_and_validate(hero_c: Vector2i, activated_timer_idx: int) -> bool:
	if not timers.is_empty():
		for i in range(timers.size()):
			timers[i]["remaining"] = maxi(0, int(timers[i]["remaining"]) - 1)
		if activated_timer_idx >= 0:
			timers[activated_timer_idx]["remaining"] = int(timers[activated_timer_idx]["actions"])
	return is_state_valid(hero_c, current_era())


func _step_cell(hero_c: Vector2i, direction: String, allow_push: bool) -> Dictionary:
	var e := current_era()
	var d: Vector2i = DIRS[direction]
	var nxt := hero_c + d
	if nxt.x < 0 or nxt.y < 0 or nxt.x >= w or nxt.y >= h:
		return {"ok": false}
	if not floor_open_cell(nxt, hero_c, e):
		return {"ok": false}
	var bidx := block_at_cell(nxt, e)
	var snap := _snapshot_state()
	if bidx >= 0:
		if not allow_push:
			return {"ok": false}
		var target := nxt + d
		if not is_stable_for_block(target, int(blocks[bidx]["born"])) or block_at_cell(target, e) >= 0:
			return {"ok": false}
		for te in range(e, 3):
			blocks[bidx]["pos"][te] = target
	_auto_collect(nxt, e)
	if not is_state_valid(nxt, e):
		_restore_snapshot(snap)
		return {"ok": false}
	return {"ok": true, "hero": nxt}


func _convey_pass(hero_c: Vector2i) -> Vector2i:
	var e := current_era()
	# 1. Advance extant blocks in JSON order once using belt under each block at its turn.
	for i in range(blocks.size()):
		var bp: Vector2i = blocks[i]["pos"][e]
		if bp == Vector2i(-1, -1):
			continue
		var bk := "%d:%d,%d" % [e, bp.x, bp.y]
		if belt_map.has(bk):
			var d: Vector2i = DIRS[belt_map[bk]]
			var dest := bp + d
			if is_stable_for_block(dest, int(blocks[i]["born"])):
				var snap := _snapshot_state()
				for te in range(e, 3):
					blocks[i]["pos"][te] = dest
				if not is_state_valid(hero_c, e):
					_restore_snapshot(snap)
	# 2. Advance player once without pushing.
	var hk := "%d:%d,%d" % [e, hero_c.x, hero_c.y]
	if belt_map.has(hk):
		var step_res := _step_cell(hero_c, belt_map[hk], false)
		if bool(step_res.get("ok", false)):
			return step_res["hero"]
	return hero_c


func apply_action(label: String, hero_c: Vector2i) -> Dictionary:
	## Executes one FORMAT v1 / FORMAT v2 solver action label deterministically and returns
	## {"ok": bool, "hero": Vector2i, "era": int, "goal": bool}.
	if not has_puzzle:
		return {"ok": false, "hero": hero_c, "era": current_era(), "goal": false}
	if is_goal_cell(hero_c, current_era()):
		return {"ok": false, "hero": hero_c, "era": current_era(), "goal": true}
	var parts := label.strip_edges().split(" ", false)
	if parts.is_empty():
		return {"ok": false, "hero": hero_c, "era": current_era(), "goal": false}
	var cmd := parts[0]

	var before_snap := _snapshot_state()
	var before_desc := JSON.stringify(describe_state(hero_c))
	var new_hero := hero_c
	var base_ok := false
	var activated_timer := -1

	if cmd == "move" and parts.size() == 2 and DIRS.has(parts[1]):
		var dir_s := parts[1]
		var first := _step_cell(hero_c, dir_s, true)
		if bool(first.get("ok", false)):
			var cur: Vector2i = first["hero"]
			while terrain_at(cur, current_era()) == "I" and not is_goal_cell(cur, current_era()):
				var slide_res := _step_cell(cur, dir_s, false)
				if not bool(slide_res.get("ok", false)):
					break
				cur = slide_res["hero"]
			if is_v2 and not belt_map.is_empty() and not is_goal_cell(cur, current_era()):
				cur = _convey_pass(cur)
			new_hero = cur
			base_ok = true

	elif cmd == "shift" and parts.size() == 2:
		if room_lens and not era_locked:
			var target_e := _era_idx(parts[1])
			var old_e := current_era()
			if target_e != old_e and is_state_valid(hero_c, target_e):
				GameState.spire.era = target_e
				_auto_collect(hero_c, target_e)
				if is_state_valid(hero_c, target_e):
					base_ok = true

	elif cmd == "switch" and parts.size() == 2:
		var sid := parts[1]
		if id_map.has(sid) and id_map[sid]["kind"] == "switches":
			var s: Dictionary = switches[id_map[sid]["idx"]]
			var e := current_era()
			if (e in s["eras"]) and _is_adjacent(hero_c, s["at"]):
				var nv := not bool(s["timeline"][e])
				for te in range(e, 3):
					s["timeline"][te] = nv
				if is_state_valid(hero_c, e):
					base_ok = true

	elif cmd == "plant" and parts.size() == 2:
		var sdid := parts[1]
		if id_map.has(sdid) and id_map[sdid]["kind"] == "seeds":
			var sd: Dictionary = seeds[id_map[sdid]["idx"]]
			var e := current_era()
			if e == ERA_PAST and not bool(sd["planted"]) and _is_adjacent(hero_c, sd["at"]):
				sd["planted"] = true
				if is_state_valid(hero_c, e):
					base_ok = true

	elif cmd == "rotate" and parts.size() == 2:
		var mid_s := parts[1]
		if id_map.has(mid_s) and id_map[mid_s]["kind"] == "mirrors":
			var m: Dictionary = mirrors[id_map[mid_s]["idx"]]
			var e := current_era()
			if (e in m["eras"]) and _is_adjacent(hero_c, m["at"]):
				var nv := not bool(m["timeline"][e])
				for te in range(e, 3):
					m["timeline"][te] = nv
				if is_state_valid(hero_c, e):
					base_ok = true

	elif cmd == "valve" and parts.size() == 2 and is_v2:
		var vid := parts[1]
		if id_map.has(vid) and id_map[vid]["kind"] == "valves":
			var vl: Dictionary = valves[id_map[vid]["idx"]]
			var e := current_era()
			if (e in vl["eras"]) and _is_adjacent(hero_c, vl["at"]) and water_level != int(vl["level"]):
				water_level = int(vl["level"])
				if is_state_valid(hero_c, e):
					base_ok = true

	elif cmd == "timer" and parts.size() == 2 and is_v2:
		var tmid := parts[1]
		if id_map.has(tmid) and id_map[tmid]["kind"] == "timers":
			var tm: Dictionary = timers[id_map[tmid]["idx"]]
			var e := current_era()
			if (e in tm["eras"]) and _is_adjacent(hero_c, tm["at"]):
				activated_timer = int(id_map[tmid]["idx"])
				base_ok = true

	elif cmd == "reset":
		var e := current_era()
		if has_reset_obj and (e in reset_eras) and _is_adjacent(hero_c, reset_at):
			reset_room(null)
			if JSON.stringify(describe_state(entry_at)) != before_desc:
				return {"ok": true, "hero": entry_at, "era": current_era(), "goal": is_goal_cell(entry_at, current_era())}
			_restore_snapshot(before_snap)
			return {"ok": false, "hero": hero_c, "era": current_era(), "goal": false}

	if not base_ok:
		_restore_snapshot(before_snap)
		return {"ok": false, "hero": hero_c, "era": current_era(), "goal": false}

	# Post-action timer decrement & final validation (FORMAT-v2)
	if not _tick_timers_and_validate(new_hero, activated_timer):
		_restore_snapshot(before_snap)
		return {"ok": false, "hero": hero_c, "era": current_era(), "goal": false}

	# Discard actions that produce an identical full state (matches spire_solver.py line 423!)
	if JSON.stringify(describe_state(new_hero)) == before_desc:
		_restore_snapshot(before_snap)
		return {"ok": false, "hero": hero_c, "era": current_era(), "goal": false}

	return {"ok": true, "hero": new_hero, "era": current_era(), "goal": is_goal_cell(new_hero, current_era())}


func describe_state(hero_c: Vector2i) -> Dictionary:
	## Exact JSON-comparable state snapshot matching spire_solver.py Room.describe() for both v1 & v2.
	var blk := {}
	for b in blocks:
		var bm := {}
		for e in range(3):
			var bp: Vector2i = b["pos"][e]
			bm[ERA_NAMES[e]] = null if bp == Vector2i(-1, -1) else [bp.x, bp.y]
		blk[b["id"]] = bm
	var sw := {}
	for s in switches:
		sw[s["id"]] = {"past": bool(s["timeline"][0]), "present": bool(s["timeline"][1]), "future": bool(s["timeline"][2])}
	var sd_map := {}
	for sd in seeds:
		sd_map[sd["id"]] = bool(sd["planted"])
	var mir := {}
	for m in mirrors:
		mir[m["id"]] = {
			"past": "\\" if bool(m["timeline"][0]) else "/",
			"present": "\\" if bool(m["timeline"][1]) else "/",
			"future": "\\" if bool(m["timeline"][2]) else "/",
		}
	var out := {
		"player": [hero_c.x, hero_c.y],
		"era": ERA_NAMES[current_era()],
		"key": room_key_taken,
		"lens": room_lens,
		"blocks": blk,
		"switches": sw,
		"seeds": sd_map,
		"mirrors": mir,
	}
	if is_v2:
		var tm_map := {}
		for t in timers:
			tm_map[t["id"]] = int(t["remaining"])
		out["water_level"] = water_level
		out["timers"] = tm_map
	return out


func lit_receiver_ids(hero_c: Vector2i) -> Array[String]:
	var lit := compute_light(current_era(), hero_c)
	var out: Array[String] = []
	for i in range(receivers.size()):
		if lit.has(i):
			out.append(str(receivers[i]["id"]))
	out.sort()
	return out
