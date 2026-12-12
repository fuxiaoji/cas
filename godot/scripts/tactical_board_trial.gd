extends Control
## Arcade board for testing fictional character-versus-character balance.
## Its tokens use game points and abstract turns independent of the simulator.

signal closed

const DESIGN = preload("res://scripts/ui_design.gd")
const ART = preload("res://scripts/tactical_art_v2.gd")
const FRONTLINE = preload("res://scripts/capital_frontline_data.gd")
const WIDTH = 9
const HEIGHT = 5
const MAX_ROSTER = 5
const SAVE_PATH = "user://tactical-board-layout-v1.json"
const FRONTLINE_SAVE_PATH = "user://capital-frontline-layout-v1.json"
const TILES = ["平地", "草地", "泥地", "战壕", "房屋", "围墙", "铁丝网"]
const COLORS = ["c6cba6", "8db583", "aa987b", "8d775d", "d6b99d", "9fa6ac", "b7b7a7"]
const BLUE = Color("2588ae")
const RED = Color("d2685b")
const LOSS = 1
const START_HP = 6
const MAX_TURNS = 90

@export var capital_frontline: bool = false

class Board extends Control:
	var trial:Control
	func _draw()->void:
		trial.paint_board(self)
	func _gui_input(event:InputEvent)->void:
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			trial.edit_at(event.position)

var tiles:Array[int]=[]
var live_tiles:Array[int]=[]
var layout_path:=SAVE_PATH
var roster:Array=[[],[]]
var tokens:Array[Dictionary]=[]
var identities:Array=[]
var names:Dictionary={}
var portraits:Dictionary={}
var token_art:Dictionary={}
var frontline_units: Dictionary = {}
var pickers:Array[OptionButton]=[]
var roster_views:Array[VBoxContainer]=[]
var add_buttons:Array[Button]=[]
var side_stats:Array[Label]=[]
var setup_buttons:Array[Button]=[]
var brush:OptionButton
var board:Board
var status:Label
var action_log:RichTextLabel
var play_button:Button
var advance_button:Button
var faster:CheckButton
var seed_input:SpinBox
var hp_input:SpinBox
var power_input:SpinBox
var energy_input:SpinBox
var rng:=RandomNumberGenerator.new()
var started:=false
var running:=false
var finished:=false
var turn:=0
var elapsed:=0.0
var history:Array[String]=[]
var totals:Array=[{},{}]

func _ready()->void:
	tiles.resize(WIDTH*HEIGHT)
	tiles.fill(0)
	if capital_frontline:
		layout_path = FRONTLINE_SAVE_PATH
	_load_catalog()
	_load_layout()
	_build()
	for side in 2:
		if capital_frontline:
			var opening_side := "allies" if side == 0 else "hardline"
			for entry: Dictionary in identities:
				if str(entry.side) == opening_side:
					roster[side].append(str(entry.id))
					if roster[side].size() == 3:
						break
			if not roster[side].is_empty():
				var picker := pickers[side]
				for index: int in picker.item_count:
					if picker.get_item_metadata(index) == roster[side][0]:
						picker.select(index)
						picker.item_selected.emit(index)
						break
		else:
			for index in mini(3,identities.size()):
				roster[side].append(str(identities[(index+side*3)%identities.size()].id))
		_refresh_roster(side)
	_refresh()

func _load_catalog()->void:
	if capital_frontline:
		for entry: Dictionary in FRONTLINE.rows():
			frontline_units[entry.id] = entry
			_register_identity(entry)
		return
	var archive:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/tactical-identity-archive-v1.json"))
	for entry:Dictionary in archive.rows:
		if not entry.get("is_released",false):continue
		_register_identity(entry)

func _register_identity(entry: Dictionary) -> void:
	var id := str(entry.id)
	identities.append(entry)
	names[id] = str(entry.name)
	var path := str(entry.get("portrait", ""))
	if not capital_frontline and ResourceLoader.exists(path):
		portraits[id] = load(path)

