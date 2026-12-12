extends PanelContainer
signal trial(request:Dictionary)
signal closed
const Models=preload("res://scripts/world3d/island_defense_models.gd")
const Plan=preload("res://scripts/coastal_battle_plan_v1.gd")
const Core=preload("res://scripts/core_bridge.gd")
const Limits=[60,100,150,220,300]
const CompanyPoints={"MCP-034":6,"MCP-063":9,"MCP-145":8,"MCP-301":7,"MCP-302":8,"MCP-009":8,"MCP-018":7,"MCP-103":12,"MCP-304":12}
const Stage=["前哨","稳港","协同","成熟","战略"]
var base:Dictionary
var rows:Array=[]
const Footprint={"hq":Vector2(22,24),"warehouse":Vector2(25,24),"machine_gun":Vector2(16,16),"cannon":Vector2(20,21),"mortar":Vector2(18,18),"anti_ship":Vector2(24,24),"repair":Vector2(23,24)}
var cells:Array[Vector2]=[]
var cell_lookup:Dictionary={}
var grid_layer:Control
var grid_origin:=Vector2.ZERO
var undo_stack:Array=[]
var stage:=1
var tool:="hq"
var chosen:=-1
var next_id:=1
var models_by_id:Dictionary={}
var occupied:Dictionary={}
var world:Control
var overlay:Control
var budget_bar:ProgressBar
var meter:Label
var feedback:Label
var picker:OptionButton
var tool_buttons:Dictionary={}
var begin:Button
var grid_step:=20.
var corner:=Vector2.ZERO
var extent:=Vector2.ONE
var down:=Vector2.ZERO
var moved:=false
var drag_index:=-1
var hover_point:=Vector2.INF
var path:=""
var saved_text:=""
var island_drafts:Dictionary={}
var force_points:=0
var terrain_key:=""

func setup(req:Dictionary,land:Dictionary,draft_path:String)->void:
	base=req.duplicate(true)
	path=draft_path
	terrain_key=str(base.geography.id)
	stage=clampi(int(base.island.get("island_level",1)),1,5)
	var catalogue:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Plan.DATA))
	for ship:Dictionary in base.defender.ships:force_points+=12
	for unit:Dictionary in catalogue.cards:
		if unit.id in base.defender.roster:force_points+=int(CompanyPoints.get(unit.id,6))*int(unit.company_count)
	var split:=HBoxContainer.new()
	add_child(split)
	var board:=Control.new()
	board.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	board.clip_contents=true
	split.add_child(board)
	world=preload("res://scripts/world3d/world3d_view.gd").new()
	world.home_presentation=true
	world.construction_preview=true
	board.add_child(world);world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var empty:=land.duplicate()
	for k:String in ["buildings","ruins","entities","combat_vehicles","mines","obstacles","shots","projectiles","corpses","transports","impacts","deployables"]:empty[k]=[]
	empty.town={"roads":[],"buildings":[]}
	world.observe(empty,false)
	world.set_camera(world.surface.frame.get_center(),1.12)
	grid_layer=Control.new();board.add_child(grid_layer);grid_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE;grid_layer.draw.connect(_paint_grid)
	overlay=Control.new();board.add_child(overlay);overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(_paint)
	overlay.gui_input.connect(_input_map)
	var panel:=PanelContainer.new()
	panel.custom_minimum_size.x=330
	split.add_child(panel)
	var skin:=StyleBoxFlat.new()
	skin.bg_color=Color("143744")
	skin.content_margin_left=14;skin.content_margin_right=14;skin.content_margin_top=16;skin.content_margin_bottom=12
	panel.add_theme_stylebox_override("panel",skin)
	var bar:=VBoxContainer.new()
	bar.add_theme_constant_override("separation",9)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	scroll.add_child(bar)
	bar.size_flags_horizontal=SIZE_EXPAND_FILL
	_label(bar,"空岛布防",26)
	picker=OptionButton.new();bar.add_child(picker)
	for i in Limits.size():picker.add_item("阶段 %d · %s      %d 点"%[i+1,Stage[i],Limits[i]])
	picker.item_selected.connect(func(index:int):
		stage=index+1
		_load_grid()
		_sync("已切换建设预算")
	)
	meter=_label(bar,"",19)
	meter.tooltip_text="本次调试：每艘驻防舰 12 点；连队按已登记价格，其余暂按每连 6 点。"
	budget_bar=ProgressBar.new()
	budget_bar.show_percentage=false;budget_bar.custom_minimum_size.y=8
	budget_bar.add_theme_stylebox_override("fill",preload("res://scripts/ui_design.gd").box(Color("edc779"),3))
	bar.add_child(budget_bar)
	var palette:=GridContainer.new();palette.columns=2;bar.add_child(palette)
	for kind:String in Models.NAMES:
		var button:=_button(palette,"%s  %d"%[Models.NAMES[kind],int(Models.COST.get(kind,0))],select_tool.bind(kind))
		button.toggle_mode=true
		tool_buttons[kind]=button
	_button(bar,"拆除选中设施",remove_selected)
	_button(bar,"撤销上一步",undo)
	_button(bar,"清空布局",clear_layout)
	feedback=_label(bar,"",17)
	begin=_button(bar,"用此布局试攻",start_trial)
	_button(bar,"返回当前演习",dismiss)
	_label(bar,"绿点为9米细格，可连续建塔，按住已建设施拖到新格。滚轮缩放，右键拖动平移。",16)
	var saved:Variant=null
	if FileAccess.file_exists(path):saved=JSON.parse_string(FileAccess.get_file_as_string(path))
	if saved is Dictionary:
		if saved.get("islands") is Dictionary:
			island_drafts=saved.islands
		elif saved.has("map"):
			island_drafts[str(saved.map)]=saved
		saved=island_drafts.get(terrain_key)
	if saved is Dictionary and saved.get("map","")==terrain_key:
		stage=clampi(int(saved.get("stage",stage)),1,5)
		rows=saved.get("rows",[]).duplicate(true)
		next_id=int(saved.get("next_id",1))
	_load_grid()
	_rebuild()
	select_tool("hq" if rows.is_empty() else "machine_gun")
	_sync("先放免费指挥部和仓库，再布置防御塔。" if rows.is_empty() else "已载入上次的布防草稿。")

