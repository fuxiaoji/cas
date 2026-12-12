extends Node3D
## Short authored visual cue. Only a changed, visible harbor condition creates this node.

const DURATION := 1.25
var _elapsed := 0.0
var _broken := false
var _origin := Vector3.ZERO
var _fall := 2.5
var _dust: Array[MeshInstance3D] = []
var _chips: Array[MeshInstance3D] = []
var _gleams: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _mist_material: StandardMaterial3D
var _shine_material: StandardMaterial3D

func begin(landmark: String, damaged: bool) -> void:
	_broken = damaged
	var is_boat := landmark == "rescue_tug"
	_origin = Vector3(0.65, 1.55, -2.34) if is_boat else Vector3(0.76, 4.0, -2.45)
	if landmark == "storm_station":
		_origin = Vector3(0.47, 3.45, -1.86)
	elif landmark == "lighthouse":
		_origin = Vector3(0.34, 2.64, -2.61)
	elif landmark == "crane":
		_origin = Vector3(0.42, 2.52, -1.42)
	_fall = 0.64 if is_boat else _origin.y - 0.21
	if damaged:
		_build_dust_and_fragments(is_boat)
	else:
		_build_repair_light()
	_pose(0.0)

func _material(tint: Color, unlit: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.9
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material

func _piece(mesh: Mesh, label: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func _build_dust_and_fragments(is_boat: bool) -> void:
	var cloud := SphereMesh.new()
	cloud.radius = 0.54
	cloud.height = 0.76
	cloud.radial_segments = 8
	cloud.rings = 3
	_mist_material = _material(Color("C6D9D9") if is_boat else Color("BEAA91"),true)
	cloud.material = _mist_material
	for i in range(9):
		_dust.append(_piece(cloud,"Dust%d" % i))
	var chip := BoxMesh.new()
	chip.size = Vector3(0.34,0.095,0.21)
	chip.material = _material(Color("B49E7B") if is_boat else Color("A65C44"))
	for i in range(5):
		_chips.append(_piece(chip,"Fragment%d" % i))

func _build_repair_light() -> void:
	_shine_material = _material(Color("9CE3C1"),true)
	var halo := TorusMesh.new()
	halo.inner_radius = 0.66
	halo.outer_radius = 0.73
	halo.rings = 28
	halo.ring_segments = 5
	halo.material = _shine_material
	_ring = _piece(halo,"RepairRing")
	var glint := SphereMesh.new()
	glint.radius = 0.105
	glint.height = 0.42
	glint.radial_segments = 4
	glint.rings = 1
	glint.material = _shine_material
	for i in range(7):
		_gleams.append(_piece(glint,"RepairGlint%d" % i))

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION:
		queue_free()
		return
	_pose(_elapsed / DURATION)

func _pose(t: float) -> void:
	if _broken:
		for i in _dust.size():
			var angle := i * 2.39
			var age := clampf((t-i*0.014)/0.90,0.0,1.0)
			var offset := Vector3(cos(angle)*0.54, sin(angle)*0.19, sin(angle)*0.34)
			var drift := Vector3(0.81 + 0.94*cos(angle), 1.07 + 0.47*cos(angle), -0.78 + 0.57*sin(angle))
			_dust[i].position = _origin + offset + drift * age
			_dust[i].scale = Vector3.ONE * maxf(0.035, (0.34+age*0.85)*sin(PI*age))
		_mist_material.albedo_color.a = 0.68 * (1.0 - smoothstep(0.53,1.0,t))
		for i in _chips.size():
			var age := clampf((t - i * 0.023)/0.82,0.0,1.0)
			_chips[i].position = _origin + Vector3((i-2)*0.29 + 0.42*age, 0.16 - _fall*age*age, -0.19 - age*(1.08 + 0.12*i))
			_chips[i].rotation = Vector3(age*(2.5+i*.52), i*.58, age*(1.3+i*.30))
			_chips[i].scale = Vector3.ONE * maxf(0.005,1.0-smoothstep(0.84,1.0,t))
	else:
		var pulse := sin(PI*t)
		_ring.position = _origin + Vector3.UP * (0.15+t*0.28)
		_ring.scale = Vector3.ONE * (0.38 + t*1.72)
		_shine_material.albedo_color.a = 0.95 * pulse
		for i in _gleams.size():
			var angle := i * TAU / _gleams.size()
			var radius := 0.63 + t*0.66
			_gleams[i].position = _origin + Vector3(cos(angle)*radius,0.12+t*(0.72+0.23*(i%3)),sin(angle)*radius)
			_gleams[i].scale = Vector3.ONE * maxf(0.005,pulse * (1.25 + 0.16*(i%3)))
