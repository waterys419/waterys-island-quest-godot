extends Node
## Two Spire set pieces give +15 max HP. A save and load must keep that HP
## for every party member, not only the hero.
var failures: Array[String] = []

func check(ok: bool, note: String) -> void:
	if not ok:
		failures.append(note)
		push_error("SET_HP_LOAD: " + note)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://set_hp_load_%d.json" % OS.get_process_id()
	GameState.new_game(0, false)
	GameState.join_waterys(10)
	GameState.join_gamersnacks(10)
	GameState.give_gear(26) # Spire Mantle (Waterys)
	GameState.give_gear(27) # Spire Buckle (Gamersnacks)
	check(GameState.spire_set_pieces_equipped() == 2, "two set pieces are worn")
	GameState.heal_all()
	var before := {}
	for mid in GameState.active_party_ids():
		before[mid] = [GameState.member_hp(mid), GameState.member_max_hp(mid)]
	check(GameState.save_game(), "save")
	check(GameState.load_slot(1), "load")
	for mid in before:
		check(GameState.member_max_hp(mid) == before[mid][1], "%s max HP %d after load (got %d)" % [GameState.member_name(mid), before[mid][1], GameState.member_max_hp(mid)])
		check(GameState.member_hp(mid) == before[mid][0], "%s HP %d after load (got %d)" % [GameState.member_name(mid), before[mid][0], GameState.member_hp(mid)])
	for f in failures: print("FAIL ", f)
	print("SET_HP_LOAD %s failures=%d" % ["OK" if failures.is_empty() else "FAILED", failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
