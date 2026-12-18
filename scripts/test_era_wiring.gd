extends Node
const R=preload("res://scripts/era_render_rules.gd")
var checks:=0
var failed:=false
func check(ok:bool,message:String)->void:
	checks+=1
	if not ok:failed=true;push_error(message)
func _ready()->void:call_deferred("run")
func run()->void:
	GameState.save_path="user://era-wiring-test.json";GameState.new_game(0);GameState.join_waterys();GameState.join_gamersnacks();GameState.flags.HEARTH=true;GameState.flags.THORNHORN=true
	var world=load("res://scripts/world_view.gd").new();add_child(world);world.set_process(false);world.hide()
	var count:={"roads":0,"fences":0,"ice":0,"counter":0,"pads":0,"maps":0,"glows":0}
	for id in DataStore.maps:
		var data:Dictionary=DataStore.maps[id]
		if str(data.get("era","")) not in ["past","future"]:continue
		count.maps+=1;world.load_map(id,Vector2(28,95))
		var unchanged:=JSON.stringify(data)
		for row in data.rows:
			for ch in row:
				if id=="ow_past" and ch==".":
					count.roads+=1;check(R.overworld_terrain(id,ch)=="path","Past road uses path")
				if id=="ow_future" and ch=="L":count.fences+=1
				if id=="ow_future" and ch=="k":check(R.overworld_terrain(id,ch)=="sand","Future sand routed")
				if id=="frozen_coast" and ch=="I":
					count.ice+=1;check(R.module_file(id,"future",ch).is_empty(),"Ocean ice single stamp")
				if id=="village_a" and ch=="C":
					count.counter+=1;check(R.module_file(id,"past",ch)=="house/counter.png","Fenna counter art")
		if not id.begins_with("ow_"):
			var pads:Array=world.era_pad_visuals(Vector2(-12,-8));count.pads+=pads.size()
			check(pads.size()==data.get("pads",[]).filter(func(p):return p.get("kind","")!="ladder").size(),"Every non-ladder pad has art "+id)
			for p in pads:check(p.tex!=null and p.rect.has_area(),"Pad texture and footprint "+p.id)
			if id=="warming_hut":check(pads[0].tex.get_size()==Vector2(32,16),"Threshold state sheet cropped to one frame")
			var glows:Array=world.era_glow_entries(Vector2.ZERO);count.glows+=glows.size()
			for npc in data.get("npcs",[]):
				if npc.sprite=="crystal":check(glows.any(func(g):return g.kind=="crystal"),"Every save crystal glows")
			var drawables:Array=[];world.ERA_SCENERY.append_scenery(world,drawables,Vector2.ZERO);world._append_party_v2(drawables,0,0,false)
			for entry in drawables:
				var before:Dictionary=entry.duplicate();R.ensure_shadow(entry)
				if entry.get("tex")!=null:check(entry.has("shadow") and entry.shadow.has_area(),"Actors/scenery have shadow")
				if before.has("shadow"):check(before.shadow==entry.shadow,"Existing party/chest shadow preserved")
		else:
			for pad in data.pads:
				var rect:Rect2=world.overworld_label_rect(pad)
				check(rect.position.y>world._pad_rect_px(pad).get_center().y*2,"Labels below entrance/arrival")
				check(world._overworld_label_font()==UiTheme.get_pixel_font(),"Real game font")
		var mood:=R.battle_mood(id,str(data.era))
		check(mood!="battle" or id=="old_forest","No accidental Present-green battle mood "+id)
		check(JSON.stringify(data)==unchanged,"Map data untouched "+id)
	check(count=={"roads":688,"fences":32,"ice":274,"counter":3,"pads":32,"maps":34,"glows":13},"Audited fixture totals: "+str(count))
	check(R.module_file("boardroom","future","d")=="future/desk.png","Unapproved table art unchanged")
	check(R.module_file("ice_cave","future","I")=="future/ice-block.png","Real inland ice obstacles retained")
	for ends in [[".","C",0],["C","C",32],["C",".",64]]:
		check(R.module_region("house/counter.png",21,16,ends[0],ends[1])==Rect2(ends[2],0,32,32),"Counter uses whole matching end/center cell")
	var lighting=load("res://scripts/hd2d_lighting_layer.gd").new();add_child(lighting)
	lighting.set_mood("era_snow");check(not lighting._fx_node.is_grove and lighting._fx_node.is_cold,"Snow has cold motes, no green fireflies")
	lighting.set_mood("battle");check(lighting._fx_node.is_grove and not lighting._fx_node.is_cold,"Present battle unchanged")
	lighting.free();world.free()
	print("ERA_WIRING_OK checks=%d totals=%s"%[checks,str(count)] if not failed else "ERA_WIRING_FAILED")
	get_tree().quit(1 if failed else 0)
