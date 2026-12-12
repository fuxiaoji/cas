extends RefCounted
## Sea HUD presentation. All orders still go through LegacyBattle.
const Kit = preload("res://scripts/harbor/harbor_kit.gd")

const HELP := [
	["选队", "点左下角的舰娘卡。金框标出所选舰娘，同一个队号属于同一支编队。多队时点「下一队」可直接选中下一支编队的领舰。"],
	["画线", "点「领舰移动」，再点海面放下航点。金色线条是草稿。「撤销一点」退一步，「取消草稿」放弃这次编辑。"],
	["确认", "看看下方的编队名和航点数，确认无误再点「下达航线」。按钮变灰时，先看草稿下方的提示。每支编队需要单独画线。"],
	["航行", "右上角显示「开始」时，时间还停着。点它继续，随时能再暂停。滚轮缩放，按住鼠标右键拖动海图，点「◎」回到舰队。"],
]

static func stopped(group: Dictionary) -> bool:
	return str(group.get("notice", "")).contains("因航行危险停止")

static func route_status(group: Dictionary) -> String:
	if stopped(group):
		return "航行已停止"
	var count: int = group.get("points", []).size()
	return "已设 %d 个航点" % count if count > 0 else "尚无航线"

static func help(app, trigger: Button) -> void:
	if is_instance_valid(app.modal):
		return
	var resume: bool = app.running
	app.running = false
	if resume and app.audio != null:
		app.audio.set_paused(true)
	var layer: Control = app.open_modal("海图操作　/　阅读时已暂停")
	layer.name = "FleetHelp"
	for index: int in HELP.size():
		var row: Array = HELP[index]
		var y := 220 + index * 112
		app.panel(layer, 368, y, 864, 1, Kit.RULE)
		app.label(layer, "%02d" % (index + 1), 368, y + 18, 56, 42, 23, Kit.VERMILION)
		app.label(layer, row[0], 424, y + 18, 74, 42, 24, Kit.SEA)
		app.label(layer, row[1], 506, y + 16, 710, 90, 21, Kit.INK)
	var back := Kit.button("回到海图", app.close_modal, "primary")
	back.name = "CloseFleetHelp"
	back.custom_minimum_size = Vector2.ZERO
	app.place(back, layer, 998, 671, 225, 54)
	var controls := layer.find_children("*", "Button", true, false)
	for i: int in controls.size():
		var button: Button = controls[i]
		button.focus_next = button.get_path_to(controls[(i + 1) % controls.size()])
		button.focus_previous = button.get_path_to(controls[i - 1])
	back.grab_focus()
	# Closing with Esc and both modal navigation buttons follow the same path.
	layer.tree_exited.connect(func() -> void:
		if not is_instance_valid(app) or app.screen != "battle" or not is_instance_valid(trigger) or not trigger.is_inside_tree():
			return
		if resume and app.core.view.get("result") == null:
			app.running = true
			if app.audio != null:
				app.audio.set_paused(false)
		trigger.grab_focus()
	, CONNECT_ONE_SHOT)

static func card_badge(card: Button) -> Label:
	var badge := Kit.label("", 15, Kit.FOAM, 600)
	badge.name = "Group"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	badge.position = Vector2(4, 4)
	badge.size = Vector2(46, 22)
	return badge

static func placeholder(card: Button, id: int) -> void:
	# Unmapped ships keep the actual ship ID. A class is not a character.
	var flag := Kit.label("%02d" % id, 27, Kit.FOAM, 600)
	flag.name = "ShipNumber"
	flag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	flag.add_theme_stylebox_override("normal", Kit.frame(Kit.DEPTH, 6))
	card.add_child(flag)
	flag.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	flag.offset_left = -42
	flag.offset_right = 42
	flag.offset_top = -29
	flag.offset_bottom = 19
	var emblem := Kit.mark("fleet", Kit.QUIET, 23)
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag.add_child(emblem)
	emblem.position = Vector2(4, 12)
	card.tooltip_text += "\n本局舰号 %d · 暂无本人头像" % id

static func style_card(row: Dictionary, number: int, selected: bool, same_group: bool, lead: bool) -> void:
	var key := number * 8 + int(selected) * 4 + int(same_group) * 2 + int(lead)
	if row.get("appearance") == key:
		return
	row.appearance = key
	var card: Button = row.button
	var badge: Label = row.badge
	var tint := Kit.BRASS if selected else Kit.SEA if same_group else Kit.INK
	badge.text = "%d 队" % number if number > 0 else "单舰"
	if lead:
		badge.text += " · 领"
	badge.size.x = 70 if lead else 46
	badge.add_theme_color_override("font_color", Kit.DEPTH if selected else Kit.FOAM)
	badge.add_theme_stylebox_override("normal", Kit.frame(tint))
	row.label.add_theme_color_override("font_color", Kit.DEPTH if selected else Kit.FOAM)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box := Kit.frame(Kit.BRASS if selected else Kit.SEA if same_group else Kit.DEPTH)
		box.set_border_width_all(4 if selected or state != "normal" else 1)
		box.border_color = Kit.FOAM if state != "normal" else tint
		card.add_theme_stylebox_override(state, box)
	row.hp.get_theme_stylebox("fill").bg_color = Kit.SEA if selected else Color("9ae5cb")
