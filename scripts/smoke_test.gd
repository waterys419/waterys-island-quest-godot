extends Node
## Headless end-to-end smoke test for Waterys Island Quest Godot 4.7 slice.
## Covers Title -> Class Select -> Turtle Town -> Waterys -> BIG walk-on pads (no bounce-back) ->
## Mossback Woods -> Vine Gate -> Soggy Mossling battle -> Sparkle clue -> Start menu (Field Magic,
## Equipment slots + before/after preview, Status, Save/Load) -> real SNES assets ->
## Shellstone Ruins (gold chest, Deified Sunder, arrival/finale) -> coat -> Waterys joins ->
## three-foe party battle and Sunder redirect.
## Run: godot --headless --path . res://scenes/smoke_test.tscn

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("SMOKE FAIL: " + msg)


func _drain_dialogue(dlg: DialogueBox, max_steps: int = 80) -> int:
	var steps := 0
	while dlg.active and steps < max_steps:
		dlg.advance()
		steps += 1
	return steps


func _ready() -> void:
	call_deferred("_run_smoke")


func _run_smoke() -> void:
	var tmp_save := "user://smoke_test_save.json"
	var tmp_cfg := "user://smoke_test_settings.cfg"
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))
	GameState.save_path = tmp_save
	SettingsManager.set_config_path(tmp_cfg)
	SettingsManager.reset_defaults()

	var packed: PackedScene = load("res://scenes/main.tscn")
	_assert(packed != null, "main.tscn failed to load")
	if packed == null:
		_finish()
		return

	var main: MainController = packed.instantiate()
	add_child(main)
	await get_tree().process_frame

	# Enumerate map files so adding a dungeon floor cannot silently select the grove.
	var dungeon_count := 0
	for filename in DirAccess.get_files_at("res://data/maps"):
		if not filename.ends_with(".json"):
			continue
		var map_key := filename.trim_suffix(".json")
		var expected := ""
		if map_key.begins_with("cave_d"): expected = "cave"
		elif map_key.begins_with("shrine_f"): expected = "shrine"
		elif map_key.begins_with("mine_"): expected = "mine"
		if expected.is_empty(): continue
		dungeon_count += 1
		var indoor := AssetStore.get_v2_tex("battle/" + expected + "-background.png")
		_assert(indoor != null, map_key + " indoor battle art missing")
		_assert(AssetStore.get_v2_battle_bg_tex(map_key) == indoor, map_key + " must resolve to its indoor battle art")
		_assert(AssetStore.get_battle_dungeon_family(map_key) == expected, map_key + " must have an indoor fallback")
		print("DUNGEON_BACKGROUND_OK ", map_key, " -> ", expected)
	_assert(dungeon_count >= 12, "all King Bat's Grotto, Tortuga Temple and Frostcopper Mine/Depths floors must be checked")

	# 1. Title -> Settings check (staging without prompts while scrolling, explicit Apply + 15s revert, Art Style guard!)
	_assert(main.mode == MainController.Mode.TITLE, "expected TITLE mode on boot")
	main.title_screen.select_option_by_name("SETTINGS")
	_assert(main.settings_menu.active, "Settings should open from Title screen")
	# Scrolling Window Mode / Window Size with Left/Right MUST NOT apply or open confirm prompt!
	main.settings_menu.select_row_by_key("window_mode")
	main.settings_menu.step_adjust(1) # stages borderless
	_assert(SettingsManager.window_mode == "windowed", "Scrolling Window Mode must NOT apply immediately")
	_assert(not main.settings_menu.is_confirm_revert_open(), "Scrolling Window Mode must NOT open keep/revert prompt")
	main.settings_menu.step_adjust(-1) # back to windowed
	main.settings_menu.select_row_by_key("resolution")
	main.settings_menu.step_adjust(1) # stages 1280x720
	main.settings_menu.step_adjust(1) # stages 1536x864
	_assert(SettingsManager.resolution_index == 1, "Scrolling Window Size must NOT apply immediately")
	_assert(not main.settings_menu.is_confirm_revert_open(), "Scrolling Window Size must NOT open keep/revert prompt")
	_assert(main.settings_menu.has_pending_display(), "Staged Window Size should mark display pending")
	# Pressing Confirm on Apply Display applies once and opens ONE 15s Keep/Revert prompt!
	main.settings_menu.select_row_by_key("apply_display")
	main.settings_menu.step_confirm()
	_assert(SettingsManager.resolution_index == 3, "Apply Display should apply staged resolution")
	_assert(main.settings_menu.is_confirm_revert_open(), "Apply Display should open ONE keep/revert prompt")
	_assert(main.settings_menu.get_revert_timer() >= 14.5, "Keep/revert auto-revert timer should be 15s")
	# Cancel reverts cleanly back to previous resolution
	main.settings_menu.step_cancel()
	_assert(not main.settings_menu.is_confirm_revert_open(), "Cancel should close keep/revert prompt")
	_assert(SettingsManager.resolution_index == 1, "Cancelling keep/revert should restore previous resolution")
	# Art Style guard: Left/Right must NOT flip to Classic without explicit Confirm modal!
	main.settings_menu.select_row_by_key("art_style")
	main.settings_menu.step_adjust(1) # stages classic
	_assert(SettingsManager.art_style == "v2", "Scrolling Art Style must NOT switch to Classic immediately")
	main.settings_menu.step_confirm() # opens Art Style confirmation prompt
	_assert(main.settings_menu.is_art_confirm_open() and SettingsManager.art_style == "v2", "Art Style must ask explicit confirmation before switching")
	main.settings_menu.step_cancel() # cancel keeps v2
	_assert(not main.settings_menu.is_art_confirm_open() and SettingsManager.art_style == "v2", "Cancelling Art Style confirmation must stay on Modern Pixel")
	# Immediate non-display settings (scaling, filter, volume)
	main.settings_menu.select_row_by_key("scaling")
	main.settings_menu.step_adjust(1)
	_assert(SettingsManager.scaling_mode == "fit", "Scaling toggle should switch to fit")
	main.settings_menu.select_row_by_key("filter")
	main.settings_menu.step_adjust(1)
	_assert(SettingsManager.pixel_filter == "smooth", "Pixel filter toggle should switch to smooth")
	main.settings_menu.select_row_by_key("music_vol")
	main.settings_menu.step_adjust(-2)
	_assert(SettingsManager.music_volume == 60, "Music volume adjust should update to 60%")
	main.settings_menu.close_settings()
	_assert(not main.settings_menu.active, "Settings should close cleanly")
	# Verify settings.cfg persistence round-trip
	SettingsManager.scaling_mode = "integer"
	SettingsManager.pixel_filter = "sharp"
	SettingsManager.music_volume = 100
	SettingsManager.load_settings()
	_assert(SettingsManager.scaling_mode == "fit" and SettingsManager.pixel_filter == "smooth" and SettingsManager.music_volume == 60,
		"SettingsManager should persist and reload settings.cfg cleanly")
	SettingsManager.reset_defaults()

	main._on_new_game_requested()
	_assert(main.mode == MainController.Mode.CLASS_SELECT, "expected CLASS_SELECT mode")
	main._on_class_chosen(1) # WARRIOR (HP 30, EN 6, ATK 5, DEF 2)
	main.world_view.secret.tick(main.world_view, 5.0)
	while main.dialogue_box.active: main.dialogue_box.advance()
	_assert(main.mode == MainController.Mode.NAME_ENTRY, "name entry follows class selection")
	main._on_hero_name_submitted("") # Class label remains the optional default.
	await get_tree().process_frame
	_assert(main.mode == MainController.Mode.WORLD, "expected WORLD mode after class select")
	_assert(GameState.map_id == "secret_island" and GameState.waterys_joined, "new game starts on the shore")
	_drain_dialogue(main.dialogue_box)
	# Opt into the archived town-start campaign for its original coverage.
	# test_secret_island and test_quest_pull exercise the shipping default.
	GameState.coldmountain_enabled = true
	GameState.new_game(1)
	main.enter_world(GameState.map_id, Vector2(GameState.px, GameState.py))
	_assert(GameState.map_id == "town_a", "expected spawn in town_a")
	_assert(GameState.qstate == 0, "expected qstate == 0 at start")
	_assert(not GameState.dog_shown(), "Coldmountain should not follow before Waterys dialogue")
	_assert("Waterys" in main.start_menu.get_next_goal_text(), "Next: goal should mention Waterys at qstate 0")

	# 1b. "A sturdy tree..." check: Confirm in open grass must NOT trigger look_tree; facing directly against a tree MUST!
	var spawn_hit := main.world_view.try_interact()
	_assert(not spawn_hit and not main.dialogue_box.active, "Confirm at Turtle Town spawn in open grass must NOT trigger 'A sturdy tree'")
	GameState.px = 120.0
	GameState.py = 140.0
	GameState.face = 0
	var open_hit := main.world_view.try_interact()
	_assert(not open_hit and not main.dialogue_box.active, "Confirm in middle of open grass must NOT trigger any look dialogue")
	# Move right up against bottom treeline (rows[27] is 'T' at y=216 -> feet bottom py+15=215 at py=200)
	GameState.px = 120.0
	GameState.py = 200.0
	GameState.face = 1 # facing AWAY (up) -> must NOT fire sturdy tree!
	var away_hit := main.world_view.try_interact()
	_assert(not away_hit and not main.dialogue_box.active, "Facing away from tree must NOT trigger 'A sturdy tree'")
	GameState.face = 0 # facing directly INTO the tree (blocked at <=3px) -> MUST fire sturdy tree!
	var tree_hit := main.world_view.try_interact()
	_assert(tree_hit and main.dialogue_box.active and "sturdy tree" in main.dialogue_box._full_text.to_lower(),
		"Facing directly against a blocking tree should trigger 'A sturdy tree'")
	_drain_dialogue(main.dialogue_box)

	# 1c. Verify indoor Turtle Town Smith, Chest 106, Signpost, and visible overworld X pad all work cleanly
	main.world_view.load_map("smithy",Vector2(120,89))
	GameState.face = 1
	var smith_hit := main.world_view.try_interact()
	_assert(smith_hit and main.dialogue_box.active, "Smith at indoor counter should be interactable")
	_drain_dialogue(main.dialogue_box)
	main.shop_menu.close_shop()
	_drain_dialogue(main.dialogue_box)
	main.world_view.load_map("town_a",Vector2(196,76))
	GameState.face = 1
	var chest_hit := main.world_view.try_interact()
	_assert(chest_hit and main.dialogue_box.active and GameState.chests_open.has(106),
		"Turtle Town chest 106 at open-grass position [25,9] should open cleanly")
	_drain_dialogue(main.dialogue_box)
	GameState.px = 216.0
	GameState.py = 80.0
	GameState.face = 1
	var sign_hit := main.world_view.try_interact()
	_assert(sign_hit and main.dialogue_box.active, "Turtle Town signpost at open-grass position [216,68] should be readable")
	_drain_dialogue(main.dialogue_box)
	# Walk onto source-positioned enlarged Town exit [1, 25, 3, 3].
	GameState.px = 12.0
	GameState.py = 199.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ow_present", "Walking onto Town X enters the island")
	main.world_view.load_map("town_a", Vector2(120, 180))

	# 2. Talk to Waterys in Turtle Town (q59001_a -> b -> c = 17 boxes)
	GameState.px = 96.0
	GameState.py = 76.0
	var interacted := main.world_view.try_interact()
	_assert(interacted and main.dialogue_box.active, "interacting near Waterys should open dialogue")
	var dlg_steps := _drain_dialogue(main.dialogue_box)
	_assert(dlg_steps >= 17, "expected >= 17 dialogue steps for Waterys intro, got %d" % dlg_steps)
	_assert(GameState.qstate == 1, "expected qstate == 1 after Waterys intro")
	_assert(GameState.dog_shown(), "Coldmountain should follow hero after Waterys intro")
	_assert("Turtle Town Woods" in main.start_menu.get_next_goal_text(), "Next: goal should point to Mossback Woods at qstate 1")

	# 3. Start menu: Save + Status + Settings check
	main._on_open_start_menu()
	_assert(main.start_menu.active, "StartMenu should be active")
	main.start_menu.select_main_by_name("Settings")
	_assert(main.settings_menu.active and not main.start_menu.active, "Settings should open from Start menu")
	main.settings_menu.close_settings()
	_assert(main.start_menu.active and not main.settings_menu.active, "Closing Settings from Start menu should return to Start menu")
	var status_txt := main.start_menu.get_status_summary(0)
	_assert("WARRIOR" in status_txt and "HP 30/30" in status_txt and "Second Wind(2)" in status_txt,
		"Status summary missing expected Warrior stats/skills: " + status_txt)
	main.start_menu.select_main_by_name("Save")
	_assert(main.slot_menu.visible, "Save opens the slot picker")
	main.slot_menu.accept()
	_assert(main.slot_menu.confirming and not main.slot_menu.overwrite, "Overwrite defaults to No")
	main.slot_menu.move(1)
	main.slot_menu.accept()
	_assert(main.dialogue_box.active, "Save should show 'Game saved.' dialogue")
	_drain_dialogue(main.dialogue_box)
	_assert(main.start_menu.active, "StartMenu should reopen after Save dialogue")
	main.start_menu.close_menu()
	_assert(GameState.has_save(), "Save file should exist after saving")

	# 4. BIG walk-on transition pad Turtle Town -> Mossback Woods (no Confirm press, arrival latched -> no bounce-back!)
	GameState.px = 238.0
	GameState.py = 96.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "forest_b", "walking onto big east road pad should enter forest_b without Confirm")
	_assert(main.world_view.is_pad_latched("forest_west_road"), "arrival pad in forest_b must be latched")
	main.world_view.check_world_events()
	_assert(GameState.map_id == "forest_b", "latched arrival pad must NOT bounce hero back to town_a")
	# Step clear of west pad, then walk back onto it -> returns to town_a, latched there too
	GameState.px = 40.0
	GameState.py = 76.0
	main.world_view.check_world_events()
	_assert(not main.world_view.is_pad_latched("forest_west_road"), "stepping off west pad should clear latch")
	GameState.px = 8.0
	GameState.py = 76.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "town_a", "walking back onto unlatched west pad should return to town_a")
	_assert(main.world_view.is_pad_latched("town_east_road"), "return arrival on town_east_road must be latched")
	main.world_view.check_world_events()
	_assert(GameState.map_id == "town_a", "latched town_east_road must NOT bounce back to forest_b")
	# Step off and re-enter Mossback Woods for the quest flow
	GameState.px = 200.0
	GameState.py = 100.0
	main.world_view.check_world_events()
	GameState.px = 238.0
	GameState.py = 100.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "forest_b", "re-entering forest_b via big east pad should succeed")
	_assert(not GameState.gate_open, "vine gate should start closed")

	# 4b. Flood-fill reachability proof (GATE CLOSED): east half MUST be unreachable (no diagonal/corner gaps!),
	#     old-save east-of-wall rescue MUST move hero safely back west, and west-side gate interaction MUST reach!
	var closed_reach := _flood_fill_forest(main.world_view, Vector2(8.0, 76.0))
	_assert(not closed_reach.is_empty(), "flood fill from Mossback Woods west spawn must find walkable space")
	var leaked_east := false
	for pt: Vector2i in closed_reach.keys():
		if pt.x >= 120:
			leaked_east = true
			break
	_assert(not leaked_east, "GATE CLOSED flood fill must NEVER reach east of the dividing wall (x >= 120)")
	_assert(_reach_near(closed_reach, Vector2(104.0, 76.0), 8.0), "west side right in front of closed Vine Gate must be reachable")
	_assert(_reach_near(closed_reach, Vector2(16.0, 44.0), 16.0), "Mossback Woods X pad must be reachable while gate is closed")
	_assert(_reach_near(closed_reach, Vector2(32.0, 32.0), 18.0), "Mossback Woods signpost must be reachable while gate is closed")
	_assert(_reach_near(closed_reach, Vector2(36.0, 127.0), 18.0), "Mossback Woods west chest 0 must be reachable while gate is closed")
	_assert(_reach_near(closed_reach, Vector2(92.0, 111.0), 18.0), "Mossback Woods chest 103 must be reachable while gate is closed")
	# Old-save rescue test: hero saved east of wall while gate is closed -> rescued cleanly to west road
	main.world_view.load_map("forest_b", Vector2(180.0, 76.0))
	_assert(GameState.px < 112.0 and main.world_view.can_stand(GameState.px, GameState.py),
		"old save east of closed Vine Gate must be rescued onto walkable west side (got px=%.1f)" % GameState.px)

	# 5. Open the vine gate in Mossback Woods from the west side with Warrior (story flow intact!)
	GameState.px = 104.0
	GameState.py = 76.0
	GameState.face = 3
	_assert(main.world_view.can_stand(GameState.px, GameState.py), "hero must be able to stand right in front of closed gate on west road")
	var gate_hit := main.world_view.try_interact()
	_assert(gate_hit and main.dialogue_box.active, "interacting at vine gate from west side should open class dialogue")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.gate_open, "gate_open should be true after class gate dialogue")

	# 5b. Flood-fill reachability proof (GATE OPEN): east half AND every POI must be reachable from west spawn!
	var open_reach := _flood_fill_forest(main.world_view, Vector2(8.0, 76.0))
	_assert(_reach_near(open_reach, Vector2(124.0, 76.0), 6.0), "open archway doorway on pebble road must be walkable")
	_assert(_reach_near(open_reach, Vector2(8.0, 76.0), 12.0), "west exit must stay reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(236.0, 76.0), 14.0), "east exit (Shellstone Ruins pad) must be reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(16.0, 44.0), 16.0), "Mossback Woods X pad must stay reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(32.0, 32.0), 18.0), "Mossback Woods signpost must stay reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(36.0, 127.0), 18.0), "Chest 0 [5,17] must be reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(220.0, 119.0), 18.0), "Chest 1 [28,16] must be reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(92.0, 111.0), 18.0), "Chest 103 [12,15] must be reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(190.0, 100.0), 16.0), "Quest Mossling [190,100] must be reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(60.0, 127.0), 16.0), "Foe 0 [8,17] must be reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(196.0, 23.0), 16.0), "Foe 1 [25,4] must be reachable when gate is open")
	_assert(_reach_near(open_reach, Vector2(180.0, 151.0), 16.0), "Foe 2 [23,20] must be reachable when gate is open")
	var clue_reachable := false
	for pt: Vector2i in open_reach.keys():
		if pt.x > 200 and pt.y < 100:
			clue_reachable = true
			break
	_assert(clue_reachable, "Mossback Woods clue sparkle trigger zone (x>200, y<100) must be reachable when gate is open")
	_assert(GameState.gate_open, "vine gate should be open after class interaction")
	_assert(main.world_view.can_stand(116.0, 76.0), "opened vine gate tiles should now be walkable")

	# 6. Trigger and win the Quest Mossling battle
	GameState.px = 188.0
	GameState.py = 100.0
	main.world_view.check_world_events()
	_assert(main.mode == MainController.Mode.BATTLE and main.battle_view.active, "approaching quest Mossling should start battle")
	_assert(main.battle_view.enemy_name == "Soggy Mossling", "expected Soggy Mossling enemy")
	var turns := 0
	while main.battle_view.active and turns < 60:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate == "menu":
			main.battle_view.choose_menu_index(0) # Slam (0 EN)
		else:
			main.battle_view.step_confirm()
		turns += 1
	_assert(not main.battle_view.active and main.mode == MainController.Mode.WORLD, "battle should finish back to WORLD")
	_assert(GameState.foe_down, "foe_down should be true after winning quest Mossling battle")
	_assert(GameState.xp >= 5 and GameState.gold >= 13, "victory should award Mossling XP and gold")

	# 7. Field Magic check (out-of-combat heal, EN cost, greyed-out guards)
	var slam_chk := GameState.can_cast_field_skill(0, 4) # Slam = combat only
	_assert(not bool(slam_chk["ok"]), "combat skill Slam must not be castable in field")
	GameState.hp = GameState.max_hp()
	var full_chk := GameState.can_cast_field_skill(0, 7) # Second Wind at full HP
	_assert(not bool(full_chk["ok"]), "Second Wind should be greyed out at full HP")
	GameState.hp = 10
	var en_before := GameState.en
	var cast_res := GameState.cast_field_skill(0, 7, 0) # Second Wind (pow 12 + atk/2, cost 2 EN)
	_assert(bool(cast_res["ok"]), "Second Wind should cast out of combat when injured")
	_assert(GameState.en == en_before - 2, "Second Wind should cost 2 EN")
	_assert(GameState.hp == 10 + 12 + GameState.atk() / 2, "Second Wind should heal exact SNES formula pow + atk/2")
	GameState.en = 1
	var low_en_chk := GameState.can_cast_field_skill(0, 7)
	_assert(not bool(low_en_chk["ok"]), "Second Wind should be greyed out when EN < cost")

	# 8. Equipment slots (9 approved slots from gear.json) + auto-equip + exclusivity + before/after preview
	_assert(DataStore.equipment_slots.size() == 9, "expected 9 approved equipment slots (incl trinket x2, ring x2)")
	_assert(DataStore.gear.size() == 47 and DataStore.gear.has(32) and DataStore.gear.has(33) and DataStore.gear.has(34) and DataStore.gear.has(37) and DataStore.gear.has(108) and DataStore.gear.has(24) and DataStore.gear.has(25) and DataStore.gear.has(28) and DataStore.gear.has(29) and DataStore.gear.has(30) and DataStore.gear.has(31), "expected 47 gear items loaded from res://data/gear.json, got %d" % DataStore.gear.size())
	var def_base := GameState.def_stat()
	GameState.give_gear(7) # Sturdy Boots (shoes, DEF +1) -> auto-equips
	_assert(GameState.get_equipped(0, "shoes") == 7, "Sturdy Boots should auto-equip into shoes slot")
	_assert(GameState.def_stat() == def_base + 1, "Sturdy Boots should grant +1 DEF")
	var unequip_prev := GameState.preview_stats_with_gear(0, "shoes", -1)
	_assert(int(unequip_prev["def_before"]) == def_base + 1 and int(unequip_prev["def_after"]) == def_base,
		"unequip preview should show exact DEF before->after drop")
	GameState.equip_gear(0, "shoes", -1)
	_assert(GameState.def_stat() == def_base, "unequipping Sturdy Boots should reduce DEF back to base")
	GameState.equip_gear(0, "shoes", 7)

	# Weapon strictly-better auto-equip (Trusty Blade +2 -> Old Hero Sword +3)
	var atk_base := GameState.atk()
	GameState.give_gear(0) # Trusty Blade (+2 ATK)
	_assert(GameState.get_equipped(0, "weapon") == 0 and GameState.atk() == atk_base + 2, "Trusty Blade should auto-equip (+2 ATK)")
	var swap_prev := GameState.preview_stats_with_gear(0, "weapon", 0)
	_assert(int(swap_prev["atk_after"]) == int(swap_prev["atk_before"]), "re-equipping same weapon should show 0 delta")
	GameState.give_gear(6) # Old Hero Sword (+3 ATK) -> strictly better, auto-replaces Trusty Blade!
	_assert(GameState.get_equipped(0, "weapon") == 6 and GameState.atk() == atk_base + 3,
		"Old Hero Sword (+3) should auto-replace Trusty Blade (+2) while keeping Trusty Blade owned")
	_assert(GameState.gear_owned.has(0), "old Trusty Blade should remain in inventory")

	# Shield vs Off-hand exclusivity (shared 'offhand' slot): Soggy Mitt (+1 DEF) -> Frost Ward (+2 DEF)
	GameState.equip_gear(0, "offhand", -1) # deterministic even if Quest Mossling dropped Soggy Mitt
	var def_before_oh := GameState.def_stat()
	GameState.give_gear(102) # Soggy Mitt (offhand, DEF +1)
	_assert(GameState.get_equipped(0, "offhand") == 102 and GameState.def_stat() == def_before_oh + 1, "Soggy Mitt should equip in offhand")
	GameState.give_gear(14) # Frost Ward (shield, DEF +2) -> strictly better in same offhand/shield slot
	_assert(GameState.get_equipped(0, "offhand") == 14 and GameState.def_stat() == def_before_oh + 2,
		"Frost Ward (shield) should replace Soggy Mitt (offhand) with no shield+offhand stacking")

	# Dual ring slots (ring_1 + ring_2) & no duplicate-item stacking
	var def_before_rings := GameState.def_stat()
	GameState.give_gear(101) # Pebble Ring (DEF +1) -> ring_1
	GameState.give_gear(22)  # Elder's Charm (DEF +3) -> ring_2
	_assert(GameState.get_equipped(0, "ring_1") == 101 and GameState.get_equipped(0, "ring_2") == 22,
		"two rings should occupy ring_1 and ring_2")
	_assert(GameState.def_stat() == def_before_rings + 4, "both rings should sum (+4 DEF)")
	GameState.equip_gear(0, "ring_2", 101) # move Pebble Ring to ring_2 -> clears ring_1!
	_assert(GameState.get_equipped(0, "ring_1") == -1 and GameState.get_equipped(0, "ring_2") == 101,
		"moving Pebble Ring to ring_2 must clear ring_1 so it cannot double-stack")
	GameState.equip_gear(0, "ring_1", 101)
	GameState.equip_gear(0, "ring_2", 22)

	# 8b. Live StartMenu Equip UI flow: Equip -> Character Pick -> Slot Screen -> Item Pick (Before -> After stats)
	main._on_open_start_menu()
	_assert(main.start_menu.active and main.start_menu.get_mode() == "main", "StartMenu should open in main mode")
	main.start_menu.select_main_by_name("Equip")
	_assert(main.start_menu.get_mode() == "equip_char", "Equip should open character pick screen")
	# Confirm from character pick -> opens 9-slot screen
	main.start_menu.step_confirm()
	_assert(main.start_menu.get_mode() == "equip_slot", "Confirming character in Equip must open slot screen")
	# Pick Weapon slot -> enter item pick -> verify Before -> After preview shows delta
	main.start_menu.select_equip_slot_by_key("weapon")
	main.start_menu.step_confirm()
	_assert(main.start_menu.get_mode() == "equip_pick", "Confirming slot must open item pick screen")
	main.start_menu.select_equip_pick_index(0) # (Unequip) -> ATK drops by 3
	var pick_detail := main.start_menu.get_detail_text()
	_assert("Before -> After:" in pick_detail and "ATK" in pick_detail and "(-3)" in pick_detail,
		"Equip pick screen should show Before -> After ATK delta, got: " + pick_detail)
	# Confirm Unequip -> returns to equip_slot with lower ATK, then re-equip Old Hero Sword
	main.start_menu.step_confirm()
	_assert(main.start_menu.get_mode() == "equip_slot", "Confirming equip pick should return to slot screen")
	_assert(GameState.get_equipped(0, "weapon") == -1, "Weapon should be unequipped after confirming (Unequip)")
	main.start_menu.step_confirm() # re-open weapon pick
	# Select Old Hero Sword (+3 ATK) and verify positive (+3) preview before confirming
	var sword_idx := -1
	for idx in range(main.start_menu._pick_gear_ids.size()):
		if main.start_menu._pick_gear_ids[idx] == 6:
			sword_idx = idx
			break
	_assert(sword_idx >= 1, "Old Hero Sword should appear in Weapon pick list")
	if sword_idx >= 1:
		main.start_menu.select_equip_pick_index(sword_idx)
		var equip_detail := main.start_menu.get_detail_text()
		_assert("Before -> After:" in equip_detail and "(+3)" in equip_detail,
			"Selecting Old Hero Sword should preview (+3) ATK, got: " + equip_detail)
		main.start_menu.step_confirm()
	_assert(GameState.get_equipped(0, "weapon") == 6, "Old Hero Sword should be re-equipped via UI")
	main.start_menu.close_menu()

	# 9. Walk to sparkle clue in Mossback Woods
	GameState.px = 216.0
	GameState.py = 80.0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active, "walking to sparkle clue should trigger grove_clue + stop_grove_obj")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.qstate == 2, "expected qstate == 2 after sparkle clue")
	_assert("Shellstone Ruins" in main.start_menu.get_next_goal_text(), "Next: goal should point to Shellstone Ruins after clue")

	# 10. Save/Load round-trip (including equipped slots!)
	_assert(GameState.save_game(), "save_game should succeed")
	GameState.qstate = 0
	GameState.gate_open = false
	GameState.foe_down = false
	GameState.map_id = "town_a"
	GameState.equip_gear(0, "weapon", -1)
	_assert(GameState.load_game(), "load_game should succeed")
	_assert(GameState.qstate == 2 and GameState.gate_open and GameState.foe_down and GameState.map_id == "forest_b",
		"loaded save should restore qstate=2, gate_open, foe_down, forest_b")
	_assert(GameState.get_equipped(0, "weapon") == 6 and GameState.get_equipped(0, "shoes") == 7,
		"loaded save should restore equipped weapon & shoes")

	# 11. Verify all starting classes & exported SNES assets (including per-file NPC sprites)
	var seen_gates: Dictionary = {}
	for cid in DataStore.classes.size():
		var sid := str(DataStore.get_class_data(cid).get("gate_scene", ""))
		_assert(not DataStore.get_scene(sid).is_empty(), "class %d missing gate scene %s" % [cid, sid])
		seen_gates[sid] = true
	_assert(seen_gates.size() == DataStore.classes.size(), "all classes should have distinct gate scenes")
	_assert(AssetStore.using_external_assets, "expected real exported SNES assets from res://assets/ to be active")
	_assert(AssetStore.has_art_v2, "expected Besty's art-v2 assets to be loaded from res://assets/art_v2/")
	_assert(AssetStore.get_v2_char_frame("hero", 3, 1, true) != null, "expected hero art-v2 walk animation frame")
	_assert(AssetStore.get_v2_tex("objects/house-1.png") != null and AssetStore.get_v2_tex("objects/portal-pad.png") != null,
		"expected Turtle Town art-v2 cottages and portal pad")
	# Verify Mossback Woods art-v2, closed/open vine gate art, all starting classes, Coldmountain, foes, BattleStage, and Art Style switch
	_assert(AssetStore.get_v2_vine_gate_tex(false, 0) != null and AssetStore.get_v2_vine_gate_tex(true, 0) != null,
		"expected Mossback Woods art-v2 closed and open vine gate textures")
	for cls in DataStore.classes:
		_assert(AssetStore.get_v2_char_frame(cls.key, 0, 1, true) != null, "expected walk frames for " + cls.key)
	_assert(AssetStore.get_v2_dog_frame(3, 1, true) != null, "expected art-v2 Coldmountain companion sheet")
	_assert(AssetStore.get_v2_foe_frame("mossling", 0) != null and AssetStore.get_v2_foe_frame("sprout", 0) != null,
		"expected art-v2 Mossback Woods Mossling and Sprout sprites")
	_assert(AssetStore.get_v2_battle_bg_tex() != null and AssetStore.get_v2_battle_foe_frame("mossling", false) != null and AssetStore.get_v2_battle_foe_frame("mossling", true) != null,
		"expected art-v2 Mossback Woods battle background and idle/hit foe sprites")
	_assert(main.world_view._use_v2_world(), "expected Mossback Woods to use art-v2 mode when art_style == v2")
	_assert(main.battle_stage != null, "expected BattleStage node on MainController")
	SettingsManager.art_style = "classic"
	SettingsManager.apply_all()
	_assert(not main.world_view._use_v2_world(), "classic art_style switch should disable v2 rendering")
	SettingsManager.art_style = "v2"
	SettingsManager.apply_all()
	_assert(not DataStore.get_asset_map("town_a").is_empty(), "expected town_a in res://assets/maps.json")
	_assert(not DataStore.get_asset_map("forest_b").is_empty(), "expected forest_b in res://assets/maps.json")
	_assert(AssetStore.get_ui_panel_texture() != null, "expected res://assets/ui/panel.png to load")
	_assert(ResourceLoader.exists("res://assets/sprites/meril_down_0.png") and ResourceLoader.exists("res://assets/sprites/sprout_0.png"),
		"expected per-file SNES NPC and sprout sprites")

	# Verify Audrey's battle music pick: random battle-G.wav or battle-I.wav (never battle.wav or A-F), seamless loop, volume, map resume
	var bg_path := "res://assets/audio/battle-G.wav"
	var bi_path := "res://assets/audio/battle-I.wav"
	_assert(ResourceLoader.exists(bg_path) and ResourceLoader.exists(bi_path),
		"expected battle-G.wav and battle-I.wav in res://assets/audio/")
	_assert(ResourceLoader.exists("res://assets/audio/battle.wav"),
		"expected legacy battle.wav file to remain on disk (unused)")
	var stream_g := load(bg_path)
	var stream_i := load(bi_path)
	_assert(stream_g is AudioStreamWAV and stream_i is AudioStreamWAV,
		"expected battle-G.wav and battle-I.wav to load as AudioStreamWAV")
	if stream_g is AudioStreamWAV and stream_i is AudioStreamWAV:
		_assert(stream_g.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream_i.loop_mode == AudioStreamWAV.LOOP_FORWARD,
			"expected battle-G.wav and battle-I.wav to be imported with seamless LOOP_FORWARD")
	var seen_g := 0
	var seen_i := 0
	var prev_map_song := str(main.world_view.map_data.get("song", "field"))
	AudioManager.play_music(prev_map_song)
	for _k in range(40):
		AudioManager.play_music("battle")
		var picked := AudioManager.get_current_track_path()
		_assert(picked == bg_path or picked == bi_path,
			"regular battle music must always be battle-G.wav or battle-I.wav (got '%s')" % picked)
		if picked == bg_path:
			seen_g += 1
		elif picked == bi_path:
			seen_i += 1
	_assert(seen_g > 0 and seen_i > 0,
		"expected random battle music over 40 battles to pick both G and I (got G=%d I=%d)" % [seen_g, seen_i])
	# Resilient fallback if one or both files are missing
	var only_g: Array[String] = ["res://assets/audio/does-not-exist.wav", bg_path]
	_assert(AudioManager.pick_battle_track_from(only_g) == bg_path,
		"missing one battle track must fall back cleanly to the remaining valid track")
	var none_exist: Array[String] = ["res://assets/audio/missing-1.wav", "res://assets/audio/missing-2.wav"]
	_assert(AudioManager.pick_battle_track_from(none_exist) == "",
		"missing all battle tracks must return empty string without failing")
	# Post-battle map music resume & music volume check
	main._on_battle_ended("win", 255)
	_assert(AudioManager.get_current_song() == prev_map_song and AudioManager.get_current_track_path() == "res://assets/audio/sail_on.ogg",
		"expected previous map music (%s) to resume after battle" % prev_map_song)
	AudioManager.set_music_volume(0)
	_assert(AudioManager._music_player.volume_db <= -79.0, "music volume 0%% should mute player")
	AudioManager.set_music_volume(80)
	_assert(AudioManager._music_player.volume_db > -20.0, "music volume 80%% should restore audible dB")

	# 12. Shellstone Ruins: map registration, hazards, gold chest, Deified Sunder, arrival/finale pads.
	_assert(not DataStore.get_map("ruins_c").is_empty(), "Shellstone Ruins map must be registered")
	GameState.px = 238.0
	GameState.py = 88.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ruins_c", "Mossback Woods east road should enter Shellstone Ruins after the clue")
	_assert(main.world_view.map_w == 46 and main.world_view.map_h == 34, "Shellstone Ruins must be 46x34")
	for west_tx in range(0, 3):
		for west_ty in range(1, 24):
			_assert(not main.world_view._is_ruins_visual_sand(west_tx, west_ty),
				"Shellstone Ruins west entrance (tx=%d, ty=%d) must have no vertical sand/orange strip" % [west_tx, west_ty])
	_assert(main.world_view._is_ruins_visual_sand(12, 10), "Shellstone Ruins central courtyard sand should remain present")
	_assert(AssetStore.get_tile("s", 0, "ruins_c") != null and AssetStore.get_tile("P", 0, "ruins_c") != null,
		"Ruins placeholder sand/pillar tiles must load")
	_assert(int(DataStore.get_enemy("bat").get("hp", 0)) == 11 and int(DataStore.get_enemy("crab").get("hp", 0)) == 18,
		"Ruins bat and crab data must merge into DataStore")

	var gold_before := GameState.gold
	GameState.px = 220.0
	GameState.py = 170.0
	GameState.face = 1
	var gold_hit := main.world_view.try_interact()
	_assert(gold_hit and GameState.chests_open.has(2) and GameState.gold == gold_before + 25,
		"Ruins gold chest must award 25 gold")
	_drain_dialogue(main.dialogue_box)

	GameState.px = 76.0
	GameState.py = 170.0
	GameState.face = 1
	var deified_hit := main.world_view.try_interact()
	_assert(deified_hit and main.dialogue_box.active, "Deified at open-floor [10,21] in Shellstone Ruins must be interactable")
	_drain_dialogue(main.dialogue_box)
	_assert(main.choice_menu.active and not GameState.flags.has("SUNDER"), "Deified must ask before teaching")
	main.choice_menu.choose(1)
	_assert(not GameState.flags.has("SUNDER") and not main.world_view.paused, "Not yet must leave Sunder unlearned")
	main.world_view.try_interact()
	_drain_dialogue(main.dialogue_box)
	main.choice_menu.choose(0)
	_assert(not GameState.flags.has("SUNDER"), "Sunder is awarded after its lesson")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("SUNDER"), "Deified must teach Sunder after Yes")
	_assert(GameState.member_learned_skills(0).has(22), "Hero menu must include Sunder after Deified")
	GameState.px = 76.0
	GameState.py = 170.0
	main.world_view.try_interact()
	_drain_dialogue(main.dialogue_box)

	# Arrival pad (q2) then finale pad (q2 -> q3).
	main.world_view.load_map("ruins_c", Vector2(8, 76))
	GameState.qstate = 2
	GameState.px = 100.0
	GameState.py = 76.0
	main.world_view.check_world_events()
	_assert(not main.dialogue_box.active, "Ruins arrival must wait until the big arrival pad")
	GameState.px = 140.0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active, "Ruins arrival pad must trigger S_RUINS_ARRIVE")
	_drain_dialogue(main.dialogue_box)
	GameState.px = 180.0
	GameState.py = 76.0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active, "Ruins finale pad must trigger S_FINALE")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.qstate == 3, "Finale must advance qstate to 3")

	# 13. Walk back through Ruins -> Mossback Woods -> Turtle Town, turn in, choose coat, Waterys joins.
	GameState.px = 2.0
	GameState.py = 76.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "forest_b", "Ruins west exit must return to Turtle Town Woods")
	main.world_view.load_map("town_a", Vector2(96.0, 76.0))
	GameState.px = 96.0
	GameState.py = 76.0
	var turnin_hit := main.world_view.try_interact()
	_assert(turnin_hit and main.dialogue_box.active, "Waterys turn-in at q3 must open dialogue")
	_drain_dialogue(main.dialogue_box)
	_assert(main._coat_active, "Turn-in must open the three-coat picker")
	main._coat_sel = 2
	main._confirm_coat()
	_assert(GameState.qstate == 4 and GameState.coat == 2, "Coat choice must set qstate 4 and Sunset Gold")
	_drain_dialogue(main.dialogue_box) # end_card -> waterys_join
	_drain_dialogue(main.dialogue_box) # waterys_join -> join action
	_assert(GameState.waterys_joined, "Waterys must join after the end card")
	GameState.coldmountain_enabled = false
	_assert(GameState.active_party_ids() == [0, 1], "Party must include Waterys after joining")
	_assert(GameState.member_hp(1) == GameState.member_max_hp(1) and GameState.member_learned_skills(1).has(16),
		"Waterys must join at full HP with Holy Splash")
	_assert("Snackwreck Beach" in main.start_menu.get_next_goal_text(),
		"After Waterys joins, Next: goal should point to Snackwreck Beach picnic (got: %s)" % main.start_menu.get_next_goal_text())
	_assert(not ("joins the party" in main.start_menu.get_next_goal_text().to_lower()),
		"q4 goal must not say Waterys still has to join after she already joined (got: %s)" % main.start_menu.get_next_goal_text())
	# Standing Waterys NPC in Turtle Town must disappear/stop responding once she joins the party (no duplicate Waterys!)
	GameState.px = 96.0
	GameState.py = 76.0
	_assert(not main.world_view.try_interact(), "Standing Waterys NPC must be hidden once she joins the party")

	# 13b. Out-of-combat Items: target Waterys (Sea Brew & Fizzy Pop), heal party (Picnic Basket), refuse & preserve when full!
	GameState.give_item(1, 3) # Sea Brew (kind 1: HP one ally)
	GameState.give_item(2, 2) # Picnic Basket (kind 2: HP everyone)
	GameState.give_item(3, 2) # Fizzy Pop (kind 3: EN one ally)
	GameState.give_item(4, 1) # Intellect Shell (kind 4: battle only)
	GameState.member_set_hp(0, GameState.member_max_hp(0))
	GameState.member_set_hp(1, 5)
	var tea_before := int(GameState.inv.get(1, 0))
	main._on_open_start_menu()
	main.start_menu.select_main_by_name("Items")
	main.start_menu.select_item_by_id(1)
	main.start_menu.step_confirm() # opens item_target
	_assert(main.start_menu.get_mode() == "item_target", "Sea Brew must open item target picker")
	main.start_menu.select_target_index(1) # Waterys
	main.start_menu.step_confirm()
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.member_hp(1) > 5 and int(GameState.inv.get(1, 0)) == tea_before - 1,
		"Sea Brew targeting Waterys must heal Waterys and consume 1 Sea Brew")
	# Full HP guard: using Sea Brew on full-HP Waterys must NOT consume it!
	GameState.member_set_hp(1, GameState.member_max_hp(1))
	tea_before = int(GameState.inv.get(1, 0))
	main.start_menu.select_main_by_name("Items")
	main.start_menu.select_item_by_id(1)
	main.start_menu.step_confirm()
	main.start_menu.select_target_index(1)
	main.start_menu.step_confirm()
	_assert(int(GameState.inv.get(1, 0)) == tea_before, "Sea Brew on full-HP ally must NOT be consumed")
	# Picnic Basket heals both Hero & Waterys, and is NOT consumed when everyone is full!
	GameState.member_set_hp(0, 6)
	GameState.member_set_hp(1, 6)
	var pic_before := int(GameState.inv.get(2, 0))
	main.start_menu.open_menu()
	main.start_menu.select_main_by_name("Items")
	main.start_menu.select_item_by_id(2)
	main.start_menu.step_confirm()
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.member_hp(0) > 6 and GameState.member_hp(1) > 6 and int(GameState.inv.get(2, 0)) == pic_before - 1,
		"Picnic Basket must heal both Hero and Waterys")
	GameState.member_set_hp(0, GameState.member_max_hp(0))
	GameState.member_set_hp(1, GameState.member_max_hp(1))
	pic_before = int(GameState.inv.get(2, 0))
	main.start_menu.select_main_by_name("Items")
	main.start_menu.select_item_by_id(2)
	main.start_menu.step_confirm()
	_assert(int(GameState.inv.get(2, 0)) == pic_before, "Picnic Basket when everyone is full HP must NOT be consumed")
	# Fizzy Pop restores Waterys EN, and refuses without consuming when EN is full!
	GameState.member_set_en(1, 2)
	var fiz_before := int(GameState.inv.get(3, 0))
	main.start_menu.open_menu()
	main.start_menu.select_main_by_name("Items")
	main.start_menu.select_item_by_id(3)
	main.start_menu.step_confirm()
	main.start_menu.select_target_index(1)
	main.start_menu.step_confirm()
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.member_en(1) > 2 and int(GameState.inv.get(3, 0)) == fiz_before - 1,
		"Fizzy Pop targeting Waterys must restore Waterys EN")
	GameState.member_set_en(1, GameState.member_max_en(1))
	fiz_before = int(GameState.inv.get(3, 0))
	main.start_menu.select_main_by_name("Items")
	main.start_menu.select_item_by_id(3)
	main.start_menu.step_confirm()
	main.start_menu.select_target_index(1)
	main.start_menu.step_confirm()
	_assert(int(GameState.inv.get(3, 0)) == fiz_before, "Fizzy Pop on full-EN ally must NOT be consumed")
	# Sea Shell stays battle-only and is not consumed out of combat
	var shell_before := int(GameState.inv.get(4, 0))
	main.start_menu.open_menu()
	main.start_menu.select_main_by_name("Items")
	main.start_menu.select_item_by_id(4)
	main.start_menu.step_confirm()
	_drain_dialogue(main.dialogue_box)
	_assert(int(GameState.inv.get(4, 0)) == shell_before, "Sea Shell (kind 4) must remain battle-only and not be consumed")
	main.start_menu.close_menu()

	# 13c. Classic mode coat parity & Classic Drazkul sprite checks
	var saved_coat := GameState.coat
	GameState.coat = 0
	var cd0 := AssetStore.get_prop_sprite("dog", 0)
	GameState.coat = 1
	var cd1 := AssetStore.get_prop_sprite("dog", 0)
	GameState.coat = 2
	var cd2 := AssetStore.get_prop_sprite("dog", 0)
	GameState.coat = saved_coat
	_assert(cd0 != null and cd1 != null and cd2 != null and cd0 != cd1 and cd1 != cd2 and cd0 != cd2,
		"Classic dog sprite must swap textures across all 3 coats (Brown/Snowy White/Sunset Gold)")
	var cdr0 := AssetStore.get_classic_drazkul_sprite(0)
	var cdr1 := AssetStore.get_classic_drazkul_sprite(1)
	_assert(cdr0 != null and cdr1 != null and cdr0 != cdr1,
		"Classic mode must provide animated Drazkul sprite for Shellstone Ruins finale")
	var wsum := main.start_menu.get_status_summary(1)
	_assert("Waterys" in wsum and "HP 24/24" in wsum and "Holy Splash(0)" in wsum,
		"Waterys status must show her own HP/skills, got: " + wsum)

	# 14. Save/load preserves coat, flags, and Waterys.
	GameState.flags["KIND_W"] = true
	_assert(GameState.save_game(), "party save should succeed")
	GameState.coat = 0
	GameState.waterys_joined = false
	GameState.flags.clear()
	_assert(GameState.load_game(), "party load should succeed")
	_assert(GameState.coat == 2 and GameState.waterys_joined and GameState.flags.has("SUNDER") and GameState.flags.has("KIND_W"),
		"save/load must preserve coat, Sunder, and Waterys")

	# 15. Three-foe party battle (up to 3 foes, every ally acts, targeting works).
	var xp_before_party := GameState.xp
	main._on_start_battle("bat", 3, Vector2.ZERO, ["bat", "crab", "bat"])
	_assert(AudioManager.get_current_track_path() in AudioManager.BATTLE_MUSIC_FILES, "Ordinary groups keep G/I")
	_assert(main.mode == MainController.Mode.BATTLE and main.battle_view.active, "group battle should start")
	_assert(main.battle_view.party_ids.size() == 2 and main.battle_view.foes.size() == 3,
		"battle must hold two allies and three foes")
	var pturns := 0
	while main.battle_view.active and pturns < 120:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate == "menu":
			main.battle_view.choose_menu_index(0)
		else:
			main.battle_view.step_confirm()
		pturns += 1
	_assert(not main.battle_view.active and main.mode == MainController.Mode.WORLD, "party group battle should finish")
	_assert(GameState.xp > xp_before_party and GameState.foes_dead.has(3), "party victory should award XP and clear the slot")

	# 16. Sunder redirect: cast on a foe, then its 6-turn compulsion is recorded.
	main._on_start_battle("crab", 4, Vector2.ZERO, ["crab"])
	if main.battle_view.bstate == "msg":
		main.battle_view.step_confirm()
	main.battle_view.choose_menu_index(1)
	var sunder_idx := -1
	for i in range(main.battle_view.menu_list.size()):
		if main.battle_view.menu_list[i] == 22:
			sunder_idx = i
			break
	_assert(sunder_idx >= 0, "Sunder must be in the hero battle menu")
	if sunder_idx >= 0:
		main.battle_view.choose_menu_index(sunder_idx)
		_assert(main.battle_view.bstate == "target", "Sunder must ask for a foe target")
		main.battle_view.step_confirm()
		_assert(int(main.battle_view.foes[0].get("sunder_turns", 0)) == 6, "Sunder must mark the foe for 6 turns")
		while main.battle_view.active and pturns < 180:
			if main.battle_view.bstate == "timing":
				main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
			elif main.battle_view.bstate == "menu":
				main.battle_view.choose_menu_index(0)
			else:
				main.battle_view.step_confirm()
			pturns += 1

	# Verify Shellstone Ruins art-v2 integration (terrain variants, feathered sand edge, props, Deified, Drazkul, Waterys battle, bat/crab, 3 dog coats)
	_assert(AssetStore.get_v2_ruins_tile_variant("floor", 0) != null and AssetStore.get_v2_ruins_tile_variant("sand", 1) != null and AssetStore.get_v2_ruins_tile_variant("wall", 2) != null,
		"expected Shellstone Ruins art-v2 terrain variant sheets")
	_assert(AssetStore.get_v2_ruins_sand_edge_tile(6, 0, 0, 0) != null, "expected feathered Shellstone Ruins sand-edge tile")
	_assert(AssetStore.get_v2_tex("ruins/pillar.png") != null and AssetStore.get_v2_tex("ruins/arch.png") != null and AssetStore.get_v2_tex("ruins/altar.png") != null,
		"expected Shellstone Ruins pillar, arch, and altar props")
	_assert(AssetStore.get_v2_char_frame("deified", 0, 1, true) != null, "expected art-v2 Deified walk sheet")
	_assert(AssetStore.get_v2_drazkul_frame(0) != null and AssetStore.get_v2_drazkul_frame(1) != null, "expected art-v2 Drazkul idle/talk frames")
	_assert(AssetStore.get_v2_waterys_battle_frame(false) != null and AssetStore.get_v2_waterys_battle_frame(true) != null,
		"expected art-v2 battle/waterys-ruins.png ready/cast poses")
	_assert(AssetStore.get_v2_battle_bg_tex("ruins_c") != null and AssetStore.get_v2_battle_foe_frame("bat", false) != null and AssetStore.get_v2_battle_foe_frame("crab", true) != null,
		"expected Shellstone Ruins battle background and bat/crab battle sprites")
	_assert(AssetStore.get_v2_foe_frame("bat", 0) != null and AssetStore.get_v2_foe_frame("crab", 0) != null,
		"expected Shellstone Ruins field bat/crab sprites")
	var c0 := AssetStore.get_v2_dog_frame(0, 0, false, 0)
	var c1 := AssetStore.get_v2_dog_frame(0, 0, false, 1)
	var c2 := AssetStore.get_v2_dog_frame(0, 0, false, 2)
	_assert(c0 != null and c1 != null and c2 != null and c0 != c1 and c1 != c2,
		"expected all 3 distinct Coldmountain coat sheets (Brown, Snowy White, Sunset Gold)")

	# Verify spacious Battle Menu layout (no overlap/clipping) across all starting classes (+Sunder = 8 choices),
	# fully-learned Waterys (10 choices with scrolling!), 6+ item list, and 3-foe target list!
	GameState.flags["SUNDER"] = true
	GameState.flags["MEND_W"] = true
	GameState.flags["KIND_W"] = true
	GameState.flags["RECORDS"] = true
	GameState.flags["HRSHADE"] = true
	GameState.flags["WRAITH"] = true
	for cid in DataStore.classes.size():
		GameState.hero_class = cid
		main.battle_view.begin_battle_group(["bat", "crab", "bat"], 99)
		main.battle_view.step_confirm()
		var aud := main.battle_view.get_layout_audit()
		_assert(bool(aud["ok"]) and int(aud["total_choices"]) == 6,
			"class %d battle menu (six commands) must pass zero-overlap layout audit (got %s)" % [cid, str(aud)])
	# Advance to Waterys turn (10 choices -> scroll_down true, scrolling to bottom shows scroll_up true!)
	main.battle_view.choose_menu_index(0) # Hero Slam -> target
	main.battle_view.step_confirm()       # confirm foe 0 -> advances to Waterys!
	if main.battle_view.bstate == "msg":
		main.battle_view.step_confirm()
	main.battle_view.actor_mid = GameState.WATERYS_MEMBER
	main.battle_view.bstate = "menu"
	main.battle_view._build_menu()
	main.battle_view.menu_sel = 0
	main.battle_view._refresh_ui()
	main.battle_view.choose_menu_index(2)
	var w_aud := main.battle_view.get_layout_audit()
	_assert(bool(w_aud["ok"]) and int(w_aud["total_choices"]) >= 6 and bool(w_aud["scroll_down"]),
		"Waterys Magic list must show clean scroll-down indicator with zero overlap (got %s)" % str(w_aud))
	main.battle_view.menu_sel = main.battle_view.menu_list.size() - 1
	main.battle_view._refresh_ui()
	var w_aud2 := main.battle_view.get_layout_audit()
	_assert(bool(w_aud2["ok"]) and bool(w_aud2["scroll_up"]),
		"Scrolling Waterys battle menu to bottom must reveal final spells cleanly (got %s)" % str(w_aud2))
	main.battle_view._cancel_current()
	# Item list & 3-foe target list layout checks
	for iid in range(1, 7):
		GameState.give_item(iid, 2)
	main.battle_view.choose_menu_index(main.battle_view.menu_list.find(BattleView.ITEM_CODE))
	var it_aud := main.battle_view.get_layout_audit()
	_assert(bool(it_aud["ok"]) and int(it_aud["total_choices"]) >= 6,
		"Battle item list with 6+ items must pass zero-overlap layout audit (got %s)" % str(it_aud))
	# Fresh 3-foe battle for clean 3-foe target list audit (all 3 foes alive!)
	main.battle_view.begin_battle_group(["bat", "crab", "bat"], 99)
	main.battle_view.step_confirm()
	main.battle_view.choose_menu_index(0) # single-foe attack -> 3-foe target list
	var tgt_aud := main.battle_view.get_layout_audit()
	_assert(bool(tgt_aud["ok"]) and int(tgt_aud["total_choices"]) == 3,
		"3-foe battle target list must pass zero-overlap layout audit (got %s)" % str(tgt_aud))
	main.battle_view.active = false
	main.battle_view.visible = false

	# 17. Snackwreck Beach Chapter (Slices B, C, D): registration, travel/exits, chests, sign, Gulls boss,
	#     Gamersnacks join (stats/skills/gear/follower), 3-ally party battle, Talk banter, & v3/v4 save compatibility!
	_assert(not DataStore.get_map("coast_g").is_empty(), "Snackwreck Beach map must be registered")
	var cmap := DataStore.get_map("coast_g")
	_assert(int(cmap.get("width", 0)) == 32 and int(cmap.get("height", 0)) == 28, "Snackwreck Beach must be 32x28")
	_assert(str(cmap.get("song", "")) == "field", "Snackwreck Beach song must match SNES FIELD (field)")
	_assert(int(DataStore.get_enemy("gull").get("hp", 0)) == 12 and int(DataStore.get_enemy("captain").get("hp", 0)) == 55,
		"Coast Sky Gull (HP 12) and Gull Captain (HP 55) must load in DataStore")
	# v3 save backward compatibility check (save without gamersnacks_joined or members['2'] loads cleanly!)
	var v3_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(tmp_save))
	if typeof(v3_raw) == TYPE_DICTIONARY:
		var v3_dict: Dictionary = v3_raw
		v3_dict["version"] = 3
		v3_dict.erase("gamersnacks_joined")
		var v3_f := FileAccess.open(tmp_save, FileAccess.WRITE)
		v3_f.store_string(JSON.stringify(v3_dict, "\t"))
		v3_f.close()
		_assert(GameState.load_game() and GameState.waterys_joined and not GameState.gamersnacks_joined,
			"Existing v3 save must still load cleanly with Waterys intact and Gamersnacks false")

	# Turtle Town bottom-left X pad -> Snackwreck Beach (arriving latched on coast_exit_pad, zero bounce-back!)
	main.world_view.load_map("town_a", Vector2(120.0, 180.0))
	GameState.px = 12.0
	GameState.py = 199.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ow_present" and main.world_view.is_pad_latched("ow_town_a"), "Town X must enter Present overworld with Town icon latched")
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ow_present", "Overworld arrival must not bounce back")
	GameState.px = 124.0
	GameState.py = 343.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "coast_g", "Overworld Coast icon must enter Snackwreck Beach")
	_assert(Vector2(GameState.px, GameState.py) == Vector2(28, 95) and main.world_view.can_stand(GameState.px, GameState.py), "Coast arrival must stand safely at source spawn [28,95]; no-bounce is checked next")
	main.world_view.check_world_events()
	_assert(GameState.map_id == "coast_g", "Latched coast_exit_pad must NOT bounce back to Turtle Town")
	_assert(AudioManager.get_current_track_path() == "res://assets/audio/sail_on.ogg",
		"Snackwreck Beach must play field music (sail_on.ogg)")

	# Flood-fill reachability on Snackwreck Beach: sign, both chests, Gamersnacks, Gulls boss, and field foes reachable!
	var coast_reach := _flood_fill_forest(main.world_view, Vector2(16.0, 96.0))
	_assert(_reach_near(coast_reach, Vector2(48.0, 88.0), 18.0), "Snackwreck Beach sign_17 [6,11] must be reachable")
	_assert(_reach_near(coast_reach, Vector2(32.0, 192.0), 18.0), "Snackwreck Beach Chest 3 [4,24] must be reachable")
	_assert(_reach_near(coast_reach, Vector2(64.0, 24.0), 18.0), "Snackwreck Beach Chest 4 [8,3] must be reachable")
	_assert(_reach_near(coast_reach, Vector2(96.0, 104.0), 20.0), "Gamersnacks [12,13] must be reachable")
	_assert(_reach_near(coast_reach, Vector2(120.0, 88.0), 24.0), "Gulls boss [15,11] must be reachable")

	# Step off coast_exit_pad and return to Turtle Town -> arrives latched on town_overworld_pad!
	GameState.px = 48.0
	GameState.py = 96.0
	main.world_view.check_world_events()
	_assert(not main.world_view.is_pad_latched("coast_exit_pad"), "Stepping clear of coast_exit_pad should clear latch")
	GameState.px = 16.0
	GameState.py = 96.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ow_present" and main.world_view.is_pad_latched("ow_coast_g"),
		"Coast exit returns to its latched overworld icon")

	# Return to Snackwreck Beach: test sign_17, Chest 3 (Agility Shell), Chest 4 (15 gold)
	main.world_view.load_map("coast_g", Vector2(48.0, 96.0))
	GameState.px = 48.0
	GameState.py = 92.0
	var csign_hit := main.world_view.try_interact()
	_assert(csign_hit and main.dialogue_box.active and "ambitious gulls" in main.dialogue_box._full_text.to_lower(),
		"Snackwreck Beach sign_17 must display exact Coast sign text")
	_drain_dialogue(main.dialogue_box)

	var agi_before := int(GameState.inv.get(8, 0))
	GameState.px = 28.0
	GameState.py = 196.0
	GameState.face = 1
	var c3_hit := main.world_view.try_interact()
	_assert(c3_hit and GameState.chests_open.has(3) and int(GameState.inv.get(8, 0)) == mini(9, agi_before + 1),
		"Snackwreck Beach Chest 3 [4,24] must award Agility Shell (id 8)")
	_drain_dialogue(main.dialogue_box)

	var cgold_before := GameState.gold
	GameState.px = 60.0
	GameState.py = 30.0
	GameState.face = 1
	var c4_hit := main.world_view.try_interact()
	_assert(c4_hit and GameState.chests_open.has(4) and GameState.gold == cgold_before + 15,
		"Snackwreck Beach Chest 4 [8,3] must award 15 gold")
	_drain_dialogue(main.dialogue_box)

	# Trigger Gulls boss via proximity -> gulls_intro -> no-run 3-foe boss battle (captain + gull + gull)
	GameState.heal_all()
	GameState.px = 112.0
	GameState.py = 88.0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "sky gulls" in main.dialogue_box._full_text.to_lower(),
		"Approaching Coast Gulls boss must trigger gulls_intro scene")
	_drain_dialogue(main.dialogue_box)
	_assert(main.mode == MainController.Mode.BATTLE and main.battle_view.active,
		"Finishing gulls_intro must immediately start the Gulls boss battle")
	_assert(main.battle_view.no_run and main.battle_view.foes.size() == 3 and str(main.battle_view.foes[0]["key"]) == "captain",
		"Gulls boss battle must be no-run with Gull Captain + 2 Sky Gulls")
	# Explicitly verify Gull Captain starts at full 55 HP (never 12!) in both foes[] data and the enemy bars!
	_assert(int(main.battle_view.foes[0]["hp"]) == 55 and int(main.battle_view.foes[0]["max_hp"]) == 55,
		"Gull Captain must start at 55/55 HP (got %d/%d)" % [int(main.battle_view.foes[0]["hp"]), int(main.battle_view.foes[0]["max_hp"])])
	_assert(int(main.battle_view.foes[1]["hp"]) == 12 and int(main.battle_view.foes[2]["hp"]) == 12,
		"Sky Gull A & B must start at 12 HP each")
	var gull_bars := main.battle_view._enemy_bars
	_assert(gull_bars.entries[0].title=="Gull Captain" and gull_bars.entries[0].numbers=="55/55" and gull_bars.entries[1].title=="Sky Gull A" and gull_bars.entries[1].numbers=="12/12",
		"Battle bars must show the captain and escort with their own health")
	var boss_track := AudioManager.get_current_track_path()
	_assert(boss_track == "res://assets/audio/unpaid_god.ogg",
		"Gull Captain and escorts must use the boss track (got '%s')" % boss_track)
	# Verify Run refuses during Gulls boss fight!
	main.battle_view.step_confirm() # intro -> menu
	var run_idx := main.battle_view.menu_list.find(BattleView.RUN_CODE)
	if run_idx >= 0:
		main.battle_view.choose_menu_index(run_idx)
		_assert(main.battle_view.active and "No running" in main.battle_view.msg1,
			"Gulls boss fight must refuse Run")
		main.battle_view.step_confirm()
	# Verify Gull Captain summon behavior (beh == 4) on turn 2 when a gull slot is dead (never touches Captain's 55 HP!)
	main.battle_view.foes[1]["hp"] = 0
	main.battle_view.b_turn = 2
	main.battle_view.enemy_turn_pos = 0
	main.battle_view._enemy_act()
	_assert("whistles" in main.battle_view.msg1.to_lower() and int(main.battle_view.foes[1]["hp"]) == 12,
		"Gull Captain (beh 4) must summon a fresh Sky Gull into a dead slot on turn 2")
	_assert(str(main.battle_view.foes[0]["name"]) == "Gull Captain" and int(main.battle_view.foes[0]["hp"]) == 55 and gull_bars.entries[0].numbers=="55/55" and gull_bars.entries[1].fraction==1.0,
		"Gull Captain summon must keep Gull Captain at 55 HP in data and UI")
	# Win the Gulls boss battle -> sets GULLS flag -> plays gamer_join -> Gamersnacks joins!
	main.battle_view.foes[0]["hp"] = 1
	main.battle_view.foes[1]["hp"] = 0
	main.battle_view.foes[2]["hp"] = 0
	var gturns := 0
	while main.battle_view.active and gturns < 40:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate == "menu":
			main.battle_view.choose_menu_index(0)
		else:
			main.battle_view.step_confirm()
		gturns += 1
	_assert(not main.battle_view.active and GameState.flags.has("GULLS"),
		"Winning Gulls boss fight must set GULLS flag")
	_assert(main.dialogue_box.active and "gamersnacks" in main.dialogue_box._full_text.to_lower(),
		"Winning Gulls boss fight must automatically trigger gamer_join scene")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.gamersnacks_joined and GameState.active_party_ids() == [0, 1, 2],
		"After gamer_join, Gamersnacks must join as party member 2 (party [0, 1, 2])")
	_assert(GameState.member_lv(2) == GameState.lv and GameState.member_hp(2) == GameState.member_max_hp(2),
		"Gamersnacks must join at hero level with full HP")
	var gskills := GameState.member_learned_skills(2)
	_assert(gskills.has(20) and gskills.has(21) and gskills.has(22),
		"Gamersnacks must know Crunchblade (20), Snack Break (21), and Sunder (22) when SUNDER flag is set")
	_assert("Foreman Tuck" in main.start_menu.get_next_goal_text(),
		"After Gamersnacks joins, Next: goal must point to Foreman Tuck (got: %s)" % main.start_menu.get_next_goal_text())
	# Standing Gamersnacks NPC must disappear after joining
	GameState.px = 92.0
	GameState.py = 104.0
	_assert(not main.world_view.try_interact(), "Standing Gamersnacks NPC must be hidden once he joins")

	# Gamersnacks gear (owner=2: Crunch Polish id 3 trinket +2 ATK, Miner's Helm id 4 helmet +2 DEF)
	var gatk0 := GameState.member_atk(2)
	var gdef0 := GameState.member_def(2)
	GameState.give_gear(3) # Crunch Polish (+2 ATK, trinket, member 2)
	GameState.give_gear(4) # Miner's Helm (+2 DEF, helmet, member 2)
	_assert(GameState.get_equipped(2, "trinket_1") == 3 and GameState.member_atk(2) == gatk0 + 2,
		"Crunch Polish must auto-equip onto Gamersnacks trinket_1 (+2 ATK)")
	_assert(GameState.get_equipped(2, "helmet") == 4 and GameState.member_def(2) == gdef0 + 2,
		"Miner's Helm must auto-equip onto Gamersnacks helmet (+2 DEF)")

	# 3-member party battle (Hero + Waterys + Gamersnacks vs 2 Sky Gulls) + layout audit!
	GameState.heal_all()
	main._on_start_battle("gull", 33, Vector2.ZERO, ["gull", "gull"])
	_assert(main.battle_view.party_ids == [0, 1, 2] and main.battle_view.foes.size() == 2,
		"3-ally battle on Snackwreck Beach must hold Hero, Waterys, and Gamersnacks vs 2 Sky Gulls")
	main.battle_view.step_confirm()
	var c_aud := main.battle_view.get_layout_audit()
	_assert(bool(c_aud["ok"]), "3-ally Coast battle menu must pass zero-overlap layout audit (got %s)" % str(c_aud))
	var ct := 0
	while main.battle_view.active and ct < 120:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate == "menu":
			main.battle_view.choose_menu_index(0)
		else:
			main.battle_view.step_confirm()
		ct += 1
	_assert(not main.battle_view.active and main.mode == MainController.Mode.WORLD,
		"3-ally Coast battle must finish cleanly back to WORLD")

	# Talk banter router (Waterys/Gamersnacks alternating + duo_talk on 5th)
	GameState.banter_step = 0
	var b0 := GameState.next_banter_scene()
	var b1 := GameState.next_banter_scene()
	var _b2 := GameState.next_banter_scene()
	var _b3 := GameState.next_banter_scene()
	var b4 := GameState.next_banter_scene()
	_assert(b0 == "wban_0" and b1 == "gban_0" and b4 == "duo_talk",
		"Party Talk banter must cycle Waterys/Gamersnacks and trigger duo_talk every 5th (got %s, %s, %s)" % [b0, b1, b4])

	# Save/load v4 round-trip preserves Gamersnacks, GULLS flag, and Gamersnacks gear!
	_assert(GameState.save_game(), "v4 Coast save should succeed")
	GameState.gamersnacks_joined = false
	GameState.flags.erase("GULLS")
	GameState.equip_gear(2, "trinket_1", -1)
	_assert(GameState.load_game(), "v4 Coast load should succeed")
	_assert(GameState.gamersnacks_joined and GameState.flags.has("GULLS") and GameState.active_party_ids() == [0, 1, 2],
		"v4 load must restore Gamersnacks joined, GULLS flag, and 3-member party")
	_assert(GameState.get_equipped(2, "trinket_1") == 3 and GameState.get_equipped(2, "helmet") == 4,
		"v4 load must restore Gamersnacks equipped gear")
	_assert(AssetStore.get_v2_char_frame("gamer", 0, 1, true) != null and AssetStore.get_v2_foe_frame("gull", 0) != null and AssetStore.get_v2_battle_foe_frame("captain", false) != null,
		"Coast placeholder/v2 sprites for Gamersnacks, Sky Gull, and Gull Captain must load cleanly")

	# 18. Battle stage target arrow (Audrey playtest note Nov 29): foe (1-3 + boss), ally (heals/items), cursor tracking, Modern + Classic!
	var a_foe := AssetStore.get_battle_target_arrow_tex(false, 0)
	var a_ally := AssetStore.get_battle_target_arrow_tex(true, 0)
	_assert(a_foe != null and a_ally != null and a_foe != a_ally and a_foe.get_width() == 16 and a_foe.get_height() == 16,
		"Battle target arrow textures (foe + ally) must load as distinct 16x16 sprites")
	# 1-foe battle arrow check
	GameState.heal_all()
	main._on_start_battle("mossling", 90, Vector2.ZERO, ["mossling"])
	main.battle_view.step_confirm() # intro -> menu
	_assert(main.battle_stage.get_target_arrow_rect().size == Vector2.ZERO and main.battle_view.get_classic_target_arrow_rect().size == Vector2.ZERO,
		"Target arrow must stay hidden while in battle menu")
	main.battle_view.choose_menu_index(0) # single-foe attack -> target
	var solo_v2 := main.battle_stage.get_target_arrow_rect()
	var solo_cl := main.battle_view.get_classic_target_arrow_rect()
	_assert(solo_v2.size == Vector2(32, 32) and solo_cl.size == Vector2(16, 16),
		"1-foe battle must show target arrow on both Modern and Classic stages")
	_assert(absf((solo_v2.position.x + 16.0) - BattleStage.FOE_FEET[0].x) <= 1.0,
		"1-foe Modern arrow must center above foe slot 0")
	# 3-foe Boss battle (Gull Captain + 2 Sky Gulls): arrow tracks cursor across all 3 & adapts to tall boss!
	main.battle_view.begin_battle_group(["captain", "gull", "gull"], 254, "gulls")
	main.battle_view.step_confirm()
	main.battle_view.choose_menu_index(0)
	var b0_v2 := main.battle_stage.get_target_arrow_rect()
	var b0_cl := main.battle_view.get_classic_target_arrow_rect()
	_assert(b0_v2.position.y < solo_v2.position.y,
		"Tall Gull Captain boss arrow (y=%.1f) must hover higher than 64px foe (y=%.1f)" % [b0_v2.position.y, solo_v2.position.y])
	main.battle_view.move_target_cursor(1)
	var b1_v2 := main.battle_stage.get_target_arrow_rect()
	var b1_cl := main.battle_view.get_classic_target_arrow_rect()
	_assert(absf((b1_v2.position.x + 16.0) - main.battle_view.foe_foot(1,false).x) <= 1.0 and b1_cl.position.x > b0_cl.position.x,
		"Moving target cursor to foe 1 must move both Modern and Classic arrows to slot 1")
	main.battle_view.move_target_cursor(1)
	var b2_v2 := main.battle_stage.get_target_arrow_rect()
	var b2_cl := main.battle_view.get_classic_target_arrow_rect()
	_assert(absf((b2_v2.position.x + 16.0) - main.battle_view.foe_foot(2,false).x) <= 1.0 and b2_cl.position.x > b1_cl.position.x,
		"Moving target cursor to foe 2 must move both Modern and Classic arrows to slot 2")
	# Dead slot 0 skip: arrow must jump straight to living slot 1!
	main.battle_view._cancel_current()
	main.battle_view.foes[0]["hp"] = 0
	main.battle_view.choose_menu_index(0)
	var skip_v2 := main.battle_stage.get_target_arrow_rect()
	_assert(absf((skip_v2.position.x + 16.0) - main.battle_view.foe_foot(1,false).x) <= 1.0,
		"When foe 0 is dead, target arrow must point directly over living foe 1")
	# Ally targeting via Item (Sea Brew) across 3-member party [Hero, Waterys, Gamersnacks]!
	GameState.give_item(1, 2)
	main.battle_view._cancel_current()
	main.battle_view.choose_menu_index(main.battle_view.menu_list.find(BattleView.ITEM_CODE))
	main.battle_view.item_sel = main.battle_view.item_ids.find(1)
	main.battle_view.step_confirm() # Sea Brew -> ally target
	_assert(main.battle_view.bstate == "target" and main.battle_view.target_mode == "ally",
		"Sea Brew in battle must enter ally target mode")
	var al0_v2 := main.battle_stage.get_target_arrow_rect()
	var al0_cl := main.battle_view.get_classic_target_arrow_rect()
	_assert(absf((al0_v2.position.x + 16.0) - BattleStage.ALLY_FEET[0].x) <= 1.0 and al0_cl.size == Vector2(16, 16),
		"Ally target arrow must start above Hero (slot 0) in Modern & Classic")
	main.battle_view.move_target_cursor(1)
	var al1_v2 := main.battle_stage.get_target_arrow_rect()
	var al1_cl := main.battle_view.get_classic_target_arrow_rect()
	_assert(absf((al1_v2.position.x + 16.0) - BattleStage.ALLY_FEET[1].x) <= 1.0 and al1_cl.position.x > al0_cl.position.x,
		"Moving ally cursor to Waterys must move Modern & Classic arrows to ally slot 1")
	main.battle_view.move_target_cursor(1)
	var al2_v2 := main.battle_stage.get_target_arrow_rect()
	var al2_cl := main.battle_view.get_classic_target_arrow_rect()
	_assert(absf((al2_v2.position.x + 16.0) - BattleStage.ALLY_FEET[2].x) <= 1.0 and al2_cl.position.x > al1_cl.position.x,
		"Moving ally cursor to Gamersnacks must move Modern & Classic arrows to ally slot 2")
	# Ally targeting via Heal skill (Waterys Tea Time id 17) + cancel hides arrow!
	main.battle_view._cancel_current()
	main.battle_view.actor_mid = GameState.WATERYS_MEMBER
	main.battle_view._show_menu()
	main.battle_view.choose_menu_index(1)
	var tt_idx := main.battle_view.menu_list.find(17)
	_assert(tt_idx >= 0, "Waterys must have Tea Time (17) for ally heal target check")
	if tt_idx >= 0:
		main.battle_view.choose_menu_index(tt_idx)
		_assert(main.battle_view.bstate == "target" and main.battle_view.target_mode == "ally",
			"Tea Time must enter ally target mode")
		_assert(main.battle_stage.get_target_arrow_rect().size == Vector2(32, 32) and main.battle_view.get_classic_target_arrow_rect().size == Vector2(16, 16),
			"Heal spell must show ally target arrow on both Modern and Classic stages")
		main.battle_view._cancel_current()
		_assert(main.battle_stage.get_target_arrow_rect().size == Vector2.ZERO,
			"Canceling out of target mode must hide stage target arrow")
	main.battle_view.active = false
	main.battle_view.visible = false

	# 19. Chapter 2 Part 1: Tuck chain, Brindle Smithy, TravelMenu, King Bat's Grotto Lantern chest,
	#     Frostcopper Mine dark bounce-out / lit entry, Tortuga Temple Akhir + Save Crystal + Warm Ember altar,
	#     Frostcopper Mine Ice Wall block -> melt -> ladder to Depths & back, plus v4 save compatibility!
	for ch2_map in ["cave_d", "shrine_f", "mine_e", "mine_depths", "portal_hub"]:
		_assert(not DataStore.get_map(ch2_map).is_empty(), "Chapter 2 map %s must be registered" % ch2_map)
	GameState.flags.erase("TUCK")
	GameState.flags.erase("LANTERN")
	GameState.flags.erase("MINE_LIT")
	GameState.flags.erase("EMBER")
	GameState.flags.erase("MELTED")
	GameState.flags.erase("WARDEN")
	GameState.flags.erase("FOREMAN")
	GameState.flags.erase("PORTAL")
	GameState.flags.erase("MEND_W")
	GameState.flags.erase("KIND_W")
	GameState.flags.erase("KIND_H")
	GameState.chests_open.erase(5)
	GameState.chests_open.erase(6)
	GameState.chests_open.erase(7)
	GameState.chests_open.erase(8)
	GameState.chests_open.erase(9)
	GameState.chests_open.erase(10)
	GameState.chests_open.erase(11)
	GameState.chests_open.erase(12)
	GameState.chests_open.erase(13)

	# 19a. Talk to Foreman Tuck in Turtle Town -> sets TUCK flag & updates goal to Lantern in King Bat's Grotto
	main.enter_world("town_a", Vector2(156.0, 96.0))
	GameState.face = 1
	_assert(main.world_view.try_interact() and main.dialogue_box.active and "foreman of" in main.dialogue_box._full_text.to_lower(),
		"Talking to Foreman Tuck in Turtle Town must play tuck_intro")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("TUCK"), "Finishing tuck_intro must set TUCK flag")
	_assert("lantern" in main.start_menu.get_next_goal_text().to_lower() and "king bat's grotto" in main.start_menu.get_next_goal_text().to_lower(),
		"After Tuck intro, goal must point to King Bat's Grotto lantern (got: %s)" % main.start_menu.get_next_goal_text())

	# 19b. Brindle's Smithy shop: open, poor check, buy gear, owned check, close -> smith_bye
	main.world_view.load_map("smithy",Vector2(120,89))
	GameState.face = 1
	_assert(main.world_view.try_interact() and main.dialogue_box.active and "brindle" in main.dialogue_box._full_text.to_lower(),
		"Talking to Brindle must play smith_hello")
	_drain_dialogue(main.dialogue_box)
	_assert(main.shop_menu.active and main.shop_menu.shop_id == "brindle" and main.shop_menu.stock_ids.size() >= 6,
		"After smith_hello, Brindle Smithy shop must open with Present gear stock")
	var shop_gid: int = main.shop_menu.stock_ids[0]
	GameState.gear_owned.erase(shop_gid)
	var shop_price := int(DataStore.get_gear(shop_gid).get("price", 10))
	GameState.gold = 0
	main.shop_menu.select_index(0)
	var poor_res := main.shop_menu.buy_selected()
	_assert(not bool(poor_res["ok"]) and str(poor_res["reason"]) == "poor",
		"Brindle shop must reject purchase when gold is too low")
	GameState.gold = shop_price + 25
	var buy_res := main.shop_menu.buy_selected()
	_assert(bool(buy_res["ok"]) and GameState.gear_owned.has(shop_gid) and GameState.gold == 25,
		"Brindle shop purchase must deduct gold and grant owned gear")
	var dup_res := main.shop_menu.buy_selected()
	_assert(not bool(dup_res["ok"]) and str(dup_res["reason"]) == "owned",
		"Brindle shop must block re-buying already owned gear")
	main.shop_menu.close_shop()
	_assert(main.dialogue_box.active and "bored" in main.dialogue_box._full_text.to_lower(),
		"Closing Brindle shop must play smith_bye")
	_drain_dialogue(main.dialogue_box)

	main.world_view.load_map("town_a",Vector2(172,31))
	# 19c. Turtle Town X waystone pad opens TravelMenu once Gamersnacks/Tuck active -> Frostcopper Mine dark bounce-out!
	GameState.px = 12.0
	GameState.py = 199.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ow_present" and not main.travel_menu.active, "Town X must open the walkable island, not a travel menu")
	GameState.px = 404.0
	GameState.py = 103.0
	main.world_view.check_world_events()
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "pitch dark" in main.dialogue_box._full_text.to_lower(),
		"Entering Frostcopper Mine without Tuck's Lantern must play mine_dark")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.map_id == "ow_present" and main.world_view.is_pad_latched("ow_mine_e") and not GameState.flags.has("MINE_LIT"),
		"Dark Mine returns safely to its latched overworld icon")

	# 19d. The expanded King Bat's Grotto's final floor retains the original Lantern reward.
	main.world_view.load_map("cave_d_b4", Vector2(488,35))
	GameState.px = 488.0
	GameState.py = 35.0
	GameState.face = 1
	_assert(main.world_view.try_interact() and GameState.chests_open.has(5) and GameState.flags.has("LANTERN"),
		"Opening King Bat's Grotto Chest 5 must grant Tuck's Lantern (LANTERN flag)")
	_drain_dialogue(main.dialogue_box)
	_assert("ember" in main.start_menu.get_next_goal_text().to_lower(), "Lantern goal must still advance to Ember")

	# 19e. Tortuga Temple: Akhir heals & teaches Mend/Kind Light, Save Crystal saves, Warm Ember altar grants EMBER!
	main.world_view.load_map("shrine_f", Vector2(32.0, 96.0))
	GameState.hp = 1
	GameState.px = 36.0
	GameState.py = 76.0
	GameState.face = 1
	_assert(main.world_view.try_interact(), "Akhir must be interactable")
	_drain_dialogue(main.dialogue_box)
	_assert(main.choice_menu.active and GameState.hp == 1 and not GameState.flags.has("MEND_W"), "Akhir greeting must not heal or teach automatically")
	main.choice_menu.choose(0)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.hp == GameState.max_hp() and not GameState.flags.has("MEND_W"), "Heal choice must only heal")
	main.world_view.try_interact()
	main.choice_menu.choose(1)
	main.choice_menu.choose(0)
	_assert(not GameState.flags.has("MEND_W"), "Mend requires completing its lesson")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("MEND_W"), "Mend choice teaches Waterys")
	main.world_view.try_interact()
	main.choice_menu.choose(1)
	main.choice_menu.choose(1)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("KIND_W"), "Kind Light choice teaches eligible members")
	for wisdom in range(13):
		main.world_view.try_interact()
		main.choice_menu.choose(2)
		# Finish the introduction; the source quote must follow, wrapping at twelve.
		main.dialogue_box.advance()
		main.dialogue_box.advance()
		_assert(main.dialogue_box._boxes == DataStore.get_scene("akhir_w%d" % (wisdom % 12)), "Akhir wisdom must rotate all twelve source passages")
		_drain_dialogue(main.dialogue_box)
	# Save Crystal at [5, 17]
	GameState.px = 36.0
	GameState.py = 140.0
	GameState.face = 1
	_assert(main.world_view.try_interact() and main.dialogue_box.active and "warm glow" in main.dialogue_box._full_text.to_lower(),
		"Tortuga Temple Save Crystal must save and play crystal_saved")
	_drain_dialogue(main.dialogue_box)
	# Altar on the expanded sanctum: original WARDEN/EMBER behavior.
	main.world_view.load_map("shrine_f_b4", Vector2(464,76))
	GameState.px = 464.0
	GameState.py = 76.0
	GameState.face = 1
	_assert(main.world_view.try_interact() and not GameState.flags.has("EMBER"),
		"Tortuga Temple altar before Warden defeated must not award EMBER")
	_drain_dialogue(main.dialogue_box)
	GameState.flags["WARDEN"] = true
	_assert(main.world_view.try_interact() and main.dialogue_box.active and "toasty" in main.dialogue_box._full_text.to_lower(),
		"Tortuga Temple altar after WARDEN must play altar_ember")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("EMBER"), "Finishing altar_ember must set EMBER flag")
	_assert("frostcopper mine" in main.start_menu.get_next_goal_text().to_lower(),
		"After LANTERN + EMBER, goal must point to Frostcopper Mine (got: %s)" % main.start_menu.get_next_goal_text())

	# 19f. Frostcopper Mine with Lantern -> mine_lit sets MINE_LIT; Ice Wall blocks before MELTED -> melts with EMBER -> ladder to Depths & back!
	main.world_view.load_map("mine_e", Vector2(32.0, 96.0))
	main.world_view.check_world_events()
	_assert(GameState.flags.has("MINE_LIT") and main.dialogue_box.active and "freezing" in main.dialogue_box._full_text.to_lower(),
		"Entering Frostcopper Mine with Lantern must set MINE_LIT and play mine_lit")
	_drain_dialogue(main.dialogue_box)
	var mine_blocked := _flood_fill_forest(main.world_view, Vector2(32.0, 96.0))
	_assert(not _reach_near(mine_blocked, Vector2(124.0, 32.0), 16.0),
		"Frostcopper Mine Ice Wall must completely block north ladder room before MELTED")
	# Interact with Ice Wall (tile [16, 10]) while holding EMBER -> melts!
	GameState.px = 124.0
	GameState.py = 80.0
	GameState.face = 1
	_assert(main.world_view.try_interact() and main.dialogue_box.active and "hiss" in main.dialogue_box._full_text.to_lower(),
		"Facing Frostcopper Mine Ice Wall with Warm Ember must play icewall_melt")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("MELTED"), "Finishing icewall_melt must set MELTED flag")
	var mine_open := _flood_fill_forest(main.world_view, Vector2(32.0, 96.0))
	_assert(_reach_near(mine_open, Vector2(124.0, 32.0), 16.0),
		"After melting Ice Wall, north ladder room in Frostcopper Mine must be reachable")
	# Expanded Mine: the original gate leads through pump and rail floors.
	GameState.px = 476.0
	GameState.py = 375.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "mine_e" and main.battle_view.active and main.battle_view.enemy_slot == 3209,
		"Frostcopper descent must start the ladder guard fight")
	if main.battle_view.active:
		main.battle_view.win_step = 1
		main.battle_view._advance_win()
	_assert(GameState.flags.has("MINE_GUARD_0"), "Frostcopper ladder victory persists")
	main.world_view.check_world_events()
	_assert(GameState.map_id == "mine_b2" and main.world_view.is_pad_latched("mine_1_up"),
		"Frostcopper Mine descends to pump galleries with a latched return")
	GameState.px = 100.0
	GameState.py = 55.0
	main.world_view.check_world_events()
	GameState.px = 60.0
	GameState.py = 55.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "mine_e" and main.world_view.is_pad_latched("mine_depths_ladder"),
		"Pump galleries return to Frostcopper Mine without bouncing")

	# Verify placeholder/v2 textures & Chapter 2 terrain drop-in tile hooks load cleanly (with fallback!)
	var akhir_f := AssetStore.get_v2_char_frame("akhir", 0, 1, true)
	var smith_f := AssetStore.get_v2_char_frame("smith", 0, 1, true)
	_assert(AssetStore.get_v2_ice_wall_tex() != null and AssetStore.get_v2_ladder_tex() != null and AssetStore.get_v2_save_crystal_tex(0) != null and akhir_f != null and smith_f != null,
		"Chapter 2 v2/placeholder textures (ice wall, ladder, save crystal, Akhir, Brindle) must load cleanly")
	_assert(akhir_f.get_width() == 48 and akhir_f.get_height() == 64 and smith_f.get_width() == 48 and smith_f.get_height() == 64,
		"Akhir & Brindle get_v2_char_frame must return a single 48x64 cell, never the full 144x256 sheet (got akhir=%dx%d smith=%dx%d)" % [akhir_f.get_width(), akhir_f.get_height(), smith_f.get_width(), smith_f.get_height()])
	# Explicitly verify 144x256 (3x4) atlas slicing for both akhir & smith (multi=true)
	var dummy_sheet := ImageTexture.create_from_image(Image.create(144, 256, false, Image.FORMAT_RGBA8))
	for role_pair in [["akhir", "characters/akhir.png"], ["smith", "characters/smith.png"]]:
		var rname := str(role_pair[0])
		var rfile := str(role_pair[1])
		var v2k := "v2:" + rfile
		var had_old: bool = AssetStore._cache.has(v2k)
		var old_val: Variant = AssetStore._cache.get(v2k, null)
		AssetStore._cache[v2k] = dummy_sheet
		AssetStore._cache.erase("v2_char:%s:3:2" % rfile)
		var sliced := AssetStore.get_v2_char_frame(rname, 1, 2, true)
		_assert(sliced != null and sliced is AtlasTexture and sliced.get_width() == 48 and sliced.get_height() == 64 and (sliced as AtlasTexture).region == Rect2(96, 192, 48, 64),
			"%s 144x256 sheet must slice to 48x64 AtlasTexture at (96,192) (got %s)" % [rname, str(sliced)])
		AssetStore._cache.erase("v2_char:%s:3:2" % rfile)
		if had_old:
			AssetStore._cache[v2k] = old_val
		else:
			AssetStore._cache.erase(v2k)
	for z in ["cave_d", "mine_e", "mine_depths", "shrine_f", "portal_hub"]:
		var ft := AssetStore.get_v2_ch2_tile_variant(z, "floor", 1)
		var wt := AssetStore.get_v2_ch2_tile_variant(z, "wall", 2)
		_assert(ft.get("tex", null) != null and wt.get("tex", null) != null,
			"Chapter 2 terrain tile loader must resolve floor & wall variants for %s" % z)
	_assert(AssetStore.get_v2_zone_pillar_tex("shrine_f") != null and AssetStore.get_v2_shrine_altar_tex(true) != null and AssetStore.get_v2_hub_era_pad_tex(0) != null,
		"Chapter 2 zone pillar, Shrine altar, and Hub era pad loaders must resolve cleanly")

	# 20. Chapter 2 Part 2: King Bat, Shade Warden, Drill Foreman (180 HP, exact 4-turn beh 5 AI),
	#     Turtle Town Portal Door -> Time Portal Hub -> return to Turtle Town, & full save/load round-trip!
	_assert(int(DataStore.get_enemy("kingbat").get("hp", 0)) == 100 and int(DataStore.get_enemy("warden").get("hp", 0)) == 85 and int(DataStore.get_enemy("foreman").get("hp", 0)) == 180,
		"Boss stats: expanded King Bat's Grotto King Bat 100; other bosses unchanged")
	GameState.flags.erase("KINGBAT")
	GameState.flags.erase("WARDEN")
	GameState.flags.erase("FOREMAN")
	GameState.flags.erase("PORTAL")

	# 20a. King Bat in King Bat's Grotto ([16, 10]) -> kingbat_intro -> ["kingbat", "bat"] no-run -> KINGBAT + kingbat_after
	GameState.heal_all()
	main.world_view.load_map("cave_d_b4", Vector2(488.0, 83.0))
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "huge bat" in main.dialogue_box._full_text.to_lower(),
		"Approaching King Bat in King Bat's Grotto must trigger kingbat_intro")
	_drain_dialogue(main.dialogue_box)
	_assert(main.mode == MainController.Mode.BATTLE and main.battle_view.active and main.battle_view.no_run,
		"King Bat intro must start a no-run boss fight")
	_assert(AudioManager.get_current_track_path() == "res://assets/audio/unpaid_god.ogg", "King Bat uses the boss song")
	_assert(main.battle_view.foes.size() == 2 and str(main.battle_view.foes[0]["key"]) == "kingbat" and int(main.battle_view.foes[0]["hp"]) == 100,
		"King Bat fight must spawn King Bat (100 HP) + Grumpy Bat")
	main.battle_view.foes[0]["hp"] = 1
	main.battle_view.foes[1]["hp"] = 0
	var kturns := 0
	while main.battle_view.active and kturns < 30:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate == "menu":
			main.battle_view.choose_menu_index(0)
		else:
			main.battle_view.step_confirm()
		kturns += 1
	_assert(not main.battle_view.active and GameState.flags.has("KINGBAT"),
		"Winning King Bat fight must set KINGBAT flag")
	_assert(main.dialogue_box.active and "flaps away" in main.dialogue_box._full_text.to_lower(),
		"Winning King Bat fight must play kingbat_after")
	_drain_dialogue(main.dialogue_box)

	_assert(main.world_view.king_exit_time==0 and main.world_view.paused,"Speech starts King Bat's exit")
	main.dialogue_box.advance()
	main._advance_king_exit(0.5)
	_assert(main.world_view.paused and not main.battle_view.active,"Bat flight blocks movement")
	main._advance_king_exit(2.0)
	_assert(not main.world_view.paused and main.world_view.king_exit_time<0 and GameState.flags.has("KINGBAT"),"King Bat flies off and returns control")

	# 20b. Shade Warden in Tortuga Temple ([16, 12]) -> warden_intro -> ["warden", "wisp"] -> beh 7 summon + drain -> WARDEN + warden_after
	GameState.heal_all()
	main.world_view.load_map("shrine_f_b4", Vector2(476.0, 108.0))
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "candles go out" in main.dialogue_box._full_text.to_lower(),
		"Approaching Shade Warden in Tortuga Temple must trigger warden_intro")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.active and main.battle_view.no_run and int(main.battle_view.foes[0]["hp"]) == 85,
		"Shade Warden fight must start no-run at 85 HP")
	main.battle_view.step_confirm() # intro -> menu
	# Test beh 7 summon Candle Wisp on turn 2 when slot 1 is dead
	main.battle_view.foes[1]["hp"] = 0
	main.battle_view.b_turn = 2
	main.battle_view.enemy_turn_pos = 0
	main.battle_view._enemy_act()
	_assert("wisp" in main.battle_view.msg1.to_lower() and int(main.battle_view.foes[1]["hp"]) == 12,
		"Shade Warden (beh 7) must summon a Candle Wisp into a dead slot on turn 2")
	main.battle_view.foes[0]["hp"] = 1
	main.battle_view.foes[1]["hp"] = 0
	var wturns := 0
	while main.battle_view.active and wturns < 30:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate == "menu":
			main.battle_view.choose_menu_index(0)
		else:
			main.battle_view.step_confirm()
		wturns += 1
	_assert(not main.battle_view.active and GameState.flags.has("WARDEN"),
		"Winning Shade Warden fight must set WARDEN flag")
	_assert(main.dialogue_box.active and "candles light up" in main.dialogue_box._full_text.to_lower(),
		"Winning Shade Warden fight must play warden_after")
	_drain_dialogue(main.dialogue_box)

	# 20c. Turtle Town Portal Door locked before FOREMAN -> plays portal_closed!
	main.world_view.load_map("town_a", Vector2(160.0, 168.0))
	GameState.px = 224.0
	GameState.py = 168.0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "shut tight" in main.dialogue_box._full_text.to_lower(),
		"Turtle Town portal pad before FOREMAN must play portal_closed")
	_drain_dialogue(main.dialogue_box)

	# 20d. Drill Foreman in Frostcopper Depths ([20, 14]) -> 180 HP, exact 4-turn beh 5 AI, FOREMAN + foreman_after!
	GameState.heal_all()
	main.world_view.load_map("mine_depths", Vector2(148.0, 104.0))
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "drills" in main.dialogue_box._full_text.to_lower(),
		"Approaching Drill Foreman in Frostcopper Depths must trigger foreman_intro")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.active and main.battle_view.no_run and main.battle_view.foes.size() == 1,
		"Drill Foreman battle must be no-run solo start")
	_assert(int(main.battle_view.foes[0]["hp"]) == 180 and int(main.battle_view.foes[0]["atk"]) == 9 and int(main.battle_view.foes[0]["def"]) == 3,
		"Drill Foreman stats must be HP 180 / ATK 9 / DEF 3")
	main.battle_view.step_confirm() # intro -> menu
	# Test target arrow over big boss Drill Foreman (Modern + Classic)
	main.battle_view.choose_menu_index(0)
	_assert(main.battle_stage.get_target_arrow_rect().size == Vector2(32, 32) and main.battle_view.get_classic_target_arrow_rect().size == Vector2(16, 16),
		"Target arrow must appear cleanly above Drill Foreman in Modern & Classic")
	main.battle_view._cancel_current()
	# Test all 4 turns of Drill Foreman's exact beh 5 pattern!
	main.battle_view.enemy_turn_pos = 0
	main.battle_view.b_turn = 0
	main.battle_view._enemy_act()
	_assert("drill" in main.battle_view.msg1.to_lower(),
		"Drill Foreman turn 0 (beh 5) must execute Drill! (got: %s)" % main.battle_view.msg1)
	main.battle_view.b_turn = 1
	main.battle_view._enemy_act()
	_assert("winds up" in main.battle_view.msg1.to_lower() and "guard now" in main.battle_view.msg2.to_lower(),
		"Drill Foreman turn 1 (beh 5) must wind up with '(Guard now!)' warning")
	GameState.heal_all()
	var hp_before_mega := GameState.hp
	main.battle_view.b_turn = 2
	main.battle_view._enemy_act()
	_assert("mega drill" in main.battle_view.msg1.to_lower() and GameState.hp < hp_before_mega,
		"Drill Foreman turn 2 (beh 5) must execute MEGA DRILL! hitting all party members")
	main.battle_view.b_turn = 3
	main.battle_view._enemy_act()
	_assert("drone" in main.battle_view.msg1.to_lower() and main.battle_view.foes.size() >= 2 and str(main.battle_view.foes[1]["key"]) == "drone",
		"Drill Foreman turn 3 (beh 5) must deploy a Frost Drone")
	# Win Drill Foreman fight -> FOREMAN flag + foreman_after (Snowstorm memo) + goal = portal door open!
	GameState.heal_all()
	main.battle_view.foes[0]["hp"] = 1
	if main.battle_view.foes.size() > 1:
		main.battle_view.foes[1]["hp"] = 0
	var fturns := 0
	while main.battle_view.active and fturns < 40:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate == "menu":
			main.battle_view.choose_menu_index(0)
		else:
			main.battle_view.step_confirm()
		fturns += 1
	_assert(not main.battle_view.active and GameState.flags.has("FOREMAN"),
		"Winning Drill Foreman fight must set FOREMAN flag")
	_assert(main.dialogue_box.active and "tips over" in main.dialogue_box._full_text.to_lower(),
		"Winning Drill Foreman fight must play foreman_after (Snowstorm memo)")
	_drain_dialogue(main.dialogue_box)
	_assert("portal door" in main.start_menu.get_next_goal_text().to_lower(),
		"After FOREMAN, goal must announce Turtle Town portal door is open (got: %s)" % main.start_menu.get_next_goal_text())

	# 20e. Turtle Town Portal Door opens -> portal_open -> sets PORTAL -> enters portal_hub -> returns cleanly to Turtle Town!
	main.world_view.load_map("town_a", Vector2(160.0, 168.0))
	GameState.px = 224.0
	GameState.py = 168.0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "swings open" in main.dialogue_box._full_text.to_lower(),
		"Stepping on Turtle Town portal door after FOREMAN must play portal_open")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("PORTAL") and GameState.map_id == "portal_hub" and Vector2(GameState.px,GameState.py)==Vector2(28,95),
		"Finishing portal_open must set PORTAL flag and enter Time Portal Hub")
	# Step onto Past pad -> portal_era_wip; step onto Present pad b -> Turtle Town!
	GameState.px = 64.0
	GameState.py = 80.0
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_past" and main.world_view.is_pad_latched("past_icon_7"),"Past hub pad enters actual Past island latched")
	main.world_view.check_world_events()
	_drain_dialogue(main.dialogue_box)
	GameState.px=240;GameState.py=319
	main.world_view.check_world_events()
	GameState.px=268;GameState.py=319
	main.world_view.check_world_events()
	_assert(GameState.map_id=="portal_hub","Past time gate returns to hub")
	GameState.px = 128.0
	GameState.py = 80.0
	main.world_view.check_world_events()
	_assert(GameState.map_id == "town_a" and main.world_view.is_pad_latched("town_portal_pad"),
		"Present pad in Time Portal Hub must return cleanly to Turtle Town latched on portal pad")

	# 20f. Full Chapter 2 save/load round-trip preserves all Tuck/Boss/Portal flags!
	_assert(GameState.save_game(), "Chapter 2 full save should succeed")
	for fcheck in ["TUCK", "LANTERN", "MINE_LIT", "EMBER", "MELTED", "KINGBAT", "WARDEN", "FOREMAN", "PORTAL"]:
		GameState.flags.erase(fcheck)
	_assert(GameState.load_game(), "Chapter 2 full load should succeed")
	for fcheck in ["TUCK", "LANTERN", "MINE_LIT", "EMBER", "MELTED", "KINGBAT", "WARDEN", "FOREMAN", "PORTAL"]:
		_assert(GameState.flags.has(fcheck), "Chapter 2 save/load must preserve flag %s" % fcheck)


	main.world_view.load_map("ow_present", Vector2(188, 231))
	var island_reach := _flood_fill_forest(main.world_view, Vector2(188, 231))
	for island_pad in main.world_view.map_data.get("pads", []):
		var reachable := false
		for point: Vector2i in island_reach:
			if Rect2(point.x + 4, point.y + 10, 8, 6).intersects(main.world_view._pad_rect_px(island_pad)):
				reachable = true
				break
		_assert(reachable, "Present overworld icon must be reachable: " + str(island_pad.id))
		var dest := DataStore.get_map(str(island_pad.target))
		main.world_view.load_map(str(island_pad.target), Vector2(island_pad.spawn_px[0], island_pad.spawn_px[1]))
		_assert(main.world_view.can_stand(GameState.px, GameState.py), "Island destination spawn must be safe: " + str(island_pad.target))
		main.world_view.load_map("ow_present", Vector2(188, 231))

	# Already-open Town portal uses the same exact source arrival as its first opening.
	main.world_view.load_map("town_a",Vector2(200,159))
	GameState.px=220; GameState.py=159
	main.world_view.check_world_events()
	_assert(GameState.map_id=="portal_hub" and Vector2(GameState.px,GameState.py)==Vector2(28,95), "Repeat portal entry uses source hub spawn")
	# Old Mine save at the relocated crystal must recover before control returns.
	main.world_view.load_map("mine_e", Vector2(44,79))
	_assert(Vector2(GameState.px,GameState.py)==Vector2(28,95) and main.world_view.can_stand(GameState.px,GameState.py), "Old crystal-overlap save recovers to safe Mine spawn")
	GameState.px=44; GameState.py=79
	_assert(GameState.save_game() and GameState.load_game(), "Crystal-overlap save reloads")
	main.enter_world(GameState.map_id,Vector2(GameState.px,GameState.py))
	_assert(Vector2(GameState.px,GameState.py)==Vector2(28,95), "Continue entry rescues old crystal-overlap save")
	main.world_view._step_x(2.0,false)
	_assert(GameState.px>28, "Recovered Mine save can move normally")
	var was_melted := GameState.flags.has("MELTED")
	GameState.flags.erase("MELTED")
	var before_recovery := GameState.flags.duplicate()
	for old_pos in [Vector2(40,76),Vector2(44,79),Vector2(48,84)]:
		main.world_view.load_map("mine_e",old_pos)
		_assert(main.world_view.can_stand(GameState.px,GameState.py) and GameState.flags==before_recovery,"Mine recovery preserves progression at object boundary")
	var rescued_reach := _flood_fill_forest(main.world_view,Vector2(GameState.px,GameState.py))
	_assert(not _reach_near(rescued_reach,Vector2(124,23),16), "Mine old-save rescue cannot bypass closed ice wall")
	main.world_view.load_map("mine_e",Vector2(64,104))
	_assert(Vector2(GameState.px,GameState.py)==Vector2(64,104),"Valid old Mine position stays unchanged")
	_assert(GameState.save_game() and GameState.load_game() and Vector2(GameState.px,GameState.py)==Vector2(64,104),"Valid Mine save position persists")
	if was_melted: GameState.flags["MELTED"]=true


	# Present fidelity milestone: test the actual dispatch from reachable standing points.
	for proof in [["mine_e", Vector2(64, 88), "frostcopper mine"], ["mine_e", Vector2(40, 96), "warm glow"], ["tea_house", Vector2(60, 88), "tea house"]]:
		var source_spawn: Array = DataStore.get_map(proof[0]).spawn_px
		main.world_view.load_map(proof[0], Vector2(source_spawn[0], source_spawn[1]))
		var reach := _flood_fill_forest(main.world_view, Vector2(GameState.px, GameState.py))
		_assert(reach.has(Vector2i(proof[1])), "Source object interaction point must be reachable: " + str(proof))
		GameState.px = proof[1].x
		GameState.py = proof[1].y
		_assert(main.world_view.try_interact() and proof[2] in main.dialogue_box._full_text.to_lower(), "Source object must dispatch correct dialogue: " + str(proof))
		_drain_dialogue(main.dialogue_box)
	for arrival in [["town_a", Vector2(28,191)], ["forest_b", Vector2(28,39)], ["ruins_c", Vector2(36,15)], ["mine_e", Vector2(28,95)], ["shrine_f", Vector2(28,95)]]:
		main.world_view.load_map(arrival[0], arrival[1])
		_assert(Vector2(GameState.px, GameState.py) == arrival[1] and main.world_view.can_stand(GameState.px, GameState.py), "Source arrival must stay exact and walkable: " + str(arrival))
		main.world_view.check_world_events()
		_assert(GameState.map_id == arrival[0], "Source arrival must not bounce: " + str(arrival))
		_drain_dialogue(main.dialogue_box)

	# Walk-on Tea House, exact interior, reachable host, free rest, confirmed item shop.
	main.world_view.load_map("town_a", Vector2(36, 52))
	GameState.px = 36
	GameState.py = 31
	main.world_view.check_world_events()
	_assert(GameState.map_id == "tea_house", "Town Tea House entrance must work without Confirm")
	_assert(main.world_view.can_stand(GameState.px, GameState.py), "Tea House arrival must be walkable")
	await get_tree().process_frame
	var tea_reach := _flood_fill_forest(main.world_view, Vector2(GameState.px, GameState.py))
	var host_spot := Vector2(-1, -1)
	for point: Vector2i in tea_reach:
		if absf(point.x + 8 - 132) < 20 and absf(point.y + 13 - 83) < 22:
			host_spot = Vector2(point)
			break
	_assert(host_spot.x >= 0, "Mabel must be reachable around the source counter")
	_assert(_reach_near(tea_reach, Vector2(168, 120), 20), "Tea House crystal must be reachable")
	_assert(_reach_near(tea_reach, Vector2(72, 112), 20), "Tea House sign must be reachable")
	GameState.px = host_spot.x
	GameState.py = host_spot.y
	GameState.hp = 1
	GameState.en = 0
	GameState.gold = 40
	_assert(DataStore.get_item(1).name == "Sea Brew", "Item1 must be renamed Sea Brew")
	GameState.flags.erase("MABEL_BREWS_GIVEN")
	GameState.inv[1] = 7
	_assert(main.world_view.try_interact(), "Mabel must talk even when the gift cannot fit")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.inv[1] == 7 and not GameState.flags.has("MABEL_BREWS_GIVEN") and main.choice_menu.active, "Insufficient room must preserve the gift and normal Mabel menu")
	main.choice_menu.choose(-1)
	GameState.inv[1] = 6
	_assert(main.world_view.try_interact(), "Mabel must open her greeting")
	_assert(GameState.inv[1] == 9 and GameState.flags.has("MABEL_BREWS_GIVEN") and GameState.gold == 40, "Direct talk grants exactly3 free Sea Brews once")
	_drain_dialogue(main.dialogue_box)
	main.choice_menu.choose(-1)
	_assert(GameState.load_game() and GameState.flags.has("MABEL_BREWS_GIVEN") and GameState.inv[1] == 9, "Mabel gift and once flag must persist across reload")
	main.world_view.try_interact()
	_assert(GameState.inv[1] == 9 and GameState.gold == 40, "Repeat talk after reload must not duplicate the gift")
	_drain_dialogue(main.dialogue_box)
	_assert(main.choice_menu.active and main.choice_menu.tag == "mabel", "Mabel must offer Rest / Shop / Leave")
	main.choice_menu.choose(0)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.hp == GameState.max_hp() and GameState.gold == 40, "Mabel rest must fully heal without payment")
	GameState.hp = 1
	_assert(GameState.load_game() and GameState.hp == GameState.max_hp(), "Mabel rest must save healed state")
	main.world_view.try_interact()
	_drain_dialogue(main.dialogue_box)
	main.choice_menu.choose(1)
	_assert(main.shop_menu.active and main.shop_menu.stock_ids == [1, 2, 3, 16], "Tea shop retains source consumables and stocks Lens Leaf")
	GameState.inv[1] = 0
	main.shop_menu.select_index(0)
	main.shop_menu.buy_requested.emit()
	main.choice_menu.choose(1)
	_assert(GameState.gold == 40 and GameState.inv[1] == 0, "No must leave gold and stock unchanged")
	main.shop_menu.buy_requested.emit()
	main.choice_menu.choose(0)
	_drain_dialogue(main.dialogue_box)
	_assert(main.shop_menu.active, "Purchase result must return to the shelf")
	_assert(GameState.gold == 34 and GameState.inv[1] == 1, "Confirmed Sea Brew purchase costs 6 gold")
	GameState.inv[1] = 9
	var full_bag := main.shop_menu.buy_selected()
	_assert(not full_bag.ok and full_bag.reason == "full" and GameState.gold == 34, "Full bag cannot consume gold")
	main.shop_menu.close_shop()
	_drain_dialogue(main.dialogue_box)
	_assert(not main.world_view.paused, "Leaving Tea shop resumes exploration")
	GameState.px = 116
	GameState.py = 135
	main.world_view.check_world_events()
	_assert(GameState.map_id == "town_a" and main.world_view.is_pad_latched("tea_house_door"), "Tea exit must return safely to Town with entrance latched")
	main.world_view.check_world_events()
	_assert(GameState.map_id == "town_a", "Tea exit must not bounce into the house")

	_check_combat_regressions(main.battle_view)
	_check_p2(main.battle_view)

	# Older solo saves must still migrate without inventing party joins or chapter flags.
	for version in [1, 2]:
		var legacy := {"version": version, "hero_class": 0, "qstate": 2,
			"gate_open": true, "foe_down": true, "map_id": "forest_b",
			"px": 100, "py": 76, "lv": 3, "xp": 12, "hp": 20, "en": 3,
			"gold": 37, "inv": {"1": 2}, "gear": [6, 7], "chests": [1]}
		if version == 2:
			legacy["equipped"] = {"0": {"weapon": 6, "shoes": 7}}
		var legacy_file := FileAccess.open(tmp_save, FileAccess.WRITE)
		legacy_file.store_string(JSON.stringify(legacy))
		legacy_file.close()
		_assert(GameState.load_game(), "v%d solo save must load" % version)
		_assert(GameState.map_id == "forest_b" and GameState.qstate == 2 and GameState.gold == 37,
			"v%d migration must preserve quest/map/gold" % version)
		_assert(GameState.get_equipped(0, "weapon") == 6 and GameState.get_equipped(0, "shoes") == 7,
			"v%d migration must preserve or migrate owned equipment" % version)
		_assert(not GameState.waterys_joined and not GameState.gamersnacks_joined and GameState.flags.is_empty(),
			"v%d solo save must not retain prior chapter/party state" % version)
	for dungeon_map in ["cave_d", "mine_e", "mine_depths", "portal_hub"]:
		_assert(DataStore.get_map(dungeon_map).get("song") == "dungeon", "Source dungeon song: " + dungeon_map)
	for source_song in ["world", "dungeon"]:
		_assert(ResourceLoader.exists(AudioManager.SONG_FILES[source_song]), "Source recording must load: " + source_song)
	_assert(AudioManager.BATTLE_MUSIC_FILES.size() == 2 and AudioManager.BATTLE_MUSIC_FILES[0].ends_with("battle-G.wav")
		and AudioManager.BATTLE_MUSIC_FILES[1].ends_with("battle-I.wav"), "Audrey's battle G/I choice must stay intact")

	_check_future_chunk(main)
	_check_frozen_forest(main)
	_check_ruins_ice(main)
	_check_future_tower(main)
	_check_future_optional(main)
	_check_p2_healing_fix(main)
	_check_past_starter(main)
	_check_past_forest(main)
	_check_past_temple_cove(main)
	_check_past_site0(main)
	_check_past_ending(main)
	_check_art_sweep(main)

	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))
	_finish()


