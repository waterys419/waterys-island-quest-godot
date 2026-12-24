extends RefCounted
## Deterministic pixel choreography for boss (and enemy) battle animations.
## Coordinates use BattleMotion's 384x114 canvas; negative phase anticipates contact,
## phase 0 is impact, positive phase recovers/disperses.

const INK := Color("241a3d")
const CORE := Color("fffbe6")
const GOLD := Color("ffcf48")
const CRIMSON := Color("f03258")
const MAGENTA := Color("ff28d8")
const CYAN := Color("66e5ff")
const SEA := Color("28c8f0")
const DEEP_SEA := Color("2764db")
const MINT := Color("64ffae")
const VIOLET := Color("b46cff")
const FIRE := Color("ff6536")
const AMBER := Color("ffad42")
const STEEL := Color("c8d8ea")
const SHADOW := Color("19142b")

const BOSS_MOVES := {
	"boss_moonpaw": {"anim": "steel_punch", "color": GOLD, "melee": true, "big": false},
	"boss_old_mossback": {"anim": "rock_slam", "color": MINT, "melee": false, "big": true},
	"boss_shell_borer": {"anim": "steel_punch", "color": STEEL, "melee": true, "big": true},
	# Spire F5: The Placeholder
	"enemy_todo_attack": {"anim": "steel_punch", "color": STEEL, "melee": true, "big": false},
	"enemy_missing_texture": {"anim": "missing_texture", "color": MAGENTA, "melee": false, "big": true},
	"enemy_copy": {"anim": "copy_glitch", "color": MINT, "melee": true, "big": false},
	# King Bat / Vampire Lord
	"enemy_velvet_bite": {"anim": "velvet_bite", "color": CRIMSON, "melee": true, "big": true},
	"enemy_cape_guard": {"anim": "cape_guard", "color": VIOLET, "melee": false, "big": false},
	"enemy_inhale": {"anim": "inhale_charge", "color": Color("96c0ff"), "melee": false, "big": false},
	"enemy_sonic_shriek": {"anim": "sonic_shriek", "color": CYAN, "melee": false, "big": true},
	"enemy_roost": {"anim": "roost_summon", "color": VIOLET, "melee": false, "big": false},
	"boss_kingbat_drain": {"anim": "fang_drain", "color": CRIMSON, "melee": true, "big": false},
	# Gull Captain
	"enemy_whistle": {"anim": "whistle_summon", "color": GOLD, "melee": false, "big": false},
	"boss_captain": {"anim": "cutlass_slash", "color": GOLD, "melee": true, "big": false},
	# Drill Foreman
	"enemy_wind_up": {"anim": "drill_charge", "color": AMBER, "melee": false, "big": false},
	"enemy_mega_drill": {"anim": "mega_drill", "color": FIRE, "melee": true, "big": true},
	"enemy_deploy_drone": {"anim": "tech_summon", "color": CYAN, "melee": false, "big": false},
	"enemy_drill": {"anim": "drill_pierce", "color": AMBER, "melee": true, "big": false},
	# Shade Warden
	"enemy_candle_wisp": {"anim": "flame_summon", "color": FIRE, "melee": false, "big": false},
	"boss_warden": {"anim": "soul_siphon", "color": VIOLET, "melee": false, "big": false},
	# Frost Overseer
	"enemy_scan": {"anim": "scan_lock", "color": CRIMSON, "melee": false, "big": false},
	"enemy_laser": {"anim": "crimson_laser", "color": CRIMSON, "melee": false, "big": true},
	"enemy_backup": {"anim": "tech_summon", "color": CYAN, "melee": false, "big": false},
	"boss_frost_overseer": {"anim": "frost_beam", "color": CYAN, "melee": false, "big": false},
	# Season Golem
	"enemy_gift_slam": {"anim": "gift_slam", "color": Color("ff5c7a"), "melee": true, "big": false},
	"enemy_buy_pass": {"anim": "gold_heal", "color": GOLD, "melee": false, "big": false},
	"enemy_finale_warning": {"anim": "charge_aura", "color": Color("ff80b5"), "melee": false, "big": false},
	"enemy_season_finale": {"anim": "season_finale", "color": Color("ff80b5"), "melee": false, "big": true},
	# HR Shade
	"enemy_cold_memo": {"anim": "paper_shard", "color": CYAN, "melee": false, "big": false},
	"enemy_review": {"anim": "review_storm", "color": CRIMSON, "melee": false, "big": true},
	"enemy_manager": {"anim": "corp_summon", "color": VIOLET, "melee": false, "big": false},
	# VP Frostbyte & Frostbyte EX
	"enemy_cost_cutting": {"anim": "scissor_slash", "color": CRIMSON, "melee": true, "big": false},
	"enemy_security": {"anim": "tech_summon", "color": CYAN, "melee": false, "big": false},
	"enemy_q3_freeze": {"anim": "frost_wave", "color": CYAN, "melee": false, "big": true},
	"boss_vp_frostbyte": {"anim": "frost_slash", "color": CYAN, "melee": true, "big": false},
	"enemy_frostbyte_ex": {"anim": "mech_transform", "color": CYAN, "melee": false, "big": true},
	"enemy_takeover": {"anim": "mech_slam", "color": SEA, "melee": true, "big": false},
	"enemy_charge_up": {"anim": "charge_aura", "color": CRIMSON, "melee": false, "big": false},
	"enemy_projection": {"anim": "chart_beam", "color": CRIMSON, "melee": false, "big": true},
	"enemy_layoff_laser": {"anim": "crimson_laser", "color": CRIMSON, "melee": false, "big": true},
	# Thornhorn
	"enemy_gore": {"anim": "horn_gore", "color": MINT, "melee": true, "big": false},
	"enemy_paw_ground": {"anim": "dust_charge", "color": AMBER, "melee": false, "big": false},
	"enemy_stampede": {"anim": "stampede", "color": AMBER, "melee": true, "big": true},
	"enemy_roar": {"anim": "nature_summon", "color": MINT, "melee": false, "big": false},
	# First Mate Grudge
	"enemy_audit": {"anim": "coin_steal", "color": GOLD, "melee": false, "big": false},
	"enemy_raise_anchor": {"anim": "anchor_charge", "color": STEEL, "melee": false, "big": false},
	"enemy_anchor_drop": {"anim": "anchor_drop", "color": STEEL, "melee": false, "big": true},
	"enemy_all_hands": {"anim": "whistle_summon", "color": GOLD, "melee": false, "big": false},
	"enemy_tusk_jab": {"anim": "tusk_jab", "color": Color("ffe2a8"), "melee": true, "big": false},
	# Frost Wraith
	"enemy_chill_touch": {"anim": "chill_drain", "color": CYAN, "melee": true, "big": false},
	"enemy_frost_breath": {"anim": "inhale_charge", "color": CYAN, "melee": false, "big": false},
	"enemy_frost_nova": {"anim": "frost_nova", "color": CYAN, "melee": false, "big": true},
	"enemy_rime_wisp": {"anim": "frost_summon", "color": CYAN, "melee": false, "big": false},
	# Founder Frost & The Winter Root
	"enemy_fine_print": {"anim": "scissor_slash", "color": GOLD, "melee": false, "big": false},
	"enemy_hired": {"anim": "corp_summon", "color": GOLD, "melee": false, "big": false},
	"enemy_golden_pen": {"anim": "golden_pen", "color": GOLD, "melee": true, "big": true},
	"enemy_hostile_takeover": {"anim": "hostile_takeover", "color": CRIMSON, "melee": true, "big": true},
	"enemy_winter_root": {"anim": "root_transform", "color": CYAN, "melee": false, "big": true},
	"enemy_root_lash": {"anim": "root_lash", "color": MINT, "melee": true, "big": false},
	"enemy_seed_glow": {"anim": "seed_charge", "color": CORE, "melee": false, "big": false},
	"enemy_eternal_winter": {"anim": "eternal_winter", "color": CYAN, "melee": false, "big": true},
	"enemy_thaw_theft": {"anim": "thaw_theft", "color": MINT, "melee": false, "big": true},
	# Frost Scout
	"enemy_flag_audit": {"anim": "scan_lock", "color": AMBER, "melee": false, "big": false},
	"enemy_frost_beam": {"anim": "frost_beam", "color": CYAN, "melee": false, "big": true},
	"enemy_audit_backup": {"anim": "tech_summon", "color": CYAN, "melee": false, "big": false},
	"enemy_cooling_pulse": {"anim": "frost_wave", "color": CYAN, "melee": false, "big": false},
	# Cinderkeeper
	"enemy_shell_slam": {"anim": "shell_slam", "color": FIRE, "melee": true, "big": false},
	"enemy_shell_glow": {"anim": "ember_charge", "color": FIRE, "melee": false, "big": false},
	"enemy_ember_quake": {"anim": "ember_quake", "color": FIRE, "melee": false, "big": true},
	"enemy_wake_wisp": {"anim": "flame_summon", "color": AMBER, "melee": false, "big": false},
	# Spire F10: Clockwork Concierge
	"enemy_pendulum": {"anim": "pendulum_arc", "color": GOLD, "melee": true, "big": false},
	"enemy_pylons": {"anim": "pylon_hum", "color": CYAN, "melee": false, "big": false},
	"enemy_grand_chime": {"anim": "grand_chime", "color": GOLD, "melee": false, "big": true},
	"enemy_rewind": {"anim": "rewind_clock", "color": CYAN, "melee": false, "big": true},
	# Spire F15: Overdue Librarian
	"enemy_shush": {"anim": "shush_wave", "color": VIOLET, "melee": false, "big": false},
	"enemy_whisper": {"anim": "whisper_pages", "color": Color("d8c4ff"), "melee": false, "big": false},
	"enemy_book_drop": {"anim": "book_drop", "color": Color("ff8052"), "melee": false, "big": true},
	"enemy_silence": {"anim": "silence_slam", "color": CRIMSON, "melee": false, "big": true},
	# Spire F20: Tidebinder
	"enemy_tidal_slam": {"anim": "tidal_slam", "color": SEA, "melee": true, "big": true},
	"enemy_undertow": {"anim": "undertow", "color": DEEP_SEA, "melee": false, "big": false},
	"enemy_freezing_spray": {"anim": "freezing_spray", "color": CYAN, "melee": false, "big": true},
	"enemy_glacial_barrier": {"anim": "glacial_barrier", "color": Color("a3f3ff"), "melee": false, "big": false},
	"enemy_twin_surge": {"anim": "twin_surge", "color": SEA, "melee": false, "big": true},
	# Spire F25: Quality Assurance
	"enemy_cannot_reproduce": {"anim": "qa_stamp", "color": AMBER, "melee": false, "big": false},
	"enemy_regression": {"anim": "regression_grid", "color": CRIMSON, "melee": false, "big": true},
	# Spire F30: The Patch Notes
	"enemy_downtime": {"anim": "downtime_crash", "color": CRIMSON, "melee": false, "big": true},
	"enemy_update": {"anim": "patch_update", "color": MINT, "melee": false, "big": true},
	# Regular enemy shared specials
	"enemy_heal_friend": {"anim": "ally_heal", "color": MINT, "melee": false, "big": false},
	"enemy_complaint": {"anim": "complaint_memo", "color": Color("ff7088"), "melee": false, "big": false},
	"enemy_snatch": {"anim": "coin_steal", "color": GOLD, "melee": true, "big": false},
}

