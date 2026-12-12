extends RefCounted
## One projected surface treatment for both tactical views. Does not move hit targets.
static func draw_wake(layer: CanvasItem, at: Vector2, course: Vector2, radius: float, moving: bool, clock: float) -> void:
	var edge := PackedVector2Array()
	for i in 25:
		var a := TAU*i/24.
		edge.append(at+Vector2(cos(a),sin(a)*.46)*radius)
	layer.draw_colored_polygon(edge,Color("0b3f5360"))
	layer.draw_polyline(edge,Color("dbfffcad"),1.4,true)
	if not moving: return
	var side := course.orthogonal()
	for j in 3:
		var t := fposmod(clock*1.25+j/3.,1.)
		var tip := at-course*radius*(.2+1.55*t)
		var left := tip+(-course*.42+side*(.77+t*.38))*radius
		var right := tip+(-course*.42-side*(.77+t*.38))*radius
		layer.draw_polyline(PackedVector2Array([left,tip,right]),Color(.91,1.,.95,(1.-t)*.68),1.9,true)
