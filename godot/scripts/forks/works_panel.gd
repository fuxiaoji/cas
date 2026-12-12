extends Control
## A chapter-local picker. Only the owner applies changes and removes this modal.
const Works = preload("res://scripts/forks/works.gd")
const Design = preload("res://scripts/ui_design.gd")
const INK := Color("173e47")
const SEA := Color("105663")
const MUTE := Color("435f62")
const PAPER := Color("f5efdb")
const MILK := Color("fffdf4")
const GOLD := Color("f6cc77")
const ACCENTS := [Color("a64031"), Color("10786e"), Color("93551c")]
const HINTS := ["每 1.5 秒平息潮灵，升级扩大范围", "每级每 4 秒恢复 1 点灯火", "登岛后，每级每 10 秒补给 1 份"]
const CANVAS := Vector2(1600,900)
var _sheet: Control
var _page: Control
var _construction: Control
var _research: Control
var _tabs := {}
var _choose: Callable
var _cancel: Callable
var _choices: Array[Button] = []
var _finished := false

func open(_app, state: Dictionary, slot: int, discount: int, choose: Callable, close: Callable) -> void:
	_choose = choose
	_cancel = close
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("071d28cc")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_sheet = Control.new()
	add_child(_sheet)
	_sheet.size = CANVAS
	_page = _sheet
	resized.connect(_fit)
	_fit()
	_rect(109,64,1382,784,Color("061f2755"))
	_rect(109,53,1382,784,PAPER)
	_rect(109,53,1382,116,INK)
	_rect(109,53,8,116,GOLD)
	_text("五汊洲建设簿",150,72,356,72,42,MILK,750)
	_text("第 %02d 号地块"%(slot+1),464,85,176,55,25,GOLD,600)
	var back := _button("close","返回",1304,78,144,64,true,Color("295962"))
	if not state.get("plots") is Array or not Works.valid(state,state.plots.size()) or slot < 0 or slot >= state.plots.size():
		_text("找不到这块地，请返回重选。",158,241,1180,60,29,INK)
		_focus(back)
		return
	var stock := int(state.stock)
	var totals := Works.bonuses(state)
	var tech := Works.tech(state)
	var plot: Dictionary = state.plots[slot]
	var kind := str(plot.get("kind",""))
	var level := int(plot.get("level",0))
	var ready := tech.values().count(true)
	_tabs.build = _button("build","地块建设",648,78,170,64,true,Color("295962"))
	_tabs.tech = _button("tech","联动科技  %d/3"%ready,828,78,202,64,true,Color("295962"))
	_text("物资   %d 份"%stock,1039,60 if discount > 0 else 76,226,67,30,MILK,650,HORIZONTAL_ALIGNMENT_RIGHT)
	if discount > 0:
		_text("每次节省 %d 份"%mini(Works.MAX_DISCOUNT,discount),1039,111,226,44,21,GOLD,500,HORIZONTAL_ALIGNMENT_RIGHT)
	_construction = _new_page()
	_page = _construction
	var summary := "选一座建筑" if kind.is_empty() else "已建  "+Works.title(plot)
	_text(summary,151,185,465,61,30,INK,700)
	_text("全岛守护 %d     治愈 %d     补给 %d     /     每项最多 %d"%[
		totals.ward, totals.heal, totals.supply, Works.LIMIT],578,187,866,57,23,MUTE,500,HORIZONTAL_ALIGNMENT_RIGHT)
	var previews: Array[int] = []
	for i in Works.BRANCHES.size():
		var branch: String = Works.BRANCHES[i]
		var own := branch == kind
		var built := level if own else 0
		var next := mini(built+1, Works.COSTS.size())
		previews.append(next)
		var x := 149 + i*442
		_rect(x,256,419,458,MILK)
		_rect(x,256,419,169,[Color("bdd6d3"),Color("badfce"),Color("ecd8af")][i])
		_rect(x,256,419,5,ACCENTS[i])
		_text("第%d级"%next,x+16,271,116,40,21,INK,600)
		_text(Works.NAMES[branch],x+22,431,190,52,32,INK,700)
		var after := mini(Works.LIMIT, int(totals[branch])+1)
		var effect := "%s   %d → %d"%[Works.EFFECTS[branch], totals[branch], after]
		if own and built == Works.COSTS.size(): effect = "%s   %d"%[Works.EFFECTS[branch],totals[branch]]
		_text(effect,x+181,435,217,48,23,ACCENTS[i],700,HORIZONTAL_ALIGNMENT_RIGHT)
		var hint: String = "每秒平息潮灵，升级扩大范围" if i==0 and tech.fast else HINTS[i]
		_text(hint,x+22,485,390,45,23,MUTE)
		for j in Works.COSTS.size():
			var bx := x+20+j*130
			var owned := j < built
			var active := j == built and (own or kind.is_empty())
			var fill: Color = SEA if owned else (GOLD if active else Color("f0eddf"))
			_rect(bx,541,118,49,fill)
			var stage_text := "%d级 已建"%(j+1) if owned else "%d级 %d份"%[j+1,Works.price(j+1,discount)]
			_text(stage_text,bx,541,118,49,20,MILK if owned else INK,550,HORIZONTAL_ALIGNMENT_CENTER)
		var key := "upgrade" if own else branch
		var enabled := true
		var price := Works.price(next,discount)
		var action := ("升至%d级"%next if own else "建造") + "    ·    %d 份"%price
		if not own and not kind.is_empty():
			action = "撤回原建筑后可改建"
			enabled = false
		elif built == Works.COSTS.size():
			action = "已达最高等级"
			enabled = false
		elif totals[branch] == Works.LIMIT:
			action = "已达全岛上限"
			enabled = false
		elif stock < price:
			action = "还差 %d 份物资"%(price-stock)
			enabled = false
		var b := _button(key,action,x+20,613,378,76,enabled,SEA)
		b.accessibility_name = Works.NAMES[branch]+"，"+effect+"，"+hint+"，"+action
		# The inactive comparisons are read-only once the plot has a building.
		if not own and not kind.is_empty(): b.name = "Comparison_"+branch
	_preview(previews)
	_rect(149,737,1302,1,Color("bac6b8"))
	var help := "建错了也能重选。撤回一级，退还这一级实付的全部物资。"
	if level > 0:
		help = "想改建其他建筑？逐级撤回后就能重选。"
		var preview := state.duplicate(true)
		var refund := Works.apply(preview,slot,"undo",discount)
		var lost := PackedStringArray()
		var after := Works.tech(preview)
		var names := {"ever":"长明","fast":"快转","relay":"接力"}
		for k: String in names:
			if tech[k] and not after[k]: lost.append(names[k])
		if not lost.is_empty(): help = "撤回这一级将停用%s。补齐条件即可恢复。"%("、".join(lost))
		var refund_label := "撤回一级    ·    退 %d 份"%int(plot.paid.back()) if refund.ok else "库房已满"
		_button("undo",refund_label,1069,754,381,64,refund.ok,Color("76543b"))
	_text(help,151,754,910,63,23,MUTE)
	_research = _new_page()
	_page = _research
	_research_tree(Works.highest(state),tech)
	_switch("build")

