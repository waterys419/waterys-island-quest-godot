extends RefCounted
## Physical actions on the logical battle grid. Movement belongs to BattleMotion.
const INK := Color("252044")
const SUN := Color("ffc440")
const ICE := Color("71cfff")
const RED := Color("ff5060")
const LIGHT := Color("fff9d7")
const GREEN := Color("54efac")
const COLORS := {4:SUN,5:ICE,6:LIGHT,7:GREEN,10:INK,14:RED,22:RED,28:SUN,
	1006:ICE,1007:LIGHT,1008:ICE,1009:RED,1010:SUN,1011:SUN,1012:RED}

static func shield(m, c: Vector2, face: Color) -> void:
	for y in range(-13,15):
		var w := mini(11,14-y)
		m._line(c+Vector2(-w,y),c+Vector2(w,y),INK)
		if y>-13 and w>0:
			m._line(c+Vector2(1-w,y),c+Vector2(w-1,y),SUN)
		if y>-11 and w>2:
			m._line(c+Vector2(3-w,y),c+Vector2(w-3,y),face)
			m._line(c+Vector2(0,y),c+Vector2(w-3,y),Color("3864aa"))
	m._star(c-Vector2(0,3),5,LIGHT)

static func sand(m, hand: Vector2, p: Vector2, time: float) -> void:
	# Three fans of ochre grit crest separately and settle in a dune.
	for wave in range(3):
		var a := clampf((time-0.22*wave)*0.72,0,1)
		if a==0: continue
		for i in range(105):
			var f := minf(1,a*(1+(i%7)*0.055))
			var drift := Vector2(sin(i*71.3)*30,13-absf(cos(i*8.6))*7)
			var q := hand.lerp(p+drift,f)-Vector2(0,(17+i%36)*sin(f*PI))
			m._disc(q,1 if i%3 else 0,[Color("99512a"),SUN,Color("ffe8a4"),Color("d88437")][i%4])