func _flood_fill_forest(wv: WorldView, start_px: Vector2) -> Dictionary:
	## 8-directional 4px-grid flood fill using exact WorldView.can_stand() collision.
	## Proves zero cardinal, diagonal, or corner gaps exist across the dividing forest wall!
	var step := 4
	var sx := (int(start_px.x) / step) * step
	var sy := (int(start_px.y) / step) * step
	var start := Vector2i(sx, sy)
	var visited: Dictionary = {}
	if not wv.can_stand(float(sx), float(sy)):
		return visited
	var queue: Array[Vector2i] = [start]
	visited[start] = true
	var dirs: Array[Vector2i] = [
		Vector2i(step, 0), Vector2i(-step, 0), Vector2i(0, step), Vector2i(0, -step),
		Vector2i(step, step), Vector2i(step, -step), Vector2i(-step, step), Vector2i(-step, -step),
	]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d: Vector2i in dirs:
			var nxt := cur + d
			if visited.has(nxt):
				continue
			if wv.can_stand(float(nxt.x), float(nxt.y)):
				visited[nxt] = true
				queue.append(nxt)
	return visited


func _reach_near(visited: Dictionary, target: Vector2, radius: float) -> bool:
	for pt: Vector2i in visited.keys():
		if absf(float(pt.x) - target.x) <= radius and absf(float(pt.y) - target.y) <= radius:
			return true
	return false


