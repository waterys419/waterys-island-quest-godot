extends Control
## A transparent, non-interactive layer between the painted title and its buttons.
## Positions are on the same 384 x 216 design canvas as the title menu.
const STEP := 1.0 / 24.0
# Every periodic term completes an integer number of turns per minute.
const PERIOD := 60.0
# Start second, crossing duration, altitude, apparent scale. Some are already in flight at zero.
const FLOCK := [
	Vector4(55,19,88,1.1),Vector4(56.2,20,96,0.78),Vector4(8,32,82,0.59),
	Vector4(23,15,93,1.25),Vector4(32,24,85,0.76),Vector4(33.2,25,93,0.67),
	Vector4(52,29,81,0.65),Vector4(1,22,88,0.83),Vector4(2.4,22,81,0.6),
	Vector4(10,17,96,1.0),Vector4(14,19,83,0.68),Vector4(17,24,89,0.74),
	Vector4(24.4,15,84,0.91),Vector4(29,28,98,0.57),Vector4(38,18,91,1.07),
	Vector4(39,19,83,0.75),Vector4(44,23,88,0.97),Vector4(46,22,97,0.8)]
const REVERSE := [2,3,6,9,11,12,14,15]
const GULL = preload("res://assets/title_fx/gull.svg")
const WING = preload("res://assets/title_fx/wing.svg")
const LEAF = preload("res://assets/title_fx/leaf.svg")
const SUNLEAF = preload("res://assets/title_fx/sunleaf.svg")
const GLINT = preload("res://assets/title_fx/glint.svg")
const FLOWER = preload("res://assets/title_fx/flower.svg")
const FIREFLY = preload("res://assets/title_fx/firefly.svg")
const SUN := Vector2(84.5,112)
const WATER := [Vector2(85,129),Vector2(88,133),Vector2(78,137),Vector2(87,142),
	Vector2(120,134),Vector2(145,140),Vector2(181,146),Vector2(148,152),
	Vector2(146,158),Vector2(191,165),Vector2(209,133),Vector2(108,139),
	Vector2(134,132),Vector2(163,150),Vector2(186,154),Vector2(201,150),Vector2(162,159),
	Vector2(100,130),Vector2(148,147),Vector2(182,131),Vector2(153,168),Vector2(195,159)]
const FIREFLIES := [Vector2(166,166),Vector2(220,151),Vector2(231,176),Vector2(193,132),
	Vector2(178,143),Vector2(204,169),Vector2(165,126),Vector2(231,125),
	Vector2(173,109),Vector2(196,148),Vector2(225,114),Vector2(203,129),
	Vector2(230,161),Vector2(185,118),Vector2(166,187),Vector2(147,172),
	Vector2(253,134),Vector2(264,154),Vector2(91,175),Vector2(53,186),
	Vector2(119,189),Vector2(221,190),Vector2(179,156),Vector2(213,102)]
const MEADOW := [Vector2(155,204),Vector2(175,192),Vector2(188,198),Vector2(200,190),
	Vector2(212,187),Vector2(272,168),Vector2(322,158),Vector2(340,150),Vector2(309,207),Vector2(162,211),Vector2(288,207),Vector2(334,204),Vector2(149,198)]
const GARDEN := [Vector2(63,201),Vector2(95,204),Vector2(232,148),Vector2(242,156),
	Vector2(256,146),Vector2(269,138),Vector2(198,182),Vector2(86,209),Vector2(110,199),Vector2(238,158)]
const DAY_BOUGHS := [Vector2(71,104),Vector2(87,15),Vector2(101,13),Vector2(303,13),Vector2(335,30),Vector2(48,65),Vector2(103,2),Vector2(85,30),Vector2(321,36)]
const NIGHT_BOUGHS := [Vector2(71,6),Vector2(176,69),Vector2(191,84),Vector2(213,54),Vector2(233,103),Vector2(52,6),Vector2(182,48),Vector2(236,56),Vector2(175,87)]
var daylight := true
var elapsed := 0.0
var _remainder := 0.0
var _soft := GradientTexture2D.new()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(384,216)
	_soft.width = 64
	_soft.height = 64
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5,0.5)
	_soft.fill_to = Vector2(1,0.5)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0,0.25,0.6,1])
	ramp.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.68),Color(1,1,1,0.19),Color(1,1,1,0)])
	_soft.gradient = ramp
	visibility_changed.connect(_sync_processing)
	_sync_processing()

