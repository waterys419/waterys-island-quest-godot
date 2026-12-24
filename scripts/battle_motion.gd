extends RefCounted
## Presentation only. Coordinates are in the 384-wide UI grid, also used by the
## headless sheet exporter. Phase -1..0 anticipates contact, 0..1 recovers.
const INK := Color("30234c")
const CORE := Color("fffbe3")
const GOLD := Color("ffbc39")
const SEA := Color("28e1ed")
const MINT := Color("63ffac")
const COLORS := {"fire":Color("ff6536"), "light":Color("ffe471"), "lightning":Color("bc92ff"), "frost":Color("72dfff")}
const SIGNATURES := {"mage":"fireworks", "warrior":"breaker", "rogue":"parade", "priest":"jubilee", "waterys":"tide", "gamer":"munch", "warlock":"inferno"}

const Warlock = preload("res://scripts/warlock_art.gd")
const SpellArt = preload("res://scripts/spell_art.gd")
const Acts = preload("res://scripts/battle_acts.gd")
const Kitchen = preload("res://scripts/kitchen_art.gd")
const EnemyArt = preload("res://scripts/enemy_art.gd")
var spell_id := -1
var from_foe := false
var headroom := INF
var enemy_anim := ""
var dodged := false
var _enemy_melee := false
var actor: int
var targets: Array[int]
var hostile: bool
var heavy: bool
var ultimate: bool
var motif: String
var _blessing_shape: String
var _reverse_swing := false
var _lob := 0.0
var tint: Color
var windup: float
var recovery: float
var phase := -1.0
var icon: Image
var pixels := Image.create(384, 114, false, Image.FORMAT_RGBA8)
var _texture: ImageTexture

func _init(style: String, slot: int, recipients: Array[int], move: Dictionary, role := "", item := false) -> void:
	actor = slot
	targets = recipients
	heavy = style == "heavy"
	ultimate = not role.is_empty()
	var kind := int(move.get("kind", 0))
	var id := int(move.get("id", -1))
	var element := str(move.get("element", "neutral"))
	tint = COLORS.get(element, GOLD)
	if ultimate:
		hostile = move.target != "party"
		motif = SIGNATURES[role]
		if role in ["waterys", "warrior"]: tint = SEA
		if role == "priest": tint = MINT
	elif item:
		hostile = kind == 6
		motif = "item"
		tint = SEA if kind == 3 else (GOLD if kind in [4, 6] else MINT)
		_blessing_shape = {3:"energy", 4:"shield", 5:"rise"}.get(kind, "heal")
	else:
		hostile = kind in [0, 3, 6, 7, 12]
		_reverse_swing = id in [9, 28, 1012, 1017]
		if id in [3, 15, 24, 25, 1029]: _lob = 23.0
		if not hostile:
			motif = "heal"
			tint = MINT
			if kind in [2, 9, 11] or move.has("ward") or move.has("counter"):
				motif = "shield"
				tint = Color("84bcff")
			if id in [10, 1014]:
				motif = "smoke"
				tint = Color("c5a8ff")
			elif move.has("energy_ratio"):
				motif = "energy"
				tint = SEA
			elif kind in [4, 14] or id == 25:
				motif = "rise"
				tint = GOLD
			_blessing_shape = motif
		elif kind == 12:
			motif = "scan"
		elif move.get("magic", false):
			motif = element
			if id in [16, 1025, 1027, 1029]: tint = SEA
			if id == 16: motif = "water"
			if id == 24: motif = "light"
		else:
			match id:
				4, 8, 20: motif = "jab" # zero-cost physical starters
				6, 22: motif = "cry"
				9, 1012, 1013, 1015, 1017: motif = "cross"
				27, 31, 1006, 1011: motif = "slam"
				_: motif = "sweep"
	windup = 0.48 if heavy else 0.32
	recovery = 0.43 if heavy else 0.30
	if ultimate:
		windup = 0.76 if heavy else 0.62
		recovery = 0.82 if heavy else 0.64
	elif move.get("menu_category") == "attack" or motif == "jab":
		windup *= 0.65
		recovery *= 0.8

	if role == "warlock" or (not item and not ultimate and id >= 1100 and id <= 1111):
		spell_id = 1112 if ultimate else id
		if not ultimate:
			windup = 0.69 if heavy or id == 1103 else 0.48
			recovery = 0.68 if heavy else 0.50
		return

	# Item IDs overlap skills. Ultimates keep their own class signatures.
	if not item and not ultimate and (SpellArt.ACCENTS.has(id) or Acts.COLORS.has(id) or Kitchen.FOODS.has(id)):
		spell_id = id
		tint = SpellArt.ACCENTS.get(id, Acts.COLORS.get(id, GOLD))
		if id == 25:
			windup = 0.45
			recovery = 2.05
		elif id == 0:
			windup = 0.29 if heavy else 0.24
			recovery = 0.34 if heavy else 0.27
		else:
			windup = 0.55 if heavy else 0.41
			recovery = 0.59 if heavy else 0.43

