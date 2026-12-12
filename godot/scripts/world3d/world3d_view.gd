extends Control
## Display-only adapter. The existing Control owns drag/commands and simulation.
signal camera_changed
const Surface = preload("res://scripts/world3d/world3d_surface.gd")
const Art = preload("res://scripts/tactical_art_v2.gd")
const VisualProfile = preload("res://scripts/world3d/scene_visual_profile.gd")
const CourtyardArt = preload("res://scripts/world3d/home_courtyard_art.gd")
const VehicleArt = preload("res://scripts/world3d/vehicle_art.gd")
@export var low_detail: bool = false
@export var construction_preview:=false
var home_presentation: bool = false
var _visual_quality := "balanced"
var _display_weather_override: String = ""
var land: Dictionary = {}
var playing: bool = false
var zoom: float = 1.0
var center: Vector2 = Vector2.ZERO
var miniature: bool = false
var selected_unit: String = ""
var playback_rate: float = 1.0
var view_mode: String = "land"
var viewport: SubViewport
var container: SubViewportContainer
var world_root: Node3D
var island_fixture_models:Dictionary={}

func _observe_fixtures(rows:Array)->void:
	var seen:Dictionary={}
	for row:Dictionary in rows:
		if row.kind in ["wall","wire"] and row.remaining==0:continue
		var key:String=str(row.kind)+"/"+str(row.id)
		seen[key]=true
		var at:Vector3=surface.world(Vector2(row.x,row.y))
		if not island_fixture_models.has(key):
			var model:Node3D
			if str(row.id).begins_with("residence-") and surface.facilities.has("town:"+str(row.id)):
				model=Node3D.new()
				world_root.add_child(model)
			else:
				model=preload("res://scripts/world3d/island_defense_models.gd").spawn(world_root,row.kind,at)
			var flag:=Label3D.new()
			flag.name="Occupancy"
			flag.text="驻防中"
			flag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			flag.position.y=8
			flag.pixel_size=.045
			model.add_child(flag)
			island_fixture_models[key]=model
		var model:Node3D=island_fixture_models[key]
		model.position=at
		model.get_node("Occupancy").visible=row.get("inside")!=null
	for key in island_fixture_models.keys():
		if not seen.has(key):
			island_fixture_models[key].queue_free()
			island_fixture_models.erase(key)
var camera: Camera3D
var surface = Surface.new()
const SurfaceWear = preload("res://scripts/world3d/battle_surface_wear.gd")
var surface_wear = SurfaceWear.new()
var shot_tracers := preload("res://scripts/world3d/island_shot_tracers.gd").new()
var light_trails := preload("res://scripts/world3d/observed_light_trails.gd").new()
var action_glints := preload("res://scripts/world3d/observed_action_glints.gd").new()
var wheel_ruts := preload("res://scripts/world3d/observed_wheel_ruts.gd").new()
var actor_root: Node3D
var actors: Dictionary = {}
var _models: Dictionary = {}
var _geometry_key: int = 0
var _has_geometry: bool = false
var _clock: float = 0.0
var _last_tick: float = -1.0
var _material_cache: Dictionary = {}
var _animation_budget: float = 0.0
const SceneryEvents = preload("res://scripts/world3d/battlefield_event_art.gd")
var event_motion_strength := 1.0
var _scenery_events: SceneryEvents
var _event_surface_id := 0
var _clouds:Array[MeshInstance3D]=[]
var _cloud_material:ShaderMaterial
var weather:String="clear"
var _chart_metres_per_pixel:float=0.0
var _chart_material:ShaderMaterial
var _environment:Environment
var _weather_reader:=preload("res://scripts/weather_visual.gd").new()
var _weather_look:Dictionary={}
var _lighting_palette:Dictionary={}
var _lighting_key:int=0
var _weather_geometry_key:int=-1
var _rain_overlay:ColorRect
var _rain_material:ShaderMaterial
const MODEL_PATH: String = "res://assets/world3d/vehicles/"
const BODY_HEIGHT_M:float=2.2
const SAMPLE_INTERVAL_S:float=.1
# The approved own-identity walk sheets have been inspected: +screen-X is
# their authored forward direction. World X is NOT screen X in this camera.
const AUTHORED_BODY_FACING:float=1.0

func _ready() -> void:
	_visual_quality = "low" if low_detail else VisualProfile.quality()
	low_detail = _visual_quality == "low"
	if home_presentation:weather=VisualProfile.home_weather()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	container = SubViewportContainer.new();container.name = "World3DDisplay";container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(container);container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);container.stretch = true
	_chart_material=ShaderMaterial.new();_chart_material.shader=preload("res://assets/world3d/shaders/chart_mirror.gdshader");container.material=_chart_material
	viewport = SubViewport.new();viewport.name = "MetreViewport";viewport.own_world_3d = true
	viewport.disable_3d = false;viewport.gui_disable_input = true;viewport.handle_input_locally = false
	VisualProfile.apply_viewport(viewport,container,_visual_quality)
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	container.add_child(viewport)
	world_root = Node3D.new();world_root.name = "NativeMetreWorld";viewport.add_child(world_root)
	var environment := WorldEnvironment.new();var env := Environment.new()
	_environment=env
	env.background_mode = Environment.BG_SKY
	var sky:=Sky.new();var sky_material:=ProceduralSkyMaterial.new()
	sky_material.sky_top_color=Color("70b2d2");sky_material.sky_horizon_color=Color("d2e5dc")
	sky_material.ground_bottom_color=Color("618b95");sky_material.ground_horizon_color=Color("d2e5dc");sky.sky_material=sky_material;env.sky=sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color = Color("b9d7db");env.ambient_light_energy = .20
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR;env.tonemap_exposure=1.0
	env.fog_enabled=not low_detail;env.fog_light_color=Color("b8d9d6");env.fog_density=.00012
	environment.environment = env;world_root.add_child(environment)
	var sun := DirectionalLight3D.new();sun.name="CoastalSun";sun.rotation_degrees=Vector3(-48,-32,0);sun.light_color=Color("fff0ca");sun.light_energy=.65;sun.shadow_enabled=not low_detail;sun.directional_shadow_max_distance=420;sun.shadow_bias=.05;world_root.add_child(sun)
	VisualProfile.apply_environment(env,sun,weather)
	_lighting_palette=VisualProfile.palette(weather)
	camera = Camera3D.new();camera.name="MetreCamera";camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.near=.5;camera.far=1500;camera.current=true;world_root.add_child(camera)
	actor_root=Node3D.new();actor_root.name="StableNativeEntities";world_root.add_child(actor_root)
	world_root.add_child(light_trails)
	world_root.add_child(shot_tracers)
	action_glints.host=self;world_root.add_child(action_glints)
	_cloud_material=ShaderMaterial.new();_cloud_material.shader=preload("res://assets/world3d/shaders/cloud.gdshader");_cloud_material.set_shader_parameter("coverage",.08)
	for index:int in range(2 if low_detail else 4):
		var cloud:=MeshInstance3D.new();var mesh:=PlaneMesh.new();mesh.size=Vector2(180+index*25,110+index*20);cloud.mesh=mesh;cloud.material_override=_cloud_material;cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;world_root.add_child(cloud);_clouds.append(cloud)
	# Draw rain inside the world viewport, behind the ordinary game interface.
	# This uses the same display-only shader as the sea chart's weather layer.
	_rain_overlay=ColorRect.new();_rain_overlay.name="CoastalRainAndMist";_rain_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE;_rain_overlay.hide()
	_rain_material=ShaderMaterial.new();_rain_material.shader=preload("res://shaders/weather_overlay.gdshader");_rain_overlay.material=_rain_material
	viewport.add_child(_rain_overlay);_rain_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if home_presentation:set_weather(weather)
	resized.connect(_resize_viewport)
	_resize_viewport()
	if not land.is_empty():observe(land,playing)