static func paint(m, hand: Vector2, ends: PackedVector2Array) -> void:
	var t := clampf(m.phase+1,0,1)
	var u := maxf(0,m.phase)
	var a := t+u
	var first: Vector2 = ends[m.targets[0]]
	if m.motif=="parade":
		sand(m,hand,first,a)
		return
	if m.spell_id==6:
		# Short comic breath marks at the mouth, never a projectile.
		for i in range(-1,2):
			var v := Vector2(1,i*0.56)
			var mouth := hand-Vector2(2,9)
			m._line(mouth+v*4,mouth+v*(10+3*sin(a*17)),INK,1)
			m._line(mouth+v*4,mouth+v*(10+3*sin(a*17)),LIGHT)
		return
	if m.spell_id==14:
		for i in range(68):
			var f := fmod(a*0.61+i*0.132,1)
			var q := first+Vector2(sin(i*72.1)*59+sin(f*9+i)*6,95*f-76)
			var tail := q+Vector2(roundf(2*cos(f*12+i)),2)
			m._line(q+Vector2.DOWN,tail+Vector2.DOWN,INK,1)
			m._line(q,tail,[SUN,GREEN,RED,ICE,LIGHT][i%5],1)
		return
	if m.spell_id==1007:
		var last: Vector2 = ends[m.targets[-1]]
		var blade := (first-Vector2(40,32)).lerp(last+Vector2(32,10),smoothstep(0.35,1.4,a))
		for i in range(40):
			m._line(blade+Vector2(-i,-i*0.33),blade+Vector2(-i,-i*0.33+5*sin(i*PI/40)),LIGHT if i<28 else ICE)
		return
	for slot in m.targets:
		var p := ends[slot]
		var high := p-Vector2(0,32)
		match m.spell_id:
			4: # Slam
				var ground := p+Vector2(0,12)
				for i in range(5):
					var q := ground-Vector2(6*i,49*(1-t)+i*2)
					m._line(q,q-Vector2(3,12),SUN if i%2 else LIGHT,1)
				for i in range(11):
					m._disc(ground+Vector2((i-5)*7*u,-sin(PI*u)*(10+i%4*6)),3*(1-u),Color("b0754e"))
			5:
				shield(m,p+Vector2(18,17-23*t+14*u*u),ICE)
			7: # Breath spirals inward, then lifts leaves.
				for i in range(7):
					var theta := i*2.4+a*5
					var q := p+Vector2(cos(theta)*(34-15*t),sin(theta)*11+17-52*a/2)
					m._line(q,q+Vector2(5,-4),GREEN,1)
					m._line(q,q+Vector2(4,-3),LIGHT)
					m._line(q-Vector2(7,1),q-Vector2(2,3),LIGHT)
			10:
				for i in range(18):
					var f := fmod(i*0.21+a*0.46,1)
					var q := p+Vector2(sin(i*39.0)*(12+25*f),24-69*f)
					var r := sin(PI*f)*(10+i%6)*(1-u*0.72)
					m._disc(q,r+1,Color("443954"))
					m._disc(q-Vector2(0,2),r,Color("817b98"))
					m._disc(q-Vector2(3,5),r*0.61,Color("ccc5d3"))
			22:
				for side in [-1,1]:
					var c := p+Vector2(side*(5+u*21),u*u*12)
					m._line(c+Vector2(0,-12),c+Vector2(0,9),INK,4)
					m._line(c+Vector2(0,-12),c+Vector2(0,9),RED,3)
					m._line(c+Vector2(0,-10),c+Vector2(0,3),LIGHT,1)
					m._disc(c+Vector2(0,7),1,LIGHT)
				m._line(p-Vector2(0,18),p+Vector2(0,30*t-18),SUN,1)
			28:
				var sun := p-Vector2(0,11+30*t+6*u)
				for i in range(12):
					var dir := Vector2.from_angle(i*TAU/12+a)
					m._line(sun+dir*15,sun+dir*(19+4*(i%2)),SUN,1)
				m._disc(sun,13,Color("eb652d"))
				m._disc(sun,11,SUN)
				m._disc(sun,8,LIGHT)
				m._arc(p,23,-2.7+3.9*t+u,2.5,SUN)
			1006:
				var c := hand+Vector2(9+13*t-12*u,0)
				shield(m,c,RED)
				for i in range(3):
					m._line(c-Vector2(15,i*7),c-Vector2(27+i*4,i*7),LIGHT)
				if u>0: m._star(p,13*(1-u),SUN)
			1008:
				for i in range(5):
					var base := p+Vector2(i*8-16,25)
					var h := (20+6*(i%2))*minf(1,t*1.5-i*0.09)*(1-u*u)
					m._line(base,base-Vector2(0,h),INK,4)
					m._line(base,base-Vector2(0,h),ICE,3)
					m._line(base-Vector2(2,0),base-Vector2(2,h),LIGHT)
			1009:
				var c := high+Vector2(0,5)
				m._arc(c,15,a*4,4.7,RED)
				var v := Vector2.from_angle(a*4)
				m._line(c+v*10,c+v*20,LIGHT,1)
				m._line(c+v*20,c+v*15-v.orthogonal()*7,LIGHT,1)
			1010:
				var pole := high+Vector2(-9,-16+4*sin(a*6+slot))
				m._line(pole,pole+Vector2(0,25),INK,1)
				m._line(pole,pole+Vector2(0,25),SUN)
				for i in range(22):
					var q := pole+Vector2(i,2*sin(i*0.3+a*9))
					m._line(q,q+Vector2(0,14),[RED,ICE,GREEN][slot])
					m._disc(q+Vector2(0,7+3*sin(i*PI/21)),1,LIGHT)
				for x in [6,15]: m._disc(pole+Vector2(x,4),1,INK)
			1011:
				for side in [-1,1]:
					for i in range(23):
						var q := p+Vector2(side*(3+u*26+(i/4)%2*3),i-13+u*u*17)
						m._line(q,q+Vector2(side*(10+i%3),0),INK if i%6==0 else ICE,1)
				m._line(p-Vector2(0,32*(1-t)),p+Vector2(0,14*t),SUN,2)
			1012:
				var ankle := p+Vector2(-6,11)
				var toe := hand.lerp(ankle,t)+Vector2(0,4*sin(t*PI))
				m._line(toe-Vector2(17,2),toe,INK,3)
				m._line(toe-Vector2(16,2),toe,LIGHT,1)
				for i in range(3):
					var v := Vector2.from_angle(-1.3+i*0.63)
					m._line(ankle+v*(4+u*9),ankle+v*(7+6*t+u*9),RED,1)
