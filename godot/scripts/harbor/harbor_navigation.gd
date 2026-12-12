extends RefCounted
## Presentation only. Preserve the public page node paths used by the tutorials.
const Kit = preload("res://scripts/harbor/harbor_kit.gd")

static func _link(app, title: String, x: int, width: int, route: String) -> Button:
	var button: Button = app.button(app.page, title, x, 14, width, 64, app.show_page.bind(route))
	Kit.style(button, "quiet", 21, 5)
	return button

static func mount(app) -> void:
	var page: Control = app.page
	app.panel(page, 0, 0, 1600, 92, Color("0a272fe8"))
	app.icon(page, "compass", 38, 28, 36, 36, Kit.BRASS)
	var nameplate: Label = app.label(page, "归航协议", 88, 15, 172, 60, 29, Kit.FOAM)
	nameplate.add_theme_font_override("font", Kit.face())
	_link(app, "指挥官 Lv.%d" % int(app.economy.player_profile().level), 248, 194, "player")
	var island := _link(app, "返航灯岛", 454, 152, "home")
	island.name = "HomeIslandEntry"
	island.tooltip_text = "进入家园建设与驻防"
	var port := _link(app, "港务中心", 616, 158, "first_five_port")
	Kit.style(port, "quiet", 21)
	port.name = "FirstFivePortEntry"
	port.tooltip_text = "租一条艇，给灯塔送信，或签收已到港的货物"
	preload("res://scripts/harbor/battle_entry.gd").shortcuts(app)
	var wallet: Dictionary = app.economy.wallet()
	var slots := [["origins","recruit","元词"], ["credits","coin","银币"], ["stamina","heart","体力"]]
	for i in slots.size():
		var slot: Array = slots[i]
		var x := 818 + 154 * i
		var value: String = app._compact_amount(int(wallet.get(slot[0], 0)))
		if slot[0] == "stamina":
			value += "/%d" % int(wallet.get("stamina_max", 120))
		app.icon(page, slot[1], x, 33, 26, 26, Kit.BRASS)
		var amount: Label = app.label(page, value, x + 36, 16, 116, 58, 21, Kit.FOAM)
		amount.tooltip_text = slot[2]
		amount.mouse_filter = Control.MOUSE_FILTER_PASS
	_link(app, "活动", 1294, 82, "activity")
	var mail := _link(app, "", 1390, 76, "mail")
	mail.tooltip_text = "邮件"
	app.icon(page, "mail", 1412, 31, 31, 31, Kit.FOAM)
	var settings := _link(app, "", 1484, 80, "settings")
	settings.tooltip_text = "设置"
	app.icon(page, "gear", 1508, 30, 32, 32, Kit.FOAM)

static func dress(scene: Control) -> void:
	# Make the right hand routes read as a single sailing book over the moving backdrop.
	var sail: Button = scene.get_node("Sail")
	Kit.style(sail, "sea", 35, 28)
	sail.add_theme_font_override("font", Kit.face())
	var sail_icon: TextureRect = scene.get_node("SailIcon")
	sail_icon.modulate = Kit.BRASS
	for key: String in ["ArenaEntry", "Story", "Campaign"]:
		var button: Button = scene.get_node(key)
		Kit.style(button, "sea", 26, 73)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var glyph: TextureRect = scene.get_node("ArenaIcon" if key == "ArenaEntry" else key + "Icon")
		glyph.modulate = Kit.BRASS
	Kit.style(scene.get_node("Adjust"), "sea", 18)
	for id: String in ["Archive", "Service"]:
		Kit.style(scene.get_node(id), "quiet", 21)
	scene.get_node("SecretaryName").add_theme_font_override("font", Kit.face())
	for label: String in ["SecretaryName","SecretaryTag"]:
		var item: Label = scene.get_node(label)
		item.add_theme_color_override("font_shadow_color", Kit.DEPTH)
		item.add_theme_constant_override("shadow_offset_y", 2)
		item.add_theme_constant_override("shadow_outline_size", 3)
	sail.grab_focus()
