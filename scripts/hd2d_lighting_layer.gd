class_name HD2DLightingLayer
extends CanvasLayer
## Modern HD-2D lighting & post-processing layer for Turtle Town, Mossback Woods (Mossback Woods), and Battle.
## Runs on CanvasLayer 1 (above WorldView / BattleStage, below UILayer on layer 2) so UI & text stay razor sharp.
## Supports two moods:
## - "town"  (grove_mix = 0.0): Warm golden-hour sunlight from upper-left, 38-deg god rays, golden motes, purple portal bloom
## - "grove" (grove_mix = 1.0): Cooler emerald-dappled canopy light, dappled forest sunbeams, emerald/gold fireflies, clue/gate glow

const SHADER_CODE := """
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float time_sec = 0.0;
uniform vec2 portal_uv = vec2(0.76, 0.77);
uniform float portal_active = 1.0;
uniform vec3 portal_tint = vec3(0.62, 0.22, 1.0);
uniform float era_cool_mix = 0.0;
uniform float grove_mix = 0.0; // 0.0 = warm Turtle Town, 1.0 = cooler dappled Mossback Woods
uniform float ruins_mix = 0.0; // 1.0 = sunlit old stone Shellstone Ruins (warm torch/sun contrast vs cool slate shadows)
uniform float sun_strength = 1.0;
uniform float bloom_strength = 0.24;
uniform float dof_strength = 1.0;
uniform float vignette_strength = 0.78;

void fragment() {
	vec2 uv = SCREEN_UV;
	// Exact display texel center guarantees 0% bilinear softening inside the play area!
	vec2 exact_uv = (floor(FRAGCOORD.xy) + 0.5) * SCREEN_PIXEL_SIZE;
	// Resolution-independent logical pixel unit (identical visual radius at 720p, 1080p, 1440p!)
	vec2 unit = vec2(1.0 / 768.0, 1.0 / 432.0);

	// 1. Strict outer forest-rim optical depth-of-field mask
	float ex = smoothstep(0.415, 0.50, abs(uv.x - 0.5));
	float ey_top = smoothstep(0.470, 0.50, 0.5 - uv.y);
	float ey_bot = smoothstep(0.440, 0.50, uv.y - 0.5);
	float edge_mask = clamp(max(ex, max(ey_top, ey_bot)), 0.0, 1.0);
	float dof = edge_mask * edge_mask * dof_strength;

	vec3 base = texture(screen_tex, exact_uv).rgb;
	vec3 col = base;

	// 12-tap dual-ring bokeh blur ONLY on the far outer forest rim
	if (dof > 0.01) {
		float r1 = 2.2 * dof;
		float r2 = 4.6 * dof;
		vec3 acc = base * 1.4;
		acc += texture(screen_tex, uv + vec2( r1,  0.0) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(-r1,  0.0) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(0.0,  r1) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(0.0, -r1) * unit).rgb;
		acc += texture(screen_tex, uv + vec2( r2 * 0.707,  r2 * 0.707) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(-r2 * 0.707,  r2 * 0.707) * unit).rgb;
		acc += texture(screen_tex, uv + vec2( r2 * 0.707, -r2 * 0.707) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(-r2 * 0.707, -r2 * 0.707) * unit).rgb;
		acc += texture(screen_tex, uv + vec2( r2,  0.0) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(-r2,  0.0) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(0.0,  r2) * unit).rgb;
		acc += texture(screen_tex, uv + vec2(0.0, -r2) * unit).rgb;
		col = mix(base, acc / 13.4, clamp(dof * 1.2, 0.0, 1.0));
	}

	// 2. Mild high-threshold highlight bloom ONLY (never softens midtones, outfits, or pixel outlines!)
	vec3 bloom = vec3(0.0);
	float br1 = 3.0;
	float br2 = 6.5;
	vec2 offs[12] = vec2[12](
		vec2( br1, 0.0), vec2(-br1, 0.0), vec2(0.0,  br1), vec2(0.0, -br1),
		vec2( br1 * 0.7,  br1 * 0.7), vec2(-br1 * 0.7,  br1 * 0.7),
		vec2( br1 * 0.7, -br1 * 0.7), vec2(-br1 * 0.7, -br1 * 0.7),
		vec2( br2, 0.0), vec2(-br2, 0.0), vec2(0.0,  br2), vec2(0.0, -br2)
	);
	for (int i = 0; i < 12; i++) {
		vec3 s = texture(screen_tex, uv + offs[i] * unit).rgb;
		float lum = dot(s, vec3(0.299, 0.587, 0.114));
		float hi = smoothstep(0.80, 1.00, lum);
		bloom += s * hi;
	}
	bloom /= 12.0;

	// 3. Mood-aware warm/cool HD-2D color grading (Turtle Town = lush golden-hour olive-gold matching mockup-2; Mossback Woods = cooler dappled emerald grove; Shellstone Ruins = sunlit sandstone)
	float town_mix = clamp((1.0 - grove_mix) * (1.0 - ruins_mix), 0.0, 1.0);
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	vec2 sun_origin = mix(vec2(-0.04, -0.06), vec2(0.12, -0.08), grove_mix);
	float sun_dist = length((uv - sun_origin) * vec2(1.0, 1.15));
	float key_field = clamp(1.0 - sun_dist * mix(0.82, 0.88, 1.0 - town_mix), 0.0, 1.0);
	key_field = key_field * key_field;

	float diag = clamp(1.0 - (uv.x * 0.56 + uv.y * 0.50), 0.0, 1.0);
	float shadow_w = clamp(1.0 - smoothstep(0.08, 0.46, luma), 0.0, 1.0);
	float hi_w = smoothstep(0.28, 0.82, luma);

	vec3 graded = col;
	float green_dom = clamp((graded.g - max(graded.r, graded.b)) * 2.2, 0.0, 1.0);
	vec3 grass_shift = mix(vec3(1.26, 1.02, 0.62), vec3(0.90, 1.05, 0.98), grove_mix);
	graded *= mix(vec3(1.0), grass_shift, green_dom * mix(0.50 + diag * 0.50, 0.38 + diag * 0.48, 1.0 - town_mix));

	vec3 sh_tint = mix(vec3(0.56, 0.67, 0.68), vec3(0.54, 0.78, 1.02), grove_mix);
	sh_tint = mix(sh_tint, vec3(0.56, 0.65, 0.90), ruins_mix);
	vec3 hi_tint = mix(vec3(1.32, 1.12, 0.66), vec3(1.08, 1.16, 0.94), grove_mix);
	hi_tint = mix(hi_tint, vec3(1.22, 1.04, 0.76), ruins_mix);
	graded *= mix(vec3(1.0), sh_tint, shadow_w * (0.58 + (1.0 - diag) * 0.28));
	graded *= mix(vec3(1.0), hi_tint, hi_w * (0.34 + key_field * 0.66));
	vec3 spatial_cool = mix(vec3(0.92, 0.93, 0.91), vec3(0.84, 0.94, 1.02), grove_mix);
	spatial_cool = mix(spatial_cool, vec3(0.86, 0.89, 1.02), ruins_mix);
	vec3 spatial_warm = mix(vec3(1.19, 1.06, 0.75), vec3(1.02, 1.06, 0.96), grove_mix);
	spatial_warm = mix(spatial_warm, vec3(1.12, 1.01, 0.84), ruins_mix);
	graded *= mix(spatial_cool, spatial_warm, diag * mix(0.88, 0.92, town_mix));

	// Soft dappled canopy leaf-light pools in Mossback Woods (keeps characters crisp & readable)
	if (grove_mix > 0.01) {
		float dap1 = sin(uv.x * 18.0 + uv.y * 9.0 + time_sec * 0.25) * cos(uv.y * 15.0 - uv.x * 7.0);
		float dap2 = sin(uv.x * 11.0 - uv.y * 12.0) * 0.5 + 0.5;
		float dapple = smoothstep(-0.15, 0.65, dap1 * 0.6 + dap2 * 0.5);
		graded *= mix(vec3(0.87, 0.93, 0.96), vec3(1.09, 1.11, 1.02), dapple * grove_mix * 0.65);
	}

	graded = clamp((graded - 0.45) * 1.16 + 0.45, 0.0, 1.0);
	float gluma = dot(graded, vec3(0.299, 0.587, 0.114));
	graded = mix(vec3(gluma), graded, 1.12);

	// 4. Volumetric diagonal god rays (warm honey-amber in Turtle Town matching mockup-2; dappled pale jade-gold shafts in Mossback Woods)
	vec2 uv_ar = vec2((uv.x + 0.04) * 1.777, uv.y + 0.04);
	vec2 ray_dir = normalize(mix(vec2(1.0, 0.74), vec2(0.75, 0.92), grove_mix));
	vec2 ray_perp = vec2(-ray_dir.y, ray_dir.x);
	float along = dot(uv_ar, ray_dir);
	float across = dot(uv_ar, ray_perp);

	float b1 = exp(-pow((across + 0.20) / 0.030, 2.0)) * 0.95;
	float b2 = exp(-pow((across + 0.09) / 0.028, 2.0)) * 1.05;
	float b3 = exp(-pow((across - 0.02) / 0.024, 2.0)) * 0.90;
	float b4 = exp(-pow((across - 0.14) / 0.026, 2.0)) * 0.80;
	float b5 = exp(-pow((across - 0.27) / 0.024, 2.0)) * 0.65;
	float sway = 0.93 + 0.07 * sin(time_sec * 0.55 + across * 16.0);
	float beam_pat = (b1 + b2 + b3 + b4 + b5) * sway;

	float beam_falloff = smoothstep(0.0, 0.12, along) * smoothstep(mix(1.05, 1.18, town_mix), 0.14, along);
	float rays = beam_pat * beam_falloff;

	vec3 ray_col = mix(vec3(1.0, 0.79, 0.28), vec3(0.78, 0.98, 0.72), grove_mix);
	ray_col = mix(ray_col, vec3(1.0, 0.76, 0.38), ruins_mix);
	float ray_gain = mix(mix(0.47, 0.52, town_mix), 0.30, grove_mix);
	float corona_gain = mix(mix(0.18, 0.23, town_mix), 0.08, grove_mix);
	graded += ray_col * (rays * ray_gain + key_field * corona_gain) * sun_strength;

	// Mild specular highlight bloom
	float portal_dist_raw = length((uv - portal_uv) * vec2(1.777, 1.0));
	float portal_mask = smoothstep(0.05, 0.12, portal_dist_raw);
	graded = mix(graded, col * vec3(0.94, 0.99, 1.05), era_cool_mix);
	vec3 bloom_col = mix(vec3(1.10, 0.96, 0.74), vec3(0.88, 1.06, 0.92), grove_mix);
	bloom_col = mix(bloom_col, vec3(1.10, 0.92, 0.68), ruins_mix);
	graded += bloom * bloom_col * bloom_strength * (0.25 + 0.75 * portal_mask);

	// 5. Local radiant focus glow (Turtle Town purple portal, Mossback Woods vine gate/clue, OR Shellstone Ruins warm torch/brazier!)
	if (portal_active > 0.5) {
		float pd = portal_dist_raw;
		float flicker = 0.90 + 0.10 * sin(time_sec * (ruins_mix > 0.5 ? 6.2 : 3.4));
		float p_core = exp(-pd * 32.0) * (ruins_mix > 0.5 ? 0.58 : 0.50) * flicker;
		float p_halo = exp(-pd * 8.0) * (ruins_mix > 0.5 ? 0.48 : 0.42) * flicker;
		if (grove_mix < 0.5 && ruins_mix < 0.5) {
			graded = mix(graded, graded * vec3(0.78, 0.66, 0.96), exp(-pd * 15.0) * 0.42);
		}
		graded += portal_tint * p_halo + mix(portal_tint, vec3(1.0, 0.94, 0.78), 0.45) * p_core;
	}

	// 6. Darkened atmospheric edge vignette (richer warm forest-moss rim framing Turtle Town like mockup-2!)
	vec2 cv = (uv - 0.5) * vec2(1.14, 1.07);
	float corner_d = length(cv);
	float vig = smoothstep(mix(0.47, 0.45, town_mix), 0.82, corner_d);
	float edge_dark = clamp(max(vig * mix(0.90, 0.95, town_mix), edge_mask * 0.88), 0.0, 1.0);
	float sun_entry = smoothstep(0.38, 0.0, length(uv - vec2(0.02, 0.02)));
	edge_dark *= (1.0 - sun_entry * mix(0.92, 0.55, grove_mix));
	vec3 vig_col = mix(vec3(0.14, 0.18, 0.16), vec3(0.10, 0.22, 0.24), grove_mix);
	vig_col = mix(vig_col, vec3(0.18, 0.17, 0.28), ruins_mix);
	graded = mix(graded, graded * vig_col, edge_dark * vignette_strength);

	COLOR = vec4(clamp(graded, 0.0, 1.0), 1.0);
}
"""

