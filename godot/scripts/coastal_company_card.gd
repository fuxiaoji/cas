extends "res://scripts/littoral_drag_card.gd"
## Each card keeps the original drag payload. Only the first card in a run
## repeats the full formation mark. Every sibling retains its own name and ID.
signal activated(selection:Dictionary)
const MINT:=Color("94decd")
const GOLD:=Color("f4d28c")
const PAPER:=Color("f1f0df")
var frame:=Control.new()
var count:Label
var divider:=ColorRect.new()
var lead:=false
var badge_key:=""
var appearance_key:=""

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	focus_mode=Control.FOCUS_ALL
	focus_entered.connect(_update_focus)
	focus_exited.connect(_update_focus)
	panel_style=StyleBoxFlat.new()
	panel_style.set_corner_radius_all(4)
	panel_style.set_content_margin_all(0)
	add_theme_stylebox_override("panel",panel_style)
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	portrait=TextureRect.new()
	portrait.name="Portrait"
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_place(portrait,5,3,58,57)
	type_badge=TypeToken.new()
	type_badge.name="UnitType"
	_place(type_badge,-53,3,-8,37,1,1)
	title_label=_label("Title",22)
	designation_label=_label("Designation",16)
	company_label=_label("Company",25)
	count=_label("Count",17)
	status=_label("State",17)
	_place(divider,10,60,-10,61,0,1)
	_place(company_label,12,61,82,100)
	_place(count,76,63,-10,100,0,1)
	count.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_place(status,12,101,-9,134,0,1)

func _place(item:Control,left:int,top:int,right:int,bottom:int,from_edge:float=0,to_edge:float=0)->void:
	frame.add_child(item)
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	item.anchor_left=from_edge
	item.anchor_right=to_edge
	item.offset_left=left
	item.offset_top=top
	item.offset_right=right
	item.offset_bottom=bottom

func _label(key:String,point_size:int)->Label:
	var label:=Label.new()
	label.name=key
	label.add_theme_font_size_override("font_size",point_size)
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return label

func configure(value:Dictionary,text:String,allowed:bool=true)->void:
	payload=value
	enabled=allowed
	var selected:=bool(value.get("selected",false))
	var detached:bool=value.kind=="vehicle"
	var first:bool=bool(value.get("company_lead",false)) or detached
	if title_label.get_parent()==null:
		lead=first
		_place(title_label,64 if lead else 12,1 if lead else 8,-52 if lead else -54,32 if lead else 51,0,1)
		_place(designation_label,62,31,-6,58,0,1)
		if not lead:
			type_badge.offset_top=11
			type_badge.offset_bottom=45
		portrait.visible=lead
		designation_label.visible=lead
	if first!=lead:
		lead=first
		portrait.visible=lead
		designation_label.visible=lead
		title_label.offset_left=64 if lead else 12
		title_label.offset_top=1 if lead else 8
		title_label.offset_bottom=32 if lead else 51
		type_badge.offset_top=3 if lead else 11
		type_badge.offset_bottom=37 if lead else 45
	custom_minimum_size=Vector2(210 if lead else 138,140)
	portrait.texture=value.get("texture") if lead else null
	title_label.text=str(value.name).get_slice(" · ",0)
	designation_label.text=str(value.get("designation",""))
	company_label.text=str(value.company_ordinal)
	count.text="独立" if detached else "%d具"%int(value.get("personnel_count",0))
	status.text=text
	var role:String=value.get("role","infantry")
	var token:=role+"|"+str(value.get("formation_echelon",""))+"|"+str(selected)
	if badge_key!=token:
		badge_key=token
		var formation:Dictionary=FormationMark.resolve(value)
		type_badge.configure(role,"friendly",selected,str(formation.echelon))
	tooltip_text="%s · %s\n%s · %s\n%s"%[value.name,value.company_name,TypeToken.role_name(role),value.company_caption,text]
	var key:=str([lead,selected,allowed,detached])
	if key==appearance_key:return
	appearance_key=key
	var accent:=GOLD if detached else MINT
	panel_style.bg_color=Color("29484c") if selected else Color("173541") if lead else Color("102936")
	panel_style.border_color=GOLD if selected else Color("466365") if lead else Color("254654")
	panel_style.set_border_width_all(2 if selected else 1)
	panel_style.border_width_left=5 if lead else 2 if selected else 1
	divider.color=Color("78978a") if selected else Color("34545d")
	title_label.add_theme_color_override("font_color",PAPER)
	designation_label.add_theme_color_override("font_color",Color("b3c9c7"))
	company_label.add_theme_color_override("font_color",GOLD if selected else accent)
	count.add_theme_color_override("font_color",Color("b8d0ca"))
	status.add_theme_color_override("font_color",PAPER if selected else Color("c4d9d4"))
	modulate=Color.WHITE if allowed else Color(.78,.82,.85)

func _update_focus()->void:
	if has_focus():
		var scroll:=get_parent().get_parent() as ScrollContainer
		if scroll!=null:scroll.ensure_control_visible(self)
	queue_redraw()

func _draw()->void:
	if has_focus():draw_rect(Rect2(Vector2(4,4),size-Vector2(8,8)),Color("f3d795"),false,1)

func _gui_input(event:InputEvent)->void:
	if enabled and event.is_action_pressed("ui_accept"):
		accept_event()
		activated.emit(payload)
		return
	super._gui_input(event)
