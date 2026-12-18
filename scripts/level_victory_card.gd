extends "res://scripts/portrait_panel.gd"
## Snapshot the paid rewards once. Advancing a page never touches the party.
const MAX_BODY := 140
const MEMBER_HEIGHT := 35
const LINE_HEIGHT := 17
var pages: Array[Dictionary] = []
var page := 0
var _glyph := ""


func _ready() -> void:
	super()
	position = Vector2(8,8)
	size = Vector2(368,200)
	InputPrompts.changed.connect(_device_changed)


func _device_changed() -> void:
	if visible and _glyph != InputPrompts.confirm_glyph(): _render()


func _new_page(title: String) -> void:
	pages.append({"title":title, "rows":[], "height":0})


func _line(kind: String, text: String) -> void:
	for line in UiTheme.wrap_display_lines([text],310):
		if pages.back().height + LINE_HEIGHT > MAX_BODY:
			_new_page("Skills" if kind=="skill" else pages.back().title)
		pages.back().rows.append({"kind":kind,"text":line})
		pages.back().height += LINE_HEIGHT


func configure(xp: int, gold: int, rewards: Dictionary, party: Array, living: Array, loot: Array) -> void:
	pages.clear()
	page = 0
	var skills: Array[String] = []
	if xp > 0 and not party.is_empty():
		_new_page("Experience")
		for mid in party:
			var who := GameState.member_name(mid)
			var capped := not rewards.has(mid) and GameState.member_lv(mid) >= int(GameState.Leveling.data.cap)
			var earned := "Max level" if capped else "+%d EXP" % xp
			if mid not in living: earned = "Down - no EXP"
			var row := {"kind":"member", "name":who, "role":GameState.member_role(mid),
				"xp":earned, "gained":mid in living and not capped, "level":"", "stats":""}
			if rewards.has(mid):
				var gain: Dictionary = rewards[mid]
				row.level = "LEVEL UP  %d -> %d" % [gain.from,gain.level]
				row.stats = "HP +%d   EN +%d   ATK +%d   DEF +%d" % gain.gains
				for sid in gain.skills:
					var skill := GameState.skill_for_member(mid,int(sid))
					skills.append("%s learned %s" % [who,skill.name])
				for gate in gain.milestones:
					var effect: Dictionary = GameState.Leveling.data.milestones[row.role][str(gate)]
					var ability := str(DataStore.get_skill(int(effect.skill)).get("name","Skill"))
					var upgrade := "-1 EN" if effect.has("discount") else ("heals the party" if effect.has("party_heal") else "guards an ally")
					skills.append("%s - %s: %s" % [who,ability,upgrade])
			pages.back().rows.append(row)
			pages.back().height += MEMBER_HEIGHT
		# Keep short skill lists with the gains, longer lists under their own heading.
		if pages.back().height + skills.size()*LINE_HEIGHT > MAX_BODY: _new_page("Skills")
		for line in skills: _line("skill",line)
	if not loot.is_empty() or gold>0:
		_new_page("Gold" if loot.is_empty() else ("Items and gold" if gold>0 else "Items"))
		for item in loot: _line("item",str(item))
		if gold>0: _line("gold","+%d gold" % gold)
	if pages.is_empty():
		_new_page("")
		_line("none","Battle won!")
	show()
	_render()


func advance() -> bool:
	if page+1 >= pages.size(): return false
	page += 1
	_render()
	return true


func _render() -> void:
	var current := pages[page]
	var height := int(current.height)+60
	var top := (200-height)/2
	frame = Image.create(368,200,false,Image.FORMAT_RGBA8)
	_box(0,top,368,height)
	_text(13,top+7,"VICTORY",GOLD)
	_text(78,top+7,current.title,IVORY)
	_text(354,top+7,"%d / %d" % [page+1,pages.size()],MUTED,true)
	frame.fill_rect(Rect2i(12,top+23,344,1),Color("476080"))
	var y := top+28
	for row in current.rows:
		if row.kind=="member":
			_badge(row.role,30,y+16)
			var baseline := y+10 if row.level.is_empty() else y+3
			_text(54,baseline,row.name,IVORY)
			_text(160,baseline,row.level,GOLD)
			_text(350,baseline,row.xp,MINT if row.gained else MUTED,true)
			_text(54,y+19,row.stats,SKY)
			y += MEMBER_HEIGHT
		else:
			var color := GOLD if row.kind=="gold" else (MINT if row.kind=="skill" else IVORY)
			frame.fill_rect(Rect2i(18,y+5,4,4),color)
			_text(30,y+1,row.text,color)
			y += LINE_HEIGHT
	frame.fill_rect(Rect2i(12,y+5,344,1),Color("476080"))
	_glyph = InputPrompts.confirm_glyph()
	var action := "Next" if page+1<pages.size() else "Continue"
	_text(354,y+10,"[%s]  %s" % [_glyph,action],GOLD,true)
	_present()
