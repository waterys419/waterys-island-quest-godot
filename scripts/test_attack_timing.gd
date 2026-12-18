extends Node
const Timing = preload("res://scripts/attack_timing.gd")
const Rules = preload("res://scripts/combat_rules.gd")
var failures: Array[String] = []
var checks := 0
var b: BattleView

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures.append(note)
		push_error("ATTACK_TIMING: " + note)

func _ready() -> void: call_deferred("run")

func fresh(keys: Array = ["mossling"]) -> void:
	SettingsManager.attack_timing = "normal"
	GameState.new_game(0)
	b.begin_battle_group(keys, 7)
	b.step_confirm()
	for foe in b.foes:
		foe.hp = 200
		foe.max_hp = 200
		foe.def = 2

func normal_seed() -> int:
	for candidate in range(100):
		seed(candidate)
		if randi() % 3 == 1: return candidate
	return 0

func start_spark() -> void:
	b.menu_sel = b.menu_list.find(0)
	b.step_confirm()
	b.step_confirm()

func event_key(pressed: bool, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = InputPrompts.qte_keys()[b.attack_timing.button] if b != null and b.attack_timing != null else KEY_Z
	event.pressed = pressed
	event.echo = echo
	return event

func run() -> void:
	# Pin the non-crit baseline; dedicated crit fixtures cover chance/damage.
	for skill in DataStore.skills.values():
		if int(skill.get("kind",0)) in [0,3,7]: skill["crit_chance"] = 0.0
	AudioManager._headless = true
	GameState.save_path = "user://timing-test-%d.json" % OS.get_process_id()
	SettingsManager.set_config_path("user://timing-settings-%d.cfg" % OS.get_process_id())
	b = load("res://scripts/battle_view.gd").new()
	add_child(b)
	b.set_process(false)
	test_boundaries()
	test_input_and_clock()
	test_integration()
	test_settings()
	test_prompt_glyphs()
	b.free()
	print("ATTACK_TIMING_OK checks=%d" % checks if failures.is_empty() else "ATTACK_TIMING_FAILED %s" % str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)

func test_boundaries() -> void:
	var t := Timing.new()
	for pair in [[0.0,"Miss"],[0.649999,"Miss"],[0.65,"Good"],[0.739999,"Good"],
		[0.74,"Perfect"],[0.8,"Perfect"],[0.86,"Perfect"],[0.860001,"Good"],
		[0.95,"Good"],[0.950001,"Miss"]]:
		check(t.grade(pair[0]) == pair[1], "Normal boundary %s" % str(pair))
	for pair in [[0.6,"Miss",1.0],[0.7,"Good",1.25],[0.8,"Perfect",1.5],[0.9,"Good",1.25],[0.95,"Good",1.25]]:
		t = Timing.new()
		t.release()
		t.advance(pair[0])
		t.press()
		t.advance(1.1)
		check(t.finished and t.result == pair[1] and t.multiplier() == pair[2], "Resolved grade %s" % str(pair))
	t = Timing.new()
	t.mode = "wide"
	for pair in [[0.549999,"Miss"],[0.55,"Good"],[0.699999,"Good"],[0.7,"Perfect"],
		[0.9,"Perfect"],[0.900001,"Good"],[1.05,"Good"],[1.050001,"Miss"]]:
		check(t.grade(pair[0]) == pair[1], "Wide boundary %s" % str(pair))

func test_input_and_clock() -> void:
	var t := Timing.new()
	t.press() # Opening/menu confirm, never armed.
	t.advance(0.8)
	t.press(true)
	t.press()
	t.advance(0.2)
	check(t.finished and not t.used and t.multiplier() == 1.0, "Held/opening confirm cannot score")
	t = Timing.new()
	t.release()
	t.advance(0.1)
	t.press()
	t.release()
	t.advance(0.7)
	t.press()
	check(t.result == "Miss" and t.used, "Early tapping spends the one chance; perfect retry rejected")
	t = Timing.new()
	t.release()
	t.advance(0.7)
	t.press()
	t.release()
	t.advance(0.1)
	t.press()
	check(t.result == "Good", "Double press cannot upgrade Good to Perfect")
	t = Timing.new()
	t.release()
	t.advance(0.8)
	t.press(true)
	check(not t.used, "Keyboard repeat ignored after arming")
	t.press()
	check(t.result == "Perfect", "Fresh non-repeat press scores")
	t = Timing.new()
	t.release()
	t.advance(0.4)
	t.set_paused(true)
	t.advance(30)
	t.press()
	check(is_equal_approx(t.elapsed, 0.4) and not t.used, "Focus pause freezes time and ignores input")
	t.set_paused(false)
	t.advance(0.4)
	t.press()
	check(not t.used, "Focus return cannot reuse held button")
	t.release()
	t.press()
	check(t.result == "Perfect", "Fresh press after pause still scores at original impact")
	for fps in [30,60,120]:
		for sample in [[0.6,"Miss"],[0.7,"Good"],[0.8,"Perfect"],[0.9,"Good"]]:
			t = Timing.new()
			t.release()
			for frame in range(int(round(float(sample[0]) * fps))): t.advance(1.0 / fps)
			t.press()
			for frame in range(fps): t.advance(1.0 / fps)
			check(t.finished and t.result == sample[1], "%d fps %s" % [fps,str(sample)])
		t = Timing.new()
		for frame in range(fps * 2): t.advance(1.0 / fps)
		check(t.finished and t.result == "Miss", "%d fps no press resolves" % fps)
	t = Timing.new()
	t.mode = "auto"
	t.release()
	t.advance(0.1)
	t.press()
	t.advance(0.71)
	check(t.finished and t.result == "Good" and t.multiplier() == 1.25, "Automatic Good needs no press and ignores mistimed input")

func test_integration() -> void:
	for pair in [["Miss",0.1,8],["Good",0.7,10],["Perfect",0.8,12]]:
		fresh()
		start_spark()
		check(b.bstate == "timing" and b.foes[0].hp == 200 and GameState.en == 12, "Command waits for timing without spending twice")
		b.attack_timing.release()
		b.advance_attack_timing(pair[1])
		b.attack_timing.press()
		seed(normal_seed())
		b.advance_attack_timing(1.2)
		check(b.foes[0].hp == 200 - pair[2] and b.msg2.begins_with(pair[0]), "Earned %s bonus after defence" % pair[0])
		b.advance_attack_timing(10)
		check(b.foes[0].hp == 200 - pair[2], "Resolved command cannot hit twice")
	fresh()
	b._begin_skill_action(DataStore.get_skill(1))
	b.step_confirm()
	check(b.bstate == "timing" and GameState.en == 12, "Damaging weakening skill is timed")
	b.attack_timing.release()
	b.advance_attack_timing(0.8)
	b.attack_timing.press()
	seed(normal_seed())
	b.advance_attack_timing(0.2)
	check(GameState.en == 10 and b.foes[0].hp == 191 and b.foes[0].weak == 2, "Frost Nip spends two EN once and retains weakening")
	b.advance_attack_timing(10)
	check(GameState.en == 10, "No duplicate cost")
	fresh(["mossling","sprout","bat"])
	b.foes[1].hp = 0
	b._begin_skill_action(DataStore.get_skill(3))
	check(b.bstate == "timing", "AoE has one timing command without target selection")
	b.attack_timing.release()
	b.advance_attack_timing(0.8)
	b.attack_timing.press()
	b.advance_attack_timing(0.2) # Complete the first Big Fizz ring.
	b.advance_attack_timing(0.13) # Inter-ring gap.
	b.attack_timing.release()
	b.advance_attack_timing(0.8)
	b.attack_timing.press()
	seed(123)
	var first := Rules.ally_damage(7,3,2,200,true,0,false,false,1,1.6)
	var second := Rules.ally_damage(7,3,2,200,true,0,false,false,1,1.6)
	seed(123)
	b.advance_attack_timing(0.2)
	check(GameState.en == 7 and b.foes[0].hp == 200-first and b.foes[1].hp == 0 and b.foes[2].hp == 200-second, "AoE shares one grade, one cost; corpse skipped")
	fresh()
	start_spark()
	b._input(event_key(true))
	check(not b.attack_timing.used, "Real event route rejects opening confirm carryover")
	b._input(event_key(false))
	b.advance_attack_timing(0.8)
	b._timing_last_usec = Time.get_ticks_usec()
	b._input(event_key(true, true))
	check(not b.attack_timing.used, "Real event route rejects echo")
	b._input(event_key(true))
	check(b.attack_timing.result == "Perfect", "Keyboard event route accepts fresh Z")
	b.advance_attack_timing(0.2)
	var state := b.bstate
	check(b.handle_input() and b.bstate == state, "Resolution frame consumes carryover instead of advancing message")
	fresh()
	start_spark()
	b._input(event_key(false))
	b.advance_attack_timing(0.8)
	var pad := InputEventJoypadButton.new()
	pad.button_index = b.attack_timing.button
	pad.pressed = true
	b._timing_last_usec = Time.get_ticks_usec()
	b._input(pad)
	check(b.attack_timing.result == "Perfect", "Gamepad south/A button uses same timing")
	fresh()
	start_spark()
	b._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var elapsed: float = b.attack_timing.elapsed
	b.advance_attack_timing(50)
	check(b.attack_timing.elapsed == elapsed and b.bstate == "timing", "View focus-loss notification freezes attack")
	b._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	b.advance_attack_timing(1.2)
	check(b.bstate == "msg", "View resumes and no-press attack completes")
	fresh()
	var en := GameState.en
	GameState.hp = 1
	b._queue_skill(DataStore.get_skill(2),0)
	check(b.bstate == "msg" and GameState.hp == 14 and GameState.en == en-3, "Healing is immediate, untimed")
	fresh()
	b._queue_skill(DataStore.get_skill(5),0) # Shield Up
	check(b.bstate != "timing", "Self protection stays untimed")
	fresh()
	b.menu_sel = b.menu_list.find(b.GUARD_CODE)
	b.step_confirm()
	check(b.bstate == "msg" and b.guard_by[0] == 1, "Guard remains untimed")
	fresh()
	GameState.hp = 1
	b._execute_item(1,0)
	check(b.bstate == "msg" and GameState.hp == 23, "Items remain untimed")
	fresh()
	b._process(10000)
	check(b.bstate == "menu" and b.foes[0].hp == 200, "Menu waits indefinitely")
	seed(789)
	var expected := randi()
	seed(789)
	b._refresh_ui()
	b.queue_redraw()
	check(randi() == expected and b.foes[0].hp == 200, "Presentation neither consumes RNG nor changes damage")
	fresh()
	SettingsManager.attack_timing = "auto"
	start_spark()
	seed(normal_seed())
	b.advance_attack_timing(0.81)
	check(b.foes[0].hp == 190 and b.msg2.begins_with("Good"), "Automatic Good is applied through actual command")

func test_settings() -> void:
	fresh()
	GameState.inv[9] = 1
	b._execute_item(9, 0)
	b._queue_skill(DataStore.get_skill(0), 0)
	check(b.attack_timing.mode == "wide" and b.shell_turns_by[0] == 4, "Luck Shell gives wider timing for its existing duration")
	b.attack_timing.release()
	b.advance_attack_timing(0.6)
	b.attack_timing.press()
	b.advance_attack_timing(0.5)
	check(b.msg2.begins_with("Good"), "Luck Shell widens actual scoring, no random mighty hit")
	for i in range(4): b._end_round()
	b._queue_skill(DataStore.get_skill(0), 0)
	check(b.attack_timing.mode == "normal", "Expired Luck Shell restores Normal windows")
	fresh()
	SettingsManager.attack_timing = "auto"
	b.shell_by[0] = 9
	b.shell_turns_by[0] = 4
	start_spark()
	check(b.attack_timing.mode == "auto", "Luck Shell does not replace Automatic Good")

	SettingsManager.reset_defaults()
	check(SettingsManager.attack_timing == "normal", "Timing defaults to Normal")
	var menu = load("res://scripts/settings_menu.gd").new()
	add_child(menu)
	menu.open_settings()
	menu.select_row_by_key("attack_timing")
	menu.step_adjust(1)
	check(SettingsManager.attack_timing == "wide", "Settings exposes Wider window")
	menu.step_adjust(1)
	check(SettingsManager.attack_timing == "auto", "Settings exposes Automatic Good")
	SettingsManager.attack_timing = "normal"
	SettingsManager.load_settings()
	check(SettingsManager.attack_timing == "auto", "Timing setting persists")
	var cfg := ConfigFile.new()
	cfg.set_value("combat","attack_timing","invalid")
	cfg.save(SettingsManager._cfg_path)
	SettingsManager.load_settings()
	check(SettingsManager.attack_timing == "normal", "Invalid timing preference safely defaults")
	cfg = ConfigFile.new()
	cfg.set_value("video","vsync",true)
	cfg.save(SettingsManager._cfg_path)
	SettingsManager.attack_timing = "auto"
	SettingsManager.load_settings()
	check(SettingsManager.attack_timing == "normal", "Existing settings without timing use Normal")
	menu.free()

func test_prompt_glyphs() -> void:
	for row in [["DualSense Wireless Controller","","X"],["PS4 Controller","","X"],
		["Xbox Wireless Controller","","A"],["Generic USB Gamepad","","A"],
		["Nintendo Switch Pro Controller","","B"],["Joy-Con (R)","","B"],
		["Unknown","","A"],["Wireless Controller","030000004c050000e60c000000000000","X"],
		["Unknown","030000007e0500000920000000000000","B"]]:
		check(InputPrompts.pad_glyph(row[0], row[1]) == row[2], "Pad glyph %s" % str(row))
	fresh()
	InputPrompts.last_confirm_key = ""
	InputPrompts.observe(event_key(true))
	start_spark()
	b.attack_timing.button = 0 # This fixture isolates south-button device glyphs.
	check(b._timing_prompt.button_glyph() == "Z", "Keyboard Confirm glyph uses binding")
	check(not b._panel.visible and b.msg1.is_empty() and b.msg2.is_empty(), "Timing hides bottom box and all help text")
	check(b._timing_prompt.result_word().is_empty() and b._timing_prompt.size.x < 100, "Small prompt initially has no title or tutorial")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	InputPrompts.observe(pad, "DualSense Wireless Controller", "")
	check(b._timing_prompt.button_glyph() == "X", "Visible prompt switches live to PlayStation")
	InputPrompts.observe(pad, "Xbox Controller", "")
	check(b._timing_prompt.button_glyph() == "A", "Visible prompt switches live to Xbox")
	InputPrompts.observe(pad, "Nintendo Switch Pro Controller", "")
	check(b._timing_prompt.button_glyph() == "B", "Visible prompt switches live to Nintendo")
	var drift := InputEventJoypadMotion.new()
	drift.axis_value = 0.1
	InputPrompts.observe(event_key(true))
	InputPrompts.observe(drift, "Xbox Controller", "")
	check(b._timing_prompt.button_glyph() == "Z", "Idle stick drift cannot steal keyboard prompt")
	drift.axis_value = 0.8
	InputPrompts.observe(drift, "Xbox Controller", "")
	check(b._timing_prompt.button_glyph() == "A", "Intentional stick input switches device")
	InputPrompts.observe(event_key(true))
	check(b._timing_prompt.button_glyph() == "Z", "Visible prompt switches back to keyboard")
	var bindings := InputMap.action_get_events("confirm")
	InputMap.action_erase_events("confirm")
	var rebound := InputEventKey.new()
	rebound.keycode = KEY_F
	InputMap.action_add_event("confirm", rebound)
	check(b._timing_prompt.button_glyph() == "F", "Rebinding cannot leave stale Z prompt")
	InputMap.action_erase_events("confirm")
	for binding in bindings: InputMap.action_add_event("confirm", binding)
	b.attack_timing.release()
	b.advance_attack_timing(0.8)
	b.attack_timing.press()
	check(b._timing_prompt.result_word() == "Perfect", "Result word retained after fresh press")
	InputPrompts.observe(pad, "DualSense", "")
	b._timing_last_usec = Time.get_ticks_usec()
	b._input(event_key(true))
	check(b._timing_prompt.button_glyph() == "Z", "Consumed battle input still updates device tracker")
	b.advance_attack_timing(0.2)
	check(b._panel.visible and b.msg2.begins_with("Perfect!") and "damage" in b.msg2, "Result and damage return without timing instructions")