var _rect: ColorRect
var _mat: ShaderMaterial
var _fx_node: _AdditiveParticlesNode
var _time: float = 0.0
var _mood: String = "town"


class _AdditiveParticlesNode extends Node2D:
	var t: float = 0.0
	var portal_pos: Vector2 = Vector2(584.0, 332.0)
	var active_fx: bool = false
	var is_grove: bool = false
	var is_ruins: bool = false
	var is_cold: bool = false

	func _ready() -> void:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat

	func _draw() -> void:
		if not active_fx or GameState.map_id in ["cave_d", "cave_d_b2", "cave_d_b3", "cave_d_b4"]:
			return
		# 42 drifting light motes (warm golden pollen in Turtle Town; emerald-gold fireflies in Mossback Woods; warm amber dust/embers in Shellstone Ruins)
		for i in range(42):
			var sx := float(posmod(i * 97 + 19, 768))
			var sy := float(posmod(i * 59 + 13, 432))
			if i < 16 and not is_grove and not is_ruins:
				sx = float(posmod(i * 47 + 10, 350))
				sy = float(posmod(i * 37 + 8, 260))
			var mx := fposmod(sx + t * (5.0 + float(i % 5) * 1.4), 768.0)
			var my := fposmod(sy + t * (2.6 + float(i % 4) * 1.0) + sin(t * 1.4 + float(i)) * 4.5, 432.0)
			var tw := 0.38 + 0.62 * absf(sin(t * 2.1 + float(i) * 1.37))
			var sun_w := clampf(1.32 - Vector2(mx / 768.0, my / 432.0).length() * 0.76, 0.38, 1.32) if (not is_grove and not is_ruins) else 1.0
			var a := tw * sun_w
			var r := 1.8 if (i % 4 == 0) else 1.2
			if is_cold:
				draw_circle(Vector2(mx,my),r,Color(0.7,0.85,1.0,a*0.5))
			elif is_ruins:
				var halo := Color(1.0, 0.62, 0.20, a * 0.28) if (i % 3 == 0) else Color(0.98, 0.84, 0.48, a * 0.22)
				var core := Color(1.0, 0.88, 0.56, a * 0.86)
				draw_circle(Vector2(mx, my), r * 2.6, halo)
				draw_circle(Vector2(mx, my), r, core)
			elif is_grove:
				var halo := Color(0.55, 0.96, 0.58, a * 0.30) if (i % 2 == 0) else Color(0.95, 0.92, 0.45, a * 0.28)
				var core := Color(0.86, 1.0, 0.80, a * 0.92) if (i % 2 == 0) else Color(1.0, 0.98, 0.72, a * 0.92)
				draw_circle(Vector2(mx, my), r * 2.8, halo)
				draw_circle(Vector2(mx, my), r, core)
			else:
				var tr := 1.4 if (i % 4 == 0) else 0.95
				draw_circle(Vector2(mx, my), tr * 2.3, Color(1.0, 0.56, 0.10, a * 0.32))
				draw_circle(Vector2(mx, my), tr, Color(1.0, 0.88, 0.46, a * 0.94))

		# Rising sparkles over portal (Turtle Town), vine gate/clue (Mossback Woods), or warm brazier embers (Shellstone Ruins)
		if portal_pos != Vector2.ZERO:
			var count := 14 if is_ruins else (12 if is_grove else 18)
			for p in range(count):
				var prog := fmod(t * 0.68 + float(p) * (1.0 / float(count)), 1.0)
				var ang := float(p) * 1.7 + t * 1.4
				var spread := (6.0 + float(p % 4) * 3.5) if is_ruins else (8.0 + float(p % 5) * 4.5)
				var px := portal_pos.x + sin(ang) * spread
				var py := portal_pos.y + (8.0 if is_ruins else 18.0) - prog * 54.0
				var pa := sin(prog * PI)
				var col_halo := Color(1.0, 0.50, 0.12, pa * 0.52) if is_ruins else (Color(0.55, 0.96, 0.55, pa * 0.45) if is_grove else Color(0.68, 0.22, 1.0, pa * 0.52))
				var col_core := Color(1.0, 0.92, 0.62, pa * 0.96) if is_ruins else (Color(0.98, 1.0, 0.82, pa * 0.95) if is_grove else Color(0.95, 0.76, 1.0, pa * 0.96))
				var pr := 1.4 if (p % 3 == 0) else 1.0
				draw_circle(Vector2(px, py), pr * 2.8, col_halo)
				draw_circle(Vector2(px, py), pr, col_core)


