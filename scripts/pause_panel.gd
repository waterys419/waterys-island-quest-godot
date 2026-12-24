extends "res://scripts/portrait_panel.gd"
## Main pause page. Submenus keep their own input and panel layouts.
const Status := preload("res://scripts/party_status.gd")
const PAGE := 8
const HELP := {
	"Magic":"Use a field skill.", "Items":"Use an item.", "Key Items":"Review lens controls.",
	"Equip":"Change equipment.", "Status":"Inspect party members.", "Talk":"Talk to your companions.",
	"Settings":"Adjust game settings.", "Save":"Choose a save slot.",
	"Return to Main Menu":"Return to the title screen.", "Rename":"Change your hero's name.",
	"Debug Room":"Enter the Debug Room.", "Close":"Resume your journey.",
	"Spire Test":"Choose a Spire floor.", "Mossback Test":"Tour the Mossback Woods.", "Leave Room":"Return to your adventure.",
	"Leave Test":"Restore your adventure."
}

var commands: Array[String] = []
var first := 0
var selected := 0
var party: Array = []
var reserve: Array = []
var hints: Array[String] = []
var _pad := false
var _minute := -1


func _ready() -> void:
	super()
	InputPrompts.changed.connect(_device_changed)


func _process(_delta: float) -> void:
	if is_visible_in_tree() and _minute != int(GameState.play_seconds)/60:
		_render()


func _device_changed() -> void:
	if not is_visible_in_tree(): return
	if _pad != InputPrompts.last_pad or hints != InputPrompts.action_pair():
		_render()


func populate(options: Array[String], index: int) -> void:
	commands = options
	var active := GameState.active_party_ids()
	party = active.map(Status.member)
	reserve.clear()
	if GameState.gamersnacks_joined and GameState.GAMER_MEMBER not in active:
		reserve.append(Status.member(GameState.GAMER_MEMBER))
	select(index)


func select(index: int) -> void:
	selected = index
	first = clampi(first,maxi(0,index-PAGE+1),index)
	_render()


func caption(command: String) -> String:
	return "To Title" if command == "Return to Main Menu" else command


func _commands() -> void:
	_box(4,3,122,110,true)
	for i in range(first,mini(first+PAGE,commands.size())):
		var y := 6+(i-first)*13
		if i == selected:
			frame.fill_rect(Rect2i(7,y,116,13),Color("385576"))
			frame.fill_rect(Rect2i(7,y,2,13),GOLD)
			_arrow(13,y+6,Vector2i.RIGHT)
		_text(24,y,caption(commands[i]),GOLD if i==selected else IVORY)
	if first > 0: _arrow(114,13,Vector2i.UP)
	if first+PAGE < commands.size(): _arrow(114,101,Vector2i.DOWN)


func _short(text: String, pixels: int) -> String:
	if _width(text) <= pixels: return text
	while _width(text+"...") > pixels and not text.is_empty():
		text = text.left(-1)
	return text+"..."


func _meter(x: int, y: int, end: int, label: String, amount: int, maximum: int, color: Color) -> void:
	_text(x,y,label,color)
	_text(end,y,"%d/%d" % [amount,maximum],IVORY,true)
	if end-x > 105:
		var length := end-x-93
		frame.fill_rect(Rect2i(x+23,y+5,length,3),INK)
		frame.fill_rect(Rect2i(x+23,y+5,roundi(length*float(amount)/maxi(1,maximum)),3),color)


func _card(row: Dictionary, y: int, height: int) -> void:
	var wide := reserve.is_empty()
	_box(128,y,252 if wide else 150,height)
	var x := 136+height if wide else 180
	var end := 335 if wide else 270
	var level := "Lv %d" % row.level
	var step := (height-8)/3
	var top := y+height/2-step-6
	if wide:
		_text(x,top,_short(row.name,end-x-_width(level)-4),GOLD)
		_text(end,top,level,MUTED,true)
	else:
		_text(x,top,_short(row.name,end-x),GOLD)
		_text(154-_width(level)/2,y+height-15,level,MUTED)
	_meter(x,top+step,end,"HP",row.hp,row.max_hp,MINT if row.hp*4>row.max_hp else UiTheme.COL_DANGER)
	_meter(x,top+step*2,end,"EN",row.mp,row.max_mp,SKY)
	if wide: _badge(row.role,358,y+height/2)


