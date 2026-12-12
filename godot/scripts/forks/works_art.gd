extends RefCounted
## Hand-built, flat-shaded miniatures. Bake each silhouette once, then share
## one mesh with one vertex-colour material across the map and the catalogue.
const INK := Color("183548")
const SLATE := Color("35566b")
const SEA := Color("217e87")
const JADE := Color("41c8b5")
const FOAM := Color("adfff0")
const MILK := Color("fff0cb")
const RED := Color("d44a38")
const RUST := Color("972e26")
const WOOD := Color("aa6741")
const DARK := Color("633d30")
const OCHRE := Color("e79330")
const GOLD := Color("ffd166")
const LAMP := Color("fffba1")
static var _library := {}
var _tool := SurfaceTool.new()

static func instance(kind: String, level: int) -> Node3D:
	var key := "%s_%d"%[kind, level]
	if not _library.has(key):
		var maker := new()
		_library[key] = maker._bake(kind, level)
	var item := MeshInstance3D.new()
	item.name = "Works_" + (key if level > 0 else "empty")
	item.mesh = _library[key]
	return item

func _bake(kind: String, level: int) -> ArrayMesh:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(0., 1.6, 12., 11.6, SLATE, 12)
	_band(1.6, 2., 11.65, 11.5, MILK, 12)
	_band(2., 2.4, 11.5, 11.25, WOOD if level else SEA, 12)
	if level > 0:
		for i in 8:
			var p := _radial(i * TAU / 8., 10.4, 0.)
			_band(.85, 3., .86, .78, DARK, 6, p)
			_band(3., 3.4, .82, .82, GOLD, 6, p)
	match kind:
		"ward": _light(level)
		"heal": _spring(level)
		"supply": _mill(level)
		_:
			_box(Vector3(0,2.6,0), Vector3(13,.42,3.5), GOLD)
			_box(Vector3(0,2.65,0), Vector3(3.5,.5,13), GOLD)
			for i in 4:
				var p := _radial((i+.5)*PI*.5, 10., 0.)
				_band(2., 4.8, .74, .62, INK, 6, p)
				_band(4.8, 5.7, .7, .64, LAMP, 6, p)
			_flag(Vector3(-7.,2.4,-5.), 11., SEA)
	_tool.index()
	var mesh := _tool.commit()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .89
	mesh.surface_set_material(0, paint)
	return mesh

func _light(level: int) -> void:
	var deck := 20. + (level - 1) * 4.
	_band(2.4, 4., 7.8, 7.2, INK)
	for i in 4:
		var y := 4. + (deck - 4.) * i / 4.
		_band(y, y + (deck - 4.)/4., 6.65-i*.58, 6.07-i*.58, MILK if i%2 == 0 else RED)
	_box(Vector3(0,5.3,6.17), Vector3(2.6,5.8,.8), SEA)
	_box(Vector3(0,8.45,6.17), Vector3(3.5,.5,1.6), INK)
	for i in level:
		_box(Vector3(0,10.5+4.*i,5.65-i*.48), Vector3(1.3,1.7,.7), INK)
	_band(deck, deck+1.5, 4.6, 7.5, INK)
	_band(deck+1.5, deck+2., 7.6, 7.6, GOLD)
	_band(deck+2., deck+7.5, 4.05, 4.05, LAMP, 8)
	for i in 8:
		_band(deck+2., deck+7.5, .32, .32, INK, 5, _radial(i*TAU/8.,4.,0.))
	_band(deck+7.5, deck+8.1, 5.5, 5.5, RUST)
	_band(deck+8.1, deck+11.4, 5.5, .82, RED)
	_band(deck+11.4, deck+12.9, .85, .32, GOLD, 6)
	if level >= 2:
		for i in 12:
			var a := _radial(i*TAU/12., 7., deck+3.8)
			_rod(a, a-Vector3.UP*2., .35, INK)
			_rod(a, _radial((i+1)*TAU/12.,7.,deck+3.8), .37, MILK)
	if level == 3:
		for x in [-8.,8.]:
			_band(2.4, 10., 2.3, 1.6, RED, 8, Vector3(x,0,0))
			_band(10., 12.8, 1.75, 1.75, LAMP, 8, Vector3(x,0,0))
			_band(12.8, 14.6, 2.4, .25, INK, 8, Vector3(x,0,0))
		_flag(Vector3(0,deck+11.,0), 6., RED)

func _spring(level: int) -> void:
	var rim := 12. + 2.*(level-1)
	_band(2.4, 4., 8., 8., SEA)
	_band(4., 5., 8.5, 8.5, GOLD)
	_band(5., rim-3., 6., 4., MILK)
	_band(rim-3., rim, 4.5, 10., SEA)
	_band(rim, rim+.7, 10., 10., GOLD)
	_band(rim+.7, rim+.9, 9.2, 9.2, FOAM)
	for i in 8:
		var a := i*TAU/8.
		var start := _radial(a, 6.6, rim+.9)
		var tip := _radial(a, 10., rim+5.3)
		var l := _radial(a-.34, 8.8, rim+2.7)
		var r := _radial(a+.34, 8.8, rim+2.7)
		_gem(start, tip, l, r, _radial(a, 8.3, rim+3.), JADE)
	var crown := rim + 12.
	for i in level:
		var a := -.35 + i*PI/3.
		for side in [-1., 1.]:
			var p := _radial(a, 5.*side, rim+.8)
			var middle := _radial(a, (10.+i)*side, crown)
			var top := Vector3(0,crown+7.+i*.9,0)
			_rod(p, middle, .98, SEA if i == 0 else GOLD)
			_rod(middle, top, .98, GOLD)
			_band(crown-.95, crown+.95, 1.25, .95, FOAM, 6, Vector3(middle.x,0,middle.z))
	_band(crown-7., crown, .15, 4.2, JADE, 6)
	_band(crown, crown+5., 4.2, .1, FOAM, 6)
	if level == 3:
		_band(crown+8., crown+10., .15, 2.3, GOLD, 6)
		_band(crown+10., crown+14., 2.3, .1, LAMP, 6)

