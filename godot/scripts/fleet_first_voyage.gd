extends RefCounted
## UI hints only. Native tutorialSteps decide progress, even after a reload.
const Kit = preload("res://scripts/harbor/harbor_kit.gd")
const FleetCommand = preload("res://scripts/fleet_command.gd")

static func applies(chapter: Dictionary) -> bool:
	return chapter.get("stageId") == "c1-breakout" and chapter.get("missionProfile") == "canon-missions-v3"

static func style(guide: Control) -> void:
	var paper := Kit.frame(Kit.MILK)
	paper.border_width_top = 5
	paper.border_color = Kit.BRASS
	guide.get_node("Card").add_theme_stylebox_override("panel", paper)
	guide.get_node("Card/Chapter").add_theme_color_override("font_color", Kit.SEA)
	guide.get_node("Card/Title").add_theme_font_override("font", Kit.face())
	guide.get_node("Card/Title").add_theme_color_override("font_color", Kit.INK)
	guide.get_node("Card/Body").add_theme_color_override("font_color", Kit.PENCIL)
	Kit.style(guide.get_node("Card/Action"), "primary")
	Kit.style(guide.get_node("Card/Collapse"), "paper", 18, 5)
	Kit.style(guide.get_node("Reopen"), "sea", 19, 5)

static func observe(guide, step: Dictionary, kind: String) -> void:
	var app = guide.app
	var battle = app.battle_controller
	var key := "canon_" + str(step.get("id", "wait"))
	var salvage: Dictionary = app.core.view.get("salvage", {})
	if salvage.get("extracting") is Dictionary or step.is_empty():
		_watch(guide, key, "撤离已受理" if salvage.get("extracting") is Dictionary else "正在等待战报")
		return
	if app.sea.editing or not app.sea.planned.is_empty():
		var name := str(battle._fleet().get("name", "所选编队"))
		if app.sea.planned.is_empty():
			guide._set_step(key, "在海面点一个航点", "正在给%s画线。点%s附近的海面，金线会显示航路草稿。" % [name, "集结撤离标记" if kind == "rally" else "返航信标"], "", Callable())
		else:
			guide._set_step(key, "确认这条航线", "收令的是%s。点下方「下达航线」，其他编队的航线会保留。" % name, "", Callable(), "下达航线")
		return
	if kind == "extract":
		if app.selection_kind == "exit":
			guide._set_step(key, "接大家回去", "已经选中归航水域。点下方「开始撤离」申请接驳。", "", Callable(), "开始撤离")
		else:
			guide._set_step(key, "人都到齐了", "选中归航水域后，就能申请接驳。到达这里不会自动撤离。", "选择归航区", _select_exit.bind(guide))
		return
	var selected: int = battle.fleet_id if app.selection_kind == "ship" else -1
	var group := _unassigned(app.core.view, app.sea.exit_region(0), int(step.get("fleet_id", -1)), selected, kind)
	if group.is_empty():
		_watch(guide, key, "等待全队集结" if kind == "rally" else "等待避难船抵达信标")
		return
	var id := int(group.id)
	var name := str(group.name)
	if id == selected:
		guide._set_step(key, "给%s画航线" % name, "这条航线只交给当前编队。准备好后，海图会移到%s。" % ("归航区" if kind == "rally" else "返航信标"), "准备画航线", _prepare.bind(guide, step))
		return
	var target := {"action":"route", "fleet_id":id, "ship_id":int(group.leader)}
	var escort := kind == "escort" and id == int(step.get("fleet_id", -1))
	var button := "定位并选择领舰" if kind == "move" else "定位并选择避难船" if escort else "选择" + name
	var title := "先选中你的编队" if kind == "move" else "接上避难船" if escort else "还差" + name
	var body := "点下方按钮，找到%s的领舰。左下角的金框表示你选中了谁。" % name
	if FleetCommand.stopped(group):
		title = "这支编队还没到"
		body = "%s航行已停止。选择她，重新安排航线。" % name
	elif escort:
		body = "避难船也有独立的航线。选择她时，刚才下达的航线会保留。"
	elif kind != "move":
		body = "%s还没有航线。选择这支编队，带大家一起回去。" % name
	guide._set_step(key, title, body, button, guide._locate_canon_step.bind(target))

static func _prepare(guide, step: Dictionary) -> void:
	guide.app.battle_controller.choose_route("follow")
	if step.get("point") is Dictionary:
		_frame_route(guide, guide.app.sea.pos(step.point))

static func _select_exit(guide) -> void:
	guide._locate_exit()
	if guide.app.selection_kind == "exit":
		_frame_route(guide, guide.app.sea.pos(guide.app.selected))

# Only the guide's explicit locate actions adjust the camera. Keep the route
# and its starting group in the open gap between the card and the HUD.
static func _frame_route(guide, point: Vector2) -> void:
	var sea = guide.app.sea
	var area: Rect2 = sea.exit_region(0)
	area = area.expand(point) if area.has_area() else Rect2(point, Vector2.ZERO)
	for ship: Dictionary in guide.app.core.view.get("ships", []):
		if float(ship.hp) > 0:
			area = area.expand(sea.pos(ship))
	var room := Rect2(sea.size * Vector2(.34, .25), sea.size * Vector2(.515, .44))
	var span: Vector2 = (sea.project(area.end) - sea.project(area.position)).abs()
	var fit := minf(room.size.x / maxf(span.x, 1), room.size.y / maxf(span.y, 1))
	sea.zoom = maxf(.7, sea.zoom * minf(1.0, fit))
	sea.pan += room.get_center() - sea.project(area.get_center()) + sea.combat_offset
	sea.queue_redraw()

static func _watch(guide, key: String, title: String) -> void:
	if guide.app.running:
		guide._set_step(key, title, "时间正在推进。右上角可随时暂停，已经下达的航线会保留。", "", Callable())
	else:
		guide._set_step(key, title, "时间已暂停。点右上角「开始」，海上的时间才会继续。", "", Callable(), "开始")

# Prefer a manually selected, unassigned group. Never tell a player to reissue
# a route just because its recipient hasn't arrived yet.
static func _unassigned(view: Dictionary, bounds: Rect2, preferred: int, selected: int, kind: String) -> Dictionary:
	var outside := {}
	for ship: Dictionary in view.get("ships", []):
		if float(ship.hp) <= 0:
			continue
		var id := int(ship.get("fleet", -1))
		var inside := bounds.has_area() and bounds.has_point(Vector2(ship.x, ship.y))
		if not inside or (kind == "escort" and id == preferred):
			outside[id] = true
	var candidate := {}
	for group: Dictionary in view.get("fleets", []):
		var id := int(group.id)
		if not outside.has(id) or (not FleetCommand.stopped(group) and not group.get("points", []).is_empty()):
			continue
		if id == selected:
			return group
		if candidate.is_empty() or id == preferred:
			candidate = group
	return candidate
