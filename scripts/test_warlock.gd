extends Node
## Real character and battle dispatch, without the practice room's unlimited EN.
var b: BattleView
var failures := 0
var checks := 0
const MID := 3

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func setup(level: int, count := 1, cls := -1) -> void:
	var companion := cls < 0
	GameState.new_game(0 if companion else cls,false)
	GameState.lv = level
	if companion: GameState.recruit_warlock()
	GameState.heal_all()
	var enemies := []
	for i in range(count): enemies.append("mossling")
	b.begin_battle_group(enemies,7)
	b.step_confirm()
	b.actor_mid = MID if companion else 0
	b._crit_random.seed = 4321
	for foe in b.foes:
		foe.hp = 10000
		foe.max_hp = 10000
		foe.def = level/3

func cast(id: int) -> void:
	var sk := GameState.skill_for_member(MID, id)
	sk.crit_chance = 0.0
	b._execute_skill(sk, MID if sk.target=="self" else 0)

func verify() -> void:
	GameState.new_game(0,false)
	GameState.lv = 18
	GameState.join_waterys()
	GameState.join_gamersnacks()
	check(GameState.active_party_ids()==[0,1,2] and not GameState.warlock_joined(),"Story locked")
	GameState.recruit_warlock()
	check(GameState.active_party_ids()==[0,1,3] and GameState.member_name(3)=="Morrow","Recruit")
	GameState.member_set_hp(MID,12)
	GameState.ultimate_charge[MID] = 67
	GameState.recruit_warlock()
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(GameState._save_payload()))
	GameState.new_game(1,false)
	check(GameState._apply_save_payload(snapshot) and GameState.active_party_ids()==[0,1,3],"Save recruitment")
	check(GameState.member_hp(MID)==12 and GameState.ultimate_charge[MID]==67 and GameState.member_lv(2)==18,"Independent state")
	var known := GameState.member_learned_skills(MID)
	check(known.size()==12 and GameState.member_role(MID)=="warlock","Complete kit")
	for id in range(1100,1112):
		var s := DataStore.get_skill(id)
		check(known.count(id)==1 and int(s.id)==id and s.element=="shadow" and not s.field,"Skill %d"%id)
		check(DataStore.skills.values().filter(func(other):return other.name==s.name).size()==1,"Unique "+s.name)
		check(s.target in ["foe","self","all"] and s.cost>=0 and int(s.qte_buttons) in [1,2,3],"Valid "+s.name)
		if id!=1108:
			var hashes := {}
			for pose in range(3):
				var pic := BattleView.BattleMotion.Warlock.sprite(id-1100,pose,48)
				check(pic.get_used_rect().has_area(),"Empty summon")
				hashes[hash(pic.get_data())] = true
			check(hashes.size()==3,"Three poses "+s.name)
	var poses := {}
	for pose in range(3):
		var frame := BattleView.BattleMotion.Warlock.sprite(12,pose,48)
		poses[hash(frame.get_data())] = true
		check(frame.get_used_rect().has_area(),"Lucifer sprite")
	check(poses.size()==3,"Lucifer arrives, acts and leaves")
	check(b.UltimateCharge.data.abilities.warlock.name=="Lucifer's Fire","Ultimate")
	setup(18,3)
	check(b.ultimate_role()=="warlock" and b._category_entries(b.MAGIC_CODE).size()==12,"Magic submenu")
	GameState.member_set_en(MID,0)
	GameState.member_set_hp(MID,5)
	check(b._unavailable(1108)=="Low HP","HP warning")
	cast(1108)
	check(GameState.member_hp(MID)==5 and GameState.member_en(MID)==0 and b.b_after=="menu","Never pay lethal price")
	GameState.member_set_hp(MID,30)
	cast(1108)
	check(GameState.member_hp(MID)==25 and GameState.member_en(MID)==8,"Pact")
	cast(1102)
	check(GameState.member_hp(MID)==22 and GameState.member_en(MID)==12 and b.foes[0].en==4,"Hound drains")
	cast(1106)
	check(GameState.member_hp(MID)>22,"Leech")
	GameState.heal_all()
	cast(1104)
	for f in b.foes: check(f.weak==1 and f.hp<10000,"Wail weakens all")
	cast(1107)
	check(b.foes[0].get("skip")=="Hold","Grip holds")
	b._start_enemy_phase()
	check(not b.foes[0].has("skip") and b.b_after=="next_enemy" and b.msg2=="Misses one turn.","Hold expires")
	for id in [1101,1111]:
		var sk := GameState.skill_for_member(MID,id)
		sk.chance = 1.0
		b._execute_skill(sk,0)
		check(b.foes[0].get("skip")==sk.control,"Control "+sk.name)
		b.foes[0].erase("skip")
		b.foes[0].no_run = true
		b._execute_skill(sk,0)
		check(not b.foes[0].has("skip"),"Boss resists")
		b.foes[0].no_run = false
	setup(18)
	cast(1109)
	cast(1108)
	check(b.ritual_by.has(MID),"Pact does not spend ritual")
	cast(1100)
	var twice := 10000-int(b.foes[0].hp)
	cast(1100)
	var once := 10000-int(b.foes[0].hp)-twice
	check(absi(twice-2*once)<=4 and not b.ritual_by.has(MID),"Two strikes once")
	cast(1109)
	b.ultimate_ledger.bank[MID]=100
	b.foes[0].no_run=true
	b.foes[0].phase_max_hp=100
	check(b._execute_ultimate(-1) and b.ultimate_last_result.damage==20 and b.ultimate_last_result.strikes[0].size()==2,"Ritual respects boss cap")
	setup(18,3)
	cast(1110)
	check(GameState.member_hp(MID)==GameState.member_max_hp(MID)-8 and b.foes.all(func(f):return f.hp<10000),"Rain pays once")
	cast(1109)
	setup(18)
	cast(1105)
	var swarm := 10000-int(b.foes[0].hp)
	# At level 18, four 32% hits for 10 or 11 each, never four full attacks.
	check(swarm >= 40 and swarm <= 44,"Four scaled bites")
	setup(18)
	b.foes[0].key = "clockwork_concierge"
	b.concierge_pylons = 3
	b.concierge_era = 0
	cast(1105)
	check(b.concierge_pylons == 2 and b.foes[0].hp==10000,"One pylon per command")
	cast(1109)
	setup(1)
	check(b.ritual_by.is_empty() and GameState.member_learned_skills(MID).size()==4,"No ritual carry or early unlocks")

