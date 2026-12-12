extends RefCounted
## Worn ground between a residential gate and a published road. These meshes
## don't create roads, provide movement bonuses, or change collision.
const PATH_SHADER = preload("res://shaders/worn_footpath.gdshader")
var exclusion: Array[Rect2] = []
var wet: Array[PackedVector2Array] = []
var segments: Array[Dictionary] = []

func build(surface, courtyards: Node3D, lanes: Array) -> void:
	for row: Dictionary in surface.land.get("town", {}).get("buildings", []):
		var plot: PackedVector2Array = surface.points(row.get("footprint", []))
		if plot.is_empty(): continue
		var box := Rect2(plot[0], Vector2.ZERO)
		for point in plot: box = box.expand(point)
		exclusion.append(box)
	for box: Rect2 in surface.get_meta("settlement_yard_bounds", []):
		exclusion.append(box)
	for feature: Dictionary in surface.land.get("terrain", {}).get("features", []):
		if feature.get("kind", "") in ["river","swamp","cliff","ford","landing_zone"]:
			wet.append(surface.points(feature.get("polygon", [])))
	var unique := {}
	for lane: Dictionary in lanes:
		var points: PackedVector2Array = surface.points(lane.get("points", []))
		if unique.has(points): continue
		unique[points] = true
		for i in range(1, points.size()):
			if points[i].distance_squared_to(points[i-1]) > 1:
				segments.append({"from":points[i-1], "to":points[i], "half":float(lane.get("width",6))*.5})
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for yard in courtyards.get_children():
		if not yard.has_meta("gate_world"): continue
		var gate: Vector2 = yard.get_meta("gate_world")
		var outward: Vector2 = yard.get_meta("gate_outward")
		var start := gate + outward * 2.2
		var street := _street(surface,start,outward)
		if street == start: continue
		var route := Curve2D.new()
		var approach := street-start
		route.add_point(gate,Vector2.ZERO,outward*minf(7.,approach.length()*.20))
		route.add_point(street,-approach.normalized()*minf(7.,approach.length()*.15))
		route.bake_interval = 2.3
		var line := route.get_baked_points()
		var clear := true
		for i in range(1,line.size()):
			if line[i].distance_squared_to(gate)>5 and not _on_ground(surface,line[i]):
				clear=false
				break
		if not clear: continue
		_strip(mesh,surface,line)
		count += 1
	if count == 0: return
	var mat := ShaderMaterial.new()
	mat.shader = PATH_SHADER
	mat.set_shader_parameter("soil",load("res://assets/world3d/survey_ground/dirt_aerial_03_diffuse.jpg"))
	var climate: String = surface.get_meta("landscape","temperate")
	mat.set_shader_parameter("palette",1 if climate=="winter" else 2 if climate=="arid" else 0)
	surface._materials["gate_footpaths"] = mat
	var art := MeshInstance3D.new()
	art.name = "WornPathsFromGates"
	art.mesh = mesh.commit()
	art.material_override = mat
	art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.set_meta("connected_gates",count)
	surface.details.add_child(art)

func _street(surface, start:Vector2, outward:Vector2) -> Vector2:
	var best := start
	var shortest := 185.
	for segment in segments:
		var mid := Geometry2D.get_closest_point_to_segment(start,segment.from,segment.to)
		var direction := start.direction_to(mid)
		if direction.dot(outward)<-.18: continue
		var end := mid-direction*(float(segment.half)+.75)
		var distance := start.distance_to(end)
		if distance<2.8 or distance>=shortest: continue
		var steps := ceili(distance/3.)
		var clear := true
		for i in range(1,steps+1):
			if not _on_ground(surface,start.lerp(end,float(i)/steps)):
				clear=false
				break
		if clear:
			shortest=distance
			best=end
	return best

func _on_ground(surface, p:Vector2) -> bool:
	for box in exclusion:
		if box.has_point(p): return false
	if not Geometry2D.is_point_in_polygon(p,surface.polygon): return false
	for poly in wet:
		if poly.size()>=3 and Geometry2D.is_point_in_polygon(p,poly): return false
	var height:float=surface.height_at(p)
	if surface.has_grid and height<surface.native_grid.water_at(p)+.04: return false
	return absf(surface.height_at(p+Vector2.RIGHT*1.5)-height)<.7 and absf(surface.height_at(p+Vector2.DOWN*1.5)-height)<.7

func _strip(mesh:SurfaceTool,surface,line:PackedVector2Array) -> void:
	var left:=PackedVector3Array()
	var right:=PackedVector3Array()
	for i in line.size():
		var direction := line[maxi(0,i-1)].direction_to(line[mini(i+1,line.size()-1)])
		var normal := direction.orthogonal()*(1.24+.15*sin(line[i].dot(Vector2(.19,.31))))
		left.append(surface.world(line[i]-normal,.072))
		right.append(surface.world(line[i]+normal,.072))
	for i in range(1,line.size()):
		for pair in [[left[i-1],-1.],[right[i-1],1.],[left[i],-1.],[left[i],-1.],[right[i-1],1.],[right[i],1.]]:
			mesh.set_normal(Vector3.UP)
			mesh.set_uv(Vector2(pair[1],0))
			mesh.add_vertex(pair[0])
