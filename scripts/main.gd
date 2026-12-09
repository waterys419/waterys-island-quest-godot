class_name MainController
extends Node
## Top-level game controller: routes Title -> Class Select -> World <-> Battle / Menu / Dialogue,
## plus global F11 fullscreen toggle.

enum Mode { TITLE, CLASS_SELECT, WORLD, BATTLE, NAME_ENTRY }

var mode: Mode = Mode.TITLE
var _reopen_menu_after_dialogue: bool = false
var _settings_return: String = "title" # "title" or "start_menu"
var _active_boss_def: Dictionary = {}

var world_view: WorldView
var battle_stage: BattleStage
var lighting_layer: HD2DLightingLayer
var ui_layer: CanvasLayer
var title_screen: TitleScreen
var class_select: ClassSelect
var hero_name_entry: HeroNameEntry
var _pending_class := 0
var _renaming_hero := false
var _name_input_cooldown := false
var battle_view: BattleView
var start_menu: StartMenu
var settings_menu: SettingsMenu
var shop_menu: ShopMenu
var travel_menu: TravelMenu
var choice_menu: ChoiceMenu
var finale_card: Control
var _wisdom_index := 0
var dialogue_box: DialogueBox
var coat_picker: Control
var _coat_active: bool = false
var _coat_sel: int = 0
var _coat_labels: Array[Label] = []
var _coat_preview: TextureRect


var god_tag: Label
func _on_god_mode_changed(enabled: bool) -> void:
	god_tag.text = GameState.debug_label()
	god_tag.visible = enabled
	if not enabled:
		var cleared := GameState.foes_dead.duplicate()
		world_view.load_map(GameState.map_id,Vector2(GameState.px,GameState.py))
		GameState.foes_dead = cleared

func _ready() -> void:
	# Optional, source-only integration: absent addon is a supported configuration.
	if ResourceLoader.exists("res://scripts/discord_presence.gd"):
		add_child(load("res://scripts/discord_presence.gd").new())
	world_view = WorldView.new()
	world_view.name = "WorldView"
	world_view.visible = false
	add_child(world_view)

	battle_stage = BattleStage.new()
	battle_stage.name = "BattleStage"
	battle_stage.visible = false
	add_child(battle_stage)

	lighting_layer = HD2DLightingLayer.new()
	lighting_layer.name = "HD2DLightingLayer"
	add_child(lighting_layer)

	ui_layer = CanvasLayer.new()
	ui_layer.name = "UILayer"
	ui_layer.layer = 2
	ui_layer.scale = Vector2(2.0, 2.0)
	add_child(ui_layer)

	title_screen = TitleScreen.new()
	title_screen.name = "TitleScreen"
	ui_layer.add_child(title_screen)

	class_select = ClassSelect.new()
	class_select.name = "ClassSelect"
	ui_layer.add_child(class_select)
	hero_name_entry = HeroNameEntry.new()
	ui_layer.add_child(hero_name_entry)
	hero_name_entry.submitted.connect(_on_hero_name_submitted)
	hero_name_entry.cancelled.connect(_on_hero_name_cancelled)

	battle_view = BattleView.new()
	battle_view.name = "BattleView"
	ui_layer.add_child(battle_view)
	battle_stage.battle_view = battle_view

	start_menu = StartMenu.new()
	start_menu.name = "StartMenu"
	ui_layer.add_child(start_menu)

	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
	ui_layer.add_child(settings_menu)

	shop_menu = ShopMenu.new()
	shop_menu.name = "ShopMenu"
	ui_layer.add_child(shop_menu)

	choice_menu = ChoiceMenu.new()
	choice_menu.name = "ChoiceMenu"
	ui_layer.add_child(choice_menu)
	choice_menu.chosen.connect(_on_choice_chosen)

	travel_menu = TravelMenu.new()
	travel_menu.name = "TravelMenu"
	ui_layer.add_child(travel_menu)

	dialogue_box = DialogueBox.new()
	dialogue_box.name = "DialogueBox"
	ui_layer.add_child(dialogue_box)
	_build_coat_picker()

	title_screen.new_game_requested.connect(_on_new_game_requested)
	title_screen.continue_requested.connect(_on_continue_requested)
	title_screen.settings_requested.connect(_on_title_settings_requested)
	class_select.class_chosen.connect(_on_class_chosen)
	class_select.cancelled.connect(_show_title)

	world_view.trigger_scenes.connect(_on_world_scenes)
	world_view.trigger_dynamic.connect(_on_world_dynamic)
	world_view.start_battle.connect(_on_start_battle)
	world_view.open_start_menu.connect(_on_open_start_menu)
	world_view.open_travel_menu.connect(_on_open_travel_menu)

	battle_view.battle_ended.connect(_on_battle_ended)
	settings_menu.god_mode_changed.connect(_on_god_mode_changed)
	var debug_layer := CanvasLayer.new()
	debug_layer.layer = 100
	add_child(debug_layer)
	god_tag = Label.new()
	god_tag.text = "GOD MODE · saves paused · OFF restores progress"
	god_tag.position = Vector2(14,8)
	god_tag.add_theme_color_override("font_color",Color("#ffe06a"))
	god_tag.add_theme_color_override("font_outline_color",Color.BLACK)
	god_tag.add_theme_constant_override("outline_size",6)
	god_tag.add_theme_font_size_override("font_size",16)
	god_tag.visible = GameState.god_mode
	debug_layer.add_child(god_tag)
	dialogue_box.finished.connect(_on_dialogue_finished)

	start_menu.closed.connect(_on_menu_closed)
	start_menu.request_dialogue.connect(_on_menu_dialogue)
	start_menu.request_scene.connect(_on_menu_scene)
	start_menu.request_settings.connect(_on_menu_settings_requested)
	start_menu.request_rename.connect(_on_rename_hero)
	settings_menu.closed.connect(_on_settings_closed)
	shop_menu.closed.connect(_on_shop_closed)
	shop_menu.buy_requested.connect(func(): choice_menu.open_choice("Buy this?", ["Yes", "No"], "shop_buy"))
	travel_menu.destination_chosen.connect(_on_travel_destination_chosen)
	travel_menu.cancelled.connect(_on_travel_cancelled)

	finale_card = preload("res://scripts/finale_card.gd").new()
	ui_layer.add_child(finale_card)
	_show_title()