func melee() -> bool:
	if from_foe: return _enemy_melee
	return motif in ["jab", "cross", "slam", "sweep", "breaker", "parade"]


static func for_enemy(style: String, slot: int, recipients: Array[int], move_id: String, hostile_move := true, was_dodged := false, enemy_key := ""):
	var sp := EnemyArt.spec(move_id, enemy_key)
	var m := new(style, slot, recipients, {})
	m.from_foe = true
	m.hostile = hostile_move
	m.dodged = was_dodged
	m.enemy_anim = str(sp.get("anim", "steel_punch"))
	m._enemy_melee = bool(sp.get("melee", true))
	m.ultimate = bool(sp.get("big", false))
	m.tint = sp.get("color", GOLD)
	if m.ultimate:
		m.windup = 0.42 if m.heavy else 0.28
		m.recovery = 0.44 if m.heavy else 0.30
	else:
		m.windup = 0.34 if m.heavy else 0.22
		m.recovery = 0.36 if m.heavy else 0.24
	return m

# pep_talk (14) is the crowd cheer cue. Only the targeted ally gets the buff.
func party_offset(slot: int) -> Vector2:
	if spell_id not in [14,1010]: return Vector2.ZERO
	var beat := clampf((phase+0.72-slot*0.09)*1.48,0,2)
	return Vector2(0,-roundf(absf(sin(PI*beat))*(11 if spell_id==14 else 6)))

func offset(origin: Vector2, destination: Vector2) -> Vector2:
	var shift := _offset(origin,destination)
	if from_foe and is_finite(headroom):
		shift.y = clampf(shift.y,-headroom,1)
	return shift

func _offset(origin: Vector2, destination: Vector2) -> Vector2:
	var charge := sin(PI * clampf((phase + 1.0) / 0.42, 0, 1))
	var push := smoothstep(-0.65, -0.04, phase) * (1.0 - smoothstep(0.09, 0.94, phase))
	if from_foe:
		if not hostile:
			var hop := sin(PI * clampf((phase + 1.0) * 0.5, 0.0, 1.0))
			return Vector2(charge * 4.0 - push * 5.0, -(7.0 if heavy else 5.0) * hop).round()
		if _enemy_melee:
			var lunge := clampf(origin.x - destination.x - (34.0 if heavy else 42.0), 16.0, 118.0)
			var hop_h := 12.0 if (heavy or ultimate) else 6.0
			return Vector2(-push * lunge + charge * (9.0 if heavy else 5.0), charge * 2.0 - hop_h * sin(PI * push)).round()
		var step := 10.0 if (heavy or ultimate) else 7.0
		var cast_lift := 7.0 if (heavy or ultimate) else 4.0
		return Vector2(-push * step + charge * (7.0 if heavy else 4.0), charge * 1.5 - cast_lift * push).round()
	var reach := 8.0
	var lift := 5.0
	if spell_id == 6:
		return Vector2(9*push-5*charge,3*charge+2*push).round()
	if spell_id == 1012: return Vector2(push*(destination.x-origin.x-29),6*push).round()
	if melee():
		reach = destination.x - origin.x - (32 if heavy else 39)
		lift = 16.0 if heavy or motif in ["slam", "breaker"] else 6.0
		if motif == "jab":
			lift = 3.0
	var jump := sin(PI * push) if melee() else push
	return Vector2(push * reach - charge * (11 if heavy else 5), charge * 2 - lift * jump).round()

