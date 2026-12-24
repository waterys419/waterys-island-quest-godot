extends Control
var battle: Control
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
func _draw() -> void:
	if battle == null or not battle.active: return
	var font := UiTheme.get_pixel_font()
	for i in range(mini(3,battle.foes.size())):
		if int(battle.foes[i].hp) <= 0: continue
		var element: String = battle.revealed_weakness(i)
		if element.is_empty(): continue
		var word := "None" if element == "neutral" else element.capitalize()
		var width := font.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x + 14
		if not battle._enemy_bars.entries.has(i): continue
		var row: Dictionary = battle._enemy_bars.entries[i]
		var pos: Vector2 = row.box.position + Vector2(floorf((row.box.size.x-width)/2),1)
		if row.boss: pos = row.box.end - Vector2(width+8,16)
		draw_rect(Rect2(pos,Vector2(width,13)),Color("#101827"))
		var center := pos + Vector2(6,6)
		var color := UiTheme.COL_GOLD
		match element:
			"fire": draw_colored_polygon(PackedVector2Array([center+Vector2(0,-4),center+Vector2(4,4),center+Vector2(-4,4)]),color)
			"lightning": draw_polyline(PackedVector2Array([center+Vector2(2,-4),center+Vector2(-2,0),center+Vector2(2,0),center+Vector2(-2,4)]),color,1)
			"light", "frost":
				draw_line(center-Vector2(4,0),center+Vector2(4,0),color)
				draw_line(center-Vector2(0,4),center+Vector2(0,4),color)
				if element == "frost":
					draw_line(center-Vector2(3,3),center+Vector2(3,3),color)
					draw_line(center-Vector2(3,-3),center+Vector2(3,-3),color)
			_: draw_circle(center,3,color,false,1)
		draw_string(font,pos+Vector2(12,10),word,HORIZONTAL_ALIGNMENT_LEFT,-1,8,UiTheme.COL_TEXT)
