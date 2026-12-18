extends RefCounted
## Deterministic ultimate math: one aggregate damage budget, no crit/random roll.
static func damage(base_power: int, attack: int, defence: int, scale: float, timing: float,
		weakness: bool, shell_bonus: int, pep: bool, debug_multiplier: int, hp: int,
		phase_max: int = 0, boss_cap: float = 0.2, hp_floor: int = 0) -> int:
	var base := base_power+attack+1+shell_bonus # midpoint of normal 0..2 roll
	if pep: base += base/2
	base=maxi(1,base-defence)
	var total := maxi(1,int(base*scale*(1.5 if weakness else 1.0)*clampf(timing,1.0,1.6)))*debug_multiplier
	if phase_max>0: total=mini(total,maxi(0,int(phase_max*boss_cap)))
	return clampi(total,0,maxi(0,hp-hp_floor))

static func strikes(total: int, count: int) -> Array[int]:
	var result: Array[int]=[]
	count=maxi(1,count)
	for i in range(count): result.append(total/count+(1 if i<total%count else 0))
	return result

static func heal_fraction(ability: Dictionary, timing: float) -> float:
	var base := float(ability.get("heal",0.0))
	return lerpf(base,float(ability.get("heal_perfect",base)),clampf((timing-1.0)/0.6,0.0,1.0))
