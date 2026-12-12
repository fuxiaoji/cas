extends RefCounted
## Small field margins and roadside thickets at the scale between the yard
## and the island. Scatter is seeded from the published town and streets.
const CELL:=360.
const MIN_SEPARATION:=66.
var anchors:=PackedVector2Array()
var buckets:Dictionary={}
var soil:Dictionary={}
var paths:Dictionary={}
var blocked:Array[Dictionary]=[]
var specs:Dictionary={}
var climate:String
var rng:=RandomNumberGenerator.new()

func build(s)->void:
	if not is_instance_valid(s.verge):return
	climate=str(s.get_meta("landscape","temperate"))
	var parent:=Node3D.new()
	parent.name="LandscapeGroups"
	s.details.add_child(parent)
	var town:Array=s.land.get("town",{}).get("buildings",[])
	var lanes:Array=s.land.get("terrain",{}).get("roads",[]).duplicate()
	lanes.append_array(s.land.get("town",{}).get("roads",[]))
	_cache_models(s)
	_index_paths(s)
	for entry:Dictionary in s.verge.shapes:
		if entry.kind in ["landing_zone","beach","sea","river","ford","swamp","cliff"]:
			blocked.append(entry)
	# Several facing properties can share open land. A minimum separation
	# keeps their thickets from joining into a continuous roadside screen.
	for row:Dictionary in town:
		var plot:PackedVector2Array=s.points(row.get("footprint",[]))
		if plot.is_empty():continue
		var center:=Vector2.ZERO
		for v:Vector2 in plot:center+=v
		center/=float(plot.size())
		rng.seed=absi(hash(plot))+s.verge.seed_value
		for i in 6:
			var side:=Vector2.from_angle(rng.randf()*TAU)
			var offset:=rng.randf_range(58.,142.)
			if _attempt(s,center+side*offset,side.rotated(rng.randf_range(-1.,1.))):break
	var visited:Dictionary={}
	for lane:Dictionary in lanes:
		var line:PackedVector2Array=s.points(lane.get("points",[]))
		var id:=hash(line)
		if line.size()<2 or visited.has(id):continue
		visited[id]=true
		rng.seed=absi(id)+4973+s.verge.seed_value
		var next:=rng.randf_range(41.,141.)
		for i in range(1,line.size()):
			var length:=line[i-1].distance_to(line[i])
			var axis:=line[i-1].direction_to(line[i])
			while next<length:
				var point:=line[i-1]+axis*next
				var side:=1. if rng.randf()<.5 else -1.
				point+=axis.orthogonal()*side*(float(lane.get("width",6))*.5+rng.randf_range(19.,105.))
				_attempt(s,point,axis.rotated(rng.randf_range(-1.02,1.02)))
				next+=rng.randf_range(122.,263.)
			next-=length
	var primary:=anchors.duplicate()
	for origin:Vector2 in primary:
		rng.seed=absi(hash(origin))+s.verge.seed_value+719
		if rng.randf()<.26:
			var direction:=Vector2.from_angle(rng.randf()*TAU)
			_attempt(s,origin+direction*rng.randf_range(90.,171.),direction.rotated(rng.randf_range(-1.8,1.8)))
	var dirt:=StandardMaterial3D.new()
	dirt.vertex_color_use_as_albedo=true
	dirt.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	dirt.cull_mode=BaseMaterial3D.CULL_DISABLED
	dirt.roughness=.96
	for cell:Vector2i in buckets:
		var holder:=Node3D.new()
		holder.name="Field_%d_%d"%[cell.x,cell.y]
		parent.add_child(holder)
		var entries:Dictionary=buckets[cell]
		for key:String in entries:
			var model:Dictionary=specs[key]
			for part:Dictionary in model.parts:
				s._place_detail_batch(holder,part.mesh,entries[key],model.local*part.transform,key,part.material,true)
		if soil.has(cell):
			var field:=MeshInstance3D.new()
			field.name="FieldMarginSoil"
			field.mesh=soil[cell].commit()
			field.material_override=dirt
			field.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(field)
	parent.set_meta("anchors_world",anchors)
	parent.set_meta("biome",climate)

