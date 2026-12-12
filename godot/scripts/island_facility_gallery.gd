extends AcceptDialog
## Read-only presentation of the currently observed island, owned by the battle UI.
## Interior sets are decorative and do not represent geometry used by the core.

const DESIGN=preload("res://scripts/ui_design.gd")
const MODELS=preload("res://scripts/world3d/island_defense_models.gd")

var records:Array[Dictionary]=[]
var picker:ItemList
var detail:Label
var interior:SubViewportContainer
var view:SubViewport
var room:Node3D

func _ready()->void:
	title="岛屿设施档案"
	dialog_text=""
	ok_button_text="返回战斗"
	theme=Theme.new()
	theme.default_font=DESIGN.font(500)
	theme.default_font_size=18
	theme.set_stylebox("panel","AcceptDialog",DESIGN.box(Color("17363f"),6))
	theme.set_color("font_color","Label",Color("e3e8df"))
	theme.set_color("font_color","ItemList",Color("e3e8df"))
	theme.set_stylebox("panel","ItemList",DESIGN.box(Color("102831"),4))
	theme.set_stylebox("selected","ItemList",DESIGN.box(Color("315d66"),4))
	theme.set_stylebox("selected_focus","ItemList",DESIGN.box(Color("315d66"),4))
	DESIGN.apply_button(get_ok_button(),true)
	min_size=Vector2i(810,495)
	var split:=HBoxContainer.new()
	split.add_theme_constant_override("separation",14)
	add_child(split)
	picker=ItemList.new()
	picker.name="FacilityList"
	picker.custom_minimum_size=Vector2(255,395)
	picker.size_flags_vertical=Control.SIZE_EXPAND_FILL
	split.add_child(picker)
	picker.item_selected.connect(_select)
	var column:=VBoxContainer.new()
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	split.add_child(column)
	detail=Label.new()
	detail.name="FacilityDetails"
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size.y=64
	detail.add_theme_color_override("font_color",Color("f6dfaa"))
	column.add_child(detail)
	interior=SubViewportContainer.new()
	interior.name="RoomPreview"
	interior.stretch=true
	interior.custom_minimum_size=Vector2(530,260)
	interior.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(interior)
	view=SubViewport.new()
	view.own_world_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ONCE
	interior.add_child(view)
	var camera:=Camera3D.new()
	view.add_child(camera)
	camera.position=Vector3(7,7,9)
	camera.look_at(Vector3(0,0.4,0))
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=9
	camera.make_current()
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-52,-28,0)
	light.light_energy=1.15
	view.add_child(light)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("2b4851")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color("dce3e6")
	environment.environment.ambient_light_energy=.65
	view.add_child(environment)
	var caption:=Label.new()
	caption.text="室内美术预览 · 通用家具与空间陈设"
	caption.add_theme_color_override("font_color",Color("8fa6b6"))
	column.add_child(caption)

func show_island(land:Dictionary)->void:
	records.clear()
	picker.clear()
	var by_kind:Dictionary={}
	for row:Dictionary in land.get("buildings",[]):
		if row.get("visible",true)==false:continue
		var kind:=str(row.get("kind",""))
		# Only ordinary service buildings have an interior set.
		if kind not in ["hq","warehouse","repair"]:continue
		by_kind[kind]=int(by_kind.get(kind,0))+1
		var title_text:="%s · %02d"%[MODELS.NAMES.get(kind,"设施"),by_kind[kind]]
		records.append({"title":title_text,"kind":kind,"condition":_condition(row)})
	var house_count:=0
	for house:Dictionary in land.get("town",{}).get("buildings",[]):
		if house.get("visible",true)==false:continue
		house_count+=1
		records.append({"title":"村落房屋 · %02d"%house_count,"kind":"house","condition":"场景建筑"})
	for row in records:picker.add_item(str(row.title))
	if records.is_empty():
		detail.text="本次观察中没有可查看的室内设施。"
		if is_instance_valid(room):room.queue_free();room=null
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
	else:
		picker.select(0)
		_select(0)
	popup_centered(Vector2i(840,520))
	view.render_target_update_mode=SubViewport.UPDATE_ONCE

func _condition(row:Dictionary)->String:
	var maximum:=float(row.get("max_hp",row.get("max",0)))
	if maximum<=0:return "设施状态"
	return "完好" if float(row.get("hp",0))>=maximum else "受损" if float(row.get("hp",0))>0 else "已损毁"

func _select(index:int)->void:
	if index<0 or index>=records.size():return
	var row:Dictionary=records[index]
	detail.text="%s\n查看时状态 · %s"%[row.title,row.condition]
	if is_instance_valid(room):
		room.free()
	room=Node3D.new()
	view.add_child(room)
	_box(Vector3(6,.2,5),Vector3(0,-.1,0),"b5ac95")
	_box(Vector3(6,2.4,.18),Vector3(0,1.2,-2.45),"eee1cc")
	_box(Vector3(.18,2.4,5),Vector3(-2.95,1.2,0),"d6d3bf")
	# A miniature set for UI browsing, independent of the actual island scale.
	match str(row.kind):
		"warehouse":
			for i in 3:_box(Vector3(.9,.85,.9),Vector3(-1.9+1.2*i,.425,-1.2),"bd8d5d")
			_box(Vector3(2.6,.17,.7),Vector3(.3,1.3,-1.95),"806856")
		"repair":
			_table(Vector3(-1,0,-1))
			_box(Vector3(.72,.88,.65),Vector3(1.7,.44,-1.4),"58767c")
		"hq":
			_table(Vector3(-.5,0,-.6))
			_box(Vector3(1.6,1.05,.4),Vector3(-.5,.525,-2.05),"60818a")
		_:
			_box(Vector3(1.2,.38,2),Vector3(-1.8,.19,-.3),"b08b6d")
			_box(Vector3(1.13,.22,1.85),Vector3(-1.8,.49,-.3),"8db2ae")
			_table(Vector3(1,0,-1.1))
	view.render_target_update_mode=SubViewport.UPDATE_ONCE

func _table(at:Vector3)->void:
	_box(Vector3(1.6,.12,.9),at+Vector3(0,.85,0),"9b7355")
	for x in [-.65,.65]:
		for z in [-.32,.32]:
			_box(Vector3(.12,.82,.12),at+Vector3(x,.41,z),"80604c")

func _box(dimensions:Vector3,at:Vector3,pigment:String)->void:
	var node:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=dimensions
	node.mesh=mesh
	var material:=StandardMaterial3D.new()
	material.albedo_color=Color(pigment)
	material.roughness=.9
	node.material_override=material
	room.add_child(node)
	node.position=at
