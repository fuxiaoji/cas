extends Control
## The playable port administration desk. It displays the account service's
## receipts and runs the same actions when revisiting any chapter.
const Design = preload("res://scripts/ui_design.gd")
const Story = preload("res://scripts/canon_story_service.gd")
const VisualProfile = preload("res://scripts/world3d/scene_visual_profile.gd")
const MODEL_SCENE := "res://scenes/first_five/harbor_landmarks.tscn"
const PORT_SERVICE := "res://scripts/first_five_port_economy.gd"
const NAVY := Color("122d3a")
const DEEP := Color("0d222e")
const PAPER := Color("edf4f1")
const GOLD := Color("efcd8a")
const SUBTLE := Color("a3bcc1")
const RESOURCES := {
	"building_material": "建材", "food": "口粮", "fuel": "燃油",
	"ammunition": "弹药", "silver": "银币"
}

var app
var service
var balance_labels: Dictionary = {}
var actions: VBoxContainer
var action_views: Dictionary = {}
var tabs: HBoxContainer
var group_context: Label
var fellow_card: PanelContainer
var fellow_portrait: TextureRect
var fellow_label: Label
var current_group := "harbor"
var current_rows: Array = []
var orders: VBoxContainer
var order_scroll: ScrollContainer
var chapter_label: Label
var harbor_status: Label
var last_receipt: Label
var status: Label
var scene_root: Node3D
var model: Node3D
var timer: Timer
var current_chapter := 1
var request_sequence := 0

func bind(owner) -> void:
	app = owner
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Design.theme()
	_build()
	if not ResourceLoader.exists(PORT_SERVICE):
		status.text = "港务账本暂未载入，请返回母港。"
		return
	service = load(PORT_SERVICE).new(app.economy)
	_refresh()
	timer = Timer.new()
	timer.wait_time = 1.0
	timer.timeout.connect(_refresh_orders)
	add_child(timer)
	timer.start()

func _label(value: String, font_size: int, color: Color = PAPER, weight: int = 400) -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_font_override("font", Design.font(weight))
	item.add_theme_color_override("font_color", color)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return item

func _button(value: String, callback: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = value
	item.custom_minimum_size = Vector2(132, 52)
	item.focus_mode = Control.FOCUS_ALL
	Design.apply_button(item, primary)
	item.pressed.connect(callback)
	return item

func _pad(node: Control, padding: int) -> MarginContainer:
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, padding)
	node.add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return pad

func _surface(color: Color = NAVY) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color("426674")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 15
	style.content_margin_bottom = 15
	panel.add_theme_stylebox_override("panel", style)
	return panel

