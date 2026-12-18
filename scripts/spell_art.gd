extends RefCounted
## Deterministic pixel choreography. All coordinates use BattleMotion's 384x114
## canvas. Negative phase is anticipation, zero is the actual combat hit.
const WHITE := Color("fffce6")
const GOLD := Color("ffb634")
const FIRE := Color("ff5527")
const SKY := Color("71eeff")
const INK := Color("302357")
const SEA := Color("197ede")
const MINT := Color("70ffc0")
const LILAC := Color("cc90ff")
const PINK := Color("ff72aa")
const RAINBOW := [Color("ff4467"), Color("ff932d"), Color("ffef61"), MINT, SKY, Color("6879ff"), LILAC]
const ACCENTS := {
	0:LILAC, 32:MINT, 3:PINK, 1000:FIRE, 15:GOLD, 19:WHITE, 24:GOLD, 25:SKY,
	1003:SKY, 1005:SKY, 1019:GOLD, 1022:MINT, 1023:GOLD, 1025:SKY,
	1026:SEA, 1027:LILAC, 1029:Color("9b9cff")
}

static func paint(m, hand: Vector2, ends: PackedVector2Array) -> void:
	var phase: float = m.phase
	var t := clampf(phase + 1, 0, 1)
	var u := maxf(phase, 0)
	var size := 1.16 if m.heavy else 1.0
	var first: Vector2 = ends[m.targets[0]]
	var last: Vector2 = ends[m.targets[-1]]
	if m.spell_id == 25:
		_rain(m, ends, 0.45*t + u*2.05)
		return
	if m.spell_id == 1029:
		_moon(m, (first.x+last.x)/2, t, u)
	for slot in m.targets:
		var p := ends[slot]
		match m.spell_id:
			0: _spark(m, hand, p, t, u)
			32: _insight(m, p, t, u)
			3: _fizz(m, hand, p, t, u, slot)
			1000: _dart(m, hand, p, t, u)
			15: _halo(m, p, t, u)
			19: _kind(m, p, t, u)
			24: _flare(m, p, t, u, size)
			1003: _prism(m, hand, p, t, u)
			1005: _crown(m, p, t, u)
			1019: _sun(m, p, t, u)
			1022: _calm(m, p, t, u)
			1023: _lasting(m, p, t, u)
			1025: _tidal(m, p, t, u)
			1026: _guard(m, p, t, u)
			1027: _ebb(m, hand, p, t, u)
			1029: _moon_wave(m, p, t, u, slot)

static func _oval(m, c: Vector2, rx: float, ry: float, color: Color, width := 0, tilt := 0.0) -> void:
	var prev := c + Vector2(rx,0).rotated(tilt)
	for j in range(1,33):
		var a := j*TAU/32
		var v := c + Vector2(rx*cos(a),ry*sin(a)).rotated(tilt)
		m._line(prev,v,color,width)
		prev = v

