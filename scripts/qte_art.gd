extends RefCounted
const ROOT := "res://assets/art_v2/qte/"
static var textures: Dictionary = {}
static var metrics: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT+"ring-metrics.json")) if FileAccess.file_exists(ROOT+"ring-metrics.json") else {}
static func texture(key: String, size: int = 0) -> Texture2D:
	if key.is_empty(): return null
	if size==0: size=192 if key.begins_with("ring_") or key.begins_with("flash_") else 64
	var path := ROOT+key+"_%d.png"%size
	if not textures.has(path): textures[path]=load(path) if ResourceLoader.exists(path) else null
	return textures[path]

static func glyph_key(button: int, pad: bool, name: String, guid: String, label: String) -> String:
	if not pad:
		return "keyboard_"+label.to_lower() if label in ["Z","X","C","V"] else ""
	var south := preload("res://scripts/input_prompts.gd").pad_glyph(name,guid)
	var keys: Array=["xbox_a","xbox_b","xbox_x","xbox_y"]
	if south=="X": keys=["ps_cross","ps_circle","ps_square","ps_triangle"]
	elif south=="B": keys=["nintendo_south_b","nintendo_east_a","nintendo_west_y","nintendo_north_x"]
	return keys[clampi(button,0,3)]

static func ring_rect(key: String, center: Vector2, visible_radius: float) -> Rect2:
	var measured := float(metrics.get(key,{}).get("stroke_radius",72))
	var diameter := visible_radius*192.0/maxf(1.0,measured)
	return Rect2(center-Vector2.ONE*diameter/2,Vector2.ONE*diameter)