func _show_title() -> void:
	hero_name_entry.visible = false
	finale_card.visible=false
	mode = Mode.TITLE
	world_view.visible = false
	world_view.paused = true
	class_select.visible = false
	battle_view.visible = false
	start_menu.visible = false
	shop_menu.visible = false
	shop_menu.active = false
	travel_menu.visible = false
	travel_menu.active = false
	choice_menu.active = false
	choice_menu.visible = false
	dialogue_box.visible = false
	coat_picker.visible = false
	_coat_active = false
	title_screen.visible = true
	title_screen.refresh()
	AudioManager.play_music("title")


func _on_new_game_requested() -> void:
	mode = Mode.CLASS_SELECT
	title_screen.visible = false
	class_select.visible = true
	class_select.refresh()


func _on_continue_requested() -> void:
	if GameState.load_game():
		enter_world(GameState.map_id, Vector2(GameState.px, GameState.py))
	else:
		_on_new_game_requested()


func _on_class_chosen(cls_id: int) -> void:
	_pending_class = cls_id
	_renaming_hero = false
	mode = Mode.NAME_ENTRY
	class_select.visible = false
	hero_name_entry.open_name("", str(DataStore.get_class_data(cls_id).get("name", "HERO")))


func _on_rename_hero() -> void:
	_renaming_hero = true
	world_view.paused = true
	hero_name_entry.open_name(GameState.custom_hero_name, str(DataStore.get_class_data(GameState.hero_class).get("name", "HERO")))


func _on_hero_name_submitted(value: String) -> void:
	_name_input_cooldown = true
	if not _renaming_hero:
		GameState.new_game(_pending_class)
	GameState.custom_hero_name = GameState.clean_hero_name(value)
	GameState.save_game()
	hero_name_entry.visible = false
	hero_name_entry.entry.release_focus()
	if _renaming_hero:
		start_menu.open_menu()
	else:
		enter_world(GameState.map_id, Vector2(GameState.px, GameState.py))


