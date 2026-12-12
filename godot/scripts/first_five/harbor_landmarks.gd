extends Node3D
## A chapter view may call configure(1..5), or supply real arbitrary map anchors.
## Parts and effects only express visible state. This node never grants a resource.

const WHARF := preload("res://scripts/harbor/wharf_props.gd")
const MODEL_PATH := "res://assets/world3d/first_five/%s.glb"
const TREE := "res://assets/world3d/nature/CommonTree_3.glb"
const ARCHITECTURE := preload("res://scripts/world3d/coastal_architecture.gd")
const WATER := preload("res://scripts/first_five/harbor_water.gdshader")
const FEEDBACK := preload("res://scripts/first_five/harbor_condition_feedback.gd")
const DAYLIGHT := preload("res://scripts/first_five/harbor_daylight.gd")
const FINISH := preload("res://scripts/first_five/harbor_surface.gdshader")
const ROCK_PATH := "res://assets/world3d/nature/Rock_%d.glb"
const TREES := ["res://assets/world3d/nature/CommonTree_1.glb",TREE,"res://assets/world3d/nature/CommonTree_5.glb"]
const SEA_PALETTE := [["28768B","75B9A6"],["287C88","83B9A9"],["3D7781","84A99E"],
	["337C80","85B59D"],["3D6678","7B9D9E"]]
const ROLES := ["lighthouse", "pump_house", "rescue_tug", "wreck", "crane",
	"storm_station", "delivery_truck", "road", "junction", "yard_gate", "dock_cargo", "pier", "tree",
	"quay_lamp","mooring_post","channel_buoy"]
const CHAPTER_LANDMARKS := ["lighthouse", "pump_house", "wreck", "crane", "storm_station"]
const LAND_HEIGHT := 0.65

var chapter: int = 0
var _active := true
var _machinery_running := true
var _damaged := false
var _clock := 0.0
var _world: Node3D
var _parts: Dictionary = {}
var _instances: Dictionary = {}
var _water: ShaderMaterial
var _pump_steam: Dictionary = {}
var _rain: CPUParticles3D
var _materials: Dictionary = {}
var _normalizations: Dictionary = {}
var _finishes: Dictionary = {}
var _daylight: Node
var _buoys: Array[Node3D] = []
var _moorings: MultiMesh
var _dockhand: Sprite3D
var _scene_truck: Node3D

func configure(chapter_number: int) -> void:
	var current := clampi(chapter_number, 1, 5)
	var hero: String = CHAPTER_LANDMARKS[current - 1]
	var slots := {
		"pier": Vector3(-2.9, 0.0, -3.45), "rescue_tug": Vector3(-5.7, 0.0, -4.7),
		"delivery_truck": Vector3(5.9, LAND_HEIGHT + 0.02, 7.1),
	}
	if current == 3:
		slots[hero] = Vector3(4.3, -0.13, -3.6)
		slots["crane"] = Vector3(3.6, LAND_HEIGHT, 2.5)
	else:
		slots[hero] = Vector3(2.7 if current != 4 else 3.7, LAND_HEIGHT, 2.65)
	if current == 5:
		slots["pier#east"] = Vector3(5.6, 0, -3.6)
		slots["lighthouse"] = Vector3(-10.7, LAND_HEIGHT, 3.6)
	if current in [2, 3, 4]:
		slots["dock_cargo"] = Vector3(-1.35, LAND_HEIGHT, 1.67)
	slots["yard_gate"] = Vector3(10.3, LAND_HEIGHT, 12.2)
	slots["channel_buoy#outer"] = Vector3(7.5,0,-8.55)
	slots["channel_buoy#inner"] = Vector3(-11.6,0,-7.3)
	for i in [-1,0,1]:
		slots["quay_lamp#%d" % i] = Vector3(i*10.1-1.2,LAND_HEIGHT,4.15)
	for i in range(3):
		slots["mooring_post#%d" % i] = Vector3(-7.7+i*6.0,LAND_HEIGHT,0.44)
	for i in range(-6, 7):
		var road_key := "junction" if i == 2 else "road"
		slots["%s#%s" % [road_key, i]] = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(i * 8.0, LAND_HEIGHT + 0.045, 7.1))
	for i in range(6):
		slots["tree#%d" % i] = Vector3([-13.0,-8.7,10.3,15.7,-18.5,20.8][i], LAND_HEIGHT, [2.8,10.8,11.1,2.9,12.2,11.9][i])
	populate_chapter(current, slots)
	var truck := get_landmark("delivery_truck")
	truck.rotation.y = PI / 2
	var tug := get_landmark("rescue_tug")
	tug.rotation.y = 0.12
	_build_waterfront()
	set_condition(_damaged)
	set_activity(_active)

