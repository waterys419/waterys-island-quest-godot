extends RefCounted
## Each row opens, acts, then retreats through the seal. Pact Price has no guest.
const SHEET := preload("res://assets/art_v2/characters/summons.png")
const TINT := ["ff6849","ff649b","bc97ff","afd9ff","62ffe3","d69aff","80ffab","ae89ff","ff426b","f5b85a","ff823b","ffd571","ff322b"]
const DARK := Color("230e35")
static var frames := {}

static func sprite(row: int, pose: int, size: int) -> Image:
	var key := Vector3i(row, pose, size)
	if not frames.has(key):
		var frame := SHEET.get_image().get_region(Rect2i(48*pose,48*row,48,48))
		frame.convert(Image.FORMAT_RGBA8)
		frame.resize(size,size,Image.INTERPOLATE_NEAREST)
		frames[key] = frame
	return frames[key]

static func stamp(m, row: int, center: Vector2, size: int, amount: float) -> void:
	var pose := 0 if m.phase < -0.32 else (1 if m.phase < 0.32 else 2)
	var pic := sprite(row,pose,size)
	var h := roundi(size * amount)
	if h > 0:
		m.pixels.blend_rect(pic,Rect2i(0,0,size,h),Vector2i(center.round())+Vector2i(-size/2,size/2-h))

static func seal(m, p: Vector2, radius: float) -> void:
	var last := p + Vector2(radius,0)
	for i in range(1,33):
		var a := i*TAU/32
		var next := p + Vector2(cos(a),0.27*sin(a))*radius
		m._line(last,next,DARK,1)
		m._line(last,next,m.tint)
		if i%8 == 0: m._star(next,2,m.CORE)
		last = next

static func hellfire(m, end: Vector2, t: float) -> void:
	for j in range(-3,4):
		var base := end + Vector2(j*6,10)
		var v := clampf((t+0.18-absi(j)*0.045)*1.32,0,1)
		var height: float = sin(v*PI)*((62 if m.ultimate else 34)-absi(j)*6)
		for k in range(int(height)):
			var p := base + Vector2(sin(k*0.16-t*14+j)*(1+k*0.065),-k)
			var r := 5.0*(1.0-k/height)
			m._disc(p,r+1,Color("a70834"))
			m._disc(p,r,Color("180d24"))
			if k < height*0.65: m._disc(p,r*0.5,Color("ff5122"))
			if k < height*0.32: m._disc(p,1,m.GOLD)

static func paint(m, hand: Vector2, ends: PackedVector2Array) -> void:
	var i: int = m.spell_id-1100
	var t: float = m.phase
	m.tint = Color(TINT[i])
	var rise := smoothstep(-1,-0.45,t)
	var fade := 1.0-smoothstep(0.38,1.0,t)
	var open := rise*fade
	var first := ends[m.targets[0]]
	var strike := smoothstep(-0.48,0,t)*(1-smoothstep(0.08,0.54,t))
	var center := hand.lerp(first,0.57)+Vector2(0,-24)
	if i in [4,10]: center = Vector2(211,39)
	if i in [8,9]: center = hand + Vector2(43,-34)
	if i==12: center = Vector2(207,55)
	var radius := 51 if i==12 else 22
	seal(m,center+Vector2(0,radius-1),radius*open)
	m._star(hand,6*open,m.tint)
	for j in range(12 if m.heavy or m.ultimate else 7):
		var pos := center + Vector2.from_angle(j*2.4+t*2.2)*(radius+3+9*sin(t*3+j))
		m._star(pos,open*(2+j%3),m.tint)
	if i==8:
		for j in range(5):
			var u := clampf((t+0.91-j*0.13)*0.78,0,1)
			var pos := hand.lerp(center,sin(PI*u))+Vector2(0,-13*sin(TAU*u))
			m._disc(pos,4*open,DARK)
			m._star(pos,3*open,m.tint if u<0.5 else m.SEA)
		return
	if i==9:
		m._ring(center,28*open,m.GOLD,t*3)
		for j in range(6):
			m._line(center+Vector2.from_angle(t+j*PI/3)*26*open,center+Vector2.from_angle(t+(j+2)*PI/3)*26*open,m.tint)
	if i in [0,2,6,7,11]: center = center.lerp(first-Vector2(17,10),strike)
	if i==3:
		center = Vector2(first.x,27+strike*(first.y-44))
		for j in range(-2,3):
			m._line(center+Vector2(j*7,0),center+Vector2(j*7,-31*strike),m.tint)
	if i==12:
		m._ring(center,45*open,Color("b12337"),-t)
		m._ring(center,49*open,m.tint,t)
	if i!=5: stamp(m,i,center,112 if i==12 else (56 if m.heavy else 48),open)
	for slot in m.targets:
		var end := ends[slot]
		match i:
			0: m._arc(end,14*strike,t*6+1,2.7,m.tint)
			1:
				var last := center+Vector2(13,0)
				for n in range(1,29):
					var u := n/28.0
					var point := center.lerp(end,u*strike)+Vector2(0,sin(8*u-5*t)*16*sin(PI*u))
					m._line(last,point,DARK,1)
					m._line(last,point,m.tint)
					last = point
				m._star(last,6*strike,m.CORE)
			2:
				for j in [-1,1]:
					m._arc(end,18*strike,j*1.7+1,2,m.tint)
			4:
				for n in range(3):
					var u := fposmod(t+1-n*0.14,1.0)
					m._arc(center.lerp(end,u),open*(9+u*16),1.3,2.6,m.tint)
			5:
				for j in range(4):
					var u := clampf((t+0.94-0.10*j)*0.98,0,1)
					var bat := center.lerp(end,u)+Vector2(14*cos(j*2+t*6),17*sin(j*5+t*7))
					stamp(m,i,bat,28,open)
			6:
				for j in range(5):
					var u := clampf((t+0.1-j*0.055)*1.32,0,1)
					m._star(end.lerp(hand,u)-Vector2(0,24*sin(PI*u)),4*open,m.tint)
			7:
				for j in range(3): m._ring(end,open*(13+5*j),m.tint,t*4+j)
			10,12:
				for j in [-1,0,1]:
					var pos := end+Vector2(j*12,-(1-strike)*(90+j*15))
					m._line(pos,pos-Vector2(4,25),Color("ad1441"),2)
					m._star(pos,6*open,m.GOLD)
				hellfire(m,end,t)
			11:
				for j in [-1,1]: m._star(end+Vector2(j*12,-22*strike),5*strike,m.GOLD)
		if t>=0 and m.hostile: m._burst(end,t,36 if m.ultimate else 21)