func _finish() -> void:
	if _failures.is_empty():
		print("SMOKE_OK: all quest flow, Shellstone Ruins, Deified Sunder, coat, Waterys, party group battle, save/load, and SNES asset checks passed.")
		get_tree().quit(0)
	else:
		print("SMOKE_FAIL: %d failure(s):" % _failures.size())
		for f in _failures:
			print("  - " + f)
		get_tree().quit(1)


func _check_combat_regressions(battle: BattleView) -> void:
	GameState.new_game(0)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	battle.party_ids = [0]
	battle.enemy_turn_pos = 0
	battle.guard_by.clear()
	battle.shell_by.clear()
	battle.shell_turns_by.clear()
	battle.sanctuary_turns = 0
	battle.b_turn = 0
	battle.foes = [{"name": "King Bat", "hp": 10, "max_hp": 70, "atk": 7, "weak": 0, "behaviour": 2}]
	GameState.hp = 1
	battle._enemy_act()
	_assert(battle.foes[0].hp == 10 and GameState.hp == 0 and battle.msg2.begins_with("1 to "), "Overkill drain reports and heals from actual HP lost")
	GameState.heal_all()
	var before := GameState.hp
	battle._enemy_act()
	_assert(battle.foes[0].hp == 10 + (before - GameState.hp) / 2, "Ordinary drain heals half actual loss")
	battle.guard_by = {0: 2}
	GameState.hp = 1
	before = battle.foes[0].hp
	battle._enemy_act()
	_assert(GameState.hp == 1 and battle.foes[0].hp == before and "dodges" in battle.msg2, "Dodged drain neither damages nor heals")
	battle.guard_by.clear()
	battle.foes = [{"name": "Foreman", "hp": 180, "max_hp": 180, "atk": 9, "weak": 0, "behaviour": 5}, {"hp": 10}, {"hp": 10}]
	battle.b_turn = 3
	GameState.heal_all()
	battle._enemy_act()
	_assert("Drill" in battle.msg1 and battle.foes.size() == 3, "Full-slot summon phase falls back to Drill")
	battle.foes[2]["hp"] = 0
	battle._enemy_act()
	_assert("drone" in battle.msg1 and battle.foes[2].hp > 0, "Dead summon slot still accepts a drone")
	battle.party_ids = [0, 1, 2]
	battle.b_turn = 2
	battle.foes[0]["weak"] = 3
	GameState.heal_all()
	battle._enemy_act()
	_assert(battle.foes[0].weak == 0, "MEGA consumes weakening once per living target")
	battle.foes[0]["weak"] = 0
	for mid in battle.party_ids:
		GameState.member_set_hp(mid, 1)
	battle._enemy_act()
	_assert("(3 total)" in battle.msg2, "MEGA total counts actual HP loss, not overkill")
	# Equal RNG state proves Guard+Sanctuary halve once, not twice.
	battle.party_ids = [0]
	battle.guard_by = {0: 1}
	GameState.heal_all()
	seed(444)
	var guard_loss := battle._hurt_member(battle.foes[0], 0, 3)
	battle.sanctuary_turns = 2
	GameState.heal_all()
	seed(444)
	_assert(battle._hurt_member(battle.foes[0], 0, 3) == guard_loss, "Guard and Sanctuary do not stack")
	battle.guard_by.clear()
	GameState.heal_all()
	seed(444)
	_assert(battle._hurt_member(battle.foes[0], 0, 3) == guard_loss, "Sanctuary alone equals Guard")
	battle.sanctuary_turns = 0
	battle.shell_by = {0: 8}
	battle.shell_turns_by = {0: 4}
	var dodges := 0
	for trial in range(32):
		GameState.heal_all()
		seed(trial)
		var expected := battle._hurt_member(battle.foes[0], 0, 3)
		GameState.heal_all()
		before = GameState.hp
		seed(trial)
		battle._enemy_act()
		_assert(before - GameState.hp == maxi(0, expected), "MEGA and ordinary resolver agree for Agility Shell seed %d" % trial)
		if expected < 0:
			dodges += 1
	_assert(dodges > 0, "Agility Shell must dodge at least one deterministic MEGA case")
	battle.shell_by.clear()
	battle.shell_turns_by.clear()
	GameState.heal_all()


