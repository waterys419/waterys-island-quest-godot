class_name SpireState
extends RefCounted
## Persistent state for The Endless Spire (Wing I Floors 1-10 and future Endless Ascent).
## Serialized cleanly into GameState saves with full backward compatibility for older saves.

const ERA_PAST := 0
const ERA_PRESENT := 1
const ERA_FUTURE := 2
const ERA_NAMES := ["Past", "Present", "Future"]

var era: int = ERA_PRESENT
var keys: Dictionary = {}            # floor_id ("spire_f01") -> true
var shards: int = 0                  # Spire Shards currency
var unlocked_wing: int = 0           # Highest cleared Wing (1 = Wing I elevator unlocked)
var best_floor: int = 0              # Highest floor reached (1..50+)
var last_enemy: String = "mossling"  # Last defeated non-Placeholder monster (for F5 Placeholder copy)
var rooms: Dictionary = {}           # room_id -> {blocks: {era: [[x,y],...]}, seeds: [[x,y],...], switches: {...}, key_taken: bool, ...}


func reset() -> void:
	era = ERA_PRESENT
	keys.clear()
	shards = 0
	unlocked_wing = 0
	best_floor = 0
	last_enemy = "mossling"
	rooms.clear()


func era_name(e: int = -1) -> String:
	var idx := era if e < 0 else e
	return ERA_NAMES[clampi(idx, 0, 2)]


func next_era(e: int = -1) -> int:
	var idx := era if e < 0 else e
	return (idx + 1) % 3


func has_key(floor_id: String) -> bool:
	return bool(keys.get(floor_id, false))


func grant_key(floor_id: String) -> void:
	keys[floor_id] = true


func add_shards(amount: int) -> void:
	shards = clampi(shards + amount, 0, 99999)


func spend_shards(amount: int) -> bool:
	if amount < 0 or shards < amount:
		return false
	shards -= amount
	return true


func record_floor(floor_num: int) -> void:
	if floor_num > best_floor:
		best_floor = floor_num


func record_defeated_enemy(enemy_key: String) -> void:
	if enemy_key.is_empty() or enemy_key in ["the_placeholder", "clockwork_concierge"]:
		return
	last_enemy = enemy_key


func get_room_state(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		rooms[room_id] = {}
	return rooms[room_id]


func set_room_state(room_id: String, state: Dictionary) -> void:
	rooms[room_id] = state.duplicate(true)


func clear_room_state(room_id: String) -> void:
	rooms.erase(room_id)


func serialize() -> Dictionary:
	return {
		"era": era,
		"keys": keys.duplicate(true),
		"shards": shards,
		"unlocked_wing": unlocked_wing,
		"best_floor": best_floor,
		"last_enemy": last_enemy,
		"rooms": rooms.duplicate(true),
	}


func deserialize(d: Variant) -> void:
	reset()
	if typeof(d) != TYPE_DICTIONARY:
		return
	era = clampi(int(d.get("era", ERA_PRESENT)), 0, 2)
	var k_in: Variant = d.get("keys", {})
	if typeof(k_in) == TYPE_DICTIONARY:
		for k in k_in.keys():
			if bool(k_in[k]):
				keys[str(k)] = true
	shards = clampi(int(d.get("shards", 0)), 0, 99999)
	unlocked_wing = maxi(0, int(d.get("unlocked_wing", 0)))
	best_floor = maxi(0, int(d.get("best_floor", 0)))
	var le := str(d.get("last_enemy", "mossling"))
	if not le.is_empty():
		last_enemy = le
	var r_in: Variant = d.get("rooms", {})
	if typeof(r_in) == TYPE_DICTIONARY:
		rooms = r_in.duplicate(true)