func _section_title(value: String) -> Label:
	return _label(value, 23, GOLD, 600)

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = DEEP
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	_pad(self, 26).add_child(root)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)
	var back_button := _button("‹ 母港", app.go_home)
	header.add_child(back_button)
	var heading := _label("返航灯岛　/　港务中心", 29, PAPER, 700)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	header.add_child(_button("海岛家园", func(): app.show_page("home")))
	header.add_child(_button("继续剧情", func(): app.show_page("canon_catalog"), true))
	back_button.grab_focus()

	var balance_bar := HBoxContainer.new()
	balance_bar.add_theme_constant_override("separation", 12)
	root.add_child(balance_bar)
	for id: String in RESOURCES:
		var card := _surface()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		balance_bar.add_child(card)
		var content := VBoxContainer.new()
		card.add_child(content)
		content.add_child(_label(RESOURCES[id], 18, SUBTLE, 500))
		var amount := _label("—", 28, PAPER, 600)
		amount.name = "Balance_" + id
		content.add_child(amount)
		balance_labels[id] = amount

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left_panel := _surface()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.12
	body.add_child(left_panel)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	left_panel.add_child(left)
	chapter_label = _section_title("返航灯岛")
	left.add_child(chapter_label)
	_build_viewport(left)
	left.add_child(_label("港内工单", 22, GOLD, 600))
	order_scroll = ScrollContainer.new()
	order_scroll.custom_minimum_size = Vector2(0, 116)
	order_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(order_scroll)
	orders = VBoxContainer.new()
	orders.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_scroll.add_child(orders)
	harbor_status = _label("", 18, SUBTLE)
	left.add_child(harbor_status)
	last_receipt = _label("", 18, PAPER)
	left.add_child(last_receipt)

	var action_panel := _surface()
	action_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(action_panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 9)
	action_panel.add_child(right)
	right.add_child(_section_title("港务、工程与运输"))
	right.add_child(_label("实际用料、工时、租金和交付结果会记入航海账。", 17, SUBTLE))
	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	right.add_child(tabs)
	var tab_names := {"harbor":"港务工单", "recruit":"招募 / 自选", "research":"培养 / 研究"}
	for tab_id in tab_names:
		var button := _button(tab_names[tab_id], _switch_group.bind(tab_id), tab_id == current_group)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_pressed = tab_id == current_group
		button.name = "Tab_" + tab_id
		tabs.add_child(button)
	group_context = _label("", 17, SUBTLE)
	right.add_child(group_context)
	group_context.hide()
	fellow_card = _surface(Color("23505a"))
	right.add_child(fellow_card)
	var fellow_row := HBoxContainer.new()
	fellow_row.add_theme_constant_override("separation", 12)
	fellow_card.add_child(fellow_row)
	fellow_portrait = TextureRect.new()
	fellow_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fellow_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fellow_portrait.custom_minimum_size = Vector2(68,68)
	fellow_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fellow_row.add_child(fellow_portrait)
	fellow_label = _label("",17,PAPER,500)
	fellow_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fellow_row.add_child(fellow_label)
	fellow_card.hide()
	var scroll := ScrollContainer.new()
	scroll.name = "PortActionsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scroll)
	actions = VBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(actions)
	var footer := _surface(Color("163b46"))
	root.add_child(footer)
	status = _label("选择货运或工程合同，安排好下一次返航。", 19)
	status.name = "PortReceipt"
	footer.add_child(status)

func _build_viewport(parent: VBoxContainer) -> void:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.custom_minimum_size = Vector2(320, 260)
	parent.add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	VisualProfile.apply_viewport(viewport,container,VisualProfile.quality())
	container.add_child(viewport)
	scene_root = Node3D.new()
	viewport.add_child(scene_root)
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("accbd2")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("dbe4e1")
	environment.ambient_light_energy = 0.50
	world_environment.environment = environment
	scene_root.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-47, -31, 0)
	sun.light_color = Color("ffe1ae")
	sun.light_energy = 0.68
	sun.shadow_enabled = true
	scene_root.add_child(sun)
	var camera := Camera3D.new()
	camera.name = "HarborCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 24.5
	camera.far = 300
	scene_root.add_child(camera)
	camera.position = Vector3(21, 19, -27)
	camera.look_at(Vector3(0, 2.6, 1.5), Vector3.UP)
	camera.current = true
	if ResourceLoader.exists(MODEL_SCENE):
		model = load(MODEL_SCENE).instantiate()
		scene_root.add_child(model)
		model.configure(current_chapter)

func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _chapter() -> int:
	var story = Story.new(app.economy)
	if not story.enabled():
		return 1
	var selected := str(story.state().get("selected", "chapter-01"))
	return clampi(int(selected.get_slice("-", selected.get_slice_count("-") - 1)), 1, 5)

func _refresh() -> void:
	var result: Dictionary = service.overview()
	if not result.get("ok", false):
		status.text = str(result.get("message", "港务账本未就绪"))
		return
	var balances: Dictionary = result.get("balances", {})
	var capacities: Dictionary = result.get("capacities", {})
	for id: String in RESOURCES:
		var value := int(balances.get(id, 0))
		var cap := int(capacities.get(id, 0))
		balance_labels[id].text = "%d / %d" % [value, cap] if cap > 0 else str(value)
	var chapter := _chapter()
	chapter_label.text = ["返航灯岛 · 初次归航", "最后一船淡水 · 修复泵房", "沉船与归航者 · 港口运输", "三港护航协定 · 港间往来", "被调走的守军 · 风暴季"][chapter - 1]
	if chapter != current_chapter:
		current_chapter = chapter
		if is_instance_valid(model):
			model.configure(chapter)
	if app.audio != null:
		app.audio.set_port_ambience("storm" if chapter==5 else "pump" if chapter==2 else "calm")
	current_rows = result.get("actions", [])
	_render_actions(current_rows)
	_render_orders(result.get("orders", []))
	_update_group_context(result)
	_update_harbor_state(result)
	Story.new(app.economy).visit_port_tab(current_group)

