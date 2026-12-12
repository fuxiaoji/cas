extends Control
## A self-contained, replayable side story. The port keeps ownership of its
## saved expedition, player inventory, normal combat and navigation history.
const Kit = preload("res://scripts/harbor/harbor_kit.gd")
const Game = preload("res://scripts/forks/simulation.gd")
const World = preload("res://scripts/forks/world.gd")
const Journal = preload("res://scripts/forks/journal.gd")
const Dispatch = preload("res://scripts/forks/dispatch.gd")
const Roster = preload("res://scripts/forks/roster.gd")
const Picker = preload("res://scripts/forks/picker.gd")
const PanelWorks = preload("res://scripts/forks/works_panel.gd")
const Works = preload("res://scripts/forks/works.gd")
const Art = preload("res://scripts/character_art.gd")
var app
var game
var journal := Journal.new()
var world := World.new()
var lookup := {}
var ids := ["MCP-034","MCP-001"]
var layout: Dictionary
var controls := {}
var overlay: Control
var portrait: TextureRect
var markers := {}
var lots := []
var selected := 0
var speed := 1
var paused := false
var accumulator := 0.
var last_save := -1
var story_key := ""
var banner_time := 0.
var failed_save := false
var settling := false
var guide_open := true

static func present(host) -> void:
	host.close_modal()
	var layer := new()
	host.modal = layer
	host.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.open(host)

func open(host) -> void:
	app = host
	name = "ForksChapter"
	mouse_filter = MOUSE_FILTER_STOP
	for row in Roster.rows(): lookup[row.id] = row
	journal.open(app.economy.save_path)
	layout = World.Terrain.layout()
	if layout.is_empty():
		app.notify({"message":"五汊洲地图缺失，请检查章节数据。"})
		app.close_modal()
		return
	_make_hud()
	var saved: Dictionary = journal.data.run
	var choice: Array = saved.get("ids",journal.data.last.get("ids",ids))
	if choice.size()==2 and choice[0] in lookup and choice[1] in lookup and choice[0]!=choice[1]:
		ids = choice.duplicate()
	_new_run()
	if not saved.is_empty() and (saved.get("commands",[]).size() or saved.get("ticks",0)):
		if choice == ids and game.replay(saved) and not game.done():
			paused = game.active()
			_note("上次行动已恢复。按继续接手。" if paused else "已回到上次的记录点。")
		else:
			journal.writable = false
			journal.warning = "旧记录无法重演，已保留原文件。本次仅试玩。"
			_new_run()
		world.mount(game)
	if journal.warning: _note(journal.warning)
	_refresh()
	controls.Primary.grab_focus()

func _new_run() -> void:
	game = Game.new()
	game.setup(layout,[lookup[ids[0]],lookup[ids[1]]])
	speed = 1
	paused = false
	accumulator = 0.
	last_save = -1
	selected = 0
	world.selected = selected
	world.mount(game)
	settling = false
	story_key = ""

func _text(key: String, x: int, y: int, w: int, h: int, px: int, ink: Color, value := "") -> Label:
	var label: Label = app.label(self,value,x,y,w,h,px,ink)
	label.name = key
	controls[key] = label
	return label

func _button(key: String, title: String, x: int, y: int, w: int, h: int, action: Callable, kind := "sea", px := 22) -> Button:
	var b: Button = app.button(self,title,x,y,w,h,action)
	b.name = key
	Kit.style(b,kind,px,6)
	controls[key] = b
	return b

