extends Control
## The playable port administration desk. It displays the account service's
## receipts and runs the same actions when revisiting any chapter.
const Design = preload("res://scripts/ui_design.gd")
const Story = preload("res://scripts/canon_story_service.gd")
const VisualProfile = preload("res://scripts/world3d/scene_visual_profile.gd")
const MODEL_SCENE := "res://scenes/first_five/harbor_landmarks.tscn"
const PORT_SERVICE := "res://scripts/first_five_port_economy.gd"
const Kit = preload("res://scripts/harbor/harbor_kit.gd")
const Dispatch = preload("res://scripts/harbor/port_dispatch.gd")
const PAPER := Kit.MILK
const SUBTLE := Kit.QUIET
const RESOURCE_ICONS := ["cargo", "supply", "fleet", "ammo", "coin"]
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
var action_scroll: ScrollContainer
var tutorial := preload("res://scripts/harbor/port_tutorial.gd").new()
var dispatch_title: Label
var dispatch_copy: Label
var locate: Button
var target_id := ""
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
	var item := Kit.label(value, font_size, color, weight)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return item

func _stack(parent: Control, separation: int) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", separation)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(stack)
	return stack

func _strip(parent: Control, separation: int) -> HBoxContainer:
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", separation)
	parent.add_child(strip)
	return strip

