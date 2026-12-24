extends RefCounted
## Per-battle Gearworks rules. No encounter state survives begin_battle_group.
signal phase_changed

const BOOTS := 30
const LANYARD := 31
var bugged := {}
var filed := false
var accepted := false
var phase := 0
var revived := false
var double_press := false

static func register_content() -> void:
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/gearworks.json"))
	DataStore.scenes.merge(content.scenes, true)
	DataStore.enemies.merge(content.enemies, true)
	for floor_no in range(21, 31):
		var mid := "spire_f%d" % floor_no
		for suffix in (["", "_arena"] if floor_no in [25,30] else [""]):
			var key := mid + str(suffix)
			DataStore.maps[key] = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % key))

static func award(floor_no: int) -> void:
	var mid := "spire_f%d" % floor_no
	if not GameState.flags.has("SPIRE_F%d_BOSS" % floor_no) or GameState.spire.has_key(mid):
		return
	GameState.spire.grant_key(mid)
	GameState.spire.add_shards(55 if floor_no == 25 else 100)
	GameState.give_gear(BOOTS if floor_no == 25 else LANYARD)
	if floor_no == 30:
		GameState.spire.unlocked_wing = maxi(3, GameState.spire.unlocked_wing)
		GameState.flags["SPIRE_ELEVATOR_W3"] = true
		GameState.flags["HORIZON_LENS"] = true
	GameState.save_game()

func begin(keys: Array, party: Array) -> void:
	phase = 1 if "the_patch_notes" in keys else 0
	filed = "quality_assurance" in keys
	if not filed:
		return
	for mid in party:
		var best := -1
		for sid in GameState.member_learned_skills(mid):
			var sk := GameState.skill_for_member(mid, sid)
			if int(sk.get("cost", 0)) > 0 and int(sk.get("pow",0)) > best:
				best = int(sk.get("pow",0))
				bugged[mid] = sid

func cost(mid: int, skill: Dictionary) -> int:
	var doubled: bool = bugged.has(mid) and int(skill.get("id",-1)) == bugged[mid]
	return int(skill.get("cost",0)) * (2 if doubled else 1)

func guard() -> void:
	if filed or phase == 2:
		accepted = true

func banner(mid: int) -> String:
	if filed:
		var label := str(DataStore.get_skill(bugged[mid]).name) if bugged.has(mid) else "No ticket"
		return ("QA · " + label + " ×2 EN") + (" · Filed" if accepted else " · Guard to appeal")
	match phase:
		1: return "v3.0   Fire damage reduced by 50%. Again."
		2: return "v3.1   Heals target us! " + ("Fix pending." if accepted else "Guard to accept.")
		3: return "v3.2   Two good presses required. Per hit."
	return ""

static func boundary(max_hp: int, current_phase: int) -> int:
	return ceili(float(max_hp) * (3-current_phase) / 3.0)

func damage(foe: Dictionary, amount: int, element: String, timed: bool) -> int:
	if (filed or phase == 2) and not accepted:
		return 0
	if phase == 3 and not (timed and double_press):
		return 0
	if phase == 1 and element == "fire":
		amount = maxi(1, amount / 2)
	if phase in [1,2]:
		var threshold := boundary(foe.max_hp,phase)
		if int(foe.hp) - amount <= threshold:
			amount = maxi(0,int(foe.hp)-threshold)
			phase += 1
			phase_changed.emit()
			accepted = false
			double_press = false
	return amount

func rescue(mid: int) -> bool:
	if revived or GameState.member_alive(mid) or not LANYARD in GameState.equipped.get(0,{}).values():
		return false
	revived = true
	GameState.member_set_hp(mid, maxi(1, roundi(GameState.member_max_hp(mid)*0.25)))
	return true