func _resize_viewport() -> void:
	if not is_instance_valid(viewport): return
	# Stretching container owns viewport dimensions; manually assigning warns.
	VisualProfile.apply_resolution_budget(container,_visual_quality)
	_apply_camera()

func observe(value: Dictionary, is_playing: bool = false) -> void:
	var was_playing:bool=playing
	land=value.duplicate();value=land;playing=is_playing
	if not is_instance_valid(world_root):return
	# Only static native geography participates in this key; tick/HP never rebuild it.
	var geography:Dictionary=value.get("geography",{})
	# Lightweight observations keep only the immutable geometry header. Retain
	# the full snapshot for this hash, never reuse a different island's grid.
	if not geography.has("heightfield") and surface.has_grid and str(geography.get("geometry_hash",""))==surface.native_grid.geometry_hash:
		value["geography"]=surface.land.get("geography",{})
		geography=value.geography
	var landscape:=str(value.get("landscape","temperate"))
	var key:int=hash([landscape,value.get("polygon",[]),value.get("terrain",{}),value.get("town",{}),geography.get("geometry_hash",""),geography.has("heightfield"),_static_buildings(value.get("buildings",[])),_static_buildings(value.get("ruins",[]))])
	if not _has_geometry or key!=_geometry_key:
		var old_origin:Vector2=surface.origin
		surface.release();surface=Surface.new();surface.bind(value,low_detail)
		surface.set_meta("battlefield_presentation",not home_presentation and view_mode!="sea")
		surface.set_meta("compact_illustration",construction_preview or (not home_presentation and view_mode=="land"))
		surface.set_meta("landscape",landscape)
		surface.build(world_root)
		surface_wear=SurfaceWear.new()
		light_trails.reset()
		shot_tracers.reset()
		if home_presentation:set_weather(weather)
		_cloud_material.set_shader_parameter("grain",Surface.grain)
		_geometry_key=key;_has_geometry=true
		if center==Vector2.ZERO:center=surface.origin
		if old_origin!=surface.origin:
			for record:Dictionary in actors.values():record.node.free()
			actors.clear()
		_apply_camera()
	if not home_presentation and view_mode=="land":
		_observe_fixtures(value.get("island_fixtures",[]))
		if _display_weather_override.is_empty():
			_observe_atmosphere(value,landscape)
		elif weather!=_display_weather_override or _weather_geometry_key!=_geometry_key:
			set_weather(_display_weather_override)
	var tick:float=float(value.get("tick",0.0))
	if tick<_last_tick:
		for record:Dictionary in actors.values():record.node.free()
		actors.clear()
	var elapsed:float=tick-_last_tick if _last_tick>=0 else 0.0
	_sync_entities(value,elapsed,was_playing)
	_last_tick=tick
	_update_facility_health()
	if not home_presentation and view_mode!="sea":
		surface_wear.update_ground(surface,value.get("impacts",[]),tick,low_detail)
		wheel_ruts.observe(surface,actors,tick,low_detail)
		if not miniature and event_motion_strength>0:
			var width_m:=clampf(camera.size/maxf(size.y,1.0),.14,1.6)
			light_trails.observe(value.get("projectiles",[]),surface,tick,width_m,16 if low_detail else 48)
			shot_tracers.observe(value.get("shots",[]),surface,tick,32 if low_detail else 72)
		else:
			light_trails.reset()
			shot_tracers.reset()
	if miniature:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _static_buildings(rows:Array)->Array:
	var result:Array=[]
	for row:Dictionary in rows:
		result.append({"id":row.get("id",0),"kind":row.get("kind",""),"x":row.get("x",0),"y":row.get("y",0),"cell":row.get("cell",{}),"level":row.get("level",1)})
	return result

func set_camera(position_m:Vector2,new_zoom:float)->void:
	var target_zoom:float=clampf(new_zoom,.5,160.0)
	if center.is_equal_approx(position_m) and is_equal_approx(zoom,target_zoom):return
	center=position_m;zoom=target_zoom;_apply_camera()

func focus_at(point:Vector2)->void:
	center=point;_apply_camera();camera_changed.emit()

func set_miniature(value:bool)->void:
	if miniature==value:return
	miniature=value;_apply_camera()
	if is_instance_valid(viewport):viewport.render_target_update_mode=SubViewport.UPDATE_ONCE if miniature else SubViewport.UPDATE_WHEN_VISIBLE

func set_view_mode(mode:String)->void:
	if mode==view_mode:return
	view_mode=mode;_apply_camera()

func set_chart_camera(position_m:Vector2,metres_per_pixel:float)->void:
	var scale_m:float=maxf(.0001,metres_per_pixel)
	if view_mode=="sea" and center.is_equal_approx(position_m) and is_equal_approx(scale_m,_chart_metres_per_pixel):return
	view_mode="sea";center=position_m;_chart_metres_per_pixel=scale_m;_apply_camera()

var readability_basis:=Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)

func _apply_camera()->void:
	if not is_instance_valid(camera) or surface.polygon.size()<3:return
	if miniature and is_instance_valid(viewport):viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	var span:float=maxf(surface.frame.size.x,surface.frame.size.y)/maxf(.5,zoom)
	if view_mode=="sea" and _chart_metres_per_pixel>0:span=_chart_metres_per_pixel*size.y
	camera.size=maxf(24.0,span)
	var target:Vector3=surface.world(center)
	var distance:float=maxf(80,span)*1.8 if view_mode=="sea" else maxf(433.1,span*1.8)
	# The chart camera can sit tens of kilometres above the sea. Applying the
	# 400-m scenic camera's atmospheric density there hides the entire world.
	if _environment!=null:
		_update_atmospheric_depth(distance,span)
	camera.far=maxf(650.0,distance+span*2.0+300.0)
	if view_mode=="sea":
		camera.position=target+Vector3(0,distance,0);camera.look_at(target,Vector3(0,0,1))
	else:
		camera.position=target+Vector3(215,245,-285).normalized()*distance;camera.look_at(target,Vector3.UP)
	if _chart_material!=null:_chart_material.set_shader_parameter("mirror_x",view_mode=="sea")
	var sun:DirectionalLight3D=world_root.get_node("CoastalSun") as DirectionalLight3D
	sun.shadow_enabled=not low_detail and not miniature and view_mode!="sea" and span<2300
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=distance+minf(520.,span*.65+90.)
	surface.set_detail(not miniature and span<2300,center,span)
	_update_street_lighting()
	if surface.water_material!=null:surface.water_material.set_shader_parameter("chart_view",1.0 if view_mode=="sea" else 0.0)
	for index:int in range(_clouds.size()):
		_clouds[index].visible=not construction_preview and (home_presentation or view_mode!="land" or (not surface.has_grid and span>=430.))
		_clouds[index].position=Vector3(target.x+(index-1.4)*maxf(160,span*.32),target.y+65+index*4,target.z+(index%2-.5)*maxf(180,span*.45))
	if not readability_basis.is_equal_approx(camera.global_basis):
		readability_basis=camera.global_basis
		_update_readability()
	_update_weather_overlay()

