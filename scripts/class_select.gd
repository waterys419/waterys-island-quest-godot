class_name ClassSelect
extends "res://scripts/portrait_panel.gd"

signal class_chosen(cls_id: int)
signal cancelled

var _sel := 0
var _anim_t := 0.0
var _backdrop: Image


func _ready() -> void:
	super()
	refresh()


func refresh() -> void:
	frame = Image.create(384,216,false,Image.FORMAT_RGBA8)
	frame.fill(INK)
	var count := DataStore.classes.size()
	var spacing := 360 / count
	_text(14,5,"CHOOSE YOUR HERO",GOLD,false,_atlas)
	frame.fill_rect(Rect2i(144,11,181,1),Color("476080"))
	_text(370,5,"%d / %d" % [_sel+1,count],IVORY,true,_atlas)
	for i in count:
		var cx := 12 + spacing*i + spacing/2
		var active := i == _sel
		var title := str(DataStore.get_class_data(i).name)
		_box(cx-spacing/2,23,spacing,91,active)
		_text(cx-_width(title)/2,96,title,GOLD if active else IVORY,false,_atlas)
		if active:
			_arrow(cx,17,Vector2i.DOWN)
			for dy in range(-31,31):
				var half := roundi(sqrt(31*31 - (dy+0.5)*(dy+0.5)))
				frame.fill_rect(Rect2i(cx-half,58+dy,2*half,1),GOLD)
	var cur := DataStore.get_class_data(_sel)
	_box(12,118,360,70)
	_badge(cur.key,334,141)
	_text(62,126,cur.desc,IVORY)
	_text(62,146,"HP %d   EN %d   ATK %d   DEF %d" % [
		cur.base_hp,cur.base_en,cur.base_atk,cur.base_def], GOLD)
	var skills: Array[String] = []
	for sid in cur.skills:
		skills.append(DataStore.get_skill(int(sid)).name)
	var kit := ", ".join(skills)
	_text(192-_width(kit)/2,168,kit,SKY)
	var prompt := "Left/Right: choose    Confirm: pick    Cancel: title"
	_text(192-_width(prompt)/2,195,prompt,MUTED)
	frame.resize(768,432,Image.INTERPOLATE_NEAREST)
	for i in count:
		var x := 2*(12 + spacing*i + spacing/2 - 30)
		var face := _portrait(DataStore.get_class_data(i).key,120)
		frame.blend_rect(face,Rect2i(0,0,120,120),Vector2i(x,56))
	_backdrop = frame
	_preview()


func _process(delta: float) -> void:
	if not visible: return
	var step := int(_anim_t*6)
	_anim_t += delta
	if int(_anim_t*6) != step:
		_preview()


func _preview() -> void:
	var role := str(DataStore.get_class_data(_sel).key)
	var step := int(_anim_t*6)
	var dir: int = [0,2,0,3][(step/5)%4]
	var sprite: Texture2D
	if SettingsManager.art_style == "v2" and AssetStore.has_art_v2:
		sprite = AssetStore.get_v2_char_frame(role,dir,step,true)
	if not sprite:
		sprite = AssetStore.get_character_frame(role,dir,step%2).tex
	var pic := sprite.get_image()
	pic.convert(Image.FORMAT_RGBA8)
	pic.resize(64*pic.get_width()/pic.get_height(),64,Image.INTERPOLATE_NEAREST)
	frame = _backdrop.duplicate()
	frame.blend_rect(pic,Rect2i(Vector2i.ZERO,pic.get_size()),Vector2i(74-pic.get_width()/2,252))
	_present()


func handle_input() -> void:
	if not visible:
		return
	if Input.is_action_just_pressed("move_left") and _sel > 0:
		_sel -= 1
		AudioManager.play_sfx("move")
		refresh()
	elif Input.is_action_just_pressed("move_right") and _sel + 1 < DataStore.classes.size():
		_sel += 1
		AudioManager.play_sfx("move")
		refresh()
	elif Input.is_action_just_pressed("cancel"):
		AudioManager.play_sfx("cancel")
		cancelled.emit()
	elif Input.is_action_just_pressed("confirm"):
		AudioManager.play_sfx("confirm")
		class_chosen.emit(_sel)