func _reset_p2_battle(battle: BattleView, key: String, turn: int, full: bool = false) -> void:
	GameState.new_game(0)
	GameState.join_waterys()
	GameState.join_gamersnacks()
	GameState.heal_all()
	battle.party_ids = [0, 1, 2]
	battle.actor_mid = 0
	battle.enemy_turn_pos = 0
	battle.guard_by.clear()
	battle.shell_by.clear()
	battle.shell_turns_by.clear()
	battle.sanctuary_turns = 0
	battle.b_turn = turn
	battle.foes.clear()
	_assert(battle._summon_foe(key), "P2 source foe must exist: " + key)
	if full:
		battle._summon_foe("drone")
		battle._summon_foe("drone")


func _check_p2(battle: BattleView) -> void:
	# Full slots exercise every fallback; empty/dead slots exercise real summons.
	var patterns := {
		"frost_overseer": ["scans", "LASER", "attacks", "scans"],
		"season_golem": ["Gift Slam", "Gift Slam", "FINALE soon", "SEASON FINALE"],
		"hr_shade": ["Cold Memo", "REVIEW TIME", "Cold Memo", "Cold Memo"],
		"vp_frostbyte": ["Cost Cutting", "attacks", "Q3 FREEZE", "Cost Cutting"],
		"frostbyte_ex": ["Takeover", "charges up", "Q4 PROJECTION", "Layoff Laser"],
		"thornhorn": ["Gore", "paws", "STAMPEDE", "Gore"],
		"first_mate_grudge": ["AUDIT", "raises", "ANCHOR DROP", "Tusk Jab"],
		"frost_wraith": ["Chill Touch", "breathes", "FROST NOVA", "Chill Touch"],
		"founder_frost": ["Fine Print", "Golden Pen", "HOSTILE TAKEOVER", "Fine Print"],
		"the_winter_root": ["Root Lash", "glows", "ETERNAL WINTER", "Thaw Theft"]}
	for key in patterns:
		for turn in range(4):
			_reset_p2_battle(battle, key, turn, true)
			GameState.gold = 3
			battle._enemy_act()
			_assert(patterns[key][turn] in battle.msg1, "Source boss phase: %s turn %d (%s)" % [key, turn, battle.msg1])
			_assert(GameState.gold >= 0, "Audit cannot take more gold than available")
	var summons := [["frost_overseer", 2, "drone"], ["hr_shade", 2, "manager"], ["vp_frostbyte", 2, "secbot"], ["thornhorn", 3, "thornling"], ["first_mate_grudge", 3, "deckhand"], ["frost_wraith", 3, "rimewisp"], ["founder_frost", 1, "deckhand"]]
	for row in summons:
		_reset_p2_battle(battle, row[0], row[1])
		battle._enemy_act()
		_assert(battle.foes.size() == 2 and battle.foes[1].key == row[2], "Boss must summon correct source foe: " + row[0])
		battle.foes[1].hp = 0
		battle._enemy_act()
		_assert(battle.foes.size() == 2 and battle.foes[1].hp > 0, "Boss must reuse the dead slot")
	_reset_p2_battle(battle, "season_golem", 1)
	battle.foes[0].hp = battle.foes[0].max_hp - 10
	battle._enemy_act()
	_assert(battle.foes[0].hp == battle.foes[0].max_hp and "Pass" in battle.msg1, "Pass healing must cap at max HP")
	# A marked LASER keeps its target even when Sunder changes; a dead mark retargets.
	_reset_p2_battle(battle, "frost_overseer", 0)
	battle.foes[0].sunder_user = 1
	battle.foes[0].sunder_turns = 6
	battle._enemy_act()
	_assert(battle.foes[0].marked_member == 1 and battle.foes[0].sunder_turns == 5, "Scan records source target and consumes Sunder")
	battle.foes[0].sunder_user = 0
	battle.b_turn = 1
	var hp_before := GameState.hp
	battle._enemy_act()
	_assert(GameState.hp == hp_before and GameState.member_hp(1) < GameState.member_max_hp(1) and battle.foes[0].sunder_turns == 5, "Laser hits live mark without consuming Sunder again")
	battle.foes[0].marked_member = 1
	GameState.member_set_hp(1, 0)
	battle._enemy_act()
	_assert(GameState.hp < hp_before and battle.foes[0].sunder_turns == 4, "Dead laser mark retargets through Sunder")
	# Shell removal follows the hit, even when it was dodged.
	for key in ["vp_frostbyte", "founder_frost"]:
		_reset_p2_battle(battle, key, 0)
		battle.guard_by = {0: 2, 1: 2, 2: 2}
		battle.shell_by = {0: 7, 1: 8}
		battle.shell_turns_by = {0: 4, 1: 4}
		battle._enemy_act()
		_assert(battle.shell_turns_by[0] == 0 and battle.shell_turns_by[1] == 0 and "Shell cut" in battle.msg2, "Cost Cutting/Fine Print removes all active party shells even on dodge")
	# EN drains still happen on dodge; dead allies are excluded.
	for row in [["hr_shade", 1, 3], ["frost_wraith", 2, 2]]:
		_reset_p2_battle(battle, row[0], row[1])
		battle.guard_by = {0: 2, 1: 2, 2: 2}
		GameState.en = 1
		GameState.member_set_hp(2, 0)
		var dead_en := GameState.member_en(2)
		battle._enemy_act()
		_assert(GameState.en == 0 and GameState.hp == GameState.max_hp() and GameState.member_en(2) == dead_en, "Party EN drain clamps, survives dodge, skips dead allies")
	_reset_p2_battle(battle, "manager", 0)
	var complaints := 0
	for trial in range(32):
		GameState.heal_all()
		battle.foes[0].sunder_turns = 1
		battle.foes[0].sunder_user = 0
		seed(trial)
		battle._enemy_act()
		if "complaint" in battle.msg1:
			complaints += 1
			_assert(GameState.en == GameState.max_en() - 2 and GameState.hp == GameState.max_hp(), "Complaint drains EN without damage")
	_assert(complaints > 0 and complaints < 32, "Complaint probability exercised with deterministic seeds")
	# Source supplies and Dawn Strike data, gating and Reboot's first-down rule.
	for iid in range(10, 16):
		_assert(not DataStore.get_item(iid).is_empty(), "Future/Past item exists: %d" % iid)
	_assert(not GameState.member_learned_skills(0).has(28), "Dawn Strike is locked before DAWN")
	GameState.flags["DAWN"] = true
	_assert(GameState.member_learned_skills(0).has(28) and DataStore.get_skill(28).pow == 22 and DataStore.get_skill(28).cost == 6, "DAWN unlocks source Dawn Strike")
	GameState.inv[12] = 2
	battle.item_ids = [12]
	battle.item_sel = 0
	battle._select_item()
	_assert(GameState.inv[12] == 2 and battle.msg1 == "Nobody is down right now.", "No-down Reboot keeps item and ally turn")
	GameState.member_set_hp(1, 0)
	GameState.member_set_hp(2, 0)
	battle._select_item()
	_assert(GameState.member_hp(1) == mini(30, GameState.member_max_hp(1)) and GameState.member_hp(2) == 0 and GameState.inv[12] == 1, "Reboot revives first down ally for capped 30 HP")
	GameState.heal_all()


