extends RefCounted
## Two entry points, shared by the harbor and sortie book. Scenario data stays in the original services.
const Kit = preload("res://scripts/harbor/harbor_kit.gd")
const Cinema = preload("res://scripts/cinematic_presentation.gd")
const Forks = preload("res://scripts/forks/chapter.gd")

static func land(app, lesson: String = "landing") -> void:
	if app.screen not in ["harbor", "modes"] or app.home_exercise_session != null and app.home_exercise_session.active:
		return
	var prepared: Dictionary = app.home.latest_training(lesson)
	if not prepared.get("ok", false):
		app.notify(prepared)
		return
	await app.launch_home_exercise(prepared.request)
	if app.screen == "battle" and app.home_exercise_session.active and app.battle_controller != null:
		app.battle_controller.set_primary_map("land")

static func sea(app) -> void:
	if app.screen not in ["harbor", "modes"]:
		return
	if not app.economy.state.get("active_run", {}).is_empty():
		app.resume_run()
		return
	# The same course and save path as the academy. No copied game settings.
	load("res://scripts/modes_presentation.gd").day_course(app)

static func shortcuts(app) -> void:
	var chapter: Button = app.button(app.page, "五汊洲  ·  第五盏灯", 70, 147, 314, 86, Forks.present.bind(app))
	chapter.name = "ForksQuickStart"
	chapter.tooltip_text = "海陆联动剧情章。全图鉴体验编队，独立存档。"
	Kit.style(chapter, "sea", 25)
	chapter.add_theme_font_override("font", Kit.face())
	app.panel(app.page,70,147,6,86,Kit.BRASS)
	var active: bool = not app.economy.state.get("active_run", {}).is_empty()
	var width := 440 if active else 215
	var ground: Button = app.button(app.page, "MCP 陆战", 1100, 156, width, 112, land.bind(app))
	ground.name = "LandQuickStart"
	ground.tooltip_text = "借用教学部队，直接进入岛屿训练。演习不消耗个人物资。"
	_shortcut(app, ground, "无损训练")
	if not active:
		var fleet: Button = app.button(app.page, "舰娘海战", 1325, 156, 215, 112, sea.bind(app))
		fleet.name = "FleetQuickStart"
		fleet.tooltip_text = "使用舰桥学堂的教学编队开始昼间实操。课程占用航次，可保存续玩。"
		_shortcut(app, fleet, "舰队实操")
		ground.grab_focus()

static func _shortcut(app, button: Button, subtitle: String) -> void:
	Kit.style(button, "primary", 27)
	button.add_theme_font_override("font", Kit.face())
	for state: String in ["normal","hover","pressed","focus"]:
		button.get_theme_stylebox(state).content_margin_bottom = 29
	var sub: Label = app.label(button, subtitle, 0, 515, 1600, 296, 18, Kit.INK)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

static func _action(app, id: String, title: String, rect: Rect2, callback: Callable, kind: String) -> Button:
	var button: Button = app.button(app.page, title, rect.position.x, rect.position.y, rect.size.x, rect.size.y, callback)
	button.name = id
	Kit.style(button, kind, 22)
	return button

static func _banner(app, x: float, art: String, title: String, line: String) -> void:
	var photo := Control.new()
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.clip_contents = true
	app.place(photo, app.page, x, 126, 736, 315)
	app.picture(photo, art, 0, 0, 1600, 900, true)
	Cinema.gradient(app, photo, Rect2(0, 0, 1600, 900), Color("0c282f00"), Color("071f27fa"))
	var heading: Label = app.label(app.page, title, x + 28, 304, 680, 72, 43, Kit.FOAM)
	heading.add_theme_font_override("font", Kit.face())
	app.label(app.page, line, x + 30, 382, 682, 37, 21, Kit.FOAM)
	app.panel(app.page, x, 441, 736, 112, Kit.DEPTH)

static func render(app) -> void:
	var active: bool = not app.economy.state.get("active_run", {}).is_empty()
	_banner(app, 48, "res://assets/story/canon-v2/one-mind-tactical.png", "MCP 陆地作战", "选一支部队，试着在岛上移动。训练不消耗自己的物资。")
	_banner(app, 816, "res://assets/story/canon-v2/one-mind-crew.png", "舰娘舰队海战", "用教学编队熟悉海图。可以暂停，也能保存航次再回来。")
	var training := _action(app, "LandTraining", "登陆训练", Rect2(70,463,216,68), land.bind(app), "primary")
	_action(app, "VehicleTraining", "车步协同", Rect2(302,463,220,68), land.bind(app, "combined_arms"), "sea")
	_action(app, "IslandRoute", "岛屿攻防", Rect2(538,463,222,68), app.show_page.bind("home"), "sea")
	var fleet := _action(app, "FleetTraining", "继续航次" if active else "舰队实操", Rect2(838,463,216,68), sea.bind(app), "primary")
	_action(app, "FleetLessons", "舰桥学堂", Rect2(1070,463,220,68), app.show_page.bind("academy"), "sea")
	var arena := _action(app, "FleetArena", "舰队竞技", Rect2(1306,463,222,68), app.show_page.bind("arena"), "sea")
	arena.tooltip_text = "人机排位与 3v3，真人对战待开放"
	var routes := [["剧情航线", "canon_catalog", "story", "第五小队的救援"], ["五汊洲", "tidal_forks", "compass", "舰娘与 MCP 联合剧情"], ["搜打撤", "expedition", "compass", "登岛带回物资"]]
	for index in routes.size():
		var row: Array = routes[index]
		var x := 48 + 508 * index
		var callback: Callable = Forks.present.bind(app) if index==1 else app.show_page.bind(row[1])
		var route := _action(app, "Mode_" + row[1], row[0], Rect2(x, 586, 488, 114), callback, "primary" if index==1 else "paper")
		route.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for state: String in ["normal","hover","pressed","focus"]:
			route.get_theme_stylebox(state).content_margin_left = 86
			route.get_theme_stylebox(state).content_margin_bottom = 35
		route.add_theme_font_override("font", Kit.face())
		route.add_theme_font_size_override("font_size", 28)
		app.icon(app.page, row[2], x + 25, 622, 42, 42, Kit.SEA)
		app.label(app.page, row[3], x + 88, 645, 383, 40, 20, Kit.INK)
	var links := {"编队整备":"formation", "历史战役":"campaign", "资源海域":"resources", "天梯挑战":"ladder", "航次档案":"archives"}
	var i := 0
	for title: String in links:
		var route: String = links[title]
		_action(app, "Mode_" + route, title, Rect2(48 + 304*i, 745, 288, 72), app.show_page.bind(route), "paper")
		i += 1
	(fleet if active else training).grab_focus()
