extends MeshInstance3D
## Shots may finish between observations. Animate their recorded endpoints.
var needs_redraw:=false
var strokes: Array[Dictionary] = []
var seen: Dictionary = {}
var ink := StandardMaterial3D.new()
var batch := ImmediateMesh.new()
var last_tick := -1.0

func _ready()->void:
	mesh=batch
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.vertex_color_use_as_albedo=true
	ink.vertex_color_is_srgb=true
	ink.cull_mode=BaseMaterial3D.CULL_DISABLED
	ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA

func reset()->void:
	strokes.clear()
	seen.clear()
	batch.clear_surfaces()
	last_tick=-1.
	needs_redraw=false

func observe(rows:Array, surface, tick:float, budget:int)->void:
	if tick<last_tick or (last_tick>=0. and tick-last_tick>3.):reset()
	last_tick=tick
	for key in seen.keys():
		if tick-float(seen[key])>2.:seen.erase(key)
	for shot:Dictionary in rows:
		var born:=float(shot.get("tick",-100))
		if born>tick+.01 or tick-born>.65 or not bool(shot.get("visible",true)):continue
		if not shot.has("id") or not shot.has("target_x") or not shot.has("target_y"):continue
		var key:=str(shot.get("source",""))+"/"+str(shot.id)
		if seen.has(key):continue
		var family:=str(shot.get("weapon_family_id",shot.get("kind","")))
		if family in ["naval","air_support"]:continue
		seen[key]=born
		needs_redraw=true
		var tower:=not shot.has("operator_id")
		var z:=float(shot.get("launch_altitude_m",0.))+(4.3 if tower else 2.3)
		var start:Vector3=surface.world(Vector2(float(shot.x),float(shot.y)),z)
		var end:Vector3=surface.world(Vector2(float(shot.target_x),float(shot.target_y)),1.)
		if start.distance_squared_to(end)<.01:continue
		var heavy:=family in ["tank_gun","tank","howitzer","rocket","anti_tank","cannon","mortar"]
		var color:=Color("fece55") if str(shot.get("side",""))=="allies" else Color("ff7792")
		if family=="rocket":color=Color("ff983e")
		elif family in ["tank_gun","cannon","tank"]:color=Color("ffbf73")
		elif family=="helicopter_cannon":color=Color("58e3ff")
		elif family in ["machine_gun","burst_turret"]:color=Color("cd9dff")
		var duration:=clampf(start.distance_to(end)/(1100. if heavy else 1700.),.24,.65)
		# Keep the launch readable on the first render even on a slow observation.
		var rocket:=family=="rocket"
		if rocket:
			duration=clampf(start.distance_to(end)/145.,.47,.95)
			start+=(end-start).normalized()*2.5
		if strokes.size()>=budget:
			var victim:=strokes.find_custom(func(s:Dictionary):return not s.get("rocket",false))
			if victim>=0:strokes.remove_at(victim)
			elif rocket:strokes.pop_front()
			else:continue
		strokes.append({"start":start,"end":end,"duration":duration,"age":minf(maxf(0.,tick-born),duration*.4),"color":color,"rocket":rocket,"heavy":heavy,"arc":family in ["howitzer","mortar","grenade"]})

func _point(shot:Dictionary,t:float)->Vector3:
	var at:Vector3=shot.start.lerp(shot.end,t)
	if shot.arc:at.y+=4.*t*(1.-t)*minf(30.,shot.start.distance_to(shot.end)*.12)
	return at

func animate(dt:float, metres_per_pixel:float)->void:
	needs_redraw=false
	if strokes.is_empty():
		if batch.get_surface_count()>0:batch.clear_surfaces()
		return
	batch.clear_surfaces()
	batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES,ink)
	for i in range(strokes.size()-1,-1,-1):
		var shot:Dictionary=strokes[i]
		var t:=clampf(float(shot.age)/float(shot.duration),0.,1.)
		var head:=_point(shot,t)
		var tail:=_point(shot,maxf(0.,t-.30))
		var dir:Vector3=(shot.end-shot.start).normalized()
		var wing:=dir.cross(Vector3.UP)
		if wing.length_squared()<.001:wing=Vector3.RIGHT
		var width:=clampf(metres_per_pixel, .12,3.)*(2.2 if shot.heavy else 1.5)
		for axis:Vector3 in [wing.normalized()*width,Vector3.UP*width]:
			if shot.rocket:
				var plume:=_point(shot,maxf(0.,t-.52))
				_triangle(plume-axis*.9,plume+axis*.9,head,Color(.66,.72,.76,.36),Color(.98,.89,.70,.77))
				_triangle(head-dir*width*4.,head-axis*.65,head+axis*.65,Color("ff781c"),Color("fff7c9"))
			if not shot.arc and t>.12:
				_triangle(shot.start,head-axis*.25,head+axis*.25,Color(shot.color,.06),Color(shot.color,.31))
			_triangle(tail-dir*width,head-axis,head+axis,Color(shot.color,.26),shot.color)
			_triangle(head+dir*width*2.,head-axis,head+axis,Color.WHITE,Color.WHITE)
		shot.age+=dt
		if shot.age>shot.duration:strokes.remove_at(i)
	batch.surface_end()

func _triangle(a:Vector3,b:Vector3,c:Vector3,first:Color,last:Color)->void:
	batch.surface_set_color(first)
	batch.surface_add_vertex(a)
	batch.surface_set_color(last)
	batch.surface_add_vertex(b)
	batch.surface_add_vertex(c)