func set_weather(value:String)->void:
	# Home's user-selected lighting is only a presentation preference.
	weather=value
	_weather_look=_weather_reader.read({"environment":{"light":"twilight" if value=="dusk" else "night" if value=="night" else "day"},"weather":{"kind":value if value in ["rain","fog"] else "clear"}})
	_lighting_palette=VisualProfile.palette(value)
	if is_instance_valid(world_root) and _environment!=null:
		VisualProfile.apply_palette(_environment,world_root.get_node("CoastalSun"),_lighting_palette)
		_apply_camera()
	_apply_weather_materials()

func set_display_weather_override(value:String)->void:
	# Developer presentation comparison only. Never modify the native weather
	# observation, collision, simulation, or visibility rules.
	if value not in ["","clear","rain","fog","dusk"]:return
	if value==_display_weather_override:return
	_display_weather_override=value
	if value.is_empty():
		_lighting_key=0
		if not land.is_empty():_observe_atmosphere(land,str(land.get("landscape","temperate")))
	elif is_instance_valid(world_root):
		set_weather(value)

func set_display_quality(tier:String)->void:
	# Local renderer rebuild from the same public observation. Preserve the
	# original scene/controller, clock, camera, and game state.
	if tier not in ["low","balanced","high"] or tier==_visual_quality:return
	_visual_quality=tier
	low_detail=tier=="low"
	if not is_instance_valid(viewport):return
	VisualProfile.apply_viewport(viewport,container,tier)
	_has_geometry=false
	if not land.is_empty():observe(land,playing)

func _observe_atmosphere(value:Dictionary,landscape:String)->void:
	var native:Dictionary=value.get("environment",{}).duplicate()
	var light:=str(native.get("light",value.get("scene_light","day")))
	native["light"]="night" if light=="dark" else "twilight" if light=="dusk" else light
	var look:Dictionary=_weather_reader.read({"environment":native,"weather":value.get("weather",{})})
	var key:int=hash([landscape,look])
	if _lighting_key==key and not _weather_look.is_empty():
		# A changed island may have a new water material despite identical weather.
		if _weather_geometry_key!=_geometry_key:_apply_weather_materials()
		return
	_lighting_key=key
	_weather_look=look
	weather=str(look.kind)
	if weather=="clear":weather="night" if float(look.night)>=.9 else "dusk" if float(look.night)>0 else "clear"
	_lighting_palette=VisualProfile.observed_palette(look,landscape)
	var sun:DirectionalLight3D=world_root.get_node("CoastalSun")
	VisualProfile.apply_palette(_environment,sun,_lighting_palette)
	sun.rotation_degrees=Vector3(-30,-42,0) if landscape=="winter" else Vector3(-37,-54,0)
	var span:float=camera.size
	_update_atmospheric_depth(maxf(433.1,span*1.8),span)
	_apply_weather_materials()
	_update_street_lighting()

func _update_atmospheric_depth(distance:float,span:float)->void:
	_environment.fog_enabled=not low_detail and view_mode!="sea"
	var density:float=float(_lighting_palette.get("density",.00012))
	var mist:float=float(_weather_look.get("fog",0.0))
	# Keep clear close-ups crisp without flattening a published fog bank.
	var close_up_fade:float=1.0
	if view_mode=="land" and not home_presentation:close_up_fade=lerpf(lerpf(.24,1.0,smoothstep(100.0,1700.0,span)),1.0,mist)
	_environment.fog_density=density*minf(1.0,433.1/distance)*close_up_fade

func _apply_weather_materials()->void:
	_weather_geometry_key=_geometry_key
	if surface.water_material!=null:
		surface.water_material.set_shader_parameter("sea_state",lerpf(.85,1.8,float(_weather_look.get("roughness",.33))))
		surface.water_material.set_shader_parameter("cloud_cover",float(_weather_look.get("cloud",.18)))
	var sun_visibility:=1.-maxf(float(_weather_look.get("night",0.)),float(_weather_look.get("fog",0.))*.85)
	if is_instance_valid(surface.root):
		var water:=surface.root.get_node_or_null("NativeInlandWater") as MeshInstance3D
		if water:water.material_override.set_shader_parameter("sun_visibility",sun_visibility*(1.-float(_weather_look.get("overcast",0.))*.8))
	if surface.painted_shadows:
		var amount:=lerpf(.54,.24,clampf(float(_weather_look.get("overcast",0.)),0.,1.))
		surface.painted_shadows.material.set_shader_parameter("sunlight",amount*sun_visibility)
	if _cloud_material!=null:_cloud_material.set_shader_parameter("coverage",lerpf(.07,.20,float(_weather_look.get("cloud",.18))))
	_update_weather_overlay()

func _update_weather_overlay()->void:
	if not is_instance_valid(_rain_overlay):return
	var rain:float=float(_weather_look.get("rain",0.0))
	var fog:float=float(_weather_look.get("fog",0.0))
	_rain_overlay.visible=view_mode=="land" and not miniature and (rain>.01 or fog>.05)
	if not _rain_overlay.visible:return
	var heading:float=float(_weather_look.get("heading",0.0))
	_rain_material.set_shader_parameter("rain_amount",rain)
	_rain_material.set_shader_parameter("fog_amount",fog*.82 if low_detail else fog*.28)
	_rain_material.set_shader_parameter("night_amount",float(_weather_look.get("night",0.0)))
	_rain_material.set_shader_parameter("viewport_size",Vector2(viewport.size))
	_rain_material.set_shader_parameter("wind",Vector2(sin(heading),-cos(heading)))
	_rain_material.set_shader_parameter("visual_time",_clock)

func _update_street_lighting()->void:
	if not is_instance_valid(surface.details) or not surface.details.has_meta("street_lamp_sites"):return
	var lighting:=str(land.get("scene_light","day"))
	var active:=lighting in ["night","dark","dusk","twilight"] and not miniature and view_mode=="land" and camera.size<480
	var pool:=surface.details.get_node_or_null("LocalStreetLights") as Node3D
	if not active:
		if pool!=null:pool.hide()
		return
	var sites:Array=surface.details.get_meta("street_lamp_sites")
	var near:Vector3=surface.world(center)
	var last:Vector3=pool.get_meta("last_center",Vector3.INF) if pool!=null else Vector3.INF
	if pool!=null and pool.visible and last.distance_squared_to(near)<49:return
	if pool==null:
		pool=Node3D.new()
		pool.name="LocalStreetLights"
		surface.details.add_child(pool)
		for i in mini(sites.size(),2 if low_detail else 5):
			var lamp:=OmniLight3D.new()
			lamp.light_color=Color("ffd29b")
			lamp.light_energy=.88
			lamp.omni_range=15.0
			lamp.omni_attenuation=1.25
			lamp.shadow_enabled=false
			pool.add_child(lamp)
	pool.show()
	pool.set_meta("last_center",near)
	var sorted:=sites.duplicate()
	sorted.sort_custom(func(a:Vector3,b:Vector3)->bool:return a.distance_squared_to(near)<b.distance_squared_to(near))
	for i in pool.get_child_count():pool.get_child(i).position=sorted[i]

func project(point:Vector2)->Vector2:
	if not is_inside_tree() or not is_instance_valid(camera) or not camera.is_inside_tree() or not is_instance_valid(viewport) or surface.polygon.size()<3:return size*.5
	var p:Vector2=camera.unproject_position(surface.world(point))
	if view_mode=="sea":p.x=viewport.size.x-p.x
	return p*size/Vector2(viewport.size)

