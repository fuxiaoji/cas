extends SceneTree
## Isolated geometry test. Optional GPU views go to the OS temp folder only.
const Delta = preload("res://scripts/forks/terrain.gd")
const Relief = preload("res://scripts/world3d/relief_model.gd")
var problems: Array[String] = []
var camera: Camera3D

func _initialize() -> void:
	_review.call_deferred()

func _verify(test: bool,description: String) -> void:
	if not test:
		problems.append(description)
		push_error(description)

func _review() -> void:
	var start := Time.get_ticks_msec()
	var map := Delta.new()
	root.add_child(map)
	_verify(map.build(),"failed to build chapter terrain")
	var plan := Delta.layout()
	print("Build ms ",Time.get_ticks_msec()-start,"  Port ",plan.port," Village ",plan.village," Farm ",plan.farm)
	_validate(plan)
	_verify(map.find_children("*","CollisionObject3D",true,false).is_empty(),"art contains physics")
	var gpu := DisplayServer.get_name()!="headless"
	if gpu:
		_lighting()
		await _capture("delta",Vector3(0,10,40),700.)
		await _capture("wharf",Vector3(140,8,110),190.)
		await _capture("farm",Vector3(-155,9,166),230.)
	map.free()
	for id in ["tidal_forks","caldera","blue_fjord"]:
		var model := Relief.new()
		root.add_child(model)
		_verify(model.build(id) and model.peak>20. and model.tree_count>0,id+" survey failed")
		_verify(model.get_child_count()<=5,id+" survey node budget exceeded")
		if gpu: await _capture(id,Vector3(0,22,0),674.)
		model.free()
	print("FORKS TERRAIN ","PASS" if problems.is_empty() else str(problems))
	quit(int(not problems.is_empty()))

func _validate(plan: Dictionary) -> void:
	var data := Relief.read_grid("tidal_forks")
	var ground := Delta.Roads.new(data.heightfield.heights)
	_verify(plan.plots.size()>=9,"plot count")
	for p: Vector3 in plan.plots:
		for q: Vector3 in plan.plots:
			if p!=q: _verify(Vector2(p.x,p.z).distance_to(Vector2(q.x,q.z))>50.,"plots too close")
		for z in range(-15,16,5):
			for x in range(-15,16,5):
				var pos := Vector2(p.x+x,p.z+z)
				var k := (90+roundi(pos.y/5.))*181+90+roundi(pos.x/5.)
				_verify(data.biomes[k] not in ["swamp","sea","river"] and ground.at(pos)>0 and ground.at(pos)<p.y,"wet or buried plot "+str(p))
	var reached := {plan.port:true}
	var buried := 0.
	var count := 0
	for line: Array in plan.roads:
		count += line.size()
		for j in range(1,line.size()):
			var a: Vector3 = line[j-1]
			var b: Vector3 = line[j]
			for t in [0.,.5,1.]:
				var p := a.lerp(b,t)
				buried = maxf(buried,ground.at(Vector2(p.x,p.z))-p.y)
	_verify(buried<.5,"road dips under ground by "+str(buried))
	for pass_index in plan.roads.size():
		for line: Array in plan.roads:
			if line.any(func(v): return reached.has(v)):
				for pt: Vector3 in line: reached[pt] = true
	for goal: Vector3 in plan.plots+[plan.village,plan.farm]:
		_verify(reached.has(goal),"disconnected "+str(goal))
	for route: Array in [plan.sea,plan.waves]:
		_verify(route.size()>=5 and route.back().distance_to(plan.port)<55.,"arrival")
		for j in range(1,route.size()):
			var a: Vector3 = route[j-1]
			var b: Vector3 = route[j]
			for k in 41:
				var p := a.lerp(b,k/40.)
				_verify(ground.at(Vector2(p.x,p.z))==0 and p.y==0.,"water route ashore")
	print("Plot count ",plan.plots.size()," road samples ",count," grade error ",buried)

func _lighting() -> void:
	root.size = Vector2i(1280,720)
	root.position = Vector2i(5200,5200)
	root.msaa_3d = Viewport.MSAA_2X
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 4800.
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("e4f0ff")
	camera.environment.ambient_light_energy = .44
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44,-32,0)
	sun.light_color = Color("fff3dd")
	sun.light_energy = .48
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 2660
	root.add_child(sun)

func _capture(label: String,focus: Vector3,span: float) -> void:
	camera.size = span
	camera.position = focus+Vector3(sin(.55),.84,cos(.55)).normalized()*1850.
	camera.look_at(focus,Vector3.UP)
	await process_frame
	await RenderingServer.frame_post_draw
	var file := OS.get_temp_dir().path_join("cas-five-"+label+".png")
	_verify(root.get_texture().get_image().save_png(file)==OK,"capture "+file)