func _ready() -> void:
	layer = 1
	visible = false

	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh

	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)

	_fx_node = _AdditiveParticlesNode.new()
	add_child(_fx_node)


var _sun_base := 1.0
var _daylight := 1.0


func set_daylight(f: float) -> void:
	## Day/night: the god rays and sun corona fade out at night (1 = full day).
	if absf(f - _daylight) < 0.005: return
	_daylight = f
	if _mat != null: _mat.set_shader_parameter("sun_strength", _sun_base * _daylight)


func set_mood(mood: String) -> void:
	_mood = mood
	var is_r := mood in ["ruins", "ruins_battle", "era_cavern"]
	var is_g := mood in ["grove", "battle"]
	_mat.set_shader_parameter("era_cool_mix",1.0 if mood=="era_snow" else 0.0)
	_sun_base = 0.08 if mood == "era_cavern" else (0.35 if mood == "era_snow" else 1.0)
	_mat.set_shader_parameter("sun_strength", _sun_base * _daylight)
	_mat.set_shader_parameter("bloom_strength", 0.12 if mood in ["era_cavern", "era_snow"] else 0.24)
	_mat.set_shader_parameter("grove_mix", 1.0 if is_g else 0.0)
	_mat.set_shader_parameter("ruins_mix", 1.0 if is_r else 0.0)
	var ptint := Vector3(1.0, 0.58, 0.18) if is_r else (Vector3(0.65, 0.96, 0.52) if is_g else Vector3(0.62, 0.22, 1.0))
	_mat.set_shader_parameter("portal_tint", ptint)
	_fx_node.is_cold = mood=="era_snow"
	_fx_node.is_grove = is_g
	_fx_node.is_ruins = is_r


