extends RefCounted
## All coordinates here use the 768x432 stage, including classic view (drawn at half size).
const MINI := ["frost_scout","shell_borer"]
const LARGE := ["captain","kingbat","foreman","frost_overseer","quality_assurance","season_golem","thornhorn","frostbyte_ex","the_winter_root",
	"cinderkeeper","the_placeholder","clockwork_concierge","old_mossback","the_patch_notes"]
const PAST := Vector2(468,234)
const FUTURE := Vector2(650,234)
const FLOOR_Y := 234
const HUD_BOTTOM := 44
const COMMAND_TOP := 238
static var _ink := {}

static func applies(foe: Dictionary) -> bool:
	# A scripted no-escape crab and solo regulars use the normal enemy art.
	return foe.get("big",0)>0 or foe.get("key","")=="frost_scout"

# A vertical line from crown to feet. The width depends on the current animation frame.
static func body(foe: Dictionary, classic: bool, era: int) -> Rect2:
	var key: String = foe.key
	var beast: bool = key in LARGE and not foe.get("vampire",false)
	# Party silhouettes reach 112 pixels in HD and at most 64 in classic.
	var height := 188 if beast else 182
	if classic: height = 144 if beast else 136
	if key in MINI: height = 128 if classic else 180
	var foot := Vector2(484,216 if classic else FLOOR_Y)
	if key=="tidebinder":
		foot.x = PAST.x if era==0 else FUTURE.x
	return Rect2(foot-Vector2(0,height),Vector2(0,height))

static func ink(tex: Texture2D) -> Rect2:
	if not _ink.has(tex):
		var image := tex.get_image()
		var bounds := Rect2(image.get_used_rect()) if image != null else Rect2()
		_ink[tex] = bounds if bounds.has_area() else Rect2(Vector2.ZERO,tex.get_size())
	return _ink[tex]

static func frame_rect(tex: Texture2D, pose: Rect2) -> Rect2:
	# Align the opaque pixels of every pose to the same feet, including hit frames.
	var pixels := ink(tex)
	var factor := pose.size.y/pixels.size.y
	# Prefer exact texel multiples when they fit within the safe height range.
	if pose.size.y-floorf(factor)*pixels.size.y<=1:
		factor=floorf(factor)
	var size := (tex.get_size()*factor).round()
	var ratio := size/tex.get_size()
	var anchor := Vector2(pixels.get_center().x,pixels.end.y)
	return Rect2((pose.end-anchor*ratio).round(),size)

static func arrow(pose: Rect2, bob: float) -> Rect2:
	# Leave the right-hand HP frame clear. The back twin has a narrow gap below it.
	if pose.position.x>504 and pose.position.y<HUD_BOTTOM+40:
		return Rect2(pose.position.x-8,HUD_BOTTOM,16,pose.position.y-HUD_BOTTOM)
	return Rect2(pose.position.x-16,pose.position.y-38+bob,32,32)
