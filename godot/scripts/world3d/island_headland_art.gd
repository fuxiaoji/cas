extends RefCounted
## Decorative cliff shelves and palm copses on the existing temperate coastline.
## All placements are batched once per island. Gameplay never queries this geometry.

func build(s)->void:
	var grid=s.native_grid
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(s.land.get("geography",{}).get("seed",714))+3809
	var sites:Array[Vector2]=[]
	var palms:Array[Transform3D]=[]
	var rocks:Array[Transform3D]=[]
	var cells:Array[Vector2i]=[]
	for y in range(1,grid.rows-1):
		for x in range(1,grid.columns-1):
			cells.append(Vector2i(x,y))
	# Seeded traversal avoids a row of equally spaced ornaments along the shore.
	for i in range(cells.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var hold:=cells[i]
		cells[i]=cells[j]
		cells[j]=hold
	for cell in cells:
		var point:Vector2=grid.origin+Vector2(cell)*grid.cell_size
		var biome:String=grid.biome_at(cell.x,cell.y)
		if biome not in ["forest","woodland","grassland","bush","sand","sea_cliff","cliff","rock","mountain"]:continue
		var height:float=s.height_at(point)
		if height<1.2 or height>29. or s.verge.clearance_at(point)<0:continue
		if sites.any(func(a:Vector2):return a.distance_squared_to(point)<46.*46.):continue
		var seaward:=Vector2.ZERO
		for side in 8:
			var direction:=Vector2.from_angle(side*TAU/8.)
			var off:=point+direction*32.
			if s.height_at(off)<-1. and grid.water_at(off)<.1:
				seaward=direction
				break
		if seaward==Vector2.ZERO:continue
		var rocky:bool=biome in ["cliff","sea_cliff","rock","mountain"] or grid.normal_at(cell.x,cell.y).y<.90
		var placed:=false
		for j in rng.randi_range(3,6):
			var p:=point+seaward.orthogonal()*rng.randf_range(-12.,12.)-seaward*rng.randf_range(-3.,8.)
			if not s._clear_decoration(p,3.5) or s.verge.clearance_at(p)<0:continue
			if s.height_at(p)<grid.water_at(p)+.7:continue
			var blocked:=false
			for feature:Dictionary in s.verge.shapes:
				if feature.kind in ["road","ford","landing_zone","beach"] and feature.bounds.has_point(p) and Geometry2D.is_point_in_polygon(p,feature.shape):
					blocked=true
					break
			if blocked:continue
			var turn:=Basis(Vector3.UP,rng.randf()*TAU)
			if rocky:
				var r:=rng.randf_range(2.1,4.9)
				var scale_m:=Vector3(r*1.38,r*rng.randf_range(.75,1.35),r)
				rocks.append(Transform3D(turn.scaled(scale_m),s.world(p,-.42*r)))
				if s.painted_shadows:s.painted_shadows.boulder(s,p,r)
			else:
				var h:=rng.randf_range(7.0,13.8)
				var bounds:AABB=s._palm_bounds
				var basis:=turn.scaled(Vector3.ONE*h/bounds.size.y)
				var foot:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
				palms.append(Transform3D(basis,s.world(p)-basis*foot))
				if s.painted_shadows:s.painted_shadows.tree(s,p,h,"palm")
			placed=true
		if placed:sites.append(point)
	if not palms.is_empty():
		for part:Dictionary in s._palm_parts:
			s._place_detail_batch(s.details,part.mesh,palms,part.transform,"HeadlandPalms",part.material)
	if not rocks.is_empty():
		s._place_detail_batch(s.details,_granite(),rocks,Transform3D.IDENTITY,"HeadlandGranite")
	if s.painted_shadows:s.painted_shadows.flush(s.details)
	s.details.set_meta("headland_sites",PackedVector2Array(sites))
	s.details.set_meta("headland_instances",Vector2i(palms.size(),rocks.size()))
	if not palms.is_empty():
		var center:Vector3=palms[palms.size()/2].origin
		s.details.set_meta("palm_camera",s.origin+Vector2(center.x,center.z))

func _granite()->ArrayMesh:
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim:=PackedVector3Array()
	for i in 7:
		var angle:=TAU*i/7.
		var r:=.90+.18*sin(i*2.1)
		rim.append(Vector3(cos(angle)*r,0,sin(angle)*r))
	var top:=Vector3(-.13,1.,.07)
	for i in rim.size():
		var a:=rim[i]
		var b:=rim[(i+1)%rim.size()]
		var lower_a:=a+Vector3.UP*(.41+.09*a.x)
		var lower_b:=b+Vector3.UP*(.41+.09*b.x)
		var ledge_a:=a*.78+Vector3(.04,.77+.10*a.z,0)
		var ledge_b:=b*.78+Vector3(.04,.77+.10*b.z,0)
		var side:=Color("b69778") if i%3 else Color("917c70")
		_face(mesh,a,b,lower_b,side.darkened(.23))
		_face(mesh,a,lower_b,lower_a,side.darkened(.23))
		_face(mesh,lower_a,lower_b,ledge_b,side)
		_face(mesh,lower_a,ledge_b,ledge_a,side)
		_face(mesh,ledge_a,ledge_b,top,Color("d7bd8e"))
	var result:=mesh.commit()
	var paint:=StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	paint.roughness=1.
	result.surface_set_material(0,paint)
	return result

func _face(mesh:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color)->void:
	mesh.set_color(color)
	mesh.set_normal((c-a).cross(b-a).normalized())
	for p in [a,b,c]:mesh.add_vertex(p)