func _make_hud() -> void:
	app.panel(self,0,0,1600,900,Kit.DEPTH)
	app.place(world,self,0,86,1160,666)
	world.open(app)
	world.gui_input.connect(_map_input)
	_button("Leave","‹   返回",21,14,125,57,_leave)
	_text("Name",176,8,369,68,32,Kit.FOAM,"五汊洲  ·  第五盏灯").add_theme_font_override("font",Kit.face())
	_text("Clock",550,13,220,57,22,Kit.QUIET)
	_text("Light",748,13,163,57,23,Kit.BRASS)
	_text("Saved",907,13,151,57,22,Kit.FOAM)
	_text("Stock",1060,13,143,57,22,Kit.QUIET)
	_button("Pause","暂停",1226,14,113,57,_pause)
	_button("Rate","1 ×",1351,14,92,57,_rate)
	_button("Log","回顾",1455,14,123,57,_logbook)
	for key in ["village","farm","port"]:
		var marker := _button("Pin_"+key,"",0,0,142,49,_move.bind(key),"primary",20)
		markers[key] = marker
	for i in layout.plots.size():
		var b := _button("Plot_%02d"%(i+1),"%02d"%(i+1),0,0,59,47,_construct.bind(i),"sea",21)
		lots.append(b)
	_button("Track","跟随视角",22,108,143,56,_track)
	_text("Toast",190,104,790,59,22,Kit.FOAM).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.Toast.add_theme_stylebox_override("normal",Kit.frame(Color("0a2933ec"),10))
	controls.Toast.visible = false
	app.panel(self,1160,86,440,814,Kit.MILK)
	app.panel(self,1160,86,440,186,Color("1a5358"))
	app.panel(self,1160,267,440,5,Kit.BRASS)
	portrait = app.picture(self,"",1395,86,205,181,true)
	_text("Scene",1187,106,229,58,20,Kit.BRASS)
	_text("Speaker",1186,167,210,73,31,Kit.FOAM).add_theme_font_override("font",Kit.face())
	_text("Radio",1191,294,378,147,23,Kit.INK)
	app.panel(self,1190,437,379,1,Kit.RULE)
	_text("Goal",1191,450,296,56,24,Kit.SEA)
	_button("Guide","收起",1490,452,79,51,_guide,"stamp",19)
	_text("Hint",1191,513,380,193,21,Kit.PENCIL)
	_button("Primary","",1189,709,381,75,_primary,"primary",27)
	_button("Delegate","",1189,798,381,72,_secondary,"sea",23)
	for i in 2:
		_button("Team%d"%i,"",18+i*277,772,264,108,_select.bind(i),"sea",20)
	_button("Build","建设",576,772,172,108,_plots)
	_button("Fleet","舰队",760,772,175,108,_fleet,"sea",20)
	_button("Flare","引航光",947,772,192,108,_flare,"sea",22)

func _refresh() -> void:
	if paused:
		world.refresh(0.,1.,true)
		world.view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var on_land: bool = game.phase in ["landing","rescue"]
	var intro: bool = game.phase=="intro"
	var over: bool = game.done()
	var key := str([game.phase,selected,game.rescued,game.pending,world.plots,ids])
	if key != story_key:
		story_key = key
		var radio := Dispatch.readout(game,selected,world.plots)
		var person: Dictionary = lookup.get(radio[0],app.cards.get(radio[0],{}))
		controls.Scene.text = radio[1]
		controls.Radio.text = radio[2]
		controls.Goal.text = radio[3]
		controls.Hint.text = radio[4]
		controls.Speaker.text = person.name
		portrait.texture = Art.texture(person.get("portrait",""))
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		for i in 2: Kit.style(controls["Team%d"%i],"primary" if i==selected else "sea",20,6)
	controls.Clock.text = "涨潮  %02d:%02d"%[floori((1800-game.ticks+9)/600.),floori((1800-game.ticks+9)/10.)%60]
	controls.Light.text = "灯火  %d"%game.light
	controls.Light.add_theme_color_override("font_color",Color("ff987d") if game.light<=35 else Kit.BRASS)
	controls.Saved.text = "接回  %d / 7"%game.rescued
	controls.Stock.text = "物资  %d"%game.builds.stock
	controls.Pause.disabled = not game.active()
	controls.Pause.text = "继续" if paused else "暂停"
	controls.Rate.text = "%d ×"%speed
	controls.Rate.disabled = over
	controls.Log.disabled = journal.data.last.is_empty() and game.record.is_empty()
	controls.Track.visible = on_land and not world.plots
	controls.Track.text = "全岛视角" if world.tracking else "跟随视角"
	controls.Build.disabled = not on_land
	controls.Build.text = "收起地块" if world.plots else "建设\n科技树"
	controls.Fleet.disabled = not game.active()
	controls.Fleet.text = "舰队 · 巡潮\n切换护灯" if game.escort else "舰队 · 护灯\n切换巡潮"
	controls.Flare.disabled = not game.active() or game.cool>0
	controls.Flare.text = "引航光\n%d 秒"%ceili(game.cool/10.) if game.cool else "引航光\n全域照明"
	for i in 2:
		var unit: Dictionary = game.units[i]
		var row: Dictionary = game.team[i]
		var info: String = "接回 %d 人 · 消弭 %d"%[unit.saved,unit.cleared] if over else row.vehicle
		if game.phase=="rescue":
			info = "待命" if not unit.path.size() else "去"+game.target_name(unit.target)
			if unit.wait: info = "接人中"
			if unit.cargo: info = "带 %d 人返港"%unit.cargo
			elif unit.saved and not unit.path.size(): info = "已接回 %d 人"%unit.saved
		controls["Team%d"%i].tooltip_text = row.vehicle+" · "+row.trait+"\n"+row.status
		controls["Team%d"%i].text = "%d   %s · %s\n%s"%[i+1,row.name,Roster.TITLES[row.role],info]
	controls.Primary.text = {"intro":"启航","landing":"小队上岸","sail":"照亮潮灵","home":"照亮潮灵","won":"行动回顾","lost":"行动回顾"}.get(game.phase,"")
	controls.Primary.disabled = false
	if game.phase=="rescue":
		controls.Primary.text = "回到派遣" if world.plots else ("去北桥村" if selected==0 else "去南圩田")
		if not world.plots:
			var dest := _suggest()
			controls.Primary.text = "前往"+Game.TITLES[dest] if dest else ("全岛视角" if world.tracking else "跟随小队")
	elif game.phase in ["sail","home"] and game.cool:
		controls.Primary.text = "引航光   ·   %d 秒"%ceili(game.cool/10.)
		controls.Primary.disabled = true
	controls.Delegate.text = "再来一次" if over else ("收回指挥" if game.auto else "委托全队")
	if intro:
		controls.Build.disabled = false
		controls.Build.text = "更换队员\n全图鉴"
	if over:
		controls.Fleet.text = "舰队消弭\n%d 只"%game.fleet_cleared
		controls.Flare.text = "引航光\n%d 次"%game.flashes
		controls.Build.text = "岛上建筑\n%d 座"%game.builds.plots.filter(func(plot): return not plot.is_empty()).size()
	_place_markers()

