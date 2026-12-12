extends SceneTree
## Capture normal island entries and an independently labeled archived native town.
const Boot=preload("res://scenes/boot.tscn")
const SOURCE="res://../artifacts/story-modernization-v3/runtime-10836/ordinary.json"
const ISLANDS=["shoal_watch","rust_quay","cloudbreak"]
const TOWN_FIXTURE="res://tests/coastal_town_v4_gpu.gd"
var output: String
var temp_dir: String
var app
var boot
var checks:=0
var failures:=PackedStringArray()
var shots: Array=[]
var done:=false

func _initialize() -> void:
	run.call_deferred()
	watchdog()

func watchdog() -> void:
	await create_timer(210).timeout
	if not done:
		failures.append("GPU capture timed out")
		finish()

func check(ok: bool,note: String) -> bool:
	checks+=1
	if not ok:failures.append(note);push_error(note)
	return ok

func frames(count: int=3) -> void:
	for i in count:await process_frame

func click(control: Control) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),"normal screen has clickable control"):return false
	var parent:=control.get_parent()
	while parent:
		if parent is ScrollContainer:parent.ensure_control_visible(control)
		parent=parent.get_parent()
	await frames(2)
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	var motion:=InputEventMouseMotion.new()
	motion.position=point
	root.push_input(motion,true)
	for down in [true,false]:
		var mouse:=InputEventMouseButton.new()
		mouse.position=point;mouse.button_index=MOUSE_BUTTON_LEFT;mouse.pressed=down
		mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(mouse,true)
		await frames(2)
	return true

