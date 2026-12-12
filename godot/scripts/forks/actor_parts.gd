extends RefCounted
## Small toy-scale rescue craft. The painted chassis is a single shared mesh.
const IVORY := Color("fff2cd")
const INK := Color("24374a")
const RUBBER := Color("152838")
const GLASS := Color("295674")
const SKY := Color("b7eee7")
const SIGNAL := Color("ff622e")
const GOLD := Color("ffc147")
const STEEL := Color("698789")
const X_AXLE := Vector3(0, 0, PI / 2)
const Z_AXLE := Vector3(PI / 2, 0, 0)
static var models: Dictionary = {}
var paint: Color
var surface := SurfaceTool.new()

func _piece(mesh: PrimitiveMesh, at: Vector3, color: Color, angles: Vector3) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var basis := Basis.from_euler(angles)
	for index: int in indices:
		surface.set_color(color)
		surface.set_normal(basis * normals[index])
		surface.add_vertex(at + basis * points[index])

func _box(at: Vector3, extent: Vector3, color: Color, angles := Vector3.ZERO) -> void:
	var block := BoxMesh.new()
	block.size = extent
	_piece(block, at, color, angles)

func _drum(at: Vector3, radius: float, length: float, color: Color, rotation := Vector3.ZERO, top := -1.) -> void:
	var drum := CylinderMesh.new()
	drum.radial_segments = 12
	drum.rings = 0
	drum.top_radius = radius if top < 0 else top
	drum.bottom_radius = radius
	drum.height = length
	_piece(drum, at, color, rotation)

func _ring(at: Vector3, radius: float, thickness: float, color: Color, rotation := Vector3.ZERO) -> void:
	var rim := TorusMesh.new()
	rim.rings = 20
	rim.ring_segments = 6
	rim.inner_radius = radius - thickness
	rim.outer_radius = radius + thickness
	_piece(rim, at, color, rotation)

func _finish() -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .82
	surface.set_material(material)
	surface.index()
	var result := surface.commit()
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return result