func _on_hero_name_cancelled() -> void:
	_name_input_cooldown = true
	hero_name_entry.visible = false
	hero_name_entry.entry.release_focus()
	if _renaming_hero:
		start_menu.open_menu()
	else:
		mode = Mode.CLASS_SELECT
		class_select.visible = true


func enter_world(map_id: String, spawn_px: Vector2) -> void:
	finale_card.visible=false
	mode = Mode.WORLD
	title_screen.visible = false
	class_select.visible = false
	battle_view.visible = false
	start_menu.visible = false
	shop_menu.visible = false
	shop_menu.active = false
	travel_menu.visible = false
	travel_menu.active = false
	choice_menu.active = false
	choice_menu.visible = false
	dialogue_box.visible = false
	coat_picker.visible = false
	_coat_active = false
	world_view.visible = true
	world_view.paused = false
	world_view.in_battle = false
	world_view.load_map(map_id, spawn_px)


func _on_world_scenes(scene_ids: Array, action_tag: String) -> void:
	world_view.paused = true
	dialogue_box.start_scenes(scene_ids, action_tag)


func _on_world_dynamic(speaker: String, lines: Array, action_tag: String) -> void:
	world_view.paused = true
	dialogue_box.start_dynamic(speaker, lines, action_tag)


func _on_open_start_menu() -> void:
	world_view.paused = true
	start_menu.open_menu()


func _on_open_travel_menu() -> void:
	world_view.paused = true
	travel_menu.open_travel()


func _on_travel_destination_chosen(target_map: String, spawn_px: Vector2) -> void:
	world_view.paused = false
	world_view.load_map(target_map, spawn_px)
	GameState.save_game()
	world_view.check_world_events()


func _on_travel_cancelled() -> void:
	world_view.paused = false


func _on_shop_closed(p_shop_id: String) -> void:
	if p_shop_id in ["fenna_gear","fenna_supplies"]:
		world_view.paused=true
		dialogue_box.start_scenes(["fenna_bye"],"")
	elif p_shop_id in ["nell_gear", "nell_supplies"]:
		world_view.paused = true
		dialogue_box.start_scenes(["nell_bye"], "")
	elif p_shop_id == "mabel":
		world_view.paused = true
		dialogue_box.start_scenes(["mabel_bye"], "")
	elif p_shop_id == "brindle":
		world_view.paused = true
		dialogue_box.start_scenes(["smith_bye"], "")
	else:
		world_view.paused = false


func _on_menu_closed() -> void:
	world_view.paused = false


func _on_menu_dialogue(speaker: String, lines: Array, reopen: bool) -> void:
	_reopen_menu_after_dialogue = reopen
	world_view.paused = true
	dialogue_box.start_dynamic(speaker, lines, "menu_return" if reopen else "")


func _on_menu_scene(scene_id: String, reopen: bool) -> void:
	_reopen_menu_after_dialogue = reopen
	world_view.paused = true
	dialogue_box.start_scenes([scene_id], "menu_return" if reopen else "")