func populate_chapter(chapter_number: int, anchors: Dictionary) -> void:
	chapter = clampi(chapter_number, 1, 5)
	if is_instance_valid(_world):
		remove_child(_world)
		_world.queue_free()
	_parts.clear()
	_instances.clear()
	_water = null
	_pump_steam.clear()
	_rain = null
	_daylight = null
	_buoys.clear()
	_moorings = null
	_dockhand = null
	_scene_truck = null
	_world = Node3D.new()
	_world.name = "ChapterWaterfront"
	add_child(_world)
	for slot: String in anchors:
		var kind := slot.get_slice("#", 0)
		if kind not in ROLES:
			push_error("Unknown harbor landmark: " + kind)
			continue
		var path: String = TREES[posmod(slot.hash(),TREES.size())] if kind == "tree" else MODEL_PATH % kind
		if not ResourceLoader.exists(path):
			push_error("Missing harbor asset: " + path)
			continue
		var model := (load(path) as PackedScene).instantiate() as Node3D
		var anchor := Node3D.new()
		anchor.name = slot.validate_node_name()
		_world.add_child(anchor)
		if anchors[slot] is Transform3D:
			anchor.transform = anchors[slot]
		else:
			anchor.position = anchors[slot]
		anchor.add_child(model)
		_instances[slot] = anchor
		if kind == "tree":
			model.transform = _normalize_mesh(model,path,5.7)
			model.rotate_y(float(slot.hash() % 31) * 0.19)
		else:
			_register_parts(model, slot)
			apply_finishes(model)
		if kind == "channel_buoy":
			_buoys.append(model)
		if kind == "pump_house":
			_pump_steam[slot] = _make_steam(anchor)
	set_condition(_damaged)
	set_activity(_active)

func get_landmark(slot: String) -> Node3D:
	return _instances.get(slot) as Node3D

func set_condition(damaged: bool) -> void:
	_damaged = damaged
	for slot: String in _instances:
		_remember_condition(slot,damaged)
	for node: Node3D in _parts.get("Damage", []):
		node.visible = damaged
	for node: Node3D in _parts.get("Intact", []):
		node.visible = not damaged
	for steam: CPUParticles3D in _pump_steam.values():
		steam.emitting = _active and _machinery_running and not damaged
	if is_instance_valid(_water):
		var palette: Array = SEA_PALETTE[4 if damaged else chapter-1]
		_water.set_shader_parameter("deep_tint", Color(palette[0]))
		_water.set_shader_parameter("shoal_tint", Color(palette[1]))
		_water.set_shader_parameter("storm",1.0 if chapter==5 else (0.45 if damaged else 0.0))

## Localized damage from a caller's named facility or road. Later snapshots can repair it.
func set_landmark_condition(slot: String, damaged: bool) -> void:
	var target := get_landmark(slot)
	if not is_instance_valid(target):
		return
	_remember_condition(slot,damaged)
	for node: Node3D in _parts.get("Damage", []):
		if target.is_ancestor_of(node):
			node.visible = damaged
	for node: Node3D in _parts.get("Intact", []):
		if target.is_ancestor_of(node):
			node.visible = not damaged
	var steam := _pump_steam.get(slot) as CPUParticles3D
	if is_instance_valid(steam):
		steam.emitting = _active and _machinery_running and not damaged

func _remember_condition(slot: String, damaged: bool) -> void:
	var anchor := get_landmark(slot)
	var changed := anchor.has_meta("visually_damaged") and bool(anchor.get_meta("visually_damaged")) != damaged
	anchor.set_meta("visually_damaged",damaged)
	var role := slot.get_slice("#",0)
	if not changed or not _active or role not in ["pump_house","storm_station","rescue_tug","crane","lighthouse"]:
		return
	_clear_feedback(anchor)
	var cue := FEEDBACK.new()
	cue.name = "ConditionFeedback"
	anchor.add_child(cue)
	cue.begin(role,damaged)

