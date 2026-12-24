extends RefCounted
## Mine-only rendering. Uses existing art, party/entity rendering and dock shader.
static func draw(w) -> void:
	var offset: Vector2 = -w.cam_offset * 2.0
	if is_instance_valid(w.cave_water):
		w.cave_water.visible=true
		w.cave_water.position=offset
		w.cave_water.material.set_shader_parameter("water_time",w.anim_t)
	var rails: Array=w.map_data.get("rail_route",[])
	for i in range(1,rails.size()):
		var a:=Vector2(rails[i-1][0]*16+8,rails[i-1][1]*16+8)+offset
		var b:=Vector2(rails[i][0]*16+8,rails[i][1]*16+8)+offset
		var along: Vector2=(b-a).normalized()
		var across:=Vector2(-along.y,along.x)
		for step in range(0,int(a.distance_to(b)),16):
			var center:=a+along*step
			w.draw_line(center-across*10,center+across*10,Color("#836345"),4)
		for side in [-1,1]:
			w.draw_line(a+across*side*7,b+across*side*7,Color("#c3b49a"),2)
	for pad in w.map_data.get("pads",[]):
		var r: Rect2=w._pad_rect_px(pad)
		var center:=r.get_center()*2+offset
		var tex: Texture2D=AssetStore.get_v2_ladder_tex() if pad.kind=="ladder" else AssetStore.get_v2_stone_x_pad_tex()
		if tex!=null:w.draw_texture_rect(tex,Rect2(center-Vector2(16,16),Vector2(32,32)),false)
		var guarded: bool = not w._active_pad_guard(pad).is_empty()
		var label := str(pad.get("label", "EXIT")) if pad.kind == "ladder" else "EXIT"
		if guarded: label = "GUARDED · DOWN"
		var half_width := 60 if guarded else 24
		w.draw_rect(Rect2(center+Vector2(-half_width,18),Vector2(half_width*2,17)),Color("#22201c"))
		w.draw_string(ThemeDB.fallback_font,center+Vector2(-half_width,31),label,HORIZONTAL_ALIGNMENT_CENTER,half_width*2,12,Color("#ffe3a5"))
	var drawables: Array=[]
	if GameState.map_id=="mine_e" and not GameState.flags.has("MELTED"):
		var center:=Vector2(16.5*16,10.8*16)+offset
		drawables.append({"y":center.y,"pos":center-Vector2(24,40),"size":Vector2(48,48),"tex":AssetStore.get_v2_ice_wall_tex()})
	w._append_common_dungeon_entities_v2(drawables,offset.x,offset.y,SettingsManager.high_quality())
	w._append_party_v2(drawables,offset.x,offset.y,false)
	drawables.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return float(a.y)<float(b.y))
	var shadow: Texture2D=AssetStore.get_soft_shadow_texture()
	for d in drawables:
		if SettingsManager.high_quality() and d.has("shadow") and shadow!=null:w.draw_texture_rect(shadow,d.shadow,false)
		if d.tex!=null:w.draw_texture_rect(d.tex,Rect2(d.pos,d.size),false)
	w._draw_cave_map_panel()


static func terrain(w, canvas: Node2D, area: Rect2i) -> void:
	var floor_color := Color(str(w.map_data.visual_palette[0]))
	var wall_color := Color(str(w.map_data.visual_palette[1]))
	var level := int(w.map_data.mine_floor)
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var tile: String=w._tile_char(x,y)
			var pos := Vector2(x*16,y*16)
			if tile=="~":continue
			var wall := tile=="O"
			var zone: String=["cave_d_b2","cave_d_b2","cave_d_b4","cave_d_b2"][level] if wall else ["mine_e","cave_d_b2","cave_d_b4","cave_d_b4"][level]
			var info: Dictionary=w._cached_dungeon_tile_variant(zone,"wall" if wall else "floor",posmod(x/2+y/2,3))
			var tex: Texture2D=info.tex
			var tint:=wall_color.lightened(0.4) if wall else floor_color.lightened(0.3)
			canvas.draw_rect(Rect2(pos,Vector2(16,16)),tint)
			if tex!=null:canvas.draw_texture_rect_region(tex,Rect2(pos,Vector2(16,16)),Rect2(posmod(x,2)*16,posmod(y,2)*16,16,16),tint)
			if wall:
				if w._tile_char(x,y+1)!="O":
					canvas.draw_rect(Rect2(pos+Vector2(0,5),Vector2(16,11)),wall_color.darkened(0.32))
					canvas.draw_line(pos+Vector2(0,5),pos+Vector2(16,5),wall_color.lightened(0.35),2)
					canvas.draw_line(pos+Vector2(0,15),pos+Vector2(16,15),wall_color.darkened(0.65),2)
				if w._tile_char(x-1,y)!="O":canvas.draw_line(pos,pos+Vector2(0,16),wall_color.lightened(0.22),2)
				if w._tile_char(x+1,y)!="O":canvas.draw_line(pos+Vector2(15,0),pos+Vector2(15,16),wall_color.darkened(0.4),2)
			elif level==1:
				w._draw_cave_dock(canvas,x,y,pos)
			elif tile=="P" or tile=="L":
				canvas.draw_rect(Rect2(pos+Vector2(2,-9),Vector2(12,25)),Color("#55544f"))
				canvas.draw_line(pos+Vector2(2,-9),pos+Vector2(14,-9),Color("#b7ada0"),2)
			if not wall and w._tile_char(x,y-1)=="O" and posmod(x,6)==0:
				canvas.draw_rect(Rect2(pos+Vector2(0,-3),Vector2(16,4)),Color("#8e6a43"))
				canvas.draw_rect(Rect2(pos+Vector2(2,0),Vector2(3,13)),Color("#664b32"))
