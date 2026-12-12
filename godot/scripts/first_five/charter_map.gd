extends SubViewportContainer
## The same port IDs drive hit testing, the boat and the signed freight manifest.
signal port_chosen(port: String)
signal approach_ready
const Manifest = preload("res://scripts/first_five_manifest.gd")
const Landmarks = preload("res://scenes/first_five/harbor_landmarks.tscn")
const Sea = preload("res://scripts/first_five/charter_sea.gdshader")
const Shore = preload("res://scripts/first_five/charter_shore.gdshader")
const Buildings = preload("res://scripts/world3d/coastal_architecture.gd")
const Visuals = preload("res://scripts/world3d/scene_visual_profile.gd")
var surface: SubViewport
var camera: Camera3D
var model
var world: Node3D
var coast: Node3D
var course_marks: Node3D
var boat: Node3D
var wake: MeshInstance3D
var deck_load: Node3D
var onboard: Dictionary
var sea_material: ShaderMaterial
var sky: WorldEnvironment
var sun: DirectionalLight3D
var chart: Dictionary
var sailing: Dictionary
var points := PackedVector3Array()
var ticket_id := ""
var last_leg := ""
var moored := ""
var quiet := false
var approach_announced := false
var tide := 0.0
var last_progress := 0.0
var gauge: ProgressBar
var close_view := false
var chart_expanded := false
var pins: Dictionary

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	surface = SubViewport.new()
	surface.own_world_3d = true
	surface.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(surface)
	Visuals.apply_viewport(surface, self, Visuals.quality())
	world = Node3D.new()
	surface.add_child(world)
	sky = WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("8eb1b2")
	world.add_child(sky)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-53,-31,0)
	sun.shadow_enabled = true
	world.add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 53
	world.add_child(camera)
	camera.position = Vector3(13,57,45)
	camera.look_at(Vector3(13,0,0))
	model = Landmarks.instantiate()
	world.add_child(model)
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240,240)
	sea.mesh = plane
	sea_material = ShaderMaterial.new()
	sea_material.shader = Sea
	sea.material_override = sea_material
	sea.position.y = -.15
	world.add_child(sea)

func sync(chapter: int, node: Dictionary, trip: Dictionary, saved: Dictionary, reduced_motion: bool) -> void:
	quiet = reduced_motion
	if ticket_id != str(node.id):
		ticket_id = str(node.id)
		chart = node
		last_leg = ""
		_build_ports(chapter)
	model.set_activity(not quiet)
	model.set_machinery_running(Manifest.used(node,trip,"格") > 0)
	if chapter == 2 and model.get_landmark("pump_house#返航灯岛") != null:
		model.set_landmark_condition("pump_house#返航灯岛", not saved.proofs.has("c2-repair"))
	moored = str(trip.port)
	sailing = trip.get("voyage",{}).duplicate(true)
	if onboard != trip.aboard:
		_show_deck_load(trip.aboard)
	var leg_id := "%s/%s" % [sailing.get("target",""),sailing.get("departed","")]
	if leg_id != last_leg:
		last_leg = leg_id
		approach_announced = false
		points = Manifest.course(node, moored, str(sailing.target)) if not sailing.is_empty() else PackedVector3Array()
		_draw_course()
	_update_boat()
	if is_instance_valid(gauge): gauge.value = last_progress*100
	show()