func _on_choice_chosen(tag: String, index: int) -> void:
	world_view.paused = true
	if index < 0:
		world_view.paused = shop_menu.active
		return
	match tag:
		"riddle":
			if index==3: world_view.paused=false
			else: dialogue_box.start_scenes(["riddle_ok" if index==1 else "riddle_wrong"],"past_flag:RIDDLE" if index==1 else "")
		"terminal":
			if index==3:
				world_view.paused=false
			else:
				dialogue_box.start_scenes(["pw_ok" if index==1 else "pw_wrong"], "future_flag:PASSWORD" if index==1 else "")
		"shop_buy":
			if index == 0:
				var result := shop_menu.buy_selected()
				var reason := str(result.get("reason", ""))
				var scene_id := "shop_done" if bool(result.get("ok", false)) else "shop_" + ("have" if reason == "owned" else reason)
				if shop_menu.shop_id == "meril":
					scene_id = "meril_thanks" if bool(result.get("ok", false)) else "meril_" + reason
				shop_menu.active = false
				shop_menu.visible = false
				dialogue_box.start_scenes([scene_id], "shop_return")
		"fenna":
			if index<2: shop_menu.open_shop("fenna_gear" if index==0 else "fenna_supplies")
			else: dialogue_box.start_scenes(["fenna_bye"],"")
		"moss":
			if index==0:
				GameState.heal_all();GameState.save_game();AudioManager.play_sfx("heal")
			dialogue_box.start_scenes(["moss_rest" if index==0 else "moss_bye"],"")
		"nell":
			if index < 2:
				shop_menu.open_shop("nell_gear" if index == 0 else "nell_supplies")
			else:
				dialogue_box.start_scenes(["nell_bye"], "")
		"tilly":
			if index == 0:
				GameState.heal_all()
				GameState.save_game()
				AudioManager.play_sfx("heal")
			dialogue_box.start_scenes(["tilly_rest" if index == 0 else "tilly_bye"], "")
		"mabel":
			if index == 0:
				GameState.heal_all()
				GameState.save_game()
				AudioManager.play_sfx("heal")
				dialogue_box.start_scenes(["mabel_rest"], "")
			elif index == 1:
				shop_menu.open_shop("mabel")
			else:
				dialogue_box.start_scenes(["mabel_bye"], "")
		"deified":
			if index == 0:
				dialogue_box.start_scenes(["deified_learned"], "deified_learned")
			else:
				world_view.paused = false
		"akhir_main":
			if index == 0:
				dialogue_box.start_scenes(["akhir_heal"], "akhir_heal")
			elif index == 1:
				choice_menu.open_choice("Learn healing", ["Mend", "Kind Light", "Back"], "akhir_learn")
			else:
				dialogue_box.start_scenes(["akhir_wisdom"], "akhir_wisdom")
		"akhir_learn":
			if index == 2:
				_on_dialogue_finished("akhir_main")
			elif not GameState.waterys_joined and GameState.hero_class != 3:
				dialogue_box.start_scenes(["akhir_who"], "")
			elif index == 0:
				if not GameState.waterys_joined or GameState.flags.has("MEND_W"):
					dialogue_box.start_scenes(["akhir_known"], "")
				else:
					dialogue_box.start_scenes(["akhir_mend"], "akhir_learned_mend")
			elif (not GameState.waterys_joined or GameState.flags.has("KIND_W")) and (GameState.hero_class != 3 or GameState.flags.has("KIND_H")):
				dialogue_box.start_scenes(["akhir_known"], "")
			else:
				dialogue_box.start_scenes(["akhir_kind"], "akhir_kind")


