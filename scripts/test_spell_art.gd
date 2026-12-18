extends Node
## Optional --capture uses the real modern stage, advancing by movie frames.
const Motion = preload("res://scripts/battle_motion.gd")
const IDS := [0,32,3,1000,15,19,24,25,1003,1005,1019,1022,1023,1025,1026,1027,1029]
var battle: BattleView
var stage: BattleStage
var failures := 0
var checks := 0
var frame := 0
var caption: Label
var style_label: Label

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _ready() -> void:
	set_process(false)
	AudioManager._headless = true
	GameState.set_debug_option("infinite_en",true)
	GameState.new_game(0,false)
	GameState.map_id = "forest_b"
	GameState.join_waterys(12)
	GameState.join_gamersnacks(12)
	GameState.heal_all()
	battle = BattleView.new()
	add_child(battle)
	battle.hide()
	battle.begin_battle_group(["mossling","mossling","mossling"],-1)
	battle.set_process(false)
	if "--capture" in OS.get_cmdline_user_args():
		stage = BattleStage.new()
		stage.battle_view = battle
		add_child(stage)
		var bar := ColorRect.new()
		bar.color = Color("161731")
		bar.position = Vector2(0,310)
		bar.size = Vector2(768,122)
		add_child(bar)
		caption = UiTheme.make_label("",8,Color("fff2c6"))
		caption.position = Vector2(36,357)
		caption.scale = Vector2(3,3)
		add_child(caption)
		style_label = UiTheme.make_label("",8,Color("77e6ee"))
		style_label.position = Vector2(580,362)
		style_label.scale = Vector2(2,2)
		add_child(style_label)
		set_process(true)
		return
	check(DataStore.get_skill(1000).name == "Ember Darts","Ember Darts menu name")
	for style in ["quick","heavy"]:
		SettingsManager.battle_animation = style
		var silhouettes := {}
		for id in IDS + range(1100,1112) + Motion.Acts.COLORS.keys() + Motion.Kitchen.FOODS.keys():
			var move := DataStore.get_skill(id)
			var recipients: Array[int] = [0]
			var motion := Motion.new(style,0,recipients,move)
			check(motion.spell_id==id,"route %s"%id)
			var hashes := {}
			for phase in [-0.72,-0.33,-0.04,0.13,0.52,0.83]:
				motion.phase = phase
				motion.render(Vector2(95,78),PackedVector2Array([Vector2(252,89) if motion.hostile else Vector2(95,78)]))
				check(motion.pixels.get_used_rect().has_area(),"blank %s at %s"%[id,phase])
				hashes[hash(motion.pixels.get_data())] = true
				if phase == -0.04:
					var mask := BitMap.new()
					mask.create_from_image_alpha(motion.pixels)
					var silhouette := hash(mask.convert_to_image().get_data())
					check(not silhouettes.has(silhouette),"duplicate silhouette %s"%id)
					silhouettes[silhouette] = true
			check(hashes.size()>=5,"static %s"%id)
		var single: Array[int] = [0]
		var pep := Motion.new(style,0,single,DataStore.get_skill(14))
		pep.phase = -0.33
		for member in range(3):
			check(pep.party_offset(member).y < 0,"party cheer")
		check(pep.targets == [0],"cheer changed target")
		var shout := Motion.new(style,0,single,DataStore.get_skill(6))
		shout.phase = 0.04
		check(shout.recoil(0).x > 0 and shout.recoil(1)==Vector2.ZERO,"shout target")
		shout.phase = 0.12
		check(shout.recoil(0).x < 0,"shout shudder")
		for role in ["rogue","priest","warlock"]:
			var ult := Motion.new(style,0,single,BattleView.UltimateCharge.data.abilities[role],role)
			var frames := {}
			for phase in [-0.7,-0.3,0.0,0.4,0.8]:
				ult.phase = phase
				ult.render(Vector2(95,78),PackedVector2Array([Vector2(252,85)]))
				check(ult.pixels.get_used_rect().has_area(),"blank ultimate "+role)
				frames[hash(ult.pixels.get_data())] = true
			check(frames.size()==5,"static ultimate "+role)
		for id in [1,1001,13,18,1013,1014]:
			var recipients: Array[int] = [0]
			check(Motion.new(style,0,recipients,DataStore.get_skill(id)).spell_id<0,"other spell changed")
		battle._start_motion(DataStore.get_item(3),0,"",true)
		check(battle.motion != null and battle.motion.spell_id<0,"item ID overlap")
		battle._start_motion(DataStore.get_skill(25),-1)
		check(battle.spring_rain != null and battle.motion == null,"rain detached")
		battle._process(1.0)
		battle._start_motion(DataStore.get_skill(0),0)
		check(battle.spring_rain != null and battle.motion.spell_id==0,"overlap")
		battle._process(1.49)
		check(battle.spring_rain != null,"rain early stop")
		battle._process(0.02)
		check(battle.spring_rain == null,"rain stuck")
	SettingsManager.battle_animation = "off"
	battle._start_motion(DataStore.get_skill(25),-1)
	check(battle.spring_rain == null,"rain when off")
	print("SPELL_ART checks=",checks," failures=",failures)
	get_tree().quit(1 if failures else 0)

func _process(_delta: float) -> void:
	var local := frame
	var index := 0
	while index < IDS.size():
		var length := 180 if IDS[index]==25 else 90
		if local < length: break
		local -= length
		index += 1
	if index == IDS.size():
		get_tree().quit()
		return
	var id: int = IDS[index]
	var half := 90 if id==25 else 45
	var skill := DataStore.get_skill(id)
	var style := "quick" if local<half else "heavy"
	var seconds := (local%half)/30.0-0.14
	if local%half==0:
		SettingsManager.battle_animation = style
		GameState.hero_class = 3 if id in [15,1019,1022,1023] else 0
		battle.actor_mid = 1 if id in [19,24,25,1025,1026,1027,1029] else 0
		battle._start_motion(skill,battle.actor_mid if skill.get("target")=="self" else (-1 if int(skill.kind) in [5,7,10] or skill.get("target")=="party" else 0))
		caption.text = "%02d   %s" % [index+1,skill.name]
		style_label.text = style.to_upper()
	battle.anim_t = frame/30.0
	var m := battle.spring_rain if id==25 else battle.motion
	if m!=null:
		m.phase = -1.0
		battle.advance_visual(m,maxf(0,seconds))
		if m.phase>=1:
			battle.spring_rain = null
			battle.motion = null
	stage.queue_redraw()
	frame += 1
