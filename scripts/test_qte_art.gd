extends Node
const Art=preload("res://scripts/qte_art.gd")
const Timing=preload("res://scripts/attack_timing.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:failures.append(note);push_error(note)
func _ready()->void:call_deferred("run")
func run()->void:
	var manifest:Array=JSON.parse_string(FileAccess.get_file_as_string(Art.ROOT+"asset-manifest.json"))
	check(manifest.size()==39,"All approved exports packaged")
	for row in manifest:
		var tex:Texture2D=load(Art.ROOT+str(row.file))
		check(tex!=null and tex.get_size()==Vector2(row.width,row.height),"Export loads "+str(row.file))
	var prompt=load("res://scripts/attack_timing_prompt.gd").new();add_child(prompt);prompt.set_process(false)
	prompt.timing=Timing.new()
	for spec in [["DualSense",["ps_cross","ps_circle","ps_square","ps_triangle"]],["Xbox",["xbox_a","xbox_b","xbox_x","xbox_y"]],["Nintendo",["nintendo_south_b","nintendo_east_a","nintendo_west_y","nintendo_north_x"]]]:
		InputPrompts.last_pad=true;InputPrompts.pad_name=spec[0];InputPrompts.pad_guid=""
		for i in range(4):
			prompt.timing.button=i
			var layers:Array=prompt.art_layers()
			check(layers[-1].key==spec[1][i] and layers[-1].tex!=null,"Actual draw layers select physical pad art")
	InputPrompts.last_pad=false
	var original:=InputMap.action_get_events("confirm")
	for letter in ["Z","X","C","V"]:
		InputMap.action_erase_events("confirm")
		var key:=InputEventKey.new();key.keycode=OS.find_keycode_from_string(letter);InputMap.action_add_event("confirm",key)
		prompt.timing.button=0
		var layers:Array=prompt.art_layers()
		check(layers[-1].key=="keyboard_"+letter.to_lower() and layers[-1].tex!=null,"Keyboard follows actual binding "+letter)
	InputMap.action_erase_events("confirm")
	for event in original:InputMap.action_add_event("confirm",event)
	check(Art.glyph_key(3,false,"","","B")=="","Unprovided keyboard B retains truthful drawn fallback")
	prompt.timing.elapsed=Timing.IMPACT
	var layers:Array=prompt.art_layers()
	for i in range(2):
		var layer:Dictionary=layers[i]
		check(layer.tex!=null,"Ring texture used")
		var visible_radius:float=layer.rect.size.x*float(Art.metrics[layer.key].stroke_radius)/192.0
		check(absf(visible_radius-14.0)<0.01,"Visible strokes align at impact, not padded PNG edges")
	for grade in ["Miss","Good","Perfect"]:
		prompt.show_grade(grade);layers=prompt.art_layers()
		check(layers[-2].key=="flash_"+grade.to_lower() and layers[-2].tex!=null,"Grade flash used beneath glyph")
	prompt.show_critical();layers=prompt.art_layers()
	check(layers[0].key=="flash_crit" and layers[0].tex!=null,"Real crit flash uses approved art")
	var path:=Art.ROOT+"ring_target_192.png";var tex:Texture2D=Art.textures[path]
	Art.textures[path]=null;prompt.critical_left=0
	check(prompt.art_layers()[0].tex==null,"Missing texture reaches drawn fallback")
	Art.textures[path]=tex
	prompt.free()
	print("QTE_ART_OK checks=%d"%checks if failures.is_empty() else str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