func _clear_feedback(anchor: Node3D) -> void:
	var cue := anchor.get_node_or_null("ConditionFeedback")
	if is_instance_valid(cue):
		anchor.remove_child(cue)
		cue.queue_free()

func set_activity(active: bool) -> void:
	_active = active
	set_process(active)
	if not active:
		for anchor: Node3D in _instances.values():
			_clear_feedback(anchor)
	_update_steam()
	if is_instance_valid(_rain):
		_rain.emitting = active
		_rain.visible = active

func set_machinery_running(running: bool) -> void:
	_machinery_running = running
	_update_steam()

func _update_steam() -> void:
	for steam: CPUParticles3D in _pump_steam.values():
		steam.emitting = _active and _machinery_running and not bool(steam.get_parent().get_meta("visually_damaged", false))
		steam.speed_scale = 1.0 if _active else 0.0

## The calling transport controller supplies its actual distance this step in metres.
func advance_truck(distance_metres: float, slot: String = "delivery_truck") -> void:
	for wheel: Node3D in _parts.get("Wheel", []):
		if wheel.get_meta("slot") == slot:
			wheel.rotate_x(-distance_metres / 0.46)

func _register_parts(parent: Node, slot: String) -> void:
	for child: Node in parent.get_children():
		for key: String in ["Damage", "Intact", "Lantern", "Anemometer", "Flywheel", "Pennant", "Propeller", "Wheel","HoistCable","CarrierHook"]:
			if child.name.begins_with(key) and child is Node3D:
				if not _parts.has(key):
					_parts[key] = []
				child.set_meta("slot", slot)
				if key=="CarrierHook":
					child.set_meta("rest_y", (child as Node3D).position.y)
				_parts[key].append(child)
		_register_parts(child, slot)

func _bounds(node: Node3D, transform_from_root: Transform3D) -> AABB:
	var bounds := AABB()
	var has_mesh := false
	if node is MeshInstance3D:
		bounds = transform_from_root * (node as MeshInstance3D).get_aabb()
		has_mesh = true
	for child: Node in node.get_children():
		if child is Node3D:
			var result := _bounds(child, transform_from_root * (child as Node3D).transform)
			if result.has_volume():
				bounds = bounds.merge(result) if has_mesh else result
				has_mesh = true
	return bounds

func _normalize_mesh(model: Node3D, path: String, height: float) -> Transform3D:
	if not _normalizations.has(path):
		var bounds := _bounds(model,Transform3D.IDENTITY)
		var unit := 1.0 / maxf(bounds.size.y,0.01)
		_normalizations[path] = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*unit), Vector3.UP*-bounds.position.y*unit)
	var result: Transform3D = _normalizations[path]
	return result.scaled(Vector3.ONE*height)

func _finish(material: StandardMaterial3D, surface_type: int) -> ShaderMaterial:
	var key := "%s/%d/%d" % [material.albedo_color.to_html(),surface_type,chapter]
	if not _finishes.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = FINISH
		paint.set_shader_parameter("paint",material.albedo_color)
		paint.set_shader_parameter("finish",surface_type)
		paint.set_shader_parameter("wetness",0.89 if chapter==5 else (0.24 if chapter==3 else 0.0))
		_finishes[key] = paint
	return _finishes[key] as ShaderMaterial

func _treat(material: Material) -> Material:
	var base := material as StandardMaterial3D
	if base==null or base.albedo_texture!=null or base.emission_enabled:
		return material
	var key := base.resource_name.to_lower().trim_prefix("architecture_")
	if key in ["glass","sea_glass","sky_glint","glint"]:
		return _finish(base,3)
	if key in ["plank","cedar","rope","wood","wood_light","dark_wood"]:
		return _finish(base,1)
	if key in ["teal","mint","brass","iron","copper","navy","ink","rust"]:
		return _finish(base,2)
	if key in ["tile","tile_light","tile_dark","coral"]:
		return _finish(base,4)
	if key in ["asphalt","paving","paving_light","concrete","stone"]:
		return _finish(base,5)
	return _finish(base,0)

