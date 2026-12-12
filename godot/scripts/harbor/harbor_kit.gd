extends RefCounted
## The port's visual vocabulary. None of these functions accept an account.
const Design = preload("res://scripts/ui_design.gd")
const INK := Color("12333b")
const SEA := Color("14565b")
const DEPTH := Color("0c282f")
const MILK := Color("f6f0dd")
const FOAM := Color("fffbef")
const BRASS := Color("efc781")
const QUIET := Color("b4d0ca")
const PENCIL := Color("4d6462")
const VERMILION := Color("9a412b")
const RULE := Color("c4c8b9")
static var title_font: FontVariation

static func face() -> Font:
	if title_font == null:
		title_font = FontVariation.new()
		title_font.base_font = load("res://assets/fonts/NotoSerifSC.ttf") if ResourceLoader.exists("res://assets/fonts/NotoSerifSC.ttf") else SystemFont.new()
		title_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 650.0}
		title_font.spacing_glyph = 1
	return title_font

static func frame(fill: Color, x_pad: int = 0, y_pad: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.content_margin_left = x_pad
	box.content_margin_right = x_pad
	box.content_margin_top = y_pad
	box.content_margin_bottom = y_pad
	return box

static func surface(fill: Color, x_pad: int, y_pad: int, rule: Color = Color.TRANSPARENT) -> PanelContainer:
	var sheet := PanelContainer.new()
	var box := frame(fill, x_pad, y_pad)
	if rule.a > 0.0:
		box.border_width_bottom = 1
		box.border_color = rule
	sheet.add_theme_stylebox_override("panel", box)
	return sheet

static func label(value: String, size: int, color: Color, weight: int = 400, serif: bool = false) -> Label:
	var item := Label.new()
	item.text = value
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_font_override("font", face() if serif else Design.font(weight))
	item.add_theme_color_override("font_color", color)
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return item

static func mark(key: String, tint: Color, side: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = Design.icon_texture(key)
	icon.modulate = tint
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(side, side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return icon

static func style(button: Button, kind: String, size: int = 21, inset: int = 14) -> void:
	var light := kind in ["tab", "current", "paper"]
	var fill := Color.TRANSPARENT
	var ink := INK if light else FOAM
	match kind:
		"primary":
			fill = BRASS
			ink = DEPTH
		"stamp":
			fill = SEA
		"danger":
			fill = VERMILION
		"sea":
			fill = Color("19454c")
		"current":
			ink = VERMILION
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_override("font", Design.font(600 if kind in ["current", "primary"] else 500))
	button.add_theme_font_size_override("font_size", size)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var color := fill
		if state in ["hover", "pressed", "hover_pressed"]:
			if fill.a > 0:
				color = fill.lightened(0.12) if state == "hover" else fill.darkened(0.12)
			else:
				color = Color("17383d14") if light else Color("fffbef22")
		if state == "disabled":
			color = Color("dce0d4")
		var box := frame(color, inset, 0)
		if kind in ["current", "tab", "paper"]:
			box.border_width_bottom = 4 if kind == "current" else 1
			box.border_color = VERMILION if kind == "current" else RULE
		if state == "focus":
			box.bg_color = Color.TRANSPARENT
			box.set_border_width_all(3)
			box.border_color = VERMILION if light or kind == "primary" else BRASS
		button.add_theme_stylebox_override(state, box)
		var text_key := "font_color" if state == "normal" else "font_" + state + "_color"
		button.add_theme_color_override(text_key, PENCIL if state == "disabled" else ink)

static func button(text: String, action: Callable, kind: String, width: int = 118) -> Button:
	var item := Button.new()
	item.text = text
	item.custom_minimum_size = Vector2(width, 56)
	style(item, kind)
	item.pressed.connect(action)
	return item