const REGULAR_ATTACKS := {
	"cold_spike": {"anim": "frost_bolt", "color": CYAN, "melee": false, "big": false},
	"cold_spike_drone": {"anim": "frost_beam", "color": CYAN, "melee": false, "big": false},
	"elder_mossling": {"anim": "splash_lunge", "color": MINT, "melee": true, "big": false},
	"elder_sprout": {"anim": "vine_whip", "color": MINT, "melee": true, "big": false},
	"heart_crawler": {"anim": "pincer_snap", "color": CRIMSON, "melee": true, "big": false},
	"mimic": {"anim": "mimic_chomp", "color": GOLD, "melee": true, "big": false},
	"moss_tortlet": {"anim": "shell_slam", "color": MINT, "melee": true, "big": false},
	"sap_droplet": {"anim": "splash_lunge", "color": MINT, "melee": true, "big": false},
	"sap_slime": {"anim": "splash_lunge", "color": MINT, "melee": true, "big": false},
	"shell_mite": {"anim": "chill_drain", "color": MINT, "melee": true, "big": false},
	"bat": {"anim": "fang_swoop", "color": VIOLET, "melee": true, "big": false},
	"crab": {"anim": "pincer_snap", "color": Color("ff7e52"), "melee": true, "big": false},
	"deckhand": {"anim": "cutlass_slash", "color": GOLD, "melee": true, "big": false},
	"drone": {"anim": "tech_zap", "color": CYAN, "melee": false, "big": false},
	"frost_mite": {"anim": "chill_drain", "color": CYAN, "melee": true, "big": false},
	"frost_seedling": {"anim": "frost_bolt", "color": Color("82e8ff"), "melee": false, "big": false},
	"gull": {"anim": "wing_swoop", "color": Color("ffe6a3"), "melee": true, "big": false},
	"ice_wolf": {"anim": "frost_bite", "color": CYAN, "melee": true, "big": false},
	"loot_box": {"anim": "mimic_chomp", "color": GOLD, "melee": true, "big": false},
	"manager": {"anim": "briefcase_whack", "color": VIOLET, "melee": true, "big": false},
	"mole": {"anim": "rock_slam", "color": AMBER, "melee": true, "big": false},
	"mossling": {"anim": "splash_lunge", "color": Color("54e08a"), "melee": true, "big": false},
	"pop_up_ad": {"anim": "glitch_popup", "color": MAGENTA, "melee": false, "big": false},
	"reef_crab": {"anim": "pincer_snap", "color": SEA, "melee": true, "big": false},
	"rimewisp": {"anim": "frost_bolt", "color": CYAN, "melee": false, "big": false},
	"root_crawler": {"anim": "root_drain", "color": MINT, "melee": true, "big": false},
	"secbot": {"anim": "tech_zap", "color": CRIMSON, "melee": false, "big": false},
	"shade": {"anim": "soul_siphon", "color": VIOLET, "melee": false, "big": false},
	"snowstorm_intern": {"anim": "paper_shard", "color": Color("94e8ff"), "melee": false, "big": false},
	"sprout": {"anim": "vine_whip", "color": Color("6ee868"), "melee": true, "big": false},
	"stone_sentinel": {"anim": "rock_slam", "color": STEEL, "melee": true, "big": false},
	"thornling": {"anim": "vine_whip", "color": MINT, "melee": true, "big": false},
	"wild_boarlet": {"anim": "tusk_charge", "color": AMBER, "melee": true, "big": false},
	"wisp": {"anim": "ember_bolt", "color": FIRE, "melee": false, "big": false},
}


static func spec(move_id: String, enemy_key := "") -> Dictionary:
	if BOSS_MOVES.has(move_id):
		return BOSS_MOVES[move_id]
	var boss_key := "boss_" + enemy_key
	if not enemy_key.is_empty() and BOSS_MOVES.has(boss_key):
		return BOSS_MOVES[boss_key]
	if not enemy_key.is_empty() and REGULAR_ATTACKS.has(enemy_key):
		return REGULAR_ATTACKS[enemy_key]
	if move_id == "enemy_drain":
		return {"anim": "fang_drain", "color": CRIMSON, "melee": true, "big": false}
	return {"anim": "steel_punch", "color": AMBER, "melee": true, "big": false}


static func has_move(move_id: String, enemy_key := "") -> bool:
	return BOSS_MOVES.has(move_id) or (not enemy_key.is_empty() and (BOSS_MOVES.has("boss_" + enemy_key) or REGULAR_ATTACKS.has(enemy_key)))


static func has_regular_attack(enemy_key: String) -> bool:
	return REGULAR_ATTACKS.has(enemy_key)


