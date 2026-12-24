extends Node2D
## Retain the CanvasItem commands for visited patches of this floor. Godot culls
## each patch by its own bounds. Water stays at z=-1 and actors in WorldView.
const SIDE := 8
var patches := {}
var geometry_key: int
var last_view := Rect2i()

func _ready() -> void:
	show_behind_parent = true

func sync(w) -> void:
	visible = w._use_v2_world()
	if not visible: return
	position = -2*w.cam_offset
	w._ensure_geometry_cache(w._fog != null)
	if geometry_key != w._geometry_key:
		geometry_key = w._geometry_key
		for patch in patches.values(): patch.queue_redraw()
	var view := Rect2(w.cam_offset,Vector2(w.VIEW_W,w.VIEW_H)).grow(8)
	var first := Vector2i((view.position/(SIDE*8)).floor())
	var end := Vector2i((view.end/(SIDE*8)).ceil())
	var window := Rect2i(first,end-first)
	if window == last_view: return
	last_view = window
	var bounds := Rect2i(0,0,w.map_w,w.map_h)
	if GameState.map_id=="ruins_c":
		bounds = bounds.grow_individual(1,0,1,0)
	for y in range(first.y,end.y):
		for x in range(first.x,end.x):
			var cell := Vector2i(x,y)
			if patches.has(cell): continue
			var area := Rect2i(cell*SIDE,Vector2i(SIDE,SIDE)).intersection(bounds)
			if not area.has_area(): continue
			var patch := Node2D.new()
			patch.draw.connect(_paint.bind(w,patch,area))
			patches[cell] = patch
			add_child(patch)
			# Preserve row order where a wall casts a shadow onto the next patch.
			var order := 0
			for other: Vector2i in patches:
				if other.y<y or (other.y==y and other.x<x): order+=1
			move_child(patch,order)

func _paint(w,canvas: Node2D,area: Rect2i) -> void:
	if w.map_data.has("mine_floor"):
		preload("res://scripts/mine_expansion.gd").terrain(w,canvas,area)
	elif w.map_data.has("shrine_floor"):
		preload("res://scripts/shrine_expansion_draw.gd").terrain(w,canvas,area)
	elif w.map_data.has("cave_floor"):
		w._cave_terrain(canvas,area)
	else:
		w._ruins_terrain(canvas,area)
