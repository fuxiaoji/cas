extends HBoxContainer
## Present only what the selected company already exposes. A receipt is a UI
## event, never a promise that the destination has been reached.
const COMPANY := Color("97dfcd")
const VEHICLE := Color("f1ce87")
const NORMAL := Color("e1ebe5")
const CAUTION := Color("ffb097")
var subject:=Label.new()
var line:=Label.new()
var detail:=Button.new()
var timer:=Timer.new()
var current_key:=""
var guide:=""
var profile:=""
var receipt:=""
var receipt_color:=NORMAL
var pending:=false

func _ready()->void:
	name="SelectionReadout"
	add_theme_constant_override("separation",14)
	subject.name="Subject"
	subject.add_theme_font_size_override("font_size",21)
	subject.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(subject)
	line.name="NextStep"
	line.mouse_filter=Control.MOUSE_FILTER_PASS
	line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_theme_font_size_override("font_size",19)
	add_child(line)
	detail.name="Details"
	detail.toggle_mode=true
	detail.custom_minimum_size=Vector2(89,34)
	detail.flat=true
	detail.add_theme_font_size_override("font_size",19)
	for key in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		detail.add_theme_color_override(key,COMPANY)
	detail.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	detail.toggled.connect(_toggle)
	add_child(detail)
	timer.one_shot=true
	timer.ignore_time_scale=true
	timer.timeout.connect(_clear_receipt)
	add_child(timer)
	_toggle(false)

func _toggle(expanded:bool)->void:
	timer.stop()
	receipt=""
	detail.text="‹ 提示" if expanded else "详情 ›"
	_present()

func update_selection(group:Dictionary,vehicle:Dictionary,selected:bool,actor_name:String,equipment:String,mode:String,replay:bool)->void:
	var key:=str(group.id)+"/"+str(vehicle.get("id",0) if selected else 0)
	if key!=current_key:
		current_key=key
		detail.set_pressed_no_signal(false)
		detail.text="详情 ›"
		timer.stop()
		receipt=""
		subject.add_theme_color_override("font_color",VEHICLE if selected else COMPANY)
	var company:String=group.get("company_name","")
	var ordinal:=company.get_slice(" · ",1) if company.contains(" · ") else ""
	var callsign:String=group.get("name",group.id)
	var scope:=("独立 · "+actor_name) if selected else actor_name
	subject.text=callsign+("  "+ordinal if not ordinal.is_empty() else "")+"   /   "+scope
	subject.tooltip_text=company
	profile=company if not company.is_empty() else str(group.id)
	if selected:
		var seats:=int(vehicle.get("capacity",0))
		if seats>0:profile+=" · 乘员 %d/%d"%[vehicle.get("passenger_ids",[]).size(),seats]
		profile+=equipment
	elif group.has("personnel_count"):
		profile+=" · 编制 %d 具"%int(group.personnel_count)
	if mode!="" and not pending:
		timer.stop()
		receipt=""
		detail.set_pressed_no_signal(false)
		detail.text="详情 ›"
	pending=not mode.is_empty()
	if replay:guide="正在回放"
	elif pending:guide="已选「%s」   点地图确认，或按 Esc 取消"%mode
	elif selected:guide="只移动这台载具，点「移动」选地点"
	else:guide="点「移动」再点地面，也可以直接拖动"
	_present()

func on_interaction(kind:String,data:Dictionary)->void:
	if not is_visible_in_tree():return
	if kind=="drag_rejected":
		receipt="未下令   "+str(data.get("reason","请重新选择地点"))
		receipt_color=CAUTION
	elif kind=="command_cancelled":
		receipt="已取消   可以重新选择操作"
		receipt_color=NORMAL
	elif data.get("accepted",false) and (kind=="unit_ordered" or kind.begins_with("vehicle_") or kind in ["ability_ordered","withdraw_ordered"]):
		receipt="移动指令已接收" if data.get("command",{}).get("action")=="move" else "指令已接收"
		receipt_color=COMPANY
	else:return
	timer.start(2.5)
	_present()

func _clear_receipt()->void:
	receipt=""
	_present()

func _present()->void:
	var text:=profile if detail.button_pressed else guide
	if not receipt.is_empty():text=receipt
	if line.text==text:return
	line.text=text
	line.tooltip_text=text
	line.add_theme_color_override("font_color",receipt_color if not receipt.is_empty() else NORMAL)
