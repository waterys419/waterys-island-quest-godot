extends RefCounted
## Mossback Woods foe patterns (behaviour 60-79), called from BattleView._pattern_enemy_act.
## 60 Elder Mossling: soaks up the damp (DEF up, twice at most), Soggy Slam.
## 61 Elder Sprout:   Thorn Jab; every third turn a Thorn Volley at everyone. Weak to fire.
## 62 Moss Tortlet:   hides in its shell every second turn (hits do a quarter), pops out with a Shell Bump.
## 63 Shell Mite:     Sap Drain (heals itself by half the damage).
## 64 Sap Slime:      Sticky Splash; below half HP it splits once (a Sap Droplet joins).
## 65 Coldspike Drone: Ice Drill on one ally; every third turn a Frost Hum on everyone (-2 EN). Weak to fire.
## 66 Shell Borer Mk II (F3 mini-boss): spins up its drill (Guard!), then Drill on the marked ally;
##    Coolant Spray on everyone (-2 EN); at half HP it calls a Coldspike Drone once.
## 67 Old Mossback (F5 boss). He never dies: at 0 HP, or calmed by three heals, he wakes up calm.
##    1 Dreaming (100-60 %): Deep Breath (telegraph) -> Sleepy Gust on everyone next turn (Guard halves it,
##      it blows shells away); Snore (a weak hit, -3 EN). Damage cannot take him below 60 % in this phase.
##    2 Heart Racing (from 60 %): two Cold Spikes break out of the heart wall. While they last he is shelled
##      (hits do a quarter; "Shell Up!" when you hit him) and every turn the heartbeat climbs a step; at 3 steps
##      Heartquake hits everyone and the meter resets. He cannot drop below 25 % until the spikes are gone.
##    3 Waking (spikes gone): a Waking Tremor on everyone each turn; Last Yawn is announced two turns ahead
##      (a big hit on everyone; Guard halves it). Heal him (single-target heals list him as a target): each
##      heal skips his next tremor, and the third heal calms him fully.
## 68 Cold Spike: Frost Needle on one ally. Weak to fire; light also does double.

const CombatRules = preload("res://scripts/combat_rules.gd")
const SHELL_TAKEN := 0.25
const GIANT := -7            # target id of the waking giant in the ally target list (phase 3 heals)
const CALM_TO_WAKE := 3
const P2_AT := 0.6
const P3_FLOOR := 0.25


static func act(bv, f: Dictionary, beh: int) -> bool:
	var turn: int = bv.b_turn
	match beh:
		60:
			if turn % 3 == 1 and int(f.get("soaked", 0)) < 2:
				f["soaked"] = int(f.get("soaked", 0)) + 1
				f["def"] = int(f.get("def", 0)) + 3
				bv._start_enemy_motion("enemy_seed_glow", bv.enemy_turn_pos, [bv.enemy_turn_pos], false, false, str(f.key))
				AudioManager.play_battle("enemy_shell_glow")
				bv._show_msg("Elder Mossling soaks up the damp!", "Its defense rises.", "next_enemy")
			else:
				bv._pattern_hit("enemy_attack", f, "Elder Mossling: Soggy Slam!", 2)
		61:
			if turn % 3 == 2:
				bv._pattern_party_hit("enemy_root_lash", f, "Elder Sprout: Thorn Volley!", 0)
			else:
				bv._pattern_hit("enemy_root_lash", f, "Elder Sprout: Thorn Jab!", 1)
		62:
			if turn % 2 == 1:
				f["shelled"] = true
				bv._start_enemy_motion("enemy_shell_glow", bv.enemy_turn_pos, [bv.enemy_turn_pos], false, false, str(f.key))
				AudioManager.play_battle("enemy_shell_glow")
				bv._show_msg("Moss Tortlet hides in its shell!", "Hits barely scratch it. Wait a turn.", "next_enemy")
			else:
				f["shelled"] = false
				bv._pattern_hit("enemy_shell_slam", f, "Moss Tortlet pops out: Shell Bump!", 2)
		63:
			bv._pattern_hit("enemy_drain", f, "Shell Mite: Sap Drain!", 1, -1, true)
		64:
			if not f.get("split", false) and int(f.hp) * 2 < int(f.max_hp):
				f["split"] = true
				if bv._pattern_summon("enemy_shell_glow", "sap_droplet", "Sap Slime splits in two!", "A Sap Droplet wobbles free."):
					return true
			bv._pattern_hit("enemy_drain", f, "Sap Slime: Sticky Splash!", 1)
		65:
			if turn % 3 == 2:
				bv._pattern_party_hit("enemy_update", f, "Coldspike Drone: Frost Hum!", 0, 2)
			else:
				bv._pattern_hit("enemy_laser", f, "Coldspike Drone: Ice Drill!", 3)
		66:
			return _borer(bv, f, turn)
		67:
			return _giant(bv, f)
		68:
			bv._pattern_hit("enemy_laser", f, "Cold Spike: Frost Needle!", 2)
		_:
			return false
	return true


