extends Node
var failures: Array[String]=[]
func check(ok:bool,note:String)->void:
	if not ok: failures.append(note); push_error(note)
func _ready()->void: call_deferred("run")
func run()->void:
	AudioManager._headless=true
	GameState.save_path="user://kingbat-pattern-test.json"
	GameState.new_game(0)
	GameState.lv=4
	GameState.hp=GameState.max_hp()
	GameState.join_waterys(4)
	var b=load("res://scripts/battle_view.gd").new()
	add_child(b)
	b.set_process(false)
	b.begin_battle_group(["kingbat","bat"],254,"kingbat")
	b.enemy_turn_pos=0
	b.b_turn=1
	var before:=GameState.hp
	b._enemy_act()
	check(b.msg2.contains("Guard") and b.msg2.contains("next turn"),"clear warning")
	check(GameState.hp==before,"warning itself causes no damage")
	# The normal turn transition grants player turns between warning and impact.
	b._end_round()
	check(b.b_turn==2 and b.bstate=="menu","player response turn before shriek")
	var damage: Array[int]=[]
	for guarded in [false,true]:
		for mid in b.party_ids:
			GameState.member_set_hp(mid,GameState.member_max_hp(mid))
			b.guard_by[mid]=1 if guarded else 0
		seed(99)
		b.enemy_turn_pos=0
		b._enemy_act()
		var loss:=0
		for mid in b.party_ids: loss+=GameState.member_max_hp(mid)-GameState.member_hp(mid)
		damage.append(loss)
		check(b.msg1.contains("Sonic Shriek"),"signature impact")
	check(damage[1]<damage[0] and damage[1]>0,"Guard mitigates party blast")
	b.b_turn=3
	for i in range(4): b._enemy_act()
	check(b.foes.size()==3,"two live helper cap plus King Bat")
	b.foes[1].hp=0
	b._enemy_act()
	check(b.foes.size()==3 and b.foes[1].hp>0,"dead helper slot reused")
	# Existing seagull boss still summons on its own third-turn schedule.
	b.begin_battle_group(["captain","gull"],254,"captain")
	b.b_turn=2
	b.enemy_turn_pos=0
	b._enemy_act()
	check(b.foes.size()==3 and b.foes[2].key=="gull","seagull summon unchanged")
	test_vampire(b)
	print("SHRIEK_DAMAGE unguarded=",damage[0]," guarded=",damage[1])
	print("KING_BAT_PATTERN_OK" if failures.is_empty() else str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func test_vampire(b: BattleView) -> void:
	GameState.heal_all()
	GameState.map_id = "cave_d_b3"
	var spawn: Array = DataStore.get_map(GameState.map_id).spawn_px
	GameState.px = spawn[0]
	GameState.py = spawn[1]
	check(GameState.save_game(), "Save inside the grotto")
	GameState.map_id = "town_a"
	check(GameState.load_game() and GameState.map_id == "cave_d_b3" and not GameState.flags.has("KINGBAT"), "Reload before the fight")
	check(GameState.px == spawn[0] and GameState.py == spawn[1], "Grotto checkpoint coordinates")
	b.begin_battle_group(["kingbat","bat"],254,"kingbat")
	b.step_confirm()
	var boss: Dictionary = b.foes[0]
	boss.hp = 42
	boss.def = 999
	b._damage_foe(0,0,false)
	check(boss.hp == 41 and not boss.get("vampire",false), "Still a bat above 40 HP")
	b._damage_foe(0,0,false)
	check(boss.hp == 40 and boss.get("vampire",false), "Human at exactly 40 HP")
	boss.def = 2
	b._after_ally()
	check(b.bstate == "msg" and "vampire" in b.msg1 and b.b_after == "after_ally", "One transformation before next ally")
	check(b.KingBat.frame(boss,false) == AssetStore.get_v2_battle_foe_frame("kingbat"), "Reveal starts on bat")
	b._process(0.4)
	check(b.KingBat.frame(boss,false).region.position.x == 240, "Cape closes inside the swarm")
	b._process(0.5)
	check(b.KingBat.frame(boss,false).region.position.x == 0 and b.KingBat.frame(boss,true).region.position.x == 160, "Lord idle and hit frames")
	b.step_confirm()
	check(b.actor_mid == 1 and b.bstate == "menu" and b.foes[1].hp == 11, "Ally turn and helper preserved")
	b.enemy_turn_pos = 0
	b.b_turn = 0
	seed(99)
	var hp := GameState.hp + GameState.member_hp(1)
	b._enemy_act()
	var loss := hp - GameState.hp - GameState.member_hp(1)
	check(b.KingBat.frame(boss,false).region.position.x == 80, "Bite uses lunge")
	check("Bite" in b.msg1 and loss > 0 and boss.hp == 40 + mini(3,loss/2), "Bite heals half actual loss up to three")
	check(boss.get("vampire",false), "Healing cannot undo transformation")
	b.b_turn = 3
	b._enemy_act()
	check("Cape" in b.msg1 and b.foes.size() == 2, "Cape replaces summoning")
	seed(51)
	var reduced := int(b._damage_foe(0,0,false).dmg)
	seed(51)
	var regular := int(b._damage_foe(0,0,false).dmg)
	check(reduced == maxi(1,regular-3) and reduced < regular, "Cape absorbs up to three once")
	b._after_ally()
	check(not "vampire" in b.msg1, "No second transformation")
	GameState.heal_all()
	b.begin_battle_group(["kingbat"],254,"kingbat")
	b.step_confirm()
	var hit := b._damage_foe(0,999,false)
	check(hit.dmg == 60 and not hit.killed and b.foes[0].hp == 40, "Overkill cannot skip human form")
	b._after_ally()
	b.step_confirm()
	check(b._damage_foe(0,999,false).killed, "Human can be defeated")
	GameState.ultimate_charge[0] = 100
	b.begin_battle_group(["kingbat"],254,"kingbat")
	b.step_confirm()
	b.foes[0].hp = 41
	b._execute_ultimate(0,1.6)
	check(b.foes[0].get("vampire",false) and b.ultimate_last_result.damage == 1, "Ultimate respects phase boundary")
	b.begin_battle_group(["kingbat"],254,"kingbat")
	b.step_confirm()
	b.foes[0].hp = 41
	b.counter_by[0] = 2.0
	seed(99)
	b._hurt_member(b.foes[0],0,1)
	b._enemy_after()
	check(b.foes[0].get("vampire",false) and b.b_after == "next_enemy", "Counter transforms on enemy turn")
	b.begin_battle_group(["kingbat"],254,"kingbat")
	check(b.foes[0].hp == 100 and not b.foes[0].get("vampire",false), "Fresh fight starts as bat")
	b.step_confirm()
	b.b_turn = 1
	b.enemy_turn_pos = 0
	b._enemy_act()
	check("Guard" in b.msg2, "Telegraph before form change")
	b.step_confirm()
	b.foes[0].hp = 41
	SettingsManager.attack_timing = "normal"
	b._queue_skill(DataStore.get_skill(0),0)
	check(b.bstate == "timing", "Normal QTE starts")
	b.advance_attack_timing(2.0)
	check(b.foes[0].hp == 40 and b.b_after == "after_ally", "Timing resolves into threshold")
	b.step_confirm()
	check("vampire" in b.msg1, "Timing resumes through reveal")
	b.step_confirm()
	b.guard_by[1] = 1
	b._after_ally()
	check("Sonic Shriek" in b.msg1 and b.b_turn == 2, "Telegraphed attack still lands")
	var box := DialogueBox.new()
	add_child(box)
	box.start_scenes(["kingbat_after"])
	box.advance()
	box.advance()
	check(box._portrait.visible and box._portrait.texture != null and box._body_lbl.position.x >= box._portrait.get_rect().end.x, "Portrait clears text")
	box.start_dynamic("Tuck", ["Thanks!"])
	check(not box._portrait.visible and box._body_lbl.size.x == 300, "Next speaker restores full width")
	box.free()
