extends RefCounted
## Optional patrols use ordinary dungeon combat, respawn slots, art and skill patterns.
## Work from a private copy so these variants never change their original dungeons.
const NAMES := {
	"loot_box":"Unfinished Box", "pop_up_ad":"Missing Texture", "snowstorm_intern":"Draft Intern",
	"reef_crab":"Shelf Crab", "rimewisp":"Ink Wisp", "deckhand":"Stack Diver", "wisp":"Lost Page",
	"drone":"Relay Drone", "secbot":"Clockwork Guard", "stone_sentinel":"Gear Sentinel"
}

static func register(groups: Dictionary) -> void:
	for mid in groups:
		var room := DataStore.get_map(mid)
		if not room.is_empty():
			room.foes = groups[mid]

static func level_for(floor_no: int) -> int:
	# Sanctuary anchors F5/10/15/20/25/30 at levels 10/14/15/18/22/26.
	var levels := [7,10,14,15,18,22,26]
	var band := floor_no / 5
	return roundi(lerpf(levels[band], levels[band+1], (floor_no%5)/5.0))

static func variant(base: Dictionary, key: String, floor_no: int, count: int) -> Dictionary:
	var foe := base.duplicate()
	var lv := level_for(floor_no)
	var heavy := key in ["loot_box","reef_crab","stone_sentinel"]
	var hp := 5*lv + 10 if heavy else 4*lv + 8
	foe.name = NAMES[key]
	foe.hp = roundi(hp * (0.72 if count == 3 else 1.0))
	foe.atk = lv + (3 if count == 3 else 6)
	foe.def = lv/2 + (2 if heavy else 0)
	foe.xp = lv + 2
	foe.gold = 2 + lv/3
	return foe
