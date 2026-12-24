extends Node2D
## Local stage, independent of world coordinates. The controller owns the story
## and pauses field input. This player owns only the shot and its seen flag.
const BOOK = preload("res://scripts/cutscene_book.gd")
const HOLD := 0.65
const SCREEN := Rect2(0,0,768,432)
const CENTER := Vector2(384,216)
var films := BOOK.book()
var id := ""
var film := {}
var elapsed := 0.0
var held := 0.0
var preview := false
var selecting := false
var selection := 0
var original_music := ""
var camera := CENTER
var zoom := 1.0
var _sprites := {}
var _glow: Texture2D
var _sound_index := 0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var img := Image.create(96,96,false,Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var d := Vector2(x-48,y-48).length()/48
			img.set_pixel(x,y,Color(1,1,1,pow(maxf(0,1-d),2)))
	_glow = ImageTexture.create_from_image(img)
	hide()

func busy() -> bool:
	return selecting or not id.is_empty()

func play(key: String, demo := false) -> bool:
	if not id.is_empty() or not films.has(key): return false
	if not demo and GameState.flags.has("SEEN_" + key): return false
	original_music = AudioManager.get_current_song()
	selecting = false
	preview = demo
	id = key
	film = films[id]
	_sound_index = 0
	elapsed = 0
	held = 0
	show()
	queue_redraw()
	return true

func reset() -> void:
	selecting = false
	id = ""
	film = {}
	_sprites.clear()
	hide()

func advance(dt: float, skip: bool) -> void:
	if selecting:
		if Input.is_action_just_pressed("cancel"):
			selecting = false
			hide()
		elif Input.is_action_just_pressed("confirm"):
			play(films.keys()[selection],true)
		else:
			var step := int(Input.is_action_just_pressed("move_down")) - int(Input.is_action_just_pressed("move_up"))
			selection = posmod(selection + step,films.size())
			queue_redraw()
		return
	if id.is_empty(): return
	elapsed += dt
	held = held + dt if skip else 0.0
	if held >= HOLD or elapsed >= film.duration:
		if preview:
			if AudioManager.get_current_song() != original_music and not original_music.is_empty():
				AudioManager.play_music(original_music)
		else:
			GameState.flags["SEEN_" + id] = true
			GameState.save_game()
		reset()
		return
	while _sound_index < film.sound.size() and elapsed >= film.sound[_sound_index][0]:
		var cue: Array = film.sound[_sound_index]
		_sound_index += 1
		if cue[1] == "music": AudioManager.play_music(cue[2])
		elif cue[1].begins_with("enemy_"): AudioManager.play_battle(cue[1])
		else: AudioManager.play_sfx(cue[1])
	queue_redraw()

func _draw() -> void:
	if selecting:
		draw_rect(SCREEN,Color("091727f7"))
		caption("DEBUG ROOM    /    CUTSCENES",42,Color("ffdc89"))
		for i in films.size():
			var key: String = films.keys()[i]
			if selection == i: draw_rect(Rect2(170,61+27*i,428,25),Color("235457"))
			caption(key.replace("start_boss:","").to_upper(),81+27*i,Color("ffdc89") if selection==i else Color.WHITE)
	elif not id.is_empty(): paint(self)

# The same three drawing operations are replayed by the frame strip fixture.
func sprite(tex: Texture2D, rect: Rect2, tint := Color.WHITE) -> void:
	draw_texture_rect(tex,rect,false,tint)

func box(rect: Rect2, tint: Color) -> void:
	draw_rect(rect,tint)

func caption(text: String, y: int, tint: Color) -> void:
	var font := UiTheme.get_pixel_font()
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x
	draw_set_transform(Vector2(roundf(384-width),y),0,Vector2(2,2))
	draw_string(font,Vector2.ZERO,text,HORIZONTAL_ALIGNMENT_LEFT,-1,8,tint)
	draw_set_transform(Vector2.ZERO)

func _sample(track: Array) -> Array:
	var n := 0
	while n+1 < track.size() and elapsed >= track[n+1][0]: n += 1
	var a: Array = track[n]
	var b: Array = track[mini(n+1,track.size()-1)]
	var u := smoothstep(a[0],b[0],elapsed) if b[0]>a[0] else 0.0
	var pos := Vector2(a[1],a[2]).lerp(Vector2(b[1],b[2]),u)
	return [pos,a,b,u]

func _screen(p: Vector2) -> Vector2:
	return (CENTER + (p-camera)*zoom).round()

func _back(out, bg: String, alpha := 1.0) -> void:
	var tex := AssetStore.get_v2_tex("battle/"+bg+"-background.png")
	out.sprite(tex,Rect2(_screen(Vector2.ZERO),(SCREEN.size*zoom).ceil()),Color(1,1,1,alpha))

func paint(out) -> void:
	var cam := _sample(film.camera)
	zoom = lerpf(cam[1][3],cam[2][3],cam[3])
	var margin := CENTER/zoom
	camera = cam[0].clamp(margin,SCREEN.size-margin)
	for fx in film.fx:
		if fx[0]=="shake" and elapsed>=fx[1] and elapsed<fx[2]:
			camera += Vector2(sin(83*elapsed),cos(61*elapsed))*fx[6]*(1-smoothstep(fx[1],fx[2],elapsed))
	out.box(SCREEN,Color.BLACK)
	_back(out,film.bg)
	for fx in film.fx:
		if fx[0]=="dawn" and elapsed>=fx[1]:
			_back(out,fx[6],smoothstep(fx[1],fx[2],elapsed))
	for a in film.cast:
		if elapsed>=a.keys[0][0] and elapsed<a.end: _actor(out,a)
	for fx in film.fx:
		if fx[0] not in ["shake","dawn","line"] and elapsed>=fx[1] and elapsed<fx[2]: _effect(out,fx)
	for y in [0,394]: out.box(Rect2(0,y,768,38),Color("071017"))
	for fx in film.fx:
		if fx[0]=="line" and elapsed>=fx[1] and elapsed<fx[2]: out.caption(fx[6],419,Color(fx[5]))
	if held>0:
		out.box(Rect2(304,17,160,4),Color("304452"))
		out.box(Rect2(304,17,160*held/HOLD,4),Color("ffe095"))
	var light := smoothstep(0,0.43,minf(elapsed,film.duration-elapsed))
	if light<1: out.box(SCREEN,Color(0,0,0,1-light))

func _frame(role: String, face: int, walking: bool) -> Texture2D:
	var step := int(elapsed*8)%4 if walking else 0
	var key := "%s/%d/%d/%s" % [role,face,step,walking]
	if _sprites.has(key): return _sprites[key]
	var tex: Texture2D
	if role in ["hero","waterys","gamer"]:
		tex = AssetStore.get_v2_char_frame(GameState.member_role(0) if role=="hero" else role,face,step,walking)
	elif role == "lord":
		tex = BattleView.KingBat.frame({"cape":face==1},false)
	else:
		tex = AssetStore.get_v2_battle_foe_frame(role)
	var crop := AtlasTexture.new()
	crop.atlas = tex.atlas if tex is AtlasTexture else tex
	var ink := Rect2(tex.get_image().get_used_rect())
	if tex is AtlasTexture: ink.position += tex.region.position
	crop.region = ink
	_sprites[key] = crop
	return crop

func _actor(out, a: Dictionary) -> void:
	var sample := _sample(a.keys)
	var start: Array = sample[1]
	var finish: Array = sample[2]
	var u: float = sample[3]
	var walking: bool = start[1]!=finish[1] or start[2]!=finish[2]
	var tex := _frame(a.role,start[3] if start.size()>3 else 3,walking)
	var h: float = a.height * zoom * lerpf(start[4] if start.size()>4 else 1.0,finish[4] if finish.size()>4 else 1.0,u)
	var size := (tex.get_size() * h / tex.get_height()).round()
	var at := _screen(sample[0])
	if a.bob == 0:
		var shade := AssetStore.get_soft_shadow_texture()
		if shade: out.sprite(shade,Rect2(at-Vector2(size.x*0.55,9),Vector2(size.x*1.1,21)))
	else:
		at.y += roundf(sin(elapsed*5)*a.bob)
		if a.role in ["gull","bat"]:
			size.y *= 0.85+0.15*cos(elapsed*19)
	out.sprite(tex,Rect2((at-Vector2(size.x*0.5,size.y)).round(),size))

func _light(out, p: Vector2, radius: float, col: Color) -> void:
	if radius < 0.5: return
	out.sprite(_glow,Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),col)