func update_state(enabled: bool, delta: float, focus_screen_pos: Vector2, mood: String = "town") -> void:
	visible = enabled
	_fx_node.active_fx = enabled
	if not enabled:
		return
	if mood != _mood:
		set_mood(mood)
	_time += delta
	_mat.set_shader_parameter("time_sec", _time)
	if focus_screen_pos != Vector2.ZERO:
		_mat.set_shader_parameter("portal_uv", Vector2(focus_screen_pos.x / 768.0, focus_screen_pos.y / 432.0))
		_mat.set_shader_parameter("portal_active", 1.0)
	else:
		_mat.set_shader_parameter("portal_active", 0.0)
	_fx_node.t = _time
	_fx_node.portal_pos = focus_screen_pos
	_fx_node.queue_redraw()


func set_deterministic_time(t_sec: float, focus_screen_pos: Vector2, mood: String = "town") -> void:
	set_mood(mood)
	_time = t_sec
	_mat.set_shader_parameter("time_sec", _time)
	if focus_screen_pos != Vector2.ZERO:
		_mat.set_shader_parameter("portal_uv", Vector2(focus_screen_pos.x / 768.0, focus_screen_pos.y / 432.0))
		_mat.set_shader_parameter("portal_active", 1.0)
	else:
		_mat.set_shader_parameter("portal_active", 0.0)
	_fx_node.t = _time
	_fx_node.portal_pos = focus_screen_pos
	_fx_node.queue_redraw()