func _label(parent:Control,value:String,px:int)->Label:
	var label:=Label.new();label.text=value;label.add_theme_font_size_override("font_size",px)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent:Control,value:String,action:Callable)->Button:
	var button:=Button.new();button.text=value;button.custom_minimum_size.y=42
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preload("res://scripts/ui_design.gd").apply_button(button,value=="用此布局试攻")
	button.add_theme_font_size_override("font_size",17)
	parent.add_child(button);button.pressed.connect(action)
	return button

func _load_grid()->void:
	cells.clear();cell_lookup.clear()
	var key:="fine/%s/%d"%[terrain_key,stage]
	if not Plan.previews.has(key):
		var temp:=Core.new()
		var reply:=temp.request({"op":"island_home_preview","island_controls":Core.RTS_PROFILE,"island_balance":"compact-balance-v2","version":Plan.Settings.VERSION,"seed":int(base.geography.seed),"hq_level":stage,"geography":base.geography,"buildings":[]})
		temp.close()
		if not reply.get("ok",false):return
		Plan.previews[key]={"grid":reply.data.construction_grid,"placement":reply.data.island_war.placement}
	var preview:Dictionary=Plan.previews[key]
	var grid:Dictionary=preview.grid
	grid_step=grid.cell_size_m
	corner=vec(preview.placement.origin)
	extent=Vector2(preview.placement.width_m,preview.placement.height_m)
	grid_origin=vec(grid.origin)
	for c:Dictionary in grid.buildable_cells:
		var point:=grid_origin+(vec(c)+Vector2(.5,.5))*grid_step
		cells.append(point);cell_lookup[point]=float(c.get("foundation_m",20.))
	grid_layer.queue_redraw()

static func vec(row:Dictionary)->Vector2:return Vector2(row.x,row.y)
func nearest(p:Vector2)->Vector2:
	var cell:=grid_origin+(((p-grid_origin)/grid_step).floor()+Vector2(.5,.5))*grid_step
	return cell if cell_lookup.has(cell) else Vector2.INF