static func paint(m, hand: Vector2, ends: PackedVector2Array) -> void:
	var phase: float = m.phase
	var t := clampf(phase + 1.0, 0.0, 1.0)
	var u := clampf(phase, 0.0, 1.0)
	var col: Color = m.tint
	var anim: String = m.enemy_anim
	var first: Vector2 = ends[m.targets[0]]

	# Anticipation gleam on caster before impact
	if phase < 0.12:
		var glow := sin(PI * clampf(t * 1.15, 0.0, 1.0))
		if glow > 0.05:
			m._disc(hand, (10.0 if m.ultimate else 7.0) * glow, Color(col, 0.28))
			m._star(hand, (6.0 if m.ultimate else 4.5) * glow, col)

	match anim:
		"missing_texture":
			_missing_texture(m, hand, ends, t, u)
		"steel_punch":
			_steel_punch(m, hand, ends, t, u, col)
		"copy_glitch":
			_copy_glitch(m, hand, ends, t, u, col)
		"velvet_bite":
			_velvet_bite(m, hand, ends, t, u, col)
		"fang_drain", "chill_drain":
			_fang_drain(m, hand, ends, t, u, col)
		"cape_guard":
			_cape_guard(m, hand, ends, t, u, col)
		"inhale_charge":
			_inhale_charge(m, hand, t, u, col)
		"sonic_shriek":
			_sonic_shriek(m, hand, ends, t, u, col)
		"roost_summon", "whistle_summon", "tech_summon", "flame_summon", "corp_summon", "nature_summon", "frost_summon":
			_summon_fx(m, hand, ends, t, u, col, anim)
		"cutlass_slash", "frost_slash":
			_slash_fx(m, hand, ends, t, u, col, false)
		"scissor_slash":
			_slash_fx(m, hand, ends, t, u, col, true)
		"drill_charge", "charge_aura", "dust_charge", "anchor_charge", "seed_charge", "ember_charge", "pylon_hum":
			_charge_fx(m, hand, t, u, col, anim)
		"mega_drill":
			_mega_drill(m, hand, ends, t, u, col)
		"drill_pierce", "horn_gore", "tusk_jab", "golden_pen":
			_pierce_fx(m, hand, ends, t, u, col, anim)
		"soul_siphon", "thaw_theft":
			_siphon_fx(m, hand, ends, t, u, col, anim == "thaw_theft")
		"scan_lock":
			_scan_lock(m, hand, ends, t, u, col)
		"crimson_laser", "frost_beam":
			_laser_beam(m, hand, ends, t, u, col, anim == "frost_beam")
		"gift_slam", "book_drop", "anchor_drop":
			_heavy_drop(m, hand, ends, t, u, col, anim)
		"gold_heal":
			_gold_heal(m, hand, t, u, col)
		"season_finale":
			_season_finale(m, hand, ends, t, u)
		"paper_shard", "whisper_pages":
			_paper_fx(m, hand, ends, t, u, col, anim == "whisper_pages")
		"review_storm":
			_review_storm(m, hand, ends, t, u, col)
		"frost_wave", "freezing_spray":
			_frost_wave(m, hand, ends, t, u, col, anim == "freezing_spray")
		"frost_nova", "eternal_winter":
			_frost_nova(m, hand, ends, t, u, col, anim == "eternal_winter")
		"mech_slam", "shell_slam", "hostile_takeover":
			_heavy_slam(m, hand, ends, t, u, col, anim)
		"chart_beam":
			_chart_beam(m, hand, ends, t, u, col)
		"stampede":
			_stampede(m, hand, ends, t, u, col)
		"coin_steal":
			_coin_steal(m, hand, ends, t, u)
		"root_lash":
			_root_lash(m, hand, ends, t, u, col)
		"ember_quake":
			_ember_quake(m, hand, ends, t, u, col)
		"pendulum_arc":
			_pendulum_arc(m, hand, ends, t, u, col)
		"grand_chime":
			_grand_chime(m, hand, ends, t, u, col)
		"rewind_clock":
			_rewind_clock(m, hand, ends, t, u, col)
		"shush_wave":
			_shush_wave(m, hand, ends, t, u, col)
		"silence_slam":
			_silence_slam(m, hand, ends, t, u, col)
		"tidal_slam":
			_tidal_slam(m, hand, ends, t, u, col)
		"undertow":
			_undertow(m, hand, ends, t, u, col)
		"glacial_barrier":
			_glacial_barrier(m, hand, ends, t, u, col)
		"twin_surge":
			_twin_surge(m, hand, ends, t, u)
		"qa_stamp":
			_qa_stamp(m, hand, ends, t, u, col)
		"regression_grid":
			_regression_grid(m, hand, ends, t, u, col)
		"downtime_crash":
			_downtime_crash(m, hand, ends, t, u, col)
		"patch_update":
			_patch_update(m, hand, ends, t, u, col)
		"mech_transform", "root_transform":
			_transform_fx(m, hand, t, u, col, anim == "root_transform")
		"ally_heal":
			_ally_heal(m, hand, ends, t, u, col)
		"complaint_memo":
			_complaint_memo(m, hand, ends, t, u, col)
		"fang_swoop", "wing_swoop":
			_swoop_fx(m, hand, ends, t, u, col, anim == "fang_swoop")
		"pincer_snap":
			_pincer_snap(m, hand, ends, t, u, col)
		"tech_zap":
			_tech_zap(m, hand, ends, t, u, col)
		"frost_bolt", "ember_bolt":
			_element_bolt(m, hand, ends, t, u, col, anim == "ember_bolt")
		"frost_bite", "mimic_chomp":
			_chomp_fx(m, hand, ends, t, u, col, anim == "mimic_chomp")
		"briefcase_whack", "rock_slam", "tusk_charge":
			_bash_fx(m, hand, ends, t, u, col, anim)
		"splash_lunge":
			_splash_lunge(m, hand, ends, t, u, col)
		"glitch_popup":
			_glitch_popup(m, hand, ends, t, u, col)
		"vine_whip", "root_drain":
			_vine_whip(m, hand, ends, t, u, col, anim == "root_drain")
		_:
			_steel_punch(m, hand, ends, t, u, col)

	# Crisp evade swoosh when dodged
	if m.dodged and phase >= 0.0:
		_dodge_whoosh(m, first, u)


static func _rect(m, x: float, y: float, w: float, h: float, col: Color) -> void:
	m.pixels.fill_rect(Rect2i(roundi(x), roundi(y), maxi(1, roundi(w)), maxi(1, roundi(h))), col)


static func _box(m, center: Vector2, half: Vector2, col: Color, width := 0) -> void:
	var a := center - half
	var b := center + Vector2(half.x, -half.y)
	var c := center + half
	var d := center + Vector2(-half.x, half.y)
	m._line(a, b, col, width)
	m._line(b, c, col, width)
	m._line(c, d, col, width)
	m._line(d, a, col, width)


static func _impact_or_dodge(m, at: Vector2, u: float, radius: float, col: Color) -> void:
	if m.dodged or u <= 0.0 or u >= 1.0:
		return
	var saved: Color = m.tint
	m.tint = col
	m._burst(at, u, radius)
	m.tint = saved


static func _dodge_whoosh(m, at: Vector2, u: float) -> void:
	if u >= 0.95:
		return
	var shift := u * 18.0
	for i in range(3):
		var y := at.y - 8.0 + float(i) * 7.0
		var x0 := at.x + 8.0 - shift - float(i) * 3.0
		m._line(Vector2(x0, y), Vector2(x0 - 14.0 * (1.0 - u), y), CYAN, 0)
	m._arc(at - Vector2(6.0 + shift * 0.4, 0.0), 12.0 + u * 6.0, 2.5, 2.2, CORE)


# --- SPIRE F5: THE PLACEHOLDER ---

static func _missing_texture(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float) -> void:
	# Iconic magenta/black checkerboard glitch tiles sweeping across the party + RGB scanlines
	if m.phase < 0.0:
		for i in range(4):
			var off := Vector2(-8.0 - float(i) * 14.0 * t, sin(t * TAU * 2.0 + float(i)) * 12.0)
			_checker_patch(m, hand + off, 5, 2, 2)
		m._line(hand, ends[m.targets[0]].lerp(hand, 1.0 - t), MAGENTA, 1)
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.15:
			var travel := hand.lerp(p, smoothstep(0.1, 1.0, t))
			_checker_patch(m, travel, 4, 3, 2)
		if m.phase >= 0.0:
			var spread := 6.0 + u * 16.0
			var tile := 5 if u < 0.65 else 4
			_checker_patch(m, p + Vector2(-spread * 0.3, -spread * 0.2), tile, 4, 3)
			# Horizontal glitch scanlines
			for s in range(3):
				var sy := p.y - 14.0 + float(s) * 13.0 + sin(u * 20.0 + float(slot + s)) * 3.0
				var sw := (28.0 - u * 18.0)
				_rect(m, p.x - sw * 0.5, sy, sw, 2.0, MAGENTA if (s + slot) % 2 == 0 else CYAN)
			_impact_or_dodge(m, p, u, 20.0, MAGENTA)


static func _checker_patch(m, center: Vector2, cell: int, cols: int, rows: int) -> void:
	var x0 := center.x - float(cols * cell) * 0.5
	var y0 := center.y - float(rows * cell) * 0.5
	for r in range(rows):
		for c in range(cols):
			var col := MAGENTA if ((r + c) % 2 == 0) else SHADOW
			_rect(m, x0 + float(c * cell), y0 + float(r * cell), float(cell), float(cell), col)


