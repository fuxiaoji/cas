extends RefCounted
## Read-only identity catalogue; distinct from the playable roster and ownership.
const SOURCE: String = "res://data/tactical-identity-archive-v1.json"
const CAPITAL_ROSTER: String = "res://data/tactical-capital-roster-v1.json"
const Design = preload("res://scripts/ui_design.gd")
const Art = preload("res://scripts/character_art.gd")
const Frames = preload("res://scripts/tactical_art_v2.gd")
const Frontline = preload("res://scripts/capital_frontline_data.gd")
const PAGE_SIZE: int = 9
const STAGES: Dictionary = {"released":"正式发布","isolated":"隔离预览","art":"美术预览","draft":"人物设计","story":"剧情立绘"}
static func data() -> Dictionary:
	if not FileAccess.file_exists(SOURCE):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not raw is Dictionary:
		return {}
	raw["capital_rows"] = []
	raw["frontline_rows"] = Frontline.rows()
	if not FileAccess.file_exists(CAPITAL_ROSTER):
		return raw
	var capital: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAPITAL_ROSTER))
	if not capital is Dictionary:
		return raw
	var by_id: Dictionary = {}
	for row: Dictionary in raw.rows:
		by_id[row.id] = row
	var base_count: int = raw.rows.size()
	for identity: Dictionary in capital.get("new_identities", []):
		var id: String = identity.id
		if by_id.has(id):
			push_error("Repeated capital story identity: " + id)
			continue
		var row: Dictionary = {
			"id": id, "name": identity.name, "designation": identity.designation,
			"stage": "story", "portrait": identity.portrait,
			"sheet": "", "own_sd_registered": false, "published_frames": 0, "is_released": false,
			"art_note": "立绘候选 · 本人 SD 待制", "identity_note": identity.art,
			"archived_revision": {}
		}
		by_id[id] = row
		raw.rows.append(row)
	var profiles: Dictionary = capital.get("profiles", {})
	for group: Dictionary in capital.get("groups", []):
		for id: String in group.members:
			if not by_id.has(id):
				push_error("Missing capital story identity: " + id)
				continue
			var row: Dictionary = by_id[id]
			var profile: Dictionary = profiles.get(id, {})
			if str(row.stage) not in ["released", "story"] and not profile.get("from_archive", false):
				push_error("Unregistered archive identity in capital story: " + id)
				continue
			row["story_group"] = group.name
			row["story_role"] = profile.get("role", row.designation)
			row["story_note"] = profile.get("story", "本席按既有编制参与首都篇，当前为剧情提案。")
			row["story_designation"] = profile.get("designation", row.designation)
			if profile.has("story_sd"):
				row["story_sd"] = profile.story_sd
			if profile.get("catalogue_portrait", false):
				row["display_portrait"] = profile.portrait
				row["portrait_label"] = profile.get("portrait_label", "本人立绘")
			var story_row: Dictionary = row.duplicate()
			story_row["display_portrait"] = profile.get("portrait", row.portrait)
			if profile.has("portrait_label"):
				story_row["portrait_label"] = profile.portrait_label
			story_row["story_art"] = profile.get("art", row.identity_note)
			raw.capital_rows.append(story_row)
	raw.counts["story"] = raw.rows.size() - base_count
	return raw

