extends Control
## A temporary pair for this exercise. The owning modal handles dismissal.
const Roster = preload("res://scripts/forks/roster.gd")
const Actor = preload("res://scripts/forks/actor.gd")
const Frames = preload("res://scripts/tactical_art_v2.gd")
const Kit = preload("res://scripts/harbor/harbor_kit.gd")
const CANVAS := Vector2(1600, 900)
const PAGE := 9
var _catalogue: Array[Dictionary] = []
var _lookup: Dictionary = {}
var _chosen: Array[String] = []
var _seat := 0
var _page := 0
var _filter := ""
var _done := false
var _confirm: Callable
var _cancel: Callable
var _sheet: Control
var _results: Control
var _pair: Control
var _query: LineEdit
var _tabs := {}
var _next: Button
var _previous: Button
var _count: Label
var _ready_button: Button
var _preview: SubViewport
var _models: Array[Node3D] = []

func open(_app, selected: Array, confirm: Callable, cancel: Callable) -> void:
	_confirm = confirm
	_cancel = cancel
	_catalogue = Roster.rows()
	for row: Dictionary in _catalogue:
		_lookup[row.id] = row
	for id: String in selected:
		if _lookup.has(id) and not _chosen.has(id) and _chosen.size() < 2: _chosen.append(id)
	if _chosen.size() < 2: _seat = _chosen.size()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("061923dc")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_sheet = Control.new()
	add_child(_sheet)
	_sheet.size = CANVAS
	resized.connect(_fit)
	_fit()
	_panel(_sheet, Rect2(50, 38, 1500, 824), Kit.MILK)
	_panel(_sheet, Rect2(50, 38, 1500, 100), Kit.INK)
	_panel(_sheet, Rect2(50, 38, 8, 100), Kit.BRASS)
	_text(_sheet, "五汊洲出勤簿", Rect2(91, 48, 380, 77), 41, Kit.FOAM, true)
	_text(_sheet, "任选两位搭档  ·  仅本局生效，不改变持有或编制", Rect2(492, 56, 788, 62), 23, Kit.QUIET)
	_button(_sheet, "Back", "返回", Rect2(1365, 57, 144, 60), _leave, "sea")
	var filters := ["all", "aid", "builder", "courier", "guard"]
	for i: int in filters.size():
		var role: String = filters[i] if i else ""
		_tabs[role] = _button(_sheet, "Filter_" + filters[i], Roster.TITLES.get(role, "全部"), Rect2(85 + i*112, 162, 104, 55), _choose_filter.bind(role), "paper")
	_query = LineEdit.new()
	_query.name = "Search"
	_query.placeholder_text = "姓名、编号、编制或载具"
	_query.clear_button_enabled = true
	_query.add_theme_font_override("font", Kit.Design.font(500))
	_query.add_theme_font_size_override("font_size", 21)
	_query.add_theme_color_override("font_color", Kit.INK)
	_query.add_theme_color_override("font_placeholder_color", Kit.PENCIL)
	_query.add_theme_color_override("caret_color", Kit.INK)
	_query.add_theme_color_override("clear_button_color", Kit.INK)
	_query.add_theme_stylebox_override("normal", Kit.frame(Kit.FOAM, 12))
	_query.text_changed.connect(func(_text_value): _page = 0; _refresh())
	_put(_sheet, _query, Rect2(666, 162, 369, 55))
	_results = Control.new()
	_put(_sheet, _results, Rect2(85, 235, 950, 506))
	_previous = _button(_sheet, "Previous", "‹  上一页", Rect2(85, 767, 165, 58), _turn.bind(-1), "sea")
	_count = _text(_sheet, "", Rect2(265, 767, 590, 58), 22, Kit.INK)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next = _button(_sheet, "Next", "下一页  ›", Rect2(870, 767, 165, 58), _turn.bind(1), "sea")
	_panel(_sheet, Rect2(1064, 162, 1, 665), Kit.RULE)
	_text(_sheet, "本次搭档", Rect2(1091, 156, 400, 52), 30, Kit.INK, true)
	_text(_sheet, "点右侧选席位，再点左侧人选替换。", Rect2(1091, 204, 432, 37), 21, Kit.PENCIL)
	_pair = Control.new()
	_put(_sheet, _pair, Rect2(1091, 254, 422, 302))
	_make_preview()
	_ready_button = _button(_sheet, "Confirm", "确认出勤", Rect2(1091, 761, 422, 66), _accept, "primary")
	_choose_filter("")
	_draw_pair()
	_tabs[""].grab_focus()

