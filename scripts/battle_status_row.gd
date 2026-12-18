extends Control
## One compact party card. The sliver and charge label are separate sibling controls.
const SERIF = preload("res://assets/ui/type/DejaVuSerif-Bold.ttf")
var hp_ratio := 0.0
var en_ratio := 0.0
const SLOT:=Rect2(0,0,12,12)
const NAME:=Rect2(20,0,88,12)
const HP:=Rect2(110,0,72,12)
const EN:=Rect2(184,0,74,12)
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
func configure(mid:int,is_actor:bool)->void:
	full_name=GameState.member_name(mid);acting=is_actor;alive=GameState.member_alive(mid)
	low_hp=GameState.member_hp(mid)*4<=GameState.member_max_hp(mid)
	shown_name=full_name
	while maxf(SERIF.get_string_size(shown_name,HORIZONTAL_ALIGNMENT_LEFT,-1,9).x,UiTheme.get_pixel_font().get_string_size(shown_name,HORIZONTAL_ALIGNMENT_LEFT,-1,8).x)>NAME.size.x and shown_name.length()>1:
		shown_name=shown_name.left(shown_name.length()-2)+"~"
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

func text_bounds(native := _native()) -> Array[Rect2]:
	var result: Array[Rect2] = []
	var font := UiTheme.get_pixel_font() if native else SERIF
	for entry in [[shown_name,NAME],[_numbers(hp_text,native),HP],[_numbers(en_text,native),EN]]:
		var extent: Vector2 = font.get_string_size(entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 8 if native else 9)
		result.append(Rect2(entry[1].position, extent))
	return result

func _draw() -> void:
	var gold := Color("ffda85")
	if acting:
		draw_colored_polygon(PackedVector2Array([Vector2(14,3),Vector2(18,6),Vector2(14,9)]),gold)
	var body := UiTheme.get_pixel_font() if _native() else SERIF
	var points := 8 if _native() else 9
	draw_string(body,Vector2(NAME.position.x,body.get_ascent(points)),shown_name,HORIZONTAL_ALIGNMENT_LEFT,-1,points,gold if acting else (Color("fff3d8") if alive else Color("98b1b7")))
	for stat in [[HP,hp_text,hp_ratio,Color("ff9a83") if low_hp else Color("83efbe")],[EN,en_text,en_ratio,Color("cebdff")]]:
		var x: float = stat[0].position.x
		draw_string(body,Vector2(x,body.get_ascent(points)),_numbers(stat[1],_native()),HORIZONTAL_ALIGNMENT_LEFT,-1,points,stat[3])
		draw_rect(Rect2(x,11,62,1),Color("081627"))
		draw_rect(Rect2(x,11,round(62*stat[2]),1),stat[3])
