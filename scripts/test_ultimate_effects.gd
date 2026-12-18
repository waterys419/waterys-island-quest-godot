extends Node
const Effects=preload("res://scripts/ultimate_effects.gd")
const Charge=preload("res://scripts/ultimate_charge.gd")
const Rules=preload("res://scripts/combat_rules.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:failures.append(note);push_error(note)
func _ready()->void:call_deferred("run")
func run()->void:
	GameState.save_path="user://ultimate-effects.json"
	check(Effects.damage(6,3,1,1.5,1.0,false,0,false,1,999)==13,"Deterministic base after defence")
	check(Effects.damage(6,3,1,1.5,1.6,true,0,false,1,999)==32,"Weakness and timing stack after base scale")
	check(Effects.damage(99,99,0,3,1.6,true,4,true,10,100,100)==20,"Boss cap after every multiplier")
	check(Effects.damage(99,99,0,3,1.6,true,4,true,10,7,100,0.2,5)==2,"Script HP floor preserved")
	check(Effects.strikes(20,3)==[7,7,6],"Three strikes share one aggregate cap")
	for guard in [0,1,2]:
		seed(77);var regular:Dictionary=Rules.enemy_hit(30,0,0,0,0,false,guard,false)
		seed(77);var protected:Dictionary=Rules.enemy_hit(30,0,0,0,0,false,guard,false,0.25)
		check(protected.damage==(ceili(regular.damage*0.75) if guard==0 else regular.damage),"Protection never stacks with Guard/dodge")
	var b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	for role in Charge.data.abilities:
		var cls:int={"mage":0,"warrior":1,"rogue":2,"priest":3}.get(role,0)
		GameState.new_game(cls);GameState.join_waterys();GameState.join_gamersnacks()
		if role=="warlock":GameState.recruit_warlock()
		var mid:int={"waterys":1,"gamer":2,"warlock":3}.get(role,0)
		GameState.ultimate_charge[mid]=100
		b.begin_battle_group(["mossling","bat"],2);b.step_confirm();b.actor_mid=mid
		for f in b.foes:f.hp=1000;f.max_hp=1000;f.def=1
		for member in b.party_ids:GameState.member_set_hp(member,1);GameState.member_set_en(member,0)
		var charge_rng:int=b._crit_random.state
		check(b._execute_ultimate(0,1.0),"Miss still executes "+role)
		check(b._crit_random.state==charge_rng,"Ultimate never rolls crit "+role)
		check(GameState.ultimate_charge[mid]==0 and b.ultimate_ledger.pending.is_empty(),"Spends once, no self-charge "+role)
		if role=="priest":
			check(b.foes[0].hp==1000 and GameState.member_hp(0)==1+roundi(GameState.member_max_hp(0)*0.35),"Priest base heal, no damage")
		else:check(b.ultimate_last_result.damage>0,"Damaging effect "+role)
		if role in ["mage","waterys","warlock"]:check(b.foes[1].hp<1000,"AoE reaches both targets "+role)
		else:check(b.foes[1].hp==1000,"Single/party effect leaves other foe "+role)
		if role=="rogue":check(b.ultimate_last_result.strikes[0].size()==3 and b.foes[0].weak==2,"Rogue three hits and weaken")
		if role=="waterys":check(GameState.member_hp(0)==1+roundi(GameState.member_max_hp(0)*0.2),"Waterys fixed healing")
		if role=="gamer":check(GameState.member_en(2)==0 and GameState.member_en(0)==roundi(GameState.member_max_en(0)*0.25),"Munchy restores others' EN only")
		if role in ["warrior","priest"]:
			check(b.ultimate_protection==0.25 and b.ultimate_protection_rounds==1,"Party protection "+role)
			b._end_round();check(b.ultimate_protection_rounds==0,"Protection expires after enemy round")
		b.ultimate_ledger.bank[mid]=100
		check(not b._execute_ultimate(0),"Even replenished meter cannot repeat this battle "+role)
	# Boss phases and no spillover; all strikes together must remain <= phase cap.
	for level in [1,6,40]:
		GameState.new_game(2);GameState.lv=level;GameState.heal_all();GameState.ultimate_charge[0]=100
		b.begin_battle_group(["kingbat","bat"],254,"kingbat");b.step_confirm()
		var hp:int=b.foes[0].hp
		b._execute_ultimate(0,1.6)
		check(hp-int(b.foes[0].hp)<=int(hp*0.2) and b.foes[0].hp>0,"Boss still shows mechanics level %d"%level)
		print("ULT_BALANCE rogue level=%d boss_hp=%d damage=%d"%[level,hp,b.ultimate_last_result.damage])
	GameState.new_game(0);GameState.ultimate_charge[0]=100
	b.begin_battle_group(["vp_frostbyte"],254,"exec");b.step_confirm();b.foes[0].hp=1
	check(b._execute_ultimate(0,1.6) and b.b_after=="exec_transform","Ultimate kill preserves transform script")
	b.step_confirm()
	check(b.foes[0].key=="frostbyte_ex" and b.foes[0].hp==b.foes[0].max_hp,"No damage spills into next phase")
	check(b.foes[0].phase_max_hp==b.foes[0].max_hp,"New phase owns fresh immutable cap basis")
	GameState.new_game(3);GameState.join_waterys();GameState.ultimate_charge[0]=100
	b.begin_battle_group(["mossling"],2);b.step_confirm();GameState.member_set_hp(0,1);GameState.member_set_hp(1,0)
	b._execute_ultimate(-1,1.6)
	check(GameState.member_hp(0)==1+roundi(GameState.member_max_hp(0)*0.5) and GameState.member_hp(1)==0,"Perfect Priest heal, no resurrection")
	GameState.new_game(1);GameState.ultimate_charge[0]=100
	b.begin_battle_group(["mossling"],2);b.step_confirm()
	check(not b._execute_ultimate(99) and GameState.ultimate_charge[0]==100,"Invalid target retains meter")
	b.free()
	print("ULTIMATE_EFFECTS_OK checks=%d"%checks if failures.is_empty() else str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