func _on_dialogue_finished(action_tag: String) -> void:
	if action_tag.begins_with("past_flag:"):
		var flag := action_tag.trim_prefix("past_flag:")
		GameState.flags[flag]=true
		GameState.save_game()
		world_view.paused=false
		if flag=="BRAM":
			dialogue_box.start_dynamic("",["Gamersnacks learned","PICNIC FEAST!","(heals the whole party)"] if GameState.gamersnacks_joined else ["(For Gamersnacks, once","PICNIC FEAST!","he joins: PICNIC FEAST)"],"")
		return
	if action_tag.begins_with("future_flag:"):
		var flag := action_tag.trim_prefix("future_flag:")
		if not GameState.flags.has(flag):
			GameState.flags[flag] = true
			if flag == "PIP_CARD":
				GameState.give_item(10,3)
				GameState.give_item(12,2)
			elif flag == "WADE":
				GameState.give_item(11,1)
			elif flag == "BRINDLE":
				GameState.give_gear(13)
			GameState.save_game()
		world_view.paused = false
		if flag == "BRINDLE":
			dialogue_box.start_dynamic("", ["Gamersnacks learned", "MEGA CRUNCH!", "(one big hit)"] if GameState.gamersnacks_joined else ["(For Gamersnacks, once", "MEGA CRUNCH!", "he joins: MEGA CRUNCH)"], "")
		return
	match action_tag:
		"riddle_main":
			choice_menu.open_choice("WHAT AM I?",["A pine cone","A Frost Seed","A Loot Box","Cancel"],"riddle")
			return
		"founder_after2":
			dialogue_box.start_scenes(["founder_after2"],"founder_return")
			return
		"founder_return":
			enter_world("village_a",Vector2(124,119))
			world_view.paused=true
			dialogue_box.start_scenes(["rowan_end"],"past_end")
			return
		"past_end":
			GameState.flags["PAST_END"]=true
			GameState.save_game()
			world_view.paused=true
			finale_card.visible=true
			AudioManager.play_music("finale")
			return
		"terminal_main":
			choice_menu.open_choice("PASSWORD?",["Snowflake","Synergy","Profit","Cancel"],"terminal")
			return
		"exec_after2":
			dialogue_box.start_scenes(["exec_after2"],"exec_return")
			return
		"exec_return":
			enter_world("frozen_town",Vector2(124,119))
			GameState.save_game()
			return
		"future_records":
			GameState.flags["RECORDS"] = true
			GameState.save_game()
			dialogue_box.start_scenes(["records_learn"], "hrshade_reward")
			return
		"hrshade_reward":
			GameState.save_game()
			if not GameState.waterys_joined:
				dialogue_box.start_scenes(["learn_later"], "")
				return
			world_view.paused = false
		"overseer_reward":
			GameState.save_game()
			if not GameState.gamersnacks_joined:
				dialogue_box.start_scenes(["learn_later"], "")
				return
			world_view.paused = false
		"wraith_reward":
			GameState.save_game()
			if not GameState.waterys_joined:
				dialogue_box.start_scenes(["past_learn_later"],"past_shards")
			else:
				_on_dialogue_finished("past_shards")
			return
		"thornhorn_reward":
			GameState.save_game()
			if not GameState.gamersnacks_joined:
				dialogue_box.start_scenes(["past_learn_later"],"past_shards")
			else:
				_on_dialogue_finished("past_shards")
			return
		"past_arrived":
			GameState.flags["PAST_ARRIVED"]=true
			GameState.save_game()
			world_view.paused=false
		"past_shards":
			var shards := int(GameState.flags.has("THORNHORN"))+int(GameState.flags.has("GRUDGE"))+int(GameState.flags.has("WRAITH"))
			dialogue_box.start_dynamic("",["Pact Shards: %d of 3" % shards,"Bring them to Elder Rowan." if shards==3 else "(Elder Rowan, Turtleberry Hollow)"],"")
			return
		"fenna_main":
			choice_menu.open_choice("What do you need?",["Gear","Supplies","Leave"],"fenna")
			return
		"moss_main":
			choice_menu.open_choice("Rest by the fire?",["Rest","Leave"],"moss")
			return
		"future_arrived":
			GameState.flags["FUT_ARRIVED"] = true
			GameState.save_game()
			world_view.paused = false
		"shop_return":
			shop_menu.active = true
			shop_menu.visible = true
			return
		"nell_main":
			choice_menu.open_choice("What do you need?", ["Gear", "Supplies", "Leave"], "nell")
			return
		"tilly_main":
			choice_menu.open_choice("Rest a while?", ["Rest", "Leave"], "tilly")
			return
		"mabel_main":
			choice_menu.open_choice("What will it be?", ["Rest", "Shop", "Leave"], "mabel")
			return
		"waterys_intro_done":
			GameState.qstate = 1
			GameState.reset_trail()
			GameState.save_game()
			world_view.paused = false
		"open_vine_gate":
			GameState.gate_open = true
			AudioManager.play_sfx("door")
			GameState.save_game()
			world_view.paused = false
		"clue_found":
			GameState.qstate = 2
			AudioManager.play_sfx("chest")
			GameState.save_game()
			world_view.paused = false
		"ruins_arrival_done":
			GameState.flags["RUINS_ARRIVAL"] = true
			GameState.save_game()
			world_view.paused = false
		"finale_done":
			GameState.qstate = 3
			GameState.save_game()
			world_view.paused = false
		"deified_teach":
			choice_menu.open_choice("Learn Sunder?", ["Yes", "Not yet"], "deified")
			return
		"deified_learned":
			GameState.flags["SUNDER"] = true
			GameState.save_game()
			dialogue_box.start_dynamic("", ["You and Gamersnacks", "learned Sunder!"] if GameState.gamersnacks_joined else ["You learned Sunder!"], "")
			return
		"akhir_main":
			choice_menu.open_choice("What would help today?", ["Heal the party", "Learn healing", "Hear wisdom"], "akhir_main")
			return
		"akhir_heal":
			GameState.heal_all()
			AudioManager.play_sfx("heal")
			dialogue_box.start_scenes(["akhir_healed"], "")
			return
		"akhir_wisdom":
			dialogue_box.start_scenes(["akhir_w%d" % (_wisdom_index % 12)], "")
			_wisdom_index += 1
			return
		"akhir_kind":
			if GameState.waterys_joined:
				GameState.flags["KIND_W"] = true
			if GameState.hero_class == 3:
				GameState.flags["KIND_H"] = true
			GameState.save_game()
			var subject := "Waterys and you learned" if GameState.waterys_joined and GameState.hero_class == 3 else ("Waterys learned" if GameState.waterys_joined else "You learned")
			dialogue_box.start_dynamic("", [subject, "Kind Light!"], "")
			return
		"coat_pick":
			_open_coat_picker()
			return
		"end_card_done":
			dialogue_box.start_scenes(["waterys_join"], "waterys_joined")
			return
		"waterys_joined":
			GameState.join_waterys()
			GameState.qstate = 4
			GameState.save_game()
			world_view.paused = false
		"gamersnacks_joined":
			GameState.join_gamersnacks()
			GameState.save_game()
			world_view.paused = false
		"tuck_met":
			GameState.flags["TUCK"] = true
			GameState.save_game()
			world_view.paused = false
		"open_shop:brindle":
			world_view.paused = true
			shop_menu.open_shop("brindle")
			return
		"open_shop:meril":
			world_view.paused = true
			shop_menu.open_shop("meril")
			return
		"mine_bounce_out":
			world_view.paused = false
			world_view.load_map("ow_present", Vector2(404, 103))
			GameState.save_game()
			return
		"melt_icewall":
			GameState.flags["MELTED"] = true
			AudioManager.play_sfx("door")
			GameState.save_game()
			world_view.paused = false
		"got_ember":
			GameState.flags["EMBER"] = true
			GameState.save_game()
			dialogue_box.start_dynamic("", ["Got the Warm Ember!"], "")
			return
		"portal_enter_hub":
			GameState.flags["PORTAL"] = true
			AudioManager.play_sfx("door")
			world_view.paused = false
			world_view.load_map("portal_hub", Vector2(28, 95))
			GameState.save_game()
			return
		"akhir_learned_mend":
			GameState.flags["MEND_W"] = true
			GameState.save_game()
			dialogue_box.start_dynamic("", ["Waterys learned Mend!"], "")
			return
		"akhir_learned_kind_w":
			dialogue_box.start_dynamic("", ["Waterys learned", "Kind Light!"], "")
			return
		"akhir_learned_kind_h":
			dialogue_box.start_dynamic("", ["You learned", "Kind Light!"], "")
			return
		"akhir_learned_kind_both":
			dialogue_box.start_dynamic("", ["Waterys and you learned", "Kind Light!"], "")
			return
		"pip_hint":
			var g := GameState.get_current_goal()
			dialogue_box.start_dynamic("PIP", [str(g.get("line1", "")), str(g.get("line2", ""))], "")
			return
		"menu_return":
			if _reopen_menu_after_dialogue:
				_reopen_menu_after_dialogue = false
				start_menu.open_menu()
				return
			world_view.paused = false
		_:
			if action_tag.begins_with("start_boss:"):
				var bid := action_tag.substr(11)
				_begin_boss_from_map(bid)
				return
			world_view.paused = false
	world_view.queue_redraw()


