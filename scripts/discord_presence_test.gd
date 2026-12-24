extends SceneTree
var activity_failed := false

func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var adapter = load("res://scripts/discord_presence.gd").new()
	root.add_child(adapter)
	assert(adapter.client.app_id == "1577412347998249010")
	adapter.set_in_menu(true)
	assert(adapter.client._wanted_activity.details == "Main Menu")
	adapter.set_in_menu(false)
	var start = adapter.started_at
	for id in root.get_node("DataStore").maps:
		root.get_node("GameState").map_id = id
		adapter._update_activity()
		var expected = root.get_node("DataStore").get_map(id).get("name", "")
		if id == "moonpaw": expected = "Somewhere secret"
		_expect_activity(adapter, expected, start)
	# Debug Room practice fight: the throwaway party sits on the start map, but the presence shows the room.
	var gs = root.get_node("GameState")
	gs.debug_room_active = true
	gs.map_id = "town_a"
	adapter._update_activity()
	assert(adapter.client._wanted_activity.details == "Debug Room")
	gs.debug_room_active = false
	adapter._update_activity()
	assert(adapter.client._wanted_activity.details == root.get_node("DataStore").get_map("town_a").get("name", ""))
	assert(not adapter.client._supported()) # Headless makes no IPC connections.
	adapter.client._handle_frame(1, {"cmd":"DISPATCH", "evt":"READY", "data":{}})
	assert(adapter.client._ready_received)
	adapter.client._handle_frame(2, {})
	assert(not adapter.client._ready_received)
	adapter.client.set_activity(adapter.activity_for_map("Turtle Town"))
	assert(adapter.client._activity_dirty)
	_test_ipc(adapter.client)
	if not _test_startup():
		quit(1)
		return
	_test_busy_endpoint()
	_test_relay()
	if not _test_battles() or activity_failed:
		quit(1)
		return
	print("DISCORD_ADAPTER_OK: maps, Main Menu, Debug Room, headless, handshake, split frames, activity, ping, retries, relay fallback")
	quit()


# Duplex fixture with deliberately short reads and no file length API.
class TestPipe:
	var replies := PackedByteArray()
	var written: Array[PackedByteArray] = []
	func get_buffer(count: int) -> PackedByteArray:
		var part := replies.slice(0, mini(count, 3))
		replies = replies.slice(part.size())
		return part
	func store_buffer(packet: PackedByteArray) -> bool:
		written.append(packet)
		return true
	func flush() -> void:
		pass
	func get_error() -> int:
		return OK


func _frame(opcode: int, json: String) -> PackedByteArray:
	var stream := StreamPeerBuffer.new()
	var bytes := json.to_utf8_buffer()
	stream.put_u32(opcode)
	stream.put_u32(bytes.size())
	stream.put_data(bytes)
	return stream.data_array


func _finish_io(client) -> void:
	var deadline := Time.get_ticks_msec() + 2000
	while client._worker and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		client._process(0.001)
	assert(client._worker == null)