static func open(app, back: Callable = Callable(), filter: String = "all", page_num: int = 0) -> void:
	var content: Dictionary = data()
	var all_rows: Array = content.get("rows", [])
	var capital_rows: Array = content.get("capital_rows", [])
	var frontline_rows: Array = content.get("frontline_rows", [])
	var rows: Array = []
	if filter == "frontline":
		rows = frontline_rows
	else:
		for row: Dictionary in (capital_rows if filter == "capital" else all_rows):
			if filter in ["all", "capital"] or (filter == "released" and row.stage == "released") or (filter == "archive" and row.stage != "released"):
				rows.append(row)
	var total_pages: int = maxi(1, ceili(float(rows.size()) / PAGE_SIZE))
	page_num = clampi(page_num, 0, total_pages - 1)
	var layer: Control = app.open_modal("战术娘总图鉴 · 本人资料", back)
	layer.name = "HomeTacticalArchive"
	var released: int = int(content.get("counts", {}).get("released", 0))
	var archived: int = all_rows.size() - released
	var own_sd: int = all_rows.filter(func(row: Dictionary) -> bool: return row.own_sd_registered).size()
	var summary := "%d 位人物 · %d 正式 · %d 档案 | 本人 SD %d / %d" % [all_rows.size(), released, archived, own_sd, all_rows.size()]
	if filter == "frontline":
		var preview_sd := frontline_rows.filter(func(row: Dictionary) -> bool: return ResourceLoader.exists(str(row.sd))).size()
		summary = "首都扩编 %d 个编制 · 演练静态小人 %d / %d" % [frontline_rows.size(), preview_sd, frontline_rows.size()]
	app.label(layer, summary, 370, 205, 850, 39, 21, Design.MUTED)
	var tabs: Array = [["all", "全部 %d" % all_rows.size()], ["released","正式 %d" % released], ["archive","档案 %d" % archived]]
	if not capital_rows.is_empty():
		tabs.append(["capital", "首都篇 %d" % capital_rows.size()])
	if not frontline_rows.is_empty():
		tabs.append(["frontline", "首都扩编 %d" % frontline_rows.size()])
	var tab_step: float = 864.0 / tabs.size()
	for index: int in range(tabs.size()):
		var entry: Array = tabs[index]
		var key: String = entry[0]
		var tab: Button = app.button(layer, entry[1], 370 + index * tab_step, 248, tab_step - 12, 48, func():open(app,back,key,0), filter == key)
		tab.name = "TacticalArchiveFilter_" + key
	for index: int in range(page_num * PAGE_SIZE, mini(rows.size(), (page_num + 1) * PAGE_SIZE)):
		var row: Dictionary = rows[index]
		var id: String = row.id
		var slot: int = index % PAGE_SIZE
		var x: float = 370 + (slot % 3) * 289
		var y: float = 310 + floorf(float(slot) / 3.0) * 106
		var action: Callable = func():detail(app,row,back,filter,page_num)
		var group: String = str(row.get("story_group", ""))
		var stage: String = STAGES.get(row.get("stage", ""), "扩编演练" if filter == "frontline" else "档案")
		var sd_status: String = "本人 SD" if row.get("own_sd_registered", false) else "SD 待制"
		if filter == "frontline":
			action = func():frontline_detail(app,row,back,page_num)
			sd_status = "静态小人" if ResourceLoader.exists(str(row.sd)) else "小人待补"
		var caption: String = "%s · %s\n%s / %s" % [row.name, id, stage, sd_status]
		if not group.is_empty():
			caption = "%s · %s\n阵营 · %s\n%s / %s" % [row.name, id, group, stage, sd_status]
		if filter == "frontline":
			caption = "%s\n%s · %s" % [row.name, id, sd_status]
		var button: Button = app.button(layer, caption, x, y, 275, 96, action)
		button.name = "TacticalArchive_" + id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 17)
		button.icon = Art.texture(str(row.get("display_portrait", row.portrait)))
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 68)
		button.add_theme_constant_override("h_separation", 8)
		button.tooltip_text = str(row.get("story_role", row.designation))
	var previous: Button = app.button(layer,"‹ 上一页",370,633,175,52,func():open(app,back,filter,page_num-1))
	previous.name = "TacticalArchivePrevious"
	previous.disabled = page_num == 0
	app.label(layer, "%d / %d 页 · %d 位" % [page_num+1,total_pages,rows.size()], 570, 633, 300, 52, 22, Design.MUTED)
	var next: Button = app.button(layer,"下一页 ›",900,633,175,52,func():open(app,back,filter,page_num+1))
	next.name = "TacticalArchiveNext"
	next.disabled = page_num + 1 >= total_pages
	app.button(layer,"返回编制",1085,633,151,52,func():back.call() if back.is_valid() else app.close_modal()).name = "TacticalArchiveBack"
	if filter == "frontline":
		app.button(layer, "开始前线演练", 370, 690, 260, 42, func():app.show_page("capital_frontline"), true).name = "CapitalFrontlineArchiveEntry"
	else:
		app.label(layer, "首都篇阵营按人物所属部队登记。" if filter == "capital" else "档案提供本人美术和人物资料。",370,690,865,40,18,Design.MUTED)

static func frontline_detail(app, row: Dictionary, back: Callable, page_num: int) -> void:
	var page_back := func():open(app, back, "frontline", page_num)
	var layer: Control = app.open_modal("%s · %s" % [row.designation, row.id], page_back)
	layer.name = "TacticalArchiveDetail_" + str(row.id)
	app.label(layer, "%s · %s" % [row["class"], row.story_group], 370, 205, 855, 40, 22, Design.MUTED)
	app.picture(layer, str(row.portrait), 370, 260, 280, 350).name = "TacticalIdentityPortrait"
	if ResourceLoader.exists(str(row.sd)):
		app.picture(layer, str(row.sd), 715, 260, 155, 155).name = "CapitalFrontlineStandee"
	else:
		app.label(layer, "本人小人待补", 710, 266, 370, 110, 22, Design.MUTED)
	app.label(layer, "整编 %d 具 · 首批集结上限 %d 具" % [row.bodies, row.first_assembly_cap], 710, 420, 500, 40, 21)
	app.label(layer, "%s · %s · %s" % [row.first_presence_day, row.first_scene, row.opening_zone], 710, 465, 500, 40, 18, Design.MUTED)
	var note: Label = app.label(layer, str(row.scene_role), 710, 505, 500, 100, 20)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	app.button(layer, "返回扩编目录", 370, 675, 410, 50, page_back).name = "TacticalDetailBack"
	app.button(layer, "开始前线演练", 790, 675, 430, 50, func():app.show_page("capital_frontline"), true).name = "CapitalFrontlineArchiveEntry"