# Three scanline edges are enough for glass, arrowheads, feathers and shards.
static func _tri(m, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var steps := maxi(1,ceili(a.distance_to(b)))
	for i in range(steps+1):
		m._line(a.lerp(b,float(i)/steps),c,col)

static func _spark(m, hand: Vector2, p: Vector2, t: float, u: float) -> void:
	var core := (hand.lerp(p,t) + Vector2(0,sin(t*PI)*sin(t*17)*5)).round()
	for j in range(4):
		var ray := Vector2.from_angle(j*PI/2).round()
		var side := ray.orthogonal()
		var reach := roundf((8+2*sin(32*t)+u*14)*(1-u))
		m._line(core+ray*reach,core+side*3,INK,1)
		m._line(core+ray*reach,core-side*3,INK,1)
		m._line(core,core+ray*reach,LILAC,1)
		m._line(core,core+ray*reach,WHITE)
		var dot := core+(ray+side)*roundf(5+u*13+2*sin(t*22+j))
		m._disc(dot,1,GOLD)
	m._disc(core,3*(1-u),WHITE)

static func _insight(m, p: Vector2, t: float, u: float) -> void:
	var r := lerpf(33,8,smoothstep(0,1,t)) + 3*sin(u*PI)
	_oval(m,p,r,r,INK,1)
	_oval(m,p,r,r,MINT)
	m._ring(p,r+3,WHITE,PI*(t+u))
	var y := (t*2-1)*r
	var x := sqrt(maxf(0,r*r-y*y))
	m._line(p+Vector2(-x,y),p+Vector2(x,y),MINT,1)
	if u>0:
		m._line(p+Vector2(-5,0),p+Vector2(-1,4),WHITE,1)
		m._line(p+Vector2(-1,4),p+Vector2(7,-5),WHITE,1)

static func _fizz(m, hand: Vector2, p: Vector2, t: float, u: float, slot: int) -> void:
	var stream := hand.lerp(p,t) - Vector2(0,28*sin(t*PI))
	for j in range(19 if m.heavy else 14):
		var seed := j*7.93 + slot*3
		var age := (t+u)*1.24-j*0.042
		if age<0: continue
		var life := fmod(age,1.0)
		var pos := stream+Vector2(sin(seed+life*3)*(6+life*20),8-life*(27+j%4*10))
		var r := (2+j%5)*sin(life*PI)*(1-smoothstep(0.6,1,u))
		if r<1: continue
		var col: Color = [PINK,SKY,GOLD,MINT][j%4]
		if life > 0.76:
			m._ring(pos,r+4,WHITE,seed)
		else:
			m._disc(pos,r,Color(col,0.35))
			_oval(m,pos,r,r,col)
			m._disc(pos-Vector2.ONE*r*0.38,1,WHITE)
	if u<0.52:
		m._disc(stream,8,PINK)
		m._disc(stream-Vector2(1,2),6,GOLD)
		m._star(stream-Vector2(2,4),4,WHITE)

static func _dart(m, hand: Vector2, p: Vector2, t: float, u: float) -> void:
	var d := (p-hand).normalized()
	for i in range(3):
		var age := (t+u-0.105*i)/0.86
		if age<0: continue
		var tip := hand.lerp(p,minf(age,1))+Vector2(0,(i-1)*8)
		if age<=1:
			m._line(tip-d*13,tip-d*6,FIRE,1)
			m._line(tip-d*16,tip-d*5,GOLD)
			m._line(tip-d*9,tip,INK,1)
			m._line(tip-d*9,tip,WHITE)
			for side in [-1,1]:
				m._line(tip,tip-d*4+Vector2(0,side*3),GOLD)
		else:
			for j in range(5):
				var v := age-1
				var ember := tip+Vector2.from_angle(j*2.4)*14*v+Vector2(0,9*v*v)
				m._disc(ember,1.6*(1-v),GOLD if j%2 else FIRE)

static func _halo(m, p: Vector2, t: float, u: float) -> void:
	var c := p-Vector2(0,48-43*pow(t,4)+20*sin(u*PI))
	var tilt := -0.23+sin(8*u)*0.43
	var r := 21*(1-smoothstep(0.64,1,u))
	_oval(m,c,r,0.32*r,INK,3,tilt)
	_oval(m,c,r,0.32*r,GOLD,2,tilt)
	_oval(m,c,r,0.32*r,WHITE,0,tilt)
	m._star(c+Vector2(-r*0.8,-r*0.2).rotated(tilt),5,WHITE)
	if u>0:
		for j in range(5):
			var a := u*5+j*TAU/5
			m._star(p+Vector2(cos(a)*24,sin(a)*8-15),5*(1-u),GOLD)

static func _kind(m, p: Vector2, t: float, u: float) -> void:
	var center := p-Vector2(0,6+u*16)
	var open := smoothstep(0,0.94,t)*(1-smoothstep(0.52,1,u))
	for side in [-1,1]:
		for j in range(5):
			var root := center+Vector2(side*4,4)
			var tip := center+Vector2(side*(25-j*3),-25+j*9+6*cos(t*5))*open
			_tri(m,root,root+Vector2(side*5,6),tip,GOLD)
			_tri(m,root,root+Vector2(side*4,4),tip-Vector2(side*2,0),WHITE)
	for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		var end: Vector2 = center+d*open*(16 if d.y else 10)
		m._line(center,end,GOLD,2)
		m._line(center,end,WHITE,1)
	m._star(center,7*open,WHITE)

static func _flames(m, p: Vector2, time: float, h: float) -> void:
	for j in range(9):
		var root := p+Vector2((j-4)*4,4+sin(j*4)*3)
		var tip := root+Vector2(sin(j*7+time*16)*6,-h*(0.64+0.35*sin(j*5+time*24)))
		_tri(m,root-Vector2(5,0),root+Vector2(5,0),tip,FIRE)
		_tri(m,root-Vector2(3,0),root+Vector2(3,0),root.lerp(tip,0.7),GOLD)
		m._line(root,root.lerp(tip,0.4),WHITE,1)

static func _flare(m, p: Vector2, t: float, u: float, size: float) -> void:
	var tip := Vector2(p.x,p.y*pow(t,1.6))
	var width := size*(1-smoothstep(0.08,0.54,u))
	if width>0:
		for j in range(5):
			var dx := (j-2)*5*width
			m._line(Vector2(p.x+dx,0),tip+Vector2(dx,-absf(dx)*1.6),[FIRE,GOLD,WHITE,GOLD,FIRE][j],roundi(3*width))
		m._star(tip,13*width,WHITE)
		m._line(tip-Vector2(11,9),tip+Vector2(11,-9),WHITE,1)
	if u>0:
		_flames(m,p,u,33*(1-u))
		_oval(m,p,33*sqrt(u),12*sqrt(u),GOLD,1)
		for j in range(9):
			var dir := Vector2.from_angle(PI+j*PI/8)
			m._line(p+dir*u*36,p+dir*sqrt(u)*39,WHITE,1)

static func _rain(m, ends: PackedVector2Array, seconds: float) -> void:
	var left := 384.0
	var right := 0.0
	var floor_y := 0.0
	for slot in m.targets:
		left = minf(left,ends[slot].x-30)
		right = maxf(right,ends[slot].x+30)
		floor_y = maxf(floor_y,ends[slot].y+17)
	var count := int((right-left)*0.62)
	for j in range(count):
		var cycle := 0.43+(j%7)*0.033
		var time := seconds-fmod(j*0.153,0.51)
		var age := fposmod(time,cycle)/cycle
		if time<0 or seconds-age*cycle>1.86: continue
		var x := left+fmod(j*31.77+floor(time/cycle)*23.61,right-left)
		var y := floor_y+sin(j*18)*6
		var drop := Vector2(x+9*(1-age),lerpf(1,y,age*1.21))
		if age<0.83:
			m._line(drop-Vector2(-1,6+j%6),drop,SEA,1 if j%5==0 else 0)
			m._line(drop-Vector2(-1,5+j%4),drop,SKY if j%3 else WHITE)
		else:
			_oval(m,Vector2(x,y),4+(age-0.83)*29,2,SKY)
			m._disc(Vector2(x+2,y-3),1,WHITE)
	for slot in m.targets:
		for j in range(3):
			var v := (seconds-0.45-j*0.19)*0.75
			if v>0 and v<1:
				m._star(ends[slot]+Vector2(12*cos(j*7+v*3),12-42*v),sin(v*PI)*4,MINT)

static func _prism(m, hand: Vector2, p: Vector2, t: float, u: float) -> void:
	var c := hand.lerp(p,0.36)-Vector2(0,9)
	var r := 21*smoothstep(0,0.38,t)*(1-smoothstep(0.58,1,u))
	var top := c-Vector2(0,r)
	var left := c+Vector2(-r,0.76*r)
	var right := c+Vector2(r,0.76*r)
	var via := c+Vector2(0,6)
	m._line(hand.lerp(c,smoothstep(0,0.3,u)),c,WHITE,1)
	_tri(m,top,left,via,Color("4185dc"))
	_tri(m,top,right,via,SKY)
	_tri(m,left,right,via,LILAC)
	for pair in [[top,left],[left,right],[right,top],[top,via],[via,left],[via,right]]:
		m._line(pair[0],pair[1],WHITE)
	m._star(top,4,SKY)
	for j in range(7):
		var d := Vector2(0,(j-3)*(3+u*4))
		var a := c+Vector2(r*0.45,0)
		var b := p+d
		var beam := smoothstep(0.29,1,t)
		if beam>0:
			m._line(a.lerp(b,smoothstep(0.23,0.96,u)),a.lerp(b,beam),RAINBOW[j],1)
			if u>0: m._star(b+Vector2(12*sin(PI*u),0),4*(1-u),RAINBOW[j])

static func _crown(m, p: Vector2, t: float, u: float) -> void:
	var c := p-Vector2(0,28-20*pow(t,3))
	for j in range(5):
		var k := j-2
		var foot := c+Vector2(k*8,abs(k)*-2)
		var tip := foot+Vector2(k*1.9,-[22,15,29,15,22][j]*smoothstep(0.0,0.78,t))
		var fly := Vector2(k*13,-13-j%2*12)*u+Vector2(0,39*u*u)
		foot += fly
		tip += fly + Vector2(k*9,15)*u
		var w := 6*(1-u)
		_tri(m,foot-Vector2(w,0),foot+Vector2(w,0),tip,SEA)
		_tri(m,foot,foot+Vector2(w,0),tip,SKY)
		m._line(foot-Vector2(w,0),tip,WHITE)
		m._star(tip,3*(1-u),SKY)
	if u<0.37:
		_oval(m,c,20,4,SKY,2)
		_oval(m,c,20,4,WHITE)
		m._star(c+Vector2(0,4),5,LILAC)
	else:
		for j in range(8):
			m._ring(p+Vector2.from_angle(j*TAU/8)*u*21,3,SKY,u*3)

static func _sun(m, p: Vector2, t: float, u: float) -> void:
	var sun := Vector2(p.x-18,16)
	var strength := smoothstep(0,0.42,t)*(1-smoothstep(0.0,0.65,u))
	if strength>0:
		var r := strength*10
		var floor_point := sun.lerp(p,smoothstep(0.2,0.94,t))
		_tri(m,floor_point-Vector2(r*2,0),floor_point+Vector2(r*2,0),sun,Color("ffdf64",0.52*strength))
		for j in range(-1,2):
			m._line(sun,floor_point+Vector2(r*j,0),Color(WHITE,0.82*strength))
		for j in range(12):
			var d := Vector2.from_angle(j*PI/6+(t+u)*1.5)
			m._line(sun+d*r,sun+d*r*(1.9 if j%2 else 1.5),GOLD,1)
		m._disc(sun,r,GOLD)
		m._disc(sun,r*0.7,WHITE)
	if u>0:
		_flames(m,p+Vector2(0,9),u,23*(1-u*u))
		for i in range(8):
			m._disc(p+Vector2(15*sin(3*i+u),-u*(19+i*4)),1.6*(1-u),GOLD)

static func _calm(m, p: Vector2, t: float, u: float) -> void:
	var base := p+Vector2(0,14)
	if u==0:
		var drop := base-Vector2(0,56*(1-t*t))
		_tri(m,drop-Vector2(6,0),drop+Vector2(6,0),drop-Vector2(0,15),SKY)
		m._disc(drop,6,SKY)
		m._disc(drop-Vector2(2,1),3,WHITE)
	for j in range(3):
		var a := (t+u)*0.81-0.27*j-0.52
		if a<0 or a>1: continue
		_oval(m,base,a*28,a*7,SEA,1)
		_oval(m,base-Vector2(0,1),a*28,a*7,MINT)
	if u>0:
		for j in range(6):
			var angle := j*TAU/6
			var d := Vector2(cos(angle),sin(angle)*0.6)
			_tri(m,base+d.rotated(0.45)*8,base+d.rotated(-0.45)*8,base+d*16*sin(u*PI),MINT)
		m._star(base-Vector2(0,5),6*sin(u*PI),WHITE)

static func _lasting(m, p: Vector2, t: float, u: float) -> void:
	var c := p-Vector2(0,17*t+20*u)
	var r := 10*sin((t+u)*PI/2)
	# A suspended shrine lantern leaves drifting motes as it rises.
	for j in range(8):
		var a := j*2.4+u*2
		m._star(p+Vector2(18*sin(a),10-fposmod(j*8+(t+u)*25,51)),(1-u)*(2+j%3),GOLD)
	_oval(m,c-Vector2(0,r),r*0.46,r*0.77,GOLD,1)
	m._disc(c,r*1.6,Color(GOLD,0.33))
	m._disc(c,r,Color("ff943e"))
	m._disc(c,0.7*r,WHITE)
	for side in [-1,1]:
		m._line(c+Vector2(-r,side*r*0.78),c+Vector2(r,side*r*0.78),GOLD,1)
		m._line(c+Vector2(side*r*0.55,-r),c+Vector2(side*r*0.55,r),GOLD)
	m._line(c+Vector2(0,r),c+Vector2(0,r*1.9),PINK,1)

static func _tidal(m, p: Vector2, t: float, u: float) -> void:
	var crest := p+Vector2(-35*(1-t)+u*23,9)
	for j in range(24):
		var f := j/23.0
		var height := sin(PI*f)*27*t*(1-u)
		var edge := crest+Vector2(32*f-20+8*sin(f*PI),-height)
		m._line(crest+Vector2(32*f-20,0),edge,SEA,1)
		m._line(edge,edge+Vector2(0,height*0.38),SKY,1)
		m._disc(edge,2,WHITE)
	for j in range(9):
		var d := Vector2.from_angle(PI+j*PI/8)
		var h := crest+d*(12+j%3*6)*(t+u)
		m._disc(h,2*(1-u),SKY)
		if j%2==0:
			m._line(h,h+d.rotated(0.85)*6,GOLD,1)
			m._line(h+d.rotated(0.85)*6,h+d*12,WHITE)
			m._star(h+d*12,4*(1-u),GOLD)

static func _guard(m, p: Vector2, t: float, u: float) -> void:
	var r := 19*t*(1-smoothstep(0.59,1,u))
	var c := p+Vector2(12,0)
	var base := c+Vector2(0,r)
	for j in range(7):
		var a := PI+0.22+j*0.45
		var tip := c+Vector2.from_angle(a)*r
		_tri(m,base,tip-Vector2(5,0),tip+Vector2(5,0),SEA)
		m._line(base,tip,SKY,1)
		m._disc(tip,4*t*(1-u),SKY)
		m._disc(tip,2*t*(1-u),WHITE)
	m._disc(c,r*0.4,INK)
	m._disc(c,r*0.32,WHITE)
	m._disc(c-Vector2(2,2),r*0.17,MINT)
	for side in [-1,1]:
		var v: Vector2 = Vector2(cos((t+u)*5),sin((t+u)*5)*0.45)*side*r*1.4
		m._disc(c+v,3,SKY)
		m._star(c+v,3,WHITE)

static func _ebb(m, hand: Vector2, p: Vector2, t: float, u: float) -> void:
	var axis := (p-hand).orthogonal().normalized()
	var head := smoothstep(0,1,t)
	var tail := smoothstep(0.13,1,u)
	# Outline both ribbons first. Paint the nearer ribbon over each crossing.
	for layer in range(3):
		for j in range(64):
			var a := lerpf(tail,head,j/64.0)
			var b := lerpf(tail,head,(j+1)/64.0)
			var theta := a*TAU*2.3-(t+u)*7
			var next := b*TAU*2.3-(t+u)*7
			for side in [-1,1]:
				var signum: int = side if cos(theta)>0 else -side
				var v := hand.lerp(p,a)+axis*sin(theta)*10*signum
				var w := hand.lerp(p,b)+axis*sin(next)*10*signum
				if layer == 0:
					m._line(v,w,INK,3)
				elif layer == 1:
					m._line(v,w,SKY if signum>0 else LILAC,2)
				else:
					m._line(v,w,WHITE)
					if j==63: m._star(w,5,WHITE)
	if u>0: m._ring(p,22*sqrt(u),SKY,5*u)

static func _moon(m, x: float, t: float, u: float) -> void:
	var c := Vector2(x,40-17*t)
	var r := 17*smoothstep(0,0.54,t)*(1-smoothstep(0.5,1,u))
	m._disc(c,r*1.33,Color(LILAC,0.25))
	m._disc(c,r,WHITE)
	m._disc(c+Vector2(0.39,-0.22)*r,r*0.81,INK)
	_oval(m,c,r*1.1,r*1.1,LILAC)
	for j in range(7):
		m._star(c+Vector2.from_angle(j*TAU/7+t+u)*r*1.55,3*(1-u),SKY)

static func _moon_wave(m, p: Vector2, t: float, u: float, slot: int) -> void:
	for j in range(3):
		var prev := Vector2.ZERO
		for k in range(26):
			var x := p.x-25+k*2
			var h := 29*t*(1-u)+5*cos(x*0.17-(t+u)*6)+4*sin(x*0.25+j)
			var pos := Vector2(x,111-h+j*5)
			if k>0:
				if j==0: m._line(pos,Vector2(x,113),Color("3638a9",0.68),1)
				m._line(prev,pos,[WHITE,SKY,LILAC][j],1 if j==0 else 0)
			prev = pos
	for j in range(4):
		var a := fposmod(j*0.25+t+u,1)
		m._star(p+Vector2(19*sin(j+slot*3),8-a*40),sin(a*PI)*4,SKY)
