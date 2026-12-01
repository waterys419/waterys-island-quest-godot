extends Control
## Source main.c drawCard: only the existing To-be-continued ending, no final act.
func _ready() -> void:
	visible=false
	var backdrop := ColorRect.new()
	backdrop.color=Color("111329")
	backdrop.size=Vector2(384,216)
	add_child(backdrop)
	var panel := Panel.new()
	panel.position=Vector2(32,8)
	panel.size=Vector2(320,200)
	panel.add_theme_stylebox_override("panel",UiTheme.make_panel_style())
	add_child(panel)
	var title := Label.new()
	title.position=Vector2(48,16)
	title.text="TO BE CONTINUED..."
	title.add_theme_font_override("font",UiTheme.get_pixel_font())
	title.add_theme_font_size_override("font_size",16)
	title.add_theme_color_override("font_color",UiTheme.COL_GOLD)
	add_child(title)
	var body := Label.new()
	body.position=Vector2(48,42)
	body.text="Founder Frost got away\nthrough a door of cold\nlight, into the PRESENT.\nSnowstorm Entertainment\nwants all three eras.\nThe final act: Past,\nPresent and Future.\nThank you for playing!\nStart = keep playing"
	body.add_theme_font_override("font",UiTheme.get_pixel_font())
	body.add_theme_font_size_override("font_size",8)
	body.add_theme_constant_override("line_spacing",0)
	add_child(body)

var _dog: TextureRect
var _anim_t := 0.0
func _process(delta: float) -> void:
	if not visible: return
	if _dog==null:
		_dog=TextureRect.new()
		_dog.position=Vector2(176,168)
		_dog.size=Vector2(32,32)
		_dog.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		_dog.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_dog.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_dog)
	_anim_t+=delta
	_dog.texture=AssetStore.get_v2_dog_frame(3,int(_anim_t*8)%2,true) if SettingsManager.art_style=="v2" else AssetStore.get_classic_dog_sprite(int(_anim_t*8)%2)