func _suggest() -> String:
	if game.units[selected].cargo: return ""
	for target in (["village","farm"] if selected==0 else ["farm","village"]):
		if game.pending[target] and game.units[1-selected].target != target and game.units[selected].target != target: return target
	return ""

func _place_markers() -> void:
	var visible_tags: bool = game.phase=="rescue" and not world.plots and not world.tracking
	for key in markers:
		var b: Button = markers[key]
		b.visible = visible_tags
		if not b.visible: continue
		var p := world.point(layout[key])+world.position
		b.position = p-Vector2(71,77 if key!="port" else -21)
		b.disabled = key!="port" and not game.pending[key]
		b.text = Game.TITLES[key]+(" 已接" if b.disabled else ("  %d"%game.pending[key] if key!="port" else "  ·  集合"))
	for i in lots.size():
		var b: Button = lots[i]
		b.visible = world.plots
		if not b.visible: continue
		var plot: Dictionary = game.builds.plots[i]
		var p := world.point(layout.plots[i])+world.position
		b.position = p-Vector2(29,20 if plot.is_empty() else -7)
		b.tooltip_text = Works.title(plot)

func _select(i: int) -> void:
	selected = i
	world.selected = i
	if game.phase=="intro":
		_picker()
	elif game.phase=="rescue":
		world.plots = false
		_note("%s   ·   %s   ·   %s"%[game.team[i].name,game.team[i].vehicle,game.team[i].trait])
	_refresh()

func _map_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or game.phase!="rescue" or world.plots: return
	if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]: return
	for i in 2:
		if event.position.distance_to(world.point(world.crew[i].position)) < 24:
			_select(i)
			return
	for key in Game.TITLES:
		if event.position.distance_to(world.point(layout[key]))<40:
			_move(key)
			return
	for i in layout.plots.size():
		if event.position.distance_to(world.point(layout.plots[i]))<29:
			_move(str(i))
			return
	_note("点村庄或农田接人，点空地驻守。")

func _move(target: String) -> void:
	if _act("move",selected,target):
		if game.units[1-selected].target=="port" and not game.units[1-selected].cargo:
			selected = 1-selected
			world.selected = selected
		_refresh()

func _plots() -> void:
	if game.phase=="intro":
		_picker()
		return
	if game.phase not in ["rescue","landing"]: return
	world.plots = not world.plots
	world.tracking = false
	world.refresh(0.,1.,true)
	_refresh()

func _track() -> void:
	world.tracking = not world.tracking
	_refresh()

func _guide() -> void:
	guide_open = not guide_open
	controls.Guide.text = "收起" if guide_open else "提示"
	controls.Hint.visible = guide_open

func _pause() -> void:
	if not game.active(): return
	paused = not paused
	world.view.render_target_update_mode = SubViewport.UPDATE_ONCE if paused else SubViewport.UPDATE_ALWAYS
	_refresh()

func _rate() -> void:
	speed = 1 if speed==4 else speed*2
	_refresh()

