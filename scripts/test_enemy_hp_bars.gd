extends Node

var b
var checks := 0
var failures := 0

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func _ready() -> void:
	call_deferred("run")

func layout() -> void:
	var used := []
	for row in b._enemy_bars.entries.values():
		var box: Rect2 = row.box
		check(Rect2(0,0,768,432).encloses(box),"On screen")
		for panel in [b._panel,b._party_panel]:
			check(not box.intersects(Rect2(panel.position*2,panel.size*2)),"Clears split panels")
		for prev in used:
			check(not box.intersects(prev),"No tag overlap")
		used.append(box)
		if not row.boss:
			check(box.end.y <= row.anchor.y and row.anchor.y-box.end.y <= 30,"Near sprite top %s %s %s"%[row.title,row.box,row.anchor])
			check(absf(box.get_center().x-row.anchor.x) <= 48,"Anchored horizontally")

func moss_group(group: Array) -> void:
	b.begin_battle_group(group, 7)
	b.step_confirm()
	var bars = b._enemy_bars
	for scan in [false, true]:
		if scan:
			for i in group.size(): b._reveal_weakness(i)
			b._refresh_ui()
		layout()
		for hit in [false, true]:
			var occupied: Array[Rect2] = []
			for i in group.size():
				var tex := BattleStage.foe_frame(group[i], hit, 0)
				b.foes[i].flash = 0.1 if hit else 0.0
				var pose: Rect2 = b.stage_body(i, hit)
				var dst := BattleView.BossPose.frame_rect(tex, pose)
				var ratio := dst.size / tex.get_size()
				var ink := BattleView.BossPose.ink(tex)
				var visible := Rect2(dst.position + ink.position * ratio, ink.size * ratio)
				check(Rect2(0,0,768,238).encloses(visible), "Mossback body clears commands " + group[i])
				for other in occupied:
					check(not other.intersects(visible), "Separate bodies %s" % [group])
				occupied.append(visible)
				for row in bars.entries.values():
					check(not row.box.intersects(visible), "Tag clears %s in %s" % [group[i],group])
				if BattleView.BossPose.applies(b.foes[i]): continue
				var factor := 1.5 if group[i] == "cold_spike" else 2.0
				check(ratio == Vector2(factor,factor), "Mossback scale " + group[i])
				check(visible.get_center().distance_to(b.foe_point(i,false,false)*2) < 2, "Impact on " + group[i])
				var tag = bars.entries[i]
				if tag.boss: continue
				check(tag.box.size.x <= 90 and tag.box.size.y == (31 if scan else 17), "Compact tag " + group[i])
				if not hit: check(visible.position.y-tag.box.end.y <= 10, "Tag follows crown " + group[i])


func mossback() -> void:
	b.force_classic = false
	SettingsManager.art_style = "v2"
	for floor_no in range(1,6):
		GameState.map_id = "mossback_f%d" % floor_no
		var bg := AssetStore.get_v2_battle_bg_tex(GameState.map_id)
		check(bg != null and bg.get_size() == Vector2(768,432), "Native stage " + GameState.map_id)
		for pack in DataStore.maps[GameState.map_id].foes:
			moss_group(pack.group)
		if floor_no == 3: moss_group(["shell_borer","cold_spike_drone"])
		if floor_no == 4: moss_group(["sap_slime","sap_slime","sap_droplet"])
		if floor_no == 5: moss_group(["old_mossback","cold_spike","cold_spike"])
	GameState.map_id = "spire_f05_arena"
	b.begin_battle_group(["sap_slime","moss_tortlet"],7)
	check(b.stage_body(0).size.y == 0 and b._enemy_bars.entries[0].box.size == Vector2(94,22), "Other stages keep original scale and tags")


