extends PanelContainer
## Read-only pocket guide. It never advances the story, opens a tab, or calls execute.
const Kit = preload("res://scripts/harbor/harbor_kit.gd")
const STEPS := [
	["租一条船", "打开右侧「港务工单」，在「租用港务运输艇」一行点「租船」。租金写在这一行，付一次就能连续接几趟。\n\n已经有船了？直接看下一步。"],
	["先给灯塔送信", "在「给灯塔送一袋邮件」旁点「出港」。先看这一行的油、粮和工时，物资不够时会写明缺项。\n\n这趟今天送过了，就选另一份可接的委托。"],
	["等船靠岸", "倒计时在左下角。船会自己回来，不用操舵。你可以先去别的页面，再回港务中心。\n\n找不到运单时，点「查看工单」就会定位到它。"],
	["核对后签收", "船到港后，点「签收」。看下方航海账和上方库存，核对这次收到的东西。\n\n到港只表示船回来了，签收才会入库。"],
	["还船，或再跑一趟", "想继续就选下一份委托。想还船，先看左下的船况，有损耗就点「整修」，再点「还船」。\n\n随时能重看这本手册，翻页不会花掉物资。"]
]
var index := 0
var heading: Label
var copy: Label
var prev: Button
var next: Button
var opener: Button

func build(open_button: Button) -> void:
	opener = open_button
	name = "FirstDeliveryGuide"
	add_theme_stylebox_override("panel", Kit.frame(Kit.INK, 26, 16))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	add_child(stack)
	heading = Kit.label("", 27, Kit.BRASS, 600, true)
	stack.add_child(heading)
	copy = Kit.label("", 21, Kit.FOAM)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(copy)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	stack.add_child(buttons)
	prev = Kit.button("上一步", _back, "sea")
	next = Kit.button("下一步", _forward, "primary")
	var close := Kit.button("合上手册", dismiss, "quiet")
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(prev)
	buttons.add_child(close)
	buttons.add_child(next)
	hide()

func open_for(target: String) -> void:
	var stage := target.get_slice("/", 0)
	index = int({"sail":1, "deliver":2, "repair":4, "return":4}.get(stage, 0))
	show()
	_render()
	next.grab_focus()

func _back() -> void:
	index = maxi(index - 1, 0)
	_render()
	if prev.disabled:
		next.grab_focus()

func _forward() -> void:
	if index == STEPS.size() - 1:
		dismiss()
	else:
		index += 1
		_render()

func _render() -> void:
	heading.text = "%02d / %02d     %s" % [index + 1, STEPS.size(), STEPS[index][0]]
	copy.text = STEPS[index][1]
	prev.disabled = index == 0
	next.text = "合上" if index == STEPS.size() - 1 else "下一步"

func dismiss() -> void:
	hide()
	opener.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()
