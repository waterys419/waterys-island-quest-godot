extends Node
## Optional Windows Discord IPC. No save changes, tokens, or external requests.
const ADDON := "res://addons/discord_rich_presence/discord_rich_presence.gd"
const APPLICATION_ID := "1577412347998249010"
const SECRET_PLACES := {"moonpaw": "moonpaw"} # Map ID to boss enemy key.
var _secret_place := false
var client: Node
var _addon_retry := 0.0
var _addon_path := ADDON
var started_at: int = int(Time.get_unix_time_from_system())
var last_activity := {}
var battle: BattleView
var fight_started_at := 0
var practice_dummy := false
var elapsed := 0.0
var in_menu := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_client()


func _load_addon() -> Script:
	if not ResourceLoader.exists(_addon_path):
		print("Discord IPC: addon resource missing")
		return null
	return load(_addon_path)


func _start_client() -> void:
	var addon := _load_addon()
	if addon == null or not addon.can_instantiate():
		print("Discord IPC: addon unavailable, retry in 20s")
		_addon_retry = 20.0
		return
	client = addon.new()
	client.app_id = APPLICATION_ID
	add_child(client)
	_update_activity()

func _process(delta: float) -> void:
	if client == null:
		_addon_retry -= delta
		if _addon_retry <= 0.0:
			_start_client()
		return
	elapsed += delta
	# Direct world transitions bypass enter_world. Refresh on the first frame.
	if elapsed >= 1.0 or _secret_place != SECRET_PLACES.has(GameState.map_id):
		elapsed = 0.0
		_update_activity()

func set_in_menu(value: bool) -> void:
	in_menu = value
	battle = null
	_update_activity()


func start_battle(view: BattleView, dummy := false) -> void:
	battle = view
	practice_dummy = dummy
	fight_started_at = int(Time.get_unix_time_from_system())
	_update_activity()


func end_battle(_outcome: String, _slot: int) -> void:
	battle = null
	_update_activity()


func _battle_details() -> String:
	for foe in battle.foes:
		if foe.key in SECRET_PLACES.values():
			return "Practicing vs a secret boss" if practice_dummy or GameState.debug_room_active else "Fighting a secret boss"
	if practice_dummy:
		return "Practicing vs " + str(battle.foes[0].name)
	# Use the authored flag like boss music. Forced encounters can disable
	# escape locally. Live names follow transformations without resetting time.
	for foe in battle.foes:
		if DataStore.get_enemy(foe.key).get("no_run", false):
			return ("Practicing vs " if GameState.debug_room_active else "Fighting ") + str(foe.name)
	return "In battle"


func _update_activity() -> void:
	if client == null:
		print("Discord IPC: activity deferred until addon is available")
		return
	_secret_place = SECRET_PLACES.has(GameState.map_id)
	var map_name: String = str(DataStore.get_map(GameState.map_id).get("name", ""))
	if in_menu:
		map_name = "Main Menu"
	elif _secret_place:
		map_name = "Somewhere secret"
	elif GameState.debug_room_active and not GameState.in_spire_test():
		# The dummy creates a throwaway party on the starting map.
		map_name = str(DataStore.get_map("debug_room").get("name", "Debug Room"))
	var activity := activity_for_map(map_name)
	if is_instance_valid(battle) and not in_menu:
		# Keep the fight visible on compact cards that show only one line.
		# Use the same details-only format as exploration, with the boss first.
		var line := _battle_details()
		if not map_name.is_empty():
			line += " · " + map_name
		activity = {"details": line.left(128), "timestamps": {"start": fight_started_at}}
	if activity != last_activity:
		last_activity = activity
		client.set_activity(activity)


func activity_for_map(map_name: String) -> Dictionary:
	# Name/icon are owned by the Discord application, not invented here.
	var activity := {"timestamps": {"start": started_at}}
	if not map_name.is_empty():
		activity["details"] = map_name.left(128)
	return activity