## Shares this harbor's weather-sensitive materials with adjacent civilian scenery.
func apply_finishes(model: Node3D) -> void:
	for instance: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if instance.material_override:
			instance.material_override = _treat(instance.material_override)
		elif instance.mesh:
			for idx in instance.mesh.get_surface_count():
				var source := instance.mesh.surface_get_material(idx)
				if source:
					instance.set_surface_override_material(idx,_treat(source))

func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_daylight):
		_daylight.move_clouds(_clock)
	for i in _buoys.size():
		var buoy := _buoys[i]
		var strength := 1.62 if chapter==5 else 1.0
		buoy.position.y = sin(_clock*1.17+i)*.073*strength
		buoy.rotation.z = sin(_clock*.94+i*1.7)*.071*strength
		buoy.rotation.x = sin(_clock*.80+i*.51)*.049*strength
	if is_instance_valid(_water):
		_water.set_shader_parameter("animation_time", _clock)
	for node: Node3D in _parts.get("Lantern", []):
		if not bool(get_landmark(node.get_meta("slot")).get_meta("visually_damaged",false)):
			node.rotate_y(delta * 0.64)
	if _machinery_running:
		for node: Node3D in _parts.get("HoistCable",[]):
			var anchor := get_landmark(node.get_meta("slot"))
			if not bool(anchor.get_meta("visually_damaged",false)):
				var hoist_time := float(anchor.get_meta("hoist_time",0.0)) + delta
				anchor.set_meta("hoist_time",hoist_time)
				var lift := (1.0-cos(hoist_time*0.54))*.51
				anchor.set_meta("hoist_lift",lift)
				node.scale.y = (3.85-lift)/3.85
		for node: Node3D in _parts.get("CarrierHook",[]):
			var anchor := get_landmark(node.get_meta("slot"))
			node.position.y = float(node.get_meta("rest_y")) + float(anchor.get_meta("hoist_lift",0.0))
	for node: Node3D in _parts.get("Anemometer", []):
		node.rotate_y(delta * (2.7 if _damaged else 1.65))
	for node: Node3D in _parts.get("Flywheel", []):
		if _machinery_running and not bool(get_landmark(node.get_meta("slot")).get_meta("visually_damaged", false)):
			node.rotate_z(delta * 1.9)
	for node: Node3D in _parts.get("Pennant", []):
		node.rotation.y = 0.24 * sin(_clock * 3.4) + 0.12 * sin(_clock * 6.1)
	if is_instance_valid(_water):
		set_tug_motion("rescue_tug", 0.0, _clock * 1.14)
		_tension_lines()
	if is_instance_valid(_dockhand):
		var stride := fmod(_clock, 16.0)
		var outbound := stride < 8.0
		var along := minf(fmod(stride, 8.0), 6.0)
		_dockhand.position.x = -8.8 + (along if outbound else 6.0 - along) * 0.79
		_dockhand.flip_h = outbound
		_dockhand.frame = floori(_clock * 7.0) % 6 if along < 6.0 else 0
	if _machinery_running and is_instance_valid(_scene_truck):
		var traveled := maxf(0.0, sin(_clock * 0.21)) * delta * 0.36
		_scene_truck.position.x -= traveled
		if _scene_truck.position.x < -43.0:
			_scene_truck.position.x = 43.0
		advance_truck(traveled)

## A moored tug bobs at its anchor. A moving vessel additionally spins its own propeller.
func set_tug_motion(slot: String, distance_metres: float, water_phase: float) -> void:
	var boat := get_landmark(slot)
	if not is_instance_valid(boat) or boat.get_child_count() == 0:
		return
	var hull := boat.get_child(0) as Node3D
	var strength := 1.58 if chapter == 5 else 1.0
	hull.position.y = sin(water_phase) * 0.075 * strength
	hull.rotation.z = sin(water_phase * 0.87) * 0.021 * strength
	hull.rotation.x = sin(water_phase * 0.63) * 0.012 * strength
	for shaft: Node3D in _parts.get("Propeller", []):
		if hull.is_ancestor_of(shaft):
			shaft.rotate_z(distance_metres * 3.2)