func unproject(screen_point:Vector2)->Vector2:
	if not is_inside_tree() or not is_instance_valid(camera) or not camera.is_inside_tree() or not is_instance_valid(viewport):return center
	var pixel:Vector2=screen_point*Vector2(viewport.size)/Vector2(maxf(1,size.x),maxf(1,size.y))
	if view_mode=="sea":pixel.x=viewport.size.x-pixel.x
	var from:Vector3=camera.project_ray_origin(pixel);var direction:Vector3=camera.project_ray_normal(pixel)
	if absf(direction.y)<.000001:return center
	var best_distance:float=INF;var chosen:Vector2=center
	if surface.has_grid or str(land.get("terrain",{}).get("height_model",""))=="inset_edge_blend_v1":
		# Search nearest visible intersection along this ray. No screen-height
		# iteration: steep inset edges can alternate across the zone boundary.
		var highest:float=surface.levels[-1] if not surface.levels.is_empty() else 0.0
		var start:float=maxf(0.0,(highest+1.0-from.y)/direction.y)
		var end:float=maxf(start,(-1.0-from.y)/direction.y)
		var last_t:float=start
		var prior:Vector3=from+direction*last_t
		var last_value:float=prior.y-surface.surface_at(Vector2(prior.x,prior.z)+surface.origin)
		for index:int in range(1,129):
			var at:float=lerpf(start,end,float(index)/128.0)
			var hit:Vector3=from+direction*at
			var value:float=hit.y-surface.surface_at(Vector2(hit.x,hit.z)+surface.origin)
			if last_value>=0.0 and value<=0.0:
				var lo:float=last_t;var hi:float=at
				for iteration:int in range(28):
					var middle:float=(lo+hi)*.5;var test:Vector3=from+direction*middle
					if test.y>surface.surface_at(Vector2(test.x,test.z)+surface.origin):lo=middle
					else:hi=middle
				var final:Vector3=from+direction*((lo+hi)*.5)
				return Vector2(final.x,final.z)+surface.origin
			last_value=value;last_t=at
	# Published v4 has flat native zones. Test each top plane in ray order;
	# a cliff face has no unique command XY and falls back to the ground plane.
	for level:float in surface.levels:
		var distance:float=(level-from.y)/direction.y
		if distance<0 or distance>=best_distance:continue
		var hit:Vector3=from+direction*distance;var point:Vector2=Vector2(hit.x,hit.z)+surface.origin
		if absf(surface.height_at(point)-level)<.01:best_distance=distance;chosen=point
	if best_distance<INF:return chosen
	var fallback:Vector3=from+direction*(-from.y/direction.y)
	return Vector2(fallback.x,fallback.z)+surface.origin

func height_at(point:Vector2)->float:return surface.height_at(point)

func is_point_visible(point:Vector2,tolerance_m:float=.5)->bool:
	if not is_inside_tree() or not is_instance_valid(camera) or not camera.is_inside_tree():return false
	var screen_point:Vector2=project(point)
	if not Rect2(Vector2.ZERO,size).has_point(screen_point) or camera.is_position_behind(surface.world(point)):return false
	return unproject(screen_point).distance_to(point)<=tolerance_m

func visibility_at(point:Vector2)->Dictionary:
	var screen_point:Vector2=project(point);var front:Vector2=unproject(screen_point)
	return {"visible":is_point_visible(point),"screen":screen_point,"nearest_surface":front,"difference_m":front.distance_to(point),"point_height_m":surface.surface_at(point),"front_height_m":surface.surface_at(front)}

func pick_at(point:Vector2)->Dictionary:
	var nearest:float=24.0;var result:Dictionary={}
	for record:Dictionary in actors.values():
		if not record.node.visible:continue
		var row:Dictionary=record.row
		var distance:float=actor_screen_position(row,bool(row.get("_transport",false))).distance_to(point)
		if distance<nearest:nearest=distance;result=row
	return result

func actor_position(row:Dictionary,transport:bool=false)->Vector2:
	var key:String=("transport:" if transport else "entity:")+str(row.get("id",0))
	if actors.has(key):
		var at:Vector3=actors[key].node.position
		return Vector2(at.x,at.z)+surface.origin
	return Vector2(float(row.get("x",0)),float(row.get("y",0)))

func actor_screen_position(row:Dictionary,transport:bool=false)->Vector2:
	var key:String=("transport:" if transport else "entity:")+str(row.get("id",0))
	if actors.has(key):
		var pixel:Vector2=camera.unproject_position(actors[key].node.position)
		if view_mode=="sea":pixel.x=viewport.size.x-pixel.x
		return pixel*size/Vector2(viewport.size)
	return project(actor_position(row,transport))

func _visible(row:Dictionary)->bool:
	if str(row.get("kind","")) in ["parachute_aircraft","transport_aircraft"]:
		if str(row.get("phase","")) in ["on_deck","lost","recovered"] or float(row.get("hp",1))<=0:return false
	if bool(row.get("seated",false)) and str(row.get("vehicle_kind","" )).is_empty():return false
	if str(row.get("phase","")) in ["aboard","embarked","recovered"] or row.get("carried_by")!=null:return false
	return str(row.get("side","allies"))=="allies" or bool(row.get("visible",true)) or (float(row.get("hp",1))<=0 and bool(row.get("known",false)))

func _model_for(row:Dictionary,transport:bool)->String:
	var kind:String=str(row.get("vehicle_kind",""))
	if kind.is_empty() and transport:kind=str(row.get("kind","landing_craft"))
	if kind.is_empty():return ""
	return str({"tank":"cas_tank_cc0","armor":"cas_tank_cc0","amphibious_vehicle":"cas_amphibious_apc","amphibious_wheeled_ifv":"cas_amphibious_apc","amphibious_tracked_gun":"cas_amphibious_apc","ifv":"cas_amphibious_apc","self_propelled_gun":"cas_self_propelled_artillery","howitzer":"cas_self_propelled_artillery","transport_helicopter":"cas_transport_helicopter","helicopter":"cas_transport_helicopter","attack_helicopter":"cas_attack_helicopter","gunship":"cas_attack_helicopter","parachute_aircraft":"procedural_transport_aircraft","transport_aircraft":"procedural_transport_aircraft","aa_turret":"procedural_aa_turret","heavy_lander":"cas_heavy_landing_craft","heavy_landing_craft":"cas_heavy_landing_craft","fast_boat":"cas_fast_assault_boat","kayak":"cas_fast_assault_boat","armored_boat":"cas_landing_craft","landing_craft":"cas_landing_craft"}.get(kind,""))