func _index_paths(s)->void:
	var footways:MeshInstance3D=s.details.get_node_or_null("WornPathsFromGates")
	if not is_instance_valid(footways):return
	var points:=footways.mesh.get_faces()
	for i in range(0,points.size()-5,6):
		var a3:Vector3=(points[i]+points[i+1])*.5
		var b3:Vector3=(points[i+2]+points[i+4])*.5
		var a:=Vector2(a3.x,a3.z)+Vector2(s.origin)
		var b:=Vector2(b3.x,b3.z)+Vector2(s.origin)
		var rect:=Rect2(a,Vector2.ZERO).expand(b).grow(5.5)
		for x in range(floori(rect.position.x/32),floori(rect.end.x/32)+1):
			for y in range(floori(rect.position.y/32),floori(rect.end.y/32)+1):
				var cell:=Vector2i(x,y)
				if not paths.has(cell):paths[cell]=[]
				paths[cell].append(rect)

func _clear(s,p:Vector2,r:float)->bool:
	if not s.frame.has_point(p) or not Geometry2D.is_point_in_polygon(p,s.polygon):return false
	if s.verge.clearance_at(p)<0:return false
	for rect:Rect2 in paths.get(Vector2i(floori(p.x/32),floori(p.y/32)),[]):
		if rect.has_point(p):return false
	for entry:Dictionary in blocked:
		if not entry.bounds.grow(r).has_point(p):continue
		var boundary:PackedVector2Array=entry.shape
		if Geometry2D.is_point_in_polygon(p,boundary):return false
		for k in boundary.size():
			var foot:=Geometry2D.get_closest_point_to_segment(p,boundary[k],boundary[(k+1)%boundary.size()])
			if foot.distance_squared_to(p)<r*r:return false
	var h:float=s.surface_at(p)
	if s.has_grid and (not s.native_grid.contains(p) or h<=s.native_grid.water_at(p)+.12):return false
	for offset:Vector2 in [Vector2(-r,0),Vector2(r,0),Vector2(0,r),Vector2(0,-r)]:
		var q:=p+offset
		if s.verge.clearance_at(q)<0 or not Geometry2D.is_point_in_polygon(q,s.polygon):return false
		if s.has_grid and (not s.native_grid.contains(q) or s.height_at(q)<=s.native_grid.water_at(q)+.12):return false
		if absf(s.surface_at(q)-h)>maxf(.8,r*.30):return false
	return true