func _check_future_chunk(main) -> void:
	GameState.flags.erase("FUT_ARRIVED")
	main.world_view.load_map("portal_hub", Vector2(28,95))
	GameState.px = 188; GameState.py = 71
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ow_future" and Vector2(GameState.px,GameState.py) == Vector2(268,319), "Future pad must land on source gate")
	_assert(main.world_view.can_stand(GameState.px,GameState.py) and main.world_view.is_pad_latched("future_icon_7"), "Future arrival safe and gate latched")
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "cold wind" in main.dialogue_box._full_text.to_lower(), "Future arrival source intro")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("FUT_ARRIVED") and GameState.load_game() and GameState.flags.has("FUT_ARRIVED"), "Future arrival flag persists")
	main.world_view.check_world_events()
	_assert(GameState.map_id == "ow_future" and not main.dialogue_box.active, "Future arrival cannot replay or bounce")
	var reach := _flood_fill_forest(main.world_view,Vector2(268,319))
	_assert(_reach_near(reach,Vector2(188,231),8), "Frozen Town reachable from Future gate")
	GameState.px=188; GameState.py=231
	main.world_view.check_world_events()
	_assert(GameState.map_id=="frozen_town" and main.world_view.can_stand(GameState.px,GameState.py), "Town source arrival safe")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="frozen_town", "Town arrival no bounce")
	var town_reach := _flood_fill_forest(main.world_view,Vector2(28,95))
	for npc in main.world_view.map_data.npcs:
		_assert(_reach_near(town_reach,main.world_view._entity_px(npc),18), "Future NPC reachable: "+str(npc.id))
	GameState.flags.erase("PIP_MET")
	_talk_reachable_npc(main,"pipold",town_reach)
	_assert("heroes" in main.dialogue_box._full_text.to_lower(), "Pip source introduction via real interaction")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("PIP_MET"), "Pip introduction completes both scenes and saves quest flag")
	_talk_reachable_npc(main,"pipold",town_reach)
	_assert("heat coil" in main.dialogue_box._full_text.to_lower(), "Repeat Pip talk advances to wait1")
	_drain_dialogue(main.dialogue_box)
	_assert(_reach_near(town_reach,Vector2(116,31),8),"Reach nell door")
	GameState.px=116
	GameState.py=31
	main.world_view.check_world_events()
	_assert(GameState.map_id=="nell_shop","Enter nell shop")
	var nell_reach := _flood_fill_forest(main.world_view,Vector2(120,125))
	_talk_reachable_npc(main,"nell",nell_reach)
	_drain_dialogue(main.dialogue_box)
	_assert(main.choice_menu.active and main.choice_menu.tag=="nell", "Nell real talk opens source choice")
	main.choice_menu.choose(1)
	_assert(main.shop_menu.stock_ids==[10,11,12,3,1], "Nell source supplies/order")
	var shelf_gold := GameState.gold
	var shelf_inv := GameState.inv.duplicate()
	main.shop_menu.buy_requested.emit()
	main.choice_menu.choose(1)
	_assert(GameState.gold==shelf_gold and GameState.inv==shelf_inv and main.shop_menu.active and not main.dialogue_box.active,"Declining Nell purchase keeps shelf, gold and inventory")

	main.shop_menu.close_shop()
	_assert(main.dialogue_box.active and "stay warm" in main.dialogue_box._full_text.to_lower(),"Both Nell shelves close with source farewell")
	_drain_dialogue(main.dialogue_box)
	_talk_reachable_npc(main,"nell",nell_reach)
	main.choice_menu.choose(0)
	_assert(main.shop_menu.is_gear_shop and not main.shop_menu.stock_ids.is_empty(), "Nell repeat talk opens Future gear")
	for gid in main.shop_menu.stock_ids: _assert(gid>=8 and gid<16 and int(DataStore.get_gear(gid).price)>0,"Nell sells only priced Future gear")
	main.shop_menu.close_shop()
	_assert(main.dialogue_box.active and "stay warm" in main.dialogue_box._full_text.to_lower(),"Both Nell shelves close with source farewell")
	_drain_dialogue(main.dialogue_box)
	main.world_view.load_map("frozen_town", Vector2(116,31))
	_assert(_reach_near(town_reach,Vector2(196,31),8), "Warming Hut door reachable")
	GameState.px=196; GameState.py=31
	main.world_view.check_world_events()
	_assert(GameState.map_id=="warming_hut" and main.world_view.can_stand(GameState.px,GameState.py), "Hut door enters safely")
	var hut_reach := _flood_fill_forest(main.world_view,Vector2(116,127))
	_talk_reachable_npc(main,"tilly",hut_reach)
	_drain_dialogue(main.dialogue_box)
	_assert(main.choice_menu.active and main.choice_menu.tag=="tilly", "Tilly offers rest")
	var old_gold := GameState.gold
	GameState.hp=1
	main.choice_menu.choose(0)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.hp==GameState.max_hp() and GameState.gold==old_gold and GameState.load_game() and GameState.hp==GameState.max_hp(),"Tilly free rest heals and saves")
	GameState.px=116; GameState.py=143
	main.world_view.check_world_events()
	_assert(GameState.map_id=="frozen_town" and main.world_view.is_pad_latched("warming_hut_door"), "Hut returns to latched Town door")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="frozen_town", "Hut return no bounce")
	GameState.px=12; GameState.py=95
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_future" and main.world_view.is_pad_latched("future_icon_0"), "Town exit returns to source icon latched")
	GameState.px=268; GameState.py=319
	main.world_view.check_world_events()
	_assert(GameState.map_id=="portal_hub", "Future gate permits return to hub")
	GameState.px=124; GameState.py=71
	main.world_view.check_world_events()
	_assert(GameState.map_id=="town_a", "Round-trip Future returns to Present Town")


