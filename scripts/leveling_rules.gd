extends RefCounted
static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/leveling.json"))
static func threshold(level: int) -> int:
	return int(data.xp_thresholds[clampi(level,1,int(data.cap))-1])
static func stat(base: int, growth: float, level: int) -> int:
	return base+int(floor(growth*(clampi(level,1,int(data.cap))-1)))
static func learned(role: String, level: int) -> Array[int]:
	var result:Array[int]=[]
	for row in data.learning.get(role,[]):
		if level>=int(row.level):result.append(int(row.skill))
	return result
static func next_skill(role: String, level: int) -> Dictionary:
	for row in data.learning.get(role,[]):
		if int(row.level)>level:return row
	return {}
static func effective(skill: Dictionary, role: String, level: int) -> Dictionary:
	if skill.is_empty():return {}
	var result:=skill.duplicate(true)
	if result.get("_level_effective",false):return result
	result._level_effective=true
	for gate in data.milestones.get(role,{}):
		var effect:Dictionary=data.milestones[role][gate]
		if level<int(gate) or int(effect.skill)!=int(skill.get("id",-1)):continue
		if effect.has("discount"):result.cost=maxi(1,int(result.get("cost",0))-int(effect.discount))
		if effect.get("party_heal",false):
			result.kind=5;result.target="party";result.heal_ratio=float(data.party_healing_ratio)
			result.desc="Restore HP to every living ally."
		if effect.get("ally_guard",false):
			result.target="ally"
			result.desc="Protect one living ally from the next hit."
	return result
static func migrated_progress(old_xp: float, level: int) -> float:
	return maxf(0.0,old_xp)*threshold(level)/float(8+4*level*level)
static func proportional(value: int, old_max: int, new_max: int) -> int:
	if value<=0:return 0
	return clampi(roundi(float(value)/maxi(1,old_max)*new_max),1,new_max)
