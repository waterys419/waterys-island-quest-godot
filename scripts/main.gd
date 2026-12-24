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
var slot_menu: SaveSlots
var _new_slot := 1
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


var discord_presence: Node
var god_tag: Label
var cinema := preload("res://scripts/cutscene_player.gd").new()
var debug_room # scripts/debug_room.gd
func _on_god_mode_changed(enabled: bool) -> void:
	god_tag.text = GameState.debug_label()
	god_tag.visible = enabled
	if not enabled:
		var cleared := GameState.foes_dead.duplicate()
		world_view.load_map(GameState.map_id,Vector2(GameState.px,GameState.py))
		GameState.foes_dead = cleared

func _ready() -> void:
	# Bundle the game adapter with Main. The Discord addon itself stays optional.
	print("Discord IPC: main ready pid=", OS.get_process_id(), " os=", OS.get_name(),
			" display=", DisplayServer.get_name())
	discord_presence = preload("res://scripts/discord_presence.gd").new()
	add_child(discord_presence)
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

	# Keep the field HUD in the same native pixels as world labels, below modal UI.
	var field_layer := CanvasLayer.new()
	field_layer.name = "FieldLayer"
	field_layer.layer = 1
	add_child(field_layer)
	var clock_badge := ClockBadge.new()
	clock_badge.name = "ClockBadge"
	clock_badge.main = self
	field_layer.add_child(clock_badge)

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
	start_menu.world = world_view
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

	title_screen.new_game_requested.connect(func(): slot_menu.open(SaveSlots.Purpose.NEW))
	title_screen.continue_requested.connect(func(): slot_menu.open(SaveSlots.Purpose.LOAD))
	title_screen.settings_requested.connect(_on_title_settings_requested)
	class_select.class_chosen.connect(_on_class_chosen)
	class_select.cancelled.connect(_show_title)

	world_view.trigger_scenes.connect(_on_world_scenes)
	world_view.trigger_dynamic.connect(_on_world_dynamic)
	world_view.start_battle.connect(_on_start_battle)
	world_view.challenge.connect(_begin_boss_from_map)
	world_view.open_start_menu.connect(_on_open_start_menu)
	world_view.open_travel_menu.connect(_on_open_travel_menu)

	battle_view.battle_ended.connect(_on_battle_ended)
	if discord_presence:
		battle_view.battle_started.connect(discord_presence.start_battle.bind(battle_view))
		battle_view.battle_ended.connect(discord_presence.end_battle)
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
	start_menu.request_title.connect(_confirm_return_to_title)
	settings_menu.request_title.connect(_confirm_return_to_title)
	start_menu.request_rename.connect(_on_rename_hero)
	settings_menu.closed.connect(_on_settings_closed)
	shop_menu.closed.connect(_on_shop_closed)
	shop_menu.buy_requested.connect(func(): choice_menu.open_choice("Buy this?", ["Yes", "No"], "shop_buy"))
	travel_menu.destination_chosen.connect(_on_travel_destination_chosen)
	travel_menu.cancelled.connect(_on_travel_cancelled)

	finale_card = preload("res://scripts/finale_card.gd").new()
	ui_layer.add_child(finale_card)
	slot_menu = SaveSlots.new()
	ui_layer.add_child(slot_menu)
	slot_menu.chosen.connect(_on_slot_chosen)
	slot_menu.cancelled.connect(_on_slots_cancelled)
	start_menu.request_save.connect(_on_save_requested)
	var cinema_layer := CanvasLayer.new()
	cinema_layer.layer = 9
	add_child(cinema_layer)
	cinema_layer.add_child(cinema)

	debug_room = preload("res://scripts/debug_room.gd").new()
	debug_room.name = "DebugRoom"
	debug_room.main = self
	add_child(debug_room)
	start_menu.request_debug_room.connect(debug_room.menu_request)
	start_menu.request_spire_test.connect(debug_room.start_spire_test)
	start_menu.request_moss_test.connect(debug_room.start_moss_test)
	title_screen.debug_room_requested.connect(func(): debug_room.enter(true))
	world_view.debug_room_action.connect(debug_room.on_world_action)
	_show_title()