func _talk_reachable_npc(main, npc_id: String, reach: Dictionary) -> void:
	var npc: Dictionary = {}
	for candidate in main.world_view.map_data.npcs:
		if str(candidate.id)==npc_id: npc=candidate
	_assert(not npc.is_empty(), "Fixture NPC exists: "+npc_id)
	if npc.is_empty(): return
	var np: Vector2 = main.world_view._entity_px(npc)
	for point: Vector2i in reach:
		if absf(point.x-np.x)<18 and absf(point.y-np.y)<18:
			GameState.px=point.x; GameState.py=point.y
			_assert(main.world_view.try_interact(), "Reachable Future NPC interaction: "+npc_id)
			return
	_assert(false,"No reachable interaction point for "+npc_id)


func _check_frozen_forest(main) -> void:
	GameState.join_gamersnacks()
	GameState.heal_all()
	for flag in ["OVERSEER","HEARTH","BRINDLE"]: GameState.flags.erase(flag)
	main.world_view.load_map("ow_future",Vector2(268,319))
	GameState.px=332; GameState.py=167
	main.world_view.check_world_events()
	_assert(GameState.map_id=="frozen_forest" and Vector2(GameState.px,GameState.py)==Vector2(28,95),"Future Forest icon enters exact source spawn")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="frozen_forest", "Forest spawn no bounce")
	var reach := _flood_fill_forest(main.world_view,Vector2(28,95))
	for tile in [Vector2(28,22),Vector2(28,4),Vector2(24,13),Vector2(6,11)]:
		_assert(_reach_near(reach,tile*8-Vector2(4,9),18),"Frozen Forest source objective reachable: "+str(tile))
	_assert(main.world_view.map_data.foes.size()==4 and main.world_view.map_data.chests.size()==2,"Source Forest formations/chests present")
	GameState.inv[10]=0
	main.world_view._open_chest(main.world_view.map_data.chests[0])
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.inv[10]==2 and GameState.chests_open.has(16),"Forest cocoa chest gives two and persists flag")
	var gold_before := GameState.gold
	main.world_view._open_chest(main.world_view.map_data.chests[1])
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.gold==mini(9999,gold_before+40) and GameState.chests_open.has(17),"Forest gold chest gives40")
	GameState.px=188; GameState.py=95
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "big drone" in main.dialogue_box._full_text.to_lower(),"Walking to Overseer starts source intro")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.active and main.battle_view.no_run and main.battle_view.foes.size()==2,"Overseer formation begins no-run")
	_assert(main.battle_view.foes[0].key=="frost_overseer" and main.battle_view.foes[1].key=="drone","Overseer + drone exact source formation")
	# Existing P2 suite checks boss AI; this fixture exercises actual victory/reward dispatch.
	main.battle_view.foes[0].hp=1
	main.battle_view.foes[1].hp=0
	var turns := 0
	while main.battle_view.active and turns<40:
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate=="menu": main.battle_view.choose_menu_index(0)
		else: main.battle_view.step_confirm()
		turns+=1
	_assert(not main.battle_view.active and GameState.flags.has("OVERSEER"),"Overseer real victory grants source flag")
	_drain_dialogue(main.dialogue_box)
	_assert(26 in GameState.member_learned_skills(2),"Overseer teaches Family Size")
	_assert(GameState.load_game() and GameState.flags.has("OVERSEER"),"Overseer reward persists")
	main.world_view.load_map("frozen_town",Vector2(28,95))
	var town_reach := _flood_fill_forest(main.world_view,Vector2(28,95))
	_talk_reachable_npc(main,"pipold",town_reach)
	_assert("heat coil" in main.dialogue_box._full_text.to_lower(),"Pip acknowledges recovered coil")
	_drain_dialogue(main.dialogue_box)
	_talk_reachable_npc(main,"hearth",town_reach)
	_assert("fit the heat coil" in main.dialogue_box._full_text.to_lower(),"Hearth accepts source coil")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("HEARTH"),"Hearth lit after source dialogue")
	_talk_reachable_npc(main,"brindleold",town_reach)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("BRINDLE") and GameState.gear_owned.has(13) and 27 in GameState.member_learned_skills(2),"Brindle rewards headband + Mega Crunch")
	_assert(GameState.load_game() and GameState.flags.has("HEARTH") and GameState.flags.has("BRINDLE"),"Hearth and Brindle flags persist")
	main.world_view.load_map("frozen_forest",Vector2(188,95))
	main.world_view.check_world_events()
	_assert(not main.dialogue_box.active and not main.battle_view.active,"Defeated Overseer never restarts")
	GameState.px=12; GameState.py=95
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_future" and main.world_view.is_pad_latched("future_icon_1"),"Forest exit returns latched to source icon")


func _win_future_fixture(main, boss_id: String) -> void:
	_assert(main.battle_view.active and main.battle_view.no_run and main.battle_view.active_boss_id==boss_id,"Correct no-run Future boss: "+boss_id)
	main.battle_view.foes[0].hp=1
	for i in range(1,main.battle_view.foes.size()): main.battle_view.foes[i].hp=0
	for step in range(40):
		if not main.battle_view.active: break
		if main.battle_view.bstate == "timing":
			main.battle_view.advance_attack_timing(1.2) # No-press baseline, no wall-clock wait.
		elif main.battle_view.bstate=="menu": main.battle_view.choose_menu_index(0)
		else: main.battle_view.step_confirm()
	_assert(not main.battle_view.active,"Future boss victory completes: "+boss_id)
	_drain_dialogue(main.dialogue_box)