func _fit() -> void:
	var ratio := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	_sheet.scale = Vector2.ONE * ratio
	_sheet.position = (size - CANVAS * ratio) * .5

func _put(parent: Control, item: Control, rect: Rect2) -> void:
	parent.add_child(item)
	item.position = rect.position
	item.size = rect.size

func _panel(parent: Control, rect: Rect2, tint: Color) -> void:
	var block := ColorRect.new()
	block.color = tint
	block.mouse_filter = MOUSE_FILTER_IGNORE
	_put(parent, block, rect)

func _text(parent: Control, value: String, rect: Rect2, pixels: int, tint: Color, serif := false) -> Label:
	var item := Kit.label(value, pixels, tint, 500, serif)
	item.max_lines_visible = 1
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_put(parent, item, rect)
	return item

func _button(parent: Control, key: String, title: String, rect: Rect2, callback: Callable, style: String) -> Button:
	var button := Kit.button(title, callback, style)
	button.name = key
	button.custom_minimum_size = Vector2.ZERO
	_put(parent, button, rect)
	return button

func _empty(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _choose_filter(role: String) -> void:
	_filter = role
	_page = 0
	for key: String in _tabs: Kit.style(_tabs[key], "stamp" if key == role else "paper", 22, 5)
	_refresh()

func _turn(delta: int) -> void:
	_page += delta
	_refresh()

func _refresh() -> void:
	_empty(_results)
	var matches: Array[Dictionary] = []
	var needle := _query.text.strip_edges()
	for row: Dictionary in _catalogue:
		if not _filter.is_empty() and row.role != _filter: continue
		if not needle.is_empty() and ("%s %s %s %s" % [row.name, row.id, row.designation, row.vehicle]).findn(needle) < 0: continue
		matches.append(row)
	var pages := maxi(1, ceili(float(matches.size()) / PAGE))
	_page = clampi(_page, 0, pages - 1)
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= pages
	_count.text = "第 %d / %d 页     ·     %d 个条目" % [_page + 1, pages, matches.size()]
	if matches.is_empty(): _text(_results, "没有匹配的人选，试试其他姓名或编号。", Rect2(216, 204, 640, 74), 25, Kit.PENCIL)
	for i: int in mini(PAGE, matches.size() - _page * PAGE):
		var row: Dictionary = matches[_page * PAGE + i]
		var slot := _chosen.find(row.id)
		var card := _button(_results, "Pick_" + row.id, "", Rect2(i % 3 * 320, floori(i / 3.) * 172, 310, 162), _select.bind(row.id), "sea" if slot != -1 else "paper")
		if slot == -1: card.add_theme_stylebox_override("normal", Kit.frame(Kit.FOAM))
		card.tooltip_text = "%s  ·  %s\n%s\n%s  ·  %s" % [row.name, row.id, row.designation, row.vehicle, row.specialty+"\n"+row.trait]
		var ink := Kit.FOAM if slot != -1 else Kit.INK
		var muted := Kit.QUIET if slot != -1 else Kit.PENCIL
		_panel(card, Rect2(0, 0, 5, 162), Roster.COLORS[row.role])
		_portrait(card, row)
		var title := _text(card, row.name, Rect2(114, 8, 192, 40), 25, ink, true)
		var size_px := 25
		while size_px > 15 and Kit.face().get_string_size(row.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > 190: size_px -= 1
		title.add_theme_font_size_override("font_size", size_px)
		_text(card, "守护 · 对潮灵 ×2" if row.role == "guard" else row.specialty, Rect2(114, 48, 192, 35), 18, ink)
		_text(card, row.vehicle, Rect2(114, 83, 190, 32), 19, muted)
		var status: String = row.status
		if slot != -1: status += "  ·  %d 席" % (slot + 1)
		_text(card, status, Rect2(114, 119, 190, 32), 18, Kit.BRASS if slot != -1 else Kit.SEA if row.is_released else Kit.VERMILION)
		_text(card, row.id, Rect2(17, 120, 100, 30), 17, muted)
	_focus_ring()

func _portrait(parent: Button, row: Dictionary) -> void:
	var texture: Texture2D
	if row.animated:
		var pose := Frames.frame(row.id, "idle", 0.)
		if not pose.is_empty() and ResourceLoader.exists(pose.source):
			var cell := AtlasTexture.new()
			cell.atlas = Frames.texture(pose.source)
			cell.region = Rect2(pose.rect[0], pose.rect[1], pose.rect[2], pose.rect[3])
			texture = cell
	elif not row.standee.is_empty():
		texture = Frames.texture(row.standee)
	if texture == null and not row.portrait.is_empty(): texture = Frames.texture(row.portrait)
	if texture == null: return
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture = texture
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	_put(parent, picture, Rect2(11, 10, 99, 107))

func _select(id: String) -> void:
	if _chosen.has(id):
		_seat = _chosen.find(id)
	else:
		if _seat < _chosen.size(): _chosen[_seat] = id
		else: _chosen.append(id)
		_seat = 1 - _seat
	_draw_pair()
	_refresh()
	_results.get_node("Pick_" + id).grab_focus()

func _focus_seat(slot: int) -> void:
	_seat = slot
	_draw_pair()
	_pair.get_node("Seat%d" % (slot + 1)).grab_focus()

func _draw_pair() -> void:
	_empty(_pair)
	for i: int in 2:
		var active := i == _seat
		var seat := _button(_pair, "Seat%d" % (i + 1), "", Rect2(0, i*154, 422, 142), _focus_seat.bind(i), "sea" if active else "paper")
		var ink := Kit.FOAM if active else Kit.INK
		_text(seat, "%02d" % (i + 1), Rect2(18, 15, 46, 48), 25, Kit.BRASS if active else Kit.VERMILION, true)
		if i >= _chosen.size():
			_text(seat, "空席", Rect2(79, 15, 299, 48), 25, ink)
			continue
		var row: Dictionary = _lookup[_chosen[i]]
		_text(seat, row.name, Rect2(71, 12, 327, 43), 26 if row.name.length() < 9 else 22, ink, true)
		_text(seat, Roster.TITLES[row.role]+"  ·  "+row.trait, Rect2(72, 53, 343, 40), 20, ink)
		_text(seat, "%s   ·   %s" % [row.vehicle, row.status], Rect2(72, 93, 334, 36), 20, Kit.QUIET if active else Kit.PENCIL)
	_ready_button.disabled = _chosen.size() != 2
	_preview_pair()
	_focus_ring()

func _focus_ring() -> void:
	var buttons: Array[Control] = []
	for item in _sheet.find_children("*", "Control", true, false):
		if item is LineEdit or (item is Button and not item.disabled): buttons.append(item)
	for i: int in buttons.size():
		buttons[i].focus_next = buttons[i].get_path_to(buttons[(i+1) % buttons.size()])
		buttons[i].focus_previous = buttons[i].get_path_to(buttons[i-1])

func _make_preview() -> void:
	var stage := SubViewportContainer.new()
	stage.mouse_filter = MOUSE_FILTER_IGNORE
	_panel(_sheet, Rect2(1091, 574, 422, 161), Kit.INK)
	_put(_sheet, stage, Rect2(1091, 574, 422, 161))
	_preview = SubViewport.new()
	_preview.size = Vector2i(422, 161)
	_preview.own_world_3d = true
	_preview.transparent_bg = true
	stage.add_child(_preview)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 42
	_preview.add_child(camera)
	camera.position = Vector3(0, 58, 68)
	camera.look_at(Vector3(0, 5, 0))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.light_energy = 1.45
	_preview.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-28, 148, 0)
	fill.light_energy = .78
	_preview.add_child(fill)

func _preview_pair() -> void:
	for n in _models: n.queue_free()
	_models.clear()
	for i: int in _chosen.size():
		var model := Actor.new()
		_preview.add_child(model)
		model.position = Vector3(-30 + i * 54, 0, 0)
		model.rotation.y = 2.48
		model.setup(_lookup[_chosen[i]])
		_models.append(model)

func _process(delta: float) -> void:
	for i: int in _models.size():
		_models[i].animate(delta, i == _seat, i == _seat)

func _accept() -> void:
	if _done or _chosen.size() != 2: return
	_done = true
	_confirm.call(_chosen.duplicate())

func _leave() -> void:
	if _done: return
	_done = true
	_cancel.call()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _done: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()
