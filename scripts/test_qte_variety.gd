extends Node
const Timing = preload("res://scripts/attack_timing.gd")
var checks := 0
var failures: Array[String] = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label);push_error(label)
func _ready() -> void: call_deferred("run")
func make_chain(count: int, mode: String = "normal"):
	var rng := RandomNumberGenerator.new();rng.seed=418
	var t := Timing.new();t.configure(count,-1,rng);t.mode=mode
	return t
func finish_ring(t, grade: String, fps: int = 60) -> void:
	t.release()
	var seconds := 0.8 if grade=="Perfect" else (0.7 if grade=="Good" else 0.2)
	for i in range(int(round(seconds*fps))): t.advance(1.0/fps)
	t.press_button(t.button)
	while not t.finished and t.gap_left<=0: t.advance(1.0/fps)
func next_ring(t) -> void:
	t.advance(Timing.GAP+0.001)
func run() -> void:
	# Pin the non-crit baseline; dedicated crit fixtures cover chance/damage.
	for skill in DataStore.skills.values():
		if int(skill.get("kind",0)) in [0,3,7]: skill["crit_chance"] = 0.0
	AudioManager._headless=true
	GameState.save_path="user://qte-variety.json"
	var rng := RandomNumberGenerator.new();rng.seed=12345
	var last := -1
	var sequence: Array = []
	for i in range(100):
		var selected := Timing.choose_button(last,rng)
		check(selected>=0 and selected<4 and selected!=last,"No repeat choice %d"%i)
		sequence.append(selected);last=selected
	rng.seed=12345;last=-1
	for selected in sequence:
		last=Timing.choose_button(last,rng)
		check(last==selected,"Seed reproduces button sequence")
	for spec in [["DualSense",["X","O","Square","Triangle"]],["Xbox",["A","B","X","Y"]],["Nintendo Switch Pro",["B","A","Y","X"]],["Unknown",["A","B","X","Y"]]]:
		for button in range(4): check(InputPrompts.face_glyph(button,spec[0],"")==spec[1][button],"Face labels "+spec[0]+str(button))
	InputPrompts.last_pad=false
	for button in range(4):
		check(InputPrompts.qte_glyph(button)==["Z","C","V","B"][button],"Keyboard face mapping "+str(button))
	var t=make_chain(2)
	t.release();t.advance(0.8);t.press_button((t.button+1)%4)
	t.press_button(t.button)
	check(t.used and t.result=="Miss","Wrong button consumes chance; same-frame right cannot repair it")
	t.advance(0.2);var first: int=t.button;next_ring(t)
	check(t.button!=first and not t.finished,"Wrong ring continues chain with different button")
	t.advance(0.8);t.press_button(t.button)
	check(not t.used,"Holding/carryover cannot score new ring without release")
	t.release();t.press_button(t.button);t.advance(0.2)
	check(t.finished and is_equal_approx(t.multiplier(),1.25),"Miss + Perfect average 1.25")
	for fps in [30,60,120]:
		for count in [2,3]:
			t=make_chain(count)
			var previous := -1
			for ring in range(count):
				check(t.button!=previous,"No repeated ring %d fps"%fps);previous=t.button
				finish_ring(t,"Perfect",fps)
				if ring<count-1:next_ring(t)
			check(t.finished and is_equal_approx(t.multiplier(),1.6),"Full Perfect %d rings @%d fps"%[count,fps])
			t=make_chain(count)
			for ring in range(count):
				finish_ring(t,["Miss","Good","Perfect"][ring],fps)
				if ring<count-1:next_ring(t)
			check(is_equal_approx(t.multiplier(),1.125 if count==2 else 1.25),"Mixed average @%d fps"%fps)
			t=make_chain(count,"auto")
			for frame in range(fps*5):t.advance(1.0/fps)
			check(t.finished and is_equal_approx(t.multiplier(),1.25),"Automatic Good entire chain @%d fps"%fps)
	t=make_chain(2);finish_ring(t,"Good");var gap: float=t.gap_left
	t.set_paused(true);t.advance(50)
	check(t.gap_left==gap,"Focus loss also freezes inter-ring gap")
	t.set_paused(false);next_ring(t)
	check(not t.armed,"Resume requires fresh input")
	for i in range(30):
		t=make_chain(3)
		t.random.seed=i
		for ring in range(3):
			finish_ring(t,"Miss")
			if ring<2: next_ring(t)
		check(t.button_history.size()==3 and t.button_history[0]!=t.button_history[1] and t.button_history[0]!=t.button_history[2] and t.button_history[1]!=t.button_history[2],"Three distinct buttons seed %d"%i)
	var bindings := InputMap.action_get_events("confirm")
	InputMap.action_erase_events("confirm")
	var rebound := InputEventKey.new();rebound.keycode=KEY_C
	InputMap.action_add_event("confirm",rebound)
	check(InputPrompts.qte_keys()==[KEY_C,KEY_V,KEY_B,KEY_F],"Rebinding Confirm avoids duplicate QTE keys")
	InputMap.action_erase_events("confirm")
	for binding in bindings: InputMap.action_add_event("confirm",binding)
	GameState.new_game(0)
	var b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	b.begin_battle_group(["mossling"],7);b.step_confirm();b.foes[0].hp=200;b.foes[0].max_hp=200
	b._begin_skill_action(DataStore.get_skill(3))
	check(b.bstate=="timing" and b.attack_timing.count==2,"Big Fizz uses data's two buttons")
	var before: int=GameState.en
	b.attack_timing.release();b.advance_attack_timing(0.8);b.attack_timing.press();b.advance_attack_timing(0.2)
	check(GameState.en==before and b.foes[0].hp==200,"No cost or damage halfway through chain")
	b.advance_attack_timing(0.13)
	b.advance_attack_timing(0.4)
	var second: int = b.attack_timing.button
	b._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	b._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(b.attack_timing.results == ["Perfect"] and b.attack_timing.button == second and b.attack_timing.elapsed == 0, "Refocus restarts only the pending ring")
	b.attack_timing.release()
	b.advance_attack_timing(0.8)
	b.attack_timing.press()
	b._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	b._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(b.attack_timing.used and b.attack_timing.result == "Perfect", "Refocus keeps a judged ring")
	b.advance_attack_timing(0.2)
	check(GameState.en==before-5 and b.foes[0].hp<200 and b.bstate=="msg","Chain resolves one cost and one attack")
	var hp: int=b.foes[0].hp;b.advance_attack_timing(10)
	check(b.foes[0].hp==hp and GameState.en==before-5,"No duplicate resolution")
	var prior: int=b.attack_timing.button
	b._queue_skill(DataStore.get_skill(0),0)
	check(b.attack_timing.button!=prior,"No repeat across commands")
	b._queue_skill(DataStore.get_skill(27),0)
	check(b.attack_timing.count==3,"Existing top finisher uses three")
	check(int(DataStore.get_skill(22).get("qte_buttons",1))==1,"Non-damaging Sunder stays untimed")
	# Actual rendering callbacks for PlayStation shapes, including gap state.
	InputPrompts.last_pad=true;InputPrompts.pad_name="DualSense";InputPrompts.pad_guid=""
	for button in [2,3]:
		b.attack_timing.button=button;b._timing_prompt.queue_redraw()
		await get_tree().process_frame
	b.free()
	print("QTE_VARIETY_OK checks=%d"%checks if failures.is_empty() else "QTE_VARIETY_FAILED "+str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