func _check_ruins_ice(main) -> void:
	for flag in ["GOLEM","RECORDS","HRSHADE","PIP_CARD"]: GameState.flags.erase(flag)
	GameState.heal_all()
	main.world_view.load_map("ow_future",Vector2(268,319))
	GameState.px=364; GameState.py=271
	main.world_view.check_world_events()
	_assert(GameState.map_id=="buried_ruins" and main.world_view.can_stand(GameState.px,GameState.py),"Ruins source entrance safe")
	var closed := _flood_fill_forest(main.world_view,Vector2(28,95))
	_assert(not _reach_near(closed,Vector2(212,95),18),"Records inaccessible before Golem, including diagonal wall gaps")
	_assert(_reach_near(closed,Vector2(140,95),18),"Golem reachable before gate opens")
	GameState.px=140; GameState.py=95
	main.world_view.run_cool=0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "gift cards" in main.dialogue_box._full_text.to_lower(),"Source Golem intro triggers")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.foes[1].key=="pop_up_ad","Source Golem add is Pop-up Ad")
	_win_future_fixture(main,"golem")
	_assert(GameState.flags.has("GOLEM") and main.world_view._tile_char(21,13)=="_","Golem victory opens all source gate tiles")
	var opened := _flood_fill_forest(main.world_view,Vector2(28,95))
	_assert(_reach_near(opened,Vector2(212,95),18),"Records reachable after Golem")
	for chest in main.world_view.map_data.chests:
		_assert(_reach_near(opened,main.world_view._entity_px(chest),18),"Ruins chest reachable after gate")
	_talk_reachable_npc(main,"records",opened)
	_assert("old records" in main.dialogue_box._full_text.to_lower(),"Records dispatch source read")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("RECORDS") and 24 in GameState.member_learned_skills(1),"Records teach Waterys Holy Flare")
	_talk_reachable_npc(main,"records",opened)
	_assert("carving" in main.dialogue_box._full_text.to_lower(),"Repeated records use repeat scene")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.save_game() and GameState.load_game() and GameState.flags.has("GOLEM") and GameState.flags.has("RECORDS"),"Golem/records save persistence")
	main.world_view.load_map("ow_future",Vector2(268,319))
	GameState.px=108; GameState.py=127
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ice_cave" and main.world_view.can_stand(GameState.px,GameState.py),"Ice Cave source entrance safe")
	var cave_reach := _flood_fill_forest(main.world_view,Vector2(28,95))
	for chest in main.world_view.map_data.chests:
		_assert(_reach_near(cave_reach,main.world_view._entity_px(chest),18),"Ice Cave chest reachable")
	_talk_reachable_npc(main,"crystal_ice",cave_reach)
	_assert("warm glow" in main.dialogue_box._full_text.to_lower(),"Ice Cave save crystal reachable and functional")
	_drain_dialogue(main.dialogue_box)
	_assert(_reach_near(cave_reach,Vector2(204,95),18),"HR boss room reachable")
	GameState.px=204; GameState.py=95
	main.world_view.run_cool=0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "filing cabinets" in main.dialogue_box._full_text.to_lower(),"Source HR intro triggers")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.foes[1].key=="manager","Source HR add is Middle Manager")
	_win_future_fixture(main,"hrshade")
	_assert(GameState.flags.has("HRSHADE") and 25 in GameState.member_learned_skills(1),"HR victory grants keycard and Spring Rain")
	main.world_view.load_map("frozen_town",Vector2(28,95))
	var town_reach := _flood_fill_forest(main.world_view,Vector2(28,95))
	GameState.inv[10]=0;GameState.inv[12]=0
	_talk_reachable_npc(main,"pipold",town_reach)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("PIP_CARD") and GameState.inv[10]==3 and GameState.inv[12]==2,"Pip gives source keycard supplies once")
	_talk_reachable_npc(main,"pipold",town_reach)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.inv[10]==3 and GameState.inv[12]==2,"Pip cannot duplicate keycard supplies")
	_assert(GameState.load_game() and GameState.flags.has("PIP_CARD") and GameState.flags.has("HRSHADE"),"HR and Pip reward flags persist")
	for pair in [["buried_ruins","future_icon_2"],["ice_cave","future_icon_3"]]:
		main.world_view.load_map(pair[0],Vector2(28,95))
		main.world_view.check_world_events()
		_assert(GameState.map_id==pair[0],"Source arrival no bounce: "+pair[0])
		GameState.px=12;GameState.py=95
		main.world_view.check_world_events()
		_assert(GameState.map_id=="ow_future" and main.world_view.is_pad_latched(pair[1]),"Source exit latched: "+pair[0])


func _check_future_tower(main) -> void:
	for flag in ["HRSHADE","GATE1","SW_A","SW_B","PASSWORD","EXEC"]: GameState.flags.erase(flag)
	GameState.heal_all()
	main.world_view.load_map("ow_future",Vector2(268,319))
	GameState.px=404;GameState.py=103
	main.world_view.check_world_events()
	_assert(GameState.map_id=="snowstorm_tower" and main.world_view.can_stand(GameState.px,GameState.py),"Tower source entrance safe")
	var floor1 := _flood_fill_forest(main.world_view,Vector2(28,95))
	_assert(not _reach_near(floor1,Vector2(124,7),6),"Tower upper stairs blocked without keycard")
	GameState.px=116;GameState.py=39;GameState.face=1
	_assert(main.world_view.can_stand(116,39) and main.world_view.try_interact(),"Tower gate reachable via facing interaction")
	_assert("security gate" in main.dialogue_box._full_text.to_lower(),"Tower source locked text")
	_drain_dialogue(main.dialogue_box)
	_assert(not GameState.flags.has("GATE1"),"No keycard cannot open Tower")
	GameState.flags["HRSHADE"]=true
	main.world_view.try_interact()
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("GATE1") and _reach_near(_flood_fill_forest(main.world_view,Vector2(28,95)),Vector2(124,7),6),"Keycard opens actual stairs path")
	GameState.px=124;GameState.py=7
	main.world_view.check_world_events()
	_assert(GameState.map_id=="tower_2f" and main.world_view.is_pad_latched("tower_2f_down"),"Tower stairs arrive latched2F")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="tower_2f", "2F arrival no bounce")
	var floor2 := _flood_fill_forest(main.world_view,Vector2(124,191))
	_assert(not _reach_near(floor2,Vector2(220,55),18) and not _reach_near(floor2,Vector2(124,7),6),"2F east switch and upper stairs separately gated")
	_talk_reachable_npc(main,"switch_a",floor2)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("SW_A") and not GameState.flags.has("SW_B"),"Switch A sets only its own flag")
	floor2=_flood_fill_forest(main.world_view,Vector2(124,191))
	_assert(_reach_near(floor2,Vector2(220,55),18) and not _reach_near(floor2,Vector2(124,7),6),"A opens east wing but not upstairs")
	_talk_reachable_npc(main,"switch_b",floor2)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("SW_B") and _reach_near(_flood_fill_forest(main.world_view,Vector2(124,191)),Vector2(124,7),6),"B opens upper stairs")
	GameState.px=124;GameState.py=7
	main.world_view.check_world_events()
	_assert(GameState.map_id=="tower_3f" and main.world_view.is_pad_latched("tower_3f_down"),"3F stairs latched")
	var floor3 := _flood_fill_forest(main.world_view,Vector2(124,191))
	_assert(not _reach_near(floor3,Vector2(124,7),6),"3F password gate blocks upstairs")
	for option in [0,2,3,-1]:
		_talk_reachable_npc(main,"terminal",floor3)
		_drain_dialogue(main.dialogue_box)
		_assert(main.choice_menu.active and main.choice_menu.options.size()==4,"Terminal shows all4 source choices")
		main.choice_menu.choose(option)
		_drain_dialogue(main.dialogue_box)
		_assert(not GameState.flags.has("PASSWORD"),"Wrong/cancel password cannot unlock")
	_talk_reachable_npc(main,"terminal",floor3)
	_drain_dialogue(main.dialogue_box)
	main.choice_menu.choose(1)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("PASSWORD") and _reach_near(_flood_fill_forest(main.world_view,Vector2(124,191)),Vector2(124,7),6),"Synergy unlocks physical server-room gate")
	_assert(GameState.load_game() and GameState.flags.has("GATE1") and GameState.flags.has("SW_A") and GameState.flags.has("SW_B") and GameState.flags.has("PASSWORD"),"All Tower gate flags survive reload")
	GameState.px=124;GameState.py=7
	main.world_view.check_world_events()
	_assert(GameState.map_id=="boardroom" and main.world_view.is_pad_latched("boardroom_down"),"Boardroom stairs latched")
	_assert(_reach_near(_flood_fill_forest(main.world_view,Vector2(124,191)),Vector2(124,39),18),"Boardroom boss reachable around table")
	GameState.px=124;GameState.py=39;main.world_view.run_cool=0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "boardroom" in main.dialogue_box._full_text.to_lower(),"Source VP intro on approach")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.foes.size()==3 and main.battle_view.foes[0].key=="vp_frostbyte" and main.battle_view.no_run,"VP and2 guards source formation")
	# Killing the whole first formation must still transform instead of awarding victory.
	for foe in main.battle_view.foes: foe.hp=0
	main.battle_view._after_ally()
	_assert(main.battle_view.b_after=="exec_transform" and main.battle_view.win_step==0,"All-dead first formation cannot skip EX")
	main._begin_boss_from_map("exec")
	_assert(not main.battle_view.exec_phase_two,"New boss attempt resets phase state")
	var guard_hp: int=main.battle_view.foes[1].hp
	var before_hp := GameState.hp
	var before_en := GameState.en
	var before_gold := GameState.gold
	main.battle_view.foes[0].hp=0
	main.battle_view.foes[0].weak=4
	main.battle_view.foes[0].sunder_turns=3
	main.battle_view._after_skill_message("Hit","")
	_assert(main.battle_view.exec_phase_two and main.battle_view.b_after=="exec_transform" and not GameState.flags.has("EXEC"),"VP body death begins phase2 without victory even with living adds")
	main.battle_view.step_confirm()
	_assert(main.battle_view.foes[0].key=="frostbyte_ex" and main.battle_view.foes[0].hp==480 and main.battle_view.foes[0].weak==0 and main.battle_view.foes[0].sunder_turns==0,"EX transforms at source full HP with reset body debuffs")
	_assert(main.battle_view.foes[1].hp==guard_hp and GameState.hp==before_hp and GameState.en==before_en and GameState.gold==before_gold,"Transformation preserves guards/party/resources and gives no premature reward")
	_win_future_fixture(main,"exec")
	_assert(GameState.flags.has("EXEC") and GameState.map_id=="frozen_town" and Vector2(GameState.px,GameState.py)==Vector2(124,119),"EX victory finishes source two-scene ending and returns Town")
	_assert(GameState.load_game() and GameState.flags.has("EXEC") and GameState.map_id=="frozen_town","Future ending saves flag and return")


func _check_future_optional(main) -> void:
	GameState.flags.erase("WADE")
	GameState.flags.erase("EXEC")
	GameState.inv[11]=0
	main.world_view.load_map("ow_future",Vector2(268,319))
	var island := _flood_fill_forest(main.world_view,Vector2(268,319))
	for pad in main.world_view.map_data.pads:
		var rect: Rect2=main.world_view._pad_rect_px(pad)
		var reachable := false
		for point: Vector2i in island:
			if Rect2(point.x+4,point.y+10,8,6).intersects(rect): reachable=true;break
		_assert(reachable,"Every Future island icon reachable: "+str(pad.id))
		_assert(pad.kind=="transition" and not DataStore.get_map(pad.target).is_empty(),"Every Future icon has a real registered destination")
	for pair in [["locked_shrine",Vector2(252,79),"future_icon_5"],["frozen_coast",Vector2(124,343),"future_icon_6"]]:
		main.world_view.load_map("ow_future",Vector2(268,319))
		GameState.px=pair[1].x;GameState.py=pair[1].y
		main.world_view.check_world_events()
		_assert(GameState.map_id==pair[0] and Vector2(GameState.px,GameState.py)==Vector2(28,95) and main.world_view.can_stand(GameState.px,GameState.py),"Optional source arrival safe")
		main.world_view.check_world_events()
		_assert(GameState.map_id==pair[0],"Optional arrival no bounce")
		var reach := _flood_fill_forest(main.world_view,Vector2(28,95))
		for chest in main.world_view.map_data.chests:
			_assert(_reach_near(reach,main.world_view._entity_px(chest),18),"Optional chest reachable")
		if pair[0]=="frozen_coast":
			_talk_reachable_npc(main,"wade",reach)
			_drain_dialogue(main.dialogue_box)
			_assert(GameState.flags.has("WADE") and GameState.inv[11]==1,"Wade gives one source soup")
			_assert(GameState.load_game() and GameState.flags.has("WADE") and GameState.inv[11]==1,"Wade gift and once flag persist")
			_talk_reachable_npc(main,"wade",reach)
			_drain_dialogue(main.dialogue_box)
			_assert(GameState.inv[11]==1,"Repeated Wade talk cannot duplicate soup")
		else:
			_assert(reach.has(Vector2i(116,72)),"Source altar standing point reachable")
			GameState.px=116;GameState.py=72;GameState.face=1
			_assert(main.world_view.try_interact() and "frozen altar" in main.dialogue_box._full_text.to_lower(),"Source optional altar cold text")
			_drain_dialogue(main.dialogue_box)
			GameState.flags["EXEC"]=true
			_assert(main.world_view.try_interact() and "thawing" in main.dialogue_box._full_text.to_lower(),"Source optional altar warm text after EXEC")
			_drain_dialogue(main.dialogue_box)
			_assert(not GameState.flags.has("FUT_SHRINE"),"Optional altar does not invent a source-unset reward flag")
		GameState.px=12;GameState.py=95
		main.world_view.check_world_events()
		_assert(GameState.map_id=="ow_future" and main.world_view.is_pad_latched(pair[2]),"Optional source exit latched")


func _check_p2_healing_fix(main) -> void:
	GameState.join_waterys();GameState.join_gamersnacks()
	GameState.lv=40
	main.world_view.load_map("town_a",Vector2(120,140))
	for iid in [2,11,14]:
		GameState.heal_all();GameState.hp=1
		GameState.member_set_hp(1,0);GameState.member_set_hp(2,0)
		GameState.inv[iid]=2
		main.battle_view.begin_battle("mossling",0)
		main.battle_view.item_ids.assign([iid]);main.battle_view.item_sel=0
		main.battle_view._select_item()
		_assert(GameState.member_hp(1)==0 and GameState.member_hp(2)==0 and int(GameState.inv.get(iid,0))==1,"Battle food heals living only: "+str(iid))
		main.battle_view.active=false;main.battle_view.visible=false
		main.start_menu.open_menu();main.start_menu.select_main_by_name("Items")
		main.start_menu.select_item_by_id(iid);main.start_menu.step_confirm()
		_assert(GameState.member_hp(1)==0 and GameState.member_hp(2)==0 and int(GameState.inv.get(iid,0))==0,"Field food heals living only: "+str(iid))
		_drain_dialogue(main.dialogue_box);main.start_menu.close_menu()
		GameState.hp=GameState.max_hp();GameState.inv[iid]=1
		main.start_menu.open_menu();main.start_menu.select_main_by_name("Items")
		main.start_menu.select_item_by_id(iid);main.start_menu.step_confirm()
		_assert(int(GameState.inv.get(iid,0))==1 and GameState.member_hp(1)==0,"Only fallen allies hurt: field food keeps item")
		main.start_menu.close_menu()
	for iid in [10,11,12,13,14]:
		for capped in [false,true]:
			GameState.heal_all()
			main.battle_view.begin_battle("mossling",0)
			main.battle_view.shell_by={0:5};main.battle_view.shell_turns_by={0:4}
			var before := 0 if iid==12 else (GameState.max_hp()-2 if capped else 1)
			GameState.hp=before;GameState.inv[iid]=1
			main.battle_view.item_ids.assign([iid]);main.battle_view.item_sel=0
			main.battle_view._select_item()
			if main.battle_view.bstate=="target": main.battle_view._confirm_target()
			_assert(GameState.hp==mini(GameState.max_hp(),before+int(DataStore.get_item(iid).amt)+6),"Spirit Shell +6/cap through item menu: "+str(iid))
			_assert(int(GameState.inv.get(iid,0))==0,"Healing item consumes exactly once")
	main.battle_view.active=false;main.battle_view.visible=false
	GameState.heal_all()


func _check_past_starter(main) -> void:
	for flag in ["PAST_ARRIVED","ROWAN_MET","SITE0","CONTRACT","FOUNDER","BRAM","THORNHORN","GRUDGE","WRAITH"]: GameState.flags.erase(flag)
	main.world_view.load_map("portal_hub",Vector2(28,95))
	GameState.px=60;GameState.py=71
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_past" and Vector2(GameState.px,GameState.py)==Vector2(268,319),"Past hub pad exact source arrival")
	_assert(main.world_view.can_stand(GameState.px,GameState.py) and main.world_view.is_pad_latched("past_icon_7"),"Past gate arrival safe/latched")
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "warm wind" in main.dialogue_box._full_text.to_lower(),"Source first Past arrival")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.load_game() and GameState.flags.has("PAST_ARRIVED"),"Past arrival flag saves")
	main.world_view.check_world_events()
	_assert(not main.dialogue_box.active and GameState.map_id=="ow_past","Past arrival cannot repeat or bounce")
	var island := _flood_fill_forest(main.world_view,Vector2(268,319))
	_assert(_reach_near(island,Vector2(188,231),8),"Past Village source icon reachable")
	GameState.px=188;GameState.py=231
	main.world_view.check_world_events()
	_assert(GameState.map_id=="village_a" and Vector2(GameState.px,GameState.py)==Vector2(28,95),"Village source arrival")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="village_a","Village arrival no bounce")
	var village := _flood_fill_forest(main.world_view,Vector2(28,95))
	for npc in main.world_view.map_data.npcs:
		_assert(_reach_near(village,main.world_view._entity_px(npc),18),"Village NPC reachable: "+str(npc.id))
	_assert(_reach_near(village,Vector2(76,167),18),"Village source chest reachable")
	_talk_reachable_npc(main,"rowan",village)
	_assert("welcome" in main.dialogue_box._full_text.to_lower(),"Rowan early source scene before SITE0")
	_drain_dialogue(main.dialogue_box)
	_assert(not GameState.flags.has("ROWAN_MET"),"Early Rowan cannot bypass SITE0")
	GameState.flags["SITE0"]=true
	_talk_reachable_npc(main,"rowan",village)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("ROWAN_MET") and not GameState.flags.has("CONTRACT"),"Rowan introduction sets only quest flag")
	_talk_reachable_npc(main,"rowan",village)
	_drain_dialogue(main.dialogue_box)
	_assert(not GameState.flags.has("CONTRACT"),"No shards cannot grant contract")
	for flag in ["THORNHORN","GRUDGE","WRAITH"]: GameState.flags[flag]=true
	_talk_reachable_npc(main,"rowan",village)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("CONTRACT") and GameState.load_game() and GameState.flags.has("CONTRACT"),"Three shards grant saved First Contract")
	_assert(_reach_near(village,Vector2(196,31),8),"Reach fenna door")
	GameState.px=196
	GameState.py=31
	main.world_view.check_world_events()
	_assert(GameState.map_id=="fenna_shop","Enter fenna shop")
	var fenna_reach := _flood_fill_forest(main.world_view,Vector2(120,125))
	_talk_reachable_npc(main,"fenna",fenna_reach)
	_drain_dialogue(main.dialogue_box)
	_assert(main.choice_menu.active and main.choice_menu.tag=="fenna","Fenna source choices")
	main.choice_menu.choose(1)
	_assert(main.shop_menu.stock_ids==[13,14,15,1,3],"Fenna exact source supply order")
	var gold_before := GameState.gold
	main.shop_menu.buy_requested.emit();main.choice_menu.choose(1)
	_assert(GameState.gold==gold_before and main.shop_menu.active,"Declining Fenna purchase preserves resources/shelf")
	main.shop_menu.close_shop()
	_assert(main.dialogue_box.active and "come back" in main.dialogue_box._full_text.to_lower(),"Fenna shelf farewell")
	_drain_dialogue(main.dialogue_box)
	_talk_reachable_npc(main,"fenna",fenna_reach);main.choice_menu.choose(0)
	for gid in main.shop_menu.stock_ids:
		_assert(gid>=16 and gid<24 and int(DataStore.get_gear(gid).price)>0,"Fenna sells only priced Past gear")
	main.shop_menu.close_shop();_drain_dialogue(main.dialogue_box)
	main.world_view.load_map("village_a", Vector2(196,31))
	_talk_reachable_npc(main,"moss",village);_drain_dialogue(main.dialogue_box)
	GameState.hp=1;GameState.member_set_hp(1,0);GameState.en=0
	gold_before=GameState.gold
	main.choice_menu.choose(0);_drain_dialogue(main.dialogue_box)
	_assert(GameState.hp==GameState.max_hp() and GameState.en==GameState.max_en() and GameState.member_alive(1) and GameState.gold==gold_before,"Moss rest freely heals/revives entire party")
	_assert(GameState.load_game() and GameState.hp==GameState.max_hp(),"Moss rest saved")
	_talk_reachable_npc(main,"bram",village);_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("BRAM") and 30 in GameState.member_learned_skills(2),"Bram source post-Thornhorn Picnic Feast")
	_talk_reachable_npc(main,"crystal_village",village);_drain_dialogue(main.dialogue_box)
	_assert(GameState.load_game() and GameState.flags.has("BRAM"),"Village crystal preserves progression")
	GameState.px=12;GameState.py=95
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_past" and main.world_view.is_pad_latched("past_icon_0"),"Village exit source icon latched")
	GameState.px=268;GameState.py=319
	main.world_view.check_world_events()
	_assert(GameState.map_id=="portal_hub","Past gate back to hub")
	_assert(not GameState.flags.has("PAST_END"),"Starter cannot invent final act/end flag")