func fits(kind:String,point:Vector2,index:int)->bool:
	var size_m:Vector2=Footprint.get(kind,Vector2(26,26))
	if float(cell_lookup.get(point,0.))+.001<size_m.length()*.5:return false
	for i in rows.size():
		if i==index:continue
		var other:Vector2=Footprint.get(rows[i].kind,Vector2(26,26))
		var limit:Vector2=(size_m+other)*.5+Vector2(2,2)
		var delta:Vector2=(point-vec(rows[i])).abs()
		if delta.x<limit.x and delta.y<limit.y:return false
	return true

func points()->int:
	var used:=force_points
	for row:Dictionary in rows:used+=int(Models.COST.get(row.kind,0))
	return used

func select_tool(kind:String)->void:
	tool=kind;chosen=-1;grid_layer.queue_redraw()
	for key:String in tool_buttons:tool_buttons[key].set_pressed_no_signal(key==kind)
	_sync("点击合法地块放置"+str(Models.NAMES[kind]))

func place(kind:String,point:Vector2,index:int=-1)->bool:
	if not Models.NAMES.has(kind) or index>=rows.size():return false
	var cell:=nearest(point)
	if not cell.is_finite():_sync("这里不是可建设地块。");return false
	if index<0 and kind=="hq" and rows.any(func(r):return r.kind=="hq"):_sync("每座岛只需一个指挥部。");return false
	if index<0 and (rows.size()>=48 or points()+int(Models.COST.get(kind,0))>Limits[stage-1]):_sync("已达到当前阶段的设施或预算上限。");return false
	if float(cell_lookup.get(cell,0.))+.001<(Footprint.get(kind,Vector2(26,26)) as Vector2).length()*.5:_sync("此处平地只够容纳较小设施。");return false
	if not fits(kind,cell,index):_sync("设施占地重叠，请将位置向外移动。");return false
	undo_stack.append(rows.duplicate(true))
	if index<0:
		rows.append({"id":"workshop-%d"%next_id,"kind":kind,"x":cell.x,"y":cell.y})
		next_id+=1;chosen=rows.size()-1
	else:
		rows[index].x=cell.x;rows[index].y=cell.y;chosen=index
	_rebuild();_sync("已放置"+str(Models.NAMES[kind]))
	return true

func clear_layout()->void:
	if rows.is_empty():return
	undo_stack.append(rows.duplicate(true));rows=[];chosen=-1
	_rebuild();select_tool("hq");_sync("已清空，可以撤销。")

func remove_selected()->void:
	if chosen<0:_sync("请先点选一座设施。");return
	undo_stack.append(rows.duplicate(true));rows.remove_at(chosen);chosen=-1
	_rebuild();_sync("已拆除，点数已退回。")
func undo()->void:
	if undo_stack.is_empty():return
	rows=undo_stack.pop_back();chosen=-1;_rebuild();_sync("已撤销。")

func _rebuild()->void:
	var active:Dictionary={}
	occupied.clear()
	for row:Dictionary in rows:
		active[row.id]=true
		occupied[vec(row)]=true
		var at:Vector3=world.surface.world(vec(row))
		if models_by_id.has(row.id):
			models_by_id[row.id].position=at
			continue
		var model:Node3D
		if Models.COST.has(row.kind):model=Models.spawn(world.world_root,row.kind,at)
		else:
			model=Node3D.new();world.world_root.add_child(model);model.position=at
			Models.box(model,Vector3(0,3,0),Vector3(17,6,14),"b5b197")
			Models.box(model,Vector3(0,7,0),Vector3(13,2.5,10),"49646a" if row.kind=="hq" else "84725a")
		models_by_id[row.id]=model
	for id:String in models_by_id.keys():
		if not active.has(id):models_by_id[id].free();models_by_id.erase(id)
	overlay.queue_redraw()