func _build()->void:
	theme=Theme.new()
	theme.default_font=DESIGN.font(500)
	theme.default_font_size=18
	var background:=ColorRect.new()
	background.color=Color("132f3b")
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var margin:=MarginContainer.new()
	for key in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+key,20)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var root:=VBoxContainer.new()
	root.add_theme_constant_override("separation",12)
	margin.add_child(root)
	var header:=HBoxContainer.new()
	root.add_child(header)
	var title:=_label(header,"首都篇 · 前线演练" if capital_frontline else "战术娘 · 独立对战测试",28)
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	var back_label := "退出"
	if get_parent() != get_tree().root:
		back_label = "返回航海日志" if capital_frontline else "返回岛屿演习"
	_button(header,back_label,_leave).name="LeaveArena"
	if capital_frontline:
		_label(root, "可编两队各五单位。每枚棋子代表一个编制，以棋盘耐力和积分结算。剧情人数与车机能力只用于档案。", 16)
	var controls:=HBoxContainer.new()
	root.add_child(controls)
	_heading(controls,"种子")
	seed_input=_number(controls,1,999999,42)
	_heading(controls,"耐力")
	hp_input=_number(controls,2,20,START_HP)
	_heading(controls,"命中积分")
	power_input=_number(controls,1,4,LOSS)
	_heading(controls,"行动次数")
	energy_input=_number(controls,2,20,12)
	play_button=_button(controls,"开始",_toggle,true)
	advance_button=_button(controls,"单步",_step)
	_button(controls,"重置比赛",_reset)
	faster=CheckButton.new()
	faster.text="快放"
	controls.add_child(faster)
	var setup:=HBoxContainer.new()
	setup.add_theme_constant_override("separation",8)
	root.add_child(setup)
	var setup_label:=_label(setup,"快速配置",16)
	if capital_frontline:
		setup_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		setup_label.custom_minimum_size.x = 74
	setup_label.add_theme_color_override("font_color",Color("a9d9d8"))
	setup_buttons.append(_button(setup,"清空双方",_clear_rosters))
	setup_buttons.append(_button(setup,"红队复制蓝队",_mirror_blue))
	setup_buttons.append(_button(setup,"交换双方",_swap_sides))
	setup_buttons.append(_button(setup,"纯竞技场",_prepare_plain_arena,true))
	var body:=HBoxContainer.new()
	body.size_flags_vertical=SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",15)
	root.add_child(body)
	_build_team(body,0)
	var middle:=VBoxContainer.new()
	middle.size_flags_horizontal=SIZE_EXPAND_FILL
	middle.size_flags_vertical=SIZE_EXPAND_FILL
	body.add_child(middle)
	var edit:=HBoxContainer.new()
	middle.add_child(edit)
	brush=OptionButton.new()
	for tile in TILES:brush.add_item(tile)
	edit.add_child(brush)
	_button(edit,"空白竞技场",_clear_board)
	_button(edit,"保存棋盘",_save_layout)
	_button(edit,"读取棋盘",_load_saved)
	board=Board.new()
	board.trial=self
	board.custom_minimum_size=Vector2(450,280)
	board.size_flags_vertical=SIZE_EXPAND_FILL
	middle.add_child(board)
	_label(middle,"点格子编辑。草地改变判定骰，泥地增加等待轮次。围墙、铁丝网为一次性棋盘障碍。房屋与战壕显示占用状态。",16)
	_build_team(body,1)
	status=_label(root,"",21)
	action_log=RichTextLabel.new()
	action_log.custom_minimum_size.y=126
	action_log.scroll_following=true
	root.add_child(action_log)
	play_button.grab_focus()

func _label(parent:Control,value:String,font_size:int)->Label:
	var label:=Label.new()
	label.text=value
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",Color("e3ecdf"))
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _heading(parent:Control,value:String)->void:
	var label:=_label(parent,value,18)
	label.autowrap_mode=TextServer.AUTOWRAP_OFF

