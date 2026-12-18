extends RefCounted
static var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/title_screens.json"))
static func variant_for_hour(hour:int)->String:
	var h:=posmod(hour,24)
	return "day" if h>=int(data.day_start_hour) and h<int(data.night_start_hour) else "night"