func _make_steam(anchor: Node3D) -> CPUParticles3D:
	var _steam := CPUParticles3D.new()
	_steam.name = "CleanSteam"
	_steam.position = Vector3(2.8, 2.75, 0.37)
	_steam.amount = 9
	_steam.lifetime = 2.0
	_steam.direction = Vector3(0.3, 0.94, 0.1)
	_steam.spread = 12.0
	_steam.initial_velocity_min = 0.45
	_steam.initial_velocity_max = 0.65
	_steam.gravity = Vector3(0.28, 0.32, 0)
	var puff := SphereMesh.new()
	puff.radius = 0.16
	puff.height = 0.31
	puff.radial_segments = 6
	puff.rings = 3
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = material
	_steam.mesh = puff
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.85,0.94,0.90,0.1), Color(0.9,0.97,0.93,0.70), Color(0.9,0.97,0.93,0.0)])
	fade.offsets = PackedFloat32Array([0.0,0.2,1.0])
	_steam.color_ramp = fade
	anchor.add_child(_steam)
	return _steam

func _slab(parent: Node3D, pos: Vector3, size: Vector3, tint: String, finish: int = -1) -> void:
	if not _materials.has(tint):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(tint)
		material.roughness = 0.92
		_materials[tint] = material
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _materials[tint] if finish<0 else _finish(_materials[tint],finish)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	parent.add_child(instance)

func _build_waterfront() -> void:
	var stage := Node3D.new()
	stage.name = "PortSet"
	_world.add_child(stage)
	# The quay lip, pavement, roads and piers share one continuous walkable level.
	_slab(stage, Vector3(0,-0.36,25), Vector3(96,1.92,50), "A29780",6)
	_slab(stage, Vector3(0,0.615,3.2), Vector3(96,0.07,6.4), "BFB093",8)
	_slab(stage, Vector3(0,0.626,16.4), Vector3(96,0.048,12.0), "879D77",7)
	for i in range(-10, 11):
		_slab(stage, Vector3(i * 2.5,0.54,-0.05), Vector3(2.46,0.20,0.37), "EFE0BF")
		_slab(stage, Vector3(i * 2.5,0.653,2.0), Vector3(0.025,0.006,3.8), "AAAB98")
		if i % 2 == 0:
			_slab(stage, Vector3(i * 2.5,0.12,-0.16), Vector3(0.26,0.73,0.22), "666157")
	var surface := PlaneMesh.new()
	surface.size = Vector2(160,110)
	surface.subdivide_width = 79
	surface.subdivide_depth = 69
	_water = ShaderMaterial.new()
	_water.shader = WATER
	_water.set_shader_parameter("moored_tug",Vector2(-5.7,-4.7))
	surface.material = _water
	var water_mesh := MeshInstance3D.new()
	water_mesh.name = "TidalWater"
	water_mesh.mesh = surface
	water_mesh.position = Vector3(0,0.0,-26)
	stage.add_child(water_mesh)
	var buildings := ARCHITECTURE.new()
	buildings.position.y = LAND_HEIGHT
	stage.add_child(buildings)
	buildings.spawn_house(buildings, Vector2(-13.5,18.4), 1, -0.07)
	if chapter in [2,4]:
		buildings.spawn_warehouse(buildings,Vector2(3.0,21.9),0.0)
	else:
		buildings.spawn_house(buildings, Vector2(1.4,19.5), 2, 0.04)
	buildings.spawn_house(buildings, Vector2(17,20.8), 0, 0.01)
	buildings.spawn_house(buildings, Vector2(-29,19.8), 2, -0.04)
	buildings.spawn_house(buildings, Vector2(31.8,18.6), 1, 0.10)
	apply_finishes(buildings)
	_build_breakwater(stage)
	_build_dock_lines(stage)
	_install_practicals(stage)
	WHARF.populate(stage, chapter, apply_finishes)
	_daylight = DAYLIGHT.new()
	stage.add_child(_daylight)
	_daylight.apply_to_port(chapter)
	if chapter == 4:
		for i in range(3):
			var x := -8.0 + 1.05 * i
			_slab(stage, Vector3(x,2.6,1.3), Vector3(0.07,3.9,0.07), "957A51")
			_slab(stage, Vector3(x+0.35,4.12,1.3), Vector3(0.64,0.46,0.032), ["589E91","DC8F62","D8BC68"][i])
	if chapter == 5:
		_install_squall(stage)
	_scene_truck = get_landmark("delivery_truck")
	_dockhand = Sprite3D.new()
	_dockhand.name = "Dockhand"
	_dockhand.texture = load("res://assets/world3d/first_five/dockhand.png")
	_dockhand.hframes = 6
	_dockhand.pixel_size = 0.0091
	_dockhand.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_dockhand.position = Vector3(-8.8, LAND_HEIGHT + 0.99, 1.16)
	_dockhand.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	stage.add_child(_dockhand)