func _effect(out, fx: Array) -> void:
	var kind: String = fx[0]
	var t: float = elapsed - fx[1]
	var u: float = t / (fx[2]-fx[1])
	var at := _screen(Vector2(fx[3],fx[4]))
	var col := Color(fx[5])
	var amount := int(fx[6]) if fx[6] is int else 0
	match kind:
		"flash": out.box(SCREEN,Color(col,sin(PI*u)*0.88))
		"pulse": _light(out,at,(1+0.16*sin(t*6))*amount*zoom,Color(col,0.95))
		"gate":
			var radius := amount*zoom*sin(PI*u)
			_light(out,at,radius*1.6,col)
			for i in 54:
				var angle := i*TAU/54 + 2*t
				var p := at + Vector2(cos(angle)*0.63,sin(angle))*radius
				out.box(Rect2(p.round(),Vector2(5,5)),Color.WHITE if i%4==0 else col)
		"burst","bats":
			for i in (amount if kind=="bats" else 31):
				var angle := i*2.4
				var delta := Vector2(cos(angle),sin(angle))
				if kind=="bats":
					var p := at + delta.rotated(3*t)*(40+470*u*u+i*4)
					var size := Vector2(33+i*2,22+sin(t*22+i)*7)
					out.sprite(_frame("bat",0,false),Rect2(p.round(),size.round()),col)
				else:
					var p := at+delta*amount*zoom*(1-pow(1-u,3))*(0.45+0.09*(i%7))
					p.y += 48*u*u
					out.box(Rect2(p.round(),Vector2(3+i%5,5)),Color(col,1-u))
		"scan":
			var x := 768*(1-absf(2*u-1))
			for i in 10: out.box(Rect2(x-i*6,0,6,432),Color(col,0.45/(i+1)))
			out.box(Rect2(x,0,2,432),Color.WHITE)
		"snow","leaves","motes":
			for i in amount:
				var speed := 24 + i%8*9
				var x := fposmod(i*233.0+sin(t*2+i)*24+t*(42 if kind=="leaves" else -21),768)
				var y := fposmod(i*137.0+t*speed*(-1 if kind=="motes" else 1),432)
				var p := Vector2(x,y).round()
				var w := 2+i%4
				out.box(Rect2(p,Vector2(w,w)),Color(col,0.42+0.12*(i%5)))
				if kind=="leaves": out.box(Rect2(p+Vector2(w,-2),Vector2(w,3)),Color("a7ca57"))
		"chips":
			for i in 8: out.box(Rect2(at+Vector2(i*4-14,-i%3*5),Vector2(8,5)),col)
		"emote":
			at.y += roundf(3*sin(t*9))
			for r in [Rect2(at,Vector2(5,15)),Rect2(at+Vector2(0,19),Vector2(5,5))]:
				out.box(r.grow(2),Color("182032"))
				out.box(r,col)
		"ember":
			var p := at.lerp(_screen(Vector2(314,154)),smoothstep(2.8,4.4,t))
			p.y += 6*sin(t*4)-48*sin(PI*smoothstep(2.8,4.4,t))
			_light(out,p,99+sin(6*t)*12,col)
			for i in 13:
				var w := 2*(7-absi(i-6))
				out.box(Rect2(p.x-w,p.y+(i-6)*3,2*w,3),Color("fff6b3") if i<7 else col)