func _confirm_return_to_title() -> void:
	var tag := "title_from_settings" if settings_menu.active else "title_from_pause"
	settings_menu.active = false
	settings_menu.hide()
	start_menu.active = false
	start_menu.hide()
	choice_menu.open_choice("Return to the title screen?\nUnsaved progress will be lost.", ["Yes", "No"], tag, 1)


func _return_to_title() -> void:
	debug_room.abandon_session()
	GameState.set_god_mode(false)
	god_tag.hide()
	# Discard the current run in memory only. Continue reads the selected slot.
	GameState.new_game(0, false)
	world_view.spire_room = SpireRoom.new()
	world_view.lens = preload("res://scripts/horizon_lens.gd").new()
	world_view.run_cool = 0.0
	world_view.gear_floor.regroup()
	_active_boss_def.clear()
	_reopen_menu_after_dialogue = false
	_settings_return = "title"
	AudioManager.stop_effects()
	_show_title()


func _show_title() -> void:
	world_view.floor_title.elapsed = 0.0
	if discord_presence: discord_presence.set_in_menu(true)
	world_view.in_battle = false
	battle_view.active = false
	battle_stage.hide()
	dialogue_box.active = false
	start_menu.active = false
	settings_menu.active = false
	settings_menu.hide()
	slot_menu.hide()
	if world_view.secret.surf: world_view.secret.surf.stop()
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


func _on_slots_cancelled() -> void:
	if slot_menu.purpose == SaveSlots.Purpose.SAVE:
		start_menu.open_menu()
	else:
		title_screen.refresh()


func _on_save_requested() -> void:
	if debug_room.handle_save_request():
		return
	if GameState.in_phase2_spire_puzzle():
		_on_menu_dialogue("", ["Save at a sanctuary", "on F15, F20, F25 or F30."], true)
		return
	if GameState.god_mode:
		_on_menu_dialogue("", ["Saves paused."], true)
		return
	slot_menu.open(SaveSlots.Purpose.SAVE)


func _on_slot_chosen(slot: int) -> void:
	match slot_menu.purpose:
		SaveSlots.Purpose.LOAD:
			if not GameState.load_slot(slot):
				slot_menu.fail("Cannot load slot")
				return
			slot_menu.hide()
			enter_world(GameState.map_id, Vector2(GameState.px, GameState.py))
		SaveSlots.Purpose.NEW:
			slot_menu.hide()
			_on_new_game_requested(slot)
		SaveSlots.Purpose.SAVE:
			if not GameState.save_to_slot(slot):
				slot_menu.fail("Could not save")
				return
			slot_menu.hide()
			_on_menu_scene("game_saved", true)


func _on_new_game_requested(slot: int = 1) -> void:
	AudioManager.leave_opening()
	_new_slot = slot
	mode = Mode.CLASS_SELECT
	title_screen.visible = false
	class_select.visible = true
	class_select.refresh()


func _on_class_chosen(cls_id: int) -> void:
	_pending_class = cls_id
	_renaming_hero = false
	class_select.visible = false
	GameState.new_game(cls_id,false)
	world_view.secret.begin(self)


func _on_rename_hero() -> void:
	_renaming_hero = true
	world_view.paused = true
	hero_name_entry.open_name(GameState.custom_hero_name, str(DataStore.get_class_data(GameState.hero_class).get("name", "HERO")))


func _on_hero_name_submitted(value: String) -> void:
	_name_input_cooldown = true
	if not _renaming_hero:
		GameState.join_waterys(1)
	GameState.custom_hero_name = GameState.clean_hero_name(value)
	if not _renaming_hero and not GameState.save_to_slot(_new_slot):
		hero_name_entry.message.text = "Could not save."
		return
	if _renaming_hero:
		GameState.save_game()
	hero_name_entry.visible = false
	hero_name_entry.entry.release_focus()
	if _renaming_hero:
		start_menu.open_menu()
	else:
		enter_world(GameState.map_id, Vector2(GameState.px, GameState.py))
		world_view.secret.follower = Vector2(GameState.px,GameState.py-21)
		world_view.secret.location_time=4.0
		world_view.secret.say(world_view,"join")