func _build_ports(chapter: int) -> void:
	Visuals.apply_environment(sky.environment,sun,"rain" if chapter==5 else "clear")
	if is_instance_valid(coast):
		world.remove_child(coast)
		coast.queue_free()
	coast = Node3D.new()
	world.add_child(coast)
	var buildings := Buildings.new()
	coast.add_child(buildings)
	var shore_centers := PackedVector2Array()
	var slots := {"rescue_tug#player": Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.83),Vector3.ZERO)}
	for port: String in chart.ports:
		var berth := Manifest.berth(chart,port)
		var outward := berth.normalized()
		var across := Vector3(outward.z,0,-outward.x)
		var center := berth + outward * 6.25
		var bearing := atan2(outward.x,outward.z)
		var pose := Basis(Vector3.UP,bearing)
		if port == "沉船浮标":
			slots["wreck#"+port] = Transform3D(pose,center+Vector3.DOWN*.28)
			slots["channel_buoy#"+port] = berth+across*2.6
			slots["channel_buoy#inner"] = berth-across*2.6
			continue
		if port == "外海补给船":
			slots["rescue_tug#supply"] = Transform3D(pose.rotated(Vector3.UP,PI*.5).scaled(Vector3(1.48,1.48,1.48)),center)
			slots["dock_cargo#"+port] = Transform3D(pose.scaled(Vector3.ONE*.55),center+Vector3.UP*2.3-across*2)
			slots["channel_buoy#"+port] = berth+across*2.6
			continue
		_island(center,pose,port.hash())
		shore_centers.append(Vector2(center.x,center.z))
		slots["pier#"+port] = Transform3D(pose.scaled(Vector3(.77,.83,.74)),berth+outward*2.3)
		var hero := "lighthouse"
		if port in ["旧工坊","机修港"]: hero = "crane"
		elif port == "返航灯岛" and chapter == 2: hero = "pump_house"
		elif port == "盐栈港" or port == "临时卸载台": hero = "dock_cargo"
		elif port in ["西侧渡口","东侧泊地"]: hero = "storm_station" if port=="西侧渡口" else "yard_gate"
		elif port == "潮门渡口": hero = "crane"
		var land := center + Vector3.UP*.57
		slots[hero+"#"+port] = Transform3D(pose.scaled(Vector3.ONE*.73),land+outward*.9)
		slots["road#"+port] = Transform3D(pose.rotated(Vector3.UP,PI*.5).scaled(Vector3(.55,.55,.8)),land+outward*2.15)
		if hero != "dock_cargo":
			slots["dock_cargo#"+port] = Transform3D(pose.scaled(Vector3.ONE*.49),land+across*3.8)
		slots["tree#"+port] = Transform3D(pose.scaled(Vector3.ONE*.63),land-across*3.9+outward*1.5)
		slots["tree#grove"+port] = Transform3D(pose.scaled(Vector3.ONE*.57),land-across*5.15+outward*3.1)
		slots["quay_lamp#"+port] = land-across*2.7-outward*2.05
		slots["mooring_post#"+port] = land+across*1.45-outward*3.4
		slots["channel_buoy#"+port] = berth+across*2.45
		var yard := Node3D.new()
		buildings.add_child(yard)
		yard.transform = Transform3D(pose.scaled(Vector3.ONE*.38),land+outward*5.0+across*2.85)
		if port in ["盐栈港","临时卸载台","旧工坊"]:
			buildings.spawn_warehouse(yard,Vector2.ZERO)
		else:
			buildings.spawn_house(yard,Vector2.ZERO,1)
			buildings.spawn_house(yard,Vector2(-11.5,3.6),2,.12)
	model.populate_chapter(chapter,slots)
	model.apply_finishes(buildings)
	boat = model.get_landmark("rescue_tug#player")
	deck_load = Node3D.new()
	deck_load.name = "DeckLoad"
	boat.add_child(deck_load)
	onboard = {}
	_add_wake()
	sea_material.set_shader_parameter("coast_count",shore_centers.size())
	shore_centers.resize(4)
	sea_material.set_shader_parameter("coast_centers",shore_centers)
	sea_material.set_shader_parameter("rainfall",1.0 if chapter==5 else 0.0)
	sea_material.set_shader_parameter("water_deep",Color("345666") if chapter == 5 else Color("286572"))
	sea_material.set_shader_parameter("water_light",Color("779096") if chapter == 5 else Color("70a79d"))

