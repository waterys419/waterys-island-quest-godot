extends RefCounted
## Combat calculations only. No drawing, UI, input or scene dependencies.

# Also used by the inventory descriptions.
const SHELL_TURNS := 4
const SHELL_POWER := 4
const SHELL_HEALING := 6
const SHELL_BLOCK := 3
const SHELL_DODGE_TENTHS := 3

static func ally_damage(power: int, attack: int, defence: int, hp: int, magic: bool,
        shell: int, shell_active: bool, pep: bool, debug_multiplier: int, timing_multiplier: float = 1.0, weakness: bool = false, critical: bool = false) -> int:
    var damage := power + attack + randi() % 3
    if shell_active and ((shell == 4 and magic) or (shell == 6 and not magic)):
        damage += SHELL_POWER
    if pep:
        damage += damage / 2
    damage = maxi(1, damage - defence)
    return mini(hp, maxi(1, int(damage * (1.5 if weakness else 1.0) * (1.5 if critical else 1.0) * timing_multiplier)) * debug_multiplier)

static func enemy_hit(attack: int, extra: int, defence: int, weak: int,
        shell: int, shell_active: bool, guard: int, sanctuary: bool, protection: float = 0.0) -> Dictionary:
    var damage := attack + extra + randi() % 3
    if weak > 0:
        damage = damage / 2
    if shell_active and shell == 7:
        damage = maxi(1, damage - SHELL_BLOCK)
    damage = maxi(1, damage - defence / 2)
    var dodge := guard == 2 or (shell_active and shell == 8 and randi() % 10 < SHELL_DODGE_TENTHS)
    var reduction := maxf(0.5 if guard == 1 or sanctuary else 0.0, clampf(protection,0.0,1.0))
    if reduction > 0.0:
        damage = ceili(damage*(1.0-reduction))
    return {"damage": -1 if dodge else maxi(1, damage), "weak": maxi(0, weak - 1)}

static func next_living(hp: Array, start: int) -> int:
    var index := start
    while index < hp.size() and int(hp[index]) <= 0:
        index += 1
    return index

static func round_member(alive: bool, energy: int, max_energy: int, shell_turns: int) -> Dictionary:
    return {"energy": mini(max_energy, energy + 1) if alive else energy,
        "shell_turns": maxi(0, shell_turns - 1), "guard": 0}

static func healing_hp(hp: int, max_hp: int, amount: int, spirit_shell: bool) -> int:
    return clampi(hp + amount + (SHELL_HEALING if spirit_shell else 0), 0, max_hp)

static func element(value: Variant) -> String:
    var name := str(value).to_lower()
    return name if name in ["fire", "frost", "lightning", "light", "shadow"] else "neutral"

static func hits_weakness(attack_element: Variant, weak_to: Variant) -> bool:
    var attack := element(attack_element)
    return attack != "neutral" and attack == element(weak_to)

static func roll_crit(skill: Dictionary, rng: RandomNumberGenerator) -> bool:
    if int(skill.get("kind", 0)) not in [0,3,7]: return false
    var chance := float(skill.get("crit_chance", 0.08))
    if not is_finite(chance): chance = 0.08
    chance = clampf(chance, 0.0, 1.0)
    if chance <= 0.0: return false
    if chance >= 1.0: return true
    return rng.randf() < chance
