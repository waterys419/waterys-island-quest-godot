extends Node
## Bounded deterministic policy measurements, not player/time or balance acceptance.
var b
var rows:Array=[]
var failures:Array=[]
func _ready()->void:call_deferred("run")
func fight(keys:Array, boss:String, grade:float, revealed:bool)->Dictionary:
	b.begin_battle_group(keys,254 if not boss.is_empty() else 7,boss);b.step_confirm()
	b._crit_random.seed=177
	for foe in b.foes:foe.weakness_revealed=revealed
	var shortages:=0;var dead_members:Array=[];var rounds:=0
	for turn in range(60):
		rounds=turn+1
		for mid in b.party_ids:
			if not GameState.member_alive(mid):continue
			if b.bstate=="win":break
			b.actor_mid=mid;b._attack_multiplier=grade;b._attack_grade=""
			var target:=0
			for i in range(b.foes.size()-1,-1,-1):
				if int(b.foes[i].hp)>0:target=i;break
			if b.ultimate_ledger.can_spend(mid):
				b._execute_ultimate(target,grade)
			elif boss=="kingbat" and int(b.foes[0].hp)>0 and b.b_turn%4==2:
				b.guard_by[mid]=1
			else:
				var chosen:Dictionary={};var recipient:int=mid
				for ally in b.party_ids:
					if not GameState.member_alive(ally) or GameState.member_hp(ally)*2>=GameState.member_max_hp(ally):continue
					for sid in GameState.member_learned_skills(mid):
						var sk:Dictionary=GameState.skill_for_member(mid,sid)
						if int(sk.get("kind",0)) in [1,5,8] and int(sk.cost)<=GameState.member_en(mid) and (int(sk.kind)!=8 or ally==mid):chosen=sk;recipient=ally;break
					if not chosen.is_empty():break
				if chosen.is_empty():
					var score:=-1.0
					for sid in GameState.member_learned_skills(mid):
						var sk:Dictionary=GameState.skill_for_member(mid,sid)
						if int(sk.get("kind",0)) not in [0,3,7]:continue
						if int(sk.get("hp_cost",0)) >= GameState.member_hp(mid):continue
						if int(sk.cost)>GameState.member_en(mid):shortages+=1;continue
						var value:=float(sk.get("pow",0))+GameState.member_atk(mid)
						if int(sk.kind)==7:value*=1.4
						if revealed and b.CombatRules.hits_weakness(sk.get("element","neutral"),DataStore.get_enemy(b.foes[target].key).get("weak_to","neutral")):value*=1.5
						if value>score:score=value;chosen=sk;recipient=target
				if chosen.is_empty():
					b._attack_multiplier=1.5 if grade==1.6 else grade
					b._damage_foe(target,0,false);b._after_ally()
				else:
					b._attack_multiplier=1.5 if grade==1.6 and int(chosen.get("qte_buttons",1))==1 else grade
					b._execute_skill(chosen,recipient)
			if b.b_after=="exec_transform":b.step_confirm()
			if b._all_foes_dead() or b.bstate=="win":break
		if b._all_foes_dead() or b.bstate=="win":
			if b.win_step==0: b._advance_win()
			for i in b._victory_card.pages.size(): b.step_confirm()
			return {"win":true,"rounds":rounds,"dead":dead_members.size(),"unaffordable_options":shortages}
		var fi:=0
		while fi<b.foes.size() and not b._all_party_down():
			if int(b.foes[fi].hp)>0:b.enemy_turn_pos=fi;b._enemy_act()
			fi+=1
		for mid in b.party_ids:
			if not GameState.member_alive(mid) and mid not in dead_members:dead_members.append(mid)
		if b._all_party_down():break
		b._end_round()
	b._settle_ultimate_charge(false)
	return {"win":false,"rounds":rounds,"dead":dead_members.size(),"unaffordable_options":shortages}
func run()->void:
	GameState.save_path="user://leveling-balance.json";AudioManager._headless=true
	for sk in DataStore.skills.values():sk.crit_chance=0.0 # Fixed noncritical baseline.
	b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	for cls in DataStore.classes.size():
		for party in [false,true]:
			for level in [1,4,10,20]:
				for grade in [1.0,1.25,1.6]:
					for full in [false,true]:
						for revealed in [false,true]:
							seed(500+cls)
							GameState.new_game(cls);GameState.lv=level
							if party:GameState.join_waterys();GameState.join_gamersnacks()
							GameState.heal_all()
							for mid in GameState.active_party_ids():GameState.ultimate_charge[mid]=100 if full else 0
							var key:String={1:"mossling",4:"kingbat",10:"vp_frostbyte",20:"founder_frost"}[level]
							var boss:String={1:"",4:"kingbat",10:"exec",20:"founder"}[level]
							var result:=fight([key,"bat"] if level==4 else [key],boss,grade,revealed)
							result.merge({"class":cls,"party":party,"level":level,"timing":grade,"full_ult":full,"revealed":revealed,"foe":key})
							rows.append(result)
	# No repeats, no inn, no free refill: every placement across four grotto floors.
	for cls in DataStore.classes.size():
		for grade in [1.0,1.25,1.6]:
			seed(81);GameState.new_game(cls);GameState.join_waterys()
			var completed:=0;var total_rounds:=0;var downs:=0;var shortages:=0;var lost:=false
			for map_id in ["cave_d","cave_d_b2","cave_d_b3","cave_d_b4"]:
				if lost:break
				var map:Dictionary=DataStore.get_map(map_id)
				for encounter in map.get("foes",[])+map.get("bosses",[]):
					var result:=fight(encounter.get("group",[encounter.enemy]),str(encounter.get("id","")),grade,false)
					total_rounds+=int(result.rounds);downs+=int(result.dead);shortages+=int(result.unaffordable_options)
					if not result.win:lost=true;break
					completed+=1
			print("LEVELING_DRAIN ",JSON.stringify({"class":cls,"timing":grade,"fights_won":completed,"wiped":lost,"downs":downs,"rounds":total_rounds,"level":GameState.lv,"xp":GameState.xp,"hp":GameState.hp,"en":GameState.en,"unaffordable_options":shortages}))
	print("LEVELING_MATRIX ",JSON.stringify(rows))
	b.free();print("LEVELING_BALANCE_OK cases=%d"%rows.size());get_tree().quit()