func _sync_processing() -> void:
	set_process(is_visible_in_tree())

func use_day(value: bool) -> void:
	daylight = value
	queue_redraw()

func _process(delta: float) -> void:
	_remainder += delta
	if _remainder < STEP: return
	elapsed = fposmod(elapsed + _remainder, PERIOD)
	_remainder = 0.0
	queue_redraw()

func _glow(at: Vector2, radius: Vector2, color: Color) -> void:
	draw_texture_rect(_soft,Rect2(at-radius,2.0*radius),false,color)

func _draw() -> void:
	var t := TAU * elapsed / PERIOD
	_weather(t)
	if daylight:
		_coast(t)
	else:
		_porch(t)
	_breeze(t)
	_falling(t)

func _weather(t: float) -> void:
	# Soft cloud banks at different depths. Their shadows cross the hills below.
	for i in range(9):
		var u := fposmod(t/TAU*(2+i%3)+i*0.371,1.0)
		var strength := sin(PI*u)
		var p := Vector2(79+208*u,84+4*(i%4)+3*sin(PI*u+i)) if daylight else Vector2(181+51*u,66+6*(i%6))
		var tint := Color("ffdab6") if daylight else Color("cfb6ec")
		tint.a = strength*0.39
		for j in range(5):
			var offset := Vector2(j-2,-absf(sin(j*2.1+i))*0.53)
			var radius := Vector2(12+i%5,4+absf(sin(j+i))*4) if daylight else Vector2(8,3.8)
			var center := p+offset*radius.x*0.61
			_glow(center,radius,tint)
			_glow(center+Vector2(0,2),radius*Vector2(1.2,0.46),Color(0.32,0.28,0.59,0.17*strength))
		if daylight and i%2==0:
			_glow(Vector2(104+169*u,113+1.25*i),Vector2(58,18),Color(0.06,0.15,0.31,0.4*strength))
		elif not daylight:
			var bank := Vector2(171+50*u,139+5*(i%7)+3*sin(t*3+i))
			_glow(bank,Vector2(19,5+i%3),Color(0.72,0.82,1,0.24*strength))
			_glow(bank+Vector2(2,2),Vector2(21,2),Color(0.62,0.81,1,0.22*strength))

func bird_position(i: int, seconds: float) -> Vector2:
	var flight: Vector4 = FLOCK[i]
	var u := minf(1.0,fposmod(seconds-flight.x,PERIOD)/flight.y)
	var x := lerpf(-14,398,u)
	if i in REVERSE: x = 384-x
	return Vector2(x,maxf(85,flight.z)+3*sin(TAU*u+i)+1.2*sin(4*TAU*u+i))

func _birds(t: float) -> void:
	for i in range(FLOCK.size()):
		var p := bird_position(i,elapsed)
		# Pass behind the framing trees. Resets only happen beyond the canvas.
		if p.x < 47 or p.x > 328: continue
		var scale_factor: float = FLOCK[i].w
		var alpha := smoothstep(47,62,p.x)*smoothstep(0,20,328-p.x)
		var facing := -1.0 if i in REVERSE else 1.0
		var glide := smoothstep(-0.45,0.65,sin(t*13+i))
		var beat := sin(t*(49+3*i)+i)
		var lift := lerpf(0.48,0.23+0.87*beat,glide)
		var side := Vector2(facing,1)*scale_factor
		var roll := 0.11*cos(t*7+i)*facing
		var shade := Color(0.64,0.74,0.92,alpha)
		# Far wing, tapered body and near wing share a shoulder, with a slight phase lag.
		draw_set_transform(p,roll,side*Vector2(-0.83,0.84*lift+0.09*cos(t*(49+3*i)+i)))
		draw_texture_rect(WING,Rect2(-9.4,-7.1,10,7.6),false,shade)
		draw_set_transform(p,roll,side)
		draw_texture_rect(GULL,Rect2(-7,-2.3,15,5),false,Color(1,1,1,alpha))
		draw_set_transform(p,roll,side*Vector2(1.0,lift))
		draw_texture_rect(WING,Rect2(-10.3,-7.5,11,8),false,Color(1,1,1,alpha))
	draw_set_transform(Vector2.ZERO)

func _sprite(tex: Texture2D, at: Vector2, extent: Vector2, angle: float, tint: Color) -> void:
	draw_set_transform(at,angle)
	draw_texture_rect(tex,Rect2(-extent/2,extent),false,tint)
	draw_set_transform(Vector2.ZERO)

