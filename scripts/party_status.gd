extends "res://scripts/portrait_panel.gd"
## The card list uses the same 384 x 216 grid as the pause menu. Composite
## portraits at native resolution after scaling the pixel artwork.
const PAGE := 4
const HELP := "View stats and equipment."

var first := 0
var selected := 0
var members: Array = []

static func member(mid: int) -> Dictionary:
	var level := GameState.member_lv(mid)
	var progress := GameState.member_xp(mid)
	var total := progress
	for previous in range(1,level):
		total += GameState.Leveling.threshold(previous)
	return {"name":GameState.member_name(mid), "role":GameState.member_role(mid),
		"level":level, "hp":GameState.member_hp(mid), "max_hp":GameState.member_max_hp(mid),
		"mp":GameState.member_en(mid), "max_mp":GameState.member_max_en(mid),
		"exp":total, "remaining":maxi(0,GameState.need_xp(mid)-progress)}


static func number(value: int) -> String:
	var digits := str(value)
	for i in range(digits.length()-3,0,-3):
		digits = digits.insert(i,",")
	return digits


static func next_text(row: Dictionary) -> String:
	return "--" if row.level >= int(GameState.Leveling.data.cap) else number(row.remaining)


func set_party(rows: Array, index: int) -> void:
	members = rows
	first = 0
	select(index)


func select(index: int) -> void:
	selected = clampi(index,0,members.size()-1)
	first = clampi(first,maxi(0,selected-PAGE+1),selected)
	_render()


func display_name(full_name: String) -> String:
	if _width(full_name) <= 124: return full_name
	var prefix := full_name.left(18)
	while _width(prefix+"...") > 124:
		prefix = prefix.left(-1)
	return prefix+"..."


func _stat(x: int, y: int, tag: String, value: String, color: Color) -> void:
	_text(x,y,tag,MUTED)
	_text(x+37,y,":",MUTED)
	_text(x+122,y,value,color,true)


func _card(row: Dictionary, y: int, h: int, active: bool) -> void:
	_box(14,y,361,h,active)
	var cy := y+h/2
	if active: _arrow(5,cy,Vector2i.RIGHT)
	var radius := (h-10)/2 + 1
	for j in range(-radius,radius):
		var half := roundi(sqrt(radius*radius-(j+0.5)*(j+0.5)))
		frame.fill_rect(Rect2i(46-half,cy+j,2*half,1),GOLD if active else Color("82a5bd"))
	var spacing := 12 if h < 48 else 17
	var top := cy-spacing-6
	var title := display_name(row.name)
	_text(79,top,title,GOLD if active else IVORY)
	_stat(211,top,"LV",number(row.level),IVORY)
	_stat(79,cy-6,"HP",number(row.hp)+"/"+number(row.max_hp),MINT if row.hp*4>row.max_hp else UiTheme.COL_DANGER)
	_stat(211,cy-6,"MP",number(row.mp)+"/"+number(row.max_mp),SKY)
	_stat(79,cy+spacing-6,"EXP",number(row.exp),IVORY)
	_stat(211,cy+spacing-6,"Next",next_text(row),IVORY)
	_badge(row.role,355,cy)
	if h >= 48:
		for meter in [[79,row.hp,row.max_hp,MINT],[211,row.mp,row.max_mp,SKY]]:
			frame.fill_rect(Rect2i(meter[0],cy+6,122,2),INK)
			frame.fill_rect(Rect2i(meter[0],cy+6,roundi(122.0*meter[1]/maxi(1,meter[2])),2),meter[3])


func _render() -> void:
	frame = Image.create(384,216,false,Image.FORMAT_RGBA8)
	frame.fill(INK)
	_text(15,3,"PARTY STATUS",GOLD)
	frame.fill_rect(Rect2i(115,9,203,1),Color("476080"))
	for x in [115,318]:
		for i in range(-2,3):
			var w := 2-absi(i)
			frame.fill_rect(Rect2i(x-w,9+i,w*2+1,1),GOLD)
	_text(372,3,"%d / %d" % [selected+1,members.size()],IVORY,true)
	var count := mini(PAGE,members.size())
	var height := mini(62,172/count-2) & ~1
	var top := 19+(172-count*(height+2))/2
	for i in count:
		_card(members[first+i],top+i*(height+2),height,first+i==selected)
	_box(14,191,361,22)
	_text(25,196,HELP,IVORY)
	if first>0: _arrow(344,201,Vector2i.UP)
	if first+count<members.size(): _arrow(361,200,Vector2i.DOWN)
	frame.resize(768,432,Image.INTERPOLATE_NEAREST)
	for i in count:
		var side := height-10
		var pos := Vector2i(40+52-side,2*(top+i*(height+2)+5))
		frame.blend_rect(_portrait(members[first+i].role,2*side),Rect2i(0,0,2*side,2*side),pos)
	_present()