func _update_harbor_state(result: Dictionary) -> void:
	var charter: Dictionary = result.get("charter", {})
	var surplus: Dictionary = result.get("awaiting_storage", {})
	var surplus_parts := PackedStringArray()
	for key: String in surplus:
		if int(surplus[key]) > 0:
			surplus_parts.append("%s %d" % [RESOURCES.get(key,key), int(surplus[key])])
	var storage_text := "　临时卸货待入仓：" + "、".join(surplus_parts) if not surplus_parts.is_empty() else ""
	harbor_status.text = "家园阶段 %s　｜　%s%s" % [str(result.get("tier",1)), "暂无承租艇" if charter.is_empty() else "承租艇船况 %d%%" % int(charter.get("hull", 100)), storage_text]
	var receipt: Dictionary = result.get("last_delivery", {})
	var deliveries := int(result.get("deliveries", 0))
	var research_stock: Dictionary = result.get("research_stock", {})
	last_receipt.text = "累计签收 %d 次　｜　同调 %d　研修 %d" % [deliveries, int(research_stock.get("ur",0)), int(research_stock.get("sr",0))]
	if not receipt.is_empty():
		var label := str(receipt.get("name", receipt.get("title", "最新运单")))
		last_receipt.text += "　｜　" + label
	if is_instance_valid(model):
		model.set_activity(not bool(app.get_meta("reduced_motion", false)))
		model.set_machinery_running(not result.get("orders", []).is_empty())
		model.set_landmark_condition("rescue_tug", not charter.is_empty() and int(charter.get("hull",100)) < 100)
		if current_chapter == 2:
			var story = Story.new(app.economy)
			var proof: Dictionary = story.state().chapters.get("first-five-02", {}).get("proofs", {})
			model.set_landmark_condition("pump_house", not proof.has("c2-repair"))

func _switch_group(group: String) -> void:
	current_group = group
	Story.new(app.economy).visit_port_tab(group)
	for tab: Button in tabs.get_children():
		var selected := str(tab.name) == "Tab_" + group
		tab.set_pressed_no_signal(selected)
		Design.apply_button(tab, selected)
	_render_actions(current_rows)
	_update_group_context(service.overview())

func _update_group_context(result: Dictionary) -> void:
	group_context.visible = current_group != "harbor"
	var fellow: Dictionary = result.get("selected_fellow", {})
	fellow_card.visible = current_group=="research" and not fellow.is_empty()
	if fellow_card.visible:
		var photo := str(fellow.get("portrait",""))
		if str(fellow_portrait.get_meta("photo",""))!=photo:
			fellow_portrait.texture = load(photo) if ResourceLoader.exists(photo) else null
			fellow_portrait.set_meta("photo",photo)
		fellow_portrait.visible = fellow_portrait.texture!=null
		fellow_label.text = "%s　%s\n研修等级 %s　｜　勤务技能 %s　｜　已签收报告 %d/2" % [
			str(fellow.get("name","")),str(fellow.get("card_label","")),
			str(fellow.get("level",0)),str(fellow.get("skill",0)),
			fellow.get("assignments",{}).size()]
	if current_group == "recruit":
		var coupons: Dictionary = result.get("coupons", {})
		var available := PackedStringArray()
		for rarity: String in ["SSR", "UR"]:
			if coupons.has(rarity) and str(coupons[rarity].get("claimed","")).is_empty():
				available.append(rarity)
		var voucher_text := "暂无待领取自选" if available.is_empty() else "可自选："+"、".join(available)
		group_context.text = "常驻券 %d　｜　%s" % [int(app.economy.state.wallet.get("tickets",0)), voucher_text]
	elif current_group == "research":
		var stock: Dictionary = result.get("research_stock", {})
		group_context.text = "校准成果 %d/120　｜　研修资料 %d/112" % [int(stock.get("ur",0)), int(stock.get("sr",0))]

