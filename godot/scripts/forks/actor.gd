extends Node3D
## The caller owns the root transform and simulation clock.
const Roster = preload("res://scripts/forks/roster.gd")
const Parts = preload("res://scripts/forks/actor_parts.gd")
const Frames = preload("res://scripts/tactical_art_v2.gd")
const Kit = preload("res://scripts/harbor/harbor_kit.gd")
const PERSON_HEIGHT := 18.
var identity := ""
var kind := ""
var hull: Node3D
var wheels: Array[Node3D] = []
var rotors: Array[Node3D] = []
var halo: MeshInstance3D
var puffs: Array[MeshInstance3D] = []
var crew: Sprite3D
var frame_key := ""
var clock := 0.
var travel := 0.
var phase := 0.

func setup(row: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	wheels.clear()
	rotors.clear()
	puffs.clear()
	frame_key = ""
	clock = 0.
	travel = 0.
	crew = null
	identity = row.id
	kind = row.role + str(int(row.get("variant", 0)))
	phase = (identity.hash() % 47) * .13
	var tint: Color = Roster.COLORS[row.role]
	var model: Dictionary = Parts.new().model(kind, tint)
	hull = Node3D.new()
	hull.name = "Vehicle"
	add_child(hull)
	var chassis := _mesh(hull, model.body, Vector3.ZERO)
	chassis.name = "Chassis"
	chassis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for fit: Array in model.parts:
		var part := _mesh(hull, fit[0], fit[1])
		if fit[2] == "roll": wheels.append(part)
		else: rotors.append(part)
	_make_crew(row)
	var rim := TorusMesh.new()
	rim.rings = 36
	rim.ring_segments = 4
	rim.inner_radius = 13.1
	rim.outer_radius = 14.4
	rim.material = _ink(tint)
	halo = _mesh(self, rim, Vector3(0, .9, 0))
	halo.name = "DutyRing"
	var puff := SphereMesh.new()
	puff.radial_segments = 6
	puff.rings = 3
	puff.material = _ink(Color("fff2cc") if not wheels.is_empty() else Color("baf8fa"))
	for i: int in 6:
		puffs.append(_mesh(self, puff, Vector3.ZERO))
	animate(0., false, false)

func _mesh(parent: Node3D, mesh: Mesh, point: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.position = point
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

func _ink(tint: Color) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = tint
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return ink

func _make_crew(row: Dictionary) -> void:
	var standee := str(row.get("standee", ""))
	var animated := bool(row.get("animated", false)) and Frames.available(identity)
	if animated:
		animated = ResourceLoader.exists(str(Frames.frame(identity,"idle",0.).get("source","")))
	var tex: Texture2D = Frames.texture(standee) if not standee.is_empty() else null
	if not animated and tex == null:
		var tag := Label3D.new()
		tag.name = "Callsign"
		tag.text = row.name
		tag.font = Kit.Design.font(600)
		tag.font_size = 54 if str(row.name).length() <= 4 else 33
		tag.pixel_size = .12
		tag.outline_size = 14
		tag.outline_modulate = Kit.DEPTH
		tag.modulate = Kit.FOAM
		tag.no_depth_test = true
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0, 18, 0)
		add_child(tag)
		return
	crew = Sprite3D.new()
	crew.name = "Crew"
	crew.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	crew.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	crew.shaded = false
	# Keep the small companion readable behind bridge rails and roofs.
	crew.no_depth_test = true
	crew.centered = false
	crew.position = Vector3(10.6, 1.2, 6)
	add_child(crew)
	if animated:
		crew.region_enabled = true
		_frame(false)
	else:
		crew.texture = tex
		crew.pixel_size = PERSON_HEIGHT / tex.get_height()
		crew.offset = Vector2(-tex.get_width() * .5, 0)

func _frame(moving: bool) -> void:
	var frame := Frames.frame(identity, "walk" if moving else "idle", travel if moving else clock)
	if frame.is_empty(): return
	var key := str(frame.get("name", frame.rect))
	if key == frame_key: return
	frame_key = key
	crew.texture = Frames.texture(frame.source)
	var rect: Array = frame.rect
	crew.region_rect = Rect2(rect[0], rect[1], rect[2], rect[3])
	crew.pixel_size = PERSON_HEIGHT / maxf(1., frame.reference_height)
	crew.offset = Vector2(-frame.pivot[0], frame.pivot[1] - rect[3])

func animate(delta: float, moving: bool, active: bool) -> void:
	clock += delta
	if moving: travel += delta
	var sway := sin(clock * 2.8 + phase)
	halo.visible = active
	if active: halo.scale = Vector3.ONE * (1. + .03 * sway)
	hull.position.y = 3. + .8 * sway if kind == "courier1" else 0.
	if wheels.is_empty(): hull.rotation.z = .045 * sway
	elif moving: hull.rotation.x = .018 * sin(travel * 13.)
	else: hull.rotation.x = 0.
	for wheel: Node3D in wheels:
		wheel.rotation.x = -travel * 5.
	for i: int in rotors.size():
		rotors[i].rotation.y += delta * (23 if moving else 4) * (-1 if i == 0 else 1)
	for i: int in puffs.size():
		var puff := puffs[i]
		puff.visible = moving
		if moving:
			var age := fposmod(travel * 1.8 + i / 6., 1.)
			var side := -1 if i % 2 == 0 else 1
			puff.position = Vector3(side * (5.5 + 3. * age), 1. + age * 2.4, 9. + age * 9.)
			puff.scale = Vector3(2.7, 2.1, 4.5) * maxf(.01, 1. - age)
	if crew != null:
		if crew.region_enabled: _frame(moving)
		# The walking illustration stays to the camera's right of the vehicle.
		if is_inside_tree() and get_viewport().get_camera_3d() != null:
			var camera := get_viewport().get_camera_3d().global_basis
			var local := global_basis.inverse()
			var right := local * camera.x
			var near := local * camera.z
			crew.position = Vector3(right.x, 0, right.z).normalized() * 13.8 + Vector3(near.x, 0, near.z).normalized() * 7.2 + Vector3.UP * 1.2