func _test_ipc(client) -> void:
	var ready := _frame(1, '{"cmd":"DISPATCH","evt":"READY","data":{}}')
	var ping := _frame(3, '{"test":42}')
	var ack := _frame(1, '{"cmd":"SET_ACTIVITY","nonce":"0","evt":null}')
	var pipe := TestPipe.new()
	pipe.replies = ping + ready
	var reply = client._exchange(pipe, 0, "{}".to_utf8_buffer(), "")
	assert(reply.body.evt == "READY" and pipe.written[1] == _frame(4, '{"test":42}'))
	pipe.replies = _frame(1, '{"cmd":"SET_ACTIVITY","nonce":"stale"}') + ack
	reply = client._exchange(pipe, 1, "{}".to_utf8_buffer(), "0")
	assert(reply.body.nonce == "0" and pipe.replies.is_empty())
	pipe.replies = ready.slice(0, 5)
	assert(client._exchange(pipe, 0, PackedByteArray(), "").failure == "short header")
	pipe.replies = ready.slice(0, 9)
	assert(client._exchange(pipe, 0, PackedByteArray(), "").failure == "short payload")
	pipe.replies = PackedByteArray([1, 0, 0, 0, 255, 255, 255, 255])
	assert(client._exchange(pipe, 0, PackedByteArray(), "").failure == "oversized reply")
	pipe.replies = _frame(1, '{"evt":"ERROR","data":{"code":4000}}')
	reply = client._exchange(pipe, 1, PackedByteArray(), "0")
	assert(reply.body.evt == "ERROR")

	# Exercise the actual worker. Place each reply directly after the space
	# reserved for the client's request, then verify the exact written bytes.
	var file := FileAccess.create_temp(FileAccess.READ_WRITE)
	var hello := _frame(0, '{"v":1,"client_id":"1577412347998249010"}')
	var request := _frame(1, '{"cmd":"SET_ACTIVITY","args":{"pid":%d,"activity":{"details":"Café"}},"nonce":"0"}' % OS.get_process_id())
	var blank := PackedByteArray()
	blank.resize(hello.size())
	file.store_buffer(blank + ready)
	blank.resize(request.size())
	file.store_buffer(blank + ack)
	file.seek(0)
	client.set_activity({"details":"Café"})
	client._attach(file)
	_finish_io(client)
	assert(client._ready_received and client._pending_nonce.is_empty() and client._nonce == 1)
	file.seek(0)
	assert(file.get_buffer(hello.size()) == hello)
	file.seek(hello.size() + ready.size())
	assert(file.get_buffer(request.size()) == request)
	client._process(1.0)
	assert(client._worker == null)
	client._process(60.0)
	_finish_io(client)
	assert(client._pipe == null and not client._ready_received) # EOF on refresh

	# A delayed response cannot hold a frame or overwrite a newer activity.
	var gate := Semaphore.new()
	client._pipe = file
	client._worker = Thread.new()
	var started = client._worker.start(gate.wait)
	assert(started == OK)
	client.set_activity({"details":"Main Menu"})
	client._process(15.0)
	gate.post()
	assert(client._pipe == null and client._retry_left > 0)
	assert(client._wanted_activity.details == "Main Menu" and client._retired.size() == 1)
	var deadline := Time.get_ticks_msec() + 2000
	while not client._retired.is_empty() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		client._reap_workers()
	assert(client._retired.is_empty())


# Use the real FileAccess null return without touching the desktop or a live pipe.
class BusyEndpoint extends "res://addons/discord_rich_presence/discord_rich_presence.gd":
	var scans := 0
	var opens := 0
	var simulate_windows := true
	var launches := 0
	var child := {}

	func _launch_relay() -> Dictionary:
		launches += 1
		return child

	func _supported() -> bool:
		return simulate_windows or super._supported()

	func _open_endpoint(index: int) -> FileAccess:
		if index == 0:
			scans += 1
		opens += 1
		return FileAccess.open("res://missing-test-discord-pipe", FileAccess.READ)


func _test_startup() -> bool:
	# The first launch must not depend on an unpaused scene or an idle tick.
	var busy := BusyEndpoint.new()
	busy.app_id = "1577412347998249010"
	paused = true
	root.add_child(busy)
	var immediate := busy.launches == 1 and busy.scans == 1 and busy.can_process()
	paused = false
	busy.free()
	if not immediate:
		print("FAIL: relay did not start synchronously on a paused tree")
		return false

	# A transient addon miss must retain the title state and create one client.
	var delayed = load("res://scripts/discord_presence.gd").new()
	delayed._addon_path = "res://missing-test-addon.gd"
	root.add_child(delayed)
	delayed.set_in_menu(true)
	delayed._process(19.0)
	delayed._addon_path = delayed.ADDON
	var waiting: bool = delayed.client == null and delayed.is_processing()
	delayed._process(1.0)
	delayed._process(20.0)
	var recovered: bool = delayed.get_child_count() == 1 \
			and delayed.client._wanted_activity.details == "Main Menu"
	delayed.free()
	if not waiting or not recovered:
		print("FAIL: deferred addon did not recover the current activity")
		return false
	print("DISCORD_STARTUP_OK: immediate attempt, paused tree, delayed addon, title restored")
	return true


func _test_busy_endpoint() -> void:
	var busy := BusyEndpoint.new()
	busy.app_id = "1577412347998249010"
	root.add_child(busy)
	assert(busy.is_processing())
	busy._process(0.0)
	assert(busy.scans == 1 and busy.opens == 10 and busy._pipe == null)
	for i in 24:
		busy._process(2.0)
		assert(busy.scans == i + 1)
		busy._process(0.5)
		assert(busy.scans == i + 2, "null opens must retry every 2.5 seconds")
	assert(busy.launches == 2) # At 0 and 60 seconds, never every scan.
	# Minute one ends on scan 25. The slower schedule continues indefinitely.
	for i in 60:
		busy._process(19.5)
		assert(busy.scans == 25 + i)
		busy._process(0.5)
		assert(busy.scans == 26 + i)
	assert(busy.opens == 850 and busy._worker == null)
	busy.connect_now()
	busy._process(0.0)
	busy._process(2.5)
	assert(busy.scans == 87)
	busy.free()