## Damage a Mossback foe takes after the usual rules (a shelled Tortlet shrugs most of it off; the giant's
## phases hold at their floors; light burns a Cold Spike as badly as fire does).
static func adjust_damage(f: Dictionary, dmg: int, element: String = "neutral") -> int:
	var key := str(f.get("key", ""))
	if key == "cold_spike" and CombatRules.element(element) == "light":
		dmg *= 2
	if f.get("shelled", false):
		dmg = maxi(1, int(round(float(dmg) * SHELL_TAKEN)))
		if key == "old_mossback":
			f["shell_hit"] = true
	if key == "old_mossback":
		var floor_hp := int(f.get("hp_floor", DataStore.get_enemy(key).get("hp_floor", 0)))
		dmg = clampi(dmg, 0, maxi(0, int(f.get("hp", 0)) - floor_hp))
	return dmg


## Index of the giant once he is waking (phase 3) and can be healed, else -1.
static func giant_index(bv) -> int:
	for i in bv.foes.size():
		var f: Dictionary = bv.foes[i]
		if str(f.get("key", "")) == "old_mossback" and int(f.get("mp", 1)) == 3 and int(f.get("hp", 0)) > 0:
			return i
	return -1


## A heal on the giant: HP back, his next tremor skipped, one step calmer. Returns the HP healed.
static func heal_giant(bv, amount: int) -> int:
	var i := giant_index(bv)
	if i < 0:
		return 0
	var f: Dictionary = bv.foes[i]
	var healed := mini(amount, int(f.max_hp) - int(f.hp))
	f["hp"] = int(f.hp) + healed
	f["calm"] = int(f.get("calm", 0)) + 1
	f["soothed"] = 1
	if int(f.calm) >= CALM_TO_WAKE:
		f["hp"] = 0
		f["calmed"] = true
	bv._sync_primary_foe()
	return healed


## Extra words after a heal on the giant ("" for everyone else).
static func heal_note(bv, target: int) -> String:
	if target != GIANT:
		return ""
	for f in bv.foes:
		if str(f.get("key", "")) == "old_mossback":
			if f.get("calmed", false):
				return " He sighs... and wakes, calm."
			return " He calms (%d/%d)." % [int(f.get("calm", 0)), CALM_TO_WAKE]
	return ""


static func _spikes_left(bv) -> int:
	var n := 0
	for f in bv.foes:
		if str(f.get("key", "")) == "cold_spike" and int(f.get("hp", 0)) > 0:
			n += 1
	return n


