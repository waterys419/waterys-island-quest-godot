extends RefCounted
## One battle ledger; only settled charge belongs in save data.
static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ultimates.json"))
var bank: Dictionary = {}
var pending: Dictionary = {}
var earned: Dictionary = {}
var entered_alive: Array = []
var commands: Dictionary = {}
var guarded: Dictionary = {}
var spent: Dictionary = {}
var settled := false
var debug_epoch := 0
var assisted := false

static func clean(value: Variant) -> Dictionary:
	var result := {0:0,1:0,2:0}
	if not value is Dictionary: return result
	if value.has(3) or value.has("3"): result[3] = 0
	for mid in result:
		var raw: Variant = value.get(str(mid),value.get(mid,0))
		if (raw is int or raw is float) and is_finite(float(raw)):
			result[mid] = int(clampf(float(raw),0.0,float(data.charge.maximum)))
	return result

func begin(saved: Dictionary, living: Array, epoch: int, debug_on: bool) -> void:
	bank=clean(saved);entered_alive=living.duplicate();debug_epoch=epoch;assisted=debug_on
	pending.clear();earned.clear();commands.clear();guarded.clear();spent.clear();settled=false

func record(mid: int, token: String, useful: bool, perfects: int, critical: bool, guard: bool = false) -> void:
	if settled or assisted or mid not in entered_alive or commands.has(token): return
	commands[token]=true
	if not useful or (guard and guarded.has(mid)): return
	if guard: guarded[mid]=true
	var c: Dictionary=data.charge
	var bonus := mini(int(c.command_bonus_cap),maxi(0,perfects)*int(c.perfect)+(int(c.crit) if critical else 0))
	var gain := mini(int(c.action)+bonus,int(c.battle_action_cap)-int(earned.get(mid,0)))
	earned[mid]=int(earned.get(mid,0))+gain
	pending[mid]=mini(int(c.maximum)-int(bank.get(mid,0)),int(pending.get(mid,0))+gain)

func can_spend(mid: int) -> bool:
	return not settled and not spent.has(mid) and int(bank.get(mid,0))>=int(data.charge.maximum)

func spend(mid: int) -> bool:
	if not can_spend(mid): return false
	bank[mid]=int(bank[mid])-int(data.charge.maximum);spent[mid]=true
	return true

func finish(victory: bool, epoch: int, debug_on: bool) -> Dictionary:
	if settled: return bank.duplicate()
	settled=true
	if victory and not assisted and not debug_on and epoch==debug_epoch:
		for mid in entered_alive:
			bank[mid]=mini(int(data.charge.maximum),int(bank.get(mid,0))+int(pending.get(mid,0))+int(data.charge.victory))
	pending.clear()
	return bank.duplicate()
