extends Control
## One compact party card. The sliver and charge label are separate sibling controls.
const SERIF = preload("res://assets/ui/type/DejaVuSerif-Bold.ttf")
var hp_ratio := 0.0
var en_ratio := 0.0
const SLOT := Rect2(3,4,17,17)
var caption_width := 0
var text:=""
var full_name:=""
var shown_name:=""
var hp_text:=""
var en_text:=""
var acting:=false
var alive:=true
var low_hp:=false
var portrait:TextureRect
var portrait_path:=""
var current_role:=""
func _ready()->void:
	get_viewport().size_changed.connect(queue_redraw)
	clip_contents=true;mouse_filter=Control.MOUSE_FILTER_IGNORE
	portrait=TextureRect.new();portrait.position=SLOT.position;portrait.size=SLOT.size
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var shader:=Shader.new()
	shader.code="shader_type canvas_item; void fragment(){vec4 c=texture(TEXTURE,UV); c.a*=1.0-smoothstep(0.46,0.50,length(UV-vec2(0.5))); COLOR=c;}"
	var material:=ShaderMaterial.new();material.shader=shader;portrait.material=material
	add_child(portrait)
func configure(mid:int,is_actor:bool, caption:=0)->void:
	caption_width=caption
	full_name=GameState.member_name(mid);acting=is_actor;alive=GameState.member_alive(mid)
	low_hp=GameState.member_hp(mid)*4<=GameState.member_max_hp(mid)
	shown_name=full_name
	hp_ratio = float(GameState.member_hp(mid)) / maxi(1,GameState.member_max_hp(mid))
	en_ratio = float(GameState.member_en(mid)) / maxi(1,GameState.member_max_en(mid))
	hp_text="HP %d/%d"%[GameState.member_hp(mid),GameState.member_max_hp(mid)] if alive else "HP DOWN"
	en_text="EN %d/%d"%[GameState.member_en(mid),GameState.member_max_en(mid)]
	text=(">" if acting else "")+shown_name # Compatibility/readback, never a fake Label.
	var role:=GameState.member_role(mid)
	if role!=current_role:
		current_role=role
		portrait_path="res://assets/art_v2/portraits/"+role+".png"
		if not ResourceLoader.exists(portrait_path):portrait_path="res://assets/art_v2/portraits/placeholder.svg"
		portrait.texture=load(portrait_path)
	tooltip_text=full_name+(" — Portrait pending (P placeholder)" if portrait_path.ends_with("placeholder.svg") else "")
	queue_redraw()
func _native() -> bool:
	return get_window().size.x < 768 or get_window().size.y < 432

func _numbers(value: String, native: bool) -> String:
	return value.replace(" ", "") if native and "/" in value else value

func _fields(native: bool) -> Array:
	var half := floorf((size.x-31)/2)
	return [
		[shown_name,24,0,size.x-24-caption_width,8,Color("ffda85") if acting else (Color("fff3d8") if alive else Color("98b1b7"))],
		[_numbers(hp_text,native),24,12,half,8 if native else 7,Color("ff9a83") if low_hp else Color("83efbe"),hp_ratio],
		[_numbers(en_text,native),27+half,12,half,8 if native else 7,Color("cebdff"),en_ratio]
	]

func text_bounds(native := _native()) -> Array[Rect2]:
	var result: Array[Rect2] = []
	var font := UiTheme.get_pixel_font() if native else SERIF
	for field in _fields(native):
		var extent := font.get_string_size(field[0],HORIZONTAL_ALIGNMENT_LEFT,-1,field[4])
		extent.x=minf(extent.x,field[3])
		result.append(Rect2(Vector2(field[1],field[2]),extent))
	return result

func _draw() -> void:
	var gold := Color("ffda85")
	draw_rect(Rect2(Vector2.ZERO,size),Color("245056") if acting else Color("102f3b"))
	if acting:
		draw_rect(Rect2(Vector2.ZERO,size).grow(-0.5),gold,false,1)
		draw_colored_polygon(PackedVector2Array([Vector2(20,3),Vector2(23,6),Vector2(20,9)]),gold)
	var font := UiTheme.get_pixel_font() if _native() else SERIF
	for field in _fields(_native()):
		var width := font.get_string_size(field[0],HORIZONTAL_ALIGNMENT_LEFT,-1,field[4]).x
		draw_set_transform(Vector2(field[1],field[2]),0,Vector2(minf(1,field[3]/maxf(width,1)),1))
		draw_string(font,Vector2(0,font.get_ascent(field[4])),field[0],HORIZONTAL_ALIGNMENT_LEFT,-1,field[4],field[5])
		draw_set_transform(Vector2.ZERO)
		if field.size()>6:
			draw_rect(Rect2(field[1],24,field[3],1),Color("081627"))
			draw_rect(Rect2(field[1],24,round(field[3]*field[6]),1),field[5])