func _falling(t: float) -> void:
	for i in range(28 if daylight else 14):
		var f := fposmod(t/TAU*(4+i%5)+i*0.618,1.0)
		var angle := f*TAU*(1+i%3)+i
		var p: Vector2
		if daylight:
			var x := 51.0+i%5*7 if i%2==0 else 304.0+i%5*7
			p = Vector2(x+12*sin(angle*0.5)+f*8,39+98*f)
			if i%4==3: p = Vector2(148+i%7*9+11*sin(angle),102+91*f)
		else:
			p = Vector2(169+i%7*10+9*sin(angle),60+105*f)
		var tint := Color.WHITE
		tint.a = 0.94*sin(PI*f)
		var span := 4.5+i%4
		var extent := Vector2(span*(0.47+0.36*cos(angle)),span)
		var tex := SUNLEAF if daylight else LEAF
		if i%3==1:
			tex = FLOWER
			tint *= Color("ffb891") if daylight else Color("a6a4fe")
		_sprite(tex,p,extent,angle*0.6,tint)

func _breeze(t: float) -> void:
	# Rooted stems bend with a travelling gust. Leaf tips lag the stem.
	var roots := MEADOW if daylight else GARDEN
	var branches := DAY_BOUGHS if daylight else NIGHT_BOUGHS
	var green := Color("708624") if daylight else Color("28504e")
	var light := Color("bdd346") if daylight else Color("356661")
	for i in range(roots.size()+branches.size()):
		var hanging := i>=roots.size()
		var root: Vector2 = branches[i-roots.size()] if hanging else roots[i]
		var wind := sin(t*12-root.x*0.054)+0.65*sin(t*19-root.x*0.024)+0.35*sin(t*35+i)
		# Flecks of light rake across the leaves as the canopy opens in a gust.
		if not hanging:
			var light_sweep := 0.5+0.5*sin(t*7-root.x*0.13+0.45*wind)
			var tint := Color("ffde65") if daylight else Color("9480db")
			tint.a = light_sweep*0.33
			_glow(root+Vector2(wind,-4),Vector2(10,5),tint)
		for j in range(3):
			var base := root+Vector2((6 if hanging else 4)*(j-1),sin(j+i))
			var h := (6+3*cos(i*2+j))*(1 if hanging else -1)
			var tip := base+Vector2((j-1)*2.6+wind*(1.1+0.24*j),h)
			var bend := base.lerp(tip,0.55)-Vector2(wind*0.52,0)
			draw_line(base,bend,green,0.8,true)
			if not hanging: draw_line(bend,tip,light,0.7,true)
			var length := (11.0+2*cos(i+j*2)) if hanging else (6.5+sin(i+j))
			var rotation := (1-j)*0.68+wind*0.18+0.19*sin(t*21+i+j)
			if not hanging: rotation += PI+0.6
			var mid := bend+Vector2(0,length*0.49).rotated(rotation)
			var ink := Color.WHITE.lerp(Color("91a9bf"),0.18*j)
			_sprite(SUNLEAF if daylight else LEAF,mid,Vector2(length*0.78,length),rotation,ink)
			if not hanging and j!=1:
				_sprite(FLOWER,tip,Vector2(5.2,5.2),wind*0.2,Color.WHITE if daylight else Color("a7a3ff"))