func _begin_boss_from_map(boss_id: String) -> void:
	for boss in world_view.map_data.get("bosses", []):
		if str(boss.get("id", "")) == boss_id:
			_active_boss_def = boss.duplicate(true)
			mode = Mode.BATTLE
			world_view.paused = true
			world_view.in_battle = true
			var bgroup: Array = boss.get("group", [str(boss.get("enemy", "captain"))])
			battle_view.begin_battle_group(bgroup, 254, boss_id)
			return
	world_view.paused = false


func _on_start_battle(enemy_key: String, slot: int, _enemy_pos: Vector2, group_keys: Array = []) -> void:
	_active_boss_def.clear()
	mode = Mode.BATTLE
	world_view.paused = true
	world_view.in_battle = true
	if group_keys.is_empty():
		battle_view.begin_battle(enemy_key, slot)
	else:
		battle_view.begin_battle_group(group_keys, slot)


func _on_battle_ended(outcome: String, _slot: int) -> void:
	world_view.in_battle = false
	var boss_def := _active_boss_def.duplicate(true)
	_active_boss_def.clear()
	if outcome == "lose":
		if GameState.load_game():
			enter_world(GameState.map_id, Vector2(GameState.px, GameState.py))
		else:
			_show_title()
		return
	mode = Mode.WORLD
	if outcome == "run":
		world_view.run_cool = 1.5
	AudioManager.play_music(str(world_view.map_data.get("song", "field")))
	if outcome == "win" and not boss_def.is_empty():
		var bflag := str(boss_def.get("flag", ""))
		if not bflag.is_empty():
			GameState.flags[bflag] = true
		GameState.save_game()
		var after_scene := str(boss_def.get("after_scene", ""))
		var after_action := str(boss_def.get("after_action", ""))
		if not after_scene.is_empty():
			world_view.paused = true
			dialogue_box.start_scenes([after_scene], after_action)
			world_view.queue_redraw()
			return
	world_view.paused = false
	world_view.queue_redraw()


