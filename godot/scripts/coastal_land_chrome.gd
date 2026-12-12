extends RefCounted
## Apply the shore palette on a map switch, never per simulation tick.
## Shared map buttons regain their own theme when the sea comes forward.
const PAPER:=Color("f6f0dd")
const BRASS:=Color("efc781")
const DEPTH:=Color("0c282f")
const STYLES:=["normal","hover","pressed","focus","disabled","hover_pressed"]
const COLORS:=["font_color","font_focus_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_disabled_color"]
var active:=false
var backing:ColorRect
var bottom:ColorRect
var original_tray:StyleBox
var previous:Dictionary={}

func display(ui:Control,land:bool)->void:
	if active==land:return
	active=land
	var tray:PanelContainer=ui.get_node("Tray")
	if not land:
		backing.hide()
		bottom.hide()
		tray.add_theme_stylebox_override("panel",original_tray)
		for button in previous:
			if not is_instance_valid(button):continue
			var original:Dictionary=previous[button]
			for style_name:String in STYLES:
				if original.has(style_name):button.add_theme_stylebox_override(style_name,original[style_name])
				else:button.remove_theme_stylebox_override(style_name)
			for color_key:String in COLORS:
				if original.has(color_key):button.add_theme_color_override(color_key,original[color_key])
				else:button.remove_theme_color_override(color_key)
		previous.clear()
		return
	var top:Control=ui.get_node("Top")
	if not is_instance_valid(backing):
		backing=ColorRect.new()
		backing.name="LandStatusShade"
		backing.color=Color("081e28ed")
		backing.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.add_child(backing)
		ui.move_child(backing,top.get_index())
		backing.anchor_right=1
		backing.anchor_bottom=.114
		bottom=ColorRect.new()
		bottom.name="CompanyTrayShade"
		bottom.color=Color("091e27")
		bottom.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ui.add_child(bottom)
		ui.move_child(bottom,tray.get_index())
		bottom.anchor_right=1
		bottom.anchor_top=.79
		bottom.anchor_bottom=1
		top.get_node("Title").add_theme_color_override("font_color",BRASS)
		top.get_node("Clock").add_theme_color_override("font_color",PAPER)
		top.get_node("Status").add_theme_color_override("font_color",Color("cae0d9"))
		top.get_node("Status").text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	backing.show()
	bottom.show()
	original_tray=tray.get_theme_stylebox("panel")
	var paper:=StyleBoxFlat.new()
	paper.bg_color=Color("091e27")
	paper.set_content_margin_all(0)
	tray.add_theme_stylebox_override("panel",paper)
	for button:Button in top.find_children("*","Button",true,false):_style(button)
	for path in ["BoxSelect","FocusMap","FacilityGallery","CarrierMapSwitch","CarrierCommandDesk"]:
		var button:Button=ui.get_node_or_null(path)
		if button!=null:_style(button)

func _style(button:Button)->void:
	var original:Dictionary={}
	for key:String in STYLES:
		if button.has_theme_stylebox_override(key):original[key]=button.get_theme_stylebox(key)
		var style:=StyleBoxFlat.new()
		style.set_corner_radius_all(4)
		style.bg_color=BRASS if key in ["pressed","hover_pressed"] else Color("21535a") if key=="hover" else Color("12333b")
		style.set_border_width_all(1)
		style.border_color=Color("527578")
		if key=="focus":
			style.bg_color=Color.TRANSPARENT
			style.border_color=PAPER
			style.set_border_width_all(2)
		button.add_theme_stylebox_override(key,style)
	for key:String in COLORS:
		if button.has_theme_color_override(key):original[key]=button.get_theme_color(key)
		var color:=DEPTH if key.contains("pressed") else Color("90aaa7") if key=="font_disabled_color" else PAPER
		button.add_theme_color_override(key,color)
	previous[button]=original