func _ready() -> void:
	AudioManager._headless = true
	SettingsManager.battle_animation = "off"
	b = BattleView.new()
	add_child(b)
	b.set_process(false)
	verify()
	if "--sim" in OS.get_cmdline_user_args(): simulate()
	print("WARLOCK checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

# Equal gear, normal timing. High HP keeps the target count fixed over five rounds.
# One incoming attack per round, allowing blind spots in glass-cannon builds to show.
func simulate() -> void:
	for level in [1,6,12,18,30,40]:
		for cls in DataStore.classes.size():
			for count in [1,3]:
				var dealt := 0
				var hp_left := 0
				var survived := 0
				for trial in range(16):
					setup(level,count,cls)
					seed(900+trial)
					b._crit_random.seed=901+trial
					var mid := b.actor_mid
					b.party_ids.assign([mid])
					var pool := GameState.member_learned_skills(mid)
					for turn in DataStore.classes.size():
						var best := -1.0
						var move := {}
						for id in pool:
							var sk := GameState.skill_for_member(mid,id)
							if int(sk.kind) not in [0,3,7] or int(sk.cost)>GameState.member_en(mid): continue
							if int(sk.get("hp_cost",0))>0 and int(sk.hp_cost)+level/2+4>=GameState.member_hp(mid): continue
							var value: float = float(sk.pow)+GameState.member_atk(mid)-level/3
							if int(sk.kind)==7: value *= float(sk.bites)*float(sk.hit_scale) if sk.has("bites") else float(count)
							if sk.has("full_hp_bonus") and turn==0: value *= float(sk.full_hp_bonus)
							if value>best:
								best=value
								move=sk
						b.actor_mid=mid
						b._execute_skill(move,0)
						var foe: Dictionary=b.foes[0]
						foe.atk=3+level/2
						if not foe.erase("skip"): b._hurt_member(foe,mid,0)
						if not GameState.member_alive(mid): break
						b._end_round()
					for foe in b.foes: dealt+=10000-int(foe.hp)
					hp_left+=GameState.member_hp(mid)
					if GameState.member_alive(mid): survived+=1
				print("SIM %d %s %d %.1f %.1f %d"%[level,GameState.member_role(b.actor_mid),count,dealt/16.0,hp_left/16.0,survived])
