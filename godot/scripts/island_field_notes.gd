extends Control
## Read-only relief viewer. There is deliberately no reference to accounts,
## battle state or sortie services here. One world, updated only on input.
const Model := preload("res://scripts/world3d/relief_model.gd")
const Design := preload("res://scripts/ui_design.gd")
const PAGES := [
	["caldera","熔环湾","火山口海湾","海水从缺口涌入旧火山。转到背面，沿着红褐色的山脊找一圈，能望见内湾的一线白沙。"],
	["tidal_forks","五汊洲","潮汐沙洲","潮水将沙洲分成五片。浅绿的湿地间，几条水道时分时合，直到入海才看清彼此的去向。"],
	["blue_fjord","蓝镜峡","冰川峡湾","两道深湾从雪岭之间穿过。山腰上那面更亮的蓝色小镜子，是一座与海隔开的湖。"]
]
var viewport: SubViewport
var camera: Camera3D
var model: Node3D
var heading: Label
var paragraph: Label
var detail: Label
var chapter: Button
var tabs: Array[Button] = []
var page := -1
var bearing := .55
var zoom := 1.
var dragging := false

func open(app,previous: Callable) -> void:
	name = "IslandFieldNotes"
	app.close_modal()
	app.modal = self
	app.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color("081f28f0")
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.panel(self,56,47,1488,806,Color("f4f0df"))
	app.panel(self,56,47,1488,94,Color("103945"))
	app.label(self,"海岛手记",92,58,252,69,36,Color("fff3d5"))
	app.label(self,"地形预览   /   五汊洲已开放海陆联动剧情",331,67,792,54,22,Color("bcdbd8"))
	app.button(self,"‹   返回航区图册",1265,64,250,60,previous).name = "ModalNavigateBack"
	viewport = SubViewport.new()
	viewport.name = "ReliefViewport"
	viewport.size = Vector2i(1152,704)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("e4f0ff")
	environment.ambient_light_energy = .44
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 4800
	camera.environment = environment
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44,-32,0)
	sun.light_color = Color("fff3dd")
	sun.light_energy = .48
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 2660
	viewport.add_child(sun)
	var preview := TextureRect.new()
	preview.name = "Relief"
	preview.texture = viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.mouse_default_cursor_shape = Control.CURSOR_DRAG
	preview.gui_input.connect(_view_input)
	preview.mouse_exited.connect(func(): dragging = false)
	app.place(preview,self,86,169,991,606)
	app.label(self,"拖动旋转     滚轮缩放",86,781,581,63,21,Color("425f67"))
	app.button(self,"左转",609,786,113,53,_turn.bind(-.48)).name = "TurnLeft"
	app.button(self,"右转",731,786,113,53,_turn.bind(.48)).name = "TurnRight"
	app.button(self,"复位",854,786,104,53,_reset).name = "ResetRelief"
	app.button(self,"远近",969,786,108,53,_toggle_zoom).name = "ChangeScale"
	for i in PAGES.size():
		var b: Button = app.button(self,"%02d    %s"%[i+1,PAGES[i][1]],1110,169+i*77,398,65,_select.bind(i))
		b.name = "Note_"+PAGES[i][0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tabs.append(b)
	app.panel(self,1111,424,396,1,Color("b2bfad"))
	heading = app.label(self,"",1110,449,393,70,34)
	paragraph = app.label(self,"",1110,534,389,205,24,Color("304e53"))
	detail = app.label(self,"",1110,722,389,93,19,Color("486065"))
	chapter = app.button(self,"五汊洲  ·  第五盏灯",1110,744,398,74,preload("res://scripts/forks/chapter.gd").present.bind(app),true)
	chapter.name = "ForksFromNotes"
	_select(0)

func _select(index: int) -> void:
	if page == index: return
	var entry: Array = PAGES[index]
	var fresh := Model.new()
	if not fresh.build(entry[0]):
		fresh.free()
		detail.text = "这一页暂时无法打开，请查看其他岛屿。"
		return
	if is_instance_valid(model): model.free()
	model = fresh
	viewport.add_child(model)
	page = index
	chapter.visible = index==1
	detail.visible = index!=1
	for i in tabs.size(): Design.apply_button(tabs[i],i==page)
	heading.text = entry[2]
	paragraph.text = entry[3]
	detail.text = "图幅 900 米见方    最高处约 %d 米\n为方便观察，图中高差已放大。"%roundi(fresh.peak)
	_reset()

func _view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT: dragging=event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(1.11 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.11),.85,1.75)
			_turn(0.)
	elif event is InputEventMouseMotion and dragging:
		_turn(-event.relative.x*.008)

func _toggle_zoom() -> void:
	zoom = 1.48 if zoom<1.25 else 1.
	_turn(0.)

func _reset() -> void:
	zoom=1.
	bearing=.55
	_turn(0.)

func _turn(amount: float) -> void:
	bearing=wrapf(bearing+amount,-PI,PI)
	camera.size=674./zoom
	var center := Vector3(0,22,0)
	camera.position=center + Vector3(sin(bearing),.84,cos(bearing)).normalized()*1850.
	camera.look_at(center,Vector3.UP)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	if not RenderingServer.frame_post_draw.is_connected(_rest):
		RenderingServer.frame_post_draw.connect(_rest,CONNECT_ONE_SHOT)

func _rest() -> void:
	if is_instance_valid(viewport):
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
