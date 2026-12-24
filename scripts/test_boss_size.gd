extends Node
## Measure the opaque sprite inside the actual destination rectangle, not its padded atlas tile.
var checks := 0
var failures := 0
var b: BattleView
var party_height := 0.0
var calls := 0

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BOSS_SIZE " + note)

func _ready() -> void:
	call_deferred("run")

func check_frame(tex: Texture2D, classic: bool, label: String) -> void:
	var used := tex.get_image().get_used_rect()
	var pose := b.boss_body(0,classic)
	var rect := b.BossPose.frame_rect(tex,pose)
	var ratio := rect.size/tex.get_size()
	var visible := Rect2(rect.position+Vector2(used.position)*ratio,Vector2(used.size)*ratio)
	var party := 64.0 if classic else party_height
	check(visible.size.y>=party*1.6-0.5,"%s height %.2f vs %.2f"%[label,visible.size.y,party])
	check(Rect2(0,0,768,432).encloses(visible),label+" on screen")
	check(visible.get_center().distance_to(b.foe_point(0,classic,true)*2)<2,label+" attack origin")
	check(visible.get_center().distance_to(b.foe_point(0,classic,false)*2)<2,label+" spell impact")
	var occupied := [Rect2(20,248,728,104)] # Four-line message.
	for panel in [b.COMMANDS,b.LIST,b.STRIP]:
		occupied.append(Rect2(panel.position*2,panel.size*2))
	match b.foes[0].key:
		"tidebinder": occupied.append(Rect2(14,10,368,40))
		"quality_assurance","the_patch_notes": occupied.append(Rect2(12,2,356,56))
		"old_mossback","clockwork_concierge","overdue_librarian": occupied.append(Rect2(16,12,300,26))
	for entry in b._enemy_bars.entries.values():
		occupied.append(entry.box)
	for box in occupied:
		check(not visible.intersects(box),label+" clears "+str(box))
	check(visible.end.y+(4 if classic else 2)<238,label+" clears menu at bottom of bob")
	for bob in [-4,4]:
		var arrow := b.BossPose.arrow(pose,bob)
		check(not arrow.intersects(b._enemy_bars.entries[0].box),label+" arrow clears HP")
		check(arrow.end.y<=pose.position.y and arrow.position.y>=0,label+" arrow above sprite")

func check_boss(key: String) -> void:
	var group := [key]
	if key=="captain": group.append_array(["gull","gull"])
	if key=="kingbat": group.append_array(["bat","bat"])
	if key=="old_mossback": group.append_array(["cold_spike","cold_spike"])
	if key=="vp_frostbyte": group.append_array(["secbot","secbot"])
	b.begin_battle_group(group,254,key)
	b.step_confirm()
	for form in (2 if key in ["kingbat","tidebinder"] else 1):
		if form and key=="kingbat":
			b.foes[0].hp=40
			b.foes[0].vampire=true
			b.foes[0].reveal=true
			b._reveal_king("after_ally")
			b.foes[0].swirl=0.0
		if form and key=="tidebinder": b.tidebinder_era=2
		for classic in [false,true]:
			b.force_classic=classic
			b._refresh_ui()
			for hit in [false,true]:
				var tex := b.KingBat.frame(b.foes[0],hit) if key=="kingbat" and form else BattleStage.foe_frame(key,hit,b.tidebinder_era)
				var label := "%s form %d hit %s classic %s"%[key,form,hit,classic]
				check_frame(tex,classic,label)
			b._start_enemy_motion("enemy_sonic_shriek",0,[0])
			for phase in [-0.9,-0.5,0.0,0.5]:
				b.motion.phase=phase
				var pose := b.boss_body(0,classic)
				pose.position+=b.motion.offset(pose.get_center()/2,Vector2(100,80))*2
				check(pose.position.y>=b._enemy_bars.entries[0].box.end.y and pose.end.y<238,key+" animation clears HUD")
			b.motion=null
		if key=="kingbat":
			for turn in [1,2]:
				b.enemy_turn_pos=0
				b.b_turn=turn
				b._enemy_act()
				check(b.msg1.begins_with(b._enemy_bars.entries[0].title+" "),"Telegraph and hit use the current form")
				if turn==1: check("Guard" in b.msg2,"Shriek warning retained")
				b.motion=null
				GameState.heal_all()

func check_exit() -> void:
	var main: MainController = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.set_process(false)
	AudioManager.sfx_requested.connect(func(key):
		if key=="enemy_roost": calls+=1)
	for style in ["v2","classic"]:
		SettingsManager.art_style=style
		GameState.flags.erase("KINGBAT")
		main.enter_world("cave_d_b4",Vector2(488,83))
		main._begin_boss_from_map("kingbat")
		var battle := main.battle_view
		for foe in battle.foes: foe.hp=0
		battle._advance_win()
		for i in 20:
			if not battle.active: break
			battle.step_confirm()
		var w := main.world_view
		check(not battle.active and main.dialogue_box.active and w.king_bat_bowing,"Victory leads to bow")
		check(w.king_exit_time<0 and GameState.flags.has("KINGBAT"),"Flag saved before exit")
		var before := calls
		for i in 30: main.dialogue_box.advance()
		check(w.paused and not w.king_bat_bowing and w.king_exit_time==0,"Exactly one exit after speech")
		var flags := GameState.flags.duplicate()
		for i in 20:
			main.dialogue_box.advance()
			main._advance_king_exit(0.1)
			check(w.paused and w.king_exit_time>0,"Extra confirms cannot cancel flight")
		check(calls==before+1,"Single flap sound")
		var start := w.king_exit_start
		var king := BattleView.KingBat
		check(king.exit_position(start,king.CIRCLE_START).distance_to(king.exit_position(start,king.FLY_AWAY))<0.01,"Complete circle")
		check(king.exit_position(start,king.EXIT_DURATION).x>400,"Bat clears viewport")
		main._advance_king_exit(1.0)
		check(not w.paused and w.king_exit_time<0 and main.mode==main.Mode.WORLD,"Control resumes")
		check(GameState.flags==flags and not main.dialogue_box.active,"Story state preserved")
	main.free()

func run() -> void:
	GameState.save_path="user://boss-size.json"
	GameState.new_game(0,false)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	SettingsManager.battle_animation="heavy"
	SettingsManager.art_style="v2"
	b=BattleView.new()
	add_child(b)
	b.set_process(false)
	for role in ["warrior","mage","rogue","priest","waterys","gamer","warlock"]:
		var tex:=AssetStore.get_v2_char_frame(role,3,0,false)
		if role=="waterys": tex=AssetStore.get_v2_waterys_battle_frame(false)
		if role=="warlock": tex=AssetStore.warlock_battle_frame(-1)
		party_height=maxf(party_height,tex.get_image().get_used_rect().size.y*128.0/tex.get_height())
	print("Party height ",party_height)
	var count:=0
	for key in DataStore.enemies:
		if not DataStore.get_enemy(key).get("no_run",false):continue
		count+=1
		check_boss(key)
	check(count==25,"Boss roster")
	b.free()
	check_exit()
	print("BOSS_SIZE checks=%d failures=%d"%[checks,failures])
	get_tree().quit(int(failures>0))