func _check_past_forest(main) -> void:
	for flag in ["THORNHORN","GRUDGE","WRAITH","BRAM"]: GameState.flags.erase(flag)
	for id in [30,31]: GameState.chests_open.erase(id)
	GameState.join_gamersnacks()
	GameState.heal_all()
	main.world_view.load_map("ow_past",Vector2(268,319))
	GameState.px=332;GameState.py=167
	main.world_view.check_world_events()
	_assert(GameState.map_id=="old_forest" and Vector2(GameState.px,GameState.py)==Vector2(28,95),"Past Forest actual island transition matches source")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="old_forest" and main.world_view.can_stand(28,95),"Past Forest safe arrival/no bounce")
	var reach := _flood_fill_forest(main.world_view,Vector2(28,95))
	for tile in [Vector2(7,22),Vector2(24,8),Vector2(22,11),Vector2(28,22),Vector2(4,4),Vector2(6,11)]:
		_assert(_reach_near(reach,tile*8-Vector2(4,9),18),"Past Forest objective reachable: "+str(tile))
	_talk_reachable_npc(main,"paws",reach)
	_assert("pawprints" in main.dialogue_box._full_text.to_lower(),"Pawprints use source scene")
	_drain_dialogue(main.dialogue_box)
	_talk_reachable_npc(main,"spring",reach)
	_assert("frozen solid" in main.dialogue_box._full_text.to_lower(),"Spring frozen before Thornhorn")
	_drain_dialogue(main.dialogue_box)
	GameState.inv[13]=0
	main.world_view._open_chest(main.world_view.map_data.chests[0])
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.inv[13]==2 and GameState.chests_open.has(30),"Past Forest Honey Cake x2 source reward")
	main.world_view._open_chest(main.world_view.map_data.chests[1])
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.gear_owned.has(21) and GameState.chests_open.has(31),"Past Forest Boar Hide Vest source reward")
	GameState.px=172;GameState.py=79
	main.world_view.run_cool=0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "huge boar" in main.dialogue_box._full_text.to_lower(),"Thornhorn source intro triggers by approach")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.foes[0].key=="thornhorn" and main.battle_view.foes[1].key=="thornling","Thornhorn source formation")
	# Reduced HP checks production reward dispatch, not combat balance.
	_win_future_fixture(main,"thornhorn")
	_assert(GameState.flags.has("THORNHORN") and 31 in GameState.member_learned_skills(2),"Thornhorn grants shard and Boulder Bash")
	_assert(GameState.load_game() and GameState.flags.has("THORNHORN"),"Thornhorn shard persists")
	_talk_reachable_npc(main,"spring",reach)
	_assert("bubbles again" in main.dialogue_box._full_text.to_lower(),"Spring flows after Thornhorn")
	_drain_dialogue(main.dialogue_box)
	GameState.px=172;GameState.py=79
	main.world_view.run_cool=0
	main.world_view.check_world_events()
	_assert(not main.battle_view.active and not main.dialogue_box.active,"Defeated Thornhorn cannot retrigger")
	main._on_dialogue_finished("past_shards")
	_assert("1 of 3" in main.dialogue_box._full_text,"Actual first shard count")
	_drain_dialogue(main.dialogue_box)
	GameState.gamersnacks_joined=false
	main._on_dialogue_finished("thornhorn_reward")
	_assert("once your friend" in main.dialogue_box._full_text.to_lower(),"Absent Gamer gets source deferred-learning notice")
	_drain_dialogue(main.dialogue_box)
	GameState.join_gamersnacks()
	_assert(31 in GameState.member_learned_skills(2),"Later Gamer join retains Boulder Bash")
	GameState.px=12;GameState.py=95
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_past" and main.world_view.is_pad_latched("past_icon_1"),"Past Forest source return latched")


func _check_past_temple_cove(main) -> void:
	for flag in ["WRAITH","GRUDGE","KEEPER_MET","DAWN","LOG","SUNDER"]: GameState.flags.erase(flag)
	for id in [32,33,34,35]: GameState.chests_open.erase(id)
	GameState.join_waterys()
	GameState.heal_all()
	main.world_view.load_map("ow_past",Vector2(268,319))
	GameState.px=364;GameState.py=271
	main.world_view.check_world_events()
	_assert(GameState.map_id=="past_temple" and main.world_view.can_stand(28,95),"Temple icon enters safe source spawn")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="past_temple","Temple arrival no bounce")
	var reach := _flood_fill_forest(main.world_view,Vector2(28,95))
	for tile in [Vector2(16,14),Vector2(3,21),Vector2(28,14),Vector2(28,25),Vector2(11,25),Vector2(16,6)]:
		_assert(_reach_near(reach,tile*8-Vector2(4,9),18),"Temple objective reachable: "+str(tile))
	_talk_reachable_npc(main,"ysolde",reach)
	_assert("welcome" in main.dialogue_box._full_text.to_lower(),"Ysolde first introduction")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("KEEPER_MET"),"Keeper introduction completes flag")
	_talk_reachable_npc(main,"ysolde",reach)
	_assert("altar" in main.dialogue_box._full_text.to_lower(),"Ysolde waiting branch")
	_drain_dialogue(main.dialogue_box)
	_talk_reachable_npc(main,"stance",reach)
	_drain_dialogue(main.dialogue_box)
	_assert(not GameState.flags.has("DAWN"),"Stance cannot bypass Sunder prerequisite")
	GameState.flags["SUNDER"]=true
	_talk_reachable_npc(main,"stance",reach)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("DAWN") and 28 in GameState.member_learned_skills(0),"Stance grants source Dawn Strike after Sunder")
	GameState.inv[15]=0
	for chest in main.world_view.map_data.chests:
		main.world_view._open_chest(chest)
		_drain_dialogue(main.dialogue_box)
	_assert(GameState.gear_owned.has(19) and GameState.inv[15]==2,"Temple chests give Woven Shawl/Spring Water x2")
	GameState.px=124;GameState.py=23;GameState.face=1
	main.world_view.try_interact()
	_assert("tiny" in main.dialogue_box._full_text.to_lower(),"Temple altar dim before Wraith")
	_drain_dialogue(main.dialogue_box)
	GameState.px=124;GameState.py=39;main.world_view.run_cool=0
	main.world_view.check_world_events()
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.active and main.battle_view.foes[0].key=="frost_wraith" and main.battle_view.foes[1].key=="rimewisp","Wraith source approach/formation")
	_win_future_fixture(main,"wraith")
	_assert(GameState.flags.has("WRAITH") and 29 in GameState.member_learned_skills(1),"Wraith grants shard and Sanctuary")
	_talk_reachable_npc(main,"ysolde",reach)
	_assert("flame burns again" in main.dialogue_box._full_text.to_lower(),"Ysolde post-boss branch")
	_drain_dialogue(main.dialogue_box)
	GameState.px=124;GameState.py=23;GameState.face=1
	main.world_view.try_interact()
	_assert("warm" in main.dialogue_box._full_text.to_lower(),"Temple altar lit after Wraith")
	_drain_dialogue(main.dialogue_box)
	GameState.waterys_joined=false
	main._on_dialogue_finished("wraith_reward")
	_assert("once your friend" in main.dialogue_box._full_text.to_lower(),"Absent Waterys source learn-later branch")
	_drain_dialogue(main.dialogue_box)
	GameState.join_waterys()
	GameState.px=12;GameState.py=95
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_past" and main.world_view.is_pad_latched("past_icon_2"),"Temple source return latched")
	GameState.px=124;GameState.py=343
	main.world_view.check_world_events()
	_assert(GameState.map_id=="past_cove" and main.world_view.can_stand(28,95),"Cove real icon safe arrival")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="past_cove","Cove arrival no bounce")
	reach=_flood_fill_forest(main.world_view,Vector2(28,95))
	for tile in [Vector2(28,9),Vector2(27,15),Vector2(4,4),Vector2(28,18)]:
		_assert(_reach_near(reach,tile*8-Vector2(4,9),18),"Cove objective reachable via ship gangway: "+str(tile))
	_talk_reachable_npc(main,"shiplog",reach)
	_assert("chained" in main.dialogue_box._full_text.to_lower(),"Ship log locked before Grudge")
	_drain_dialogue(main.dialogue_box)
	_assert(not GameState.flags.has("LOG"),"Locked log cannot set flag")
	var gold_before := GameState.gold
	for chest in main.world_view.map_data.chests:
		main.world_view._open_chest(chest)
		_drain_dialogue(main.dialogue_box)
	_assert(GameState.gold==mini(9999,gold_before+60) and GameState.gear_owned.has(20),"Cove chest gold60 and Old Chip Pouch")
	GameState.px=212;GameState.py=111;main.world_view.run_cool=0
	main.world_view.check_world_events()
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.active and main.battle_view.foes[0].key=="first_mate_grudge" and main.battle_view.foes[1].key=="deckhand","Grudge source approach/formation")
	_win_future_fixture(main,"grudge")
	_assert(GameState.flags.has("GRUDGE"),"Grudge grants source shard")
	_talk_reachable_npc(main,"shiplog",reach)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("LOG"),"Unlocked log read sets saved flag")
	_talk_reachable_npc(main,"shiplog",reach)
	_assert("day 1" in main.dialogue_box._full_text.to_lower(),"Ship log repeat branch")
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.load_game() and GameState.flags.has("WRAITH") and GameState.flags.has("GRUDGE") and GameState.flags.has("DAWN") and GameState.flags.has("LOG"),"Temple/Cove progression persists")
	main._on_dialogue_finished("past_shards")
	_assert("3 of 3" in main.dialogue_box._full_text,"Three actually defeated shard bosses count")
	_drain_dialogue(main.dialogue_box)
	GameState.px=12;GameState.py=95
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_past" and main.world_view.is_pad_latched("past_icon_6"),"Cove source return latched")


func _check_past_site0(main) -> void:
	for flag in ["EXEC","SITE0","ROWAN_MET","CONTRACT","CDOOR"]: GameState.flags.erase(flag)
	main.world_view.load_map("ow_past",Vector2(268,319))
	for trip in [[108,127,"past_cave","past_icon_3"],[252,79,"past_shrine","past_icon_5"]]:
		GameState.px=trip[0];GameState.py=trip[1]
		main.world_view.check_world_events()
		_assert(GameState.map_id==trip[2] and main.world_view.can_stand(28,95),"Optional Past map source entry: "+trip[2])
		main.world_view.check_world_events()
		_assert(GameState.map_id==trip[2],"Optional Past no bounce")
		if trip[2]=="past_shrine":
			var reach := _flood_fill_forest(main.world_view,Vector2(28,95))
			_talk_reachable_npc(main,"shrine_stone",reach)
			_assert("brand-new shrine" in main.dialogue_box._full_text.to_lower(),"Past Shrine source cornerstone dialogue")
			_drain_dialogue(main.dialogue_box)
		GameState.px=12;GameState.py=95
		main.world_view.check_world_events()
		_assert(GameState.map_id=="ow_past" and main.world_view.is_pad_latched(trip[3]),"Optional Past return latched")
	GameState.px=404;GameState.py=103
	main.world_view.check_world_events()
	_assert(GameState.map_id=="deep_hollow" and main.world_view.can_stand(28,95),"Hollow actual OW entry safe")
	var closed := _flood_fill_forest(main.world_view,Vector2(28,95))
	_assert(not _reach_near(closed,Vector2(212,95),18),"Site0 unreachable before EXEC seal opens")
	_assert(_reach_near(closed,Vector2(148,23),18),"Hollow chest reachable without EXEC")
	GameState.px=164;GameState.py=95;GameState.face=3
	main.world_view.try_interact()
	_assert("sealed tight" in main.dialogue_box._full_text.to_lower(),"Closed seal source look text")
	_drain_dialogue(main.dialogue_box)
	GameState.flags["EXEC"]=true
	var opened := _flood_fill_forest(main.world_view,Vector2(28,95))
	_assert(_reach_near(opened,Vector2(212,95),18),"EXEC opens source E seal to Site0")
	_assert(not _reach_near(opened,Vector2(212,7),8),"Contract door still blocks lower stairs after EXEC")
	_talk_reachable_npc(main,"site0",opened)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("SITE0") and GameState.load_game() and GameState.flags.has("SITE0"),"Actual mural interaction grants saved SITE0")
	GameState.px=212;GameState.py=39;GameState.face=1
	main.world_view.try_interact()
	_assert("keyhole" in main.dialogue_box._full_text.to_lower(),"Contract door locked without Rowan")
	_drain_dialogue(main.dialogue_box)
	_assert(not GameState.flags.has("CDOOR"),"Locked door cannot grant CDOOR")
	main.world_view.load_map("village_a",Vector2(28,95))
	var village := _flood_fill_forest(main.world_view,Vector2(28,95))
	_talk_reachable_npc(main,"rowan",village)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("ROWAN_MET") and not GameState.flags.has("CONTRACT"),"Real SITE0 allows Rowan introduction first")
	_talk_reachable_npc(main,"rowan",village)
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("CONTRACT"),"Three earned shards plus real SITE0 grant contract")
	main.world_view.load_map("deep_hollow",Vector2(212,39))
	GameState.face=1
	main.world_view.try_interact()
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("CDOOR") and GameState.load_game() and GameState.flags.has("CDOOR"),"Actual Contract Door opens/saves")
	opened=_flood_fill_forest(main.world_view,Vector2(28,95))
	_assert(_reach_near(opened,Vector2(212,7),8),"Contract opens collision route to stairs")
	GameState.chests_open.erase(36);GameState.inv[14]=0
	main.world_view._open_chest(main.world_view.map_data.chests[0])
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.inv[14]==1 and GameState.chests_open.has(36),"Hollow source Jam reward")
	GameState.px=12;GameState.py=95
	main.world_view.check_world_events()
	_assert(GameState.map_id=="ow_past" and main.world_view.is_pad_latched("past_icon_4"),"Hollow source return latched")
	for pad in main.world_view.map_data.pads:
		_assert(pad.kind=="transition" and DataStore.maps.has(str(pad.target)),"All eight Past island icons lead to implemented maps")


func _check_past_ending(main) -> void:
	for flag in ["RIDDLE","ROOTKEY","ROOTGATE","FOUNDER","PAST_END"]: GameState.flags.erase(flag)
	for id in [37,38,39,40,41]: GameState.chests_open.erase(id)
	GameState.heal_all()
	main.world_view.load_map("deep_hollow",Vector2(212,39))
	GameState.px=212;GameState.py=7
	main.world_view.check_world_events()
	_assert(GameState.map_id=="hollow_b2" and main.world_view.is_pad_latched("b2_up"),"Contract stairs reach B2 latched")
	main.world_view.check_world_events()
	_assert(GameState.map_id=="hollow_b2","B2 arrival no bounce")
	var reach := _flood_fill_forest(main.world_view,Vector2(124,191))
	_assert(not _reach_near(reach,Vector2(204,79),18) and not _reach_near(reach,Vector2(124,7),6),"B2 riddle and key gates independently closed")
	for option in [0,2,3,-1]:
		_talk_reachable_npc(main,"riddle",reach)
		_drain_dialogue(main.dialogue_box)
		_assert(main.choice_menu.active and main.choice_menu.options.size()==4,"Riddle has exact four options")
		main.choice_menu.choose(option)
		_drain_dialogue(main.dialogue_box)
		_assert(not GameState.flags.has("RIDDLE"),"Wrong/cancel riddle cannot open roots")
	_talk_reachable_npc(main,"riddle",reach)
	_drain_dialogue(main.dialogue_box)
	main.choice_menu.choose(1)
	_drain_dialogue(main.dialogue_box)
	reach=_flood_fill_forest(main.world_view,Vector2(124,191))
	_assert(GameState.flags.has("RIDDLE") and _reach_near(reach,Vector2(204,79),18) and not _reach_near(reach,Vector2(124,7),6),"Frost Seed answer opens east key room only")
	GameState.px=116;GameState.py=39;GameState.face=1
	main.world_view.try_interact()
	_assert("keyhole" in main.dialogue_box._full_text.to_lower(),"North roots locked before key")
	_drain_dialogue(main.dialogue_box)
	for chest in main.world_view.map_data.chests:
		_assert(_reach_near(reach,main.world_view._entity_px(chest),18),"B2 chest reachable after riddle")
		main.world_view._open_chest(chest)
		_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("ROOTKEY") and GameState.gear_owned.has(22),"B2 key and Elder Charm rewards")
	GameState.px=116;GameState.py=39;GameState.face=1
	main.world_view.try_interact()
	_drain_dialogue(main.dialogue_box)
	_assert(GameState.flags.has("ROOTGATE") and _reach_near(_flood_fill_forest(main.world_view,Vector2(124,191)),Vector2(124,7),6),"Root Key opens route to B3")
	_assert(GameState.load_game() and GameState.flags.has("RIDDLE") and GameState.flags.has("ROOTKEY") and GameState.flags.has("ROOTGATE"),"B2 gates persist")
	GameState.px=124;GameState.py=7
	main.world_view.check_world_events()
	_assert(GameState.map_id=="hollow_b3" and main.world_view.is_pad_latched("b3_up"),"B3 stairs latched")
	reach=_flood_fill_forest(main.world_view,Vector2(124,191))
	_assert(_reach_near(reach,Vector2(124,31),18),"Founder reachable")
	for chest in main.world_view.map_data.chests:
		_assert(_reach_near(reach,main.world_view._entity_px(chest),18),"B3 chest reachable")
		main.world_view._open_chest(chest)
		_drain_dialogue(main.dialogue_box)
	_assert(GameState.gear_owned.has(23),"B3 First Light reward")
	_talk_reachable_npc(main,"crystal_seed",reach)
	_drain_dialogue(main.dialogue_box)
	GameState.px=124;GameState.py=31;main.world_view.run_cool=0
	main.world_view.check_world_events()
	_assert(main.dialogue_box.active and "great cave" in main.dialogue_box._full_text.to_lower(),"Founder source approach intro")
	_drain_dialogue(main.dialogue_box)
	_assert(main.battle_view.no_run and main.battle_view.foes[0].key=="founder_frost" and main.battle_view.foes[1].key=="deckhand","Founder + Deckhand source formation")
	for foe in main.battle_view.foes: foe.hp=0
	main.battle_view._after_ally()
	_assert(main.battle_view.b_after=="exec_transform" and main.battle_view.win_step==0,"All-dead Founder first formation cannot skip root phase")
	main._begin_boss_from_map("founder")
	_assert(not main.battle_view.exec_phase_two,"Founder retry resets phase")
	var add_hp: int=main.battle_view.foes[1].hp
	var hp_before := GameState.hp
	var en_before := GameState.en
	var gold_before := GameState.gold
	main.battle_view.foes[0].hp=0
	main.battle_view.foes[0].weak=4
	main.battle_view.foes[0].sunder_turns=3
	main.battle_view._after_skill_message("Hit","")
	_assert(main.battle_view.exec_phase_two and not GameState.flags.has("FOUNDER"),"Founder body death transforms without award")
	main.battle_view.step_confirm()
	_assert(main.battle_view.foes[0].key=="the_winter_root" and main.battle_view.foes[0].hp==620 and main.battle_view.foes[0].weak==0 and main.battle_view.foes[0].sunder_turns==0,"Winter Root full620HP/reset debuffs")
	_assert(main.battle_view.foes[1].hp==add_hp and GameState.hp==hp_before and GameState.en==en_before and GameState.gold==gold_before,"Root phase preserves add/party/resources")
	_win_future_fixture(main,"founder")
	_assert(GameState.flags.has("FOUNDER") and GameState.flags.has("PAST_END") and GameState.map_id=="village_a" and Vector2(GameState.px,GameState.py)==Vector2(124,119),"Source ending returns Village and saves Past end")
	_assert(main.finale_card.visible and main.world_view.paused,"Source To-be-continued card blocks movement")
	_assert(GameState.load_game() and GameState.flags.has("PAST_END") and GameState.map_id=="village_a","Ending save resumes safe Village")
	main._close_finale()
	_assert(not main.finale_card.visible and not main.world_view.paused,"Keep playing closes card")
	main.world_view.load_map("hollow_b3",Vector2(124,31))
	main.world_view.run_cool=0
	main.world_view.check_world_events()
	_assert(not main.battle_view.active and not main.dialogue_box.active,"Founder cannot repeat after saved defeat")
	GameState.px=124;GameState.py=191
	main.world_view.check_world_events()
	_assert(GameState.map_id=="hollow_b2" and main.world_view.is_pad_latched("b2_down"),"B3 return stairs latched")
	GameState.px=124;GameState.py=191
	main.world_view.check_world_events()
	_assert(GameState.map_id=="deep_hollow" and main.world_view.is_pad_latched("hollow_down"),"B2 return stairs latched")


func _check_art_sweep(main) -> void:
	SettingsManager.art_style="v2"
	for iid in range(1,16): _assert(AssetStore.get_inventory_icon(iid)!=null,"Consumable icon: "+str(iid))
	for gid in range(24): _assert(AssetStore.get_inventory_icon(gid,true)!=null,"Source gear icon: "+str(gid))
	for gid in range(100,108): _assert(AssetStore.get_inventory_icon(gid,true)!=null,"Godot gear icon: "+str(gid))
	for map_key in DataStore.maps:
		var md: Dictionary=DataStore.maps[map_key]
		if md.get("era","") not in ["future","past"] or int(md.get("width",0))!=32: continue
		for prop in md.get("visual_props",[]):
			_assert(AssetStore.get_contract_frame(str(prop.file))!=null,"Structure art: "+str(prop.file))
			if not str(prop.flag).is_empty():
				var a := AssetStore.get_contract_frame(str(prop.file),0)
				var b := AssetStore.get_contract_frame(str(prop.file),1)
				_assert(a.get_image().get_data()!=b.get_image().get_data(),"Gate states distinct: "+str(prop.file))
		for npc in md.get("npcs",[]):
			var role := str(npc.sprite)
			var props := {"site0":"mural","shrine_stone":"stone","switch_a":"lever","switch_b":"lever"}
			var prop_role := str(props.get(role,role))
			_assert(role=="crystal" or AssetStore.get_contract_frame(str(md.era)+"/"+prop_role+".png")!=null or AssetStore.get_v2_char_frame(role)!=null,"NPC art: "+role)
		for foe in md.get("foes",[])+md.get("bosses",[]):
			_assert(AssetStore.get_v2_foe_frame(str(foe.enemy))!=null,"Enemy art: "+str(foe.enemy))
	main.enter_world("village_a",Vector2(124,119))
	for iid in range(1,16):GameState.inv[iid]=2
	main.start_menu.open_menu()
	main.start_menu._mode="items";main.start_menu._refresh()
	_assert(main.start_menu._row_icons[0].visible,"Inventory icon visible")
	main.start_menu._mode="main";main.start_menu._refresh()
	for icon in main.start_menu._row_icons:_assert(not icon.visible,"Icons clear on menu mode change")
	main.start_menu.close_menu()
	main.shop_menu.open_shop("fenna_supplies")
	_assert(main.shop_menu._row_icons[0].visible,"Shop icon visible")
	main.shop_menu.active=false;main.shop_menu.visible=false
	SettingsManager.art_style="classic"
	_assert(AssetStore.get_inventory_icon(1)==null,"Classic style retains text UI")
	SettingsManager.art_style="v2"