static func _steel_punch(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.15:
			var fist := hand.lerp(p + Vector2(6.0, 0.0), smoothstep(0.15, 1.0, t))
			_rect(m, fist.x - 8.0, fist.y - 6.0, 15.0, 12.0, INK)
			_rect(m, fist.x - 7.0, fist.y - 5.0, 13.0, 10.0, col)
			_rect(m, fist.x - 6.0, fist.y - 4.0, 5.0, 3.0, CORE)
			for i in range(3):
				m._line(fist + Vector2(9.0, -4.0 + float(i) * 4.0), fist + Vector2(22.0, -4.0 + float(i) * 4.0), CORE if i == 1 else col, 0)
		if m.phase >= 0.0:
			var r := 7.0 + u * 14.0
			_box(m, p, Vector2(r, r * 0.8), col, 1)
			_impact_or_dodge(m, p, u, 22.0, GOLD)


static func _copy_glitch(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var box_pos := hand.lerp(p, smoothstep(0.12, 1.0, t))
		var pulse := 10.0 + sin(t * TAU * 2.0) * 3.0
		if m.phase < 0.25:
			_box(m, box_pos, Vector2(pulse, pulse * 0.8), col, 1)
			_box(m, box_pos + Vector2(3.0, -2.0), Vector2(pulse * 0.6, pulse * 0.5), MAGENTA, 0)
			m._line(hand, box_pos, Color(col, 0.7), 0)
		if m.phase >= 0.0:
			_box(m, p, Vector2(12.0 + u * 12.0, 10.0 + u * 8.0), col, 1)
			m._line(p - Vector2(12.0, 8.0), p + Vector2(12.0, 8.0), CORE, 1)
			_impact_or_dodge(m, p, u, 20.0, col)


# --- VAMPIRE LORD / KING BAT ---

static func _velvet_bite(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.0:
			var lunge := hand.lerp(p + Vector2(14.0, 0.0), t)
			m._arc(lunge, 16.0, 2.2, 2.0, col)
			m._line(hand, lunge, Color(VIOLET, 0.7), 1)
		var gap := lerpf(16.0, 2.0, clampf(t * 1.15, 0.0, 1.0)) if m.phase < 0.0 else lerpf(2.0, 12.0, u)
		if m.phase > -0.6 and m.phase < 0.65:
			# Upper & lower twin crimson fangs snapping shut
			for side: float in [-1.0, 1.0]:
				var fx := p.x + side * 7.0
				m._line(Vector2(fx - 2.0, p.y - gap - 6.0), Vector2(fx, p.y - gap + 3.0), CORE, 1)
				m._line(Vector2(fx + 2.0, p.y - gap - 6.0), Vector2(fx, p.y - gap + 3.0), col, 0)
				m._line(Vector2(fx - 2.0, p.y + gap + 6.0), Vector2(fx, p.y + gap - 3.0), CORE, 1)
				m._line(Vector2(fx + 2.0, p.y + gap + 6.0), Vector2(fx, p.y + gap - 3.0), col, 0)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 24.0, col)
			if not m.dodged:
				# Ruby siphon orbs streaming back to Vampire Lord
				for i in range(4):
					var f := clampf(u * 1.25 - float(i) * 0.14, 0.0, 1.0)
					var orb := p.lerp(hand, f) - Vector2(0.0, sin(f * PI) * 16.0)
					m._disc(orb, 3.5 * (1.0 - f * 0.5), col)
					m._disc(orb, 1.5, CORE)


static func _fang_drain(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.15:
			var cur := hand.lerp(p, smoothstep(0.1, 1.0, t))
			m._arc(cur + Vector2(8.0, 0.0), 14.0, 2.3, 1.9, col)
			m._star(cur, 5.0, CORE)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 18.0, col)
			if not m.dodged:
				for i in range(3):
					var f := clampf(u * 1.3 - float(i) * 0.16, 0.0, 1.0)
					var orb := p.lerp(hand, f) - Vector2(0.0, sin(f * PI) * 12.0)
					m._disc(orb, 3.0 * (1.0 - f * 0.4), col)
					m._disc(orb, 1.2, CORE)


static func _cape_guard(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	var c := ends[m.targets[0]]
	var p := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	# Sweeping twin violet bat-wings + guard emblem
	var span := 14.0 + sin(p * PI) * 16.0
	m._arc(c, span, -0.4, 2.4, col)
	m._arc(c, span, PI + 0.4, -2.4, col)
	m._ring(c, 12.0 + p * 14.0, Color(CORE, 1.0 - u * 0.6), p * TAU)
	var last := c + Vector2(0.0, -14.0)
	for v: Vector2 in [Vector2(12, -8), Vector2(9, 6), Vector2(0, 14), Vector2(-9, 6), Vector2(-12, -8), Vector2(0, -14)]:
		m._line(last, c + v * (0.65 + 0.35 * sin(p * PI)), col, 1)
		last = c + v * (0.65 + 0.35 * sin(p * PI))


static func _inhale_charge(m, hand: Vector2, t: float, u: float, col: Color) -> void:
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	var inward := 1.0 - prog
	for i in range(8):
		var a := float(i) * TAU / 8.0 + prog * 1.6
		var r1 := 8.0 + inward * 30.0
		var r0 := maxf(3.0, r1 - 12.0)
		m._line(hand + Vector2.from_angle(a) * r1, hand + Vector2.from_angle(a) * r0, col, 1)
		m._disc(hand + Vector2.from_angle(a) * r0, 2.0, CORE)
	m._ring(hand, 6.0 + inward * 20.0, col, prog * TAU)
	m._star(hand, 4.0 + prog * 6.0, CORE)


static func _sonic_shriek(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	# Concentric leftward soundwave crescents sweeping across the party
	for i in range(4):
		var w := clampf(prog * 1.4 - float(i) * 0.16, 0.0, 1.0)
		if w <= 0.02 or w >= 0.99:
			continue
		var r := 12.0 + w * 185.0
		m._arc(hand, r, PI - 0.65, -1.3, col if i % 2 == 0 else CORE)
	if m.phase >= 0.0:
		for slot in m.targets:
			var p := ends[slot]
			m._ring(p, 8.0 + u * 16.0, col, u * PI)
			_impact_or_dodge(m, p, u, 18.0, col)


# --- SUMMONS & CHARGES ---

static func _summon_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, anim: String) -> void:
	var dst := ends[m.targets[0]]
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	# Beam / notes / beacon arcing from caster to summoned slot
	var mid := hand.lerp(dst, clampf(t * 1.1, 0.0, 1.0)) - Vector2(0.0, sin(clampf(t, 0.0, 1.0) * PI) * 20.0)
	m._line(hand, mid, col, 1)
	m._star(mid, 6.0 * (1.0 - u * 0.5), CORE)
	# Destination sigil
	var rad := 10.0 + sin(prog * PI) * 16.0
	m._ring(dst, rad, col, prog * TAU)
	if anim == "tech_summon":
		_box(m, dst, Vector2(rad * 0.8, rad * 0.7), col, 1)
		m._line(Vector2(dst.x, maxf(4.0, dst.y - 45.0 * (1.0 - prog))), dst, CORE, 1)
	elif anim == "roost_summon" or anim == "whistle_summon":
		for i in range(3):
			var b := dst + Vector2((float(i) - 1.0) * 12.0, -14.0 * prog - float(i % 2) * 5.0)
			m._line(b - Vector2(5.0, 2.0), b, col, 1)
			m._line(b, b + Vector2(5.0, -2.0), col, 1)
	else:
		for i in range(5):
			var a := float(i) * TAU / 5.0 + prog * 3.0
			m._disc(dst + Vector2.from_angle(a) * (rad * 0.75), 2.5, CORE if i % 2 == 0 else col)


static func _charge_fx(m, hand: Vector2, t: float, u: float, col: Color, anim: String) -> void:
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	var pulse := sin(prog * PI)
	m._ring(hand, 10.0 + pulse * 16.0, col, prog * TAU * 2.0)
	m._ring(hand, 22.0 - prog * 14.0, CORE, -prog * TAU)
	if anim == "drill_charge" or anim == "pylon_hum":
		for i in range(6):
			var a := float(i) * TAU / 6.0 + prog * TAU * 1.5
			var pt := hand + Vector2.from_angle(a) * (10.0 + pulse * 10.0)
			m._line(hand, pt, col, 1)
			m._disc(pt, 2.5, CORE)
	elif anim == "anchor_charge":
		# Chain links rising upward
		var top_y := maxf(6.0, hand.y - 34.0 * prog)
		m._line(Vector2(hand.x, hand.y + 8.0), Vector2(hand.x, top_y), col, 2)
		m._arc(Vector2(hand.x, top_y + 6.0), 10.0, 0.3, -2.5, CORE)
	elif anim == "dust_charge":
		for i in range(5):
			var d := hand + Vector2(8.0 + float(i) * 5.0 * prog, 10.0 - float(i) * 3.0 * prog)
			m._disc(d, 4.5 * (1.0 - prog * 0.5), col)
	else:
		for i in range(6):
			var sp := hand + Vector2(cos(float(i) * 1.7 + prog * 5.0) * 14.0, 12.0 - prog * 28.0 - float(i) * 2.0)
			m._star(sp, 3.5 * pulse + 1.0, col if i % 2 == 0 else CORE)


static func _gold_heal(m, hand: Vector2, t: float, u: float, col: Color) -> void:
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	for i in range(3):
		var c := hand + Vector2((float(i) - 1.0) * 12.0, 8.0 - prog * 26.0 - float(i % 2) * 5.0)
		var r := 4.0 + sin(prog * PI) * 3.0
		m._line(c - Vector2(r, 0.0), c + Vector2(r, 0.0), MINT if i == 1 else col, 1)
		m._line(c - Vector2(0.0, r), c + Vector2(0.0, r), MINT if i == 1 else col, 1)
		m._disc(c, 1.5, CORE)
	m._ring(hand, 10.0 + prog * 18.0, col, prog * TAU)


# --- SLASHES, DRILLS & PIERCES ---

static func _slash_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, cross: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase > -0.8 and m.phase < 0.6:
			var q := smoothstep(-0.7, 0.45, m.phase)
			var ang := PI - 1.4 + 2.8 * q
			m._arc(p + Vector2(14.0, 0.0), 22.0, ang, -1.7, col)
			if cross:
				m._arc(p + Vector2(14.0, 0.0), 22.0, TAU - ang, 1.7, CORE)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 21.0, col)


static func _mega_drill(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	var rightmost := hand.x
	var leftmost := ends[m.targets[0]].x - 16.0
	for slot in m.targets:
		leftmost = minf(leftmost, ends[slot].x - 16.0)
	var prog := clampf((m.phase + 1.0) * 0.55, 0.0, 1.0)
	var tip := Vector2(lerpf(rightmost, leftmost, prog), hand.y)
	# Conical spinning drill head
	for i in range(6):
		var dx := float(i) * 5.0
		var half_h := 2.0 + float(i) * 2.4
		m._line(tip + Vector2(dx, -half_h), tip + Vector2(dx, half_h), STEEL if i % 2 == 0 else col, 1)
		var stripe := sin(prog * TAU * 4.0 + float(i)) * half_h * 0.6
		m._line(tip + Vector2(dx, stripe - 2.0), tip + Vector2(dx + 3.0, stripe + 2.0), CORE, 0)
	# Flying sparks & rock chunks
	for i in range(6):
		var sp := tip + Vector2(8.0 + float(i) * 7.0, sin(float(i) * 2.1 + prog * 14.0) * 14.0)
		m._star(sp, 3.0, GOLD if i % 2 == 0 else FIRE)
	if m.phase >= 0.0:
		for slot in m.targets:
			_impact_or_dodge(m, ends[slot], u, 24.0, col)


static func _pierce_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, anim: String) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.25:
			var tip := hand.lerp(p - Vector2(6.0, 0.0), smoothstep(0.1, 1.0, t))
			m._line(tip + Vector2(24.0, 0.0), tip, col, 2)
			m._line(tip + Vector2(20.0, 0.0), tip, CORE, 1)
			if anim == "drill_pierce":
				for i in range(3):
					var x := tip.x + 5.0 + float(i) * 6.0
					m._line(Vector2(x, tip.y - 5.0), Vector2(x + 3.0, tip.y + 5.0), STEEL, 0)
			elif anim == "golden_pen":
				m._star(tip, 6.0, GOLD)
				m._arc(p + Vector2(8.0, 0.0), 16.0, 2.4, -1.6, GOLD)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 22.0, col)


static func _siphon_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, warm: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var ribbon_col := AMBER if warm else col
		if m.phase < 0.15:
			var tip := hand.lerp(p, t)
			for i in range(6):
				var f := float(i) / 5.0
				var q := hand.lerp(tip, f) + Vector2(0.0, sin(f * TAU + t * 8.0) * 7.0)
				m._disc(q, 3.0, col)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 18.0, ribbon_col)
			if not m.dodged:
				for i in range(5):
					var f := clampf(u * 1.25 - float(i) * 0.12, 0.0, 1.0)
					var orb := p.lerp(hand, f) + Vector2(0.0, sin(f * PI * 2.0) * 10.0)
					m._disc(orb, 3.5 * (1.0 - f * 0.4), ribbon_col)
					m._disc(orb, 1.5, CORE)