func _new_page() -> Control:
	var page := Control.new()
	page.size = CANVAS
	page.mouse_filter = MOUSE_FILTER_IGNORE
	_sheet.add_child(page)
	return page

func _switch(key: String) -> void:
	if _finished: return
	_research.visible = key == "tech"
	_construction.visible = key == "build"
	for k: String in _tabs:
		var b: Button = _tabs[k]
		var selected := k == key
		b.add_theme_stylebox_override("normal",Design.box(GOLD if selected else Color("295962"),3))
		b.add_theme_stylebox_override("hover",Design.box(Color("ffda96") if selected else Color("416d75"),3))
		b.add_theme_stylebox_override("pressed",Design.box(Color("d7ac59") if selected else Color("193d46"),3))
		b.add_theme_color_override("font_color",INK if selected else MILK)
		b.add_theme_color_override("font_hover_color",INK if selected else MILK)
		b.add_theme_color_override("font_pressed_color",INK if selected else MILK)
		b.add_theme_color_override("font_focus_color",INK if selected else MILK)
	var first: Button = _tabs[key]
	if key == "build":
		for option in _choices:
			if option.get_parent() == _construction and option.name != &"Works_undo":
				first = option
				break
	_focus(first)

func _research_tree(levels: Dictionary, tech: Dictionary) -> void:
	_text("联动科技",151,183,210,61,30,INK,700)
	_text("按各类建筑的单座最高等级计算，达到条件自动解锁。",376,187,1069,57,23,MUTE)
	var joint := Color("839b94")
	for index in 2:
		var key := "ever" if index == 0 else "fast"
		var title := "长明" if index == 0 else "快转"
		var effect := "每 4 秒额外恢复 2 点灯火，巡潮时同样有效。" if index == 0 else "潮灯塔平息潮灵的间隔从 1.5 秒缩短到 1 秒。"
		var y := 256 + index * 238
		var tint := SEA if tech[key] else joint
		_rect(880,y+103,68,6,tint)
		_rect(942,mini(y+103,478),6,abs(478-y-103)+6,tint)
		_rect(150,y,730,212,MILK)
		_rect(150,y,8,212,tint)
		_text(title,184,y+8,158,62,32,INK,700)
		var missing := 0
		var x := 184
		for kind: String in Works.REQUIRES[key]:
			var target: int = Works.REQUIRES[key][kind]
			var gap := maxi(0,target-int(levels[kind]))
			if gap > 0: missing += 1
			_rect(x,y+76,303,57,Color("f6e4c8") if gap else Color("c9e6db"))
			var status := "差 %d 级"%gap if gap else "已满足"
			_text("%s %d级    %s"%[Works.NAMES[kind],target,status],x,y+76,303,57,22,
				Color("8d481d") if gap else SEA,600,HORIZONTAL_ALIGNMENT_CENTER)
			x += 360
		_text("＋",490,y+76,51,57,28,INK,600,HORIZONTAL_ALIGNMENT_CENTER)
		_text("还差 %d 项"%missing if missing else "已解锁",574,y+13,268,54,24,
			Color("8d481d") if missing else SEA,650,HORIZONTAL_ALIGNMENT_RIGHT)
		_text(effect,184,y+143,673,57,23,MUTE)
	_rect(942,478,68,6,SEA if tech.relay else joint)
	_rect(936,472,18,18,SEA if tech.relay else Color("b46a32"))
	_rect(1009,323,441,311,MILK)
	_rect(1009,323,441,8,SEA if tech.relay else joint)
	_text("接力",1041,345,151,67,35,INK,700)
	var remaining := 2-int(tech.ever)-int(tech.fast)
	_text("还差 %d 项"%remaining if remaining else "已解锁",1201,350,213,56,24,
		Color("8d481d") if remaining else SEA,650,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 2:
		var active: bool = tech.ever if i == 0 else tech.fast
		var label := "长明" if i == 0 else "快转"
		_rect(1042+i*201,427,170,56,Color("c9e6db") if active else Color("f6e4c8"))
		_text(label+(" 已生效" if active else " 未解锁"),1042+i*201,427,170,56,21,
			SEA if active else Color("8d481d"),600,HORIZONTAL_ALIGNMENT_CENTER)
	_text("＋",1212,427,31,56,22,INK,650,HORIZONTAL_ALIGNMENT_CENTER)
	_text("引航光冷却时间",1042,498,376,49,23,MUTE)
	_text("14 秒  →  9 秒",1042,541,376,64,34,SEA,700)
	_rect(149,737,1302,1,Color("bac6b8"))
	_text("撤回建筑后会重新计算。条件不再满足时，对应科技和依赖它的接力会一起失效。",
		151,754,1291,63,23,Color("834326"),550)

func _fit() -> void:
	var factor := minf(size.x/CANVAS.x, size.y/CANVAS.y)
	_sheet.scale = Vector2.ONE*factor
	_sheet.position = (size-CANVAS*factor)*.5

func _rect(x: int,y: int,w: int,h: int,color: Color) -> void:
	var r := ColorRect.new()
	r.position = Vector2(x,y)
	r.size = Vector2(w,h)
	r.color = color
	r.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(r)

func _text(value: String,x: int,y: int,w: int,h: int,px: int,color: Color,weight := 450,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x,y)
	l.size = Vector2(w,h)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = align
	l.add_theme_font_override("font",Design.font(weight))
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",color)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(l)

func _button(key: String, value: String, x: int,y: int,w: int,h: int,enabled: bool,fill: Color) -> Button:
	var b := Button.new()
	b.name = "Works_"+key
	b.text = value
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	b.disabled = not enabled
	b.focus_mode = FOCUS_ALL if enabled else FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND if enabled else CURSOR_ARROW
	b.add_theme_font_override("font", Design.font(600))
	b.add_theme_font_size_override("font_size",24)
	var colors := {"normal":fill, "hover":fill.lightened(.12), "pressed":fill.darkened(.15),
		"focus":Color.TRANSPARENT,"disabled":Color("e8e6db")}
	for state: String in colors:
		var style := Design.box(colors[state],3)
		if state=="focus":
			style.border_color = GOLD
			style.set_border_width_all(4)
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",
				MUTE if state=="disabled" else MILK)
	if enabled:
		_choices.append(b)
		if key in ["build","tech"]: b.pressed.connect(_switch.bind(key))
		else: b.pressed.connect(_finish.bind(key))
	_page.add_child(b)
	return b

