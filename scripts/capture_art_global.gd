extends Node
## Off-screen validation only; launch on a private virtual display, never desktop.
const OUT := "/home/waterys/tbots-dev/research/waterys-quest-godot/reports/art-sweep-global"
func _ready() -> void:
	call_deferred("capture")

func capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	AudioManager._headless = true # Render-only run uses Dummy audio; avoid starting WAV playback.
	GameState.save_path = "user://tea_exit_render_save.json"
	SettingsManager.set_config_path("user://tea_exit_render_settings.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style = "v2"
	SettingsManager.graphics_quality = "low"
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate = 4
	GameState.join_waterys()
	GameState.gate_open = true
	GameState.foe_down = true
	GameState.flags["RUINS_ARRIVAL"] = true
	main.enter_world("tea_house",Vector2(116,127))
	main.world_view.visible=true

	GameState.join_gamersnacks()
	GameState.flags["FUT_ARRIVED"]=true;GameState.flags["PAST_ARRIVED"]=true
	AssetStore.audit_fallbacks_enabled=true;AssetStore.audit_fallbacks.clear()
	var args := OS.get_cmdline_user_args()
	var profile := args[0] if not args.is_empty() else "maps"
	var coverage: Array=[]
	if profile=="maps":
		for quality in ["low","high"]:
			SettingsManager.graphics_quality=quality
			for key in DataStore.maps:
				var md: Dictionary=DataStore.maps[key]
				var spawn: Array=md.get("spawn_px",[28,95])
				main.enter_world(key,Vector2(spawn[0],spawn[1]));main.world_view.paused=true
				await _frame("global-"+str(key)+"-"+quality)
				coverage.append(str(key)+":"+quality)
	elif profile=="npcs":
		for key in DataStore.maps:
			var md: Dictionary=DataStore.maps[key]
			for npc in md.get("npcs",[]):
				main.enter_world(key,Vector2(28,95))
				var pos: Vector2=main.world_view._entity_px(npc)
				GameState.px=pos.x;GameState.py=pos.y+32
				main.world_view._update_camera();main.world_view.paused=true
				await _frame("npc-"+str(key)+"-"+str(npc.id))
				coverage.append(str(key)+":"+str(npc.id))
	elif profile=="combat":
		var keys: Array=DataStore.enemies.keys();keys.sort()
		for start in range(0,keys.size(),3):
			var group: Array=keys.slice(start,mini(start+3,keys.size()))
			main.enter_world("forest_b",Vector2(28,95))
			main._on_start_battle(str(group[0]),254,Vector2.ZERO,group)
			main.battle_view.set_process(false);main.battle_view.anim_t=0
			await _frame("all-foes-"+str(start)+"-idle")
			for foe in main.battle_view.foes:foe.flash=99
			main.battle_view.queue_redraw()
			await _frame("all-foes-"+str(start)+"-hit")
			coverage.append_array(group)
		main.battle_view.active=false
		for cls in DataStore.classes.size():
			GameState.hero_class=cls
			main.enter_world("forest_b",Vector2(28,95))
			main._on_start_battle("mossling",254,Vector2.ZERO,["mossling"])
			main.battle_view.set_process(false)
			main.battle_stage.set_process(false)
			main.battle_view.anim_t=0
			main.battle_stage.queue_redraw()
			await _frame("party-class-"+str(cls)+"-ready")
			main.battle_view.actor_mid=1;main.battle_view.bstate="target"
			main.battle_stage.queue_redraw()
			await _frame("party-class-"+str(cls)+"-waterys-cast")
			main.battle_view.active=false
	elif profile=="details":
		GameState.lv=40;GameState.heal_all()
		for flag in ["HEARTH","OVERSEER","BRINDLE","RECORDS","HRSHADE","THORNHORN","WRAITH","BRAM","DAWN","SUNDER"]:GameState.flags[flag]=true
		var kinds: Dictionary={}
		for sid in DataStore.skills:
			var sk: Dictionary=DataStore.skills[sid]
			var kind := int(sk.get("kind",0))
			if kinds.has(kind):continue
			kinds[kind]=true
			GameState.heal_all();GameState.hp=maxi(1,GameState.hp/2)
			if kind==10:GameState.member_set_hp(1,0)
			main.enter_world("forest_b",Vector2(28,95))
			main._on_start_battle("mossling",254,Vector2.ZERO,["mossling","sprout"])
			main.battle_view.set_process(false);main.battle_view.anim_t=0
			for foe in main.battle_view.foes:foe.hp=5000;foe.max_hp=5000
			main.battle_view.actor_mid=0
			main.battle_view._execute_skill(sk,0)
			await _frame("skill-kind-"+str(kind))
			coverage.append("skill-kind:"+str(kind))
		main.battle_view.active=false
		main.enter_world("village_a",Vector2(124,119))
		main.start_menu.open_menu();main.start_menu._mode="magic_skill";main.start_menu._char_sel=0;main.start_menu._refresh()
		await _frame("field-magic-menu")
		main.start_menu.close_menu()
		main.world_view.visible=false
		var roles: Array=["hero","mage","rogue","priest","waterys","gamer"]
		for key in DataStore.maps:
			for npc in DataStore.maps[key].get("npcs",[]):
				var role := str(npc.sprite)
				if role not in roles and AssetStore.get_v2_char_frame(role)!=null:roles.append(role)
		var gallery := Control.new();add_child(gallery)
		for start in range(0,roles.size(),4):
			for c in gallery.get_children():c.free()
			var bg := ColorRect.new();bg.color=Color("26303b");bg.size=Vector2(768,432);gallery.add_child(bg)
			for i in range(start,mini(start+4,roles.size())):
				var base := Vector2((i-start)*192+24,50)
				var label := Label.new();label.text=str(roles[i]);label.position=base-Vector2(0,24);gallery.add_child(label)
				for direction in range(4):
					for frame in range(3):
						var tex := AssetStore.get_v2_char_frame(str(roles[i]),direction,0 if frame==1 else 2,frame!=0)
						assert(tex!=null)
						var img := TextureRect.new();img.texture=tex;img.position=base+Vector2(frame*48,direction*72);img.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;img.size=Vector2(48,64);img.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;gallery.add_child(img)
				coverage.append("person:"+str(roles[i]))
			await _frame("people-directions-"+str(start))
		for c in gallery.get_children():c.free()
		var keys: Array=DataStore.enemies.keys();keys.sort()
		for start in range(0,keys.size()*2,32):
			for c in gallery.get_children():c.free()
			var bg := ColorRect.new();bg.color=Color("26303b");bg.size=Vector2(768,432);gallery.add_child(bg)
			for i in range(start,mini(start+32,keys.size()*2)):
				var key := str(keys[i/2]);var tex := AssetStore.get_v2_foe_frame(key,i%2);assert(tex!=null)
				var index := i-start;var cell := Vector2((index%8)*96,(index/8)*100)
				var img := TextureRect.new();img.texture=tex;img.position=cell+Vector2((96-tex.get_width())/2,0);img.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;gallery.add_child(img)
				var label := Label.new();label.position=cell+Vector2(0,80);label.text=key+":"+str(i%2);label.add_theme_font_size_override("font_size",10);gallery.add_child(label)
				coverage.append("field:"+key+":"+str(i%2))
			await _frame("all-field-"+str(start))
		gallery.queue_free()
	var evidence := FileAccess.open(OUT+"/"+profile+"-coverage.json",FileAccess.WRITE)
	evidence.store_string(JSON.stringify({"covered":coverage,"fallbacks":AssetStore.audit_fallbacks},"  "));evidence.close()
	print("GLOBAL_ART_OK ",profile," ",coverage.size()," fallback calls: ",AssetStore.audit_fallbacks)
	assert(AssetStore.audit_fallbacks.is_empty())

	main.queue_free()
	await get_tree().process_frame
	get_tree().call_deferred("quit")

func _frame(name: String) -> void:
	for i in range(4): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image=get_viewport().get_texture().get_image()
	assert(img != null and not img.is_empty())
	img.save_png(OUT+"/"+name+".png")
	print("FRAME_OK ",name," ",img.get_size())
