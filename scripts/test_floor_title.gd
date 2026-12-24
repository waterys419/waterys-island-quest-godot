extends Node

var checks := 0
var failures := 0

class PanelProbe:
	var lines := []
	var opacity := []
	func draw_rect(_rect, color):
		opacity.append(color.a)
	func draw_string(_font, _pos, text, _alignment, _width, _size, color):
		lines.append(text)
		opacity.append(color.a)

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	GameState.save_path = "user://test_floor_title.json"
	var main: MainController = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	GameState.new_game(0, false)
	var w := main.world_view
	var title := w.floor_title
	main.enter_world("mine_b3", Vector2(-1,-1))
	check(title.heading == "Frostcopper Mine  F3" and title.label == "Copper rail galleries", "mine example")
	w._process(10.0)
	check(title.alpha() == 1.0, "full ten seconds")
	w.in_battle = true
	w._process(20.0)
	check(title.elapsed == 10.0, "battle time excluded")
	main._on_battle_ended("run", 0)
	w._process(0.375)
	var fading := PanelProbe.new()
	title.draw_banner(fading, false)
	check(is_equal_approx(title.alpha(), 0.5) and fading.opacity.size() == 2 and is_equal_approx(fading.opacity[0], 0.44) and fading.opacity[1] == 0.5, "banner and ink fade together")
	w._process(0.375)
	check(title.alpha() == 0, "gone at 10.75 seconds")
	main._on_battle_ended("run", 0)
	check(title.alpha() == 0, "no restart after battle")
	main.enter_world("mine_b3", Vector2(-1,-1))
	check(title.alpha() == 0, "same-map retry")
	var room = main.debug_room
	room.enter()
	room.fx.midpoint.emit()
	check(w._fog == null and GameState.map_id == "debug_room", "debug room has no map panel")
	room.fx.finished.emit()
	room._depart()
	check(title.alpha() == 0 and title.label == "Copper rail galleries", "debug return restores visit")
	main.enter_world("mine_depths", Vector2(-1,-1))
	check(title.alpha() == 1 and title.label == "Foreman's ironworks", "new floor starts fresh")
	for id in ["town_a","ow_present","ow_past","ow_future","ruins_c"]:
		main.enter_world(id, Vector2(-1,-1))
		check(w._fog == null, id + " has no dungeon panel")
	for offset in [Vector2.ZERO, Vector2(-596,0), Vector2(-595,-218), Vector2(-215,0), Vector2(0,-236)]:
		var box := Rect2(Vector2(605,292) + offset, Vector2(154,129))
		check(Rect2(0,35,768,397).encloses(title.strip_rect(box)) and not title.strip_rect(box).intersects(box), "moving panel " + str(offset))
	var floors := 0
	for id: String in DataStore.maps:
		var data: Dictionary = DataStore.maps[id]
		if not (data.has("mine_floor") or data.has("cave_floor") or data.has("shrine_floor") or data.has("reliquary_floor") or data.has("mossback_floor") or data.has("spire_floor")):
			continue
		floors += 1
		main.enter_world(id, Vector2(-1,-1))
		var spire := data.has("spire_floor")
		var entry := PanelProbe.new()
		title.draw_banner(entry, spire)
		check(entry.lines == [data.subtitle] and title.alpha() == 1, id + " entry")
		var panel := w.minimap_panel()
		var strip := title.strip_rect(panel)
		check(Rect2(0,0,768,432).encloses(strip) and not panel.intersects(strip), id + " label placement")
		check(title.width(title.heading) <= title.LABEL_WIDTH and title.width(title.label, title.label_size) <= title.LABEL_WIDTH, id + " fits")
		var expected: String = data.subtitle.get_slice(" · ", 1 if spire else 0)
		if data.has("mine_floor"): expected = data.subtitle.get_slice(" - ", 1)
		check(title.label.length() >= 5 and expected.replace("Rest Sanctuary & ", "Rest · ").replace("Three Gears", "3 Gears").contains(title.label.trim_suffix("…")), id + " place name")
		title.elapsed = 11
		var after := PanelProbe.new()
		title.draw_banner(after, spire)
		title.draw_label(after, panel)
		check(after.lines == [title.heading, title.label] and after.opacity.back() == 1, id + " only minimap label remains")
	check(floors == 63, "all minimap floors including lobby, annexes and arenas")
	print("FLOOR_TITLE floors=",floors," checks=",checks," failures=",failures)
	get_tree().quit(int(failures > 0))