func _sync(note:String)->void:
	picker.select(stage-1)
	meter.text="防御预算   %d / %d\n驻军与舰 %d  ·  设施 %d"%[points(),Limits[stage-1],force_points,points()-force_points]
	budget_bar.max_value=Limits[stage-1];budget_bar.value=points()
	feedback.text=note
	begin.disabled=points()>Limits[stage-1] or not rows.any(func(r):return r.kind=="hq") or not rows.any(func(r):return r.kind=="warehouse")
	overlay.queue_redraw()
	if path.is_empty():return
	island_drafts[terrain_key]={"map":terrain_key,"stage":stage,"next_id":next_id,"rows":rows}
	var content:=JSON.stringify({"version":2,"islands":island_drafts})
	if content==saved_text:return
	var temporary:=path+".%d.tmp"%OS.get_process_id()
	var f:=FileAccess.open(temporary,FileAccess.WRITE)
	if f:
		f.store_string(content);f.flush()
		var write_ok:=f.get_error()==OK
		f.close()
		if write_ok and DirAccess.rename_absolute(temporary,path)==OK:
			saved_text=content
			return
	feedback.text=note+"（草稿尚未保存到磁盘）"

func _input_map(e:InputEvent)->void:
	if e is InputEventMouseButton:
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			world.set_camera(world.center,clampf(world.zoom*(1.16 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.16),.65,8.));grid_layer.queue_redraw();overlay.queue_redraw()
		elif e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed:
				down=e.position;moved=false;drag_index=-1
				var gap:=22.
				for i in rows.size():
					var d:float=world.project(vec(rows[i])).distance_to(down)
					if d<gap:gap=d;drag_index=i
			elif drag_index>=0:
				chosen=drag_index
				if moved:place(rows[chosen].kind,world.unproject(e.position),chosen)
				else:_sync(str(Models.NAMES[rows[chosen].kind])+" · 可拖动或拆除")
				drag_index=-1
			elif not moved:place(tool,world.unproject(e.position))
	elif e is InputEventMouseMotion:
		if e.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			world.set_camera(world.center+world.unproject(e.position-e.relative)-world.unproject(e.position),world.zoom);grid_layer.queue_redraw()
		if e.button_mask&MOUSE_BUTTON_MASK_LEFT and e.position.distance_to(down)>5:moved=true
		hover_point=nearest(world.unproject(e.position));overlay.queue_redraw()

func _paint_grid()->void:
	if not is_instance_valid(world.camera):return
	var required:float=(Footprint.get(tool,Vector2(26,26)) as Vector2).length()*.5
	for pos:Vector2 in cells:
		if float(cell_lookup[pos])+.001<required:continue
		grid_layer.draw_circle(world.project(pos),1.6,Color("98efbf98"))

func _paint()->void:
	if not is_instance_valid(world.camera):return
	for i in rows.size():
		var xy:Vector2=world.project(vec(rows[i]))
		overlay.draw_string(ThemeDB.fallback_font,xy+Vector2(6,-9),Models.NAMES[rows[i].kind],HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color.WHITE)
		if i==chosen:overlay.draw_arc(xy,13,0,TAU,24,Color("ffd189"),2)
	if hover_point.is_finite():overlay.draw_arc(world.project(hover_point),8,0,TAU,16,Color("ffa88d") if not fits(str(rows[drag_index].kind) if drag_index>=0 else tool,hover_point,drag_index) else Color("afffc9"),2)
	if chosen>=0:
		var row:Dictionary=rows[chosen]
		var range_m:=Models.ranges(row.kind)
		if range_m.y>0:preload("res://scripts/island_defense_intel.gd").range_display(overlay,world,vec(row),range_m,str(Models.NAMES[row.kind]),Color("ffce89"))

func start_trial()->void:
	if begin.disabled:return
	var request:=base.duplicate(true)
	for key:String in ["lesson","training_delay_seconds"]:request.erase(key)
	request.island.island_level=stage
	request.island.forts=[]
	request.island_fixtures=[]
	for row:Dictionary in rows:
		var uv:Vector2=(vec(row)-corner)/extent
		if row.kind in ["trench","house","wall","wire"]:
			request.island_fixtures.append(row.duplicate(true))
			continue
		request.island.forts.append({"id":row.id,"kind":row.kind,"level":1,"x":uv.x,"y":uv.y})
	var verifier:=Core.new()
	var reply:=verifier.request(request)
	verifier.close()
	if not reply.get("ok",false):_sync(str(reply.get("error","布局未通过校验")));return
	trial.emit(request)

func dismiss()->void:closed.emit()

