extends TextureRect
## Shared pixel panels, badges and portraits for class selection and party status.
const GOLD := Color("ffda82")
const IVORY := Color("fff5dc")
const MUTED := Color("acc7dc")
const INK := Color("091322")
const MINT := Color("75edbc")
const SKY := Color("89cdff")
const FRAME := preload("res://assets/ui/panel.png")
const FONT := preload("res://assets/ui/font.png")
# Crystal, shield, dagger, sun, droplet, drumstick and horned mask. 1 = base, 2 = highlight.
const MARKS := {
	"mage": ["....2....","...221...","..21111..","..21111..","...212...","....1....","...111...","....1....","....2...."],
	"warrior": ["....2....",".2222211.",".2211111.",".2211111.",".2211111.","..21111..","..21111..","...211...","....1...."],
	"rogue": [".........","......22.",".....221.","....221..","..1221...","...21....","..1.11...",".1.......","........."],
	"priest": ["....2....","..2.1.2..","....1....","...222...",".1122211.","...222...","....1....","..1.1.1..","....1...."],
	"waterys": ["....2....","....21...","...221...","..22211..","..21111..",".2211111.",".2211111.","..21111..","...111..."],
	"warlock": ["2.......2","21.....12",".2111112.",".1111111.",".122.221.","..11111..","..1.1.1..","...111...","....1...."],
	"gamer": [".........","....222..","...22111.","...21111.","...11111.","..21111..",".22......","..2......","........."]
}
const TINTS := {"mage":"c39aff", "warrior":"ff815f", "rogue":"9ee593", "priest":"ffca57", "waterys":"4adcf9", "gamer":"ff9959", "warlock":"d18aff"}

var frame: Image
var _ink := {}
var _portraits := {}
var _font := UiTheme.get_pixel_font()
var _atlas := FONT.get_image()
var _body_mask: Image
var _panel := FRAME.get_image()

func _ready() -> void:
	# blit_rect_mask uses alpha alone. The atlas also has an opaque navy
	# shadow, which closes small letters if painted as foreground ink.
	_body_mask = _atlas.duplicate()
	for y in _body_mask.get_height():
		for x in _body_mask.get_width():
			if _body_mask.get_pixel(x, y).get_luminance() < 0.5:
				_body_mask.set_pixel(x, y, Color.TRANSPARENT)
	expand_mode = EXPAND_IGNORE_SIZE
	size = Vector2(384,216)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func _width(text: String) -> int:
	return roundi(_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x)


func _text(x: int, y: int, text: String, color: Color, right := false, mask: Image = _body_mask) -> void:
	if right: x -= _width(text)
	if not _ink.has(color):
		var solid := Image.create(_atlas.get_width(),_atlas.get_height(),false,Image.FORMAT_RGBA8)
		solid.fill(color)
		_ink[color] = solid
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code > 126: code = 63
		var rect := Rect2i(_font.get_glyph_uv_rect(0,Vector2i(8,0),code))
		var offset := int(_font.get_glyph_offset(0,Vector2i(8,0),code).x)
		frame.blit_rect_mask(_ink[color],mask,rect,Vector2i(x+offset,y))
		x += int(_font.get_glyph_advance(0,8,code).x)


func _box(x: int, y: int, w: int, h: int, active := false) -> void:
	# Use the kit's clipped metal corners, joining them with a slate bevel.
	var rim := GOLD if active else Color("7995ac")
	var top := Color("304967") if active else Color("24374d")
	var bottom := Color("172c46") if active else Color("101e32")
	frame.fill_rect(Rect2i(x,y,w,h),INK)
	frame.fill_rect(Rect2i(x+1,y+1,w-2,h-2),rim.darkened(.35))
	frame.fill_rect(Rect2i(x+1,y+1,w-2,1),rim)
	for j in range(2,h-2):
		frame.fill_rect(Rect2i(x+2,y+j,w-4,1),top.lerp(bottom,float(j)/h))
	for dx in [0,1]:
		for dy in [0,1]:
			frame.blend_rect(_panel,Rect2i(20*dx,20*dy,4,4),Vector2i(x+dx*(w-4),y+dy*(h-4)))


func _arrow(x: int, y: int, direction: Vector2i) -> void:
	for i in 6:
		var p := Vector2i(x,y)+direction*i
		var w := 5-i
		var rect := Rect2i(p-Vector2i(w,0),Vector2i(2*w+1,1)) if direction.x == 0 else Rect2i(p-Vector2i(0,w),Vector2i(1,2*w+1))
		frame.fill_rect(rect,GOLD if i < 4 else IVORY)


func _badge(role: String, x: int, y: int) -> void:
	var tint := Color(TINTS.get(role,"adbfcf"))
	for j in range(-14,15):
		var r := 14-absi(j)
		frame.fill_rect(Rect2i(x-r,y+j,2*r+1,1),tint.darkened(.25))
		if r > 0: frame.fill_rect(Rect2i(x-r+1,y+j,2*r-1,1),INK)
	var pattern: Array = MARKS.get(role,[])
	for j in pattern.size():
		for i in pattern[j].length():
			var c: String = pattern[j][i]
			if c != ".":
				frame.fill_rect(Rect2i(x-9+i*2,y-9+j*2,2,2),tint if c=="1" else tint.lightened(.67))


func _portrait(role: String, side: int) -> Image:
	var key := role+str(side)
	if not _portraits.has(key):
		var path := "res://assets/art_v2/portraits/%s.png" % role
		var face: Image
		if ResourceLoader.exists(path):
			face = load(path).get_image()
			face.resize(side,side,Image.INTERPOLATE_LANCZOS)
		else:
			face = AssetStore.get_character_sprite(role).get_image()
			face = face.get_region(Rect2i(0,0,face.get_width(),face.get_width()))
			face.resize(side,side,Image.INTERPOLATE_NEAREST)
		face.clear_mipmaps()
		face.convert(Image.FORMAT_RGBA8)
		# Newer portraits may have opaque square corners.
		var radius := side * 0.5
		for y in side:
			var inset := roundi(radius - sqrt(radius*radius - (y+0.5-radius)**2))
			if inset > 0:
				face.fill_rect(Rect2i(0,y,inset,1),Color.TRANSPARENT)
				face.fill_rect(Rect2i(side-inset,y,inset,1),Color.TRANSPARENT)
		_portraits[key] = face
	return _portraits[key]


func _present() -> void:
	if texture == null:
		texture = ImageTexture.create_from_image(frame)
	else:
		texture.update(frame)


func _hint(x: int, key: String, action: String, tint: Color, pad: bool) -> void:
	var w := maxi(14,_width(key)+6)
	if pad:
		for j in range(-9,9):
			var half := roundi(sqrt(81-(j+0.5)**2))
			frame.fill_rect(Rect2i(x-12-half,204+j,half*2,1),tint)
			if absi(j*2+1) < 17: frame.fill_rect(Rect2i(x-11-half,204+j,half*2-2,1),INK)
	else:
		frame.fill_rect(Rect2i(x-w-5,197,w,14),tint)
		frame.fill_rect(Rect2i(x-w-4,198,w-2,12),INK)
	_text(x-5-(w+_width(key))/2,198,key,tint)
	_text(x,198,action,IVORY)