func _test_relay() -> void:
	var client := BusyEndpoint.new()
	client.app_id = "1577412347998249010"
	client.simulate_windows = false
	client._try_connect()
	assert(client.launches == 0 and client.opens == 0)
	client.simulate_windows = true
	var file := FileAccess.create_temp(FileAccess.READ_WRITE)
	client.child = {"stdio":file, "stderr":FileAccess.create_temp(FileAccess.READ_WRITE), "pid":0}
	root.add_child(client)
	client._process(0.0)
	assert(client.launches == 1 and client._using_relay and client.scans == 0)
	# The relay closed before READY. The direct scan must run even as
	# PowerShell stays on cooldown. No second process on a quick retry.
	_finish_io(client)
	assert(not client._using_relay and client._pipe == null)
	client._process(0.1)
	assert(client.scans == 1 and client.launches == 1)
	client._process(2.5)
	assert(client.scans == 2 and client.launches == 1)
	# Starting a child once a minute must not restart fast direct retries.
	client._process(60.0)
	assert(client.launches == 2)
	_finish_io(client)
	client._process(0.1)
	assert(client.scans == 3 and client._open_failures == 3)
	client._process(2.5)
	assert(client.scans == 3)
	client.free()


# Compare the entire payload so state, image keys and hover text cannot leak names.
func _expect_activity(adapter, details: String, stamp: int) -> void:
	var actual = adapter.client._wanted_activity
	if actual != {"details": details, "timestamps": {"start": stamp}}:
		activity_failed = true
		push_error("Unexpected presence for %s: %s" % [details, actual])


func _test_secret(main, gs) -> bool:
	var mere = load("res://scripts/moonpaw.gd")
	var world = main.world_view
	var adapter = main.discord_presence
	var battle = main.battle_view
	main.enter_world("forest_b", Vector2(100, 183))
	var woods = adapter.client._wanted_activity
	gs.face = 0
	assert(world.try_interact() and gs.map_id == mere.ID)
	adapter._process(0.01)
	_expect_activity(adapter, "Somewhere secret", adapter.started_at)
	for x in [320, 48]:
		gs.px = x
		gs.py = 107
		assert(world.try_interact())
		assert(mere.bells_rung() == (1 if x == 320 else 2))
		adapter._process(1.1)
		_expect_activity(adapter, "Somewhere secret", adapter.started_at)
	mere.tick(world, 1.0)
	assert(battle.active and battle.active_boss_id == mere.ID)
	_expect_activity(adapter, "Fighting a secret boss · Somewhere secret", adapter.fight_started_at)
	battle._lose_battle()
	battle.step_confirm()
	assert(not battle.active and gs.map_id == mere.ID)
	_expect_activity(adapter, "Somewhere secret", adapter.started_at)
	gs.px = 184
	gs.py = 47
	assert(world.try_interact() and battle.active)
	_expect_activity(adapter, "Fighting a secret boss · Somewhere secret", adapter.fight_started_at)
	gs.heal_all()
	battle._damage_foe(0, 9999, true, "frost")
	for i in 12:
		if not battle.active: break
		battle._advance_win()
	assert(not battle.active and gs.flags.has(mere.WON))
	_expect_activity(adapter, "Somewhere secret", adapter.started_at)
	gs.px = 184
	gs.py = 195
	world.run_cool = 0
	world.check_world_events()
	adapter._process(0.01)
	assert(gs.map_id == "forest_b" and adapter.client._wanted_activity == woods)
	if activity_failed: return false
	print("SECRET_PRESENCE_OK")
	return true


