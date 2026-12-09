extends RefCounted
# Shrine-only drawing keeps the Mine expansion and the approved cave isolated.
static func draw_world(w) -> void:
	var floor_id: int = int(w.map_data.shrine_floor)
	var ox: float = -w.cam_offset.x*2.0
	var oy: float = -w.cam_offset.y*2.0
	var palettes := [[Color("#c6c6ab"),Color("#69705f"),Color("#e9d5a6")],[Color("#b7c7c2"),Color("#5b6567"),Color("#a6d8cb")],[Color("#ae9e94"),Color("#585358"),Color("#bc9dc8")],[Color("#e0c39c"),Color("#655d59"),Color("#ffd294")]]
	var colors: Array = palettes[floor_id]
	if is_instance_valid(w.cave_water):
		w.cave_water.visible=true
		w.cave_water.position=Vector2(ox,oy)
		w.cave_water.material.set_shader_parameter("water_time",w.anim_t)
	var objects: Array=[]
	var shadow_tex=AssetStore.get_soft_shadow_texture()
	var pillars=AssetStore.get_v2_zone_pillar_tex("shrine_f")
	var min_x: int=maxi(0,int(w.cam_offset.x/8)-2)
	var max_x: int=mini(w.map_w,int((w.cam_offset.x+384)/8)+2)
	var min_y: int=maxi(0,int(w.cam_offset.y/8)-6)
	var max_y: int=mini(w.map_h,int((w.cam_offset.y+216)/8)+6)
	for y in range(min_y,max_y):
		for x in range(min_x,max_x):
			var ch: String=w._tile_char(x,y)
			var pos:=Vector2(x*16+ox,y*16+oy)
			var rect:=Rect2(pos,Vector2(16,16))
			var src:=Rect2(posmod(x,2)*16,posmod(y,2)*16,16,16)
			if ch=="~":continue
			if ch=="O":
				w.draw_rect(rect,Color("#171b1c") if floor_id<2 else Color("#171619"))
				var rock=AssetStore.get_v2_ch2_tile_variant("mine_e","wall",posmod(x/2+y/2,3)).tex
				if rock!=null:w.draw_texture_rect_region(rock,rect,src,Color("#77716a"))
				# Visible layered stone faces, with the lit floor below the raised edge.
				if w._tile_char(x,y+1) not in ["O","~"]:
					w.draw_rect(Rect2(pos+Vector2(0,10),Vector2(16,6)),colors[1])
					w.draw_line(pos+Vector2(0,10),pos+Vector2(16,10),colors[1].lightened(0.22),2)
					w.draw_rect(Rect2(pos+Vector2(0,16),Vector2(16,5)),Color(0,0,0,0.27))
				if w._tile_char(x+1,y) not in ["O","~"]:w.draw_line(pos+Vector2(15,0),pos+Vector2(15,16),colors[1],2)
				if w._tile_char(x-1,y) not in ["O","~"]:w.draw_line(pos,pos+Vector2(0,16),colors[1],2)
				continue
			var variant: int=posmod(x/2*5+y/2*7,3)
			var tex=AssetStore.get_v2_ch2_tile_variant("shrine_f","floor",variant).tex
			if floor_id in [1,2]:
				tex=AssetStore.get_v2_tex("future/shrine/floor-variants.png" if floor_id==1 else "future/ruins/floor-variants.png")
				src.position.x+=variant*32
			if ch==".":
				tex=AssetStore.get_v2_grove_floor_variant(posmod(x/2*5+y/2*7,6))
			if tex!=null:w.draw_texture_rect_region(tex,rect,src,Color("#adbf91") if ch=="." else colors[0])
			else:w.draw_rect(rect,colors[0])
			# Real paved borders, not scattered decorative marks.
			for side in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				if w._tile_char(x+side.x,y+side.y)=="~":
					var start:=pos+Vector2(16 if side.x>0 else 0,16 if side.y>0 else 0)
					w.draw_line(start,start+Vector2(0,16) if side.x!=0 else start+Vector2(16,0),colors[2],3)
			if ch=="P" and pillars!=null:
				var foot:=pos+Vector2(8,14)
				objects.append({"y":foot.y,"pos":foot-Vector2(24,76),"size":Vector2(48,80),"tex":pillars,"shadow":Rect2(foot+Vector2(-12,-5),Vector2(40,16))})
	for pad in w.map_data.pads:
		var box: Rect2=w._pad_rect_px(pad)
		var center: Vector2=box.get_center()*2+Vector2(ox,oy)
		var tex=AssetStore.get_v2_ladder_tex() if pad.kind=="ladder" else AssetStore.get_v2_stone_x_pad_tex()
		if tex!=null:w.draw_texture_rect(tex,Rect2(center-Vector2(18,18),Vector2(36,36)),false)
		if center.x < -20 or center.x > 788 or center.y < -40 or center.y > 460:continue
		center.x=clampf(center.x,62,706)
		var label: String=str(pad.get("label",""))
		if pad.has("guard_slot"):
			for foe in w.map_data.foes:
				if int(foe.slot)==int(pad.guard_slot) and not w._cave_foe_cleared(foe):label="GUARDED · DOWN"
		w.draw_rect(Rect2(center+Vector2(-60,20),Vector2(120,18)),Color("#191e22"))
		w.draw_string(ThemeDB.fallback_font,center+Vector2(-55,33),label,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#f4e1b9"))
	w.last_portal_screen_pos=Vector2.ZERO
	if w.map_data.has("altar_tile"):
		var a: Array=w.map_data.altar_tile
		var foot:=Vector2((float(a[0])+1)*16+ox,(float(a[1])+1.8)*16+oy)
		var tex=AssetStore.get_v2_shrine_altar_tex(GameState.flags.has("WARDEN"))
		var glow=AssetStore.get_radial_glow_texture(Color(1,0.63,0.22,0.5),"shrine_expansion_altar")
		w.draw_texture_rect(glow,Rect2(foot-Vector2(65,90),Vector2(130,130)),false)
		objects.append({"y":foot.y,"pos":foot-Vector2(32,60),"size":Vector2(64,64),"tex":tex})
		w.last_portal_screen_pos=foot-Vector2(0,32)
	w._append_common_dungeon_entities_v2(objects,ox,oy,SettingsManager.high_quality())
	w._append_party_v2(objects,ox,oy,false)
	objects.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return float(a.y)<float(b.y))
	for d in objects:
		if d.has("shadow") and shadow_tex!=null:w.draw_texture_rect(shadow_tex,d.shadow,false)
		if d.tex!=null:w.draw_texture_rect(d.tex,Rect2(d.pos,d.size),false)
	w._draw_cave_map_panel()
