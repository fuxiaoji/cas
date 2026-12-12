extends PanelContainer
## Small draggable command, sharing the same pointer lifecycle as company cards.
signal armed(payload:Dictionary,point:Vector2,pointer:int)
signal activated(payload:Dictionary)
var payload:Dictionary={}
var caption:Label
var detail:Label
var skin:StyleBoxFlat
var keyboard_enabled:=false
func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_STOP;focus_mode=Control.FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	custom_minimum_size=Vector2(104,54)
	skin=StyleBoxFlat.new();skin.bg_color=Color("173f49");skin.border_color=Color("577b7b");skin.set_border_width_all(1);skin.set_corner_radius_all(7)
	skin.content_margin_left=6;skin.content_margin_right=6;skin.content_margin_top=2;skin.content_margin_bottom=2;skin.set_corner_radius_all(4);add_theme_stylebox_override("panel",skin)
	var stack:=VBoxContainer.new();stack.mouse_filter=Control.MOUSE_FILTER_IGNORE;stack.add_theme_constant_override("separation",0);add_child(stack)
	caption=Label.new();caption.mouse_filter=Control.MOUSE_FILTER_IGNORE;caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;caption.add_theme_font_size_override("font_size",20);caption.add_theme_color_override("font_color",Color("f2efd9"));stack.add_child(caption)
	detail=Label.new();detail.mouse_filter=Control.MOUSE_FILTER_IGNORE;detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;detail.add_theme_font_size_override("font_size",15);detail.add_theme_color_override("font_color",Color("bdd3ca"));stack.add_child(detail)
func configure(value:Dictionary,title:String,subtitle:String,available:bool=true)->void:
	keyboard_enabled=available
	payload=value;caption.text=title;detail.text=subtitle;tooltip_text=str(value.get("reason",subtitle))
	modulate=Color.WHITE if available else Color(.67,.73,.73)
	var selected:bool=value.get("selected",false)
	var scope:bool=value.get("context","") in ["select_vehicle","select_body"]
	var tint:=Color("97dfcd") if value.get("context","")=="select_body" else Color("efcf8b")
	skin.border_color=tint if selected else Color("779a98") if scope else Color("39555d")
	skin.bg_color=tint if selected else Color("22444d") if scope else Color("152f39")
	caption.add_theme_color_override("font_color",Color("10232d") if selected else Color("f2efd9"))
	detail.add_theme_color_override("font_color",Color("233e43") if selected else Color("b9d1cb"))
func _gui_input(event:InputEvent)->void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:armed.emit(payload,get_global_transform()*event.position,-1);accept_event()
	elif event is InputEventScreenTouch and event.pressed:armed.emit(payload,get_global_transform()*event.position,event.index);accept_event()
	elif event.is_action_pressed("ui_accept") and keyboard_enabled:
		accept_event()
		activated.emit(payload)
func _draw()->void:
	if has_focus():draw_rect(Rect2(Vector2(3,3),size-Vector2(6,6)),Color("fff1c8"),false,2)