func _show_deck_load(amounts: Dictionary) -> void:
	for previous in deck_load.get_children():
		deck_load.remove_child(previous)
		previous.queue_free()
	onboard = amounts.duplicate()
	var seats := 0
	var holds := 0
	for job in chart.jobs:
		for copy in int(amounts.get(job.id,0)):
			var article := Node3D.new()
			article.name = "%s_%d"%[job.id,copy+1]
			deck_load.add_child(article)
			if job.unit=="格":
				article.position=Vector3(-.77 if holds%2==0 else .75,.57,2.25+floorf(holds/2.)*.84)
				var crate = preload("res://assets/world3d/first_five/dock_cargo.glb").instantiate()
				crate.scale=Vector3.ONE*.43
				article.add_child(crate)
				holds+=1
			else:
				article.position=Vector3(-.58 if seats%2==0 else .58,.58,-2.2-floorf(seats/2.)*.78)
				if job.id=="patients":
					_deck_part(article,Vector3(0,.15,0),Vector3(.65,.26,.82),Color("bbada0"))
					_deck_part(article,Vector3(0,.31,.29),Vector3(.32,.20,.24),Color("dab99b"))
					_deck_part(article,Vector3(0,.31,-.11),Vector3(.59,.18,.58),Color("e0dfd5"))
				else:
					var person := Sprite3D.new()
					person.texture = preload("res://assets/world3d/first_five/dockhand.png")
					person.hframes=6;person.frame=0;person.pixel_size=.0074
					person.position.y=.76;person.billboard=BaseMaterial3D.BILLBOARD_FIXED_Y
					person.alpha_cut=SpriteBase3D.ALPHA_CUT_DISCARD
					article.add_child(person)
				seats+=1

func _deck_part(parent: Node3D, pos: Vector3, extent: Vector3, tint: Color) -> void:
	var box := BoxMesh.new()
	box.size=extent
	var material := StandardMaterial3D.new()
	material.albedo_color=tint
	box.material=material
	var item := MeshInstance3D.new()
	item.mesh=box;item.position=pos
	parent.add_child(item)

func _add_wake() -> void:
	var ribbon := SurfaceTool.new()
	ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1,1]:
		for point in [Vector3(.92*side,.015,2.2),Vector3(2.75*side,.015,7.5),
			Vector3(3.4*side,.015,8.2), Vector3(2.0*side,.015,5.5),
			Vector3(4.1*side,.015,9.1), Vector3(4.6*side,.015,9.6)]:
			ribbon.add_vertex(point)
	wake = MeshInstance3D.new()
	wake.mesh = ribbon.commit()
	var foam := StandardMaterial3D.new()
	foam.cull_mode=BaseMaterial3D.CULL_DISABLED
	foam.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	foam.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.albedo_color=Color(.83,.91,.85,.43)
	wake.material_override=foam
	wake.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boat.add_child(wake)

func _island(center: Vector3, pose: Basis, seed_value: int) -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var variance := RandomNumberGenerator.new()
	variance.seed = seed_value
	var rings: Array[PackedVector3Array] = []
	var outline := PackedVector3Array()
	for i in 25:
		var angle := TAU*i/25.0
		var rear := maxf(0.0,sin(angle))
		outline.append(Vector3(cos(angle)*(7.55+1.2*rear),0,sin(angle)*(4.7+4.7*rear)) * variance.randf_range(.89,1.12))
	for tier in 3:
		var ring := PackedVector3Array()
		var breadth: float = [1.26,1.08,1.0][tier]
		var height: float = [-.24,.19,.57][tier]
		for edge in outline: ring.append(center + pose*(edge*breadth) + Vector3.UP*height)
		rings.append(ring)
	var colors := [Color("8b887d"),Color("6c756d"),Color("506351")]
	for i in outline.size():
		var j := (i+1)%outline.size()
		for tier in 2:
			for v in [rings[tier][i],rings[tier][j],rings[tier+1][i],rings[tier][j],rings[tier+1][j],rings[tier+1][i]]:
				shape.set_color(colors[tier]);shape.add_vertex(v)
		for v in [rings[2][i],rings[2][j],center+Vector3.UP*.57]:
			shape.set_color(colors[2]);shape.add_vertex(v)
	shape.generate_normals()
	var island := MeshInstance3D.new()
	island.mesh = shape.commit()
	var gravel := ShaderMaterial.new()
	gravel.shader = Shore
	island.material_override = gravel
	coast.add_child(island)

