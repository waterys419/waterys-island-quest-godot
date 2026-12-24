extends RefCounted
## A single opening reaction per pack. It is armed before the command menu,
## never on a timer. Later rounds and summoned creatures use their normal AI.
const AIM := "aim"
const BLOCK := "block"
const BREAK := "break"
const MOVES := {
	"crab": ["Pinch", "enemy_attack", 6],
	"gull": ["Dive", "enemy_attack", 5],
	"captain": ["Dive", "enemy_attack", 6],
	"elder_mossling": ["Soggy Slam", "enemy_attack", 8],
	"elder_sprout": ["Thorn Volley", "enemy_root_lash", 3],
	"moss_tortlet": ["Shell Bump", "enemy_shell_slam", 10],
	"shell_mite": ["Sap Drain", "enemy_drain", 7],
	"sap_slime": ["Sticky Splash", "enemy_drain", 5],
	"cold_spike_drone": ["Frost Hum", "enemy_update", 5],
	"heart_crawler": ["Ice Drill", "enemy_laser", 9],
}

static func arm(b) -> void:
	var map := GameState.map_id
	var slot := 0
	var answer := BLOCK
	if map == "secret_island" and b.enemy_slot == 253 and b.foes.size() == 2 and b.foes[1].key == "crab":
		slot = 1
		answer = AIM
	elif map == "coast_g" and b.foes[0].key in ["gull", "captain"]:
		if b.foes[0].key == "captain": b.foes[0].ward = true
	elif map.begins_with("mossback_f"):
		if b.foes[0].key == "shell_borer":
			b.foes[0].ward = true
			return
		if not b.moss_regular(0): return
		if map == "mossback_f1" and b.foes.size() > 1:
			slot = 1
			answer = AIM
		elif map in ["mossback_f3", "mossback_f4"]:
			answer = BREAK
			if b.foes.size() > 1 and b.foes[0].key == "moss_tortlet": slot = 1
	else:
		return
	var foe: Dictionary = b.foes[slot]
	if MOVES.has(foe.key): foe.windup = answer

static func intent(f: Dictionary) -> String:
	if f.get("drill_ready", false): return BLOCK
	if f.has("windup"): return f.windup
	if f.get("ward", false): return BREAK
	return ""

static func hit(b, f: Dictionary, damage: int, skill: bool) -> int:
	var answer: String = f.get("windup", "")
	if answer.is_empty() and not f.has("ward"): return damage
	if answer == AIM or (skill and answer != BLOCK):
		f.erase("windup")
		if skill: f.erase("ward")
	elif not answer.is_empty():
		# Braced until the first ally commits. Even a lethal basic hit
		# cannot erase the charge before it has had its response window.
		damage = mini(damage, int(f.hp) - 1)
	if f.get("ward", false):
		# Removing both escorts also leaves the captain exposed.
		if f.key == "captain" and not b.foes.any(func(other): return other.key == "gull" and other.hp > 0):
			f.erase("ward")
		else:
			damage = mini(damage, maxi(0, int(f.hp) - int(f.max_hp) / 3))
	return damage

static func guard(b) -> void:
	for f in b.foes:
		if f.get("drill_ready", false) and f.get("marked_member") == b.actor_mid:
			f.erase("ward")
		if f.get("windup") != BLOCK: continue
		f.erase("windup")
		f.erase("ward")
		# Deflect the charge straight back into its owner.
		f.hp = maxi(0, int(f.hp) - ceili(f.max_hp * 0.65))
		f.flash = 0.25
		b._sync_primary_foe()
		AudioManager.play_battle("counter")

static func react(b) -> bool:
	for i in b.foes.size():
		var f: Dictionary = b.foes[i]
		if not f.has("windup") or f.hp <= 0: continue
		f.erase("windup")
		var move: Array = MOVES[f.key]
		var title := "%s: %s!" % [f.name, move[0]]
		b.enemy_turn_pos = i
		match f.key:
			"elder_sprout", "cold_spike_drone", "sap_slime":
				b._pattern_party_hit(move[1], f, title, move[2], 2 if f.key == "cold_spike_drone" else 0)
			_:
				b._pattern_hit(move[1], f, title, move[2], b.actor_mid, f.key == "shell_mite")
		# The reaction does not consume the next party member's turn.
		b.b_after = "after_ally"
		return true
	return false