func _primary() -> void:
	match game.phase:
		"intro": _act("start")
		"landing":
			world.plots = false
			_act("land")
		"rescue":
			if world.plots: _plots()
			elif _suggest(): _move(_suggest())
			else: _track()
		"sail","home": _flare()
		_: _logbook()

func _secondary() -> void:
	if game.done():
		_new_run()
		_refresh()
		return
	world.plots = false
	_act("auto")
	if paused and game.auto: _pause()

func _fleet() -> void:
	if _act("escort"): _note("巡潮 · 舰队加快消弭潮灵" if game.escort else "护灯 · 每 4 秒恢复 4 点灯火")

func _flare() -> void:
	if _act("flare"): _note("引航光亮起   ·   驱散潮灵，补充灯火")

func _act(key: String, i := 0, arg := "") -> bool:
	var reply: Dictionary = game.action(key,i,arg)
	if reply.message: _note(reply.message)
	if reply.ok:
		world.refresh(0.,clampf(accumulator*Game.HZ,0.,1.))
		_save()
		_refresh()
	return reply.ok

func _open(layer: Control) -> void:
	overlay = layer
	add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _dismiss() -> void:
	if is_instance_valid(overlay):
		remove_child(overlay)
		overlay.queue_free()
		overlay = null
	world.view.render_target_update_mode = SubViewport.UPDATE_ONCE if paused else SubViewport.UPDATE_ALWAYS
	controls.Primary.grab_focus()

func _picker() -> void:
	var picker := Picker.new()
	_open(picker)
	picker.open(app,ids,_recruit,_dismiss)

func _recruit(pair: Array) -> void:
	_dismiss()
	ids = pair.duplicate()
	_new_run()
	_save()
	_refresh()

func _construct(i: int) -> void:
	var panel := PanelWorks.new()
	_open(panel)
	panel.open(app,game.builds,i,game.discount,_chosen.bind(i),_dismiss)

func _chosen(choice: String, i: int) -> void:
	_dismiss()
	_act("build",i,choice)

func _logbook() -> void:
	_open(Control.new())
	if game.done() or game.phase=="intro":
		Dispatch.recap(app,overlay,journal.data,lookup,_dismiss)
		return
	var log_text := ""
	for line in game.record.slice(maxi(0,game.record.size()-9)): log_text += line+"\n"
	app.panel(overlay,0,0,1600,900,Color("071f29de"))
	app.panel(overlay,376,106,848,681,Kit.MILK)
	app.label(overlay,"本次行动    /    最近九条",424,136,720,64,32,Kit.INK)
	app.label(overlay,log_text,424,219,767,448,23,Kit.SEA)
	Kit.style(app.button(overlay,"返回战场",424,687,750,64,_dismiss),"sea",23)

func _note(value: String) -> void:
	controls.Toast.text = value
	controls.Toast.visible = true
	banner_time = 3.

func _save() -> void:
	if not game or game.done(): return
	last_save = game.ticks
	failed_save = not journal.save_run(game,ids)
	if failed_save: _note("记录未写入。请检查存储空间，原记录保留。")

func _leave() -> void:
	if not game.done(): _save()
	elif failed_save: failed_save = not journal.retry()
	if failed_save and journal.writable:
		if not settling:
			settling = true
			paused = game.active()
			_note("未能保存。再点返回将放弃尚未保存的进度。")
			return
	app.close_modal()

func _exit_tree() -> void:
	if game and not game.done() and game.ticks != last_save: _save()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if is_instance_valid(overlay):
		if event.is_action_pressed("ui_cancel"):
			_dismiss()
			get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_leave()
			return
		KEY_SPACE: _pause()
		KEY_1, KEY_2: _select(event.keycode-KEY_1)
		KEY_B: _plots()
		KEY_F:
			if controls.Track.visible: _track()
		_: return
	if is_inside_tree(): get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not game or is_instance_valid(overlay): return
	if banner_time>0:
		banner_time -= delta
		if banner_time<=0: controls.Toast.visible = false
	if paused: return
	var dt := minf(delta,.25)*(speed if game.active() else 1)
	if game.active():
		accumulator += dt
		var before: String = game.phase
		var count := 0
		while accumulator >= .1 and game.active():
			accumulator -= .1
			game.step()
			count += 1
		if before != game.phase:
			if not game.active(): accumulator = 0.
			world.tracking = false
			world.plots = false
			if game.done():
				failed_save = not journal.finish(game,ids)
				if failed_save: _note("本次成绩没有写入，请检查存储空间。")
			else: _save()
		elif game.ticks-last_save>=50: _save()
		if count: _refresh()
	world.refresh(dt,clampf(accumulator*Game.HZ,0.,1.) if game.active() else 1.)
	_place_markers()
