extends Node
func _ready() -> void: call_deferred("run")
func run() -> void:
	# Pin the non-crit baseline; dedicated crit fixtures cover chance/damage.
	for skill in DataStore.skills.values():
		if int(skill.get("kind",0)) in [0,3,7]: skill["crit_chance"] = 0.0
	AudioManager._headless=true
	var b=load("res://scripts/battle_view.gd").new()
	add_child(b)
	b.set_process(false)
	GameState.save_path="user://balance-isolated.json"
	var respond := not ("--ignore-warning" in OS.get_cmdline_user_args())
	var result: Array=[]
	for cls in DataStore.classes.size():
		for level in [1,3,4,5]:
			for old in [true,false]:
				var wins:=0
				var rounds:=0
				for trial in range(40):
					seed(1000+trial)
					GameState.new_game(cls)
					GameState.lv=level
					GameState.hp=GameState.max_hp()
					GameState.join_waterys(level)
					if level>=4: GameState.give_gear(6)
					GameState.inv[1]=3
					b.begin_battle_group(["kingbat","bat"],254,"kingbat")
					if old: b.foes[0]["key"]="baseline_kingbat"
					for turn in range(80):
						b.b_turn=turn
						b.guard_by.clear()
						for mid in b.party_ids:
							if not GameState.member_alive(mid) or b._consume_mesmerize(mid):continue
							b.actor_mid=mid
							var target:=0
							for fi in range(1,b.foes.size()):
								if b.foes[fi].hp>0: target=fi; break
							if respond and not old and turn%4==2 and b.foes[0].hp>0:
								b.guard_by[mid]=1
								continue
							if GameState.member_hp(mid)<GameState.member_max_hp(mid)/2 and GameState.inv.get(1,0)>0:
								b._execute_item(1,mid)
							else: b._damage_foe(target,0,false)
						if b._all_foes_dead():
							wins+=1
							rounds+=turn+1
							break
						var fi:=0
						while fi<b.foes.size():
							if b.foes[fi].hp>0 and not b.foes[fi].erase("skip"):
								b.enemy_turn_pos=fi
								b._enemy_act()
							fi+=1
						if b._all_party_down(): break
				result.append({"respond":respond,"class":cls,"level":level,"old":old,"wins":wins,"trials":40,"mean_winning_rounds":float(rounds)/maxi(1,wins)})
	print("BALANCE ",JSON.stringify(result))
	get_tree().quit()
