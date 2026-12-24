extends RefCounted
signal ring_judged(grade: String)
## One command, one fresh press. Clock supplied by caller, independent of rendering.
const IMPACT := 0.8
const EPSILON := 0.0000001
const GAP := 0.12
var button := 0
var count := 1
var ultimate := false
var gap_left := 0.0
var results: Array[String] = []
var button_history: Array[int] = []
var random := RandomNumberGenerator.new()

func configure(buttons: int, previous: int, rng: RandomNumberGenerator) -> void:
    count = clampi(buttons, 1, 4)
    random = rng
    button = choose_button(previous, random)
    button_history.append(button)

static func choose_button(previous: int, rng: RandomNumberGenerator) -> int:
    if previous < 0: return rng.randi_range(0, 3)
    var pick := rng.randi_range(0, 2)
    return pick + 1 if pick >= previous else pick

var elapsed := 0.0
var mode := "normal"
var armed := false
var used := false
var finished := false
var paused := false
var result := "Miss"
var bonus_window := 0.0 # Extra Good window from gear (four Spire set pieces).

func good_window() -> float:
    return (0.25 if mode == "wide" else 0.15) + maxf(0.0, bonus_window)

func perfect_window() -> float:
    return 0.10 if mode == "wide" else 0.06

func grade(at: float) -> String:
    var distance := absf(at - IMPACT)
    if distance <= perfect_window() + EPSILON: return "Perfect"
    if distance <= good_window() + EPSILON: return "Good"
    return "Miss"

func release() -> void:
    if not paused and not finished and gap_left <= 0: armed = true

func press(echo: bool = false) -> void:
    press_button(button, echo)

func press_button(pressed_button: int, echo: bool = false) -> void:
    if paused or finished or gap_left > 0 or used or not armed or echo or mode == "auto": return
    used = true
    armed = false
    result = grade(elapsed) if pressed_button == button else "Miss"
    ring_judged.emit(result)

func advance(delta: float) -> void:
    if paused or finished: return
    if gap_left > 0:
        gap_left = maxf(0.0, gap_left - maxf(0.0, delta))
        if gap_left <= EPSILON:
            gap_left = 0.0
            var choices: Array[int] = []
            for candidate in range(4):
                if candidate not in button_history: choices.append(candidate)
            button = choices[random.randi_range(0, choices.size()-1)]
            button_history.append(button)
            elapsed = 0.0
            armed = false
            used = false
            result = "Miss"
        return
    elapsed += maxf(0.0, delta)
    var deadline := IMPACT if mode == "auto" else IMPACT + good_window()
    # Keep the inclusive late boundary open to input exactly at the deadline.
    if elapsed > deadline + EPSILON:
        if mode == "auto": result = "Good"
        if not used: ring_judged.emit(result)
        results.append(result)
        finished = results.size() >= count
        if not finished: gap_left = GAP

func set_paused(value: bool) -> void:
    paused = value
    armed = false # Focus changes never manufacture a fresh press.

func multiplier() -> float:
    if not finished: return score(result)
    if count > 1 and results.all(func(value): return value == "Perfect"): return 1.6
    var total := 0.0
    for value in results: total += score(value)
    return total / maxf(1, results.size())

static func score(value: String) -> float:
    return 1.5 if value == "Perfect" else (1.25 if value == "Good" else 1.0)

func summary() -> String:
    if results.is_empty() or results.all(func(value): return value == result): return result
    return "Mixed"

static func sound_key(ring_result: String, _chain_results: Array, on_blow: bool, automatic: bool, critical: bool = false) -> String:
    if on_blow: return "qte_crit" if critical else ""
    if automatic: return ""
    return {"Miss":"qte_miss", "Good":"qte_good", "Perfect":"qte_perfect"}.get(ring_result, "")