func _character_portrait(action_id: String) -> Texture2D:
	var unit_id := action_id.get_slice("/", action_id.get_slice_count("/") - 1)
	var card: Dictionary = app.home.unit(unit_id) if unit_id.begins_with("MCP-") else app.cards.get(unit_id, {})
	var path := str(card.get("portrait",""))
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path) else null

func _render_actions(rows: Array) -> void:
	var selected: Array[Dictionary] = []
	var ids: Array[String] = []
	for row: Dictionary in rows:
		var id := str(row.get("id", ""))
		var group := "harbor"
		if id.begins_with("draw/") or id.begins_with("select/"):
			group = "recruit"
		elif id.begins_with("research/") or id.begins_with("module/") or id.begins_with("train/"):
			group = "research"
		if current_group != group:
			continue
		selected.append(row)
		ids.append(id)
	if ids == action_views.keys():
		for row in selected:
			_update_action(row, action_views[str(row.id)])
		return
	_clear(actions)
	action_views.clear()
	if selected.is_empty():
		actions.add_child(_label("当前没有可办理的项目。", 20, SUBTLE))
	for row in selected:
		var card := _surface(Color("173846"))
		actions.add_child(card)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 18)
		card.add_child(line)
		var id := str(row.get("id", ""))
		var portrait := _character_portrait(id)
		if portrait != null:
			var icon := TextureRect.new()
			icon.texture = portrait
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = Vector2(78, 86)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(icon)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(details)
		var title := _label("", 21, PAPER, 600)
		var detail := _label("", 17, SUBTLE)
		var reason := _label("", 16, Color("e3bf88"))
		details.add_child(title)
		details.add_child(detail)
		details.add_child(reason)
		var action_button := _button("办理", _execute.bind(id), true)
		action_button.name = "PortAction_" + id
		line.add_child(action_button)
		var view := {"title":title, "detail":detail, "reason":reason, "button":action_button}
		action_views[id] = view
		_update_action(row, view)

func _update_action(row: Dictionary, view: Dictionary) -> void:
	view.title.text = str(row.get("title", ""))
	view.detail.text = str(row.get("detail", ""))
	var enabled := bool(row.get("enabled", false))
	view.reason.text = str(row.get("reason", "暂不可用")) if not enabled else ""
	view.reason.visible = not enabled
	view.button.disabled = not enabled

func _render_orders(rows: Array) -> void:
	_clear(orders)
	if rows.is_empty():
		orders.add_child(_label("暂无工单。可在右侧安排生产、维修或运输。", 18, SUBTLE))
		return
	for row: Dictionary in rows:
		var seconds := maxi(0, int(row.get("remaining_seconds", 0)))
		var arrival := "%02d:%02d" % [seconds / 60, seconds % 60]
		if seconds >= 86400:
			arrival = "%d天 %d小时" % [seconds / 86400, (seconds % 86400) / 3600]
		elif seconds >= 3600:
			arrival = "%d小时 %02d分" % [seconds / 3600, (seconds % 3600) / 60]
		orders.add_child(_label("%s　%s" % [str(row.get("title", "工单")), arrival], 18))

func _refresh_orders() -> void:
	if service == null:
		return
	var result: Dictionary = service.overview()
	if not result.get("ok", false):
		return
	var rows: Array = result.get("orders", [])
	var balances: Dictionary = result.get("balances", {})
	var changed := false
	var capacities: Dictionary = result.get("capacities", {})
	for id: String in RESOURCES:
		var cap := int(capacities.get(id, 0))
		var value := int(balances.get(id, 0))
		var new_text := "%d / %d" % [value, cap] if cap > 0 else str(value)
		if balance_labels[id].text != new_text:
			changed = true
			break
	if changed:
		_refresh()
	else:
		current_rows = result.get("actions", [])
		_render_actions(current_rows)
		_render_orders(rows)
		_update_group_context(result)
		_update_harbor_state(result)

func _execute(id: String) -> void:
	request_sequence += 1
	var request_id := "first-five-port-%d-%d-%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec(), request_sequence]
	var result: Dictionary = service.execute(id, request_id)
	status.text = str(result.get("message", "已更新港务账"))
	status.add_theme_color_override("font_color", PAPER if bool(result.get("ok", false)) else Color("f4b7a1"))
	if app.audio != null:
		app.audio.ui("port_receipt" if bool(result.get("ok", false)) else "error")
	_refresh()
