extends RefCounted
## Visual routing only; never modifies tiles, collision, events or saves.
static func overworld_terrain(map_id:String,ch:String)->String:
	if map_id=="ow_future":return "water" if ch=="I" else ("path" if ch=="m" else ("sand" if ch=="k" else "ground"))
	if map_id=="ow_past":return "water" if ch=="~" else ("path" if ch in [".","="] else ("sand" if ch=="s" else "ground"))
	return "water" if ch=="~" else ("path" if ch=="=" else ("sand" if ch=="s" else "grass"))
static func module_file(map_id:String,era:String,ch:String)->String:
	if map_id=="boardroom" and ch=="C":return "" # one continuous table in the scenery pass
	if map_id=="village_a" and ch=="C":return "house/counter.png"
	if map_id=="warming_hut" and ch=="C":return "house/counter.png"
	if map_id=="frozen_coast" and ch=="I":return ""
	if era=="future":
		var module:String={"I":"ice-block","L":"metal-block","d":"desk","C":"desk","S":"cabinet"}.get(ch,"")
		return "future/"+module+".png" if not module.is_empty() else ""
	return "past/rail.png" if ch=="F" else ""
static func margin_texture(map_id:String)->String:
	if map_id=="frozen_town":return "future/town/ground-variants.png"
	if map_id=="frozen_coast":return "future/coast/ice-variants.png"
	return ""
static func battle_mood(map_id:String,era:String)->String:
	if map_id in ["past_cave","deep_hollow","hollow_b2","hollow_b3","ice_cave"]:return "era_cavern"
	if map_id in ["past_temple","past_shrine","buried_ruins","snowstorm_tower","tower_2f","tower_3f","boardroom","locked_shrine","locked_shrine_b1","locked_shrine_b2","locked_shrine_b3","locked_shrine_b4"] or map_id.begins_with("spire_"):return "ruins_battle"
	if era=="future":return "town" if map_id=="warming_hut" else "era_snow"
	return "battle" if map_id=="old_forest" else "town"
static func ensure_shadow(entry:Dictionary)->void:
	if entry.has("shadow") or entry.get("tex")==null:return
	var size:Vector2=entry.size
	var width:=clampf(size.x*0.72,18,64)
	var center:=Vector2(float(entry.pos.x)+size.x/2,float(entry.y))
	entry.shadow=Rect2(center-Vector2(width/2,5),Vector2(width,12))

static func module_region(file:String,tx:int,ty:int,left:String,right:String)->Rect2:
	if file=="house/counter.png":
		# Native 96x32 strip: complete left/middle/right cells, not a top-half crop.
		var column:=0 if left!="C" else (2 if right!="C" else 1)
		return Rect2(column*32,0,32,32)
	return Rect2(posmod(tx,2)*16,posmod(ty,2)*16,16,16)
