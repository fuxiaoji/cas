extends RefCounted
## Reconstructs the appearance of an observed battlefield. All dimensions
## below belong to the art, independent of the simulation's damage radii.

const LIMIT := 24
const SIDES := 20
const SHELL_MATERIAL := preload("res://shaders/fractured_architecture.gdshader")
const EARTH := [Color("534034"), Color("715747"), Color("a18062"), Color("88725b")]
var marks: Array[Dictionary] = []
var _last_event := ""
var _last_time := -1.0
var _earth_material: StandardMaterial3D
var town_marks:=preload("res://scripts/world3d/town_impact_marks.gd").new()

func update_ground(surface, observations: Array, tick: float, low: bool) -> void:
	var changed := false
	if tick < _last_time:
		town_marks.clear()
		for mark in marks:
			mark.mesh.free()
		marks.clear()
		_last_event = ""
		changed = true
	_last_time = tick
	var start := 0
	for i in range(observations.size()-1, -1, -1):
		if str(observations[i].get("id","")) == _last_event and not _last_event.is_empty():
			start = i+1
			break
	for i in range(start, observations.size()):
		var row: Dictionary = observations[i]
		var id := str(row.get("id",""))
		if id.is_empty() or float(row.get("tick",tick)) > tick: continue
		_last_event = id
		var kind := str(row.get("kind",""))
		if kind not in ["naval","mortar","air_strike","tank","artillery","howitzer","shell","cannon"]: continue
		if not bool(row.get("visible",true)) or not row.has("x") or not row.has("y"): continue
		var at := Vector2(float(row.x),float(row.y))
		if not at.is_finite(): continue
		var radius := 4.3 if kind in ["naval","air_strike"] else 2.6
		if not Geometry2D.is_point_in_polygon(at,surface.polygon): continue
		if surface.has_grid and surface.native_grid.water_at(at)>surface.height_at(at)+.02: continue
		if town_marks.observe(surface,at,id,radius*.85,low):continue
		var crowded := false
		for mark in marks:
			if at.distance_to(mark.at)<radius+float(mark.radius):
				crowded = true
				break
		if crowded: continue
		var patch := _earth_patch(surface,at,radius,id.hash())
		surface.root.add_child(patch)
		marks.append({"at":at,"radius":radius,"mesh":patch})
		if marks.size() > (10 if low else LIMIT):
			var oldest: Dictionary = marks.pop_front()
			oldest.mesh.free()
		changed = true
	if changed:
		var holes := PackedVector4Array()
		holes.resize(LIMIT)
		for i in marks.size():
			var p: Vector2 = marks[i].at-surface.origin
			holes[i] = Vector4(p.x,p.y,float(marks[i].radius)*.93,0)
		surface.set_wear_cutouts(holes,marks.size())

func _earth_patch(surface, at:Vector2, radius:float, seed_value:int) -> MeshInstance3D:
	if _earth_material==null:
		_earth_material=StandardMaterial3D.new()
		_earth_material.vertex_color_use_as_albedo=true
		_earth_material.cull_mode=BaseMaterial3D.CULL_DISABLED
		_earth_material.roughness=.98
	var shape:=SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	shape.set_smooth_group(-1)
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var rings:Array[PackedVector3Array]=[]
	var angle_offset:=rng.randf_range(0,TAU)
	for ring in 4:
		var vertices:=PackedVector3Array()
		var fraction:float=[.18,.66,1.01,1.24][ring]
		for i in SIDES:
			var dir:=Vector2.from_angle(angle_offset+TAU*i/SIDES)
			var jitter:=rng.randf_range(.90,1.16) if ring==3 else rng.randf_range(.98,1.02)
			var point:=at+dir*radius*fraction*jitter
			var lift:float=[-.28,-.16,.14,.014][ring]*radius
			vertices.append(surface.world(point,lift))
		rings.append(vertices)
	for i in SIDES:
		var j:=(i+1)%SIDES
		_facet(shape,surface.world(at,-.28*radius),rings[0][i],rings[0][j],EARTH[0])
		for ring in 3:
			var color:Color=EARTH[ring+1].darkened(rng.randf_range(0,.13))
			_facet(shape,rings[ring][i],rings[ring+1][i],rings[ring+1][j],color)
			_facet(shape,rings[ring][i],rings[ring+1][j],rings[ring][j],color)
	shape.generate_normals()
	var node:=MeshInstance3D.new()
	node.name="BrokenGround"
	node.mesh=shape.commit()
	node.material_override=_earth_material
	return node