func run() -> void:
	GameState.save_path="user://hp-test.json"
	GameState.new_game(0)
	GameState.map_id="spire_f05_arena"
	b=load("res://scripts/battle_view.gd").new()
	add_child(b)
	b.set_process(false)
	check("_enemy_bars" in b,"Split needs per-foe HP bars")
	if failures:
		get_tree().quit(1)
		return
	var bars=b._enemy_bars
	b.begin_battle_group(["the_placeholder"],254,"boss_placeholder")
	var boss=bars.entries[0]
	check(boss.boss and boss.box==Rect2(504,10,254,32) and boss.numbers=="260/260","F5 framed bar")
	b.foes[0].hp=254
	b._refresh_ui()
	check(bars.entries[0].numbers=="254/260" and bars.entries[0].trail==1.0,"HP updates with damage trail")
	bars.advance(1.0)
	check(is_equal_approx(bars.entries[0].trail,254.0/260),"Drain catches up")
	b.begin_battle_group(["bat"],7)
	check(bars.entries[0].boss,"Single regular gets frame")
	b.begin_battle_group(["kingbat","bat"],254,"kingbat")
	check(bars.entries[0].marks==[40] and not bars.entries[1].boss,"King Bat threshold and ordinary escort")
	for hp in [41,40,31,30,1]:
		b.foes[0].hp=hp
		b._refresh_ui()
		check(bars.entries[0].color==Color("ff9a83" if hp<=30 else "83efbe"),"Inclusive 30 percent")
		layout()
		await get_tree().process_frame
	b.begin_battle_group(["the_patch_notes"],254)
	check(bars.entries[0].marks==[560,280],"Release Candidate boundaries")
	b.begin_battle_group(["old_mossback"],254)
	check(bars.entries[0].marks==[540],"Mossback heart phase")
	b.begin_battle_group(["tidebinder"],254)
	b.tidebinder_frost_shield=1
	b._refresh_ui()
	check("[ICE]" in bars.entries[0].title,"Tidebinder shield")
	for classic in [false,true]:
		b.force_classic=classic
		SettingsManager.art_style="v2"
		for group in [["bat","crab","mossling"],["bat","bat","bat"],["captain","gull","gull"],["crab","bat","gull"]]:
			b.begin_battle_group(group,7)
			b.step_confirm()
			check(b.modern_art()!=classic,"Requested art mode active")
			check(bars.entries.size()==3,"Three entries")
			layout()
			if group[0]=="bat":
				var tag=bars.entries[0]
				check(not tag.boss and tag.marks.is_empty(),"Group regular")
				if classic:
					check(tag.anchor.x==516 and tag.anchor.y>=168,"Classic bat sprite")
				else:
					var tex=BattleStage.foe_frame("bat",false,0)
					var top=BattleStage.FOE_FEET[0].y-tex.get_height()+4+tex.get_image().get_used_rect().position.y
					check(absf(tag.box.end.y-top)<=5,"Bat follows visible pixels")
			b.choose_menu_index(0)
			for i in 3:
				check(bars.entries[i].selected and b.target_has_floating_arrow()!=bars.entries[i].boss,"Target follows cursor")
				for j in 3:
					if j!=i: check(not bars.entries[j].selected,"Only current target gets arrow")
				layout()
				b.move_target_cursor(1)
			for i in 3: b._reveal_weakness(i)
			b._refresh_ui()
			layout()
			for i in 3: check(bars.entries[i].badge,"Space reserved for weakness")
			b.foes[1].hp=0
			b._refresh_ui()
			check(not bars.entries.has(1) and bars.entries.has(2),"KO hides its own tag")
			layout()
			b._summon_foe("bat")
			b._refresh_ui()
			check(bars.entries[1].fraction==1.0 and not bars.entries[1].badge,"Summon starts fresh")
	b.begin_battle_group(["bat","crab","gull"],7)
	b.foes[0].big=1
	b.foes[1].no_run=true
	b._refresh_ui()
	check(bars.entries[0].boss and bars.entries[1].boss and not bars.entries[2].boss,"Flags apply per foe")
	layout()
	mossback()
	await get_tree().process_frame
	print("ENEMY_HP_BARS checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