func run() -> void:
	var phase:=OS.get_environment("CAS_TERRAIN_CAPTURE_PHASE")
	if phase not in ["baseline","final","delivery"]:phase="baseline"
	output=ProjectSettings.globalize_path("res://../artifacts/solo-terrain-release/"+phase+"/")
	DirAccess.make_dir_recursive_absolute(output)
	if not check(DisplayServer.get_name()!="headless","needs real native GPU"):finish();return
	temp_dir=OS.get_temp_dir().path_join("cas-port-terrain-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	OS.unset_environment("CAS_WORLD3D")
	OS.set_environment("CAS_VISUAL_QUALITY","high")
	root.content_scale_size=Vector2i(1600,900)
	root.size=Vector2i(1600,900)
	root.position=Vector2i(5150,5150)
	for island: String in ISLANDS:
		if not await enter(island):break
		await capture_land(island,"ordinary NPC opening")
		await close_boot()
	# The historical city fixture predates the ordinary NPC 3D selector.
	# Enable its 3D presentation only after all unmodified player entries exit.
	OS.set_environment("CAS_WORLD3D","1")
	if failures.is_empty() and await start_boot("native-town"):
		# Reuse the existing immutable test's JSON opening, including its seed,
		# so this extra picture can be compared with its historical town snapshot.
		var town_request:Dictionary={}
		for line in FileAccess.get_file_as_string(TOWN_FIXTURE).split("\n"):
			if line.strip_edges().begins_with("var request:Dictionary="):
				var decoded:Variant=JSON.parse_string(line.substr(line.find("=")+1))
				if decoded is Dictionary:town_request=decoded
				break
		if check(not town_request.is_empty() and app.core.request(town_request).get("ok",false),"existing separate city fixture opens"):
			var town:Dictionary=app.core.view.littoral.land.get("town",{})
			if check(town.get("buildings",[]).size()==33 and town.get("roads",[]).size()==9,"existing 33-building / 9-road city"):
				app.run={};app.campaign_mode=true
				app.show_page("battle");await app.wait_for_page("battle");app.running=false
				await capture_land("native-town","separate coastal_town_v4_gpu fixture, seed 42")
		await close_boot()
	finish()

func start_boot(tag: String) -> bool:
	var path:=temp_dir.path_join(tag+".json")
	if not check(DirAccess.copy_absolute(ProjectSettings.globalize_path(SOURCE),path)==OK,"copy ordinary profile"):return false
	boot=Boot.instantiate()
	boot.profile_override=path;boot.immersive_fullscreen=false
	var signal_result: Array=[]
	boot.boot_completed.connect(func(result):signal_result.append(result))
	root.add_child(boot)
	while signal_result.is_empty():await process_frame
	if not check(signal_result[0].get("ok",false),"ordinary gameplay boot"):return false
	app=boot.app;app.page_motion=false;app.immersive_fullscreen=false
	return true

func enter(island: String) -> bool:
	if not await start_boot(island):return false
	if app.screen!="harbor":
		app.go_home()
		if not check(await app.wait_for_page("harbor"),"reach ordinary mother port"):return false
	await click(app.page.get_node_or_null("HomeIslandEntry"))
	if not check(await app.wait_for_page("home"),"normal home island entrance"):return false
	await click(app.page.find_child("IslandAffairs",true,false))
	await frames(5)
	if not await click(app.modal.find_child("InspectIsland_"+island,true,false) if app.modal else null):return false
	await frames(2)
	if not await click(app.modal.find_child("PreviewIslandV2",true,false) if app.modal else null):return false
	var launch:Button=app.modal.find_child("LaunchLittoral",true,false) if app.modal else null
	if not check(is_instance_valid(launch) and not launch.disabled,"ordinary sortie validates "+island):return false
	await click(launch)
	if not check(await app.wait_for_page("battle"),"confirmed ordinary island entry "+island):return false
	app.running=false
	var request:Dictionary=app.economy.state.active_run.get("request",{})
	return check(request.get("mode","")=="raid" and request.get("island",{}).get("npc_id","")==island,"saved action identifies photographed island "+island)

func center_of(building: Dictionary) -> Vector2:
	var polygon: Array=building.get("footprint",[])
	if polygon.is_empty():return Vector2(float(building.get("x",0)),float(building.get("y",0)))
	var point:=Vector2.ZERO
	for value: Dictionary in polygon:point+=Vector2(float(value.x),float(value.y))
	return point/polygon.size()

func center_of_block(points: Array[Vector2],roads: Array,radius: float) -> Vector2:
	var best:=-INF
	var best_center:=Vector2.ZERO
	for a: Vector2 in points:
		for b: Vector2 in points:
			if a.distance_to(b)>radius*1.6:continue
			var center:=(a+b)*.5
			var score:=0.0
			for candidate: Vector2 in points:
				score+=maxf(0,1.-pow(candidate.distance_to(center)/radius,2))
			var nearest:=INF
			for road: Dictionary in roads:
				var vertices: Array=road.get("points",[])
				for ix in range(1,vertices.size()):
					var previous: Dictionary=vertices[ix-1]
					var current: Dictionary=vertices[ix]
					var line_point:=Geometry2D.get_closest_point_to_segment(center,Vector2(previous.x,previous.y),Vector2(current.x,current.y))
					nearest=minf(nearest,center.distance_to(line_point))
			score+=maxf(0.,1.-nearest/radius)*.8
			if score>best:best=score;best_center=center
	return best_center

func street_view_center(world:Control,spots:Array[Vector2],roads:Array) -> Vector2:
	var segments:Array[PackedVector2Array]=[]
	for road:Dictionary in roads:
		var vertices:Array=road.get("points",[])
		for i in range(1,vertices.size()):
			var a:=Vector2(vertices[i-1].x,vertices[i-1].y)
			var b:=Vector2(vertices[i].x,vertices[i].y)
			if not a.is_equal_approx(b):segments.append(PackedVector2Array([a,b]))
	var best:=-INF
	var best_view:=spots.front() as Vector2
	for i in spots.size():
		for j in range(i,spots.size()):
			if spots[i].distance_to(spots[j])>420:continue
			var block:=(spots[i]+spots[j])*.5
			var closest:=block
			var shortest:=INF
			for line:PackedVector2Array in segments:
				var foot:=Geometry2D.get_closest_point_to_segment(block,line[0],line[1])
				var distance:=block.distance_squared_to(foot)
				if distance<shortest:shortest=distance;closest=foot
			for fraction:float in [.45,.8,1.]:
				var center:=block.lerp(closest,fraction)
				var projected:Vector2=world.project(center)/world.size
				var score:=0.
				for point:Vector2 in spots:
					var delta:Vector2=(world.project(point)/world.size-projected).abs()
					if delta.x<.44 and delta.y<.37:
						score+=1.4-.45*delta.x-.35*delta.y
				var road_offset:Vector2=(world.project(closest)/world.size-projected).abs()
				score+=maxf(0.,1.-road_offset.length()/.32)*4.
				if road_offset.length()>.3:continue
				if score>best:best=score;best_view=center
	return best_view

func courtyard_subject(world:Control,roads:Array) -> Dictionary:
	var yards:Node=world.surface.root.find_child("PrivateCourtyards",true,false)
	if not is_instance_valid(yards):return {}
	var chosen:Dictionary={}
	var best:=-INF
	for yard:Node in yards.get_children():
		if not yard.has_meta("parcel_world_bounds"):continue
		var owner:=str(yard.get_meta("owner_plot",""))
		var building:Node3D=world.surface.facilities.get(owner)
		if not is_instance_valid(building):continue
		var house_center:Vector2=world.surface.origin+Vector2(building.position.x,building.position.z)
		var parcel:Rect2=yard.get_meta("parcel_world_bounds")
		var yard_center:=parcel.get_center()
		var nearest:=INF
		for road:Dictionary in roads:
			var path:Array=road.get("points",[])
			for i in range(1,path.size()):
				var a:=Vector2(path[i-1].x,path[i-1].y)
				var b:=Vector2(path[i].x,path[i].y)
				if not a.is_equal_approx(b):
					nearest=minf(nearest,yard_center.distance_to(Geometry2D.get_closest_point_to_segment(yard_center,a,b)))
		# Prefer a yard facing the camera so its tree and walls clear the roof.
		var facing:float=house_center.direction_to(yard_center).dot(Vector2(215,-285).normalized())
		var score:=3.5*facing+2.5*maxf(0.,1.-nearest/135.)+minf(1.,parcel.get_area()/450.)
		if score>best:
			best=score
			chosen={"focus":house_center.lerp(yard_center,.60),"owner":owner,"yard":str(yard.name),"native_building_floors":building.get_meta("native_floors",0),"native_roof_style":building.get_meta("native_roof_style",""),"courtyard_area_m2":parcel.get_area(),"yard_to_road_m":nearest,"courtyards_on_map":yards.get_child_count()}
	return chosen

func capture_land(island: String,source: String) -> void:
	await frames(4)
	var controller=app.battle_controller
	if not check(controller!=null and controller.has_method("set_primary_map"),"land renderer controller "+island):return
	controller.set_primary_map("land");await frames(10)
	var map=controller.ui.get_node("LandWindow/Map")
	var world=map.world3d
	if not check(is_instance_valid(world),"visible actual 3D land "+island):return
	var terrain:Dictionary=map.land
	var town:Dictionary=terrain.get("town",{})
	var buildings:Array=town.get("buildings",[])
	var roads:Array=town.get("roads",[])
	var fallback:=buildings.is_empty()
	if fallback:buildings=terrain.get("buildings",[])
	var spots:Array[Vector2]=[]
	for building:Dictionary in buildings:
		spots.append(center_of(building))
	if not check(not spots.is_empty(),"native building positions "+island):return
	if source.begins_with("ordinary"):
		var district:Button=controller.ui.get_node("FocusMap")
		if not check(district.text=="街区" and is_equal_approx(float(map.zoom),1.),"normal overview offers district before landing on "+island):return
		if not await click(district):return
		var button_span:float=world.statistics().camera_span_m
		if not check(district.text=="概览" and absf(button_span-135.)<.1,"player district button focuses a 135 m view on "+island):return
		await write_frame(island+"-player-district",map,world,spots,terrain,town,roads,fallback,source)
		if not await click(district):return
		if not check(district.text=="街区" and is_equal_approx(float(map.zoom),1.),"second player click restores island overview "+island):return
	# Orthographic span is held across all islands. Center only on locations
	# supplied by native buildings/roads, preserving the actual geography.
	var center:=center_of_block(spots,roads,170.0)
	var native_span:float=maxf(world.surface.frame.size.x,world.surface.frame.size.y)
	map.zoom=clampf(native_span/210.0,1.,40.)
	map.camera_center=center;map._camera_updated();await frames(6)
	var camera_span:float=world.statistics().camera_span_m
	if camera_span>0:
		map.zoom=clampf(map.zoom*camera_span/210.,1.,40.)
		map.camera_center=center;map._camera_updated()
	await write_frame(island,map,world,spots,terrain,town,roads,fallback,source)
	var lanes:Array=terrain.get("terrain",{}).get("roads",[]).duplicate()
	lanes.append_array(roads)
	# A consistent second framing includes the considerable actual distance
	# between the buildings and streets on the larger ordinary islands.
	map.zoom=clampf(native_span/360.,1.,40.)
	map._camera_updated()
	await frames(2)
	map.camera_center=street_view_center(world,spots,lanes)
	map._camera_updated()
	await write_frame(island+"-street",map,world,spots,terrain,town,roads,fallback,source)
	var subject:=courtyard_subject(world,lanes)
	if not check(not subject.is_empty(),"existing courtyard with native building on "+island):return
	var yard_focus:Vector2=subject.focus
	subject.erase("focus")
	map.zoom_at(float(world.statistics().camera_span_m)/76.0,map.size*.5)
	map.camera_center=yard_focus
	map._camera_updated()
	var near_span:float=world.statistics().camera_span_m
	if not check(near_span>=65. and near_span<=85.,"normal map zoom reaches courtyard detail on "+island):return
	await write_frame(island+"-courtyard",map,world,spots,terrain,town,roads,fallback,source,subject)

func write_frame(island:String,map:Control,world:Control,spots:Array[Vector2],terrain:Dictionary,town:Dictionary,roads:Array,fallback:bool,source:String,subject:Dictionary={}) -> void:
	await frames(12)
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	check(image.save_png(output+island+".png")==OK,"real screen capture "+island)
	var viewport: SubViewport=world.viewport
	var scene:Image=viewport.get_texture().get_image()
	check(scene.save_png(output+island+"-terrain.png")==OK,"actual embedded 3D scene "+island)
	var projected:=0
	for spot:Vector2 in spots:
		if Rect2(Vector2.ZERO,world.size).has_point(world.project(spot)):projected+=1
	var native:Dictionary=app.core.view.get("littoral",{}).get("land",{})
	var sidewalk:Node=world.surface.root.find_child("FootwaysAndKerbs",true,false)
	var roadside:Node=world.surface.root.find_child("StreetPolesWiresAndKerbs",true,false)
	var gate_paths:Node=world.surface.details.find_child("WornPathsFromGates",true,false)
	var on_map_roads:Array=terrain.get("terrain",{}).get("roads",[]).duplicate()
	on_map_roads.append_array(roads)
	var road_distance:=INF
	for road:Dictionary in on_map_roads:
		var path:Array=road.get("points",[])
		for i in range(1,path.size()):
			var a:=Vector2(path[i-1].x,path[i-1].y)
			var b:=Vector2(path[i].x,path[i].y)
			if a.is_equal_approx(b):continue
			road_distance=minf(road_distance,world.center.distance_to(Geometry2D.get_closest_point_to_segment(world.center,a,b)))
	shots.append({"island":island,"source":source,"ruleset":str(app.core.view.get("littoral",{}).get("version","")),"tick":app.core.view.get("tick",0),"native_town_buildings":town.get("buildings",[]).size(),"native_town_roads":roads.size(),"facilities":terrain.get("buildings",[]).size(),"frame_uses_facilities":fallback,"center_m":[world.center.x,world.center.y],"nearest_native_road_m":road_distance,"zoom":map.zoom,"camera_span_m":world.statistics().camera_span_m,"projected_building_centers_on_screen":projected,"native_land_fields":native.keys(),"landscape_presentation":terrain.get("landscape",""),"light_presentation":terrain.get("scene_light",""),"surface_has_sidewalk":sidewalk!=null,"surface_has_street_furniture":roadside!=null,"gpu_image_pixels":[scene.get_width(),scene.get_height()]})
	if not subject.is_empty():shots.back()["courtyard"]=subject
	shots.back()["connected_gates"]=int(gate_paths.get_meta("connected_gates",0)) if gate_paths!=null else 0
	shots.back()["forced_world3d"]=OS.has_environment("CAS_WORLD3D")
	print("TERRAIN_CAPTURE ",island," local building candidates ",spots.size()," projected ",projected," span ",world.statistics().camera_span_m)

func close_boot() -> void:
	if is_instance_valid(app):
		app.running=false
		if app.audio:app.audio.shutdown()
		if app.core:app.core.close()
	if is_instance_valid(boot):boot.queue_free()
	app=null;boot=null
	await frames(3)

func finish() -> void:
	if done:return
	done=true
	if is_instance_valid(app):
		if app.audio:app.audio.shutdown()
		if app.core:app.core.close()
	if not output.is_empty():
		var file:=FileAccess.open(output+"capture.json",FileAccess.WRITE)
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"captures":shots,"gpu":RenderingServer.get_video_adapter_name(),"profile_source":SOURCE}, "  "))
		file.close()
	if not temp_dir.is_empty():
		for entry in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(entry))
		DirAccess.remove_absolute(temp_dir)
	print("SOLO_TERRAIN ",checks," checks / ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