func _sync_entities(value:Dictionary,elapsed:float=0.0,was_playing:bool=false)->void:
	if not home_presentation and view_mode=="land":
		if not is_instance_valid(_scenery_events):
			_scenery_events = SceneryEvents.new()
			world_root.add_child(_scenery_events)
		var surface_id: int = surface.get_instance_id()
		if _event_surface_id!=surface_id:
			_scenery_events.clear_events()
			_event_surface_id=surface_id
		_scenery_events.observe(value,surface,event_motion_strength,low_detail,miniature)
	elif is_instance_valid(_scenery_events):
		_scenery_events.clear_events()
	var current:Dictionary={}
	var rows:Array=value.get("entities",[]).duplicate()
	for corpse:Dictionary in value.get("corpses",[]):
		var dead:Dictionary=corpse.duplicate();dead["hp"]=0;rows.append(dead)
	for transport:Dictionary in value.get("transports",[]):
		var copy:Dictionary=transport.duplicate();copy["_transport"]=true;rows.append(copy)
	for row:Dictionary in rows:
		var transport:bool=bool(row.get("_transport",false));var id:String=("transport:" if transport else "entity:")+str(row.get("id",0));current[id]=true
		var model_id:String=_model_for(row,transport)
		if not actors.has(id):_add_actor(id,row,model_id)
		var record:Dictionary=actors[id];var node:Node3D=record.node
		if not _visible(row) or str(row.get("status",""))=="recovered":
			node.hide()
			record.row=row
			continue
		var position_m:=Vector2(float(row.get("x",0)),float(row.get("y",0)))
		var target:Vector3=surface.world(position_m)
		var air:bool=bool(row.get("air",false)) or model_id.contains("helicopter")
		if air or model_id.contains("aircraft"):target.y+=maxf(0.0,float(row.get("altitude_m",15.0)))
		elif model_id.contains("landing_craft") or model_id.contains("boat"):target.y=-.10
		var old:Vector3=record.get("target",target)
		var moved:bool=Vector2(target.x-old.x,target.z-old.z).length()>.003
		var old_row:Dictionary=record.row
		var lifecycle_changed:bool=str(old_row.get("phase",""))!=str(row.get("phase","")) or bool(old_row.get("seated",false))!=bool(row.get("seated",false)) or old_row.get("in_vehicle")!=row.get("in_vehicle") or (float(old_row.get("hp",1))>0)!=(float(row.get("hp",1))>0)
		var snap:bool=(not node.visible and _visible(row)) or not bool(record.get("primed",false)) or not playing or not was_playing or elapsed<0 or elapsed>.8 or lifecycle_changed
		# Duplicate UI observations at the same native tick must not restart an
		# interpolation, clear locomotion or switch the walk frame back to idle.
		if snap or elapsed>.00001 or moved:
			record["from"]=target if snap else node.position
			record["target"]=target;record["sample_age"]=0.0
			record["sample_duration"]=maxf(.016,minf(.4,(elapsed if elapsed>.00001 else SAMPLE_INTERVAL_S)/maxf(.1,playback_rate)))
			record["moving"]=moved and not snap and float(row.get("hp",1))>0
			if moved:record["direction"]=Vector2(target.x-old.x,target.z-old.z).normalized()
			if snap:node.position=target
		if playing and elapsed>0. and elapsed<.8 and float(row.get("hp",0))>0. and str(old_row.get("phase",""))=="in_vehicle" and str(row.get("phase",""))=="active" and row.has("deployment_origin"):
			var door:Dictionary=row.deployment_origin
			record["from"]=surface.world(Vector2(float(door.x),float(door.y)),1.1)
			record["sample_age"]=0.
			record["sample_duration"]=.30/maxf(.1,playback_rate)
			node.position=record["from"]
		record["row"]=row;record["primed"]=true
		record["heading"]=deg_to_rad(float(row.get("heading",0.0)))+PI
		if moved and not row.has("heading"):record.heading=atan2(-(target.x-old.x),-(target.z-old.z))
		node.visible=_visible(row) and str(row.get("status",""))!="recovered"
		if record.model!=null:
			if snap:node.rotation.y=float(record.heading)
			var wrecked:bool=float(row.get("hp",1))<=0
			node.rotation.z=.16 if wrecked else 0.0
			var skin:Dictionary=record.get("vehicle_art",{})
			VehicleArt.update_condition(skin,row)
			if snap:VehicleArt.observe_position(skin,node.position,elapsed<0)
			if wrecked!=bool(record.get("wrecked",false)):
				_set_wreck_finish(record.model,wrecked)
				record["wrecked"]=wrecked
		else:
			var dropping:bool=row.get("phase","")=="parachuting" and float(row.get("hp",0))>0
			if dropping and not record.has("canopy"):
				record.canopy=preload("res://scripts/world3d/island_air_art.gd").canopy()
				node.add_child(record.canopy)
			if record.has("canopy"):
				if dropping:
					record["collapse_age"]=-1.
					record.canopy.visible=true
				elif str(old_row.get("phase",""))=="parachuting" and row.get("phase","")=="active":
					record["collapse_age"]=0.
				elif float(record.get("collapse_age",-1.))<0.:
					record.canopy.visible=false
				if dropping:
					var opened:=clampf((52.-float(row.get("altitude_m",0.)))/10.,0.,1.)
					record.canopy.scale=Vector3(.12+.88*opened,.72+.28*opened,.12+.88*opened)
					record.canopy.rotation.z=.085*sin(_clock*2.4+float(record.phase))
			_animate_body(record)
		actors[id]=record
	# Only a real published shot triggers firing; ready_in is a reload timer.
	for shot:Dictionary in value.get("shots",[]):
		var operator:String="entity:"+str(shot.get("operator_id",-1))
		if not actors.has(operator) and str(shot.get("source","")).begins_with("vehicle:"):operator="entity:"+str(shot.source).get_slice(":",1)
		if not actors.has(operator) and str(shot.get("source","")).begins_with("transport:"):operator=str(shot.source)
		if not actors.has(operator):continue
		var record:Dictionary=actors[operator]
		var shot_id:int=int(shot.get("id",0))
		if int(record.get("shot_id",-1))>=shot_id:continue
		record["shot_id"]=shot_id
		if absf(float(value.get("tick",0))-float(shot.get("tick",-100)))<.25:
			record["fire_until"]=_clock+.14
			if record.model!=null:_vehicle_fired(record,shot)
	for id:String in actors.keys():
		if not current.has(id):actors[id].node.free();actors.erase(id)

func warm_exercise_art(battle:Dictionary)->void:
	var identities:Dictionary={}
	var kinds:Dictionary={}
	for group:Dictionary in battle.get("groups",[]):
		identities[group.get("unit_id","")]=true
		kinds[group.get("transport_kind","")]=true
	for row:Dictionary in battle.get("land",{}).get("entities",[]):
		identities[row.get("unit_id","")]=true
	for row:Dictionary in battle.get("land",{}).get("combat_vehicles",[]):
		kinds[row.get("vehicle_kind","")]=true
	for id:String in identities:
		var sources:Dictionary={}
		for frame:Dictionary in Art.entry(id).get("frames",[]):sources[str(frame.get("source",""))]=true
		for source:String in sources:
			if not source.is_empty():Art.texture(source)
	for kind:String in kinds:
		var model_id:=_model_for({"kind":kind},true)
		if model_id.is_empty() or model_id.begins_with("procedural_"):continue
		var path:=MODEL_PATH+model_id+".glb"
		if not _models.has(path) and ResourceLoader.exists(path):_models[path]=load(path)