func _build() -> void:
	var base := Kit.surface(Kit.DEPTH, 32, 19)
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := _stack(base, 13)
	var header := _strip(root, 18)
	var back := Kit.button("‹  母港", app.go_home, "sea")
	back.name = "BackToHarbor"
	header.add_child(back)
	var heading := Kit.label("返航灯岛  /  港务中心", 30, Kit.FOAM, 600, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var help := Kit.button("首趟手册", _toggle_guide, "sea")
	help.name = "PortGuide"
	header.add_child(help)
	header.add_child(Kit.button("海岛家园", func(): app.show_page("home"), "quiet"))
	header.add_child(Kit.button("继续剧情", func(): app.show_page("canon_catalog"), "primary", 154))
	back.grab_focus()

	var stock := Kit.surface(Kit.INK, 18, 11)
	root.add_child(stock)
	var balances := _strip(stock, 20)
	for id: String in RESOURCES:
		var line := _strip(balances, 10)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(Kit.mark(RESOURCE_ICONS[balance_labels.size()], Kit.BRASS, 27))
		line.add_child(Kit.label(RESOURCES[id], 19, Kit.QUIET))
		var amount := Kit.label("—", 22, Kit.FOAM, 500)
		amount.name = "Balance_" + id
		line.add_child(amount)
		balance_labels[id] = amount

	var body := _strip(root, 20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _stack(body, 0)
	left.size_flags_stretch_ratio = 1.06
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(320, 280)
	left.add_child(stage)
	_build_viewport(stage)
	stage.add_child(tutorial)
	tutorial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tutorial.build(help)
	var dock := Kit.surface(Kit.INK, 24, 16)
	left.add_child(dock)
	var memo := _stack(dock, 8)
	var caption := _strip(memo, 12)
	caption.add_child(Kit.mark("compass", Kit.BRASS, 25))
	chapter_label = Kit.label("", 19, Kit.BRASS, 500)
	caption.add_child(chapter_label)
	var note := _strip(memo, 16)
	var info := _stack(note, 3)
	dispatch_title = Kit.label("", 29, Kit.FOAM, 600, true)
	dispatch_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(dispatch_title)
	dispatch_copy = _label("", 19, SUBTLE)
	info.add_child(dispatch_copy)
	locate = Kit.button("查看工单", _locate, "sea", 132)
	locate.name = "LocateDispatch"
	note.add_child(locate)
	order_scroll = ScrollContainer.new()
	order_scroll.custom_minimum_size.y = 58
	order_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	memo.add_child(order_scroll)
	orders = _stack(order_scroll, 2)
	harbor_status = _label("", 18, SUBTLE)
	last_receipt = _label("", 18, PAPER)
	memo.add_child(harbor_status)
	memo.add_child(last_receipt)

	var ledger := Kit.surface(Kit.MILK, 24, 15)
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(ledger)
	var right := _stack(ledger, 8)
	tabs = _strip(right, 0)
	var titles := {"harbor":"港务工单", "recruit":"招募自选", "research":"培养研究"}
	for key: String in titles:
		var tab := Kit.button(titles[key], _switch_group.bind(key), "current" if key == current_group else "tab")
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_pressed = key == current_group
		tab.name = "Tab_" + key
		tabs.add_child(tab)
	group_context = _label("", 18, Kit.PENCIL, 500)
	right.add_child(group_context)
	fellow_card = Kit.surface(Kit.INK, 14, 9)
	right.add_child(fellow_card)
	var fellow_row := _strip(fellow_card, 12)
	fellow_portrait = TextureRect.new()
	fellow_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fellow_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fellow_portrait.custom_minimum_size = Vector2(68, 68)
	fellow_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fellow_row.add_child(fellow_portrait)
	fellow_label = _label("", 18, PAPER, 500)
	fellow_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fellow_row.add_child(fellow_label)
	fellow_card.hide()
	action_scroll = ScrollContainer.new()
	action_scroll.name = "PortActionsScroll"
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	action_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	action_scroll.follow_focus = true
	right.add_child(action_scroll)
	actions = _stack(action_scroll, 0)
	var footer := _strip(root, 14)
	footer.add_child(Kit.mark("archive", Kit.BRASS, 27))
	footer.add_child(Kit.label("航海账", 20, Kit.BRASS, 500))
	status = _label("离港时扣除补给，船靠岸后请在工单上签收。", 19)
	status.name = "PortReceipt"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(status)

func _locate() -> void:
	# Navigation only. A separate, explicit command is needed to change the ledger.
	if current_group != "harbor":
		_switch_group("harbor")
	var button: Button = action_views.get(target_id, {}).get("button")
	if is_instance_valid(button):
		if not button.disabled:
			button.grab_focus()
		else:
			tabs.get_node("Tab_harbor").grab_focus()
		action_scroll.ensure_control_visible.call_deferred(button.get_parent().get_parent())

func _toggle_guide() -> void:
	if tutorial.visible:
		tutorial.dismiss()
	else:
		tutorial.open_for(target_id)

func _build_viewport(parent: Control) -> void:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.custom_minimum_size = Vector2(320, 220)
	parent.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tutorial.visibility_changed.connect(func(): container.visible = not tutorial.visible)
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
	var chapter := _chapter()
	chapter_label.text = ["返航灯岛 · 初次归航", "最后一船淡水 · 修复泵房", "沉船与归航者 · 港口运输", "三港护航协定 · 港间往来", "被调走的守军 · 风暴季"][chapter - 1]
	if chapter != current_chapter:
		current_chapter = chapter
		if is_instance_valid(model):
			model.configure(chapter)
	if app.audio != null:
		app.audio.set_port_ambience("storm" if chapter==5 else "pump" if chapter==2 else "calm")
	_apply_overview(service.overview())
	Story.new(app.economy).visit_port_tab(current_group)

func _apply_overview(result: Dictionary) -> void:
	if not result.get("ok", false):
		status.text = str(result.get("message", "港务账本未就绪"))
		return
	var dispatch := Dispatch.dispatch(result)
	dispatch_title.text = dispatch.title
	dispatch_copy.text = dispatch.copy
	target_id = dispatch.target
	locate.disabled = target_id.is_empty()
	var balances: Dictionary = result.get("balances", {})
	var capacities: Dictionary = result.get("capacities", {})
	for id: String in RESOURCES:
		var value := int(balances.get(id, 0))
		var cap := int(capacities.get(id, 0))
		balance_labels[id].text = "%d / %d" % [value, cap] if cap > 0 else str(value)
	current_rows = result.get("actions", [])
	_render_actions(current_rows)
	_render_orders(result.get("orders", []))
	_update_group_context(result)
	_update_harbor_state(result)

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
		Kit.style(tab, "current" if selected else "tab")
	action_scroll.scroll_vertical = 0
	_apply_overview(service.overview())

func _update_group_context(result: Dictionary) -> void:
	group_context.visible = true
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
	if current_group == "harbor":
		group_context.text = "运输与生产　/　" + ("有运单待签收" if target_id == "deliver" and not action_views["deliver"].button.disabled else "委托每日 05:00 更新")
	elif current_group == "recruit":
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
	var selected := Dispatch.section(rows, current_group)
	var ids: Array[String] = []
	for row: Dictionary in selected:
		ids.append(str(row.id))
	if ids == action_views.keys():
		for row in selected:
			_update_action(row, action_views[str(row.id)])
		return
	var previous := get_viewport().gui_get_focus_owner()
	var restore := is_instance_valid(previous) and actions.is_ancestor_of(previous)
	var old_id := str(previous.get_meta("port_id", "")) if restore else ""
	_clear(actions)
	action_views.clear()
	if selected.is_empty():
		actions.add_child(_label("当前没有可办理的项目。", 20, Kit.PENCIL))
	for row in selected:
		var card := Kit.surface(Color.TRANSPARENT, 6, 14, Kit.RULE)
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
		var title := _label("", 22, Kit.INK, 600)
		var detail := _label("", 18, Kit.PENCIL)
		var reason := _label("", 18, Kit.VERMILION)
		details.add_child(title)
		details.add_child(detail)
		details.add_child(reason)
		var action_button := Kit.button(Dispatch.verb(id), _execute.bind(id), "stamp", 120)
		action_button.set_meta("port_id", id)
		action_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		action_button.name = "PortAction_" + id
		line.add_child(action_button)
		var view := {"title":title, "detail":detail, "reason":reason, "button":action_button}
		action_views[id] = view
		_update_action(row, view)
	if restore:
		var next: Button = action_views.get(old_id, {}).get("button")
		if is_instance_valid(next) and not next.disabled:
			next.grab_focus()
		else:
			tabs.get_node("Tab_" + current_group).grab_focus()

func _update_action(row: Dictionary, view: Dictionary) -> void:
	view.title.text = str(row.get("title", ""))
	view.detail.text = str(row.get("detail", ""))
	var enabled := bool(row.get("enabled", false))
	view.reason.text = str(row.get("reason", "暂不可用")) if not enabled else ""
	view.reason.visible = not enabled
	view.button.tooltip_text = view.title.text + "　" + (view.detail.text if enabled else view.reason.text)
	view.button.disabled = not enabled

func _render_orders(rows: Array) -> void:
	# Reuse the visible labels. An ETA tick should not rebuild or move the list.
	var count := maxi(1, rows.size())
	while orders.get_child_count() > count:
		var extra := orders.get_child(-1)
		orders.remove_child(extra)
		extra.queue_free()
	while orders.get_child_count() < count:
		orders.add_child(_label("", 18, PAPER))
	if rows.is_empty():
		orders.get_child(0).text = "港内暂无工单"
		return
	for index in rows.size():
		var row: Dictionary = rows[index]
		var arrival := Dispatch.eta(int(row.get("remaining_seconds", 0)))
		orders.get_child(index).text = "%s　·　%s" % [str(row.get("title", "工单")), arrival]

func _refresh_orders() -> void:
	if service != null:
		_apply_overview(service.overview())

func _execute(id: String) -> void:
	request_sequence += 1
	var request_id := "first-five-port-%d-%d-%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec(), request_sequence]
	var result: Dictionary = service.execute(id, request_id)
	status.text = str(result.get("message", "已更新港务账"))
	status.add_theme_color_override("font_color", PAPER if bool(result.get("ok", false)) else Color("f4b7a1"))
	if app.audio != null:
		app.audio.ui("port_receipt" if bool(result.get("ok", false)) else "error")
	_refresh()
