extends SceneTree
## Standalone chapter for source-only checkouts. No native simulation library,
## sign-in, production profile or private art is required by this entry.
const Chapter = preload("res://scripts/forks/chapter.gd")
class Preview extends Control:
	const Kit = preload("res://scripts/harbor/harbor_kit.gd")
	const Art = preload("res://scripts/character_art.gd")
	var economy := {"save_path":"user://five-channels-demo"}
	var modal: Control
	var cards := {}
	func close_modal() -> void:
		if is_instance_valid(modal): get_tree().quit()
	func notify(reply: Dictionary) -> void:
		push_error(reply.message)
	func place(item: Control, parent: Control, x: float, y: float, w: float, h: float) -> Control:
		parent.add_child(item)
		item.anchor_left = x/1600.
		item.anchor_top = y/900.
		item.anchor_right = (x+w)/1600.
		item.anchor_bottom = (y+h)/900.
		return item
	func panel(parent: Control,x: float,y: float,w: float,h: float,color: Color) -> Panel:
		var p := Panel.new()
		p.mouse_filter = MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel",Kit.frame(color))
		place(p,parent,x,y,w,h)
		return p
	func button(parent: Control,text: String,x: float,y: float,w: float,h: float,callback: Callable) -> Button:
		var b := Button.new()
		b.text = text
		b.pressed.connect(callback)
		place(b,parent,x,y,w,h)
		return b
	func label(parent: Control,text: String,x: float,y: float,w: float,h: float,px: int,ink: Color) -> Label:
		var l := Kit.label(text,px,ink)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if h > 80: l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		place(l,parent,x,y,w,h)
		return l
	func picture(parent: Control,path: String,x: float,y: float,w: float,h: float,cover := false) -> TextureRect:
		var image := TextureRect.new()
		image.texture = Art.texture(path)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.mouse_filter = MOUSE_FILTER_IGNORE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		place(image,parent,x,y,w,h)
		return image

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var host := Preview.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ships.json"))
	for row in catalogue.ships:
		if row.id in Chapter.World.FLEET: host.cards[row.id] = row
	var review := "--check-chapter" in OS.get_cmdline_user_args()
	if review:
		root.position = Vector2i(5100,5100)
		host.economy.save_path = OS.get_temp_dir().path_join("delta-demo-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	Chapter.present(host)
	if not review: return
	await process_frame
	var layer = host.modal
	layer._picker()
	await process_frame
	layer._dismiss()
	layer._secondary()
	for i in 360:
		layer._process(.25)
		if layer.game.done(): break
	layer._logbook()
	await process_frame
	print("DELTA SOURCE ",layer.game.phase," / ",layer.game.rescued)
	quit(0 if layer.game.phase=="won" else 1)