func _on_title_settings_requested() -> void:
	settings_menu.debug_allowed = false
	_settings_return = "title"
	settings_menu.open_settings()


func _on_menu_settings_requested() -> void:
	settings_menu.debug_allowed = true
	_settings_return = "start_menu"
	settings_menu.open_settings()


func _on_settings_closed() -> void:
	if _settings_return == "start_menu" and mode == Mode.WORLD:
		start_menu.open_menu()
	elif mode == Mode.TITLE:
		title_screen.refresh()
	world_view.queue_redraw()


func _build_coat_picker() -> void:
	coat_picker = Control.new()
	coat_picker.name = "CoatPicker"
	coat_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	coat_picker.visible = false
	ui_layer.add_child(coat_picker)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.1, 0.55)
	coat_picker.add_child(dim)

	var panel := Panel.new()
	panel.position = Vector2(68, 56)
	panel.size = Vector2(248, 110)
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style())
	coat_picker.add_child(panel)

	var title := UiTheme.make_label("PICK A COAT", 9, UiTheme.COL_GOLD)
	title.position = Vector2(12, 8)
	panel.add_child(title)
	var hint := UiTheme.make_label("Coldmountain will be easy to spot.", 8, UiTheme.COL_MUTED)
	hint.position = Vector2(12, 22)
	panel.add_child(hint)
	for i in range(3):
		var lbl := UiTheme.make_label("", 9, UiTheme.COL_TEXT)
		lbl.position = Vector2(18, 40 + i * 16)
		panel.add_child(lbl)
		_coat_labels.append(lbl)

	# Live Coldmountain coat preview box showing the selected coat color (Brown / Snowy White / Sunset Gold)!
	var prev_bg := ColorRect.new()
	prev_bg.position = Vector2(176, 36)
	prev_bg.size = Vector2(56, 54)
	prev_bg.color = Color(0.06, 0.10, 0.24, 0.85)
	panel.add_child(prev_bg)
	_coat_preview = TextureRect.new()
	_coat_preview.position = Vector2(180, 28)
	_coat_preview.size = Vector2(48, 64)
	_coat_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_coat_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(_coat_preview)

	var foot := UiTheme.make_label("Confirm: choose   Cancel: back", 7, UiTheme.COL_MUTED)
	foot.position = Vector2(12, 93)
	panel.add_child(foot)


func _open_coat_picker() -> void:
	_coat_active = true
	_coat_sel = clampi(GameState.coat, 0, 2)
	coat_picker.visible = true
	world_view.paused = true
	_refresh_coat_picker()
	AudioManager.play_sfx("confirm")


func _refresh_coat_picker() -> void:
	for i in range(_coat_labels.size()):
		var mark := "> " if i == _coat_sel else "  "
		_coat_labels[i].text = mark + GameState.COAT_NAMES[i]
		_coat_labels[i].add_theme_color_override("font_color", UiTheme.COL_GOLD if i == _coat_sel else UiTheme.COL_TEXT)
	if _coat_preview != null:
		if SettingsManager.art_style == "classic":
			_coat_preview.texture = AssetStore.get_classic_dog_sprite(0, _coat_sel)
		else:
			_coat_preview.texture = AssetStore.get_v2_dog_frame(0, 0, false, _coat_sel)


