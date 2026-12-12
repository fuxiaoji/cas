extends RefCounted
## The ordinary island catalogue. Buttons still call home_conflict_ui._deploy,
## which always goes through the existing paid sortie preview and confirmation.
const Design = preload("res://scripts/ui_design.gd")
const Studies = preload("res://scripts/world3d/island_studies.gd")
const SEA := Color("123742")
const PAPER := Color("f4f0df")
const SALT := Color("a4c7c5")
const BRASS := Color("f6cd83")
const INK := Color("183b43")
const INFO := Color("435e63")
var app
var layer: Control

func show_atlas(owner, rows: Array) -> void:
	app = owner.app
	app.close_modal()
	layer = Control.new()
	layer.name = "HomeConflictPanel"
	app.modal = layer
	app.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.set_meta("home_conflict_owner",owner)
	owner.screen = layer
	var dim := ColorRect.new()
	dim.color = Color("071f2ae3")
	layer.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.panel(layer,60,47,1480,806,PAPER)
	app.panel(layer,60,47,272,806,SEA)
	app.panel(layer,60,47,272,6,BRASS)
	app.label(layer,"返航灯岛",91,78,226,59,39,PAPER)
	app.label(layer,"岛务  /  航区图册",93,139,220,38,21,SALT)
	app.panel(layer,92,192,206,1,Color("416671"))
	for nav in [["islands","人机海域"],["defenses","岛屿布防"],["storage","仓储与扩区"],["records","攻防录像"]]:
		var key := str(nav[0])
		_nav(str(nav[1]),216+["islands","defenses","storage","records"].find(key)*72,
			"HomeTab_"+key,owner._build.bind(key),key=="islands")
	app.panel(layer,92,524,206,1,Color("416671"))
	# The catalogue owner is freed when an archive replaces this modal.
	# Return through the surviving island page, including after a long visit.
	var reopen := Callable(app.page.find_child("HomeIsland",true,false),"open_conflicts")
	_nav("作战图鉴",548,"HomeCGGallery",func():
		if ResourceLoader.exists("res://scripts/home_cg_gallery.gd"):
			load("res://scripts/home_cg_gallery.gd").open(app,"",reopen)
		else: app.notify({"ok":false,"message":"作战图鉴准备中"}))
	_nav("航空资料馆",619,"HomeCarrierArchiveEntry",func():
		load("res://scripts/home_carrier_archive.gd").open(app,reopen))
	_nav("海岛手记",687,"IslandFieldNotes",func():
		preload("res://scripts/island_field_notes.gd").new().open(app,reopen))
	_nav("‹    返回海岛",754,"CloseHomeConflict",app.close_modal)
	app.label(layer,"选择岛屿",365,69,224,55,34,INK)
	app.label(layer,"点选岛图侦察并编队，确认出航前不扣费用。",568,74,638,46,21,INFO)
	var port: Button = app.button(layer,"母港",1281,66,110,55,app.go_home)
	port.name = "ModalNavigateHome"
	var close: Button = app.button(layer,"返回",1403,66,103,55,app.close_modal)
	close.name = "ModalNavigateBack"
	var slot := ScrollContainer.new()
	slot.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	app.place(slot,layer,364,143,1148,563)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",17)
	grid.add_theme_constant_override("v_separation",17)
	slot.add_child(grid)
	if rows.is_empty():
		app.label(layer,"岛屿目录准备中，尚未产生费用。",391,232,960,81,24,INFO)
	for island: Dictionary in rows:
		var id := str(island.get("id",island.get("npc_id","")))
		_card(grid,island,id,owner._deploy.bind(id,"raid"))
	app.panel(layer,366,727,1140,1,Color("c5cbbb"))
	app.label(layer,"本地模拟",368,742,177,39,22,INK)
	app.label(layer,"防御会结算实际损耗",368,780,328,36,19,INFO)
	app.button(layer,"指挥训练",677,752,210,70,func():
		app.close_modal()
		var island: Node = app.page.find_child("HomeIsland",true,false)
		if island != null: island._training_lessons()).name="HomeCommandTraining"
	app.button(layer,"自家无损演习",905,752,256,70,owner._deploy.bind("","exercise")).name="StartOwnIslandExercise"
	var defend: Button = app.button(layer,"使用驻防模拟防御",1178,752,328,70,
		owner._deploy.bind(str(rows[0].get("id",rows[0].get("npc_id",""))) if not rows.is_empty() else "","defense"))
	defend.disabled = rows.is_empty()
	defend.name = "StartLocalDefense"
	defend.tooltip_text = "会产生真实弹药、本人战损、设施损伤及公示的仓储损失。仅在确认出击后开始。"

func _nav(title: String, y: int, key: String, callback: Callable, active := false) -> void:
	var b: Button = app.button(layer,title,80,y,232,62,callback)
	b.name = key
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal","hover","focus","pressed"]:
		var fill := BRASS if active else (Color("265563") if state!="normal" else SEA)
		var style := Design.box(fill,2,BRASS if state=="focus" else Color.TRANSPARENT)
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_"+state+"_color" if state!="normal" else "font_color",INK if active else PAPER)

func _card(grid: GridContainer, island: Dictionary, id: String, launch: Callable) -> void:
	var label := str(island.get("name",id))
	var study: Array = Studies.SERIES.get(id,[label,"沿岸调查","",0])
	var b := Button.new()
	b.name = "InspectIsland_"+id
	b.custom_minimum_size = Vector2(338,272)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.accessibility_name = label+"，"+str(study[1])+"，侦察并编队"
	b.tooltip_text = "%s  ·  %s\n侦察并编队"%[study[1],study[2]]
	for state in ["normal","hover","focus","pressed"]:
		var style := Design.box(Color("fffdf5") if state=="normal" else Color("ffebc0"),3,
			Color("cbd0be") if state=="normal" else Color("b87b37"))
		if state!="normal": style.set_border_width_all(3)
		b.add_theme_stylebox_override(state,style)
	grid.add_child(b)
	b.pressed.connect(launch)
	var image := TextureRect.new()
	image.texture = Studies.asset(id,"chart") as Texture2D
	image.name = "IslandChart"
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.place(image,b,16,12,1568,567)
	app.panel(b,16,12,269,109,Color("143741e8"))
	var level: Label = app.label(b,"Lv.%d"%int(island.get("level",1)),16,12,269,109,19,BRASS)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level.add_theme_font_override("font",Design.font(600))
	var heading: Label = app.label(b,label,65,590,848,139,25,INK)
	heading.add_theme_font_override("font",Design.font(650))
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var theme: Label = app.label(b,str(study[1]),889,603,642,125,19,Color("236975"))
	theme.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	theme.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var stats: Label = app.label(b,"守舰 %d    驻地 %d 人    建议 %d 分"%[island.get("garrison",[]).size(),int(island.get("land_personnel",0)),int(island.get("recommended_points",0))],65,732,1470,120,19,INFO)
	stats.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
