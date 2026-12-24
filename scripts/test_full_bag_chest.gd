extends Node
## Opening an item chest with a full bag (9 max) used to mark the chest as
## open and say "You found" while giving nothing. The chest now stays closed.
var failures: Array[String] = []

func check(ok: bool, note: String) -> void:
	if not ok:
		failures.append(note)
		push_error("FULL_BAG_CHEST: " + note)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	AudioManager._headless = true
	GameState.save_path = "user://full_bag_chest_%d.json" % OS.get_process_id()
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var w = main.world_view
	GameState.new_game(0, false)
	w.load_map("cave_d", Vector2(28, 95))
	var chest: Dictionary = {}
	for c in w.map_data.chests:
		if c.kind == "item" and int(c.item_id) == 1: chest = c
	check(not chest.is_empty(), "the first grotto floor has a Sea Brew chest")
	var cid := int(chest.id)
	var said: Array = []
	w.trigger_dynamic.connect(func(_title, lines, _action): said.append(lines))
	GameState.inv[1] = 9
	w._open_chest(chest)
	check(not GameState.chests_open.has(cid), "full bag: the chest stays closed")
	check(int(GameState.inv[1]) == 9, "full bag: still 9 Sea Brews")
	check(not said.is_empty() and "9 max" in str(said[-1]), "full bag: the player is told the bag is full (%s)" % str(said))
	GameState.inv[1] = 9 - int(chest.amount)
	w._open_chest(chest)
	check(GameState.chests_open.has(cid) and int(GameState.inv[1]) == 9, "room in the bag: the chest opens and fills it")
	check("You found:" in str(said[-1]), "room in the bag: the usual found text")
	for f in failures: print("FAIL ", f)
	print("FULL_BAG_CHEST %s failures=%d" % ["OK" if failures.is_empty() else "FAILED", failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