func _handle_coat_input() -> void:
	if Input.is_action_just_pressed("move_up") and _coat_sel > 0:
		_coat_sel -= 1
		AudioManager.play_sfx("move")
		_refresh_coat_picker()
	elif Input.is_action_just_pressed("move_down") and _coat_sel < 2:
		_coat_sel += 1
		AudioManager.play_sfx("move")
		_refresh_coat_picker()
	elif Input.is_action_just_pressed("confirm"):
		_confirm_coat()
	elif Input.is_action_just_pressed("cancel"):
		# Back out to the turn-in text instead of trapping the player.
		_coat_active = false
		coat_picker.visible = false
		AudioManager.play_sfx("cancel")
		world_view.paused = false


func _confirm_coat() -> void:
	GameState.coat = clampi(_coat_sel, 0, 2)
	GameState.qstate = 4
	GameState.save_game()
	_coat_active = false
	coat_picker.visible = false
	AudioManager.play_sfx("confirm")
	world_view.paused = true
	dialogue_box.start_scenes(["end_card"], "end_card_done")


func toggle_fullscreen() -> void:
	SettingsManager.toggle_fullscreen_hotkey()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_fullscreen"):
		toggle_fullscreen()
	if hero_name_entry.visible:
		return
	if _name_input_cooldown:
		_name_input_cooldown = false
		return

	if finale_card.visible:
		if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("menu"):
			call_deferred("_close_finale")
		return

	var is_v2 := SettingsManager.art_style == "v2" and AssetStore.has_art_v2
	var show_battle_stage := (mode == Mode.BATTLE and battle_view.active and is_v2)
	battle_stage.visible = show_battle_stage
	var use_hd_light := false
	var mood := "town"
	var focus_pos := Vector2.ZERO
	if show_battle_stage and SettingsManager.high_quality():
		use_hd_light = true
		if GameState.map_id in ["ruins_c", "cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths", "portal_hub", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4"]:
			mood = "ruins_battle"
		elif GameState.map_id in ["coast_g", "shrine_f"]:
			mood = "town"
		else:
			mood = "battle"
		focus_pos = Vector2.ZERO
	elif mode == Mode.WORLD and world_view.visible and world_view._use_v2_world() and SettingsManager.high_quality():
		use_hd_light = true
		if GameState.map_id == "forest_b":
			mood = "grove"
		elif GameState.map_id in ["ruins_c", "cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths", "portal_hub", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4"]:
			mood = "ruins"
		else:
			mood = "town"
		# Era-only atmosphere; Present and battle lighting retain their existing policy.
		if str(world_view.map_data.get("era", "")) in ["past", "future"]:
			if GameState.map_id in ["past_cave", "deep_hollow", "hollow_b2", "hollow_b3", "ice_cave"]:
				mood = "era_cavern"
			elif str(world_view.map_data.get("era", "")) == "future" and GameState.map_id != "warming_hut":
				mood = "era_snow"
			elif GameState.map_id == "old_forest":
				mood = "grove"
			elif GameState.map_id in ["past_temple", "past_shrine"]:
				mood = "ruins"
		focus_pos = world_view.last_portal_screen_pos
	lighting_layer.update_state(use_hd_light, delta, focus_pos, mood)

	if _coat_active:
		_handle_coat_input()
		return
	if settings_menu.handle_input():
		return
	if choice_menu.handle_input():
		return
	if shop_menu.handle_input():
		return
	if travel_menu.handle_input():
		return
	if dialogue_box.handle_input():
		return
	if start_menu.handle_input():
		return
	if battle_view.handle_input():
		return

	match mode:
		Mode.TITLE:
			title_screen.handle_input()
		Mode.CLASS_SELECT:
			class_select.handle_input()
		Mode.WORLD:
			pass


func _close_finale() -> void:
	finale_card.visible=false
	world_view.paused=false
	AudioManager.play_music(str(world_view.map_data.get("song","past")))