## Old Mossback, waking (behaviour 67).
static func _giant(bv, f: Dictionary) -> bool:
	var ph := int(f.get("mp", 1))
	if ph == 1:
		if int(f.hp) <= int(round(float(f.max_hp) * P2_AT)):
			f["mp"] = 2
			f["shelled"] = true
			f["hp_floor"] = int(round(float(f.max_hp) * P3_FLOOR))
			f["meter"] = 0
			f.erase("breath")
			var slots: Array[int] = []
			for i in 2:
				if bv._summon_foe("cold_spike"):
					slots.append(bv._last_summon_slot)
			bv._start_enemy_motion("enemy_rime_wisp", bv.enemy_turn_pos, slots, false, false, str(f.key))
			AudioManager.play_battle("enemy_shell_glow")
			bv._show_msg("Old Mossback's heart races!", "Two Cold Spikes break out of the heart wall!", "next_enemy")
			return true
		if f.get("breath", false):
			f.erase("breath")
			var blown := false
			for mid in bv.party_ids:
				blown = blown or int(bv.shell_turns_by.get(mid, 0)) > 0
				bv.shell_turns_by[mid] = 0
			bv._pattern_party_hit("enemy_root_lash", f, "Old Mossback: Sleepy Gust!", 4, 0, false, " Shells blown away!" if blown else "")
			return true
		var k := int(f.get("p1", 0))
		f["p1"] = k + 1
		if k % 2 == 0:
			f["breath"] = true
			bv._start_enemy_motion("enemy_inhale", bv.enemy_turn_pos, [bv.enemy_turn_pos], false, false, str(f.key))
			AudioManager.play_battle("enemy_scan")
			bv._show_msg("Old Mossback draws a deep breath...", "A gust is coming. Guard!", "next_enemy")
		else:
			var mid: int = bv._pick_enemy_target(f)
			GameState.member_set_en(mid, maxi(0, GameState.member_en(mid) - 3))
			bv._pattern_hit("enemy_attack", f, "Old Mossback: Snore!", -4, mid, false, false, " -3 EN.")
		return true
	if ph == 2:
		if _spikes_left(bv) == 0:
			f["mp"] = 3
			f["shelled"] = false
			f["hp_floor"] = 0
			f["yawn"] = 3
			f.erase("shell_hit")
			bv._start_enemy_motion("enemy_seed_glow", bv.enemy_turn_pos, [bv.enemy_turn_pos], false, false, str(f.key))
			AudioManager.play_battle("enemy_shell_glow")
			bv._show_msg("The cold is gone. His eyes open...", "Old Mossback is waking. Heal him to calm him!", "next_enemy")
			return true
		f["meter"] = int(f.get("meter", 0)) + 1
		if int(f.meter) >= 3:
			f["meter"] = 0
			f.erase("shell_hit")
			bv._pattern_party_hit("enemy_shell_slam", f, "Old Mossback: HEARTQUAKE!", 12, 0, false, " The beat resets.")
			return true
		bv._start_enemy_motion("enemy_pylons", bv.enemy_turn_pos, [bv.enemy_turn_pos], false, false, str(f.key))
		AudioManager.play_battle("enemy_shell_glow")
		if f.get("shell_hit", false):
			f.erase("shell_hit")
			bv._show_msg("Old Mossback: Shell Up!", "He pulls in tight. Heartbeat %d/3: break the Cold Spikes!" % int(f.meter), "next_enemy")
		else:
			bv._show_msg("The heart races... Heartbeat %d/3." % int(f.meter), "Break the Cold Spikes before it quakes!", "next_enemy")
		return true
	f["yawn"] = int(f.get("yawn", 3)) - 1
	if int(f.yawn) <= 0:
		f["yawn"] = 4
		bv._pattern_party_hit("enemy_shell_slam", f, "Old Mossback: LAST YAWN!", 16)
		return true
	var warn := ""
	if int(f.yawn) == 2:
		warn = " It draws the longest breath you have ever heard..."
	elif int(f.yawn) == 1:
		warn = " Last Yawn next turn: Guard!"
	if int(f.get("soothed", 0)) > 0:
		f["soothed"] = 0
		bv._start_enemy_motion("enemy_seed_glow", bv.enemy_turn_pos, [bv.enemy_turn_pos], false, false, str(f.key))
		AudioManager.play_battle("enemy_shell_glow")
		bv._show_msg("Old Mossback rumbles softly.", "No tremor this turn." + warn, "next_enemy")
		return true
	bv._pattern_party_hit("enemy_root_lash", f, "Waking Tremor!", 2, 0, false, warn)
	return true


## Shell Borer Mk II: spin up (telegraph) -> Drill on the marked ally -> Coolant Spray, and once at half HP
## it calls a Coldspike Drone instead of spinning up.
static func _borer(bv, f: Dictionary, turn: int) -> bool:
	if f.get("drill_ready", false):
		f.erase("drill_ready")
		var mid := int(f.get("marked_member", -1))
		if mid not in bv.party_ids or not GameState.member_alive(mid):
			mid = int(bv._pick_enemy_target(f))
		f.erase("marked_member")
		bv._pattern_hit("enemy_laser", f, "Shell Borer: DRILL!", 12, mid, false, false, " The giant's breath shudders.")
		return true
	if not f.get("called", false) and int(f.hp) * 2 <= int(f.max_hp):
		f["called"] = true
		if bv._pattern_summon("enemy_backup", "cold_spike_drone", "Shell Borer: Call Drone!", "A Coldspike Drone whirs in."):
			return true
	if int(f.get("spray_next", 0)) == 1:
		f["spray_next"] = 0
		bv._pattern_party_hit("enemy_update", f, "Shell Borer: Coolant Spray!", 0, 2)
		return true
	var mid: int = bv._pick_enemy_target(f)
	f["marked_member"] = mid
	f["drill_ready"] = true
	f["spray_next"] = 1
	bv._start_enemy_motion("enemy_scan", bv.enemy_turn_pos, bv._party_slot_array(mid), true, false, str(f.key))
	AudioManager.play_battle("enemy_scan")
	bv._show_msg("The drill spins up... Guard!", GameState.member_name(mid) + " is in its sights.", "next_enemy")
	return true