func _on_hero_name_cancelled() -> void:
	_name_input_cooldown = true
	hero_name_entry.visible = false
	hero_name_entry.entry.release_focus()
	if _renaming_hero:
		start_menu.open_menu()
	else:
		mode = Mode.CLASS_SELECT
		class_select.visible = true
		world_view.visible = false
		world_view.secret.phase = ""
		world_view.secret.surf.stop()
		AudioManager.leave_opening()


func enter_world(map_id: String, spawn_px: Vector2) -> void:
	if cinema.busy():
		cinema.reset()
		dialogue_box.set_process(true)
		dialogue_box.active = false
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
	if discord_presence: discord_presence.set_in_menu(false)


func _on_world_scenes(scene_ids: Array, action_tag: String) -> void:
	world_view.paused = true
	dialogue_box.start_scenes(scene_ids, action_tag)
	if dialogue_box.active and cinema.play(action_tag):
		dialogue_box.set_process(false)
		dialogue_box.hide()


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
	if tag in ["title_from_pause", "title_from_settings"]:
		if index == 0:
			_return_to_title()
		elif tag == "title_from_settings":
			settings_menu.active = true
			settings_menu.show()
		else:
			start_menu.active = true
			start_menu.show()
		return
	if tag.begins_with("isle_"):
		world_view.secret.choose(self,tag,index)
		return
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
			elif index == 2:
				dialogue_box.start_scenes(["akhir_wisdom"], "akhir_wisdom")
			else:
				if not GameState.flags.has("WARDEN") and not GameState.flags.has("AKHIR_QUEST"):
					dialogue_box.start_scenes(["akhir_before_warden"], "")
				elif not GameState.flags.has("AKHIR_QUEST"):
					dialogue_box.start_scenes(["akhir_quest_offer"], "akhir_accept_quest")
				elif GameState.flags.has("AKHIR_DRONE") and not GameState.flags.has("AKHIR_TAPER"):
					dialogue_box.start_scenes(["akhir_quest_complete"], "akhir_give_taper")
				elif not GameState.flags.has("AKHIR_TAPER"):
					dialogue_box.start_scenes(["akhir_quest_active"], "")
				elif GameState.flags.has("CINDERKEEPER"):
					dialogue_box.start_scenes(["akhir_quest_after_reliquary"], "")
				else:
					dialogue_box.start_scenes(["akhir_quest_after"], "")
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
		"spire_upper":
			world_view.paused = false
			if index in [0,1,2] and GameState.spire.unlocked_wing >= 3:
				world_view.load_map(["spire_f20_arena","spire_f25_arena","spire_f30_arena"][index])
		"spire_elevator":
			if index == 0:
				world_view.paused = false
				var entry: Array = DataStore.get_map("spire_f01").spawn_px
				world_view.load_map("spire_f01", Vector2(entry[0], entry[1]))
			elif index == 1:
				world_view.paused = false
				world_view.load_map("spire_f05_arena")
			elif index == 2:
				world_view.paused = false
				world_view.load_map("spire_f10_arena")
			elif index == 3:
				world_view.paused = false
				if GameState.spire.unlocked_wing >= 3:
					world_view.paused = true
					choice_menu.open_choice("Upper stops", ["F20 Archive", "F25 Inspection", "F30 Release", "Stay in lobby"], "spire_upper")
				elif GameState.flags.has("SPIRE_F20_BOSS"):
					world_view.load_map("spire_f20_arena")
				elif DataStore.maps.has("spire_f11"):
					world_view.load_map("spire_f11")
				else:
					world_view.load_map("spire_f15_arena")
			else:
				world_view.paused = false
		"spire_exchange":
			var costs := [10, 15, 20]
			var iids := [10, 11, 12]
			var inames := ["Hot Cocoa", "Thermos Soup", "Reboot Kit"]
			if index >= 0 and index < 3:
				if int(GameState.inv.get(iids[index], 0)) >= 9:
					dialogue_box.start_dynamic("Shard Exchange", ["Your bag can't hold more", "%s (9 max)." % inames[index]], "")
				elif not GameState.spire.spend_shards(costs[index]):
					dialogue_box.start_dynamic("Shard Exchange", ["Not enough Spire Shards.", "You have %d Shards." % GameState.spire.shards], "")
				else:
					GameState.give_item(iids[index], 1)
					GameState.save_game()
					AudioManager.play_sfx("confirm")
					dialogue_box.start_dynamic("Shard Exchange", ["Exchanged %d Shards for" % costs[index], "%s! (%d Shards left)" % [inames[index], GameState.spire.shards]], "")
			elif index == 3:
				if GameState.gear_owned.has(27) or GameState.equipped.get(2, {}).values().has(27):
					dialogue_box.start_dynamic("Shard Exchange", ["You already own the Spire", "Buckle (Spire Set ring)!"], "")
				elif not GameState.spire.spend_shards(35):
					dialogue_box.start_dynamic("Shard Exchange", ["Spire Buckle costs 35 Shards.", "You have %d Shards." % GameState.spire.shards], "")
				else:
					GameState.give_gear(27)
					GameState.save_game()
					AudioManager.play_sfx("chest")
					dialogue_box.start_dynamic("Shard Exchange", ["Exchanged 35 Shards for", "Spire Buckle (+4 DEF, Spire Set)!", "(%d Shards left)" % GameState.spire.shards], "")
			else:
				world_view.paused = false