func _attempt(s,p:Vector2,axis:Vector2)->bool:
	for used:Vector2 in anchors:
		if p.distance_squared_to(used)<MIN_SEPARATION*MIN_SEPARATION:return false
	if not _clear(s,p,8.):return false
	var entries:Dictionary={}
	var lateral:=axis.orthogonal()
	if climate=="winter":
		var trees:=rng.randi_range(3,8)
		for i in trees:
			var where:=p+axis*rng.randf_range(-19.,19.)+lateral*rng.randf_range(-11.6,11.6)
			var pine:=i==1 or (i==3 and rng.randf()<.35)
			var h:=rng.randf_range(9.,16.7) if pine else rng.randf_range(6.3,13.8)
			_put(s,entries,"Spruce" if pine else "Bare",where,Vector3.ONE*h,rng.randf()*TAU)
		if rng.randf()<.48:
			var start:=p+lateral*rng.randf_range(7.,13.)
			var turn:=axis.rotated(rng.randf_range(-.6,.6))
			for i in rng.randi_range(3,6):
				if i==2 and rng.randf()<.62:continue
				_put(s,entries,"SplitRail",start+turn*4.5*i,Vector3.ONE,-turn.angle())
	elif climate=="arid":
		# Exposed stones follow short wind-scoured swales, with bare gaps.
		var count:=rng.randi_range(7,15)
		var curve:=rng.randf_range(-8.5,8.5)
		var extent:=rng.randf_range(19.,53.)
		var spur:=rng.randf_range(.8,4.7)
		for i in count:
			var t:=float(i)/maxi(1,count-1)
			var where:=p+axis*(t-.5)*extent+lateral*(sin(t*PI)*curve+rng.randf_range(-spur,spur))
			var h:=rng.randf_range(.85,2.6) if i%4 else rng.randf_range(2.8,4.9)
			_put(s,entries,"Stone%d"%(i%3),where,Vector3(h*1.63,h*.77,h*1.09),rng.randf()*TAU)
			if i%4==0:
				_put(s,entries,"Stone%d"%((i+1)%3),where+axis*rng.randf_range(1.6,3.5)-lateral*rng.randf_range(1.8,3.3),Vector3(h*1.04,h*.45,h*.73),rng.randf()*TAU)
		for i in rng.randi_range(2,5):
			var where:=p+axis*rng.randf_range(-12.,12.)+lateral*rng.randf_range(3.,9.)
			var h:=rng.randf_range(1.9,3.4)
			_put(s,entries,"DryScrub",where,Vector3(h*1.4,h,h*1.24),rng.randf()*TAU)
	else:
		var count:=rng.randi_range(6,12)
		for i in count:
			if i==3 or (i>5 and rng.randf()<.19):continue
			var h:=rng.randf_range(2.35,4.35)
			var where:=p+axis*((i-count*.5)*4.4)+lateral*(sin(i*.49)*2.4+rng.randf_range(-1.,1.))
			_put(s,entries,"Hedge%d"%(i%2),where,Vector3(h*1.22,h,h*.88),-axis.angle())
		for j in rng.randi_range(1,3):
			var where:=p+axis*rng.randf_range(-15.,15.)+lateral*rng.randf_range(3.,9.)
			_put(s,entries,"Broadleaf",where,Vector3.ONE*rng.randf_range(7.4,13.1),rng.randf()*TAU)
	if entries.is_empty():return false
	var id:=Vector2i(floori(p.x/CELL),floori(p.y/CELL))
	if not buckets.has(id):buckets[id]={}
	for key:String in entries:
		if not buckets[id].has(key):buckets[id][key]=[]
		buckets[id][key].append_array(entries[key])
	_margin_soil(s,id,p,axis)
	anchors.append(p)
	return true

func _margin_soil(s,id:Vector2i,p:Vector2,axis:Vector2)->void:
	# A weathered surface underneath each group ties the plant/stone silhouettes
	# to the existing land. Both feathered sides end before obstructed ground.
	var n:=axis.orthogonal()
	var length:=rng.randf_range(24.,48.) if climate!="winter" else rng.randf_range(18.,32.)
	var width:=rng.randf_range(2.8,5.8) if climate!="winter" else rng.randf_range(5.1,9.3)
	var tint:=Color("af9771") if climate=="arid" else Color("a7b2b3") if climate=="winter" else Color("948667")
	var bow:=rng.randf_range(-4.1,4.1)
	var stations:Array=[]
	var palette:Array=[]
	for i in 10:
		var t:=float(i)/9.
		var at:=p+axis*(t-.5)*length+n*(sin(PI*t)*bow+sin(float(i)*.91)*.89)
		var strength:=pow(maxf(.005,sin(PI*t)),.68)
		var w:=width*strength*rng.randf_range(.75,1.21)
		var points:=PackedVector3Array()
		var colors:=PackedColorArray()
		for v:float in [-1.,-.38,.09,.47,1.]:
			var point:=at+n*v*w
			if not _clear(s,point,.92):
				points.clear()
				break
			points.append(s.world(point,.082))
			var shade:=tint.darkened(.13+.20*(1.-absf(v))).lightened(rng.randf_range(0.,.13))
			shade.a=0. if absf(v)>.99 else (.23 if climate=="winter" else .48)*strength*rng.randf_range(.64,1.)
			colors.append(shade)
		stations.append(points)
		palette.append(colors)
	for i in range(1,stations.size()):
		if stations[i].size()!=5 or stations[i-1].size()!=5:continue
		if absf(stations[i][2].y-stations[i-1][2].y)>1.5:continue
		if not soil.has(id):
			var builder:=SurfaceTool.new()
			builder.begin(Mesh.PRIMITIVE_TRIANGLES)
			soil[id]=builder
		var st:SurfaceTool=soil[id]
		for j in 4:
			for corner:Vector2i in [Vector2i(i-1,j),Vector2i(i,j),Vector2i(i-1,j+1),Vector2i(i-1,j+1),Vector2i(i,j),Vector2i(i,j+1)]:
				st.set_normal(Vector3.UP)
				st.set_color(palette[corner.x][corner.y])
				st.add_vertex(stations[corner.x][corner.y])

