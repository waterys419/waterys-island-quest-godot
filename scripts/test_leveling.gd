extends Node
const L=preload("res://scripts/leveling_rules.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:failures.append(note);push_error(note)
func _ready()->void:call_deferred("run")
func run()->void:
	GameState.save_path="user://leveling-only.json"
	AudioManager._headless=true
	for cls in DataStore.classes.size():
		for level in range(1,40):
			GameState.new_game(cls);GameState.lv=level;GameState.heal_all()
			var mh:int=GameState.max_hp();var me:int=GameState.max_en()
			GameState.hp=1;GameState.en=0
			check(GameState.need_xp()==8+2*level*(level+1),"Threshold formula")
			check(GameState.award_xp(0,GameState.need_xp()-1)==0 and GameState.lv==level,"Below threshold")
			check(GameState.award_xp(0,1)==1 and GameState.xp==0 and GameState.lv==level+1,"Exact threshold")
			check(GameState.hp==1+GameState.max_hp()-mh and GameState.en==GameState.max_en()-me,"Only gained maxima restored")
		GameState.new_game(cls)
		var total:=0
		for level in range(1,19):total+=L.threshold(level)
		check(GameState.award_xp(0,total+7)==18 and GameState.lv==19 and GameState.xp==7,"Multi-level remainder")
		check(GameState.last_level_rewards[0].skills.size()==L.data.learning[GameState.member_role(0)].size(),"All new skills combined")
		GameState.award_xp(0,1000000)
		check(GameState.lv==40 and GameState.xp==0 and GameState.award_xp(0,10)==0,"Cap40")
	for role in L.data.growth:
		var mid:int={"waterys":1,"gamer":2,"warlock":3}.get(role,0)
		var cls:int={"mage":0,"warrior":1,"rogue":2,"priest":3}.get(role,0)
		GameState.new_game(cls);GameState.lv=18;GameState.join_waterys();GameState.join_gamersnacks();GameState.heal_all()
		if role == "warlock": GameState.recruit_warlock()
		for stat in ["hp","en","atk","def"]:
			for lv in range(1,41):
				check(L.stat(10,float(L.data.growth[role][stat]),lv)==10+int(floor(float(L.data.growth[role][stat])*(lv-1))),"Cumulative rounding "+role+stat)
		var learned:Array=GameState.member_learned_skills(mid)
		for row in L.data.learning[role]:
			check(int(row.skill) in learned and learned.count(int(row.skill))==1,"Join/eligible skill exactly once")
			check(int(row.skill) not in L.learned(role,int(row.level)-1),"Not before learning gate")
			var sk:Dictionary=DataStore.get_skill(int(row.skill))
			check(int(sk.cost)<=GameState.member_max_en(mid) and not str(sk.desc).is_empty(),"Affordable purpose")
		for gate in [5,10,15]:
			var effect:Dictionary=L.data.milestones[role][str(gate)]
			var base:Dictionary=DataStore.get_skill(int(effect.skill))
			var upgraded:Dictionary=L.effective(base,role,gate)
			check(upgraded==L.effective(upgraded,role,gate),"Milestone idempotence")
			if gate==5 or role=="warlock":check(upgraded.cost==maxi(1,int(base.cost)-1),"Signature discount")
			elif gate==10:check(upgraded.kind==5 and upgraded.target=="party","Recovery party utility")
			else:check(upgraded.target=="ally","Defence ally utility")
		GameState.member_set_hp(mid,0)
		check(GameState.award_xp(mid,1000)==0 and GameState.member_hp(mid)==0,"Fallen no XP/revive")
	# Old real schema, fractional threshold progress, all classes and companions.
	for cls in DataStore.classes.size():
		for level in [1,5,10,20,40]:
			GameState.new_game(cls);GameState.lv=level;GameState.join_waterys();GameState.join_gamersnacks()
			GameState.flags["SUNDER"]=true
			var raw:Dictionary=GameState._save_payload();raw.erase("leveling_version");raw.erase("xp_fractions")
			raw.known_skills={"0":[32]};raw.xp=3;raw.hp=0;raw.en=0
			for mid in [1,2]:
				var t:Dictionary=GameState._waterys_data() if mid==1 else GameState._gamer_data()
				var oldmax:int=int(t.base_hp)+int(int(t.gr_hp)*(level-1)/2)
				raw.members[str(mid)].hp=oldmax/2;raw.members[str(mid)].en=0;raw.members[str(mid)].xp=3
			var migrated:Dictionary=GameState._migrate_leveling(raw)
			check(GameState._apply_save_payload(raw),"Old payload loads")
			check(GameState.lv==level and GameState.hp==0 and GameState.en==0,"Migration preserves level/fallen/zero EN")
			check(GameState.flags.SUNDER and 22 in GameState.member_learned_skills(0) and 32 in GameState.member_learned_skills(0),"Story flags and known skill retained")
			check(absf(GameState.xp+float(GameState.xp_fractions[0])-(L.migrated_progress(3,level) if level<40 else 0.0))<0.00001,"Fractional XP ratio")
			for mid in [1,2]:check(GameState.member_hp(mid)==int(migrated.members[str(mid)].hp) and GameState.member_en(mid)==0,"Companion proportional migration")
			var payload:Dictionary=GameState._save_payload()
			GameState.save_game();check(GameState.load_game(),"New schema disk reload")
			var after:Dictionary=GameState._save_payload()
			for mid in ["0","1","2"]:check(absf(float(after.xp_fractions[mid])-float(payload.xp_fractions[mid]))<1e-12,"Fraction survives JSON precision")
			after.erase("xp_fractions");payload.erase("xp_fractions")
			check(after==payload,"New schema disk idempotence")
	GameState.new_game(0);GameState.join_waterys();GameState.join_gamersnacks()
	GameState.member_set_hp(1,0);GameState.ultimate_charge={0:0,1:0,2:0}
	var b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	b.begin_battle_group(["mossling"],7);b.step_confirm()
	b.foes[0].hp=0;b.foes[0].xp=36;b.foes[0].gold=7;b.foes[0].drop_pct=0
	b._after_ally()
	check(GameState.lv==3 and GameState.member_lv(2)==3 and GameState.member_lv(1)==1,"Full XP survivors only, revive after XP")
	check(GameState.member_xp(1)==0 and GameState.member_hp(1)==1,"No retroactive fallen XP")
	check(b.win_step==1 and b._victory_card.visible and b._victory_card.pages.size()==2,"Experience and gold pages")
	var gold:int=GameState.gold;var xp:int=GameState.xp
	b.step_confirm()
	check(b.active and b._victory_card.page==1,"First confirm shows gold")
	b.step_confirm()
	check(not b.active and b.win_step==2,"Last confirm returns to world")
	b._advance_win();check(GameState.gold==gold and GameState.xp==xp,"Duplicate rewards guarded")
	# Exercise each actual learned action through battle dispatch, all roles.
	for role in L.data.learning:
		var cls:int={"mage":0,"warrior":1,"rogue":2,"priest":3}.get(role,0)
		var mid:int={"waterys":1,"gamer":2,"warlock":3}.get(role,0)
		for row in L.data.learning[role]:
			GameState.new_game(cls);GameState.lv=18;GameState.join_waterys();GameState.join_gamersnacks();GameState.heal_all()
			if role == "warlock": GameState.recruit_warlock()
			b.begin_battle_group(["kingbat","bat"],254,"kingbat");b.step_confirm();b.actor_mid=mid
			for f in b.foes:f.hp=10000;f.max_hp=10000
			for ally in b.party_ids:GameState.member_set_hp(ally,1);GameState.member_set_en(ally,0)
			GameState.member_set_en(mid,GameState.member_max_en(mid))
			if role == "warlock": GameState.member_set_hp(mid,GameState.member_max_hp(mid))
			var sk:Dictionary=GameState.skill_for_member(mid,int(row.skill))
			if sk.has("energy_ratio") and sk.target=="self":GameState.member_set_en(mid,2)
			var target:=0
			if sk.target=="self":target=mid
			if sk.target=="fallen":target=2;GameState.member_set_hp(2,0)
			var before:Dictionary=b._charge_snapshot()
			b._execute_skill(sk,target)
			check(b._charge_changed(before),"Actual useful effect "+str(sk.name))
			check(GameState.member_en(mid)>=0 and GameState.member_en(mid)<=GameState.member_max_en(mid),"EN remains bounded "+str(sk.name))
			check(b.bstate=="msg","Action returns to flow "+str(sk.name))
	# UI routes, milestone costs, invalid target preservation and card bounds.
	GameState.new_game(0);GameState.lv=18;GameState.join_waterys();GameState.heal_all()
	b.begin_battle_group(["kingbat"],254,"kingbat");b.step_confirm()
	var energy:int=GameState.en
	var signature:Dictionary=GameState.skill_for_member(0,3)
	b._execute_skill(signature,0)
	check(GameState.en==energy-int(signature.cost),"Effective menu skill charged discount once")
	b._begin_skill_action(GameState.skill_for_member(0,1002))
	check(b.bstate=="target" and b.target_ids==[0,1],"Level15 defence selects ally")
	b._execute_skill(GameState.skill_for_member(0,1002),1)
	check(b.guard_by.get(1,0)==1,"Ally receives guard")
	GameState.member_set_hp(1,0);energy=GameState.en
	b._execute_skill(GameState.skill_for_member(0,1002),1)
	check(GameState.en==energy,"Invalid target retains EN")
	GameState.member_set_en(0,GameState.max_en());GameState.hp=1
	GameState.cast_field_skill(0,2,0)
	check(GameState.member_hp(1)==0,"Party field recovery cannot revive")
	var menu=load("res://scripts/start_menu.gd").new();add_child(menu);menu.set_process(false);menu.open_menu()
	menu._mode="magic_skill";menu._skill_sel=GameState.member_learned_skills(0).size()-1;menu._refresh()
	check(menu._sub_rows[5].text.contains("Ice Crown"),"Last learned skill visible in scrolling field menu")
	menu._mode="status";menu._refresh()
	check(menu._status_detail.visible and menu._status_detail.next_skill.is_empty(),"Status shows completion without overflowing names")
	menu.free()
	GameState.new_game(0);GameState.xp=11
	b.begin_battle_group(["mossling"],7);b.step_confirm();b.foes[0].hp=0;b._after_ally()
	await get_tree().process_frame
	check(b._victory_card.size==Vector2(368,200) and b._victory_card.position==Vector2(8,8),"Victory card stays inside 384x216 viewport")
	check(b._victory_card.page==0,"A new fight starts on page one")
	b.free()
	print("LEVELING_OK checks=%d"%checks if failures.is_empty() else str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
