extends RefCounted
## Tracks use seconds and coordinates in a 768 x 432 shot. Camera keys are
## [time, centre X, centre Y, zoom]. Actor keys are [time, feet X, feet Y,
## optional facing, optional height multiplier]. A track holds its last pose.
static func actor(role: String, height: int, keys: Array, end := 99.0, float_px := 0) -> Dictionary:
	return {"role":role, "height":height, "keys":keys, "end":end, "bob":float_px}

static func still(role: String, height: int, x: int, y: int, face := 3) -> Dictionary:
	return actor(role,height,[[0,x,y,face]])

static func arrival(bg: String, winter: bool) -> Dictionary:
	var tint := "88eaff" if winter else "ffde76"
	return {
		"bg":bg, "duration":7.8,
		"camera":[[0,390,135,1.7],[2.4,355,220,1.16],[5,355,230,1.15],[7.8,475,190,1.44]],
		"cast":[actor("hero",104,[[2.1,335,304,0],[3.5,335,304,3],[5.5,440,299,1]]),
			actor("waterys",99,[[2.4,272,302,3],[4.6,272,302,3],[6,360,306,1]])],
		"fx":[["snow" if winter else "leaves",0,8,0,0,tint,65],
			["gate",0.5,3.3,305,246,tint,99],["flash",2,2.7,0,0,tint,0],
			["burst",2,3.5,308,240,tint,152],["emote",3.6,4.6,274,181,tint,0]],
		"sound":[[0.7,"enemy_seed_glow"],[2.1,"door"],[3.2,"music","future" if winter else "past"]]
	}