func _reserves() -> void:
	if reserve.is_empty(): return
	_text(287,5,"RESERVE",GOLD)
	for i in reserve.size():
		var row: Dictionary = reserve[i]
		var y := 20+60*i
		_box(280,y,100,59)
		_text(287,y+5,_short(row.name,86),IVORY)
		_text(287,y+17,"Lv %d"%row.level,MUTED)
		_meter(287,y+29,373,"HP",row.hp,row.max_hp,MINT)
		_meter(287,y+41,373,"EN",row.mp,row.max_mp,SKY)


func location() -> Array[String]:
	var mid := GameState.map_id
	var data := DataStore.get_map(mid)
	var place := str(data.get("name",mid)).replace("’","'").replace(" — "," - ")
	var era := str(data.get("era","present"))
	var island := str(DataStore.get_map("ow_"+era).get("name",""))
	var region := island+" / "+era.capitalize()
	if data.has("spire_floor"):
		region = "The Endless Spire"
		place = place.trim_prefix("Spire ")
	elif mid.begins_with("secret_"):
		region = "Secret Island"
		place = {"secret_home":"Waterys' House","secret_loft":"Loft"}.get(mid,"Shore")
	elif mid in ["debug_room","portal_hub"]:
		region = ""
	elif place == island:
		region = era.capitalize()
	return [place,region]


func _info() -> void:
	_minute = int(GameState.play_seconds)/60
	_box(4,114,122,31)
	_text(13,117,"TIME",MUTED)
	_text(117,117,"%02d:%02d"%[_minute/60,_minute%60],IVORY,true)
	_text(13,130,"GOLD",GOLD)
	_text(117,130,Status.number(GameState.gold),IVORY,true)
	_box(4,146,150,46)
	var area := location()
	var lines := UiTheme.wrap_display_lines([area[0]],134)
	var dense := lines.size() > 2
	for i in lines.size():
		_text(12,147+11*i if dense else 150+12*i,lines[i],IVORY)
	_text(12,180 if dense else 175,area[1],SKY)
	_box(156,146,224,46)
	var goal := GameState.get_current_goal()
	var objective := "%s %s"%[goal.line1,goal.line2]
	var wrapped := UiTheme.wrap_display_lines([objective],206)
	var y := 151+(3-wrapped.size())*6
	frame.fill_rect(Rect2i(161,151,2,36),GOLD)
	for line in wrapped:
		_text(168,y,line,IVORY)
		y += 12


func _render() -> void:
	frame = Image.create(384,216,false,Image.FORMAT_RGBA8)
	frame.fill(INK)
	_commands()
	var height := 46 if party.size()==3 else 64
	var top := 3+(142-party.size()*(height+2)+2)/2
	for i in party.size(): _card(party[i],top+i*(height+2),height)
	_reserves()
	_info()
	_pad = InputPrompts.last_pad
	hints = InputPrompts.action_pair()
	_text(10,198,HELP[commands[selected]],IVORY)
	_hint(265,hints[0],"Select",SKY,_pad)
	_hint(341,hints[1],"Close",Color("ff9894"),_pad)
	frame.resize(768,432,Image.INTERPOLATE_NEAREST)
	for i in party.size():
		var side := (height-10)*2 if reserve.is_empty() else (height-20)*2
		var center := 135+side/4 if reserve.is_empty() else 154
		var pos := Vector2i(2*center-side/2,2*(top+i*(height+2)+4))
		frame.blend_rect(_portrait(party[i].role,side),Rect2i(0,0,side,side),pos)
	_present()