func model(kind: String, color: Color) -> Dictionary:
	if models.has(kind): return models[kind]
	paint = color
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var attachments := []
	var land := kind in ["aid0", "builder0", "builder1", "courier0", "guard0"]
	if land:
		_box(Vector3(0, 3, 0), Vector3(12, 2, 19), INK)
		_box(Vector3(0, 4.5, 0), Vector3(13, 2.4, 19), paint)
		_box(Vector3(0, 3.5, -9.7), Vector3(12, 1.5, 1), IVORY)
		for side: int in [-1, 1]:
			_box(Vector3(side * 4.3, 5, -9.6), Vector3(2, 1.4, .7), GOLD)
	match kind:
		"aid0":
			_cab(-6, IVORY)
			_box(Vector3(0, 8.1, 3.3), Vector3(13, 7.3, 12.6), IVORY)
			_box(Vector3(0, 6.4, 3.3), Vector3(13.3, 1.7, 12.9), paint)
			_box(Vector3(0, 11.95, 3), Vector3(9, .5, 3), paint)
			_box(Vector3(0, 11.98, 3), Vector3(3, .5, 9), paint)
			_box(Vector3(0, 10.8, -6), Vector3(7, 1, 1.6), SIGNAL)
		"aid1":
			_pontoons()
			_box(Vector3(0, 4.2, -4), Vector3(9, 3, 6.2), IVORY)
			_box(Vector3(0, 6.2, -3.4), Vector3(8.5, 2.5, 4), GLASS)
			_box(Vector3(0, 7.7, -3.4), Vector3(9, .6, 5), paint)
			_ring(Vector3(0, 5, 4), 3.1, 1.15, SIGNAL)
			for i: int in 4:
				var rot := Vector3(0, i * PI / 2, 0)
				_box(Vector3(0, 5, 4) + Basis.from_euler(rot) * Vector3(3.1, 0, 0), Vector3(2.4, 2.4, 1.45), IVORY, rot)
		"builder0":
			_cab(-6, paint)
			_drum(Vector3(0, 6.7, 3.5), 5.5, 2.6, STEEL)
			_box(Vector3(0, 8.6, 6.9), Vector3(11, 4.3, 4.8), paint)
			_box(Vector3(0, 11.5, -1), Vector3(3, 3, 17), paint, Vector3(.52, 0, 0))
			_box(Vector3(0, 15.3, -8), Vector3(3.3, 3.3, 2.5), INK, Vector3(.52, 0, 0))
			_drum(Vector3(0, 12.2, -10.4), .26, 6.8, INK)
			_ring(Vector3(0, 8.3, -10.4), 1.35, .45, SIGNAL, Z_AXLE)
		"builder1":
			_box(Vector3(0, 6.4, 4), Vector3(13, 3, 10), paint)
			_box(Vector3(0, 9.7, 4), Vector3(10, 4.5, 7.5), GLASS)
			_box(Vector3(0, 12.4, 4), Vector3(13.5, 1.4, 9), GOLD)
			for side: int in [-1, 1]:
				_box(Vector3(side * 7.4, 4, -5), Vector3(1.2, 2, 10), paint)
			for x: int in [-4, 0, 4]:
				_box(Vector3(x, 7.6, -.9), Vector3(1.6, 1.4, 2.1), INK, Vector3(0, -.4, 0))
		"courier0":
			_cab(-5.7, paint)
			_box(Vector3(0, 6, 3.5), Vector3(12, 1, 11), IVORY)
			for side: int in [-1, 1]:
				_box(Vector3(side * 5.8, 7.1, 3.5), Vector3(1, 3.2, 11), paint)
			_box(Vector3(0, 7.3, 9), Vector3(12, 3.5, 1), paint)
			_box(Vector3(-1.5, 8.6, 4.6), Vector3(7.3, 5.7, 7.4), Color("de9753"))
			_box(Vector3(-1.5, 11.6, 4.6), Vector3(7.35, .5, 1.3), IVORY)
			_box(Vector3(-1.5, 11.68, 4.6), Vector3(1.3, .5, 7.45), IVORY)
			_box(Vector3(3.4, 8.2, 3), Vector3(2.3, 4, 6.5), GOLD)
		"courier1":
			_drum(Vector3(0, 4, 0), 4.1, 15, paint, Z_AXLE)
			_drum(Vector3(0, 4, 8.5), 4.05, 5, IVORY, Z_AXLE, 1.7)
			_drum(Vector3(0, 4, -9), 2, 3.5, GLASS, Z_AXLE, 4)
			_box(Vector3(0, 4.9, -1), Vector3(20, 2, 4.8), IVORY)
			_box(Vector3(0, 6, 9), Vector3(10, 1.2, 3), paint)
			_box(Vector3(0, 8, 9), Vector3(1.3, 5, 3), paint, Vector3(.33, 0, 0))
			for side: int in [-1, 1]:
				_drum(Vector3(side * 8, 6, -1), 1.7, 4, paint)
		"guard0":
			_cab(-6, paint)
			_drum(Vector3(0, 8, 3.5), 5.4, 6, IVORY, Vector3.ZERO, 4.2)
			_drum(Vector3(0, 9, 3.5), 5, 2, paint)
			_drum(Vector3(0, 11, 3.5), 5.3, 1, INK)
			_drum(Vector3(0, 13.4, 3.5), 3.4, 4, GOLD)
			_drum(Vector3(0, 16.6, 3.5), 4.5, 2.6, paint, Vector3.ZERO, .8)
			for side: int in [-1, 1]:
				_box(Vector3(side * 3, 13, 3.5), Vector3(1, 5, 1), INK)
		"guard1":
			_pontoons()
			_drum(Vector3(0, 11, 0), .42, 18, INK)
			for i: int in 9:
				var span := 12. - 1.12 * i
				_box(Vector3(-span * .28, 5.5 + i * 1.4, 1 - i * .18), Vector3(span, 1.55, .8), IVORY if i in [1, 6, 7] else paint, Vector3(0, .32, 0))
			_box(Vector3(2, 19.15, 0), Vector3(4.6, 2, .5), SIGNAL)
	var chassis := _finish()
	if land:
		_drum(Vector3.ZERO, 3.1, 14, RUBBER, X_AXLE)
		for side: int in [-1, 1]:
			_drum(Vector3(side * 6.5, 0, 0), 3.15, 2.6, RUBBER, X_AXLE)
			_drum(Vector3(side * 7.9, 0, 0), 1.95, .5, STEEL, X_AXLE)
			_box(Vector3(side * 8.2, .55, 0), Vector3(.35, 2, .64), IVORY)
		var axle := _finish()
		for z: int in [-6, 6]:
			if z == -6 and kind == "builder1":
				_drum(Vector3.ZERO, 4.4, 13.6, STEEL, X_AXLE)
				for side: int in [-1, 1]:
					_drum(Vector3(side * 6.8, 0, 0), 3.35, .5, GOLD, X_AXLE)
				_box(Vector3(0, 4.3, 0), Vector3(12, .3, 1), IVORY)
				attachments.append([_finish(), Vector3(0, 4.4, -8), "roll"])
			else:
				attachments.append([axle, Vector3(0, 3.15, z), "roll"])
	if kind == "courier1":
		_box(Vector3.ZERO, Vector3(10, .45, 1.3), INK)
		_box(Vector3.ZERO, Vector3(1.3, .45, 10), INK)
		_drum(Vector3.ZERO, 1.2, 1, GOLD)
		var blades := _finish()
		for side: int in [-1, 1]:
			attachments.append([blades, Vector3(side * 8, 8.6, -1), "spin"])
	models[kind] = {"body":chassis,"parts":attachments}
	return models[kind]

func _cab(z: float, roof: Color) -> void:
	_box(Vector3(0, 7.5, z), Vector3(11.2, 4.8, 6.4), GLASS)
	_box(Vector3(0, 9.8, z), Vector3(12.4, 1.2, 7.4), roof)
	_box(Vector3(0, 7.7, z - 3.2), Vector3(.8, 4, .55), IVORY)
	for side: int in [-1, 1]:
		_box(Vector3(side * 5.45, 7.5, z + 1.8), Vector3(1, 4, 1), roof)

func _pontoons() -> void:
	_box(Vector3(0, 2.5, 0), Vector3(12, 2.7, 18), IVORY)
	for side: int in [-1, 1]:
		var x := side * 6.6
		_drum(Vector3(x, 2.5, 0), 2.45, 18, paint, Z_AXLE)
		_drum(Vector3(x, 2.5, -10.1), .65, 2.6, paint, Z_AXLE, 2.45)
		for z: int in [-6, 5]:
			_drum(Vector3(x, 2.5, z), 2.52, 1.4, IVORY, Z_AXLE)
		_box(Vector3(x, 2.2, 9.6), Vector3(3.4, 3.4, 2.2), INK)
