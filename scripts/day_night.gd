class_name DayNight
extends RefCounted
## Visual-only time of day. GameState.clock_min is the game clock in minutes (0..1440); one full day takes
## DAY_REAL_SECONDS of play. Nothing here touches gameplay: it only answers "how should the outdoors look now".

const DAY_MINUTES := 1440.0
const DAY_REAL_SECONDS := 24.0 * 60.0              # a full day in 24 real minutes
const START_MINUTES := 8.0 * 60.0                  # new games and old saves start at 8:00

# Multiply tints (the floor at night stays ~65% bright so paths always read). Keys are clock minutes.
const KEYS := [
	[0.0, Color(0.58, 0.66, 0.95)],
	[300.0, Color(0.58, 0.66, 0.95)],               # 5:00 still night
	[370.0, Color(1.0, 0.80, 0.82)],                # 6:10 dawn: pink / orange
	[450.0, Color(1.0, 1.0, 1.0)],                  # 7:30 day
	[1020.0, Color(1.0, 1.0, 1.0)],                 # 17:00
	[1110.0, Color(1.0, 0.80, 0.58)],               # 18:30 dusk: amber
	[1200.0, Color(0.58, 0.66, 0.95)],              # 20:00 night
	[1440.0, Color(0.58, 0.66, 0.95)],
]


static func wrap_min(minutes: float) -> float:
	return fposmod(minutes, DAY_MINUTES)


static func advance(minutes: float, real_seconds: float) -> float:
	return wrap_min(minutes + real_seconds * DAY_MINUTES / DAY_REAL_SECONDS)


static func phase(minutes: float) -> String:
	var m := wrap_min(minutes)
	if m >= 300.0 and m < 420.0: return "dawn"
	if m >= 420.0 and m < 1050.0: return "day"
	if m >= 1050.0 and m < 1170.0: return "dusk"
	return "night"


static func night_factor(minutes: float) -> float:
	## 0 in full day, 1 in full night, ramps through dusk and dawn.
	var m := wrap_min(minutes)
	if m >= 1200.0 or m < 300.0: return 1.0
	if m >= 1050.0: return clampf((m - 1050.0) / 150.0, 0.0, 1.0)
	if m < 420.0: return clampf((420.0 - m) / 120.0, 0.0, 1.0)
	return 0.0


static func dawn_factor(minutes: float) -> float:
	## Peaks around 6:15 (morning fog).
	var m := wrap_min(minutes)
	return clampf(1.0 - absf(m - 375.0) / 75.0, 0.0, 1.0)


static func noon_factor(minutes: float) -> float:
	## Peaks at 13:00 (heat shimmer).
	var m := wrap_min(minutes)
	return clampf(1.0 - absf(m - 780.0) / 120.0, 0.0, 1.0)


static func tint(minutes: float, era: String = "") -> Color:
	var m := wrap_min(minutes)
	var c: Color = KEYS[0][1]
	for i in range(KEYS.size() - 1):
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if m >= float(a[0]) and m <= float(b[0]):
			c = (a[1] as Color).lerp(b[1], (m - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])))
			break
	var n := night_factor(m)
	if era == "past":
		c = Color(minf(1.0, c.r * 1.04 + 0.03), c.g * 0.99, c.b * 0.93)          # warmer, candle-lit past
	elif era == "future":
		c = c.lerp(Color(0.64, 0.58, 0.98), n * 0.7)                         # violet neon night
	return c


static func glow_color(era: String) -> Color:
	## Window / lamp light colour per era.
	match era:
		"past": return Color(1.0, 0.66, 0.30)
		"future": return Color(0.45, 0.95, 1.0)
	return Color(1.0, 0.80, 0.42)


static func luminance(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b


static func clock_text(minutes: float) -> String:
	var m := int(wrap_min(minutes))
	return "%d:%02d" % [m / 60, m % 60]
