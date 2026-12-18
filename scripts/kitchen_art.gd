extends RefCounted
## Hand-authored pixel stamps. Each cell occupies exactly two battle pixels.
const PALETTE := {"#":Color("3b2139"),"w":Color("fff8d5"),"o":Color("f49c38"),
	"r":Color("ed3441"),"b":Color("a34828"),"g":Color("64df64"),
	"y":Color("ffdf63"),"a":Color("54dbff"),"p":Color("b67bff")}
const PIE := [
	"    #######    ",
	"  ##yybybyy##  ",
	" #oyybyyybyyo# ",
	"#oyyyyyyyyyyyo#",
	"#yoyoyoyoyoyoy#",
	" #brrrrrrrrrb# ",
	" #oobbbbbbbbo# ",
	"  #ooooooooo#  ",
	"  ###########  "]
const CUP := [
	" #########  ",
	"#wbbbbbbbw# ",
	"#wwwwwwwww##",
	"#wwawwwaw# w#",
	"#wwwaaaaw# w#",
	" #wwwwww####",
	"  ######    ",
	"#wwwwwwwww# ",
	" #########  "]
const BURGER := [
	"   #######   ",
	" ##oywyywo## ",
	"#oywyyywyyyo#",
	"#ooooooooooo#",
	"#grrggggrrgg#",
	" #bbbbbyyyb# ",
	"#oooooooyooo#",
	" ########### "]
const SLICE := [
	" ########### ",
	"#yoooooooooy#",
	" #yyyyrryyy# ",
	"  #rryrryy#  ",
	"  #rryyyyy#  ",
	"   #yyyrr#   ",
	"    #yyrr#   ",
	"     #yy#    ",
	"     #y#     ",
	"      #      "]
const PEPPER := [
	"        gg  ",
	"         gg ",
	"       #ggg#",
	"      #rrrb#",
	"     #rwrbb#",
	"    #rwrrb# ",
	"  ##rrrrb#  ",
	" #rrrbb##   ",
	" #####      "]
const BOTTLE := [
	"  ####  ",
	"  #oo#  ",
	"  #ww#  ",
	"  # a#  ",
	" #wppa# ",
	"#wwpppa#",
	"#wpyypp#",
	"#wppypa#",
	" #pppa# ",
	"  ####  "]
const BISCUIT := [
	"  #####  ",
	" #yoyby# ",
	"#ybyyyyo#",
	"#yyybyyo#",
	"#yoyyybo#",
	" #ybyyo# ",
	"  #####  "]
const FOODS := {2:CUP,11:PIE,17:CUP,20:SLICE,21:BURGER,26:SLICE,27:BURGER,30:PIE,
	1004:BOTTLE,1024:CUP,1028:CUP,1030:PEPPER,1031:BISCUIT,1032:BURGER,1033:BISCUIT,1035:BURGER}

static func stamp(m, center: Vector2, art: Array, zoom := 2) -> void:
	var start := Vector2i((center-Vector2(art[0].length(),art.size())*zoom/2).round())
	for y in range(art.size()):
		for x in range(art[y].length()):
			var symbol: String = art[y][x]
			if symbol!=" ":
				m.pixels.fill_rect(Rect2i(start+Vector2i(x,y)*zoom,Vector2i.ONE*zoom),PALETTE[symbol])

static func steam(m, q: Vector2, a: float, count: int) -> void:
	for i in range(count):
		for j in range(12):
			var pos := q+Vector2(i*6-5+2*sin(j*0.51-a*11+i),-10-j)
			m._disc(pos,1 if j<6 else 0,PALETTE.w)