func _leave()->void:
	if get_parent()==get_tree().root:get_tree().quit()
	else:closed.emit()

func _button(parent:Control,value:String,action:Callable,primary:=false)->Button:
	var button:=Button.new()
	button.text=value
	DESIGN.apply_button(button,primary)
	button.add_theme_font_size_override("font_size",17)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _number(parent:Control,minimum:int,maximum:int,value:int)->SpinBox:
	var spin:=SpinBox.new()
	spin.min_value=minimum
	spin.max_value=maximum
	spin.value=value
	spin.custom_minimum_size.x=78
	parent.add_child(spin)
	return spin

func _build_team(parent:Control,side:int)->void:
	var column:=VBoxContainer.new()
	column.custom_minimum_size.x=268 if capital_frontline else 218
	parent.add_child(column)
	var label:=_label(column,"蓝队" if side==0 else "红队",24)
	label.add_theme_color_override("font_color",BLUE.lightened(.4) if side==0 else RED.lightened(.4))
	side_stats.append(_label(column,"",17))
	var picker:=OptionButton.new()
	if capital_frontline:
		picker.fit_to_longest_item = false
		picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for entry:Dictionary in identities:
		picker.add_item("%s · %s"%[entry.name,entry.id])
		picker.set_item_metadata(picker.item_count-1,entry.id)
	column.add_child(picker)
	pickers.append(picker)
	if capital_frontline:
		var unit_role := _label(column, "", 15)
		var update_role := func(index: int):
			if index < 0 or index >= picker.item_count:
				return
			var row: Dictionary = frontline_units[picker.get_item_metadata(index)]
			unit_role.text = "%s\n剧情整编 %d 具 · 首批上限 %d 具" % [row["class"], row.bodies, row.first_assembly_cap]
			picker.tooltip_text = "%s · %s\n%s" % [row.name, row.story_group, row.scene_role]
		picker.item_selected.connect(update_role)
		update_role.call(picker.selected)
	add_buttons.append(_button(column,"添加单位" if capital_frontline else "添加角色",func():_add_character(side)))
	var list:=VBoxContainer.new()
	list.add_theme_constant_override("separation",5)
	column.add_child(list)
	roster_views.append(list)

func _add_character(side:int)->void:
	if started or roster[side].size()>=MAX_ROSTER:return
	var picker:OptionButton=pickers[side]
	if picker.selected<0:return
	roster[side].append(str(picker.get_selected_metadata()))
	_refresh_roster(side)
	_refresh()

func _remove_character(side:int,index:int)->void:
	if started:return
	roster[side].remove_at(index)
	_refresh_roster(side)
	_refresh()

func _clear_rosters()->void:
	if started:return
	roster=[[],[]]
	for side in 2:_refresh_roster(side)
	_refresh()

func _mirror_blue()->void:
	if started:return
	roster[1]=roster[0].duplicate()
	_refresh_roster(1)
	_refresh()

func _swap_sides()->void:
	if started:return
	var previous:Array=roster[0]
	roster[0]=roster[1]
	roster[1]=previous
	for side in 2:_refresh_roster(side)
	_refresh()

func _prepare_plain_arena()->void:
	if started:return
	_clear_board()
	status.text="纯竞技场已准备 · 无特殊格子"

func _refresh_roster(side:int)->void:
	var list:VBoxContainer=roster_views[side]
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	for index in roster[side].size():
		var id:String=roster[side][index]
		var row:=HBoxContainer.new()
		list.add_child(row)
		var image:=TextureRect.new()
		image.custom_minimum_size=Vector2(46,54)
		image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if capital_frontline and not portraits.has(id):
			var path := str(frontline_units[id].portrait)
			if ResourceLoader.exists(path):
				portraits[id] = load(path)
		image.texture=portraits.get(id)
		if capital_frontline:
			if not token_art.has(id):
				_load_token_art(id)
			if token_art.has(id):
				image.texture = token_art[id].texture
		row.add_child(image)
		var caption := str(names.get(id,id))
		if capital_frontline and not ResourceLoader.exists(str(frontline_units[id].sd)):
			caption += "\n本人小人待补"
		var label:=_label(row,caption,17)
		label.size_flags_horizontal=SIZE_EXPAND_FILL
		_button(row,"−",func():_remove_character(side,index)).disabled=started