func recoil(slot: int) -> Vector2:
	if from_foe:
		if not hostile or dodged or slot not in targets or phase < 0: return Vector2.ZERO
		var fbump := sin(PI * pow(minf(phase * recovery / 0.22, 1.0), 0.65))
		return (Vector2(-(11 if heavy or ultimate else 6), -3) * fbump).round()
	if not hostile or slot not in targets or phase < 0 or motif in ["scan", "item"]: return Vector2.ZERO
	if spell_id == 6:
		return Vector2(roundf(5*sin(phase*TAU*6)*(1-phase)),roundf(2*sin(phase*TAU*3)))
	var bump := sin(PI * pow(minf(phase * recovery / 0.24, 1.0), 0.65))
	return (Vector2(13 if heavy or ultimate else 7, -4) * bump).round()

func draw(canvas: CanvasItem, origin: Vector2, ends: PackedVector2Array, scale: float) -> void:
	render(origin, ends)
	if _texture == null: _texture = ImageTexture.create_from_image(pixels)
	else: _texture.update(pixels)
	canvas.draw_texture_rect(_texture, Rect2(Vector2.ZERO, Vector2(pixels.get_size()) * scale), false)

func render(origin: Vector2, ends: PackedVector2Array) -> void:
	pixels.fill(Color.TRANSPARENT)
	if phase <= -1.0 or phase >= 1.0 or targets.is_empty(): return
	var travel := smoothstep(-0.69, 0.0, phase)
	var hand_off := Vector2(-13, -1) if (from_foe and hostile) else (Vector2(-6, -2) if from_foe else Vector2(13, -1))
	var hand := origin + offset(origin, ends[targets[0]]) + hand_off
	var power := smoothstep(-1.0, -0.58, phase) * (1.0 - smoothstep(0.0, 0.55, phase))
	if from_foe and not enemy_anim.is_empty():
		EnemyArt.paint(self, hand, ends)
		return
	if spell_id >= 1100:
		Warlock.paint(self, hand, ends)
		return
	if Acts.COLORS.has(spell_id) or motif=="parade":
		Acts.paint(self, hand, ends)
		return
	if Kitchen.FOODS.has(spell_id) or motif=="jubilee":
		Kitchen.paint(self, hand, ends)
		return
	if spell_id >= 0:
		# The thrower's recoil must not bend the dart's line of flight.
		SpellArt.paint(self, origin + Vector2(13,-1) if spell_id == 1000 else hand, ends)
		return
	if not melee() and motif != "item":
		_disc(hand, 11 * power, Color(tint, 0.32))
		_star(hand, 7 * power, tint)
		if heavy or ultimate: _ring(hand, 14 * power, tint, phase * PI)
	if melee() and phase > -0.65 and phase < 0.55:
		for i in range(3 if heavy else 2):
			var p := hand + Vector2(-26, 5 + i * 4)
			_line(p, p - Vector2((11 + i * 7) * power, 0), tint if i == 1 else CORE)
	for slot in targets:
		var end := ends[slot]
		if ultimate:
			_signature(hand, end, travel, slot)
		elif motif == "item":
			var toss := hand.lerp(end + Vector2(0, -17), travel) - Vector2(0, sin(travel * PI) * 27)
			if phase < 0.16:
				_ring(toss, 12, tint, phase * TAU)
				if icon != null:
					pixels.blend_rect(icon, Rect2i(Vector2i.ZERO, icon.get_size()), Vector2i(toss.round()) - icon.get_size() / 2)
				else:
					_disc(toss, 6, INK)
					_disc(toss, 5, tint)
					_line(toss - Vector2(0, 4), toss - Vector2(0, 8), GOLD, 2)
					_star(toss - Vector2(2, 1), 2, CORE)
		elif melee():
			_strike(hand, end, travel)
		elif phase < 0.12:
			_cast(hand, end, travel)
		if phase >= 0.0:
			if not hostile: _blessing(end)
			elif motif in ["scan", "item"]: _ring(end, 20 - 12 * phase, tint, phase * PI)
			elif not ultimate: _burst(end, phase, 24 if heavy else 17)