func _add_actor(id:String,row:Dictionary,model_id:String)->void:
	var anchor:=Node3D.new();anchor.name=id.replace(":","_");actor_root.add_child(anchor)
	var model:Node3D=null;var sprite:Sprite3D=null
	if not model_id.is_empty():
		var path:String=MODEL_PATH+model_id+".glb"
		if model_id.begins_with("procedural_"):model=_procedural_equipment(model_id);anchor.add_child(model)
		else:
			if not _models.has(path):_models[path]=load(path) if ResourceLoader.exists(path) else null
			if _models[path]!=null:model=(_models[path] as PackedScene).instantiate() as Node3D;anchor.add_child(model);_vertex_color(model)
	if model==null:
		sprite=Sprite3D.new();sprite.name="OwnIdentityBody";sprite.billboard=BaseMaterial3D.BILLBOARD_ENABLED;sprite.shaded=false;sprite.alpha_cut=SpriteBase3D.ALPHA_CUT_DISCARD;sprite.alpha_scissor_threshold=.12;sprite.double_sided=true;sprite.no_depth_test=false;anchor.add_child(sprite)
	var record:Dictionary={"node":anchor,"model":model,"sprite":sprite,"model_id":model_id,"row":row,"target":Vector3.ZERO,"from":Vector3.ZERO,"sample_age":0.0,"sample_duration":SAMPLE_INTERVAL_S,"direction":Vector2.ZERO,"moving":false,"walk_time":0.0,"walk_weight":0.0,"phase":float(posmod(int(row.get("id",0)),19))*.193,"primed":false,"reference_height":512.0,"frame_key":"","fallen":null,"fallen_key":null,"rotor":model.find_child("MainRotor",true,false) if model!=null else null}
	if model!=null:
		if model_id=="procedural_transport_aircraft":record["props"]=[model.get_node("PropL"),model.get_node("PropR")]
		if model_id=="cas_attack_helicopter":preload("res://scripts/world3d/island_air_art.gd").gunship_pods(model)
		record["vehicle_art"]=VehicleArt.attach(model,model_id,row)
		var turret:Node3D=model.find_child("Turret",true,false) as Node3D
		record["turret"]=turret;record["turret_rest"]=turret.position if turret!=null else Vector3.ZERO
		record["weapon_age"]=100.0;record["aim_point"]=Vector3.ZERO;record["flash"]=null
	actors[id]=record

func _vehicle_fired(record:Dictionary,shot:Dictionary)->void:
	if float(record.row.get("hp",0))<=0:return
	record["weapon_age"]=0.0
	record["weapon_first_frame"]=true
	record["muzzle_frames"]=3
	record["aim_point"]=surface.world(Vector2(float(shot.get("target_x",record.row.x)),float(shot.get("target_y",record.row.y))))
	record["last_visible_shot"]=shot.duplicate()
	if not is_instance_valid(record.flash):
		var flash:=MeshInstance3D.new();flash.name="AuthoritativeMuzzleFlash";flash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh:=SphereMesh.new();mesh.radius=.27;mesh.height=.54;mesh.radial_segments=8;mesh.rings=3;flash.mesh=mesh
		var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=Color(1,.80,.28);material.emission_enabled=true;material.emission=Color(1,.47,.12);material.emission_energy_multiplier=2;flash.material_override=material
		record.node.add_child(flash);record["flash"]=flash
	var turret:Node3D=record.turret as Node3D
	var direction:Vector3=(record.aim_point-record.node.position).normalized()
	if turret!=null:turret.rotation.y=atan2(-direction.x,-direction.z)-record.node.rotation.y
	_update_vehicle_weapon(record,0)

func _update_vehicle_weapon(record:Dictionary,delta:float)->void:
	if not record.has("weapon_age"):return
	if playing and delta>0:
		if bool(record.get("weapon_first_frame",false)):record["weapon_first_frame"]=false
		else:record.weapon_age=float(record.weapon_age)+delta*maxf(.1,playback_rate)
		if int(record.get("muzzle_frames",0))>0:record["muzzle_frames"]=int(record.muzzle_frames)-1
	var age:float=float(record.weapon_age)
	var turret:Node3D=record.turret as Node3D
	var live:bool=float(record.row.get("hp",0))>0
	if turret!=null:
		if age<2 and live:
			var direction:Vector3=record.aim_point-record.node.position
			turret.rotation.y=lerp_angle(turret.rotation.y,atan2(-direction.x,-direction.z)-record.node.rotation.y,minf(1,delta*12))
		# Recoil belongs to the gun assembly. The body/track anchor never shifts.
		var recoil:float=sin(clampf(age/.24,0,1)*PI)*(.28 if str(record.model_id).contains("artillery") else .16) if age<.24 and live else 0.0
		turret.position=(record.turret_rest as Vector3)+Vector3(sin(turret.rotation.y),0,cos(turret.rotation.y))*recoil
	if is_instance_valid(record.flash):
		record.flash.visible=(age<.14 or int(record.get("muzzle_frames",0))>0) and live and record.node.visible
		if record.flash.visible:
			var forward:Vector3=(record.aim_point-record.node.position);forward.y=0;forward=forward.normalized()
			var barrel_m:float=5.05 if str(record.model_id).contains("tank") else 6.5 if str(record.model_id).contains("artillery") else 4.1 if str(record.model_id).contains("apc") else 3.8
			var height_m:float=2.35 if str(record.model_id).contains("tank") else 2.95 if str(record.model_id).contains("artillery") else 3.0 if str(record.model_id).contains("apc") else .8
			var local:Vector3=record.node.global_basis.inverse()*forward*barrel_m
			local.y=height_m;record.flash.position=local;record.flash.rotation.y=atan2(-forward.x,-forward.z)-record.node.rotation.y
			var strength:float=1.2 if str(record.model_id).contains("artillery") else 1.0 if str(record.model_id).contains("tank") else .6
			record.flash.scale=Vector3(strength,strength,strength*3.2)*clampf(1-age/.18,.55,1)

func _procedural_equipment(id:String)->Node3D:
	if id=="procedural_transport_aircraft":return preload("res://scripts/world3d/island_air_art.gd").aircraft()
	var result:=Node3D.new();result.name=id;result.set_meta("art_status","basic_3d_pending_model_refinement")
	var material:=StandardMaterial3D.new();material.albedo_color=Color("7e978a");material.roughness=.9
	var parts:Array=[{"size":Vector3(3.0,.7,3.0),"at":Vector3(0,.35,0)}, {"size":Vector3(1.4,1.8,1.6),"at":Vector3(0,1.5,0)}, {"size":Vector3(.18,.18,3.5),"at":Vector3(-.45,2.3,-1.4)}, {"size":Vector3(.18,.18,3.5),"at":Vector3(.45,2.3,-1.4)}]
	for part:Dictionary in parts:
		var mesh:=BoxMesh.new();mesh.size=part.size;var node:=MeshInstance3D.new();node.mesh=mesh;node.position=part.at;node.material_override=material;result.add_child(node)
	return result

func _vertex_color(node:Node)->void:
	if node is MeshInstance3D:
		var mesh:MeshInstance3D=node as MeshInstance3D
		for index:int in range(mesh.mesh.get_surface_count()):
			var original:StandardMaterial3D=mesh.get_active_material(index) as StandardMaterial3D
			if original==null:continue
			var id:int=original.get_instance_id()
			if not _material_cache.has(id):
				var material:StandardMaterial3D=original.duplicate() as StandardMaterial3D;material.vertex_color_use_as_albedo=true;material.albedo_color=Color.WHITE;material.vertex_color_is_srgb=false;_material_cache[id]=material
			mesh.set_surface_override_material(index,_material_cache[id])
	for child:Node in node.get_children():_vertex_color(child)

func _set_wreck_finish(model:Node3D,wrecked:bool)->void:
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if part.mesh==null:continue
		for i in part.mesh.get_surface_count():
			var key:=StringName("paint_%d"%i)
			if wrecked:
				var paint:=part.get_active_material(i) as StandardMaterial3D
				if paint==null:continue
				part.set_meta(key,paint)
				var burnt:=paint.duplicate() as StandardMaterial3D
				burnt.albedo_color=Color("6e6560")
				burnt.roughness=1
				burnt.metallic=0
				part.set_surface_override_material(i,burnt)
			elif part.has_meta(key):
				part.set_surface_override_material(i,part.get_meta(key))
				part.remove_meta(key)