func _put(s,entries:Dictionary,key:String,p:Vector2,size:Vector3,turn:float)->void:
	var clearance:=maxf(2.3,minf(5.5,size.y*.48))
	if not _clear(s,p,clearance):return
	if not entries.has(key):entries[key]=[]
	var basis:=Basis(Vector3.UP,turn)*Basis.from_scale(size)
	entries[key].append(Transform3D(basis,s.world(p,-.065)))

func _catalog(src:Dictionary)->Dictionary:
	var box:AABB=src.bounds
	var basis:=Basis.from_scale(Vector3.ONE/maxf(.01,box.size.y))
	return {"parts":src.parts,"local":Transform3D(basis,-(basis*Vector3(box.get_center().x,box.position.y,box.get_center().z)))}

func _mesh_spec(mesh:Mesh)->Dictionary:
	return {"parts":[{"mesh":mesh,"transform":Transform3D.IDENTITY,"material":null}],"local":Transform3D.IDENTITY}

func _cache_models(s)->void:
	if climate=="arid":
		for i in 3:specs["Stone%d"%i]=_catalog(s._prop_meshes[i+2])
		specs.DryScrub=_mesh_spec(s.verge.meshes.twig)
	elif climate=="winter":
		specs.Bare=_mesh_spec(s.verge.meshes.sapling)
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.verge._tube(st,Vector3.ZERO,Vector3.UP,.039,.005,Color("75644f"))
		for k in 6:
			var tier:=float(k)/6.
			var y:=.30+tier*.63
			var radius:=.262*(1.-tier*.86)
			for arm in 9:
				var a:=TAU*arm/9.+k*.83
				var radial:=Vector3(cos(a),0,sin(a))
				var flank:=Vector3(-radial.z,0,radial.x)
				var reach:=radius*(.85+.2*sin(k*3.1+arm*2.91))
				var apex:=Vector3(0,y+.121,0)
				var mid:=radial*reach*.50+Vector3.UP*(y+.018)
				var tip:=radial*reach+Vector3.UP*(y-.14*reach)
				var left:=mid-flank*reach*.37
				var right:=mid+flank*reach*.31
				s.verge._triangle(st,apex,left,tip,Color("446152"))
				s.verge._triangle(st,apex,tip,right,Color("617968"))
				s.verge._triangle(st,tip,left,right,Color("374d45"))
				if (arm+k)%3!=0:
					s.verge._triangle(st,apex+Vector3.UP*.006,left.lerp(mid,.31)+Vector3.UP*.006,tip.lerp(mid,.23)+Vector3.UP*.008,Color("bfcfc5"))
		specs.Spruce=_mesh_spec(s.verge._mesh(st))
		var rail:=SurfaceTool.new()
		rail.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x:float in [-2.15,2.15]:
			s.verge._tube(rail,Vector3(x,-.16,0),Vector3(x+.10,1.38,-.07),.128,.089,Color("7e6a58"))
		for y:float in [.49,.97]:
			s.verge._tube(rail,Vector3(-2.15,y,0),Vector3(2.20,y+.10,-.06),.131,.10,Color("8f8070"))
		specs.SplitRail=_mesh_spec(s.verge._mesh(rail))
	else:
		for i in 2:specs["Hedge%d"%i]=_catalog(s._prop_meshes[i])
		specs.Broadleaf=_catalog(s._tree_meshes[1])
