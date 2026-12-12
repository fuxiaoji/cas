extends SceneTree

const HARBOR := preload("res://scenes/first_five/harbor_landmarks.tscn")
const HEROES := ["lighthouse","pump_house","wreck","crane","storm_station"]
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1080,720)
	view.msaa_3d = Viewport.MSAA_4X
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	ambient.environment.background_mode = Environment.BG_COLOR
	ambient.environment.background_color = Color("C9DDD7")
	ambient.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.environment.ambient_light_color = Color("DBE4E1")
	ambient.environment.ambient_light_energy = 0.50
	view.add_child(ambient)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-47,-31,0)
	sun.shadow_enabled = true
	sun.light_energy = 0.68
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 24.5
	view.add_child(camera)
	camera.position = Vector3(21,19,-27)
	camera.look_at(Vector3(0,2.6,1.5))
	camera.current = true
	var stage = HARBOR.instantiate()
	view.add_child(stage)
	var dest := OS.get_environment("CAS_HARBOR_REVIEW")
	var grade_colors: Dictionary = {}
	var initial_environment := ambient.environment
	var initial_sun := sun.light_energy
	for c: int in range(1,6):
		stage.configure(c)
		var hero = stage.get_landmark(HEROES[c-1])
		_check(is_instance_valid(hero) and hero.find_children("*","MeshInstance3D",true,false).size()>0, "Missing chapter landmark %s" % c)
		_check(ambient.environment!=initial_environment,"Viewport-local environment")
		grade_colors[sun.light_color.to_html()] = true
		var buoy = stage.get_landmark("channel_buoy#outer").get_child(0)
		var prior_buoy: float = buoy.position.y
		stage._process(0.42)
		_check(not is_equal_approx(buoy.position.y,prior_buoy),"Wave-following buoy")
		var moorings = stage.find_child("MooringLines",true,false)
		_check(moorings!=null and moorings.multimesh.instance_count==16,"Two shared-mesh mooring ropes")
		_check(stage.get_landmark("rescue_tug").find_children("Propeller*","Node3D",true,false).size()>0,"Tug propeller")
		var truck = stage.get_landmark("delivery_truck")
		var wheels: Array = truck.find_children("Wheel*","Node3D",true,false)
		_check(wheels.size()==4,"Truck wheel count")
		if not wheels.is_empty():
			var before: Basis = wheels[0].basis
			stage.advance_truck(0.54)
			_check(not wheels[0].basis.is_equal_approx(before),"Wheel travel")
		var road = stage.get_landmark("road#0")
		var cracks = road.find_children("Damage*","Node3D",true,false)
		_check(cracks.size()>0,"Missing road damage")
		stage.set_condition(true)
		_check(not cracks.is_empty() and cracks[0].visible,"Damage state")
		stage.set_condition(false)
		_check(not cracks.is_empty() and not cracks[0].visible,"Restored state")
		stage.set_activity(false)
		stage.set_activity(true)
		if c in [2,5]:
			var tiles: Array = hero.find_children("Intact*","Node3D",true,false)
			var broken: Array = hero.find_children("Damage*","Node3D",true,false)
			stage.set_landmark_condition(HEROES[c-1],true)
			_check(tiles.size()==1 and broken.size()==1 and not tiles[0].visible and broken[0].visible,"Roof reveals rafters")
			_check(not cracks[0].visible,"Localized damage leaves road intact")
			var cue: Node = hero.get_node_or_null("ConditionFeedback")
			_check(is_instance_valid(cue) and cue.get_child_count() == 14,"Dust and five falling fragments")
			stage.set_landmark_condition(HEROES[c-1],true)
			_check(cue == hero.get_node_or_null("ConditionFeedback"),"Repeated snapshot does not repeat cue")
			if c == 2 and not dest.is_empty():
				await create_timer(0.40).timeout
				await RenderingServer.frame_post_draw
				_check(view.get_texture().get_image().save_png(dest.path_join("chapter-2-storm-dust.png"))==OK,"Dust in motion capture")
			if c == 2:
				await create_timer(1.32).timeout
				_check(hero.get_node_or_null("ConditionFeedback")==null and broken[0].visible,"Dust clears, damaged geometry remains")
			if not dest.is_empty():
				await process_frame
				await RenderingServer.frame_post_draw
				_check(view.get_texture().get_image().save_png(dest.path_join("chapter-%d-damaged.png" % c))==OK,"Damaged roof capture")
			stage.set_landmark_condition(HEROES[c-1],false)
			_check(tiles[0].visible and not broken[0].visible,"Roof repair")
			_check(hero.has_node("ConditionFeedback/RepairRing"),"Repair light replaces dust")
			if c == 2 and not dest.is_empty():
				await create_timer(0.47).timeout
				await RenderingServer.frame_post_draw
				_check(view.get_texture().get_image().save_png(dest.path_join("chapter-2-restoration.png"))==OK,"Repair light in motion capture")
		if c in [1,4]:
			var intact: Array = hero.find_children("Intact*","Node3D",true,false)
			var debris: Array = hero.find_children("Damage*","Node3D",true,false)
			stage.set_landmark_condition(HEROES[c-1],true)
			_check(intact.size()==1 and not intact[0].visible and debris.size()==1 and debris[0].visible,"Service canopy storm alternate")
			if c==4:
				var cable: Node3D = hero.find_children("HoistCable*","Node3D",true,false)[0]
				var hook: Node3D = hero.find_children("CarrierHook*","Node3D",true,false)[0]
				var resting := hook.position.y
				stage._process(.5)
				_check(is_equal_approx(hook.position.y,resting),"Broken crane holds its load")
				stage.set_landmark_condition("crane",false)
				stage._process(.5)
				_check(hook.position.y>resting and cable.scale.y<1.0,"Cable and hook move together after repair")
				stage.set_machinery_running(false)
				var held := hook.position.y
				stage._process(.5)
				_check(is_equal_approx(hook.position.y,held),"No-order harbor stops crane only")
				stage.set_machinery_running(true)
			stage.set_landmark_condition(HEROES[c-1],false)
		stage.set_activity(false)
		_check(not stage.is_processing(),"Reduced motion")
		_check(not hero.has_node("ConditionFeedback"),"Disable motion clears transients")
		if c == 2:
			stage.set_landmark_condition("pump_house",true)
			_check(not hero.has_node("ConditionFeedback"),"Reduced motion keeps replacement geometry only")
			stage.set_landmark_condition("pump_house",false)
		stage.set_activity(true)
		var clip_dir := OS.get_environment("CAS_HARBOR_CLIP")
		if c == 2 and not clip_dir.is_empty():
			for shot in range(94):
				if shot == 12:
					stage.set_landmark_condition("pump_house",true)
				if shot == 53:
					stage.set_landmark_condition("pump_house",false)
				await process_frame
				await RenderingServer.frame_post_draw
				_check(view.get_texture().get_image().save_png(clip_dir.path_join("%03d.png" % shot))==OK,"Motion capture")
		if not dest.is_empty():
			for frame in range(4):
				await process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			_check(not image.is_empty() and image.save_png(dest.path_join("chapter-%d.png" % c))==OK,"Rendered capture")
	stage.set_landmark_condition("rescue_tug",true)
	var previous_tug_cue: WeakRef = weakref(stage.get_landmark("rescue_tug").get_node("ConditionFeedback"))
	var tug_parts: Array = stage.get_landmark("rescue_tug").find_children("Damage*","Node3D",true,false)
	_check(tug_parts.size()==1 and tug_parts[0].visible,"Real charter can show damaged foredeck")
	await process_frame
	stage.populate_chapter(3,{"pier#east":Transform3D(Basis(Vector3.UP,0.2),Vector3(27,1,-3))})
	_check(grade_colors.size()==5,"Five distinct chapter grades")
	_check(ambient.environment==initial_environment and is_equal_approx(sun.light_energy,initial_sun),"Art-only map restores host lighting")
	var anchor = stage.get_landmark("pier#east")
	_check(anchor.position.is_equal_approx(Vector3(27,1,-3)),"Map anchors")
	_check(anchor.basis.is_equal_approx(Basis(Vector3.UP,0.2)),"Map orientation")
	_check(stage.get_landmark("rescue_tug")==null,"Chapter teardown")
	await process_frame
	await process_frame
	_check(previous_tug_cue.get_ref()==null,"Leaving the chapter frees the active effect")
	view.queue_free()
	await process_frame
	print("HARBOUR_REVIEW ",JSON.stringify({"chapters":5,"failures":failures,"capture_dir":dest}))
	quit(0 if failures.is_empty() else 1)
