extends Node
var failures: Array[String]=[]
var guards_started: Array=[]
func check(ok: bool, note: String) -> void:
	if not ok: failures.append(note); push_error(note)
func _ready() -> void: call_deferred("run")
func run() -> void:
	GameState.save_path="user://cave-debug-normal-test.json"
	SettingsManager.set_config_path("user://cave-debug-settings-test.cfg")
	var main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.set_process(false)
	GameState.new_game(0)
	GameState.join_waterys()
	main.enter_world("cave_d",Vector2(28,95))
	main.world_view.paused=true
	check(not GameState.god_mode,"default OFF")
	GameState.gold=123
	GameState.save_game()
	var normal:=FileAccess.get_file_as_string(GameState.save_path)
	var before:=GameState._save_payload().duplicate(true)
	main._on_menu_settings_requested()
	main.settings_menu.select_row_by_key("invincible")
	main.settings_menu.step_confirm()
	check(GameState.god_mode and main.god_tag.visible,"Settings enables visible god mode")
	for mid in GameState.active_party_ids():
		var hp:=GameState.member_hp(mid)
		check(GameState.damage_member(mid,999)==0 and GameState.member_hp(mid)==hp,"invulnerable party")
	main.battle_view.begin_battle_group(["kingbat","bat"],254,"kingbat")
	main.battle_view.actor_mid=0
	seed(81)
	var normal_hit: int = main.battle_view._damage_foe(0,0,false).dmg
	check(not main.battle_view._all_foes_dead() and normal_hit < 100,"invincible alone preserves boss mechanics")
	main.battle_view.foes[0].hp = 100
	GameState.set_debug_option("damage",2)
	seed(81)
	check(main.battle_view._damage_foe(0,0,false).dmg == normal_hit * 2,"2x is a real multiplier")
	for multiplier in [5,10]:
		main.battle_view.foes[0].hp = 10000
		GameState.set_debug_option("damage",multiplier)
		seed(81)
		check(main.battle_view._damage_foe(0,0,false).dmg == normal_hit * multiplier,"selectable damage multiplier")
	GameState.set_debug_option("invincible",false)
	check(GameState.damage_member(0,1)==1,"damage multiplier does not grant invincibility")
	GameState.set_debug_option("invincible",true)
	GameState.set_debug_option("damage",1)
	GameState.set_debug_option("infinite_en",true)
	GameState.member_set_en(0,0)
	check(GameState.member_en(0)==GameState.member_max_en(0),"infinite EN supplies skill costs")
	GameState.set_debug_option("infinite_en",false)
	main.battle_view.active=false
	main.battle_view.visible=false
	GameState.gold=9999
	GameState.flags["KINGBAT"]=true
	GameState.chests_open[5]=true
	GameState.lv=30
	GameState.save_game()
	check(FileAccess.get_file_as_string(GameState.save_path)==normal,"cheat autosave never writes normal file")
	main.settings_menu.step_confirm()
	check(not GameState.god_mode and not main.god_tag.visible,"Settings disables god mode")
	check(GameState._save_payload()==before,"turning off restores exact normal payload")
	check(not GameState._save_payload().has("god_mode"),"cheat not serialized")
	GameState.save_game()
	check(FileAccess.get_file_as_string(GameState.save_path)==normal,"after OFF save still normal")
	main.settings_menu.close_settings()
	var w=main.world_view
	# Capture emitted battles without entering combat; the real victory hook is exercised below.
	w.start_battle.disconnect(main._on_start_battle)
	w.start_battle.connect(func(_key,slot,_pos,_group):guards_started.append(slot))
	for id in ["cave_d","cave_d_b2","cave_d_b3"]:
		var m:Dictionary=DataStore.get_map(id)
		var pad:Dictionary=m.pads.filter(func(p):return p.has("guard_slot"))[0]
		w.load_map(id,Vector2(m.spawn_px[0],m.spawn_px[1]))
		var rect:Rect2=w._pad_rect_px(pad)
		GameState.px=rect.get_center().x-8
		GameState.py=rect.get_center().y-13
		w._latched_pads.clear()
		w.run_cool=0
		w.check_world_events()
		check(guards_started.back()==pad.guard_slot and GameState.map_id==id,"descent requires guard "+id)
		w.run_cool=1
		var n:=guards_started.size()
		w.check_world_events()
		check(guards_started.size()==n and GameState.map_id==id,"retreat cooldown cannot skip guard "+id)
		# Execute the battle reward completion, including the persistent guard flag.
		main.battle_view.enemy_slot=pad.guard_slot
		main.battle_view.win_step=1 # Simulate final dismissal after reward calculation.
		main.battle_view._advance_win()
		check(GameState.flags.has("CAVE_GUARD_"+str(int(m.cave_floor))),"victory persists "+id)
		GameState.save_game()
		GameState.load_game()
		w.run_cool=0
		w._latched_pads.clear()
		w.check_world_events()
		check(GameState.map_id==pad.target,"cleared guard permits descent "+id)
	print("CAVE_ART_DEBUG_OK" if failures.is_empty() else "FAILED "+str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
