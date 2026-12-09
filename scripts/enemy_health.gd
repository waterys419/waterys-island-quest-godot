class_name EnemyHealth
extends RefCounted

# Tune these two values together here; definitions remain unscaled source data.
const REGULAR_MULTIPLIER := 1.0
const BOSS_MULTIPLIER := 1.0

static func starting_hp(definition: Dictionary, fallback: int = 14,
		regular_multiplier: float = REGULAR_MULTIPLIER, boss_multiplier: float = BOSS_MULTIPLIER) -> int:
	# The shipped boss definitions (including transformed bodies) carry no_run;
	# their summoned ordinary adds do not inherit the encounter's boss status.
	var multiplier := boss_multiplier if bool(definition.get("no_run", false)) else regular_multiplier
	if not is_finite(multiplier) or multiplier <= 0:
		multiplier = 1.0
	return maxi(1, roundi(int(definition.get("hp", fallback)) * multiplier))
