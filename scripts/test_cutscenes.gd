extends Node

var checks := 0
var failures := 0
var main: MainController

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func _ready() -> void:
	call_deferred("run")

class Probe:
	var pictures := 0
	var valid := true
	func sprite(tex,rect,_color=Color.WHITE):
		valid = valid and tex != null and rect.has_area()
		pictures += 1
	func box(_rect,_color): pass
	func caption(_text,_y,_color): pass

func run() -> void:
	GameState.save_path = "user://cutscenes_%d.json" % Time.get_ticks_usec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var player := main.cinema
	var output := OS.get_environment("WIQ_STRIPS")
	check(player.films.size() >= 5,"scene count")
	for key: String in player.films:
		var f: Dictionary = player.films[key]
		check(f.duration >= 5 and f.duration <= 20,key+" duration")
		for sound in f.sound:
			if sound[1].begins_with("enemy_"):
				check(ResourceLoader.exists(AudioManager.BATTLE_PATH % sound[1]),key+" sound")
		for skip in [false,true]:
			GameState.new_game(0,false)
			check(player.play(key),key+" starts")
			check(not player.play(key),"cannot nest")
			var probe := Probe.new()
			if skip:
				player.advance(0.45,true)
				player.advance(0.1,false)
				player.advance(0.44,true)
				check(player.busy(),"release resets hold")
				player.advance(0.25,true)
				check(player.elapsed < 1.3,"skipped early")
			else:
				for i in 500:
					if not player.busy(): break
					player.paint(probe)
					player.advance(0.05,false)
				check(probe.valid and probe.pictures > 90,key+" draws")
				check(absf(player.elapsed-f.duration)<0.06,key+" full length")
				check(player._sound_index==f.sound.size(),key+" sound cues")
			check(not player.busy() and not player.visible,key+" ends")
			GameState.flags.clear()
			check(GameState.load_game() and GameState.flags.has("SEEN_"+key),key+" persists")
			check(not player.play(key),key+" no replay")
		GameState.flags.clear()
		check(player.play(key,true),"debug preview")
		if not output.is_empty():
			var strip := preload("res://scripts/cutscene_strip.gd").new()
			check(strip.save(player,output)==OK,key+" frame strip")
		player.advance(21,false)
		check(not GameState.flags.has("SEEN_"+key),"preview leaves no flag")
	GameState.new_game(0,false)
	main.enter_world("coast_g",Vector2(52,96))
	main._on_world_scenes(["gulls_intro"],"start_boss:gulls")
	check(main._cinema_tick(0.1) and player.busy() and not main.dialogue_box.visible,"entrance before dialogue")
	main._cinema_tick(8)
	check(main.dialogue_box.visible and main.dialogue_box.active and main.world_view.paused,"original speech still pending")
	for n in 12:
		if main.dialogue_box.active: main.dialogue_box.advance()
	check(main.battle_view.active and main.battle_view.foes[0].key=="captain","battle starts")
	main.battle_view.active = false
	main.enter_world("cave_d_b4",Vector2(90,110))
	main.world_view.king_bat_bowing = true
	main._on_dialogue_finished("")
	check(main._cinema_tick(0.05) and player.id=="king_exit","bow launches flight")
	main._cinema_tick(9)
	check(main.world_view.king_exit_time<0 and not main.world_view.paused,"landed back in world")
	main._on_world_scenes(["altar_ember"],"got_ember")
	main.enter_world("shrine_f_b4", Vector2(90,110))
	check(not player.busy() and not GameState.flags.has("SEEN_got_ember"),"map reset interrupts without marking seen")
	for pair in [["altar_ember","got_ember","EMBER"],["moss_giant_after","moss:giant","SHELL_WARD"]]:
		if pair[1] == "moss:giant":
			main.enter_world("mossback_f5",Vector2(90,110))
			main._active_boss_def = DataStore.get_map("mossback_f5").bosses[0].duplicate(true)
			main._on_battle_ended("win",-1)
			var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameState.save_path))
			check(saved.flags.has("MOSS_GIANT") and saved.flags.has("SHELL_WARD"),"reward survives quitting during thaw")
		else:
			main._on_world_scenes([pair[0]],pair[1])
		Input.action_press("cancel")
		main._cinema_tick(0.7)
		Input.action_release("cancel")
		check(not player.busy() and main.dialogue_box.visible and GameState.flags.has("SEEN_"+pair[1]),"skip returns to dialogue")
		for n in 32:
			if main.dialogue_box.active: main.dialogue_box.advance()
		check(GameState.flags.has(pair[2]) and not main.world_view.paused,pair[2]+" after skip")
	check(GameState.map_id=="ow_present","waystone return")
	await get_tree().process_frame
	await get_tree().process_frame
	main.enter_world("debug_room",Vector2(90,110))
	main.debug_room.active = true
	GameState.debug_room_active = true
	var event := InputEventKey.new()
	event.keycode = KEY_F6
	event.pressed = true
	main._input(event)
	check(player.selecting and main.world_view.paused,"F6 opens reel")
	await get_tree().process_frame
	Input.action_press("move_down")
	main._cinema_tick(0.01)
	Input.action_release("move_down")
	await get_tree().process_frame
	Input.action_press("confirm")
	main._cinema_tick(0.01)
	Input.action_release("confirm")
	check(player.id=="start_boss:kingbat" and player.preview,"select preview")
	main._cinema_tick(4)
	main._cinema_tick(4)
	check(not player.busy() and not main.world_view.paused and not GameState.flags.has("SEEN_start_boss:kingbat"),"preview returns to room")
	print("CUTSCENES scenes=",player.films.size()," checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