func _test_battles() -> bool:
	var gs = root.get_node("GameState")
	var data = root.get_node("DataStore")
	gs.save_path = "user://presence_test_%d.json" % Time.get_ticks_usec()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	gs.new_game(0, false)
	gs.lv = 30
	gs.heal_all()
	var adapter = main.discord_presence
	var client = adapter.client
	var battle = main.battle_view
	adapter.started_at = 100
	if not _test_secret(main, gs):
		main.free()
		return false
	gs.new_game(0, false)
	gs.lv = 30
	gs.heal_all()
	# Enter through proximity and dialogue, like the release-ag screenshot.
	main.enter_world("old_forest", Vector2(-1, -1))
	var world = main.world_view
	var pos = world._entity_px(world.map_data.bosses[0])
	gs.px = pos.x
	gs.py = pos.y
	world.run_cool = 0
	world.check_world_events()
	assert(main.dialogue_box._action_tag == "start_boss:thornhorn")
	for i in 50:
		if not main.dialogue_box.active: break
		main.dialogue_box.advance()
	assert(battle.active_boss_id == "thornhorn" and battle.msg1 == "2 foes block the way!")
	assert(battle.foes[0].key == "thornhorn" and battle.foes[1].key == "thornling")
	var intro = client._wanted_activity
	assert(intro.details == "Fighting Thornhorn · Old Mossback Woods" and not intro.has("state"), str(intro))
	assert(intro.timestamps.start > 100)
	for i in 30: adapter._process(1.0)
	assert(client._wanted_activity == intro)
	battle.battle_ended.emit("run", 254)
	assert(client._wanted_activity == adapter.activity_for_map("Old Mossback Woods"))
	var ids := {}
	for map_id in data.maps:
		var location = data.maps[map_id]
		for boss in location.get("bosses", []):
			main.enter_world(map_id, Vector2(-1, -1))
			var before = client._wanted_activity
			var name = data.get_enemy(boss.enemy).name
			assert(not name.is_empty())
			ids[boss.id] = name
			main._begin_boss_from_map(boss.id)
			var fight = client._wanted_activity
			var expected = "Fighting " + name + " · " + location.name
			if boss.id == "moonpaw": expected = "Fighting a secret boss · Somewhere secret"
			_expect_activity(adapter, expected, adapter.fight_started_at)
			assert(not fight.has("state") and fight.timestamps.start > 100)
			client._activity_dirty = false
			adapter._process(1.1)
			assert(not client._activity_dirty)
			if boss.id in ["exec", "founder", "kingbat"]:
				if boss.id == "kingbat":
					battle._damage_foe(0, 9999, false)
				else:
					battle.foes[0].hp = 0
				battle._after_ally()
				if boss.id != "kingbat": battle.step_confirm()
				adapter._process(1.1)
				assert(client._wanted_activity.details == "Fighting " + battle.foes[0].name + " · " + location.name)
				assert(client._wanted_activity.details != fight.details)
				assert(client._wanted_activity.timestamps == fight.timestamps)
			battle.battle_ended.emit("run", 254)
			assert(client._wanted_activity == before and before.timestamps.start == 100)
	assert(ids.size() == 23)
	main.enter_world("town_a", Vector2(-1, -1))
	var town = client._wanted_activity
	main._on_start_battle("bat", 255, Vector2.ZERO)
	assert(client._wanted_activity.details == "In battle · " + town.details)
	battle.battle_ended.emit("win", 255)
	assert(client._wanted_activity == town)
	gs.save_game()
	main.enter_world("spire_f30_arena", Vector2(-1, -1))
	main._begin_boss_from_map("boss_the_patch_notes")
	battle.battle_ended.emit("lose", 254)
	assert(client._wanted_activity == town)
	battle.begin_battle_group(["bat", "kingbat"], 254)
	assert(client._wanted_activity.details == "Fighting " + ids.kingbat + " · " + town.details)
	main._show_title()
	assert(client._wanted_activity == adapter.activity_for_map("Main Menu"))
	var room = main.debug_room
	room.active = true
	gs.debug_room_active = true
	main.enter_world("debug_room", Vector2(-1, -1))
	room.start_fight()
	assert(client._wanted_activity.details == "Practicing vs Practice Bag · Debug Room")
	room.battle._leave("run")
	assert(client._wanted_activity == adapter.activity_for_map("Debug Room"))
	battle.begin_battle_group(["moonpaw"], 254, "moonpaw")
	_expect_activity(adapter, "Practicing vs a secret boss · Debug Room", adapter.fight_started_at)
	adapter.start_battle(battle, true)
	_expect_activity(adapter, "Practicing vs a secret boss · Debug Room", adapter.fight_started_at)
	battle.battle_ended.emit("run", 254)
	_expect_activity(adapter, "Debug Room", adapter.started_at)
	# Practice warps use a sandbox checkpoint and the actual dungeon name.
	main.enter_world("spire_f30_arena", Vector2(-1, -1))
	gs.checkpoint_spire_test()
	main._begin_boss_from_map("boss_the_patch_notes")
	var arena = data.get_map("spire_f30_arena").name
	assert(client._wanted_activity.details == "Practicing vs " + ids.boss_the_patch_notes + " · " + arena)
	battle.foes[0].name = "é".repeat(150)
	adapter._update_activity()
	assert(client._wanted_activity.details.length() == 128)
	battle.battle_ended.emit("run", 254)
	assert(client._wanted_activity == adapter.activity_for_map(arena))
	assert(adapter.activity_for_map("é".repeat(150)).details.length() == 128)
	main.free()
	print("BATTLE_PRESENCE_OK ", ids.size(), " bosses, phases, practice, regular, win/run/lose/title")
	return true
