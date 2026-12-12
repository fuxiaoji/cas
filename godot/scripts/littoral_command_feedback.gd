extends Control
## A short acknowledgement projected from an already validated map coordinate.

const LIFETIME := 0.85
const ACCEPTED := Color("b5f0da")
const REJECTED := Color("ffb196")
const OUTLINE := Color("10212a")

var projector: Callable
var world_point := Vector2.INF
var accepted := true
var elapsed := 0.0
var animate := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func show_receipt(point: Vector2, success: bool, animated: bool) -> void:
	world_point = point
	accepted = success
	animate = animated
	elapsed = 0.0
	set_process(true)
	queue_redraw()

func clear_receipt() -> void:
	world_point = Vector2.INF
	set_process(false)
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= LIFETIME:
		clear_receipt()
		return
	queue_redraw()

func _draw() -> void:
	if not world_point.is_finite() or not projector.is_valid():
		return
	var center: Vector2 = projector.call(world_point)
	if not Rect2(Vector2.ZERO, size).has_point(center):
		return
	var alpha := 1.0 - smoothstep(0.48, LIFETIME, elapsed)
	var radius := lerpf(13.0, 23.0, ease(clampf(elapsed / 0.27, 0.0, 1.0), 0.3)) if animate else 16.0
	var color := Color(ACCEPTED if accepted else REJECTED, alpha)
	var outline := Color(OUTLINE, alpha * 0.94)
	draw_circle(center, 10.0, outline, true, -1.0, true)
	draw_arc(center, radius, 0.0, TAU, 32, outline, 5.0, true)
	draw_arc(center, radius, 0.0, TAU, 32, color, 2.5, true)
	if accepted:
		draw_polyline(PackedVector2Array([center + Vector2(-5, 0), center + Vector2(-1, 4), center + Vector2(6, -4)]), color, 2.5, true)
	else:
		draw_line(center + Vector2(-4, -4), center + Vector2(4, 4), color, 2.5, true)
		draw_line(center + Vector2(-4, 4), center + Vector2(4, -4), color, 2.5, true)
