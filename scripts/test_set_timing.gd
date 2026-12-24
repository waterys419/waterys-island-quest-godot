extends Node
## Spire Boots say "4pc: wider timed press". Four Spire set pieces must
## widen the Good window of a timed attack, and fewer pieces must not.
const AttackTiming = preload("res://scripts/attack_timing.gd")
var failures: Array[String] = []

func check(ok: bool, note: String) -> void:
	if not ok:
		failures.append(note)
		push_error("SET_TIMING: " + note)

func _ready() -> void:
	call_deferred("run")

func window_now(b) -> float:
	b.begin_battle_group(["mossling"], 7)
	b.step_confirm()
	b.actor_mid = 0
	b._queue_skill(GameState.skill_for_member(0, 0), 0)
	return b.attack_timing.good_window()

func run() -> void:
	AudioManager._headless = true
	SettingsManager.battle_animation = "off"
	SettingsManager.attack_timing = "normal"
	GameState.save_path = "user://set_timing_%d.json" % OS.get_process_id()
	var b = load("res://scripts/battle_view.gd").new()
	add_child(b)
	b.set_process(false)
	GameState.new_game(0, false)
	GameState.join_waterys(10)
	GameState.join_gamersnacks(10)
	var plain := window_now(b)
	check(is_equal_approx(plain, 0.15), "no set: normal window 0.15 (got %.3f)" % plain)
	for gid in [26, 27, 29]: GameState.give_gear(gid)
	check(GameState.spire_set_pieces_equipped() == 3, "three pieces worn")
	check(is_equal_approx(window_now(b), plain), "three pieces: window unchanged")
	GameState.give_gear(30)
	check(GameState.spire_set_pieces_equipped() == 4, "four pieces worn")
	var wide := window_now(b)
	check(is_equal_approx(wide, plain + GameState.spire_timing_bonus()) and wide > plain, "four pieces: window %.3f is wider than %.3f" % [wide, plain])
	# A press that is late by more than the normal window but inside the wider one is Good.
	var t := AttackTiming.new()
	t.bonus_window = 0.08
	check(t.grade(AttackTiming.IMPACT + 0.20) == "Good", "a press 0.20 s late is Good with the set")
	t.bonus_window = 0.0
	check(t.grade(AttackTiming.IMPACT + 0.20) == "Miss", "and a Miss without it")
	b.free()
	for f in failures: print("FAIL ", f)
	print("SET_TIMING %s failures=%d" % ["OK" if failures.is_empty() else "FAILED", failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
