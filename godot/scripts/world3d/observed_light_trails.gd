extends MeshInstance3D
## Connect consecutive public marker positions into a tapered world-space ribbon.
## The renderer does not advance a marker or choose its destination.

var _history:Dictionary={}
var _draw_mesh:=ImmediateMesh.new()
var _ink:=StandardMaterial3D.new()
var _tick:=-1.0
const INK_PALETTES:Array[Dictionary]=[
	{"edge":Color("FFF4B8"),"body":Color("D99857")},
	{"edge":Color("E6FFF0"),"body":Color("79B8B3")},
	{"edge":Color("FFEBE3"),"body":Color("D58C85")}
]

func _ready()->void:
	name="ObservedLightTrails"
	mesh=_draw_mesh
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink.vertex_color_use_as_albedo=true
	_ink.vertex_color_is_srgb=true
	_ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_ink.cull_mode=BaseMaterial3D.CULL_DISABLED

func reset()->void:
	_draw_mesh.clear_surfaces()
	_history.clear()
	_tick=-1

func observe(rows:Array, surface, now:float, width:float, limit:int)->void:
	if now<_tick or now-_tick>.6:reset()
	if is_equal_approx(now,_tick):return
	_tick=now
	for row:Dictionary in rows:
		if not row.has("id") or not row.has("x") or not row.has("y") or not bool(row.get("visible",true)):continue
		var id:=str(row.get("source",""))+"/"+str(row.id)
		if not _history.has(id) and _history.size()>=limit:continue
		var point:=Vector2(float(row.x),float(row.y))
		if not point.is_finite():continue
		var position_3d:Vector3=surface.world(point,.85)
		var samples:Array=_history.get(id,[])
		if samples.is_empty() or samples.back().point.distance_squared_to(position_3d)>.002:
			samples.append({"point":position_3d,"time":now})
		_history[id]=samples
	_draw_mesh.clear_surfaces()
	var drawing:=false
	for id:String in _history.keys():
		var samples:Array=_history[id]
		var palette:Dictionary=INK_PALETTES[posmod(hash(id),INK_PALETTES.size())]
		while not samples.is_empty() and (samples.size()>4 or now-float(samples.front().time)>.38):
			samples.pop_front()
		if samples.is_empty():
			_history.erase(id)
			continue
		for i in range(1,samples.size()):
			var end:Vector3=samples[i].point
			var start:Vector3=samples[i-1].point
			if not drawing:
				_draw_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_ink)
				drawing=true
			var fade:=1.0-clampf((now-float(samples[i].time))/.38,0,1)
			var width_m:=maxf(.035,width*fade)
			var axis:Vector3=(end-start).normalized().cross(Vector3.UP)
			if axis.length_squared()<.00001:axis=Vector3.RIGHT
			_segment(start,end,axis.normalized()*width_m,fade,palette)
			_segment(start,end,Vector3.UP*width_m,fade,palette)
	if drawing:_draw_mesh.surface_end()

func _segment(start:Vector3,end:Vector3,wing:Vector3,fade:float,palette:Dictionary)->void:
	var points:=[start-wing*.16,end-wing,end+wing,start-wing*.16,end+wing,start+wing*.16]
	for i in points.size():
		var leading:=i in [1,2,4]
		var color:Color=palette.edge.lerp(palette.body,1.0-fade) if leading else palette.body
		color.a=.90*fade if leading else .32*fade
		_draw_mesh.surface_set_color(color)
		_draw_mesh.surface_add_vertex(points[i])
