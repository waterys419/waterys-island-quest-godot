extends Node
var main
var w
var failures := 0
func check(ok, label):
	print("OK " if ok else "FAIL ", label, " ", GameState.map_id, " ",GameState.px,",",GameState.py)
	if not ok: failures+=1
func _ready():
	call_deferred("run")
func frame(label):
	w._update_camera()
	w.queue_redraw()
	for i in range(5): await get_tree().process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	check(img.save_png(ProjectSettings.globalize_path("res://../review/"+label+".png"))==OK,label)
func walk(dx,dy,n):
	for i in n:
		if dy: w._step_y(dy,false)
		if dx: w._step_x(dx,false)
		GameState.push_trail(Vector2(GameState.px, GameState.py))
		GameState.face=1 if dy<0 else 0
		var before=GameState.map_id
		w.check_world_events()
		if GameState.map_id!=before: break
func drain():
	for i in 60:
		if not main.dialogue_box.active:break
		main.dialogue_box.advance()
func run():
	AudioManager._headless = true
	GameState.save_path = "user://rooms.json"
	SettingsManager.set_config_path("user://rooms.cfg")
	SettingsManager.reset_defaults()
	SettingsManager.art_style="v2"
	SettingsManager.graphics_quality="high"
	main=load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameState.new_game(0)
	GameState.qstate=2
	w=main.world_view
	main.enter_world("town_a",Vector2(68,151))
	check(w.can_stand(GameState.px,GameState.py),"old save rescue")
	for who in ["pip","smith","nell","fenna"]:
		var present=[]
		for data in DataStore.maps.values():
			for npc in data.get("npcs",[]):
				if npc.id==who:present.append(data.id)
		check(present.size()==1 and present[0] in ["pip_house","smithy","nell_shop","fenna_shop"],who+" unique "+str(present))
	for town in ["town_a","frozen_town","village_a"]:
		for pad in DataStore.get_map(town).pads:
			if not pad.has("target") or not pad.id.ends_with("_door") or pad.target in ["tea_house","warming_hut"]:continue
			var id=pad.target
			var shop=id in ["smithy","nell_shop","fenna_shop"]
			var x=pad.rect_tiles[0]*8+4
			var y=pad.rect_tiles[1]*8+22
			main.enter_world(town,Vector2(x,y))
			w.paused=true
			GameState.face=1
			check(w.can_stand(x,y),id+" approach")
			await frame(id+"-door")
			walk(0,-1,42)
			check(GameState.map_id==id,"walk in "+id)
			if GameState.map_id!=id:continue
			check(GameState.load_game() and GameState.map_id==id,"load autosave")
			w.load_map(id,Vector2(GameState.px,GameState.py))
			check(w.can_stand(GameState.px,GameState.py),"safe arrival")
			check(AssetStore.get_v2_tex("house/"+id+".png")!=null,"furnishings")
			walk(-1,0,25)
			check(GameState.px==95,"explore left")
			walk(1,0,50)
			check(GameState.px==145,"explore right")
			walk(-1,0,25)
			await frame(id)
			walk(0,-1,36)
			check(w.try_interact() and main.dialogue_box.active,"talk")
			main.dialogue_box.advance()
			if not shop:
				check(main.dialogue_box._full_text==DataStore.get_scene("pip_lookout" if id=="pip_house" else id)[0].lines[0] or main.dialogue_box._full_text.begins_with(DataStore.get_scene("pip_lookout" if id=="pip_house" else id)[0].lines[0]),"story text")
				await frame(id+"-story")
			drain()
			if shop:
				var menu=main.shop_menu
				if id!="smithy":
					check(main.choice_menu.active,"shelf choice")
					main.choice_menu.choose(0)
				check(menu.active and menu.shop_id==("brindle" if id=="smithy" else id.replace("_shop","_gear")),"shop open")
				if not menu.active:continue
				GameState.gold=400
				var gid=menu.stock_ids[0]
				GameState.gear_owned.erase(gid)
				menu.select_index(0)
				await frame(id+"-shop")
				var price=DataStore.get_gear(gid).price
				menu.buy_requested.emit()
				main.choice_menu.choose(0)
				drain()
				check(menu.active and GameState.gold==400-price and GameState.gear_owned.has(gid),"confirmed purchase")
				check(menu.buy_selected().reason=="owned","no duplicates")
				menu.close_shop()
				drain()
				if id!="smithy":
					check(w.try_interact(),"repeat talk")
					drain()
					main.choice_menu.choose(1)
					check(menu.active and menu.shop_id.ends_with("_supplies"),"supplies")
					await frame(id+"-supplies")
					var item=menu.stock_ids[0]
					var count=GameState.inv.get(item,0)
					menu.buy_requested.emit()
					main.choice_menu.choose(0)
					drain()
					check(GameState.inv.get(item,0)==count+1 and GameState.gold==400-price-DataStore.get_item(item).price,"supply purchase")
					menu.close_shop()
					drain()
			if w.map_data.get("display_flag","")!="":
				var flag=w.map_data.display_flag
				GameState.flags[flag]=true
				check(w._room_variant()==id+"_after" and AssetStore.get_v2_tex("house/"+id+"_after.png")!=null,"updated art")
				check(w.try_interact() and main.dialogue_box._full_text.begins_with(DataStore.get_scene(id+"_after")[0].lines[0]),"updated story")
				drain()
				walk(0,1,36)
				await frame(id+"-after")
				GameState.flags.erase(flag)
			check(not w.paused,"controls back")
			walk(0,1,55)
			check(GameState.map_id==town and w.is_pad_latched(id+"_door"),"exit latch")
			w.check_world_events()
			check(GameState.map_id==town and w.can_stand(GameState.px,GameState.py),"no bounce")
			walk(0,1,16)
			walk(0,-1,20)
			check(GameState.map_id==id,"re-enter")
	main.enter_world("secret_home",Vector2(216,122))
	w.paused=true
	GameState.face=1
	GameState.face=3
	var s=w.secret
	var flags=GameState.flags.duplicate(true)
	var frames={}
	var valid=true
	for i in 320:
		s.cat_time=i*0.05
		frames[s.cat_frame()]=true
		var pos=s.cat_position()
		valid=valid and w.can_stand(pos.x-8,pos.y-13)
	check(valid and frames.size()==8,"Franklin route and frames")
	s.cat_time=0.6
	await frame("home")
	check(w.try_interact() and "Mrrrp" in main.dialogue_box._full_text,"Franklin purr")
	main.dialogue_box.advance()
	await frame("purr")
	drain()
	w.paused=true
	w.load_map("secret_home",Vector2(168,166))
	s.cat_time=9.0
	await frame("nap")
	check(flags==GameState.flags,"no story changes")
	print("ROOMS failures ",failures)
	get_tree().quit(int(failures>0))
