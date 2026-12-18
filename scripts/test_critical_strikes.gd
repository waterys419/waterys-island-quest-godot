extends Node
const Rules = preload("res://scripts/combat_rules.gd")
const Timing = preload("res://scripts/attack_timing.gd")
var checks := 0
var failures: Array[String] = []
var sounds: Array[String] = []
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures.append(label);push_error(label)
func _ready() -> void: call_deferred("run")
func fixture_seed() -> int:
	for candidate in range(1000):
		seed(candidate)
		if randi()%3==1 and randi()%3==1:return candidate
	return 0
func listen(key: String) -> void:
	if key=="qte_crit": sounds.append(key)
func run() -> void:
	AudioManager._headless=true;AudioManager.set_sfx_volume(80)
	GameState.save_path="user://crit-test.json"
	var rng:=RandomNumberGenerator.new();rng.seed=55
	var never:=true;var always:=true
	for i in range(1000):
		never=never and not Rules.roll_crit({"kind":0,"crit_chance":0},rng)
		always=always and Rules.roll_crit({"kind":0,"crit_chance":1},rng)
	check(never,"Chance zero never crits")
	check(always,"Chance one always crits")
	var expected:=RandomNumberGenerator.new();rng.seed=541;expected.seed=541
	for i in range(100):
		check(Rules.roll_crit({"kind":0},rng)==(expected.randf()<0.08),"Missing data defaults to seeded eight percent")
	for skill in DataStore.skills.values():
		if int(skill.kind) in [0,3,7]:
			check(is_equal_approx(float(skill.crit_chance),0.08),"Attack has tunable eight percent: "+str(skill.name))
		else:
			var support: Dictionary=skill.duplicate();support.crit_chance=1.0
			var before_state:=rng.state
			check(not Rules.roll_crit(support,rng) and rng.state==before_state,"Never roll for support: "+str(skill.name))
	for spec in [[false,1.0,7],[true,1.0,11],[true,1.25,14],[true,1.6,18]]:
		seed(fixture_seed())
		check(Rules.ally_damage(5,0,1,100,false,0,false,false,1,spec[1],spec[0],true)==spec[2],"Defence -> element -> crit -> timing: "+str(spec))
	seed(fixture_seed())
	check(Rules.ally_damage(5,0,1,2,false,0,false,false,1,1.6,true,true)==2,"Crit overkill remains capped")
	AudioManager.sfx_requested.connect(listen)
	var b=load("res://scripts/battle_view.gd").new();add_child(b);b.set_process(false)
	for chance in [0.0,1.0,0.5]:
		GameState.new_game(0);SettingsManager.attack_timing="normal"
		b.begin_battle_group(["sprout","bat"],7);b.step_confirm()
		for foe in b.foes:foe.hp=200;foe.max_hp=200;foe.def=2
		var sk:Dictionary=DataStore.get_skill(3).duplicate();sk.crit_chance=chance
		b._crit_random.seed=874;expected.seed=874
		var before: int=b._crit_random.state
		var qte_state: int=b._qte_random.state
		sounds.clear();b._queue_skill(sk,-1)
		for ring in range(2):
			b.attack_timing.release();b.advance_attack_timing(0.8);b.attack_timing.press()
			check(b._crit_random.state==before,"Timing presses do not roll crit")
			seed(fixture_seed());b.advance_attack_timing(0.2)
			if ring==0:
				check(b._crit_random.state==before and GameState.en==12 and b.foes[0].hp==200,"No roll/payment/damage halfway through chain")
				b.advance_attack_timing(0.13)
		var is_crit: bool=chance==1.0
		if chance==0.5:is_crit=expected.randf()<0.5
		check(b._crit_random.state==expected.state,"One crit RNG draw for whole AoE chain")
		check(b._qte_random.state!=qte_state,"Button RNG is separately used")
		check(b.foes[0].hp==(168 if is_crit else 179) and b.foes[1].hp==(179 if is_crit else 186),"Shared crit stacks with per-target weakness and Perfect chain")
		check(GameState.en==7,"Only one EN payment")
		check(("Critical!" in b.msg2)==is_crit and sounds.size()==(1 if is_crit else 0),"Only actual crit emits word and sound")
		b.advance_attack_timing(10)
		check(sounds.size()==(1 if is_crit else 0),"No repeated crit sound after resolution")
	# A mixed/missed ring can still crit; single Perfect alone cannot force one.
	for automatic in [false,true]:
		GameState.new_game(0);SettingsManager.attack_timing="auto" if automatic else "normal"
		b.begin_battle_group(["crab"],7);b.step_confirm();b.foes[0].hp=200;b.foes[0].def=2
		var sk:Dictionary=DataStore.get_skill(0).duplicate();sk.crit_chance=1.0
		sounds.clear();b._queue_skill(sk,0)
		seed(fixture_seed());b.advance_attack_timing(1.2)
		check(b.foes[0].hp==(178 if automatic else 182),"Crit works with Automatic Good or no-press Miss")
		check(sounds==["qte_crit"] and "Critical!" in b.msg2,"Real crit audible regardless of timing assist")
	var state: int=b._crit_random.state
	var heal:Dictionary=DataStore.get_skill(2).duplicate();heal.crit_chance=1.0
	GameState.hp=1;GameState.en=12;sounds.clear();b._execute_skill(heal,0)
	check(GameState.hp==14 and b._crit_random.state==state and sounds.is_empty(),"Healing never crits or consumes crit RNG")
	b.free();AudioManager.sfx_requested.disconnect(listen)
	SettingsManager.attack_timing="normal"
	print("CRITICAL_STRIKES_OK checks=%d"%checks if failures.is_empty() else "CRITICAL_STRIKES_FAILED "+str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