func _animate_body(record:Dictionary)->void:
	var sprite:Sprite3D=record.sprite
	if sprite==null:return
	var row:Dictionary=record.row;var id:String=str(row.get("unit_id",""));var state:String="walk" if bool(record.get("moving",false)) else "idle"
	if float(row.get("hp",1))<=0:state="defeated"
	elif str(row.get("order",""))=="search":state="search"
	elif not bool(record.get("moving",false)) and _clock<float(record.get("fire_until",-1)):state="fire"
	if not playing and state=="walk":state="idle"
	record["state"]=state
	if state=="defeated" and _same_fallen_pose(record,id,row):return
	var step_time:float=float(record.walk_time)+float(record.phase)
	var frame:Dictionary=Art.frame(id,state,step_time if state=="walk" else _clock+float(record.phase),int(row.get("id",0)))
	var legacy_walk:bool=frame.is_empty()
	if frame.is_empty():
		if str(row.get("side","allies"))=="allies":
			# Unknown friendly identity stays explicitly unpictured; another recruit
			# or the hostile security sheet is never borrowed as her miniature.
			sprite.visible=false
			if is_instance_valid(record.fallen):record.fallen.hide()
			return
		# Enemy security uses its own registered sheet, never another recruit's image.
		var enemy:Texture2D=Art.texture("res://assets/tactical/sprites/enemy-security-sheet.png")
		if enemy!=null:
			var column:int=3 if state=="defeated" else 2+Art.walk_slot(2,step_time) if state=="walk" else 2+posmod(int((_clock+float(record.phase))*9),2) if state=="fire" else 1 if state=="search" else 0
			var line:int=2 if state=="defeated" or state=="search" else 1 if state=="fire" else 0
			var cell:Vector2=enemy.get_size()/Vector2(4,3)
			frame={"source":"res://assets/tactical/sprites/enemy-security-sheet.png","rect":[column*cell.x,line*cell.y,cell.x,cell.y],"pivot":[cell.x*.5,cell.y*(.80 if state=="defeated" else .96)],"reference_height":cell.y*.93}
		else:return
	var pose:Vector2=Art.walk_scale(id,step_time,float(record.walk_weight),legacy_walk) if state in ["walk","idle"] else Vector2.ONE
	# The sprite's local origin is the authored contact point. Only the visible
	# silhouette settles. Ground sampling and selection use the parent anchor.
	sprite.scale=Vector3(pose.x,pose.y,1.0)
	var texture:Texture2D=sprite.texture
	var rect:Array=frame.get("rect",[]);var pivot:Array=frame.get("pivot",[])
	if rect.size()!=4 or pivot.size()!=2:return
	record["active_frame"]=frame
	var key:String=str(frame.get("source",""))
	var region:=Rect2(float(rect[0]),float(rect[1]),float(rect[2]),float(rect[3]))
	if state!="defeated" and sprite.visible and record.frame_key==key and sprite.region_rect==region:
		_update_body_facing(record)
		return
	if key!=str(record.frame_key) or texture==null:
		texture=Art.texture(key)
		if texture==null:return
	sprite.visible=true
	if key!=str(record.frame_key) or sprite.region_rect!=region:
		sprite.texture=texture;sprite.region_enabled=true;sprite.region_rect=Rect2(float(rect[0]),float(rect[1]),float(rect[2]),float(rect[3]));record.frame_key=key
	# Sprite3D local Y points up, image Y points down. Keep the authored ground pivot fixed.
	record.reference_height=float(frame.get("reference_height",rect[3]))
	_update_body_facing(record)
	sprite.offset=Vector2((float(rect[2])*.5-float(pivot[0]))*(-1.0 if sprite.flip_h else 1.0),float(pivot[1])-float(rect[3])*.5)
	sprite.pixel_size=BODY_HEIGHT_M/maxf(1,float(record.reference_height))
	if state=="defeated":
		sprite.hide();_place_fallen(record,frame,texture)
	else:
		if is_instance_valid(record.fallen):record.fallen.hide()
		sprite.modulate=Color.WHITE

func _update_body_facing(record:Dictionary)->void:
	var direction:Vector2=record.get("direction",Vector2.ZERO)
	if direction.length_squared()<.0001:return
	var right:=camera.global_transform.basis.x
	var horizontal:=right.x*direction.x+right.z*direction.y
	# In sea view the final canvas is mirrored. The sprite is in that canvas too,
	# so using the pre-mirror projection keeps its final face and motion together.
	if absf(horizontal)>.00001:record.sprite.flip_h=horizontal*AUTHORED_BODY_FACING<0
	var frame:Dictionary=record.get("active_frame",{})
	if not frame.is_empty():
		var rect:Array=frame.rect;var pivot:Array=frame.pivot
		record.sprite.offset=Vector2((float(rect[2])*.5-float(pivot[0]))*(-1.0 if record.sprite.flip_h else 1.0),float(pivot[1])-float(rect[3])*.5)

func _same_fallen_pose(record:Dictionary,id:String,row:Dictionary)->bool:
	# Defeat frames depend on identity and seed, never on the animation clock.
	# Avoid stringifying transforms or allocating a new key on each animation tick.
	if not is_instance_valid(record.fallen) or not record.fallen.visible or record.sprite.visible:return false
	var pose: Dictionary = record.fallen_key
	return (pose.unit_id==id and pose.seed==int(row.get("id",0)) and pose.side==row.get("side","allies")
		and pose.direction==record.direction and pose.at==record.node.position
		and pose.basis==camera.global_basis and pose.view==view_mode and pose.surface==surface.get_instance_id())

func _place_fallen(record:Dictionary,frame:Dictionary,texture:Texture2D)->void:
	# The authored defeat image already contains a horizontal pose. It is an SD
	# image, not a flat ground decal: face the camera exactly, just as the living
	# SD image does. Keep depth testing and the same public ground anchor.
	var at:Vector3=record.node.position
	var facing_basis:Basis=camera.global_basis.orthonormalized()
	if not is_instance_valid(record.fallen):
		var fallen:Sprite3D=Sprite3D.new();fallen.name="OwnIdentityFallenLying2D";fallen.billboard=BaseMaterial3D.BILLBOARD_ENABLED;fallen.shaded=false;fallen.alpha_cut=SpriteBase3D.ALPHA_CUT_DISCARD;fallen.alpha_scissor_threshold=.12;fallen.double_sided=true;fallen.no_depth_test=false;fallen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;record.node.add_child(fallen);record["fallen"]=fallen
	var fallen:Sprite3D=record.fallen
	var rect:Array=frame.rect;var pivot:Array=frame.pivot
	fallen.texture=texture
	fallen.region_enabled=true
	fallen.region_rect=Rect2(float(rect[0]),float(rect[1]),float(rect[2]),float(rect[3]))
	var scale_m:float=BODY_HEIGHT_M/maxf(1.,float(frame.get("reference_height",rect[3])))
	fallen.pixel_size=scale_m*1.25
	fallen.flip_h=record.sprite.flip_h
	fallen.offset=Vector2((float(rect[2])*.5-float(pivot[0]))*(-1.0 if fallen.flip_h else 1.0),float(pivot[1])-float(rect[3])*.5)
	fallen.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	fallen.rotation=Vector3.ZERO
	# Only the opaque art bounds need clear the surface; using the whole
	# transparent atlas cell would make the pose needlessly float.
	var bounds:Array=frame.get("body_bounds",frame.get("bounds",[]))
	if bounds.size()!=4:bounds=[0.,0.,float(rect[2]),float(rect[3])]
	var left:float=(float(bounds[0])-float(pivot[0]))*fallen.pixel_size
	var right:float=(float(bounds[0])+float(bounds[2])-float(pivot[0]))*fallen.pixel_size
	var top:float=(float(pivot[1])-float(bounds[1]))*fallen.pixel_size
	var bottom:float=(float(pivot[1])-float(bounds[1])-float(bounds[3]))*fallen.pixel_size
	if fallen.flip_h:
		var prior_left:float=left;left=-right;right=-prior_left
	var lift:float=.08
	# The shader applies this orthographic billboard basis. Keep the original
	# X/Z position, and lift only the drawing enough to avoid clipping on slopes.
	for cx:float in [left,0.5*(left+right),right]:
		for cy:float in [bottom,top]:
			var sample:Vector3=at+facing_basis*Vector3(cx,cy,0)
			lift=maxf(lift,surface_height_at(sample)-sample.y+.05)
	fallen.position=Vector3(0,lift,0)
	var row: Dictionary = record.row
	record.fallen_key={"unit_id":str(row.get("unit_id","")), "seed":int(row.get("id",0)),
		"side":row.get("side","allies"), "direction":record.direction, "at":at,
		"basis":camera.global_basis, "view":view_mode, "surface":surface.get_instance_id()}
	fallen.show()

