extends RefCounted
## Assignments for the delta exercise only. No account or campaign data is written.
const Archive = preload("res://scripts/home_tactical_archive.gd")
const Frames = preload("res://scripts/tactical_art_v2.gd")
const TITLES := {"aid":"援助", "builder":"建造", "courier":"运输", "guard":"守护"}
const PERKS := {"aid":"救助更快", "builder":"建设少花 1 份", "courier":"移动更快", "guard":"消弭潮灵伤害加倍"}
const COLORS := {"aid":Color("45d7b2"), "builder":Color("ffbb42"), "courier":Color("ff7860"), "guard":Color("70bdff")}
const TRAITS := {
	"aid":["送回时补 8 点灯火", "接人只需 1.2 秒"],
	"builder":["开局多 2 份物资", "全队路速提高 8%"],
	"courier":["每趟多带 2 份物资", "返程加速 15%"],
	"guard":["灯光范围扩大三成", "每秒照亮一次"],
}
const VEHICLES := {
	"aid":["萤火救护车", "白沫救援艇"],
	"builder":["长颈起重车", "圆石压路车"],
	"courier":["橘子邮车", "双桨邮机"],
	"guard":["巡夜灯车", "风帆巡护艇"],
}
# Fictional loan duties, independent of official organisation and equipment.
const DUTIES := {
	"aid":[18,52,88,116,128,301,306,314,316,323,336,340,341,344,348,409,415,418,424,425,427,429],
	"builder":[9,22,87,145,203,302,305,311,315,319,321,324,335,339,343,403,406,407,411,414,421,423],
	"courier":[1,2,6,17,27,30,41,103,240,303,313,317,338,345,346,402,404,410,419,422,426,428],
	"guard":[11,34,63,76,167,184,304,312,318,320,322,334,337,342,347,401,408,412,413,416,417,420],
}

static func rows() -> Array[Dictionary]:
	var source := Archive.data()
	var result: Array[Dictionary] = []
	var assignments := {}
	for role: String in DUTIES:
		for i: int in DUTIES[role].size():
			var id := "MCP-%03d" % int(DUTIES[role][i])
			assignments[id] = [role, i % 2]
	var seen := {}
	for entry: Dictionary in source.get("rows", []) + source.get("frontline_rows", []):
		var id: String = entry.id
		if seen.has(id):
			continue
		seen[id] = true
		var duty: Array = assignments.get(id, ["aid", 0])
		var role: String = duty[0]
		var stage := str(entry.get("stage", "frontline"))
		var released := stage == "released" and bool(entry.get("is_released", false))
		var portrait := str(entry.get("display_portrait", entry.get("portrait", "")))
		var standee := str(entry.get("story_sd", entry.get("sd", "")))
		result.append({
			"id":id, "name":entry.name, "designation":entry.designation, "stage":stage,
			"role":role, "vehicle":VEHICLES[role][duty[1]], "variant":duty[1],
			"trait":TRAITS[role][duty[1]],"specialty":TITLES[role] + " · " + PERKS[role],
			"is_released":released, "status":"正式发布" if released else "体验借用",
			"portrait":portrait, "standee":standee,
			"animated":released and int(entry.get("published_frames", 0)) > 0 and Frames.available(id),
		})
	return result
