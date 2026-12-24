extends Control
## One entry per live slot, in BattleStage's 768 x 432 pixel grid.
const GOLD := Color("f5d451")
const WHITE := Color("f6f8ff")
const TAG_WIDTH := 94
const TAG_HEIGHT := 22
const MOSS_HEIGHT := 17
const BOSS_WIDTH := 254
const PHASE_COLOR := Color("b7c7eb")
var entries := {}
var top := 10
var _visible_tops := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scale = Vector2(0.5,0.5)

func _marks(f: Dictionary) -> Array:
	match f.get("key",""):
		"kingbat": return [BattleView.KingBat.REVEAL_HP]
		"the_patch_notes": return [BattleView.Gearworks.boundary(f.max_hp,1),BattleView.Gearworks.boundary(f.max_hp,2)]
		"old_mossback": return [roundi(f.max_hp * BattleView.MossBattle.P2_AT)]
	return []

func refresh(battle: BattleView) -> void:
	var old := entries
	entries = {}
	var target := battle.get_active_target_info()
	var next_y := top
	var tags: Array[Dictionary] = []
	# Use the original group size and individual flags. Losing an escort
	# must not promote the last ordinary foe or hide a surviving boss.
	for i in battle.foes.size():
		var f: Dictionary = battle.foes[i]
		if f.hp <= 0: continue
		var boss: bool = battle.foes.size()==1 or int(f.get("big",0))>0 or f.get("no_run",false)
		var title: String = f.get("name","Foe")
		if f.get("key","")=="tidebinder":
			title = battle.tidebinder_active_display_name()
			if battle.tidebinder_frost_shield>0: title += " [ICE]"
		var maximum := maxi(1,f.get("max_hp",f.hp))
		var fraction := clampf(float(f.hp)/maximum,0,1)
		var trail := fraction
		if old.has(i) and is_same(old[i].foe,f) and fraction <= old[i].fraction:
			trail = old[i].trail
		var row := {
			"foe":f, "title":title, "numbers":"%d/%d"%[f.hp,maximum],
			"fraction":fraction, "trail":trail, "boss":boss,
			"color":Color("ff9a83") if fraction<=0.30 else Color("83efbe"),
			"selected":target.active and target.mode=="foe" and target.slot_index==i,
			"marks":_marks(f), "badge":not battle.revealed_weakness(i).is_empty()
		}
		row.intent = BattleView.Windup.intent(f)
		if not row.intent.is_empty():
			var foot := battle.foe_foot(i, not battle.modern_art())
			var offset := Vector2(40, 24)
			if battle.modern_art():
				if f.key == "crab": offset = Vector2(20, -3)
				if f.key == "gull": offset = Vector2(62, 18)
				if f.key in ["captain","shell_borer"]: offset = Vector2(78, 32)
			row.intent_at = (foot - offset).round()
			if f.get("drill_ready", false) and battle.modern_art():
				var slot := battle.party_ids.find(f.marked_member)
				if slot >= 0: row.aim_at = BattleStage.ALLY_FEET[slot] - Vector2(15, 24)
		entries[i] = row
		if boss:
			var height := 32 if row.marks.is_empty() and not row.badge else 42
			if height==42 and next_y==10: next_y=2
			row.box = Rect2(504,next_y,BOSS_WIDTH,height)
			next_y += height+2
	# Place the fixed frames first, even when the boss isn't in slot zero.
	for i in entries:
		var row: Dictionary = entries[i]
		if row.boss: continue
		row.anchor = _anchor(battle,i)
		if row.foe.has("windup") and row.foe.key == "gull": row.anchor.y -= 10
		var width := TAG_WIDTH
		row.compact = battle.modern_art() and battle.moss_regular(i)
		if row.compact:
			var text_width := UiTheme.get_pixel_font().get_string_size(row.title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			width = clampi(ceili(text_width) + 6, 72, 90)
			if row.badge: width = maxi(86, width)
		var height := (MOSS_HEIGHT if row.compact else TAG_HEIGHT) + (14 if row.badge else 0)
		var left := clampf(row.anchor.x-floorf(width*0.5),2,766-width)
		var y := clampf(row.anchor.y-height-3,next_y,236-height)
		row.box = Rect2(left,y,width,height)
		tags.append(row)
	_space_tags(tags)
	queue_redraw()

func _anchor(battle: BattleView, i: int) -> Vector2:
	# Ignore transparent padding on flying sprites. Read each idle frame only once.
	var key: String = battle.foes[i].get("key","mossling")
	var modern := battle.modern_art()
	if modern and battle.moss_regular(i):
		# Reserve the taller crown so the tag never jumps on a hit.
		var anchor := battle.stage_body(i).position
		anchor.y = minf(anchor.y, battle.stage_body(i,true).position.y)
		return anchor
	var tex := BattleStage.foe_frame(key,false,0) if modern else battle._classic_foe_frame(key,false)
	var offset := 0.0
	if tex != null:
		if not _visible_tops.has(tex):
			var image := tex.get_image()
			_visible_tops[tex] = image.get_used_rect().position.y if image != null else 0
		offset = _visible_tops[tex]
	if modern:
		var height := tex.get_height() if tex != null else 64
		return battle.foe_foot(i,false) + Vector2(0,4-height+offset)
	var frame := battle.foe_foot(i,true)-Vector2(20,40)
	return frame + Vector2(20,roundf(offset*40/tex.get_height()) if tex != null else 0)

func _space_tags(tags: Array[Dictionary]) -> void:
	# Slots are ordered left to right. Keep every tag at head height, sharing
	# the horizontal correction between neighbours on the same row.
	for i in tags.size():
		for j in i:
			var left: Rect2 = tags[j].box
			var right: Rect2 = tags[i].box
			if not left.grow(2).intersects(right): continue
			var gap := left.end.x+2-right.position.x
			var shift := maxf(ceilf(gap/2),right.end.x+gap-766)
			# Moving an earlier tag left can also move the tag before it.
			left.position.x -= shift
			right.position.x += gap-shift
			tags[j].box = left
			tags[i].box = right
			if j>0 and left.grow(2).intersects(tags[0].box):
				tags[0].box.position.x = left.position.x-tags[0].box.size.x-2

func advance(delta: float) -> void:
	for row in entries.values():
		if row.trail > row.fraction:
			row.trail = move_toward(row.trail,row.fraction,delta*1.8)
			queue_redraw()

func _text(value: String, pos: Vector2, color: Color, width: float, centered := false) -> void:
	var font := UiTheme.get_pixel_font()
	var natural := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
	if centered: pos.x += floorf(maxf(0,width-natural)/2)
	draw_set_transform(pos,0,Vector2(minf(1,width/maxf(natural,1)),1))
	draw_string(font,Vector2(0,9),value,HORIZONTAL_ALIGNMENT_LEFT,-1,8,color)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	for row in entries.values():
		if not row.intent.is_empty():
			BattleView.Windup.draw_badge(self, row.intent_at, row.intent)
			if row.has("aim_at"):
				BattleView.Windup.draw_badge(self, row.aim_at, BattleView.Windup.AIM)
	for row in entries.values():
		var box: Rect2 = row.box
		var p := box.position
		var title: String = row.title.to_upper()
		if row.selected and (row.boss or not row.compact): title = "> " + title
		var track: Rect2
		if row.boss:
			draw_rect(box,Color("091d2c"))
			draw_rect(box.grow(-1),Color("679997"),false,2)
			var width := UiTheme.get_pixel_font().get_string_size(row.numbers,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
			_text(title,p+Vector2(10,4),GOLD,BOSS_WIDTH-width-26)
			_text(row.numbers,p+Vector2(BOSS_WIDTH-10-width,4),row.color,width)
			track = Rect2(p+Vector2(10,18),Vector2(BOSS_WIDTH-20,7))
		else:
			draw_rect(box,Color("0a1626df"))
			draw_rect(Rect2(p,Vector2(box.size.x,1)),Color("679997"))
			if row.compact and row.selected:
				# Mark the target without squeezing a prefix into the name.
				draw_rect(box, GOLD, false, 1)
			p.y = box.end.y-(MOSS_HEIGHT if row.compact else TAG_HEIGHT)
			_text(title,p+Vector2(3,1),GOLD if row.selected else WHITE,box.size.x-6,true)
			track = Rect2(p+Vector2(3,12 if row.compact else 14),Vector2(box.size.x-6,5 if row.compact else 7))
		draw_rect(track,Color("081627"))
		var bar := track.grow(-1)
		draw_rect(Rect2(bar.position,Vector2(ceilf(bar.size.x*row.trail),bar.size.y)),Color("e8f6ff"))
		var fill := ceilf(bar.size.x*row.fraction)
		draw_rect(Rect2(bar.position,Vector2(fill,bar.size.y)),row.color)
		draw_rect(Rect2(bar.position,Vector2(fill,1)),WHITE)
		if row.foe.get("ward", false):
			var ward := roundf(bar.size.x * int(row.foe.max_hp / 3) / row.foe.max_hp)
			draw_rect(Rect2(bar.position, Vector2(ward, bar.size.y)), BattleView.Windup.COLORS[BattleView.Windup.BREAK])
			draw_rect(Rect2(bar.position + Vector2(ward,-1), Vector2(2,bar.size.y+2)), WHITE)
		if not row.marks.is_empty():
			_text("PHASE",p+Vector2(10,26),PHASE_COLOR,40)
			var x := 52
			for mark in row.marks:
				var tick := roundf(bar.size.x*mark/row.foe.max_hp)
				draw_rect(Rect2(bar.position+Vector2(tick-1,-2),Vector2(2,9)),GOLD)
				draw_rect(Rect2(p+Vector2(x,30),Vector2(5,5)),GOLD if row.foe.hp<=mark else Color("3a6365"))
				_text("at %d"%mark,p+Vector2(x+8,26),PHASE_COLOR,50)
				x += 62