func _build_breakwater(stage: Node3D) -> void:
	var stones := Node3D.new()
	stones.name = "Breakwater"
	stage.add_child(stones)
	for i in range(16):
		var side := 1.0 if i<8 else -1.0
		var u := float(i%8)
		var path := ROCK_PATH % (i%3+1)
		var source := load(path) as PackedScene
		if not source:
			continue
		var stone := source.instantiate() as Node3D
		var height := 0.58 + 0.21 * sin(u*2.41)
		var pivot := Node3D.new()
		var x := side*(12.8+u*.49)
		var z := -3.7 - u*.42 + 0.56*sin(u*1.23)
		pivot.position = Vector3(x,-0.21,z)
		pivot.rotation.y = u*1.15
		stones.add_child(pivot)
		pivot.add_child(stone)
		stone.transform = _normalize_mesh(stone,path,height)

func _build_dock_lines(stage: Node3D) -> void:
	var fiber := CylinderMesh.new()
	fiber.height = 1.0
	fiber.top_radius = 0.039
	fiber.bottom_radius = 0.039
	fiber.radial_segments = 6
	fiber.rings = 0
	var twine := StandardMaterial3D.new()
	twine.albedo_color = Color("976F47")
	fiber.material = twine
	_moorings = MultiMesh.new()
	_moorings.transform_format = MultiMesh.TRANSFORM_3D
	_moorings.mesh = fiber
	_moorings.instance_count = 16
	var lines := MultiMeshInstance3D.new()
	lines.name = "MooringLines"
	lines.multimesh = _moorings
	stage.add_child(lines)
	_tension_lines()

func _tension_lines() -> void:
	if not is_instance_valid(_moorings):
		return
	var tug := get_landmark("rescue_tug")
	var pier := get_landmark("pier")
	if not is_instance_valid(tug) or not is_instance_valid(pier):
		return
	var bob := tug.get_child(0) as Node3D
	for end in range(2):
		var fairlead := Vector3(1.14,.8,-2.5) if end==0 else Vector3(1.09,.75,2.65)
		var source := tug.transform * bob.transform * fairlead
		var destination := pier.position + Vector3(-1.42,0.76,-3.1 if end==0 else 3.1)
		var prev := source
		for j in range(1,9):
			var u := j/8.0
			var point := source.lerp(destination,u) - Vector3.UP * (.22 * sin(PI*u))
			var diff := point-prev
			var rotation := Basis(Quaternion(Vector3.UP,diff.normalized()))
			rotation.y *= diff.length()
			_moorings.set_instance_transform(end*8+j-1,Transform3D(rotation,prev.lerp(point,.5)))
			prev = point

func _install_practicals(stage: Node3D) -> void:
	if chapter!=5 and chapter!=1:
		return
	var fixtures := Node3D.new()
	fixtures.name = "PierLights"
	stage.add_child(fixtures)
	for i in [-1,0,1]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(i*10.1-.58,3.98,4.15)
		lamp.light_color = Color("FFCE87")
		lamp.light_energy = 1.6 if chapter==5 else 0.48
		lamp.omni_range = 5.6
		lamp.omni_attenuation = 1.55
		fixtures.add_child(lamp)

func _install_squall(stage: Node3D) -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "HarborDrizzle"
	_rain.amount = 120
	_rain.lifetime = 1.45
	_rain.preprocess = 1.45
	_rain.position = Vector3(0, 10, 0)
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(17,1.7,11)
	_rain.initial_velocity_min = 4.9
	_rain.initial_velocity_max = 6.3
	_rain.direction = Vector3(0.16,-0.98,0)
	_rain.spread = 1.8
	_rain.gravity = Vector3(0.8,-1.2,0)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.015,0.30,0.015)
	var rain_material := StandardMaterial3D.new()
	rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_material.albedo_color = Color(0.79,0.87,0.9,0.65)
	streak.material = rain_material
	_rain.mesh = streak
	stage.add_child(_rain)