func _advance_king_exit(delta: float) -> void:
	var t := world_view.king_exit_time
	if t<0: return
	if t<BattleView.KingBat.PUFF and t+delta>=BattleView.KingBat.PUFF:
		AudioManager.play_battle("enemy_roost")
	world_view.king_exit_time += delta
	world_view.queue_redraw()
	if world_view.king_exit_time < BattleView.KingBat.EXIT_DURATION: return
	var action := world_view.king_exit_action
	world_view.king_exit_time = -1.0
	world_view.king_exit_action = ""
	_on_dialogue_finished(action)


func _on_dialogue_finished(action_tag: String) -> void:
	if world_view.king_exit_time>=0: return
	if world_view.king_bat_bowing and world_view.begin_king_exit(action_tag): return
	if action_tag.begins_with("isle_"):
		world_view.secret.finish(self,action_tag)
		return
	if action_tag.begins_with("moss:"):
		preload("res://scripts/mossback.gd").on_action(self, action_tag.trim_prefix("moss:"))
		return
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
			var opts := ["Heal the party", "Learn healing", "Hear wisdom"]
			if not GameState.flags.has("AKHIR_QUEST"):
				opts.append("Temple trouble")
			elif GameState.flags.has("AKHIR_DRONE") and not GameState.flags.has("AKHIR_TAPER"):
				opts.append("Report back")
			elif not GameState.flags.has("AKHIR_TAPER"):
				opts.append("About the drone")
			else:
				opts.append("About the taper")
			choice_menu.open_choice("What would help today?", opts, "akhir_main")
			return
		"akhir_accept_quest":
			GameState.flags["AKHIR_QUEST"] = true
			GameState.save_game()
			world_view.paused = false
		"akhir_give_taper":
			GameState.flags["AKHIR_TAPER"] = true
			AudioManager.play_sfx("chest")
			GameState.save_game()
			world_view.paused = false
		"unlock_locked_shrine":
			GameState.flags["LOCKED_SHRINE_OPEN"] = true
			AudioManager.play_sfx("door")
			GameState.save_game()
			world_view.paused = false
		"spire_elevator":
			var stop4 := "Wing II: F20 Checkout" if GameState.flags.has("SPIRE_F20_BOSS") else "Wing II: F11 Archive"
			if GameState.spire.unlocked_wing >= 3: stop4 = "Upper stops (F20–30)"
			choice_menu.open_choice("Spire Elevator", ["Wing I: Floor 1 (Start)", "Wing I: F5 Sanctuary", "Wing I: F10 Checkout", stop4], "spire_elevator")
			return
		"spire_exchange":
			var buckle_lbl := "Spire Buckle (OWNED)" if GameState.gear_owned.has(27) else "Spire Buckle [Ring] (35)"
			choice_menu.open_choice("Shard Exchange (%d Shards)" % GameState.spire.shards, ["Hot Cocoa (10)", "Thermos Soup (15)", "Reboot Kit (20)", buckle_lbl], "spire_exchange")
			return
		"spire_f25_reward", "spire_f30_reward":
			preload("res://scripts/gearworks.gd").award(25 if action_tag == "spire_f25_reward" else 30)
			world_view.paused = false
		"spire_placeholder_reward":
			GameState.give_gear(26)
			GameState.spire.add_shards(25)
			GameState.spire.grant_key("spire_f05")
			GameState.save_game()
			world_view.paused = false
		"spire_concierge_reward":
			GameState.give_gear(25)
			GameState.spire.add_shards(50)
			GameState.spire.unlocked_wing = maxi(1, GameState.spire.unlocked_wing)
			GameState.spire.grant_key("spire_f10")
			GameState.flags["SPIRE_ELEVATOR_W1"] = true
			GameState.save_game()
			world_view.paused = false
		"spire_librarian_reward", "spire_tidebinder_reward":
			# Battle victory already saved the complete reward before this dialogue.
			world_view.paused = false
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
			if GameState.coldmountain_enabled: GameState.qstate = 4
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
		var retry_charge := GameState.ultimate_charge.duplicate()
		if GameState.load_game():
			# Restore the checkpoint, but keep the battle's settled ultimate spend.
			GameState.ultimate_charge=retry_charge
			GameState.save_game()
			enter_world(GameState.map_id, Vector2(GameState.px, GameState.py))
		else:
			_show_title()
		return
	mode = Mode.WORLD
	AudioManager.play_music(str(world_view.map_data.get("song", "field")))
	if outcome=="win" and GameState.map_id=="secret_island":
		GameState.flags["ISLE_CRABS"]=true
		GameState.heal_all()
		GameState.save_game()
		world_view.secret.say(world_view,"crabs")
		return
	if outcome == "win":
		GameState.spire.record_defeated_enemy(battle_view.enemy_key)
	if outcome == "run":
		world_view.run_cool = 1.5
	if outcome == "win" and not boss_def.is_empty():
		var bflag := str(boss_def.get("flag", ""))
		if not bflag.is_empty():
			GameState.flags[bflag] = true
		# A reload during the thaw must not leave the boss gone and the skill lost.
		if bflag == "MOSS_GIANT":
			GameState.flags["SHELL_WARD"] = true
		# The victory flag and its key must survive quitting during the reward dialogue together.
		if bflag in ["SPIRE_F15_BOSS", "SPIRE_F20_BOSS"]:
			var tide := bflag == "SPIRE_F20_BOSS"
			var floor_id := "spire_f20" if tide else "spire_f15"
			if not GameState.spire.has_key(floor_id):
				GameState.spire.grant_key(floor_id)
				GameState.give_gear(28 if tide else 29)
				GameState.spire.add_shards(75 if tide else 40)
				if tide:
					GameState.spire.unlocked_wing = maxi(2, GameState.spire.unlocked_wing)
					GameState.flags["SPIRE_ELEVATOR_W2"] = true
					GameState.flags["SPIRE_TROPHY_CATBED"] = true
			GameState.save_game()
		elif bflag in ["SPIRE_F25_BOSS", "SPIRE_F30_BOSS"]:
			preload("res://scripts/gearworks.gd").award(25 if bflag == "SPIRE_F25_BOSS" else 30)
		else:
			GameState.save_game()
		var after_scene := str(boss_def.get("after_scene", ""))
		var after_action := str(boss_def.get("after_action", ""))
		if not after_scene.is_empty():
			world_view.paused = true
			world_view.king_bat_bowing = after_scene == "kingbat_after"
			_on_world_scenes([after_scene], after_action)
			world_view.queue_redraw()
			return
	world_view.paused = false
	world_view.queue_redraw()