func surface_height_at(world:Vector3)->float:
	return surface.surface_at(Vector2(world.x,world.z)+surface.origin)

func _update_readability()->void:
	if not is_instance_valid(camera):return
	# A stable world height grows when zooming in. Never force sprites to shrink.
	for record:Dictionary in actors.values():
		if record.sprite!=null:
			(record.sprite as Sprite3D).pixel_size=BODY_HEIGHT_M/maxf(1,float(record.reference_height))
			_update_body_facing(record)
			if str(record.get("state",""))=="defeated":_animate_body(record)

func _update_facility_health()->void:
	for row:Dictionary in land.get("buildings",[]):
		var key:String="building:"+str(row.get("id",0))
		if surface.facilities.has(key):
			var facility:Node3D=surface.facilities[key]
			if home_presentation:
				facility.visible=float(row.get("hp",1))>0 or bool(row.get("destroyed",false))
				var kind:=str(facility.get_meta("native_kind",""))
				var family:=str(facility.get_meta("art_family",""))
				var attachment:=CourtyardArt.attach(facility,"dock" if kind=="dock" else family)
				if attachment!=null:
					var full:=maxf(1.0,float(row.get("max_hp",100)))
					CourtyardArt.set_maintenance(facility,float(row.get("hp",full))<full)
			else:
				surface_wear.update_facility(facility,row)

func _process(delta:float)->void:
	if not is_visible_in_tree():
		return
	if playing:_clock+=delta*maxf(.1,playback_rate)
	if is_instance_valid(camera) and not miniature and shot_tracers.is_inside_tree() and (playing or shot_tracers.needs_redraw):
		shot_tracers.animate(delta if playing else 0.,camera.size/maxf(1.,size.y))
	if is_instance_valid(_rain_overlay) and _rain_overlay.visible:_rain_material.set_shader_parameter("visual_time",_clock)
	if is_instance_valid(_scenery_events) and is_instance_valid(camera):
		if miniature or view_mode!="land" or event_motion_strength<=.001:
			if _scenery_events.visible:
				_scenery_events.clear_events()
				_scenery_events.hide()
		else:
			_scenery_events.show()
			var metres_per_pixel := camera.size/maxf(1.0,size.y)
			_scenery_events.advance(delta*maxf(.1,playback_rate) if playing else 0.0,metres_per_pixel)
	_animation_budget+=delta
	var pose_interval:float=.10 if miniature else .07 if low_detail else 1.0/24.0
	var animate:bool=_animation_budget>=pose_interval
	if animate:_animation_budget=fposmod(_animation_budget,pose_interval)
	var stride_delta:float=delta*clampf(playback_rate,.1,2.0) if playing else 0.0
	for record:Dictionary in actors.values():
		var node:Node3D=record.node
		if not node.visible:continue
		if playing and float(record.sample_age)<float(record.sample_duration) and record["from"]!=record.target:
			record["sample_age"]=float(record.sample_age)+delta
			var blend:float=clampf(float(record.sample_age)/maxf(.001,float(record.sample_duration)),0,1)
			var flight:bool=bool(record.row.get("air",false)) or str(record.model_id).contains("helicopter") or str(record.model_id).contains("aircraft")
			node.position=VehicleArt.display_sample(record["from"] as Vector3,record.target,blend,true) if flight else (record["from"] as Vector3).lerp(record.target,blend)
			# Ground follows the same authoritative triangles during interpolation,
			# instead of cutting below/through an intervening hillside.
			if not bool(record.row.get("air",false)) and not str(record.model_id).contains("helicopter") and not str(record.model_id).contains("aircraft") and not str(record.model_id).contains("craft") and not str(record.model_id).contains("boat"):
				node.position.y=surface.surface_at(Vector2(node.position.x,node.position.z)+surface.origin)
		if record.model!=null:
			if playing:
				var bearing:float=record.heading
				if str(record.model_id)=="cas_attack_helicopter" and float(record.weapon_age)<1.3:
					var aim:Vector3=record.aim_point-node.position
					bearing=atan2(-aim.x,-aim.z)
				node.rotation.y=lerp_angle(node.rotation.y,bearing,minf(1,delta*15))
				for prop:Node3D in record.get("props",[]):prop.rotation.z=fposmod(prop.rotation.z+delta*34,TAU)
			_update_vehicle_weapon(record,delta)
			var rotor:Node3D=record.rotor as Node3D
			var cosmetic_active:bool=playing and node.visible and float(record.row.get("hp",1))>0
			if not miniature or animate:
				var art_delta:float=delta if not miniature else .10
				if rotor!=null and cosmetic_active:rotor.rotation.y=fposmod(rotor.rotation.y+art_delta*37,TAU)
				VehicleArt.advance(record.get("vehicle_art",{}),node.position,cosmetic_active,art_delta,not miniature)
		else:
			if stride_delta>0:
				var walking:bool=bool(record.get("moving",false)) and float(record.row.get("hp",1))>0
				if walking:record.walk_time=float(record.walk_time)+stride_delta
				record.walk_weight=move_toward(float(record.walk_weight),1.0 if walking else 0.0,stride_delta*12.0)
				if animate:_animate_body(record)
			if record.has("canopy") and float(record.get("collapse_age",-1.))>=0. and playing:
				record.collapse_age+=delta*playback_rate
				var fraction:=clampf(float(record.collapse_age)/.42,0.,1.)
				record.canopy.scale=Vector3(1.+fraction*.15,1.-fraction*.96,1.-fraction*.36)
				record.canopy.rotation.z=fraction*.32
				if fraction>=1.:record.canopy.visible=false;record.collapse_age=-1.

func statistics()->Dictionary:
	return {"geometry_build_key":_geometry_key,"actor_count":actors.size(),"origin_m":surface.origin,"units":"metres","low_detail":low_detail,"scope":"display_only","camera_span_m":camera.size if is_instance_valid(camera) else 0.0}