func _mill(level: int) -> void:
	var attic := 12. + (level-1)*2.
	_box(Vector3(0,(attic+2.4)*.5,0), Vector3(14.,attic-2.4,12.), MILK)
	for x in [-6.7,6.7]:
		for z in [-5.7,5.7]:
			_box(Vector3(x,(attic+2.4)*.5,z), Vector3(1.1,attic-2.3,1.1), DARK)
	_box(Vector3(0,5.7,6.1), Vector3(5.6,6.7,.55), WOOD)
	for i in [-1,1]:
		_rod(Vector3(-2.4,5.7+i*2.7,6.5),Vector3(2.4,5.7-i*2.7,6.5),.5,DARK)
		_box(Vector3(i*4.6,attic-2.6,6.1), Vector3(1.9,2.4,.4), SEA)
	_box(Vector3(0,attic,0), Vector3(17.,.8,14.8), INK)
	_band(attic+.4, attic+6.1, 11.2, 2.9, OCHRE, 4, Vector3.ZERO, PI/4.)
	var hub := Vector3(0,attic+11.,3.)
	_band(attic+4.5, hub.y+2., 3.3, 2.4, RED, 8)
	_band(hub.y+2., hub.y+4., 3.7, .1, INK, 8)
	for i in 4:
		var a := .54+i*PI*.5
		var d := Vector3(cos(a), sin(a), 0.)
		var t := Vector3(-sin(a),cos(a),0.)
		var edge := hub + d*(10.8 + (level-1)*.65)
		_rod(hub, edge, .55, DARK)
		var far_tip := edge + t*3.
		var foot := hub+d*3.+t*1.25
		_face([hub+d*3.,edge,far_tip,foot], MILK, Vector3.BACK)
		_face([hub+d*3.,edge,far_tip,foot], MILK, Vector3.FORWARD)
		_rod(edge,far_tip,.44,RED)
		if level >= 2: _rod(foot,far_tip,.53,GOLD)
	_box(hub, Vector3(2.6,2.6,2.4), RED)
	for i in level:
		var p := Vector3(-6.+i*.35, 4.1 + i*3.3, 7.9)
		_box(p, Vector3(3.4,3.4,3.4), WOOD if i!=1 else RED)
		_box(p, Vector3(.6,3.5,3.5), GOLD)
	if level == 3: _flag(Vector3(7,attic,0), 10., RED)

func _flag(p: Vector3, height: float, cloth: Color) -> void:
	_band(p.y,p.y+height,.32,.29,DARK,6,Vector3(p.x,0,p.z))
	_box(p+Vector3(2.5,height-1.35,0), Vector3(5.,2.7,.3), cloth)
	_box(p+Vector3(1.,height-1.35,0), Vector3(.6,2.8,.38), MILK)

func _radial(a: float, r: float, y: float) -> Vector3:
	return Vector3(cos(a)*r, y, sin(a)*r)

func _band(y: float, top: float, radius: float, rim: float, tint: Color,
		n: int = 12, center := Vector3.ZERO, yaw := 0.) -> void:
	var cap := []
	for i in n:
		var a := yaw + i*TAU/n
		var b := yaw + (i+1)*TAU/n
		var c := center + _radial(a,rim,top)
		cap.append(c)
		_face([center+_radial(a,radius,y), center+_radial(b,radius,y),
			center+_radial(b,rim,top), c], tint, _radial((a+b)*.5,1.,0.))
	_face(cap,tint,Vector3.UP)

func _gem(start: Vector3, tip: Vector3, left: Vector3, right: Vector3, center: Vector3, tint: Color) -> void:
	var points := [start, left, tip, right]
	for i in 4:
		_face([points[i],points[(i+1)%4],center], tint, Vector3.UP)
		_face([points[i],points[(i+1)%4],center], SEA, Vector3.DOWN)

func _rod(a: Vector3, b: Vector3, width: float, tint: Color) -> void:
	var y := (b-a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z)<.95 else Vector3.UP).normalized()
	_box((a+b)*.5, Vector3(width,a.distance_to(b),width),tint,Basis(x,y,x.cross(y)))

func _box(p: Vector3, dims: Vector3, tint: Color, basis := Basis.IDENTITY) -> void:
	var axes := [basis.x*dims.x*.5,basis.y*dims.y*.5,basis.z*dims.z*.5]
	for i in 3:
		var u: Vector3 = axes[(i+1)%3]
		var v: Vector3 = axes[(i+2)%3]
		for signum in [-1.,1.]:
			var d: Vector3 = axes[i]*signum
			var mid := p+d
			_face([mid-u-v,mid-u+v,mid+u+v,mid+u-v],tint,d)

func _face(points: Array, tint: Color, outside: Vector3) -> void:
	var n: Vector3 = (points[2]-points[0]).cross(points[1]-points[0]).normalized()
	var flip := n.dot(outside) < 0.
	_tool.set_normal(-n if flip else n)
	_tool.set_color(tint)
	for i in range(1,points.size()-1):
		_tool.add_vertex(points[0])
		_tool.add_vertex(points[i+1] if flip else points[i])
		_tool.add_vertex(points[i] if flip else points[i+1])
