extends SceneTree
## Real boot + normal port and home routes on an isolated account. Measure the
## desktop low/high quality paths without writing the user's settings file.
const Boot = preload("res://scenes/boot.tscn")
const VisualProfile = preload("res://scripts/world3d/scene_visual_profile.gd")
var failures: Array[String] = []
var checks := 0
var output: String
var app
var measurements: Dictionary = {}
var done := false

func _initialize() -> void:
	run.call_deferred()
	watchdog()

func watchdog() -> void:
	await create_timer(90).timeout
	if not done:
		push_error("visual quality review timed out")
		quit(2)

func check(result: bool, label: String) -> bool:
	checks += 1
	if not result:
		failures.append(label)
		push_error(label)
	return result

func frames(count: int = 6) -> void:
	for i in count:
		await process_frame

func go(route: String) -> bool:
	app.show_page(route)
	return check(await app.wait_for_page(route), "page " + route)

func capture(name_text: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		check(image.save_png(output + name_text + ".png")==OK, "capture " + name_text)

func measure(container: SubViewportContainer, label: String) -> Dictionary:
	await frames(10)
	var view: SubViewport = container.get_child(0) as SubViewport
	var samples: Array[float] = []
	for index in 80:
		var started := Time.get_ticks_usec()
		await process_frame
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
		samples.append(float(Time.get_ticks_usec()-started)/1000.0)
	samples.sort()
	var value := {
		"render_pixels": int(view.size.x*view.size.y),
		"viewport_width": view.size.x, "viewport_height":view.size.y,
		"container_width":container.size.x, "container_height":container.size.y,
		"msaa":int(view.msaa_3d), "shrink":container.stretch_shrink,
		"median_ms":samples[40], "p95_ms":samples[75]
	}
	measurements[label] = value
	return value

func run() -> void:
	output=ProjectSettings.globalize_path("res://../artifacts/first-five-world-visual/review-%d/"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	var old_setting_hash := FileAccess.get_sha256("user://settings.cfg")
	var old_profile_hash := FileAccess.get_sha256("user://cas_port_v1.json")
	var old_backup_hash := FileAccess.get_sha256("user://cas_port_v1.json.bak")
	var old_world := OS.get_environment("CAS_WORLD3D")
	var old_quality := OS.get_environment("CAS_VISUAL_QUALITY")
	OS.set_environment("CAS_WORLD3D","1")
	OS.set_environment("CAS_VISUAL_QUALITY","high")
	root.content_scale_size=Vector2i(1600,900)
	root.size=Vector2i(1280,720)
	if DisplayServer.get_name()!="headless":root.position=Vector2i(5100,5100)
	var boot=Boot.instantiate()
	boot.profile_override=output+"ordinary.json"
	var profile_source:=OS.get_environment("CAS_VISUAL_PROFILE_SOURCE")
	if not profile_source.is_empty():
		check(DirAccess.copy_absolute(profile_source,boot.profile_override)==OK,"isolated completed profile copied")
	boot.immersive_fullscreen=false
	var results: Array=[]
	boot.boot_completed.connect(func(r):results.append(r))
	root.add_child(boot)
	while results.is_empty():await process_frame
	if not check(bool(results[0].get("ok",false)),"boot ordinary"):
		finish()
		return
	app=boot.app
	app.page_motion=false
	app.immersive_fullscreen=false
	# Existing story onboarding may have begun; direct page navigation remains legal.
	if await go("first_five_port"):
		var port: Node=app.page.get_node_or_null("FirstFivePort")
		var container: SubViewportContainer=port.find_children("*","SubViewportContainer",true,false)[0]
		var high: Dictionary=await measure(container,"port_high")
		check(high.shrink==1 and high.msaa==int(Viewport.MSAA_4X),"high quality rendered")
		await capture("01-port-high")
		OS.set_environment("CAS_VISUAL_QUALITY","low")
		await go("harbor")
		await go("first_five_port")
		port=app.page.get_node_or_null("FirstFivePort")
		container=port.find_children("*","SubViewportContainer",true,false)[0]
		var low: Dictionary=await measure(container,"port_low")
		check(low.shrink==2 and low.msaa==int(Viewport.MSAA_DISABLED),"low quality rendered")
		check(low.render_pixels<high.render_pixels*.40,"3D pixels reduced without shrinking UI")
		check(absf(low.container_width-high.container_width)<4.0,"UI viewport layout unchanged")
		await capture("02-port-low")
	OS.set_environment("CAS_VISUAL_QUALITY","balanced")
	if await go("home"):
		await frames(16)
		var world: Node = app.page.find_child("SharedHomeWorld3D",true,false)
		if is_instance_valid(world):
			var root_id: int = world.surface.root.get_instance_id()
			var geo_hash: int=world.statistics().geometry_build_key
			var anchor: Vector2=world.center
			var before: Vector2=world.project(anchor)
			for weather in ["clear","rain","dusk"]:
				world.set_weather(weather)
				await frames(8)
				var sun: DirectionalLight3D=world.world_root.get_node("CoastalSun")
				check(sun.light_color.is_equal_approx(Color(VisualProfile.palette(weather).sun)),"weather palette "+weather)
				check(world.surface.root.get_instance_id()==root_id and world.statistics().geometry_build_key==geo_hash,"geography held "+weather)
				check(world.project(anchor).distance_to(before)<.1,"camera mapping held "+weather)
				await capture("home-"+weather)
			var courts:=0
			var close_facility: Node3D
			for facility: Node3D in world.surface.facilities.values():
				if facility.has_node("CivilianFrontCourt"):
					courts+=1
					if close_facility==null or facility.get_meta("art_family","")=="command":
						close_facility=facility
			check(courts>0,"courtyards installed on actual home facilities")
			if close_facility!=null:
				world.set_weather("clear")
				var center_point:Vector2=world.surface.origin+Vector2(close_facility.position.x,close_facility.position.z)
				var span:float=maxf(world.surface.frame.size.x,world.surface.frame.size.y)
				world.set_camera(center_point,span/70.0)
				await frames(12)
				await capture("home-courtyard-detail")
			measurements["home"]={"normal_entry":true,"geometry_preserved":true,"civilian_courtyards":courts}
		else:
			measurements["home"]={"normal_entry":false,"message":"This account's current island has no eligible 3D geography"}
	await go("settings")
	check(app.page.find_child("SceneQuality",true,false)!=null,"real settings quality control")
	check(app.page.find_child("HomeLighting",true,false)!=null,"real settings lighting control")
	check(FileAccess.get_sha256("user://settings.cfg")==old_setting_hash,"user settings unchanged")
	check(FileAccess.get_sha256("user://cas_port_v1.json")==old_profile_hash,"formal account unchanged")
	check(FileAccess.get_sha256("user://cas_port_v1.json.bak")==old_backup_hash,"formal backup unchanged")
	if old_world.is_empty():OS.unset_environment("CAS_WORLD3D")
	else:OS.set_environment("CAS_WORLD3D",old_world)
	if old_quality.is_empty():OS.unset_environment("CAS_VISUAL_QUALITY")
	else:OS.set_environment("CAS_VISUAL_QUALITY",old_quality)
	finish()

func finish() -> void:
	done=true
	var report := {"passed":failures.is_empty(),"checks":checks,"failures":failures,"measurements":measurements,
		"platform":OS.get_name(),"renderer":RenderingServer.get_video_adapter_name(),
		"scope":"desktop render path and low quality proxy; no physical Android device"}
	var file:=FileAccess.open(output+"receipt.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("FIRST_FIVE_VISUAL ",JSON.stringify(report))
	if app!=null and app.audio!=null:app.audio.shutdown()
	quit(0 if failures.is_empty() else 1)