static func paint(m, hand: Vector2, ends: PackedVector2Array) -> void:
	var t := clampf(m.phase+1,0,1)
	var u := maxf(m.phase,0)
	var a := t+u
	for slot in m.targets:
		var p := ends[slot]
		var q := p-Vector2(0,24+9*sin(a*PI/2))
		var tip := hand.lerp(p,t)
		if m.motif=="jubilee":
			stamp(m,q+Vector2(12*cos(a*PI),4*sin(a*PI)),CUP)
			for i in range(9):
				var dir := Vector2.from_angle(i*TAU/9+a*3)
				m._ring(q+dir*(15+9*sin(a*PI/2)),3+i%3,PALETTE.a,a)
			continue
		match m.spell_id:
			2:
				stamp(m,q,CUP)
				steam(m,q,a,3)
			11:
				stamp(m,q,PIE)
				steam(m,q,a,2)
				for i in range(3):
					var cross := p+Vector2((i-1)*20,7-50*fmod(0.63*a+i*0.38,1))
					for v in [Vector2.UP,Vector2.RIGHT]:
						m._line(cross-v*4,cross+v*4,PALETTE.g,2)
						m._line(cross-v*4,cross+v*4,PALETTE.w)
			17:
				var reach := 26-14*sin(a*PI/2)
				for side in [-1,1]: stamp(m,q+Vector2(side*reach,0),CUP)
				if absf(a-1)<0.35: m._star(q-Vector2(0,14),7,PALETTE.y)
			20:
				m._arc(p,21,a*3,1.7,PALETTE.o)
				stamp(m,p+Vector2.from_angle(a*3)*21,SLICE)
			21:
				stamp(m,q+Vector2(0,roundf(4*sin(14*a))),BURGER)
				for i in range(8):
					var f := fmod(a+i*0.33,1)
					m._disc(q+Vector2(sin(i*31)*16,8+19*f),1,PALETTE.y)
			26:
				for i in range(3):
					var f := clampf(a-i*0.15,0,1)
					stamp(m,hand.lerp(p,f)+Vector2((i-1)*13,-34*sin(PI*f)-10*(i%2)-u*10),SLICE,1)
			27:
				stamp(m,p-Vector2(0,55*(1-t*t)+absf(sin(u*PI*2))*12),BURGER,3)
				for i in range(9):
					m._disc(p+Vector2((i-4)*8*u,-sin(u*PI)*(17+i%3*11)),2,PALETTE.o)
			30:
				q.y -= 17
				var cloth := q+Vector2(0,8)
				for i in range(8):
					for j in range(3):
						m.pixels.fill_rect(Rect2i(Vector2i(cloth.round())+Vector2i(i*4-16,j*4),Vector2i(4,4)),PALETTE.w if (i+j)%2 else PALETTE.r)
				stamp(m,q,[PIE,CUP,BURGER][slot])
			1004:
				stamp(m,q-Vector2(0,6*sin(a*5+slot)),BOTTLE)
				for i in range(4):
					m._disc(q+Vector2(6*sin(i+a*5),12+22*fmod(a+i*0.25,1)),2,PALETTE.p)
			1024:
				for i in range(12):
					var f := fmod(a*0.67+i*0.34,1)
					m._disc(q+Vector2(sin(i*19.2)*f*32,4-29*f),6*sin(PI*f),Color("b5ede3"))
				stamp(m,q,CUP)
			1028:
				m._ring(q+Vector2(0,9),8+18*fmod(a+slot*0.3,1),PALETTE.a,a)
				stamp(m,q+Vector2(6*sin(a*6),0),CUP)
				for i in range(4):
					var leaf := q+Vector2.from_angle(i*PI/2+a*3)*18
					m._line(leaf,leaf+Vector2(4,-3),PALETTE.g,1)
			1030:
				for i in range(9):
					var f := fmod(a*2+i*0.27,1)
					m._disc(tip+Vector2(i*3-12,-23*f),4*(1-f),PALETTE.r if i%2 else PALETTE.y)
				stamp(m,tip+Vector2(0,-8*u),PEPPER)
			1031:
				for i in range(20):
					m._disc(hand.lerp(tip,i/20.0)+Vector2(0,sin(i+a*6)*5+12*u),i%3,PALETTE.o)
				stamp(m,tip-Vector2(0,13*sin(a*PI)),BISCUIT)
			1032:
				stamp(m,hand.lerp(q,t)-Vector2(0,32*sin(t*PI)+6*sin(u*PI)),[BISCUIT,BURGER,SLICE][slot])
			1033:
				for i in range(3):
					stamp(m,p+Vector2.from_angle(i*TAU/3+a*4)*23,BISCUIT,1)
			1035:
				stamp(m,q-Vector2(0,4*sin(a*9+slot)),BURGER)
				for i in range(5):
					var bar := p+Vector2(i*6-12,16)
					m._line(bar,bar-Vector2(0,5),PALETTE.g if i<5*t else PALETTE["#"],2)
