extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var adapter = load("res://scripts/discord_presence.gd").new()
	root.add_child(adapter)
	assert(adapter.client.app_id == "1577412347998249010")
	var start = adapter.started_at
	for id in root.get_node("DataStore").maps:
		root.get_node("GameState").map_id = id
		adapter._update_activity()
		var expected = root.get_node("DataStore").get_map(id).get("name", "")
		assert(adapter.client._wanted_activity.details == expected)
		assert(adapter.client._wanted_activity.timestamps.start == start)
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
	print("DISCORD_ADAPTER_OK: app ID, all map names, stable timestamp, headless no-op, READY/CLOSE/reconnect state, Debug Room fight")
	quit()