func _on_title_settings_requested() -> void:
	settings_menu.debug_allowed = false
	_settings_return = "title"
	settings_menu.open_settings()


func _on_menu_settings_requested() -> void:
	settings_menu.debug_allowed = not GameState.debug_room_active # the room has its own snapshot; no nested debug snapshots
	_settings_return = "start_menu"
	settings_menu.open_settings(true)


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
	if GameState.flags.has("ISLE_LANDED"):
		world_view.paused=false
	else:
		dialogue_box.start_scenes(["end_card"], "end_card_done")


func toggle_fullscreen() -> void:
	SettingsManager.toggle_fullscreen_hotkey()


# The first page keeps its original callback. While a shot is running no
# input, typewriter advance or field movement can consume that callback.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		if mode == Mode.WORLD and GameState.map_id == "debug_room" and debug_room.active and not debug_room.busy() and not world_view.paused and not cinema.busy():
			world_view.paused = true
			cinema.selecting = true
			cinema.show()
			cinema.queue_redraw()
			get_viewport().set_input_as_handled()


func _cinema_tick(delta: float) -> bool:
	if not cinema.busy():
		if mode != Mode.WORLD or world_view.king_exit_time != 0: return false
		if not cinema.play("king_exit"): return false
	var demo := cinema.preview or cinema.selecting
	cinema.advance(delta,Input.is_action_pressed("cancel"))
	if not cinema.busy():
		if demo:
			world_view.paused = false
		elif world_view.king_exit_time >= 0:
			# The close-up already played the roost cue and flight.
			world_view.king_exit_time = BattleView.KingBat.EXIT_DURATION
			_advance_king_exit(0)
		else:
			dialogue_box.set_process(true)
			dialogue_box.show()
	return true


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_fullscreen"):
		toggle_fullscreen()
	if slot_menu.visible:
		slot_menu.handle_input()
		return
	if debug_room.busy():
		return # portal swirl: no input until the warp finishes
	if mode in [Mode.WORLD, Mode.BATTLE] and not GameState.god_mode:
		GameState.play_seconds += delta
	if mode == Mode.WORLD and not GameState.debug_room_active:
		GameState.clock_min = DayNight.advance(GameState.clock_min, delta)
	if _cinema_tick(delta): return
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
		var era:=str(DataStore.get_map(GameState.map_id).get("era",""))
		if era in ["past","future"]:mood=preload("res://scripts/era_render_rules.gd").battle_mood(GameState.map_id,era)
		focus_pos = Vector2.ZERO
	elif mode == Mode.WORLD and world_view.visible and world_view._use_v2_world() and SettingsManager.high_quality():
		use_hd_light = true
		if GameState.map_id == "forest_b":
			mood = "grove"
		elif GameState.map_id == "debug_room":
			mood = "era_cavern" # torch-lit stone room: sun almost off, no beams over the void
		elif GameState.map_id in ["ruins_c", "cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4", "mine_e", "mine_b2", "mine_b3", "mine_depths", "portal_hub", "shrine_f_b2", "shrine_f_b3", "shrine_f_b4"]:
			mood = "ruins"
		else:
			mood = "town"
		# Era-only atmosphere; Present and battle lighting retain their existing policy.
		if str(world_view.map_data.get("era", "")) in ["past", "future"]:
			if GameState.map_id in ["past_cave", "deep_hollow", "hollow_b2", "hollow_b3", "ice_cave"]:
				mood = "era_cavern"
			elif str(world_view.map_data.get("era", "")) == "future" and GameState.map_id != "warming_hut" and not world_view.map_data.get("indoor",false):
				mood = "era_snow"
			elif GameState.map_id == "old_forest":
				mood = "grove"
			elif GameState.map_id in ["past_temple", "past_shrine"]:
				mood = "ruins"
		focus_pos = world_view.last_portal_screen_pos
	lighting_layer.update_state(use_hd_light, delta, focus_pos, mood)
	lighting_layer.set_daylight(world_view.ambient.daylight() if mode == Mode.WORLD and is_instance_valid(world_view.ambient) else 1.0)

	if mode==Mode.WORLD and world_view.king_exit_time>=0:
		_advance_king_exit(delta)
		return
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
