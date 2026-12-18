extends Node

const Status = preload("res://scripts/party_status.gd")
const MORROW := GameState.WARLOCK_MEMBER
var failures := 0
var checks := 0
var picker: ClassSelect


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)


# Compare the actual picker frame to the light strokes in the original atlas.
func check_letter(letter: String, x: int, y: int, ink: Color) -> void:
	var font := UiTheme.get_pixel_font()
	var code := letter.unicode_at(0)
	var uv := Rect2i(font.get_glyph_uv_rect(0, Vector2i(8, 0), code))
	var offset := int(font.get_glyph_offset(0, Vector2i(8, 0), code).x)
	var source := ClassSelect.FONT.get_image()
	for row in uv.size.y:
		for col in uv.size.x:
			var pixel := source.get_pixelv(uv.position + Vector2i(col, row))
			var drawn := picker.frame.get_pixel(2 * (x + offset + col), 2 * (y + row))
			check((drawn == ink) == (pixel.a > 0.5 and pixel.r > 0.5),
				"Picker %s at y=%d, pixel %d,%d" % [letter, y, col, row])


func tap(action: String) -> void:
	Input.action_press(action)
	picker.handle_input()
	Input.action_release(action)
	await get_tree().process_frame


func _ready() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://warlock-class.json"
	var main: MainController = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main._on_new_game_requested(2)
	picker = main.class_select
	await tap("move_left")
	check(picker._sel == 0, "Left edge")
	check_letter("e", 62 + picker._width("Sparks, t"), 126, picker.IVORY)
	check_letter("H", 62, 146, picker.GOLD)
	var kit := "Spark, Frost Nip, Warm Tea, Big Fizz, Insight"
	check_letter("e", 192 - picker._width(kit)/2 + picker._width("Spark, Frost Nip, Warm T"), 168, picker.SKY)
	var prompt := "Left/Right: choose    Confirm: pick    Cancel: title"
	check_letter("e", 192 - picker._width(prompt)/2 + picker._width("L"), 195, picker.MUTED)
	for i in 5:
		await tap("move_right")
		check(picker._sel == mini(4,i+1), "Right navigation")
	await tap("move_left")
	check(picker._sel == 3, "Back to Priest")
	await tap("move_right")
	check(picker.visible and picker.size == Vector2(384,216), "Picker in viewport")
	var path := OS.get_environment("CLASS_SHOT")
	if not path.is_empty():
		check(picker.frame.save_png(path) == OK, "Picker export")
	await tap("confirm")
	check(GameState.hero_class == 4 and GameState.hero_name() == "WARLOCK", "Warlock default")
	check(GameState.active_party_ids() == [0] and not GameState.warlock_joined(), "Alone on shore")
	main.world_view.secret.tick(main.world_view,5.0)
	while main.dialogue_box.active: main.dialogue_box.advance()
	check(main.hero_name_entry.visible, "Normal opening and naming")
	main.hero_name_entry.entry.text = "Ash"
	main.hero_name_entry.submit()
	while main.dialogue_box.active: main.dialogue_box.advance()
	check(main.mode == MainController.Mode.WORLD and GameState.slot_summary(2).name == "Ash", "Slot and name")
	check(GameState.hp == 21 and GameState.en == 11, "Starting resources")
	check(Status.member(0).role == "warlock" and Status.MARKS.has("warlock"), "Status mask")
	check(GameState.member_learned_skills(0) == [1100,1101,1108,1102], "Starting kit")
	GameState.give_gear(6)
	check(GameState.equip_gear(0,"weapon",6), "Hero weapon")
	GameState.recruit_warlock()
	check(not GameState.equip_gear(MORROW,"weapon",6), "Morrow cannot borrow hero gear")
	check(GameState.active_party_ids() == [0,1,MORROW], "Both Warlocks")
	GameState.member_set_hp(MORROW,9)
	GameState.ultimate_charge[MORROW] = 45
	GameState.ultimate_charge[0] = 12
	var unlocks := {2:1105,3:1106,6:1103,8:1104,9:1107,12:1109,15:1111,18:1110}
	for level in range(2,19):
		GameState.award_xp(0,GameState.need_xp())
		for gate in unlocks:
			check((unlocks[gate] in GameState.member_learned_skills(0)) == (level >= gate), "Unlock %d at %d" % [gate,level])
	check(GameState.save_game(), "Save pair")
	GameState.new_game(1,false)
	check(GameState.load_slot(2) and GameState.hero_class == 4, "Load Warlock")
	check(GameState.member_name(0) == "Ash" and GameState.member_name(MORROW) == "Morrow", "Separate names")
	check(GameState.lv == 18 and GameState.member_lv(MORROW) == 1 and GameState.member_hp(MORROW) == 9, "Independent growth")
	check(GameState.get_equipped(0,"weapon") == 6 and GameState.ultimate_charge[0] == 12 and GameState.ultimate_charge[MORROW] == 45, "Gear and meters")
	print("WARLOCK_CLASS checks=",checks," failures=",failures)
	get_tree().quit(int(failures > 0))
