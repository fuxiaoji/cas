extends "res://tests/solo_terrain_release_review.gd"
## Desktop comparison of the ordinary island view, using each actual HUD entry.
const WARM_FRAMES := 45
const SAMPLE_FRAMES := 180
const DESIGN_SIZE := Vector2i(1600,900)
var records:Array[Dictionary]=[]
var geography:Dictionary={}
var geometry_only:=false

func run() -> void:
	geometry_only=OS.get_environment("CAS_TERRAIN_GEOMETRY_ONLY")=="1"
	output=ProjectSettings.globalize_path("res://../artifacts/solo-terrain-release/performance/")
	DirAccess.make_dir_recursive_absolute(output)
	temp_dir=OS.get_temp_dir().path_join("cas-ordinary-ground-bench-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	OS.unset_environment("CAS_WORLD3D")
	root.content_scale_size=DESIGN_SIZE
	root.size=DESIGN_SIZE
	root.position=Vector2i(5150,5150)
	if not geometry_only:
		if not check(DisplayServer.get_name()!="headless","desktop GPU required"):finish();return
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps=0
		OS.low_processor_usage_mode=false
	for tier:String in (["balanced"] if geometry_only else ["balanced","low"]):
		OS.set_environment("CAS_VISUAL_QUALITY",tier)
		for island:String in ISLANDS:
			if not await enter(island):break
			if not geography.has(island):geography[island]=dimensions(app.core.view.littoral.land,app.core.view)
			if not geometry_only:await benchmark(tier,island)
			await close_boot()
		if not failures.is_empty():break
	finish()

func quantile(values:Array[float],fraction:float)->float:
	if values.is_empty():return 0.
	var ordered:=values.duplicate()
	ordered.sort()
	var i:float=(ordered.size()-1)*fraction
	return lerpf(ordered[floori(i)],ordered[ceili(i)],i-floorf(i))

func footprint(raw:Array)->PackedVector2Array:
	var pts:=PackedVector2Array()
	for p:Dictionary in raw:pts.append(Vector2(p.x,p.y))
	return pts

func area(poly:PackedVector2Array)->float:
	var twice:=0.
	var origin:=poly[0]
	for i in range(1,poly.size()-1):twice+=(poly[i]-origin).cross(poly[i+1]-origin)
	return absf(twice)*.5

func edge_distance(a:PackedVector2Array,b:PackedVector2Array)->float:
	if not Geometry2D.intersect_polygons(a,b).is_empty():return 0.
	var nearest:=INF
	for pair in [[a,b],[b,a]]:
		var from:PackedVector2Array=pair[0]
		var to:PackedVector2Array=pair[1]
		for p:Vector2 in from:
			for i in to.size():
				var foot:=Geometry2D.get_closest_point_to_segment(p,to[i],to[(i+1)%to.size()])
				nearest=minf(nearest,p.distance_to(foot))
	return nearest

func dimensions(land:Dictionary,view:Dictionary)->Dictionary:
	var boundary:=footprint(land.polygon)
	var box:=Rect2(boundary[0],Vector2.ZERO)
	for p in boundary:box=box.expand(p)
	var centers:Array[Vector2]=[]
	var polygons:Array[PackedVector2Array]=[]
	var widths:Array[float]=[]
	var lengths:Array[float]=[]
	var room_records:=0
	var buildings:Array=land.get("town",{}).get("buildings",[])
	for b:Dictionary in buildings:
		var p:=footprint(b.footprint)
		if p.size()<4:continue
		centers.append(center_of(b));polygons.append(p)
		widths.append(p[0].distance_to(p[1]));lengths.append(p[1].distance_to(p[2]))
		if b.get("rooms",[]) is Array:room_records+=b.get("rooms",[]).size()
	var center_nearest:Array[float]=[]
	var edge_nearest:Array[float]=[]
	for i in centers.size():
		var center_gap:=INF
		var wall_gap:=INF
		for j in centers.size():
			if j==i:continue
			center_gap=minf(center_gap,centers[i].distance_to(centers[j]))
			wall_gap=minf(wall_gap,edge_distance(polygons[i],polygons[j]))
		center_nearest.append(center_gap);edge_nearest.append(wall_gap)
	return {"polygon_vertices":boundary.size(),"land_width_m":box.size.x,"land_depth_m":box.size.y,"land_area_m2":area(boundary),"land_native_bounds":land.get("bounds",{}),"battle_view_width_m":view.get("width"),"battle_view_height_m":view.get("height"),"town_buildings":polygons.size(),"native_town_roads":land.get("town",{}).get("roads",[]).size(),"native_building_keys":buildings[0].keys() if not buildings.is_empty() else [],"room_records":room_records,"footprint_width_median_m":quantile(widths,.5),"footprint_depth_median_m":quantile(lengths,.5),"footprint_width_range_m":[widths.min(),widths.max()],"footprint_depth_range_m":[lengths.min(),lengths.max()],"nearest_center_median_m":quantile(center_nearest,.5),"nearest_edge_median_m":quantile(edge_nearest,.5)}

func benchmark(tier:String,island:String)->void:
	var ui=app.battle_controller
	ui.set_primary_map("land");await frames(10)
	var map:Control=ui.ui.get_node("LandWindow/Map")
	var world:Control=map.world3d
	if not check(is_instance_valid(world) and world._visual_quality==tier,"ordinary GPU quality "+tier+" "+island):return
	var lanes:Array=map.land.terrain.get("roads",[]).duplicate()
	lanes.append_array(map.land.town.get("roads",[]))
	var spots:Array[Vector2]=[]
	for building:Dictionary in map.land.town.buildings:spots.append(center_of(building))
	var focus:Button=ui.ui.get_node("FocusMap")
	if not await click(focus):return
	await sample(tier,island,135.,world)
	var subject:=courtyard_subject(world,lanes)
	if not check(not subject.is_empty(),"physical courtyard available "+island):return
	map.zoom_at(float(world.statistics().camera_span_m)/76.,map.size*.5)
	map.camera_center=subject.focus;map._camera_updated()
	await sample(tier,island,76.,world)
	map.zoom_at(float(world.statistics().camera_span_m)/360.,map.size*.5)
	map.camera_center=street_view_center(world,spots,lanes);map._camera_updated()
	await sample(tier,island,360.,world)

func sample(tier:String,island:String,span:float,world:Control)->void:
	if not check(absf(float(world.statistics().camera_span_m)-span)<.1,"actual requested span "+str(span)):return
	await frames(WARM_FRAMES)
	var samples:Array[float]=[]
	var start:=Time.get_ticks_usec()
	var previous:=start
	for i in SAMPLE_FRAMES:
		await process_frame
		var now:=Time.get_ticks_usec()
		samples.append(float(now-previous)/1000.)
		previous=now
	var width:int=world.viewport.size.x
	var height:int=world.viewport.size.y
	var record:Dictionary={"island":island,"tier":tier,"camera_span_m":span,"n":SAMPLE_FRAMES,"warm_frames":WARM_FRAMES,"seconds":float(previous-start)/1000000.,"p50_ms":quantile(samples,.5),"p95_ms":quantile(samples,.95),"max_ms":samples.max(),"average_fps":float(SAMPLE_FRAMES)*1000000./(previous-start),"viewport_resolution":[width,height],"msaa_samples":0 if world.viewport.msaa_3d==Viewport.MSAA_DISABLED else 2 if world.viewport.msaa_3d==Viewport.MSAA_2X else 4,"center_m":[world.center.x,world.center.y],"native_tick":app.core.view.get("tick"),"draw_calls_all_viewports":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"triangles_all_viewports":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"frame_ms":samples}
	var middle:Node=world.surface.details.get_node_or_null("LandscapeGroups")
	record["landscape_groups_present"]=is_instance_valid(middle)
	record["landscape_group_anchors"]=middle.get_meta("anchors_world",PackedVector2Array()).size() if is_instance_valid(middle) else 0
	records.append(record)
	print("TERRAIN_DESKTOP ",island," ",tier," ",span," m: p50=",record.p50_ms," p95=",record.p95_ms)

func finish()->void:
	if done:return
	done=true
	if is_instance_valid(app):
		if app.audio:app.audio.shutdown()
		if app.core:app.core.close()
	if not temp_dir.is_empty():
		for entry in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(entry))
		DirAccess.remove_absolute(temp_dir)
	var metadata:Dictionary={"method":"One serial Windows desktop suite. Ordinary profile copy and actual NPC island entries. Paused opening with live rendering and HUD. Wall-clock process-frame intervals, linear percentiles, no combat advancement. Warm frames excluded; no screenshot during samples.","time_utc":Time.get_datetime_string_from_system(true),"godot":Engine.get_version_info().string,"desktop_gpu":RenderingServer.get_video_adapter_name(),"display_server":DisplayServer.get_name(),"rendering_method":RenderingServer.get_current_rendering_method(),"vsync_actual":DisplayServer.window_get_vsync_mode(),"engine_max_fps":Engine.max_fps,"main_resolution":[root.size.x,root.size.y],"profile_source":SOURCE,"checks":checks,"failures":failures,"geography":geography,"measurements":records}
	var filename:="ordinary-native-geometry.json" if geometry_only else "desktop-frame-times.json"
	if not output.is_empty():
		var f:=FileAccess.open(output+filename,FileAccess.WRITE)
		f.store_string(JSON.stringify(metadata,"  "));f.close()
	print("TERRAIN_DESKTOP ",checks," checks, ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
