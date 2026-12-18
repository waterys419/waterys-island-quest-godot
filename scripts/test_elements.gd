extends Node
const Rules = preload("res://scripts/combat_rules.gd")
var checks := 0
var failures: Array[String] = []
var b: BattleView
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label);push_error(label)
func _ready() -> void: call_deferred("run")
func fixture_seed() -> int:
	for candidate in range(1000):
		seed(candidate)
		if randi()%3==1 and randi()%3==1: return candidate
	return 0
func fresh(keys: Array = ["bat"]) -> void:
	GameState.new_game(0)
	b.begin_battle_group(keys,7)
	b.step_confirm()
	for foe in b.foes: foe.hp=100;foe.max_hp=100;foe.def=2
func run() -> void:
	# Pin the non-crit baseline; dedicated crit fixtures cover chance/damage.
	for skill in DataStore.skills.values():
		if int(skill.get("kind",0)) in [0,3,7]: skill["crit_chance"] = 0.0
	AudioManager._headless=true
	GameState.save_path="user://elements-test.json"
	b=load("res://scripts/battle_view.gd").new()
	add_child(b);b.set_process(false)
	var templates: Dictionary = DataStore.enemies.duplicate(true)
	for unknown in [null,"","ice","bogus","neutral"]:
		check(Rules.element(unknown)=="neutral","Neutral fallback: "+str(unknown))
		check(not Rules.hits_weakness(unknown,unknown),"Neutral never matches itself")
	for element in ["fire","frost","lightning","light","shadow"]:
		check(Rules.hits_weakness(element,element),"Matching element: "+element)
		check(not Rules.hits_weakness(element,"neutral"),"No bonus against neutral: "+element)
	for pair in [[false,1.0,5],[true,1.0,7],[true,1.25,9],[true,1.5,11]]:
		seed(fixture_seed())
		check(Rules.ally_damage(5,0,1,100,false,0,false,false,1,pair[1],pair[0])==pair[2],"Defence -> weakness -> timing, truncate once: "+str(pair))
	seed(fixture_seed())
	check(Rules.ally_damage(5,0,1,2,false,0,false,false,1,1.5,true)==2,"Element overkill still capped")
	fresh(["crab"])
	check(b.revealed_weakness(0)=="","Initially hidden")
	seed(fixture_seed());b._attack_multiplier=1.25
	b._execute_skill(DataStore.get_skill(0),0)
	b._attack_multiplier=1.0
	check(b.foes[0].hp==85 and "Weak!" in b.msg2,"Spark weakness + Good is 15 with impact word")
	check(b.revealed_weakness(0)=="","Weak hit does not automatically reveal badge")
	fresh(["sprout","bat"])
	seed(fixture_seed());b._execute_skill(DataStore.get_skill(3),-1)
	check(b.foes[0].hp==87 and b.foes[1].hp==91 and GameState.en==7,"AoE weaknesses resolved per target, one EN cost")
	fresh(["gull"])
	seed(fixture_seed());b._execute_skill(DataStore.get_skill(1),0)
	check(b.foes[0].hp==91 and b.foes[0].weak==2,"Element bonus and attack-weakening coexist")
	check(b.revealed_weakness(0)=="","Weakening does not reveal")
	fresh(["bat","bat"])
	b.choose_menu_index(2)
	check(32 in b.menu_list,"Mage knows Insight without quest or save migration")
	b.menu_sel=b.menu_list.find(32);b.step_confirm()
	check(b.bstate=="target" and b.target_mode=="foe","Insight targets a foe")
	b.step_confirm()
	check(b.bstate=="msg" and GameState.en==11 and b.foes[0].hp==100,"Insight costs one EN, no damage or timing")
	check(b.revealed_weakness(0)=="light" and b.revealed_weakness(1)=="","Reveal belongs to this enemy instance")
	b._end_round()
	check(b.revealed_weakness(0)=="light","Reveal survives rounds")
	b.foes[0].hp=0;b._summon_foe("crab")
	check(b.revealed_weakness(0)=="","Reused summon slot starts hidden")
	fresh(["bat"])
	GameState.en=0;b._execute_skill(DataStore.get_skill(32),0)
	check(b.revealed_weakness(0)=="" and GameState.en==0,"Insufficient EN cannot reveal")
	fresh(["mossling"]);b._execute_skill(DataStore.get_skill(32),0)
	check(b.revealed_weakness(0)=="neutral" and b.msg2=="No elemental weakness.","Neutral result is disclosed only after reveal")
	fresh(["crab"])
	GameState.inv[16]=1;b.item_ids.assign([16]);b.item_sel=0;b._select_item()
	check(b.bstate=="target" and b.target_mode=="foe","Lens Leaf targets foe rather than ally")
	b.step_confirm()
	check(b.revealed_weakness(0)=="lightning" and int(GameState.inv.get(16,0))==0 and GameState.en==12,"Item reveals, consumes once, costs no EN")
	b.begin_battle_group(["crab"],7)
	check(b.revealed_weakness(0)=="","New battle forgets reveal")
	b._execute_item(16,0)
	check(b.revealed_weakness(0)=="","Empty item stack cannot reveal")
	for row in [["exec","vp_frostbyte","frostbyte_ex"],["founder","founder_frost","the_winter_root"]]:
		fresh([row[1]])
		b.active_boss_id=row[0]
		b._execute_skill(DataStore.get_skill(32),0)
		b.foes[0].hp=0;b._after_ally();b.step_confirm()
		check(b.foes[0].key==row[2] and b.revealed_weakness(0)=="","Transform starts with hidden weakness: "+row[0])
	# Old-format save: no element or reveal fields exist in the payload.
	fresh()
	GameState.flags["TEST_OLD_SAVE"]=true;GameState.gold=19
	GameState.save_game()
	var old_text := FileAccess.get_file_as_string(GameState.save_path)
	check(not "weakness_revealed" in old_text and not "weak_to" in old_text,"Battle reveal never enters save schema")
	GameState.gold=0;GameState.flags.clear()
	check(GameState.load_game() and GameState.gold==19 and GameState.flags.has("TEST_OLD_SAVE") and not GameState.inv.has(16),"Old save loads unchanged without new item")
	check(32 in GameState.member_learned_skills(0),"Existing mage save gets Insight via class data")
	var shop=load("res://scripts/shop_menu.gd").new();add_child(shop);shop.open_shop("mabel")
	check(shop.stock_ids==[1,2,3,16],"Early Tea House shop retains old stock")
	shop.sel=shop.stock_ids.find(16)
	var purchase: Dictionary=shop.buy_selected()
	check(purchase.ok and GameState.gold==15 and GameState.inv[16]==1,"Lens Leaf is purchasable for four gold")
	check(GameState.load_game() and GameState.inv[16]==1,"New item survives existing save/load")
	shop.free()
	for cid in DataStore.classes.size():
		GameState.hero_class=cid;b.begin_battle_group(["bat"],7);b.step_confirm()
		for i in range(b.menu_list.size()):
			b.menu_sel=i;b._refresh_ui()
			check(b.get_layout_audit().ok,"Skill menu tags fit class %d row %d"%[cid,i])
	fresh(["bat"])
	var definition: Dictionary = DataStore.enemies["bat"].duplicate(true)
	DataStore.enemies["bat"].erase("weak_to")
	seed(fixture_seed());b._execute_skill(DataStore.get_skill(12),0)
	check(b.foes[0].hp==93 and not "Weak!" in b.msg2,"Legacy enemy without weak_to takes neutral damage")
	DataStore.enemies["bat"]=definition
	fresh(["mossling"])
	seed(fixture_seed());b._execute_skill({"kind":0,"pow":6,"cost":0,"magic":true,"name":"Legacy","crit_chance":0.0},0)
	check(b.foes[0].hp==92,"Legacy skill without element retains damage")
	fresh(["bat","crab","gull"])
	for i in range(3): b._reveal_weakness(i)
	b._refresh_ui()
	await get_tree().process_frame
	await get_tree().process_frame
	check(b._weakness_badges.is_visible_in_tree(),"Revealed badges execute real headless draw callback")
	check(DataStore.enemies==templates,"Runtime reveal leaves templates unchanged")
	b.free()
	print("ELEMENTS_OK checks=%d"%checks if failures.is_empty() else "ELEMENTS_FAILED "+str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