# --- LOCK-ON & LASERS ---

static func _scan_lock(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var r := lerpf(24.0, 10.0, t) if m.phase < 0.0 else 10.0 + sin(u * PI * 3.0) * 3.0
		m._line(hand, p, Color(col, 0.45), 0)
		m._ring(p, r, col, t * PI + u * 2.0)
		# Reticle ticks
		m._line(p - Vector2(r + 5.0, 0.0), p - Vector2(r - 3.0, 0.0), CORE, 1)
		m._line(p + Vector2(r - 3.0, 0.0), p + Vector2(r + 5.0, 0.0), CORE, 1)
		m._line(p - Vector2(0.0, r + 5.0), p - Vector2(0.0, r - 3.0), CORE, 1)
		m._line(p + Vector2(0.0, r - 3.0), p + Vector2(0.0, r + 5.0), CORE, 1)


static func _laser_beam(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, frost: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.0:
			m._disc(hand, 4.0 + t * 7.0, col)
			m._disc(hand, 2.0 + t * 3.5, CORE)
			m._line(hand, hand.lerp(p, t), Color(col, 0.65), 1)
		else:
			var w := 3 if u < 0.45 else 1
			if u < 0.78:
				m._line(hand, p, col, w)
				m._line(hand, p, CORE, maxi(0, w - 2))
			if frost:
				for i in range(6):
					var a := float(i) * PI / 3.0 + u
					m._line(p, p + Vector2.from_angle(a) * (14.0 * (1.0 - u * 0.5)), CORE, 0)
			_impact_or_dodge(m, p, u, 25.0, col)


# --- HEAVY DROPS (GIFT, BOOK, ANCHOR) ---

static func _heavy_drop(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, anim: String) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var drop_y := lerpf(maxf(8.0, p.y - 68.0), p.y - 4.0, smoothstep(0.0, 1.0, t)) if m.phase < 0.0 else p.y - 4.0 - sin(u * PI) * 8.0
		var pos := Vector2(p.x, drop_y)
		if m.phase < 0.45:
			if anim == "gift_slam":
				_rect(m, pos.x - 10.0, pos.y - 10.0, 20.0, 18.0, col)
				_rect(m, pos.x - 2.0, pos.y - 10.0, 4.0, 18.0, GOLD)
				_rect(m, pos.x - 10.0, pos.y - 2.0, 20.0, 4.0, GOLD)
				_box(m, pos - Vector2(0.0, 1.0), Vector2(10.0, 9.0), INK, 0)
			elif anim == "book_drop":
				_rect(m, pos.x - 12.0, pos.y - 8.0, 24.0, 15.0, Color("6e2b2b"))
				_rect(m, pos.x - 10.0, pos.y - 6.0, 20.0, 11.0, col)
				_rect(m, pos.x - 9.0, pos.y + 3.0, 18.0, 3.0, CORE)
				_box(m, pos - Vector2(0.0, 0.5), Vector2(12.0, 7.5), INK, 0)
			else:
				# Heavy iron anchor
				m._line(Vector2(pos.x, maxf(4.0, pos.y - 22.0)), pos + Vector2(0.0, 8.0), STEEL, 2)
				m._line(pos + Vector2(-8.0, -8.0), pos + Vector2(8.0, -8.0), STEEL, 1)
				m._arc(pos + Vector2(0.0, 2.0), 11.0, 0.25, -2.6, col)
				m._ring(pos + Vector2(0.0, -13.0), 3.0, CORE, 0.0)
		if m.phase >= 0.0:
			m._ring(p + Vector2(0.0, 5.0), 10.0 + u * 22.0, col, u * PI)
			_impact_or_dodge(m, p, u, 25.0, col)


# --- SEASON FINALE, PAPER & CORPORATE ---

static func _season_finale(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float) -> void:
	var palette := [CRIMSON, GOLD, MINT, CYAN, Color("ff80b5")]
	for idx in range(m.targets.size()):
		var p := ends[m.targets[idx]]
		var c: Color = palette[idx % palette.size()]
		if m.phase < 0.0:
			var arc := hand.lerp(p, t) - Vector2(0.0, sin(t * PI) * 28.0)
			m._star(arc, 6.0, c)
			m._disc(arc, 3.0, CORE)
		else:
			_impact_or_dodge(m, p, u, 26.0, c)
			for i in range(6):
				var conf := p + Vector2.from_angle(float(i) * TAU / 6.0 + u * 1.4) * (u * 24.0)
				_rect(m, conf.x - 1.5, conf.y - 1.5, 3.0, 3.0, palette[(i + idx) % palette.size()])


static func _paper_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, swirl_all: bool) -> void:
	for idx in range(m.targets.size()):
		var p := ends[m.targets[idx]]
		var count := 3 if swirl_all else 2
		for i in range(count):
			var f := clampf(t - float(i) * 0.14, 0.0, 1.0)
			var pos := hand.lerp(p, f) + Vector2(0.0, sin(f * TAU * 1.5 + float(i + idx)) * 11.0)
			if m.phase < 0.35:
				_rect(m, pos.x - 4.0, pos.y - 3.0, 8.0, 6.0, CORE)
				m._line(pos - Vector2(2.0, 0.0), pos + Vector2(2.0, 0.0), col, 0)
				_box(m, pos, Vector2(4.0, 3.0), col, 0)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 18.0, col)