func _coast(t: float) -> void:
	_birds(t)
	# Cascading highlights and spray at the distant waterfall.
	for i in range(8):
		var f := fposmod(t/TAU*(42+i%3)+0.37*i,1.0)
		var p := Vector2(205+i%4-2*f,114+12*f*f)
		draw_line(p,p+Vector2(-0.4,2.7),Color(0.87,1,1,0.64*sin(PI*f)),0.8,true)
	_glow(Vector2(205,127),Vector2(7,3),Color(0.78,1,1,0.42+0.18*sin(29*t)))
	# Broad, feathered rays fan out from the sunset into the foreground.
	_glow(SUN,Vector2(28,24),Color(1,0.78,0.29,0.18+0.05*sin(t*12)))
	for i in range(3):
		var angle := 0.13+0.155*i+0.015*sin(t*4+i)
		draw_set_transform(SUN,angle)
		_glow(Vector2(64,0),Vector2(86,3+i*2),Color(1,0.88,0.53,0.18+0.05*sin(t*7+i)))
	draw_set_transform(Vector2.ZERO)
	# Broken crests move shoreward in small groups, staying within the painted water.
	for i in range(WATER.size()):
		var origin: Vector2 = WATER[i]
		for k in range(3):
			var phase := fposmod(t/TAU*(15+2*(i%4))+0.37*i+k/3.0,1.0)
			var p := origin+Vector2(4.0*sin(t*9+i*7+k*2),4.0*phase-2.0)
			var swell := sin(PI*phase)
			var tint := Color("fff5b2") if i<4 else Color("b4faff")
			tint.a = swell*swell*(0.78 if i<4 else 0.6)
			_glow(p,Vector2((4.5+k*2)*swell,0.85),tint)
			if i<4:
				_glow(p+Vector2(2,0),Vector2(1.4,2.0),Color(1,1,0.9,pow(swell,14)*0.75))
	for i in range(48):
		var f := fposmod(t/TAU*(5+i%6)+i*0.618,1.0)
		var x := 102.0+fmod(i*47.3,104.0)+12*f+2.2*sin(t*9+i)
		var p := Vector2(x,119+(x-102)*0.36+12*sin(i*4.4)-23*f)
		if i%3==1: p = Vector2(269+fmod(i*29.7,65.0)+6*sin(t*5+i),150-46*f+7*cos(i))
		var light := sin(PI*f)*(0.66+0.34*sin(t*24+i*5))
		var diameter := (7.0+i%6)*(0.72+0.45*light)
		_glow(p,Vector2.ONE*diameter*0.82,Color(1,0.7,0.17,light*0.44))
		_sprite(GLINT,p,Vector2.ONE*diameter,0.25*sin(i+9*t),Color(1,1,1,light))
	for i in range(14):
		var p := Vector2(143+i%6*9,147+i%4*4)
		var f := fposmod(t/TAU*(19+i%4)+i*0.23,1.0)
		draw_set_transform(p,0,Vector2(1.45,0.36))
		draw_arc(Vector2.ZERO,1+f*5,0.25,2.85,9,Color(0.75,1,1,0.7*sin(PI*f)),1.25,true)
	draw_set_transform(Vector2.ZERO)

func _porch(t: float) -> void:
	for i in range(14):
		var p := Vector2(191+i%7*6.6,67+9*(i/7)+5*sin(i*4.1))
		var light := pow(0.5+0.5*sin(t*(7+i)+i),3)
		_sprite(GLINT,p,Vector2.ONE*(4+i%3),0.0,Color(0.6,0.8,1,light*0.82))
	for i in range(20):
		var f := fposmod(t/TAU*(13+i%3)+i*0.21,1.0)
		_glow(Vector2(171+i%10*4,123+i%3*1.5+3*f+3*(i/10)),Vector2(5,0.82),Color(0.64,0.85,1,0.78*sin(PI*f)))
	var pulse := 0.5+0.32*sin(t*17)+0.12*sin(t*43)+0.06*sin(t*69)
	_glow(Vector2(308,34),Vector2(26,31),Color(1,0.55,0.16,0.12+0.19*pulse))
	_glow(Vector2(308,34),Vector2(14,17),Color(1,0.89,0.5,0.1+0.24*pulse))
	_glow(Vector2(316,97),Vector2(6,22),Color(1,0.64,0.24,0.08+0.16*pulse))
	# The steam starts inside the cup rim and curves up past the painted wisp.
	for i in range(24):
		var u := fposmod(t/TAU*14+i/24.0,1.0)
		var drift := 2.2*sin(10*u-t*14)+1.1*sin(17*u-t*10)
		var p := Vector2(311.5+drift*sqrt(u)+3*u*u,149-27*u)
		_glow(p,Vector2(1.5+2*u,2.1),Color(1,0.91,0.8,0.25*sin(PI*u)))
	for i in range(FIREFLIES.size()):
		var drift := Vector2(5*sin((4+i%4)*t+i*3)+2*cos(t*17+i),5*cos((7+i%5)*t+i)+2*sin(16*t))
		var p: Vector2 = FIREFLIES[i]+drift
		var blink := pow(0.5+0.5*sin(t*(11+i%9)+i*4),2)
		var diameter := 4.0+i%4
		_glow(p,Vector2.ONE*(5+i%3),Color(0.79,1,0.32,0.71*blink))
		_sprite(FIREFLY,p,Vector2(diameter,diameter*0.83),sin(i+12*t)*0.65,Color(1,1,1,0.33+blink*0.67))