static func detail(app, row: Dictionary, back: Callable, filter: String, page_num: int, candidate: bool = false) -> void:
	var id: String = str(row.id)
	var revision: Dictionary = row.get("archived_revision",{})
	var page_back: Callable = func():open(app,back,filter,page_num)
	var layer: Control = app.open_modal("%s · %s" % [row.name, id], page_back)
	layer.name = "TacticalArchiveDetail_" + id
	var actual: bool = bool(row.is_released) and not candidate
	var portrait: String = str(revision.get("portrait","") if candidate else row.get("display_portrait", row.portrait))
	var sheet: String = str(revision.get("sheet","") if candidate else row.sheet)
	var status: String = "正式发布的本人美术" if actual else ("未发布候选稿 · 不替换正式资产" if candidate else str(STAGES.get(row.stage,"档案")) + " · 不可由本页出战")
	if actual and row.has("portrait_label"):
		status = "正式人物 · " + str(row.portrait_label)
	var group: String = str(row.get("story_group", ""))
	var show_story: bool = not group.is_empty() and (filter == "capital" or row.stage == "story")
	var story_sd: String = str(row.get("story_sd", ""))
	var show_story_sd: bool = show_story and not candidate and not story_sd.is_empty() and ResourceLoader.exists(story_sd)
	var designation: String = str(row.get("story_designation", row.designation))
	app.label(layer, designation + " | " + status, 370, 205, 855, 36, 21, Design.MUTED).name = "TacticalIdentityDesignation"
	if not group.is_empty():
		app.label(layer, "首都篇阵营 · " + group, 370, 243, 855, 31, 20).name = "TacticalStoryFaction"
	app.label(layer,"本人立绘",390,275,305,30,19)
	app.label(layer,"剧情职责" if show_story else "本人 SD 动作图",710,275,495,30,19)
	if not portrait.is_empty():
		app.picture(layer,portrait,370,307,305,289).name = "TacticalIdentityPortrait"
	else:
		app.label(layer,"本人立绘尚未入库",390,300,270,200,22,Design.MUTED)
	if show_story:
		var story_width: float = 315.0 if show_story_sd else 495.0
		app.label(layer,str(row.story_role),710,307,story_width,34,21).name = "TacticalStoryRole"
		var summary: Label = app.label(layer,str(row.story_note),710,351,story_width,143,21,Design.MUTED)
		summary.name = "TacticalStoryNote"
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var art_label: String = str(row.get("story_art", row.identity_note))
		var art_description: Label = app.label(layer,art_label,710,510,story_width - 10,80 if show_story_sd else 64,17,Design.MUTED)
		art_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if show_story_sd:
			app.label(layer, "本人静态小人", 1050, 307, 160, 34, 19)
			app.picture(layer, story_sd, 1040, 348, 167, 167).name = "TacticalStoryStandee"
	elif not sheet.is_empty():
		app.picture(layer,sheet,700,307,505,289).name = "TacticalIdentitySheet"
	else:
		app.label(layer,"未制作本人 SD\n不使用其他人物的替代图。",720,320,470,190,24,Design.MUTED)
	var note: String = "%d 帧已发布" % int(row.published_frames) if actual else str(row.art_note)
	if show_story_sd and not actual:
		note = "剧情立绘及本人静态小人"
	if show_story and not actual and row.has("portrait_label"):
		note = str(row.portrait_label) + " · " + note
	if actual and not Frames.available(id):
		note = "正式本人动作表缺失 · 待修复"
	if actual:
		var defaults:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/island-field-book.json"))
		if defaults.units.has(id):note+="　·　紧凑岛默认单兵 %d HP"%int(defaults.units[id])
	app.label(layer,note,370,603,855,40,19,Design.MUTED)
	if not str(row.get("revision_note","")).is_empty():
		app.label(layer,str(row.revision_note),370,638,855,32,17,Design.MUTED)
	app.button(layer,"返回目录",370,678,400,52,page_back).name = "TacticalDetailBack"
	if not revision.is_empty() and bool(row.is_released or str(row.stage) == "isolated"):
		app.button(layer,"查看原登记版" if candidate else "查看档案候选稿",790,678,430,52,func():detail(app,row,back,filter,page_num,not candidate)).name = "TacticalDetailCandidate"