func _facet(shape:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color)->void:
	for p in [a,b,c]:
		shape.set_color(color)
		shape.add_vertex(p)

func update_facility(facility:Node3D,row:Dictionary)->void:
	var hp:=float(row.get("hp",1))
	var fraction:=hp/maxf(1,float(row.get("max_hp",hp)))
	var stage:=2 if hp<=0 or bool(row.get("destroyed",false)) else 1 if fraction<=.55 else 0
	if int(facility.get_meta("wear_stage",0))==stage:return
	facility.set_meta("wear_stage",stage)
	facility.visible=true
	var bounds:=AABB()
	for item in facility.get_children():
		if item is MeshInstance3D and item.mesh!=null and item.name!=&"LooseMasonry":
			bounds=bounds.merge(item.transform*item.get_aabb())
	var salt:=absi(str(row.get("id","")).hash())%103
	for item in facility.get_children():
		if not item is MeshInstance3D or item.name==&"LooseMasonry":continue
		var part:MeshInstance3D=item
		if not part.has_meta("sound_finish") and part.material_override is StandardMaterial3D:
			part.set_meta("sound_finish",part.material_override)
		var paint:=part.get_meta("sound_finish",null) as StandardMaterial3D if part.has_meta("sound_finish") else null
		if paint==null:continue
		if stage==0:
			part.material_override=paint
			continue
		var broken:=ShaderMaterial.new()
		broken.shader=SHELL_MATERIAL
		broken.set_shader_parameter("paint",paint.albedo_color)
		broken.set_shader_parameter("extent",Vector3(maxf(bounds.size.x,1),maxf(bounds.end.y,1),maxf(bounds.size.z,1)))
		broken.set_shader_parameter("wear",float(stage))
		broken.set_shader_parameter("variant",float(salt))
		part.material_override=broken
	var rubble:=facility.get_node_or_null("LooseMasonry") as MultiMeshInstance3D
	if stage>0 and rubble==null:
		var has_roof:=str(facility.get_meta("art_family","")) in ["warehouse","workshop","command","recycler","dock","medical","barracks","research","power"]
		rubble=_debris(bounds,salt,has_roof)
		facility.add_child(rubble)
	if rubble!=null:
		rubble.visible=stage>0
		rubble.multimesh.visible_instance_count=rubble.multimesh.instance_count if stage==2 else 10

func _debris(bounds:AABB, salt:int, has_roof:bool)->MultiMeshInstance3D:
	var rng:=RandomNumberGenerator.new()
	rng.seed=salt
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=BoxMesh.new()
	batch.instance_count=64 if has_roof else 36
	for i in 36:
		var aspect:=Vector3(rng.randf_range(.48,2.0),rng.randf_range(.24,.74),rng.randf_range(.48,1.45))
		var pos:=Vector3(rng.randf_range(-.40,.40)*bounds.size.x,.28+aspect.y*.45,rng.randf_range(-.40,.40)*bounds.size.z)
		var rotation:=Basis.from_euler(Vector3(rng.randf_range(-.25,.25),rng.randf_range(0,TAU),rng.randf_range(-.26,.26)))
		batch.set_instance_transform(i,Transform3D(rotation.scaled_local(aspect),pos))
		batch.set_instance_color(i,[Color("9c8071"),Color("b6a087"),Color("76574a"),Color("524b43")][i%4])
	# Two fallen roof sections stay readable at an isometric camera distance.
	for panel in range(2 if has_roof else 0):
		var tilt:=Basis.from_euler(Vector3(.27+.13*panel,.46-1.24*panel,.12))
		var rest:=Vector3((panel-.5)*bounds.size.x*.37,.93,panel*2.7-1.4)
		for j in 14:
			var i:=36+panel*14+j
			var timber:=j<2
			var offset:=Vector3(j*2.9-1.45,0,0) if timber else Vector3(float((j-2)%4)-1.6,.17,float((j-2)/4)*1.35-1.5)
			var section:=Vector3(.19,.22,4.9) if timber else Vector3(.94,.18,rng.randf_range(1.2,1.52))
			batch.set_instance_transform(i,Transform3D(tilt.scaled_local(section),rest+tilt*offset))
			batch.set_instance_color(i,Color("534539") if timber else Color("a26b52").darkened(rng.randf_range(.01,.23)))
	var stone:=StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo=true
	var node:=MultiMeshInstance3D.new()
	node.name="LooseMasonry"
	node.multimesh=batch
	node.material_override=stone
	return node