func _strike(hand: Vector2, end: Vector2, t: float) -> void:
	if phase < -0.58 or phase > 0.56: return
	if motif == "jab":
		var tip := hand.lerp(end, t)
		_line(tip - Vector2(14, 0), tip, GOLD, 2)
		_line(tip - Vector2(14, 0), tip, CORE)
		return
	var q := smoothstep(-0.44, 0.40, phase)
	var angle := -1.9 + 3.8 * q
	if _reverse_swing: angle = -angle
	var radius := 35.0 if motif == "slam" else 27.0
	var center := end - Vector2(radius, 0)
	var sweep := -1.9 if _reverse_swing else 1.9
	_arc(center, radius, angle, sweep, tint)
	if heavy: _arc(center, radius + 6, angle - 0.28, -1.5 if _reverse_swing else 1.5, CORE)
	if motif == "cross": _arc(center, radius + 2, -angle, -sweep, Color("ff89ad"))
	if motif == "slam":
		var tip := end - Vector2(0, (1 - t) * 42)
		_line(tip - Vector2(0, 17), tip, GOLD, 2)
		_line(tip - Vector2(0, 17), tip, CORE)

func _cast(hand: Vector2, end: Vector2, t: float) -> void:
	if t <= 0.0: return
	var tip := hand.lerp(end, t)
	if motif == "lightning":
		var last := hand
		for i in range(1, 10):
			var next := hand.lerp(tip, i / 9.0)
			if i < 9: next.y += sin(i * 13.9 + floor(t * 6)) * 10
			_line(last, next, tint, 2)
			_line(last, next, CORE)
			last = next
	elif motif == "cry":
		_arc(tip - Vector2(12, 0), 12, 1.2, 2.4, GOLD)
	else:
		var height := (22.0 if heavy else 10.0) + _lob
		for i in range(7, -1, -1):
			var u := maxf(0.0, t - i * 0.038)
			var p := hand.lerp(end, u) - Vector2(0, height * sin(u * PI))
			if motif == "water": p.y += sin(u * TAU) * 9
			_disc(p, (8 - i) * 0.8, tint if i > 0 else CORE)
			if i == 0: tip = p
		if motif == "fire":
			for i in range(5): _disc(tip + Vector2(-3 * i, -i * i * 0.7), 5 - i, GOLD if i < 3 else tint)
		elif motif == "frost":
			for i in range(6): _line(tip, tip + Vector2.from_angle(i * PI / 3 + t) * 12, CORE, 1)
		elif motif == "light": _ring(tip, 11, GOLD, t * TAU)
	_star(tip, 8, tint)

func _blessing(end: Vector2) -> void:
	var p := end - Vector2(0, 24 * phase)
	var r := sin(PI * phase) * 10
	match _blessing_shape:
		"shield":
			var last := end + Vector2(0, -16)
			for v: Vector2 in [Vector2(14,-10), Vector2(10,6), Vector2(0,15), Vector2(-10,6), Vector2(-14,-10), Vector2(0,-16)]:
				_line(last, end + v, tint, 2)
				_line(last, end + v, CORE)
				last = end + v
			_star(end, r, tint)
		"smoke":
			for i in range(7): _disc(p + Vector2.from_angle(i * 2.4) * phase * 34, r, Color(tint, 0.68))
		"energy", "rise":
			for i in range(-1, 2): _star(p + Vector2(i * 12, absi(i) * 10), r, tint)
		_:
			_line(p - Vector2(r,0), p + Vector2(r,0), tint, 3)
			_line(p - Vector2(0,r), p + Vector2(0,r), tint, 3)
			_star(p, r, CORE)
	_ring(end, 10 + 16 * phase, Color(tint, 1 - phase), phase * PI)