func _focus(first: Button) -> void:
	var active := _choices.filter(func(b: Button):return b.is_visible_in_tree())
	for i in active.size():
		var b: Button = active[i]
		var prev := b.get_path_to(active[(i-1+active.size())%active.size()])
		var next := b.get_path_to(active[(i+1)%active.size()])
		b.focus_previous = prev
		b.focus_neighbor_left = prev
		b.focus_neighbor_top = prev
		b.focus_next = next
		b.focus_neighbor_right = next
		b.focus_neighbor_bottom = next
	first.grab_focus()

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_finish("close")

func _finish(key: String) -> void:
	if _finished: return
	_finished = true
	if key == "close": _cancel.call()
	else: _choose.call(key)

# One orthographic preview strip, independent of the map's lighting, rendered
# once on open. No idle cameras or per-frame animation in a paused picker.
func _preview(levels: Array[int]) -> void:
	if DisplayServer.get_name()=="headless": return
	var viewport := SubViewport.new()
	viewport.name = "WorksPreview"
	viewport.size = Vector2i(1326,192)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.gui_disable_input = true
	_page.add_child(viewport)
	var ambient := Environment.new()
	ambient.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.ambient_light_color = Color("f0fcff")
	ambient.ambient_light_energy = .72
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 54.
	camera.position = Vector3(0,62,116)
	camera.environment = ambient
	viewport.add_child(camera)
	camera.look_at(Vector3(0,17,0),Vector3.UP)
	camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-47,-32,0)
	sun.light_energy = 1.04
	viewport.add_child(sun)
	for i in levels.size():
		var model := Works.model({"kind":Works.BRANCHES[i],"level":levels[i]})
		model.rotation_degrees.y = -25.
		model.position.x = (i-1)*442.*camera.size/viewport.size.y
		viewport.add_child(model)
	var picture := TextureRect.new()
	picture.position = Vector2(137,248)
	picture.size = viewport.size
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.texture = viewport.get_texture()
	_page.add_child(picture)
