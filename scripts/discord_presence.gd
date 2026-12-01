extends Node
## Optional Windows Discord IPC. No save changes, tokens, or external requests.
const ADDON := "res://addons/discord_rich_presence/discord_rich_presence.gd"
const APPLICATION_ID := "1577412347998249010"
var client: Node
var started_at: int = int(Time.get_unix_time_from_system())
var last_map := ""
var elapsed := 0.0

func _ready() -> void:
	if not ResourceLoader.exists(ADDON):
		set_process(false)
		return
	client = load(ADDON).new()
	client.app_id = APPLICATION_ID
	add_child(client)
	_update_activity()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= 1.0:
		elapsed = 0.0
		_update_activity()

func _update_activity() -> void:
	var map_name: String = str(DataStore.get_map(GameState.map_id).get("name", ""))
	if map_name == last_map:
		return
	last_map = map_name
	client.set_activity(activity_for_map(map_name))

func activity_for_map(map_name: String) -> Dictionary:
	# Name/icon are owned by the Discord application, not invented here.
	var activity := {"timestamps": {"start": started_at}}
	if not map_name.is_empty():
		activity["details"] = map_name
	return activity