func _draw_course() -> void:
	if is_instance_valid(course_marks):
		world.remove_child(course_marks)
		course_marks.queue_free()
	course_marks = Node3D.new()
	world.add_child(course_marks)
	if points.is_empty(): return
	var dash := SphereMesh.new()
	dash.radius = .115; dash.height = .10
	dash.radial_segments = 6; dash.rings = 2
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Color("fce9a9")
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dash.material = foam
	for i in range(1,22):
		var marker := MeshInstance3D.new()
		marker.mesh = dash
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.position = Manifest.course_position(points,i/22.0) + Vector3.UP*.06
		course_marks.add_child(marker)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or chart.is_empty(): return
	if not quiet:
		tide += delta*.58
		sea_material.set_shader_parameter("tide",tide)
	_update_boat()
	if close_view and not sailing.is_empty():
		_frame_camera()
		position_pins()
	if is_instance_valid(gauge): gauge.value = last_progress*100
	if not sailing.is_empty() and last_progress >= 1.0 and not approach_announced:
		approach_announced = true
		approach_ready.emit()

func _update_boat() -> void:
	if not is_instance_valid(boat): return
	if sailing.is_empty():
		boat.position = Manifest.berth(chart,moored)
		boat.rotation.y = atan2(boat.position.x,boat.position.z)
		wake.hide()
		last_progress = 0
		return
	last_progress = Manifest.voyage_progress(sailing)
	var at := Manifest.course_position(points,last_progress)
	var direction := Manifest.course_position(points,minf(last_progress+.008,1))-Manifest.course_position(points,maxf(last_progress-.008,0))
	var distance := boat.position.distance_to(at)
	boat.position = at
	boat.rotation.y = atan2(-direction.x,-direction.z)
	wake.visible = not quiet and last_progress>.03 and last_progress<.96
	if not quiet: model.set_tug_motion("rescue_tug#player",minf(distance,1),tide*1.7)

func label_position(port: String) -> Vector2:
	var point := Manifest.berth(chart,port)
	var local := camera.to_local(point + point.normalized()*.5)
	var aspect := size.x/size.y if size.y>1 else 16.0/9.0
	return Vector2(.5+local.x/(camera.size*aspect),.5-local.y/camera.size)

func set_framing(expanded: bool, close: bool) -> void:
	chart_expanded = expanded
	close_view = close
	pins.clear()
	_frame_camera()

func _frame_camera() -> void:
	if not close_view:
		camera.size = 53
		var offset := Vector3(0 if chart_expanded else 13,0,0)
		camera.position = offset+Vector3(0,57,45)
		camera.look_at(offset)
		return
	var coast_direction := Manifest.berth(chart,moored).normalized()
	var focus := boat.position + Vector3.UP
	if sailing.is_empty():
		focus += coast_direction*3.4 + Vector3.UP*1.35
	else:
		var destination := Manifest.berth(chart,str(sailing.target))
		focus += boat.position.direction_to(destination)*1.4
	var offshore := -coast_direction*22.0
	var along_quay := Vector3(coast_direction.z,0,-coast_direction.x)
	var eye := offshore + along_quay*10.0 + Vector3.UP*17.0
	var right := (-eye).cross(Vector3.UP).normalized()
	if not chart_expanded: focus += right*5.0
	camera.size = 21.0
	camera.position = focus + eye
	camera.look_at(focus)

func position_pins() -> void:
	for port: String in pins:
		var pin: Button = pins[port]
		if not is_instance_valid(pin): continue
		var at := label_position(port)
		pin.visible = not close_view or (at.x>.077 and at.x<(.93 if chart_expanded else .615) and at.y>.18 and at.y<.65)
		var delta_y := .065 if close_view else 25.0/900
		pin.anchor_left = at.x-99.0/1600
		pin.anchor_right = at.x+99.0/1600
		pin.anchor_top = at.y+delta_y
		pin.anchor_bottom = pin.anchor_top+.05

func _gui_input(event: InputEvent) -> void:
	var pixel: Vector2
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pixel = event.position
	elif event is InputEventScreenTouch and event.pressed:
		pixel = event.position
	else: return
	if chart.is_empty() or size.x < 1 or size.y < 1: return
	var projected := pixel / size * Vector2(surface.size)
	var hit = Plane(Vector3.UP,0).intersects_ray(camera.project_ray_origin(projected),camera.project_ray_normal(projected))
	if hit == null: return
	for port: String in chart.ports:
		var point := Manifest.berth(chart,port)
		if Geometry3D.get_closest_point_to_segment(hit,point,point+point.normalized()*7.0).distance_to(hit)<5.0:
			port_chosen.emit(port)
			accept_event()
			return