static func _review_storm(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for idx in range(m.targets.size()):
		var p := ends[m.targets[idx]]
		for i in range(3):
			var f := clampf(t - float(i) * 0.12, 0.0, 1.0)
			var pos := hand.lerp(p, f) + Vector2(cos(f * 9.0 + float(i)) * 6.0, sin(f * 11.0 + float(i + idx)) * 12.0)
			if m.phase < 0.45:
				_rect(m, pos.x - 5.0, pos.y - 4.0, 10.0, 8.0, CORE)
				m._line(pos - Vector2(3.0, 2.0), pos + Vector2(3.0, 2.0), col, 1)
				m._line(pos + Vector2(-3.0, 2.0), pos + Vector2(3.0, -2.0), col, 1)
		if m.phase >= 0.0:
			m._ring(p, 8.0 + u * 16.0, col, u * PI)
			_impact_or_dodge(m, p, u, 21.0, col)


static func _frost_wave(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, spray: bool) -> void:
	for idx in range(m.targets.size()):
		var p := ends[m.targets[idx]]
		var count := 5 if spray else 3
		for i in range(count):
			var f := clampf(t - float(i) * 0.08, 0.0, 1.0)
			var spread := (float(i) - float(count - 1) * 0.5) * (6.0 if spray else 4.0)
			var pt := hand.lerp(p + Vector2(0.0, spread), f)
			if m.phase < 0.35:
				m._line(pt + Vector2(9.0, 0.0), pt - Vector2(5.0, 0.0), col, 1)
				m._disc(pt, 2.5, CORE)
		if m.phase >= 0.0:
			for k in range(3):
				var sx := p.x + (float(k) - 1.0) * 8.0
				var sh := (14.0 - float(absi(k - 1)) * 4.0) * (1.0 - u * 0.6)
				m._line(Vector2(sx, p.y + 8.0), Vector2(sx, p.y + 8.0 - sh), col, 1)
				m._line(Vector2(sx, p.y + 8.0), Vector2(sx, p.y + 8.0 - sh), CORE, 0)
			_impact_or_dodge(m, p, u, 20.0, col)


static func _frost_nova(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, winter: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.0:
			var r := 6.0 + t * 18.0
			for i in range(6):
				var a := float(i) * PI / 3.0 + t * 2.0
				m._line(p, p + Vector2.from_angle(a) * r, col, 1)
				m._disc(p + Vector2.from_angle(a) * r, 2.0, CORE)
		else:
			var r := (26.0 if winter else 20.0) * (0.4 + u * 0.7)
			for i in range(8):
				var a := float(i) * PI / 4.0 + u * 0.7
				m._line(p, p + Vector2.from_angle(a) * r, col, 1)
				m._line(p, p + Vector2.from_angle(a) * (r * 0.65), CORE, 0)
			if winter:
				_rect(m, p.x - 4.0, maxf(4.0, p.y - 44.0 * (1.0 - u * 0.4)), 8.0, 44.0 * (1.0 - u * 0.5), Color(col, 0.55))
			_impact_or_dodge(m, p, u, 26.0 if winter else 22.0, col)


static func _heavy_slam(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, anim: String) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.15:
			var arc := hand.lerp(p, smoothstep(0.1, 1.0, t)) - Vector2(0.0, sin(t * PI) * 20.0)
			m._disc(arc, 9.0, INK)
			m._disc(arc, 7.0, col)
			m._star(arc, 5.0, CORE)
		if m.phase >= 0.0:
			m._ring(p, 10.0 + u * 22.0, col, u * PI)
			if anim == "hostile_takeover":
				_box(m, p, Vector2(14.0 + u * 10.0, 12.0 + u * 8.0), GOLD, 1)
			_impact_or_dodge(m, p, u, 25.0, col)


static func _chart_beam(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	# Jagged plummeting stock-chart lightning blasting across the party!
	for slot in m.targets:
		var p := ends[slot]
		var tip := hand.lerp(p, t) if m.phase < 0.0 else p
		var last := hand
		for i in range(1, 8):
			var next := hand.lerp(tip, float(i) / 7.0)
			if i < 7:
				next.y += (10.0 if i % 2 == 1 else -8.0) + sin(float(i) * 5.0 + t * 8.0) * 3.0
			m._line(last, next, col, 2)
			m._line(last, next, CORE, 0)
			last = next
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 23.0, col)


static func _stampede(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	var prog := clampf((m.phase + 1.0) * 0.55, 0.0, 1.0)
	for i in range(4):
		var y := 66.0 + float(i) * 10.0
		var x := lerpf(hand.x, 42.0, clampf(prog * 1.25 - float(i) * 0.08, 0.0, 1.0))
		m._line(Vector2(x, y), Vector2(x + 28.0, y), col, 2)
		m._line(Vector2(x, y), Vector2(x + 18.0, y), CORE, 0)
		m._disc(Vector2(x + 24.0, y + 3.0), 4.0, Color(col, 0.65))
	if m.phase >= 0.0:
		for slot in m.targets:
			_impact_or_dodge(m, ends[slot], u, 22.0, col)


static func _coin_steal(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float) -> void:
	var p := ends[m.targets[0]]
	if m.phase < 0.0:
		m._line(hand, hand.lerp(p, t), CRIMSON, 1)
		_box(m, p, Vector2(14.0 - t * 4.0, 10.0 - t * 3.0), CRIMSON, 1)
	else:
		# Gold coins yanked from party back to the boss!
		for i in range(5):
			var f := clampf(u * 1.3 - float(i) * 0.12, 0.0, 1.0)
			var coin := p.lerp(hand, f) - Vector2(0.0, sin(f * PI) * (16.0 + float(i % 2) * 8.0))
			m._disc(coin, 4.0, INK)
			m._disc(coin, 3.0, GOLD)
			m._disc(coin - Vector2(1.0, 1.0), 1.0, CORE)


static func _root_lash(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var tip := hand.lerp(p, smoothstep(0.05, 1.0, t)) if m.phase < 0.0 else p.lerp(hand, u * 0.45)
		var last := hand
		for i in range(1, 9):
			var f := float(i) / 8.0
			var pt := hand.lerp(tip, f) + Vector2(0.0, sin(f * PI * 2.5 + t * 6.0) * 9.0 * (1.0 - f * 0.4))
			m._line(last, pt, Color("3c8f6e"), 2)
			m._line(last, pt, col, 1)
			last = pt
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 21.0, col)


static func _ember_quake(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.0:
			# Cracks spreading along the ground beneath each ally
			var w := 4.0 + t * 18.0
			m._line(p + Vector2(-w, 12.0), p + Vector2(w, 12.0), col, 2)
			m._line(p + Vector2(-w * 0.6, 12.0), p + Vector2(w * 0.6, 12.0), GOLD, 0)
		else:
			# Erupting magma pillar
			var h := 38.0 * sin(clampf(u * 1.15, 0.0, 1.0) * PI)
			_rect(m, p.x - 6.0, p.y + 10.0 - h, 12.0, h, col)
			_rect(m, p.x - 3.0, p.y + 10.0 - h * 0.85, 6.0, h * 0.85, GOLD)
			_impact_or_dodge(m, p, u, 24.0, col)


# --- SPIRE F10 CLOCKWORK CONCIERGE ---

static func _pendulum_arc(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var pivot := Vector2((hand.x + p.x) * 0.5, 10.0)
		var prog := clampf((m.phase + 1.0) * 0.55, 0.0, 1.0)
		var ang := lerpf(0.75, 2.35, prog)
		var rad := clampf(pivot.distance_to(p), 44.0, 82.0)
		var bob := pivot + Vector2.from_angle(ang) * rad
		m._line(pivot, bob, STEEL, 1)
		m._disc(bob, 7.0, INK)
		m._disc(bob, 5.5, col)
		m._disc(bob, 2.5, CORE)
		m._arc(pivot, rad, ang, 0.65, Color(col, 0.7))
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 21.0, col)


static func _grand_chime(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	var clock_pos := Vector2(192.0, 48.0)
	var r := 18.0 + sin(clampf((m.phase + 1.0) * 0.5, 0.0, 1.0) * PI) * 8.0
	m._ring(clock_pos, r, col, t * 1.2)
	m._ring(clock_pos, r - 4.0, CORE, -t * 1.2)
	# Clock hands striking 12
	var a_min := lerpf(-PI * 0.85, -PI * 0.5, t)
	var a_hr := lerpf(-PI * 0.3, -PI * 0.5, t)
	m._line(clock_pos, clock_pos + Vector2.from_angle(a_min) * (r * 0.75), CORE, 1)
	m._line(clock_pos, clock_pos + Vector2.from_angle(a_hr) * (r * 0.5), col, 1)
	if m.phase >= 0.0:
		m._ring(clock_pos, r + u * 130.0, col, u * PI)
		for slot in m.targets:
			_impact_or_dodge(m, ends[slot], u, 24.0, col)


static func _rewind_clock(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
		var r := 15.0 + sin(prog * PI) * 8.0
		m._ring(p, r, col, -prog * TAU * 2.5)
		m._line(p, p + Vector2.from_angle(-prog * TAU * 3.0) * (r * 0.8), CORE, 1)
		m._line(p, p + Vector2.from_angle(-prog * TAU) * (r * 0.5), GOLD, 1)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 20.0, col)


# --- SPIRE F15 OVERDUE LIBRARIAN ---

static func _shush_wave(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.2:
			var cur := hand.lerp(p, t)
			m._arc(cur, 12.0, PI - 0.7, -1.4, col)
			m._arc(cur + Vector2(8.0, 0.0), 8.0, PI - 0.7, -1.4, CORE)
		if m.phase >= 0.0:
			# Silencing X-sigil over target
			var sz := 9.0 + (1.0 - u) * 5.0
			m._ring(p, sz + 3.0, col, u * PI)
			m._line(p - Vector2(sz, sz), p + Vector2(sz, sz), CRIMSON, 1)
			m._line(p + Vector2(-sz, sz), p + Vector2(sz, -sz), CRIMSON, 1)
			_impact_or_dodge(m, p, u, 18.0, col)


static func _silence_slam(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.0:
			var r := 24.0 - t * 14.0
			_box(m, p, Vector2(r, r * 0.65), col, 1)
			m._line(p - Vector2(r, 0.0), p + Vector2(r, 0.0), CORE, 0)
		else:
			var r := 12.0 + u * 16.0
			_box(m, p, Vector2(r, r * 0.65), col, 2)
			m._line(p - Vector2(10.0, 8.0), p + Vector2(10.0, 8.0), CORE, 1)
			m._line(p + Vector2(-10.0, 8.0), p + Vector2(10.0, -8.0), CORE, 1)
			_impact_or_dodge(m, p, u, 26.0, col)


# --- SPIRE F20 TIDEBINDER ---

static func _tidal_slam(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var crest := hand.lerp(p, smoothstep(0.05, 1.0, t)) if m.phase < 0.0 else p - Vector2(u * 20.0, 0.0)
		for i in range(2):
			var at := crest + Vector2(float(i) * 12.0, -6.0)
			m._arc(at, 22.0 - float(i) * 5.0, PI - 0.4, 3.2, col if i == 0 else DEEP_SEA)
			m._star(at + Vector2(-6.0, -14.0), 4.0, CORE)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 24.0, col)


static func _undertow(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
		for i in range(3):
			var r := (20.0 - float(i) * 5.0) * (1.0 - prog * 0.35)
			m._arc(p + Vector2(0.0, 6.0), r, prog * TAU * 2.0 + float(i) * 2.1, 2.2, col if i % 2 == 0 else SEA)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 18.0, SEA)


static func _glacial_barrier(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	# Ice lance to target + frost barrier shimmer on Future Twin (hand)
	m._ring(hand, 14.0 + sin(clampf((m.phase + 1.0) * 0.5, 0.0, 1.0) * PI) * 8.0, col, t * PI)
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.2:
			var lance := hand.lerp(p, t)
			m._line(lance + Vector2(18.0, -4.0), lance, col, 2)
			m._line(lance + Vector2(14.0, -3.0), lance, CORE, 0)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 19.0, col)


static func _twin_surge(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float) -> void:
	# Dual Past (amber gold) + Future (glacial cyan) tidal waves converging over the party!
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	for idx in range(m.targets.size()):
		var p := ends[m.targets[idx]]
		var pos_gold := hand.lerp(p, t) - Vector2(0.0, sin(t * PI) * 18.0)
		var pos_ice := (hand + Vector2(24.0, -10.0)).lerp(p, t) + Vector2(0.0, sin(t * PI) * 14.0)
		if m.phase < 0.25:
			m._arc(pos_gold, 16.0, PI - 0.3, 2.8, GOLD)
			m._arc(pos_ice, 16.0, PI + 0.3, -2.8, CYAN)
		if m.phase >= 0.0:
			m._ring(p, 10.0 + u * 22.0, GOLD if idx % 2 == 0 else CYAN, prog * TAU)
			_impact_or_dodge(m, p, u, 26.0, SEA)


# --- SPIRE F25 QA & F30 THE PATCH NOTES ---

static func _qa_stamp(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var stamp := Vector2(p.x, lerpf(maxf(12.0, p.y - 44.0), p.y, t)) if m.phase < 0.0 else p
		_box(m, stamp, Vector2(15.0, 9.0), col, 2)
		m._line(stamp - Vector2(8.0, 5.0), stamp + Vector2(8.0, 5.0), CRIMSON, 1)
		m._line(stamp + Vector2(-8.0, 5.0), stamp + Vector2(8.0, -5.0), CRIMSON, 1)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 20.0, col)


static func _regression_grid(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for idx in range(m.targets.size()):
		var p := ends[m.targets[idx]]
		var bar_w := 26.0 * (t if m.phase < 0.0 else (1.0 - u * 0.4))
		_rect(m, p.x - 13.0, p.y - 18.0, bar_w, 4.0, col)
		_box(m, p + Vector2(0.0, -16.0), Vector2(13.0, 2.0), CORE, 0)
		if m.phase < 0.2:
			m._line(hand, hand.lerp(p, t), col, 1)
		if m.phase >= 0.0:
			m._line(p - Vector2(9.0, 9.0), p + Vector2(9.0, 9.0), col, 2)
			m._line(p + Vector2(-9.0, 9.0), p + Vector2(9.0, -9.0), col, 2)
			_impact_or_dodge(m, p, u, 22.0, col)


static func _downtime_crash(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.15:
			var top := Vector2(p.x, 8.0)
			var cur := top.lerp(p, t)
			var mid := top.lerp(cur, 0.5) + Vector2(7.0, 0.0)
			m._line(top, mid, col, 2)
			m._line(mid, cur, col, 2)
			m._line(top, mid, CORE, 0)
			m._line(mid, cur, CORE, 0)
		if m.phase >= 0.0:
			for s in range(3):
				var sy := p.y - 10.0 + float(s) * 9.0
				_rect(m, p.x - 16.0 + u * 6.0, sy, 32.0 * (1.0 - u * 0.5), 2.0, col if s != 1 else CORE)
			_impact_or_dodge(m, p, u, 24.0, col)


static func _patch_update(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	# Progress bar filling across top of arena + changelog shockwave hitting party
	var bx := 112.0
	var by := 22.0
	var bw := 160.0
	_box(m, Vector2(bx + bw * 0.5, by + 4.0), Vector2(bw * 0.5, 4.0), CORE, 0)
	var fill_w := bw * clampf((m.phase + 1.0) * 0.65, 0.0, 1.0)
	_rect(m, bx + 1.0, by + 1.0, maxf(2.0, fill_w - 2.0), 6.0, col if m.phase < 0.0 else GOLD)
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.1:
			m._line(Vector2(p.x, by + 8.0), Vector2(p.x, lerpf(by + 8.0, p.y, t)), col, 1)
		if m.phase >= 0.0:
			m._ring(p, 8.0 + u * 20.0, col, u * PI)
			_impact_or_dodge(m, p, u, 24.0, GOLD)


static func _transform_fx(m, hand: Vector2, t: float, u: float, col: Color, root: bool) -> void:
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	m._ring(hand, 10.0 + prog * 30.0, col, prog * TAU * 2.0)
	m._ring(hand, 32.0 - prog * 22.0, CORE, -prog * TAU)
	for i in range(6):
		var a := float(i) * TAU / 6.0 + prog * 2.0
		var pt := hand + Vector2.from_angle(a) * (12.0 + prog * 20.0)
		m._line(hand, pt, MINT if root and i % 2 == 0 else col, 2)
		m._star(pt, 4.0, CORE)


# --- REGULAR ENEMY SPECIALS & ATTACKS ---

static func _ally_heal(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	var dst := ends[m.targets[0]]
	var prog := clampf((m.phase + 1.0) * 0.5, 0.0, 1.0)
	var orb := hand.lerp(dst, clampf(t * 1.15, 0.0, 1.0)) - Vector2(0.0, sin(clampf(t, 0.0, 1.0) * PI) * 18.0)
	if m.phase < 0.25:
		m._line(hand, orb, Color(col, 0.65), 1)
		m._disc(orb, 4.5, col)
		m._disc(orb, 2.0, CORE)
	var p := dst - Vector2(0.0, u * 18.0)
	var r := 3.5 + sin(prog * PI) * 4.5
	m._line(p - Vector2(r, 0.0), p + Vector2(r, 0.0), col, 1)
	m._line(p - Vector2(0.0, r), p + Vector2(0.0, r), col, 1)
	m._ring(dst, 8.0 + prog * 14.0, col, prog * PI)


static func _complaint_memo(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.25:
			var pos := hand.lerp(p, t) - Vector2(0.0, sin(t * PI) * 14.0)
			_rect(m, pos.x - 5.0, pos.y - 4.0, 10.0, 8.0, CORE)
			_box(m, pos, Vector2(5.0, 4.0), col, 0)
			m._line(pos - Vector2(3.0, 1.0), pos + Vector2(3.0, 1.0), col, 0)
		if m.phase >= 0.0:
			# Violet EN drain rings rising off the target
			m._ring(p - Vector2(0.0, u * 14.0), 8.0 + u * 10.0, VIOLET, u * TAU)
			_impact_or_dodge(m, p, u, 16.0, col)


static func _swoop_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, fangs: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.2:
			var cur := hand.lerp(p, t) - Vector2(0.0, sin(t * PI) * 16.0)
			m._arc(cur + Vector2(10.0, 0.0), 14.0, 2.4, -1.8, col)
			m._line(cur + Vector2(14.0, -4.0), cur, CORE, 0)
			if fangs:
				m._line(cur - Vector2(3.0, 5.0), cur - Vector2(1.0, 0.0), CORE, 1)
				m._line(cur + Vector2(3.0, -5.0), cur + Vector2(1.0, 0.0), CORE, 1)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 17.0, col)


static func _pincer_snap(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var gap := lerpf(13.0, 1.0, t) if m.phase < 0.0 else lerpf(1.0, 10.0, u)
		if m.phase < 0.55:
			m._arc(p + Vector2(0.0, -gap), 10.0, 0.4, 2.2, col)
			m._arc(p + Vector2(0.0, gap), 10.0, -0.4, -2.2, col)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 17.0, col)


static func _tech_zap(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var tip := hand.lerp(p, t) if m.phase < 0.0 else p
		if m.phase < 0.45:
			var last := hand
			for i in range(1, 6):
				var next := hand.lerp(tip, float(i) / 5.0)
				if i < 5:
					next.y += (6.0 if i % 2 == 1 else -6.0)
				m._line(last, next, col, 1)
				m._line(last, next, CORE, 0)
				last = next
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 17.0, col)


static func _element_bolt(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, fire: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.18:
			var cur := hand.lerp(p, t) - Vector2(0.0, sin(t * PI) * 10.0)
			for i in range(4):
				var tail := cur + Vector2(float(i) * 4.5, sin(t * 10.0 + float(i)) * 2.0)
				m._disc(tail, 4.5 - float(i) * 0.9, GOLD if (fire and i == 0) else col)
			m._disc(cur, 2.5, CORE)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 18.0, col)


static func _chomp_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, coins: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var gap := lerpf(14.0, 2.0, t) if m.phase < 0.0 else lerpf(2.0, 10.0, u)
		if m.phase < 0.55:
			for i in range(-1, 2):
				var tx := p.x + float(i) * 5.0
				m._line(Vector2(tx, p.y - gap - 5.0), Vector2(tx, p.y - gap + 2.0), CORE, 1)
				m._line(Vector2(tx, p.y + gap + 5.0), Vector2(tx, p.y + gap - 2.0), CORE, 1)
			m._line(p + Vector2(-10.0, -gap - 5.0), p + Vector2(10.0, -gap - 5.0), col, 1)
			m._line(p + Vector2(-10.0, gap + 5.0), p + Vector2(10.0, gap + 5.0), col, 1)
		if m.phase >= 0.0:
			if coins:
				for i in range(3):
					var c := p + Vector2.from_angle(float(i) * 2.1 + u) * (u * 18.0)
					m._disc(c, 2.5, GOLD)
			_impact_or_dodge(m, p, u, 18.0, col)


static func _bash_fx(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, anim: String) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.18:
			var cur := hand.lerp(p + Vector2(6.0, 0.0), t)
			if anim == "briefcase_whack":
				_rect(m, cur.x - 6.0, cur.y - 4.0, 12.0, 8.0, Color("573f78"))
				_box(m, cur, Vector2(6.0, 4.0), col, 0)
			else:
				m._disc(cur, 6.0, INK)
				m._disc(cur, 4.5, col)
			for i in range(3):
				m._line(cur + Vector2(7.0, -4.0 + float(i) * 4.0), cur + Vector2(18.0, -4.0 + float(i) * 4.0), col, 0)
		if m.phase >= 0.0:
			m._ring(p, 7.0 + u * 14.0, col, u * PI)
			_impact_or_dodge(m, p, u, 18.0, col)


static func _splash_lunge(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		if m.phase < 0.2:
			var cur := hand.lerp(p, t) - Vector2(0.0, sin(t * PI) * 14.0)
			m._disc(cur, 5.5, col)
			m._disc(cur - Vector2(1.0, 1.0), 2.5, CORE)
		if m.phase >= 0.0:
			for i in range(5):
				var a := -PI + float(i) * (PI / 4.0)
				var drop := p + Vector2.from_angle(a) * (u * 18.0) + Vector2(0.0, u * u * 10.0)
				m._disc(drop, 2.5 * (1.0 - u * 0.5), col if i % 2 == 0 else SEA)
			_impact_or_dodge(m, p, u, 16.0, col)


static func _glitch_popup(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var box_p := hand.lerp(p, t) if m.phase < 0.0 else p
		var sz := Vector2(12.0, 9.0) * (0.5 + 0.5 * clampf(t, 0.0, 1.0))
		_rect(m, box_p.x - sz.x, box_p.y - sz.y, sz.x * 2.0, sz.y * 2.0, CORE)
		_rect(m, box_p.x - sz.x, box_p.y - sz.y, sz.x * 2.0, 3.0, col)
		_box(m, box_p, sz, INK, 0)
		# Red close-button X in corner
		m._line(box_p + Vector2(sz.x - 4.0, -sz.y + 1.0), box_p + Vector2(sz.x - 1.0, -sz.y + 3.0), CRIMSON, 0)
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 17.0, col)


static func _vine_whip(m, hand: Vector2, ends: PackedVector2Array, t: float, u: float, col: Color, drain: bool) -> void:
	for slot in m.targets:
		var p := ends[slot]
		var tip := hand.lerp(p, t) if m.phase < 0.0 else p.lerp(hand, u * 0.5)
		var last := hand
		for i in range(1, 7):
			var f := float(i) / 6.0
			var pt := hand.lerp(tip, f) + Vector2(0.0, sin(f * PI * 2.0 + t * 5.0) * 7.0)
			m._line(last, pt, col, 1)
			last = pt
		if m.phase >= 0.0:
			_impact_or_dodge(m, p, u, 17.0, col)
			if drain and not m.dodged:
				for i in range(3):
					var f := clampf(u * 1.3 - float(i) * 0.16, 0.0, 1.0)
					var orb := p.lerp(hand, f) - Vector2(0.0, sin(f * PI) * 10.0)
					m._disc(orb, 2.5, col)
					m._disc(orb, 1.0, CORE)
