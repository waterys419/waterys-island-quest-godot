extends Node
## Replay the real command, target, timing and message states. Never write
## foe HP, skip an enemy phase or hand out a reward to finish a fight.
var b: BattleView
var checks := 0
var failures := 0
var packs := 0
var room := preload("res://scripts/debug_room.gd").new()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	GameState.save_path = "user://decision-test.json"
	SettingsManager.attack_timing = "normal"
	SettingsManager.battle_animation = "quick"
	SettingsManager.art_style = "v2"
	b = BattleView.new()
	add_child(b)
	b.set_process(false)
	pair("secret_island", ["crab","crab"], 253)
	pair("coast_g", ["gull","gull"], 33)
	pair("coast_g", ["captain","gull","gull"], 254, "gulls")
	for floor_no in range(1,5):
		var map := "mossback_f%d" % floor_no
		for pack in DataStore.get_map(map).foes:
			if pack.slot == 9111: check(pack.group == ["shell_mite","elder_sprout"], "mixed F2 pack")
			pair(map, pack.group, int(pack.slot))
	pair("mossback_f3", ["shell_borer"], 254, "borer")
	check(packs == 25, "all encounters")
	room.free()
	print("FIGHT_DECISIONS packs=", packs, " checks=", checks, " failures=", failures)
	get_tree().quit(int(failures > 0))

func pair(map: String, group: Array, slot: int, boss := "") -> void:
	var attack := replay(map,group,slot,boss,false)
	var smart := replay(map,group,slot,boss,true)
	packs += 1
	print(map," ",slot," ",group," hp ",attack," -> ",smart)
	check(attack >= smart + 4, "%s %s attack %s smart %s" % [map,group,attack,smart])

func hp() -> int:
	var total := 0
	for mid in b.party_ids: total += GameState.member_hp(mid)
	return total

func replay(map: String, group: Array, slot: int, boss: String, smart: bool) -> int:
	GameState.new_game(0,false)
	GameState.join_waterys(1)
	if map.begins_with("mossback"):
		room._prepare_moss_party(17 + int(map.right(1)))
	GameState.map_id = map
	GameState.heal_all()
	seed(1000+slot)
	b._crit_random.seed = slot
	b._qte_random.seed = slot
	b.begin_battle_group(group,slot,boss)
	var loss := 0
	var opening := true
	var wanted := -1
	var drill_seen := false
	var responded := false
	for step in 500:
		if b.bstate in ["win","lose"]: break
		var before := hp()
		match b.bstate:
			"menu":
				var marked := -1
				var intent := ""
				for i in b._enemy_bars.entries:
					var row: Dictionary = b._enemy_bars.entries[i]
					if row.intent.is_empty(): continue
					intent = row.intent
					marked = i
					check(b._enemy_bars.is_visible_in_tree(), "visible before command")
					var badge := Rect2(row.intent_at,Vector2(30,30))
					check(Rect2(0,0,768,240).encloses(badge), "badge clears command strip")
					for tag in b._enemy_bars.entries.values():
						check(not badge.intersects(tag.box), "badge clear of HP")
				if not opening:
					for foe in b.foes:
						check(not foe.has("windup"), "charge spent before next ally")
				if opening:
					check(marked >= 0, "first ally sees charge")
					if map == "secret_island" or (map == "mossback_f1" and group.size() == 2):
						check(marked == 1 and intent == "aim", "second enemy interrupt")
					elif map in ["mossback_f3","mossback_f4"]:
						check(intent == "break", "skill opening")
					else:
						check(intent == "block", "guard opening")
				if b.foes[0].hp > 0 and b.foes[0].get("drill_ready",false):
					drill_seen = true
					check(intent == "block", "drill visible for full round")
					check(b._enemy_bars.entries[0].has("aim_at"), "marked ally visible")
				wanted = -1
				if smart and b.foes[0].hp > 0 and b.foes[0].get("marked_member",-1) == b.actor_mid:
					b.choose_menu_index(4)
				elif smart and opening and intent == "block":
					b.choose_menu_index(4)
				elif smart and opening and intent == "break" and boss.is_empty():
					wanted = marked
					var category := b.MAGIC_CODE if 1 in b._category_entries(b.MAGIC_CODE) else b.SKILLS_CODE
					b.choose_menu_index(b.menu_list.find(category))
					check(1 in b.menu_list,"Frost Nip available")
					b.choose_menu_index(b.menu_list.find(1))
				else:
					if smart and opening and intent == "aim": wanted = marked
					b.choose_menu_index(0)
				opening = false
			"target":
				if wanted >= 0:
					check(wanted in b.target_ids, "can select threat")
					b.move_target_cursor(b.target_ids.find(wanted)-b.target_sel)
				b.step_confirm()
			"timing":
				b.advance_attack_timing(0.8)
				b.attack_timing.release()
				b.attack_timing.press()
				b.advance_attack_timing(0.25)
			_: b.step_confirm()
		if b.bstate == "msg" and b.b_after == "after_ally" and b.motion != null and b.motion.from_foe:
			responded = true
		loss += maxi(0,before-hp())
	if boss == "borer": check(drill_seen,"Borer telegraphs")
	else: check(responded != smart, "only unanswered charge fires " + str(group))
	check(b.bstate == ("win" if smart or boss.is_empty() else "lose"), "%s %s smart=%s ended %s" % [map,group,smart,b.bstate])
	return loss