func _cell_rect()->Rect2:
	var step:=minf(board.size.x/WIDTH,board.size.y/HEIGHT)
	var extent:=Vector2(WIDTH,HEIGHT)*step
	return Rect2((board.size-extent)*.5,extent)

func _board_pos(index:int)->Vector2i:
	return Vector2i(index%WIDTH,index/WIDTH)

func _index(p:Vector2i)->int:
	return p.y*WIDTH+p.x

func edit_at(point:Vector2)->void:
	if started:return
	var area:=_cell_rect()
	if not area.has_point(point):return
	var p:=Vector2i((point-area.position)/(area.size/Vector2(WIDTH,HEIGHT)))
	if p.x==0 or p.x==WIDTH-1:return
	tiles[_index(p)]=brush.selected
	board.queue_redraw()

func paint_board(canvas:Control)->void:
	var area:=_cell_rect()
	var cell:=area.size/Vector2(WIDTH,HEIGHT)
	var font:=DESIGN.font(600)
	var visible_tiles:=live_tiles if started else tiles
	for i in visible_tiles.size():
		var grid:=_board_pos(i)
		var rect:=Rect2(area.position+Vector2(grid)*cell,cell).grow(-2.0)
		var kind:=int(visible_tiles[i])
		var pigment:=Color(COLORS[kind])
		if grid.x==0:pigment=BLUE.darkened(.28)
		elif grid.x==WIDTH-1:pigment=RED.darkened(.28)
		canvas.draw_rect(rect,pigment)
		if kind!=0 and grid.x not in [0,WIDTH-1]:
			canvas.draw_string(font,rect.position+Vector2(7,24),TILES[kind],HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("193a3e"))
	for token:Dictionary in tokens:
		if int(token.hp)<=0:continue
		var rect:=Rect2(area.position+Vector2(token.pos)*cell,cell).grow(-7.0)
		var center:=rect.get_center()
		var color:=BLUE if token.side==0 else RED
		var id:=str(token.id)
		var r:=minf(rect.size.x,rect.size.y)
		canvas.draw_circle(center,r*.41,color.darkened(.16))
		if token_art.has(id):
			var frame:Dictionary=token_art[id]
			var source:Rect2=frame.rect
			var factor:=r*(0.97 if capital_frontline else 0.66)/maxf(1,maxf(source.size.x,source.size.y))
			var width:=source.size.x*factor
			var height:=source.size.y*factor
			var offset := Vector2(0, -5) if capital_frontline else Vector2.ZERO
			canvas.draw_texture_rect_region(frame.texture,Rect2(center+offset-Vector2(width,height)*.5,Vector2(width,height)),source)
		elif capital_frontline:
			canvas.draw_string(font, center + Vector2(-r * .3, 0), "小人待补", HORIZONTAL_ALIGNMENT_CENTER, r * .6, 13, Color.WHITE)
		var text:=id.trim_prefix("MCP-") if capital_frontline else str(names.get(id,id))
		var namebar:=Rect2(rect.position+Vector2(0,rect.size.y-(22 if capital_frontline else 30)),Vector2(rect.size.x,12 if capital_frontline else 17))
		canvas.draw_rect(namebar,color.darkened(.3))
		canvas.draw_string(font,namebar.position+Vector2(0,10 if capital_frontline else 13),text,HORIZONTAL_ALIGNMENT_CENTER,namebar.size.x,12 if capital_frontline else 14,Color.WHITE)
		if visible_tiles[_index(token.pos)] in [3,4]:
			canvas.draw_string(font,rect.position+Vector2(rect.size.x-32,32),"驻入",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
		var ratio:=float(token.hp)/float(token.max_hp)
		var bar:=Rect2(rect.position+Vector2(3,rect.size.y-9),Vector2(rect.size.x-6,6))
		canvas.draw_rect(bar,Color("203c41"))
		bar.size.x*=ratio
		canvas.draw_rect(bar,Color("faf1ba"))

func _start()->void:
	if roster[0].is_empty() or roster[1].is_empty():
		status.text="双方至少选择一位角色。"
		return
	started=true
	finished=false
	turn=0
	live_tiles=tiles.duplicate()
	tokens.clear()
	history.clear()
	totals=[{"attempts":0,"hits":0,"points":0},{"attempts":0,"hits":0,"points":0}]
	rng.seed=int(seed_input.value)
	for side in 2:
		for lane in roster[side].size():
			var id:String=roster[side][lane]
			if not token_art.has(id):
				_load_token_art(id)
			tokens.append({"id":id,"side":side,"pos":Vector2i(0 if side==0 else WIDTH-1,lane),
				"hp":int(hp_input.value),"max_hp":int(hp_input.value),"energy":int(energy_input.value),"rest":0})
		_refresh_roster(side)
	_refresh()

func _load_token_art(id: String) -> void:
	if capital_frontline:
		var path := str(frontline_units[id].sd)
		if ResourceLoader.exists(path):
			var standee := load(path) as Texture2D
			if standee != null:
				token_art[id] = {"texture": standee, "rect": Rect2(Vector2.ZERO, standee.get_size())}
		return
	var cell: Dictionary = ART.frame(id, "idle", 0.0)
	if cell.is_empty():
		return
	var texture: Texture2D = ART.texture(str(cell.source))
	var rect: Array = cell.rect
	if texture != null:
		token_art[id] = {"texture": texture, "rect": Rect2(rect[0], rect[1], rect[2], rect[3])}

func _toggle()->void:
	if finished:return
	if not started:_start()
	if started:
		running=not running
		_refresh()

func _reset()->void:
	started=false
	running=false
	finished=false
	turn=0
	tokens.clear()
	history.clear()
	for side in 2:_refresh_roster(side)
	_refresh()

func _process(delta:float)->void:
	if not running:return
	elapsed+=delta
	if elapsed>=(.10 if faster.button_pressed else .55):
		elapsed=0.0
		_step()

func _step()->void:
	if finished:return
	if not started:_start()
	if not started:return
	turn+=1
	# Simultaneous lanes settle points after all tokens have taken their turn.
	var pending:Dictionary={}
	var cleared:Array[int]=[]
	var positions:Array[Vector2i]=[]
	for token:Dictionary in tokens:positions.append(token.pos)
	for i in tokens.size():
		var token:Dictionary=tokens[i]
		if token.hp<=0 or token.energy<=0:continue
		if token.rest>0:
			token.rest-=1
			continue
		var rival:=-1
		for j in tokens.size():
			if tokens[j].side!=token.side and tokens[j].hp>0 and tokens[j].pos.y==token.pos.y:
				rival=j
				break
		if rival<0:
			for j in tokens.size():
				if tokens[j].side!=token.side and tokens[j].hp>0:
					rival=j
					break
		if rival<0:continue
		var gap:Vector2i=positions[rival]-positions[i]
		if gap.abs().x+gap.abs().y<=2:
			token.energy-=1
			totals[token.side].attempts+=1
			# This is a board-game die rule, expressed only in fictional points.
			var target_tile:int=live_tiles[_index(positions[rival])]
			var minimum_roll:=3 if target_tile==1 else 2
			if rng.randi_range(1,6)>=minimum_roll:
				totals[token.side].hits+=1
				var points:=int(power_input.value)
				pending[rival]=int(pending.get(rival,0))+points
				totals[token.side].points+=points
			continue
		var direction:=Vector2i(signi(gap.x),0) if gap.x!=0 else Vector2i(0,signi(gap.y))
		var next:Vector2i=token.pos+direction
		var target:=_index(next)
		if live_tiles[target] in [5,6]:
			cleared.append(target)
			continue
		var occupied:=false
		for existing:Dictionary in tokens:
			if existing.hp>0 and existing.pos==next:occupied=true;break
		if occupied:continue
		token.pos=next
		token.rest=1 if live_tiles[target]==2 else 0
	for target in cleared:live_tiles[target]=0
	for i in pending:tokens[i].hp=maxi(0,int(tokens[i].hp)-int(pending[i]))
	var alive:Array[int]=[0,0]
	var active:=false
	for token:Dictionary in tokens:
		if token.hp>0:
			alive[token.side]+=1
			active=active or token.energy>0
	if alive[0]==0 or alive[1]==0 or not active or turn>=MAX_TURNS:
		finished=true
		running=false
		var score:Array[int]=[0,0]
		for token:Dictionary in tokens:score[token.side]+=int(token.hp)
		history.append("第 %d 回合结束 · %s · 剩余耐力 %d / %d"%[turn,"平局" if score[0]==score[1] else "蓝队胜" if score[0]>score[1] else "红队胜",score[0],score[1]])
	else:
		history.append("第 %d 回合 · 蓝 %d / 红 %d · 本轮结算 %d 项"%( [turn,alive[0],alive[1],pending.size()] ))
	_refresh()

func _refresh()->void:
	if not is_instance_valid(board):return
	play_button.text="暂停" if running else "继续" if started else "开始"
	play_button.disabled=finished
	advance_button.disabled=finished
	for spin:SpinBox in [seed_input,hp_input,power_input,energy_input]:spin.editable=not started
	brush.disabled=started
	for button:Button in setup_buttons:button.disabled=started
	for side in 2:
		add_buttons[side].disabled=started or roster[side].size()>=MAX_ROSTER
		pickers[side].disabled=started
		var selection:String="%d / %d %s"%[roster[side].size(),MAX_ROSTER,"个单位" if capital_frontline else "位角色"]
		if started:
			var remain:=0
			for token:Dictionary in tokens:
				if token.side==side:remain+=int(token.hp)
			var t:Dictionary=totals[side]
			selection="耐力 %d · 行动 %d\n命中 %d · 积分 %d"%[remain,t.attempts,t.hits,t.points]
		side_stats[side].text=selection
	status.text="第 %d 回合 · %s"%[turn,"结束" if finished else "运行" if running else "暂停" if started else "编辑"]
	action_log.text="\n".join(history.slice(maxi(0,history.size()-20)))
	board.queue_redraw()

func _clear_board()->void:
	if started:return
	tiles.fill(0)
	board.queue_redraw()

func _save_layout()->void:
	if started:return
	var file:=FileAccess.open(layout_path,FileAccess.WRITE)
	if file==null:
		status.text="无法保存棋盘"
		return
	file.store_string(JSON.stringify({"version":1,"tiles":tiles}))
	status.text="棋盘已保存"

func _load_layout()->void:
	if not FileAccess.file_exists(layout_path):return
	var value:Variant=JSON.parse_string(FileAccess.get_file_as_string(layout_path))
	if not value is Dictionary or value.get("version",0)!=1:return
	var raw:Variant=value.get("tiles")
	if not raw is Array or raw.size()!=tiles.size():return
	for tile in raw:
		if not (tile is int or tile is float) or int(tile)<0 or int(tile)>=TILES.size():return
	for i in tiles.size():
		if i%WIDTH not in [0,WIDTH-1]:tiles[i]=int(raw[i])

func _load_saved()->void:
	if started:return
	_load_layout()
	board.queue_redraw()
	status.text="读取已保存棋盘" if FileAccess.file_exists(layout_path) else "没有已保存棋盘"