# Hand-pixelled target, guarded shield and a burst of magic. A steady icon
# stays legible between pulses and with battle motion disabled.
const GLYPHS := {
	AIM: [".....+.....", "...#####...", "..#..+..#..", ".#.......#.", ".#...+...#.", "+++.*#*.+++", ".#...+...#.", ".#.......#.", "..#..+..#..", "...#####...", ".....+....."],
	BLOCK: [".....+.....", "...++#++...", ".++#####++.", ".+#*****#+.", ".+#**#**#+.", ".+#**#**#+.", "..+#*#*#+..", "..+#*#*#+..", "...+###+...", "....+#+....", ".....+....."],
	BREAK: [".....+.....", ".+...#.....", "....+#....+", "...+##..++.", "..+###++#..", ".+##**##+..", "..+#*##+...", "..++##+....", ".+..#+...+.", "....#......", "....+......"]
}
const COLORS := {AIM: Color("ff6449"), BLOCK: Color("4be6ff"), BREAK: Color("d98cff")}

static func draw_foe(canvas: CanvasItem, f: Dictionary, tex: Texture2D, dest: Rect2, color: Color, t: float, scale: float) -> void:
	var cue := intent(f)
	if cue.is_empty():
		canvas.draw_texture_rect(tex, dest, false, color)
		return
	var pulse := 0.5 + 0.5 * sin(t * 7.0)
	var motion := 0.0 if SettingsManager.battle_animation == "off" else roundf(4 * pulse)
	var dive: bool = f.key in ["gull","captain"] and f.has("windup")
	if dive: dest.position.y -= roundf((6 + motion) * scale)
	if f.key == "crab": dest.position.x -= roundf((3 + motion) * scale)
	canvas.draw_texture_rect(tex, dest, false, color.lerp(COLORS[cue], 0.18 + motion * 0.07))
	# The glint follows the raised claw. The two V strokes below a flying
	# gull move down as the sprite lifts, even before the target cursor opens.
	if f.key == "crab":
		var p := (dest.get_center() + Vector2(-20, 10) * scale).round()
		var ray := roundf((5 + motion) * scale)
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			canvas.draw_rect(Rect2(p-axis*ray, Vector2(2,2) + axis*2*ray), Color("ffae44"))
		canvas.draw_rect(Rect2(p-Vector2(2,2), Vector2(6,6)), Color("fffde0"))
	elif dive:
		var p := (dest.get_center() + Vector2(0, dest.size.y * 0.42 + motion * 2 * scale)).round()
		for j in 2:
			for i in range(-3,4):
				var at: Vector2 = (p + Vector2(i * 2, j * 7 - absf(i) * 2) * scale).round()
				canvas.draw_rect(Rect2(at + Vector2(0,1), Vector2(2,4)), Color("14233b"))
				canvas.draw_rect(Rect2(at, Vector2(2,3)), Color.WHITE if j == 0 else COLORS[BLOCK])

static func draw_badge(canvas, at: Vector2, cue: String) -> void:
	var tint: Color = COLORS[cue]
	for y in 15:
		var edge := maxi(0, absi(y - 7) - 3)
		var p := at + Vector2(2 * edge, y * 2)
		canvas.draw_rect(Rect2(p, Vector2(30 - edge*4, 2)), Color("091425"))
		if y in [0,14]: continue
		canvas.draw_rect(Rect2(p + Vector2(2,0), Vector2(26 - edge*4, 2)), tint)
		if y in [1,13]: continue
		canvas.draw_rect(Rect2(p + Vector2(4,0), Vector2(22 - edge*4, 2)), Color("14233b"))
	for y in 11:
		for x in 11:
			var pix: String = GLYPHS[cue][y][x]
			if pix == ".": continue
			var col := Color.WHITE if pix == "+" else (tint if pix == "#" else tint.darkened(0.42))
			canvas.draw_rect(Rect2(at+Vector2(x+2,y+2)*2,Vector2(2,2)),col)
