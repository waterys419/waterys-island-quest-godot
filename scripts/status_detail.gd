extends "res://scripts/portrait_panel.gd"
## Individual party member, on the same grid as the party list.
const Status := preload("res://scripts/party_status.gd")
const RULE := Color("405977")

var row: Dictionary
var slots: Array
var gear_names: Array[String] = []
var hints: Array[String] = []
var progress: int
var capped: bool
var next_skill: String
var next_level: int
var _show_switch: bool
var _pad: bool
var _body: Image


func _ready() -> void:
	super()
	InputPrompts.changed.connect(_update_hints)


func set_member(mid: int, available: Array, can_switch: bool) -> void:
	row = Status.member(mid)
	slots = available
	_show_switch = can_switch
	progress = GameState.member_xp(mid)
	capped = row.level >= int(GameState.Leveling.data.cap)
	var unlock := GameState.Leveling.next_skill(row.role,row.level)
	next_level = int(unlock.get("level",0))
	next_skill = "" if unlock.is_empty() else str(DataStore.get_skill(int(unlock.skill)).name)
	gear_names.clear()
	for slot in slots:
		var id := GameState.get_equipped(mid,slot.key)
		gear_names.append(str(DataStore.get_gear(id).get("name","")) if id >= 0 else "")

	frame = Image.create(384,216,false,Image.FORMAT_RGBA8)
	frame.fill(INK)
	_profile()
	_equipment()
	_box(7,156,143,36)
	_stat(20,"ATK",GameState.base_atk_val(mid),GameState.gear_bonus(0,mid))
	_stat(87,"DEF",GameState.base_def_val(mid),GameState.gear_bonus(1,mid))
	_box(153,156,224,36)
	_text(165,161,"SKILLS",GOLD)
	_text(365,161,"%d learned" % GameState.member_learned_skills(mid).size(),IVORY,true)
	if next_skill.is_empty():
		_text(165,175,"All level skills learned",MUTED)
	else:
		_text(165,175,"Next  Lv %d" % next_level,MUTED)
		_text(365,175,next_skill,IVORY,true)
	_body = frame
	_update_hints(true)


func _profile() -> void:
	_box(7,5,143,148,true)
	for j in range(-28,28):
		var half := roundi(sqrt(28*28-(j+0.5)**2))
		frame.fill_rect(Rect2i(78-half,38+j,half*2,1),GOLD)
	_badge(row.role,123,37)
	var level := "Lv %d" % row.level
	var title: String = row.name
	if _width(title)+_width(level) > 113:
		title = title.left(14)+"..."
		while _width(title)+_width(level) > 113:
			title = title.left(-4)+"..."
	_text(18,70,title,GOLD)
	_text(139,70,level,IVORY,true)
	_meter(87,"HP",row.hp,row.max_hp,MINT if row.hp*4>row.max_hp else UiTheme.COL_DANGER)
	_meter(107,"EN",row.mp,row.max_mp,SKY)
	_meter(127,"XP",progress,progress+row.remaining,GOLD,capped)


func _meter(y: int, label: String, value: int, limit: int, tint: Color, full := false) -> void:
	_text(18,y,label,tint)
	_text(139,y,"MAX" if full else "%d / %d" % [value,limit],IVORY,true)
	frame.fill_rect(Rect2i(18,y+13,121,3),INK)
	var length := 121 if full else clampi(roundi(121.0*value/maxi(1,limit)),0,121)
	frame.fill_rect(Rect2i(18,y+13,length,3),tint)


func _stat(x: int, label: String, base: int, bonus: int) -> void:
	_text(x,161,label,MUTED)
	_text(x+53,161,str(base+bonus),GOLD,true)
	_text(x,175,str(base),IVORY)
	_text(x+27,175,"%+d" % bonus,MINT if bonus else MUTED)


func _equipment() -> void:
	_box(153,5,224,148)
	_text(165,12,"EQUIPMENT",GOLD)
	frame.fill_rect(Rect2i(165,27,200,1),RULE)
	var lines := []
	var count := 0
	for item in gear_names:
		var parts := UiTheme.wrap_display_lines([item if item else "--"],134.0)
		lines.append(parts)
		count += parts.size()
	var step := 120/count
	var y := 31
	for i in slots.size():
		_text(165,y,slots[i].label,MUTED)
		for line in lines[i]:
			_text(365,y,line,IVORY if gear_names[i] else MUTED,true)
			y += step


func _update_hints(force := false) -> void:
	if not visible or frame == null: return
	var cancel := "?"
	for binding in InputMap.action_get_events("cancel"):
		if InputPrompts.last_pad and binding is InputEventJoypadButton:
			cancel = InputPrompts.face_glyph(binding.button_index,InputPrompts.pad_name,InputPrompts.pad_guid)
			break
		if not InputPrompts.last_pad and binding is InputEventKey:
			cancel = InputPrompts.key_label(binding)
			break
	var labels: Array[String] = [InputPrompts.confirm_glyph(),cancel]
	if not force and labels == hints and _pad == InputPrompts.last_pad: return
	_pad = InputPrompts.last_pad
	hints = labels
	frame = _body.duplicate()
	if _show_switch:
		_text(18,198,"< >",GOLD)
		_text(48,198,"Member",MUTED)
	_hint(217,hints[0],"Equipment",SKY)
	_hint(322,hints[1],"Party",Color("ff9894"))
	frame.resize(768,432,Image.INTERPOLATE_NEAREST)
	frame.blend_rect(_portrait(row.role,104),Rect2i(0,0,104,104),Vector2i(104,24))
	_present()


func _hint(x: int, key: String, action: String, tint: Color) -> void:
	var w := maxi(14,_width(key)+6)
	if _pad:
		for j in range(-9,9):
			var half := roundi(sqrt(81-(j+0.5)**2))
			frame.fill_rect(Rect2i(x-12-half,204+j,half*2,1),tint)
			if absi(j*2+1) < 17: frame.fill_rect(Rect2i(x-11-half,204+j,half*2-2,1),INK)
	else:
		frame.fill_rect(Rect2i(x-w-5,197,w,14),tint)
		frame.fill_rect(Rect2i(x-w-4,198,w-2,12),INK)
	_text(x-5-(w+_width(key))/2,198,key,tint)
	_text(x,198,action,IVORY)