func _signature(hand: Vector2, end: Vector2, t: float, slot: int) -> void:
	if phase < -0.7: return
	var tip := hand.lerp(end, t)
	var size := 1.0 if heavy else 0.8
	match motif:
		"fireworks":
			for i in range(3 if targets.size() == 1 else 1):
				var goal := end + Vector2((i - 1) * 17, -23 if i == 1 else 0) if targets.size() == 1 else end
				var f := phase - (i if targets.size() == 1 else targets.find(slot)) * 0.10
				if f < 0:
					var u := smoothstep(-0.7, 0, f)
					_star(hand.lerp(goal, u) - Vector2(0, sin(PI * u) * 39), 8, GOLD)
				else: _burst(goal, f / 0.8, 38 * size)
		"breaker":
			if phase <= 0.3:
				_arc(hand - Vector2(12, 0), 35, 2.3 * t - 0.8, 3.1, SEA)
				_arc(hand - Vector2(12, 0), 29, 2.3 * t - 0.8, 3.1, CORE)
			if phase >= 0:
				_burst(end, phase, 42 * size)
				for i in range(2): _ring(end, (phase * 51 + i * 7) * size, Color(SEA, 1 - phase), phase * PI)
		"tide":
			var crest := tip + Vector2(phase * 72 if phase > 0 else 0.0, -7)
			for i in range(3 if targets.size() == 1 else 1):
				var at := crest - Vector2(i * 16, 0)
				_arc(at, (27 - i * 5) * size, 0.45, -3.9, SEA)
				_arc(at, (20 - i * 5) * size, 0.45, -3.9, Color("4591ff"))
				_star(at - Vector2(6, 19 + 7 * sin(i + phase * TAU)), 6, GOLD)
			if phase > 0: _burst(end, phase, 34)
		"munch":
			if phase < 0.26:
				tip.y -= sin(t * PI) * 35
				_disc(tip, 23 * size, INK)
				_disc(tip, 21 * size, GOLD)
				_disc(tip - Vector2(1, 2), 18 * size, Color("ffdf89"))
				for i in range(8): _disc(tip + Vector2.from_angle(t * TAU + i * 2.4) * (6 + i), 3, Color("874330"))
			if phase >= 0:
				_burst(end, phase, 47 * size)
				for i in range(9): _disc(end + Vector2.from_angle(i * 2.4) * phase * 58 + Vector2(0, phase * phase * 25), 4 * (1 - phase), GOLD)

func _burst(at: Vector2, u: float, radius: float) -> void:
	if u >= 1: return
	var n := 9 if heavy or ultimate else 6
	for i in range(n):
		var dir := Vector2.from_angle(i * TAU / n + 0.3)
		var ray := dir * radius * (0.75 if i % 2 else 1.0)
		var p := at + ray * sqrt(u)
		_line(at + ray * u, p, tint, 1)
		if i % 3 == 0: _star(p, (1 - u) * 4, GOLD if i % 2 else tint)
	_star(at, (1 - u) * radius * 0.49, tint)

func _star(p: Vector2, r: float, color: Color) -> void:
	if r < 1: return
	_disc(p, r * 0.54, color)
	_line(p - Vector2(r, 0), p + Vector2(r, 0), color, 1)
	_line(p - Vector2(0, r), p + Vector2(0, r), color, 1)
	_line(p - Vector2(r, 0), p + Vector2(r, 0), CORE)
	_line(p - Vector2(0, r), p + Vector2(0, r), CORE)
	_disc(p, r * 0.26, CORE)

func _ring(p: Vector2, r: float, color: Color, rotation: float) -> void:
	if r < 1: return
	for i in range(4):
		var a := rotation + i * PI / 2
		var last := p + Vector2.from_angle(a) * r
		for j in range(1, 9):
			var next := p + Vector2.from_angle(a + j * 0.15) * r
			_line(last, next, color)
			last = next

func _arc(p: Vector2, r: float, angle: float, length: float, color: Color) -> void:
	for i in range(32, -1, -1):
		var u := i / 32.0
		var dir := Vector2.from_angle(angle - length * u)
		var width := (5 if heavy else 3) * sin(PI * u)
		var point := p + dir * r
		_disc(point, width + 1, color)
		_disc(point + dir * width * 0.5, width * 0.55, CORE)

func _disc(p: Vector2, r: float, color: Color) -> void:
	var radius := roundi(r)
	var center := Vector2i(p.round())
	for y in range(-radius, radius + 1):
		var dx := roundi(sqrt(radius * radius - y * y))
		pixels.fill_rect(Rect2i(center.x - dx, center.y + y, dx * 2 + 1, 1), color)

func _line(a: Vector2, b: Vector2, color: Color, width := 0) -> void:
	var delta := b - a
	var steps := maxi(1, ceili(maxf(absf(delta.x), absf(delta.y))))
	for i in range(steps + 1):
		var p := Vector2i((a + delta * (float(i) / steps)).round())
		pixels.fill_rect(Rect2i(p.x - width, p.y - width, 1 + 2 * width, 1 + 2 * width), color)