static func book() -> Dictionary:
	return {
		"start_boss:gulls":{
			"bg":"coast", "duration":6.5,
			"camera":[[0,256,232,1.48],[2.2,358,204,1.13],[4.6,485,208,1.33],[6.5,402,215,1.09]],
			"cast":[actor("gamer",99,[[0,233,288,0],[1.3,233,288,3],[3.6,233,288,2],[4,177,293,3]]),
				actor("gull",41,[[0,810,68],[1.2,265,135],[1.9,210,254],[3,-65,84]],3.1,5),
				actor("gull",49,[[1,820,144],[2.7,350,138],[4,96,114],[5.8,-60,48]],6,7),
				actor("captain",170,[[2.6,660,-35],[3.8,502,295],[4.2,502,286],[5.1,461,291]])],
			"fx":[["chips",0,2,304,287,"ffce51",0],["burst",1.85,2.7,288,262,"ffcf4e",59],
				["emote",1.3,2.4,233,164,"fff09d",0],["shake",3.76,4.3,0,0,"ffffff",7],
				["burst",3.76,4.6,502,277,"ffdc97",88]],
			"sound":[[1.8,"enemy_attack"],[3.7,"enemy_shell_slam"],[3.9,"music","final_boss"]]
		},
		"start_boss:kingbat":{
			"bg":"cave", "duration":6.8,
			"camera":[[0,306,239,1.35],[2.3,394,170,1.4],[4.5,443,213,1.19],[6.8,522,202,1.47]],
			"cast":[actor("hero",104,[[0,95,301,3],[2,228,300,1],[4,228,300,3]]),
				actor("kingbat",166,[[2.6,503,-10],[3.9,513,249],[5.4,461,284],[6.8,479,257]],99,9)],
			"fx":[["bats",0.2,3.8,500,115,"45345f",13],["emote",2,3,228,170,"ffc569",0],
				["burst",3.8,4.7,484,211,"b494ff",136]],
			"sound":[[0.6,"enemy_roost"],[3.6,"music","final_boss"]]
		},
		"king_exit":{
			"bg":"cave", "duration":7.6,
			"camera":[[0,462,211,1.55],[2.5,464,226,1.46],[4.3,422,207,1.15],[6,301,172,1.35],[7.6,384,216,1]],
			"cast":[still("hero",99,183,303),actor("lord",172,[[0,472,290],[1,472,290],[1.7,458,290,0,0.76],[2.4,472,290]],2.85),
				actor("bat",68,[[2.85,472,218],[3.8,565,124],[4.9,377,169],[5.65,268,247],[6.15,170,143,0,0.73],[7,88,-24,0,0.36]],7.1,6)],
			"fx":[["gate",2.3,3.4,472,206,"bd91ff",84],["flash",2.7,3.25,0,0,"f0ceff",0],
				["burst",2.7,4,472,208,"bf92ff",150],["bats",2.8,5.6,472,208,"473763",9],
				["emote",5.3,6.1,179,175,"ffda84",0]],
			"sound":[[1.45,"move"],[2.8,"enemy_roost"]]
		},
		"got_ember":{
			"bg":"shrine", "duration":6.6,
			"camera":[[0,486,186,1.65],[2.4,384,216,1.15],[5,298,220,1.45],[6.6,335,218,1.23]],
			"cast":[actor("hero",112,[[0,96,310,3],[2.8,314,310,3],[4.4,314,310,0]]),still("waterys",99,173,284)],
			"fx":[["ember",0,6.6,476,214,"ffad36",28],["burst",4.4,5.8,314,154,"ffe98b",116],
				["motes",0,6.6,0,0,"ffd37d",36],["line",4.8,6.3,0,0,"fff2bc","Waterys   -   Warm again."]],
			"sound":[[2.6,"enemy_seed_glow"],[4.4,"chest"]]
		},
		"future_arrived":arrival("future-world",true),
		"start_boss:exec":{
			"bg":"future-tower", "duration":7.2,
			"camera":[[0,255,213,1.6],[2.5,384,216,1],[5,502,207,1.49],[7.2,433,216,1.2]],
			"cast":[actor("hero",115,[[0,35,304,3],[2.1,224,310,3]]),
				actor("vp_frostbyte",180,[[2.1,558,297],[4.6,496,297]]),
				actor("drone",65,[[0,714,140],[1.6,370,170],[3,404,158],[4.2,650,152]],99,6)],
			"fx":[["scan",0.5,3.9,0,0,"58eaff",0],["flash",2,2.7,0,0,"87f6ff",0],
				["burst",4.6,5.7,486,240,"7de6ff",115]],
			"sound":[[0.7,"enemy_scan"],[2,"enemy_laser"],[4.5,"music","final_boss"]]
		},
		"past_arrived":arrival("past-world",false),
		"start_boss:founder":{
			"bg":"past-hollow", "duration":7.4,
			"camera":[[0,502,180,1.6],[3,397,220,1.12],[5.3,434,210,1.2],[7.4,508,212,1.48]],
			"cast":[actor("the_winter_root",223,[[0,545,281,0,0.48],[2.9,545,281,0,1]]),
				actor("founder_frost",146,[[2,780,313],[4.2,419,313]]),still("hero",94,154,307)],
			"fx":[["snow",0,7.4,0,0,"b7eaff",39],["shake",1.4,3,0,0,"ffffff",4],
				["pulse",0,7.4,535,181,"6ecbff",81],["burst",2.8,3.9,531,245,"afffff",152]],
			"sound":[[1.2,"enemy_winter_root"],[4.15,"music","final_boss"]]
		},
		"moss:inside":{
			"bg":"mossback-canopy", "duration":7.8,
			"camera":[[0,244,245,1.6],[2.6,360,215,1.1],[4.2,400,184,1.25],[6.3,407,225,1.19],[7.8,384,216,1]],
			"cast":[actor("hero",98,[[0,60,310,3],[2.2,311,310,3],[3.9,311,274,0],[5.8,311,310,1]]),
				actor("waterys",94,[[0,3,303,3],[2.2,224,303,3],[3.9,224,267,0],[5.8,224,303,1]]),
				actor("moss_tortlet",58,[[0,530,285],[2,511,285],[3.9,511,249],[5.8,511,285],[7.8,450,284]])],
			"fx":[["leaves",0,8,0,0,"cfff83",38],["shake",2.1,2.8,0,0,"ffffff",4],
				["emote",2.65,3.8,220,153,"fff28e",0],["burst",5.65,6.8,326,284,"dfed70",122]],
			"sound":[[2.1,"enemy_root_lash"],[5.6,"enemy_shell_slam"]]
		},
		"start_boss:borer":{
			"bg":"mossback-heart", "duration":6.3,
			"camera":[[0,351,185,1.5],[2.7,394,216,1.1],[5.1,481,216,1.35],[6.3,457,216,1.24]],
			"cast":[actor("hero",100,[[0,235,310,3],[2.1,235,310,3],[2.7,168,309,3]]),
				actor("shell_borer",193,[[0,485,-10],[1.65,485,147],[2.3,485,307],[3,485,270],[4.3,485,307]])],
			"fx":[["motes",0,7,0,0,"ff9340",38],["shake",2.25,2.94,0,0,"ffffff",9],
				["burst",2.24,3.2,483,285,"ffb944",147],["burst",4.2,5.5,483,287,"ffec83",121]],
			"sound":[[0.7,"enemy_scan"],[2.2,"enemy_shell_slam"],[4.15,"music","final_boss"]]
		},
		"start_boss:giant":{
			"bg":"mossback-heart", "duration":8.4,
			"camera":[[0,470,184,1.78],[2,492,216,1.36],[4.5,384,216,1],[8.4,434,209,1.16]],
			"cast":[actor("old_mossback",231,[[0,502,318,0,0.83],[5.1,502,318,0,1]],99,4),
				actor("cold_spike",95,[[0,387,218],[2,387,218],[3.7,324,165]],99,7),
				actor("cold_spike",92,[[0,582,250],[3,582,250],[4.5,659,183]],99,7),
				actor("hero",93,[[2.6,-32,320,3],[5.2,167,320,3]])],
			"fx":[["pulse",0,8.4,505,230,"80e7ff",116],["snow",0,8.4,0,0,"d6fcff",60],
				["shake",4.7,5.4,0,0,"ffffff",6]],
			"sound":[[1,"enemy_frost_breath"],[3.3,"enemy_frost_nova"],[4.8,"music","final_boss"]]
		},
		"moss:giant":{
			"bg":"mossback-heart", "duration":9.4,
			"camera":[[0,505,206,1.4],[3.5,412,206,1.14],[5.7,384,216,1],[9.4,409,163,1.4]],
			"cast":[still("old_mossback",206,503,310),still("hero",93,228,307),still("waterys",87,140,300),
				actor("cold_spike",98,[[0,460,253],[2.6,460,219]],2.62,3)],
			"fx":[["snow",0,2.65,0,0,"a9e6ff",46],["burst",2.6,4.2,462,180,"beffff",173],
				["flash",2.5,3.35,0,0,"fffdea",0],["pulse",3,6.8,473,229,"ffcf58",104],
				["dawn",5.6,7,0,0,"fff2bf","mossback-canopy"],["leaves",6.4,9.4,0,0,"f2e965",48],
				["line",7,9.1,0,0,"ffebb0","Waterys   -   I can feel the sun."]],
			"sound":[[2.5,"enemy_frost_nova"],[4,"heal"],[6,"music","field"]]
		}
	}
