extends Node3D
## Scenic undergrowth only. Ground, water, plots and roads come from the observed map.
const CELL := 48.0
var terrain: WeakRef
var climate: String
var low: bool
var chunks: Dictionary
var shapes: Array[Dictionary] = []
var plots: Array[Rect2] = []
var roads: Array[Dictionary] = []
var yard_patches: Array[Vector2] = []
var strand_patches: Array[Vector2] = []
var meshes: Dictionary
var last_cell := Vector2i(2147483647,0)
var last_radius := -1
var seed_value := 0
var coarse_canopies := false
var alternate_leaf_meshes:Dictionary={}
var leaf_paint:ShaderMaterial
var _painting_leaf:=false

func prepare(surface) -> void:
	terrain = weakref(surface)
	climate = str(surface.get_meta("landscape","temperate"))
	low = surface._low
	seed_value = int(surface.land.get("geography",{}).get("seed",714))
	name = "BattleVerge"
	for courtyard: Rect2 in surface.get_meta("settlement_yard_bounds", []):
		plots.append(courtyard)
	for row in surface.land.get("terrain",{}).get("features",[]):
		var shape: PackedVector2Array = surface.points(row.get("polygon",[]))
		if shape.size()>2:
			shapes.append({"kind":str(row.get("kind","")),"shape":shape,"bounds":_bounds(shape)})
	var lanes: Array = surface.land.get("terrain",{}).get("roads",[]).duplicate()
	lanes.append_array(surface.land.get("town",{}).get("roads",[]))
	for row in lanes:
		var line: PackedVector2Array = surface.points(row.get("points",[]))
		var margin: float = float(row.get("width",6))*.5+1
		for i in range(line.size()-1):
			roads.append({"from":line[i],"to":line[i+1],"bounds":Rect2(line[i],Vector2.ZERO).expand(line[i+1]).grow(margin+4),"clear":margin})
	for row in surface.land.get("town",{}).get("buildings",[]):
		var shape: PackedVector2Array = surface.points(row.get("footprint",[]))
		if shape.size()>2: plots.append(_bounds(shape).grow(1.15))
	for key: String in surface.facilities:
		var facility: Node3D=surface.facilities[key]
		var p: Vector2=surface.origin+Vector2(facility.position.x,facility.position.z)
		var footprint: Vector2=facility.get_meta("footprint_m",Vector2(22,22))
		footprint*=Vector2(absf(facility.scale.x),absf(facility.scale.z))
		var rect:=Rect2(p-footprint*.5,footprint).grow(1.25)
		plots.append(rect)
		if str(facility.get_meta("art_family",""))=="warehouse":
			for side in [-1,1]:
				yard_patches.append(p+Vector2(side*(rect.size.x*.5+2.2),rect.size.y*.31))
				yard_patches.append(p+Vector2(side*(rect.size.x*.5+3.5),-rect.size.y*.23))
	if surface.has_grid:
		var grid=surface.native_grid
		for y:int in range(1,grid.rows-1,2):
			for x:int in range(1,grid.columns-1,2):
				if grid.biome_at(x,y)!="sand":continue
				var p:Vector2=grid.origin+Vector2(x,y)*grid.cell_size
				if surface.height_at(p)<grid.water_at(p)+.2:continue
				var spaced:=true
				for other:Vector2 in strand_patches:
					if p.distance_squared_to(other)<16.5*16.5:
						spaced=false
						break
				if spaced:strand_patches.append(p)
	_make_meshes()
	if climate=="temperate":
		leaf_paint=ShaderMaterial.new()
		leaf_paint.shader=preload("res://shaders/island_leaf_paint.gdshader")
		leaf_paint.set_shader_parameter("grain",surface.grain)
		for i in surface._tree_meshes.size():
			surface._tree_meshes[i]=_leaf_variants(i,false)
		for i in mini(2,surface._prop_meshes.size()):
			surface._prop_meshes[i]=_leaf_variants(i,true)

func _bounds(poly: PackedVector2Array) -> Rect2:
	var rect:=Rect2(poly[0],Vector2.ZERO)
	for q:Vector2 in poly:rect=rect.expand(q)
	return rect

func show_near(near: bool,focus: Vector2,span: float) -> void:
	visible=near and span<=(180 if low else 290)
	if not visible:return
	var cell:=Vector2i(floori(focus.x/CELL),floori(focus.y/CELL))
	var radius:=clampi(ceili(span*.86/CELL),1,3 if low else 4)
	if cell==last_cell and radius==last_radius:return
	last_cell=cell;last_radius=radius
	var surface=terrain.get_ref()
	var retain:bool=surface.has_grid and maxf(surface.frame.size.x,surface.frame.size.y)<=1024.
	var keep: Dictionary={}
	for j in range(-radius,radius+1):
		for i in range(-radius,radius+1):
			var id:=cell+Vector2i(i,j)
			if not surface.frame.intersects(Rect2(Vector2(id)*CELL,Vector2.ONE*CELL)):continue
			keep[id]=true
			if not chunks.has(id):chunks[id]=_chunk(id)
			else:chunks[id].show()
	for id in chunks.keys():
		if not keep.has(id):
			if retain:chunks[id].hide()
			else:
				chunks[id].free()
				chunks.erase(id)

func _classification(s,point:Vector2)->String:
	if not s.frame.has_point(point):return ""
	if s.has_grid:
		if not s.native_grid.contains(point):return ""
		var cell:Vector2=(point-s.native_grid.origin)/s.native_grid.cell_size
		var kind:String=s.native_grid.biome_at(clampi(roundi(cell.x),0,s.native_grid.columns-1),clampi(roundi(cell.y),0,s.native_grid.rows-1))
		if kind in ["sea","river","swamp","cliff","sea_cliff","rock"] or s.height_at(point)<s.native_grid.water_at(point)+.07:return ""
		return kind if Geometry2D.is_point_in_polygon(point,s.polygon) else ""
	if not Geometry2D.is_point_in_polygon(point,s.polygon):return ""
	var kind:="grass"
	for row in shapes:
		if not row.bounds.has_point(point) or not Geometry2D.is_point_in_polygon(point,row.shape):continue
		if row.kind in ["river","ford","road","cliff","swamp"]:return ""
		if row.kind=="beach":kind="sand"
		elif row.kind in ["forest","bush"] and kind!="sand":kind="forest"
	return kind

func clearance_at(point:Vector2) -> int:
	for rect in plots:
		if rect.has_point(point):return -1
	var on_edge:=0
	for row in roads:
		if not row.bounds.has_point(point):continue
		var d:=point.distance_to(Geometry2D.get_closest_point_to_segment(point,row.from,row.to))
		if d<row.clear:return -1
		if d<row.clear+3.5:on_edge=1
	return on_edge

func _chunk(id:Vector2i)->Node3D:
	var s=terrain.get_ref()
	var parent:=Node3D.new()
	parent.name="Verge_%d_%d"%[id.x,id.y]
	add_child(parent)
	var rect:=Rect2(Vector2(id)*CELL,Vector2.ONE*CELL)
	if not s.frame.intersects(rect):return parent
	var groups:Dictionary={}
	for k in ["ear","twig","wood","sapling","bush","stone"]:groups[k]=[]
	var rng:=RandomNumberGenerator.new()
	var chunk_seed:=seed_value+id.x*28319+id.y*97417
	for i in range(2 if low else 5):
		rng.seed=chunk_seed+i*18797
		var anchor:=rect.position+Vector2(rng.randf(),rng.randf())*CELL
		_patch(s,anchor,groups,rng,false)
	for anchor:Vector2 in yard_patches:
		if rect.has_point(anchor):
			rng.seed=chunk_seed+floori(anchor.x)*3461+floori(anchor.y)
			_patch(s,anchor,groups,rng,true)
	for anchor:Vector2 in strand_patches:
		if rect.has_point(anchor):
			rng.seed=chunk_seed+floori(anchor.x)+floori(anchor.y)*2621
			_patch(s,anchor,groups,rng,false)
	for k in ["ear","twig","wood","sapling"]:
		if not groups[k].is_empty():s._place_detail_batch(parent,meshes[k],groups[k],Transform3D.IDENTITY,"Verge_"+str(k),null,k=="sapling")
	for pair in [["bush",posmod(id.x*7+id.y,2)],["stone",2]]:
		var k:String=pair[0]
		if groups[k].is_empty() or s._prop_meshes.size()<=pair[1]:continue
		var spec:Dictionary=s._prop_meshes[pair[1]]
		var box:AABB=spec.bounds
		var normalization:=Basis.IDENTITY.scaled(Vector3.ONE/maxf(.01,box.size.y))
		var local:=Transform3D(normalization,-(normalization*Vector3(box.get_center().x,box.position.y,box.get_center().z)))
		for part in spec.parts:s._place_detail_batch(parent,part.mesh,groups[k],local*part.transform,"Verge_"+k,part.material,false)
	return parent

func _patch(s,anchor:Vector2,groups:Dictionary,rng:RandomNumberGenerator,yard:bool)->void:
	var kind:=_classification(s,anchor)
	var edge:=clearance_at(anchor)
	if kind.is_empty() or edge<0:return
	var sandy:=kind in ["sand","beach","landing_zone"]
	var woodland:=kind in ["forest","woodland","bush"]
	var heading:=rng.randf()*TAU
	var direction:=Vector2.from_angle(heading)
	var natural_density:=2 if sandy or climate=="arid" else 4
	var count:=5 if yard or edge==1 else natural_density
	if low:count=maxi(1,ceili(count*.5))
	for j in count:
		var p:=anchor+direction*rng.randf_range(-2.6,2.6)+direction.orthogonal()*rng.randf_range(-.85,.85)
		if _classification(s,p)!=kind or clearance_at(p)<0:continue
		var slope:=Vector2(s.height_at(p+Vector2(1,0))-s.height_at(p-Vector2(1,0)),s.height_at(p+Vector2(0,1))-s.height_at(p-Vector2(0,1))).length()*.5
		if slope>.65:continue
		var k:="ear"
		var height:=rng.randf_range(.62,1.12) if not yard else rng.randf_range(.48,.87)
		if j==0:
			if sandy:
				k="wood" if rng.randf()<.56 else "stone"
				height=rng.randf_range(.98,1.42) if k=="wood" else rng.randf_range(.45,.81)
			elif woodland and not yard and edge==0 and rng.randf()<.35:
				k="sapling";height=rng.randf_range(1.8,3.0)
			elif climate=="winter" or climate=="arid":
				k="twig";height=rng.randf_range(.7,1.25)
			elif rng.randf()<.7:
				k="bush";height=rng.randf_range(.55,1.02)
			else:
				k="stone";height=rng.randf_range(.24,.54)
		elif (climate=="winter" or woodland) and j==1:k="twig"
		var basis:=Basis(Vector3.UP,heading+rng.randf_range(-.5,.5)).scaled(Vector3.ONE*height)
		groups[k].append(Transform3D(basis,s.world(p,.025)))

func _make_meshes()->void:
	var bark:=Color("71634f") if climate!="winter" else Color("655e59")
	var wood:=Color("a49b86") if climate!="winter" else Color("bab4a8")
	var blades:=Color("71804e") if climate=="temperate" else Color("948269") if climate=="arid" else Color("9f937c")
	var seedhead:=Color("baa96e") if climate!="winter" else Color("b5a994")
	var grass:=SurfaceTool.new();grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var angle:=i*2.4
		var radial:=Vector3(cos(angle),0,sin(angle))
		var p:=radial*(.13+i%3*.14)
		var top:=p+radial*(.22+(i%4)*.09)+Vector3.UP*(.45+(i%5)*.09)
		var side:=Vector3(-radial.z,0,radial.x)*.079
		_triangle(grass,p-side,p+side,p.lerp(top,.52)+side*.5,blades.darkened(i%3*.07))
		_triangle(grass,p-side,p.lerp(top,.52)+side*.5,top,blades)
		if i%3==0:
			_tube(grass,p,p.lerp(top,.63)+Vector3.UP*.18,.015,.012,blades)
			_tube(grass,p.lerp(top,.63)+Vector3.UP*.18,top+Vector3.UP*.18,.04,.013,seedhead)
	meshes.ear=_mesh(grass)
	var branch:=SurfaceTool.new();branch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var delta:=Vector3(cos(i*2.4),0,sin(i*2.4))
		var elbow:=delta*.18+Vector3.UP*(.20+.05*(i%3))
		var tip:=delta*(.41+.07*(i%2))+Vector3.UP*(.48+.12*(i%3))
		_tube(branch,Vector3.ZERO,elbow,.057,.032,bark)
		_tube(branch,elbow,tip,.032,.008,bark)
		_tube(branch,elbow.lerp(tip,.4),tip+Vector3(delta.z*.19,-.1,-delta.x*.19),.02,.007,wood)
	meshes.twig=_mesh(branch)
	var fallen:=SurfaceTool.new();fallen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wet_bark:=Color("64594b")
	var butt:=Vector3(-1.66,.23,.13)
	var joint:=Vector3(.60,.20,-.04)
	_tube(fallen,butt,joint,.236,.14,wet_bark)
	_tube(fallen,joint,Vector3(1.47,.39,-.38),.14,.052,wood)
	_tube(fallen,Vector3(-.66,.24,.1),Vector3(-.04,.64,.64),.12,.042,bark)
	_tube(fallen,Vector3(-.21,.20,.04),Vector3(.37,.39,-.64),.094,.024,wood)
	# A pale peeled ridge, exposed end grain and a few irregular roots read against sand.
	_tube(fallen,butt+Vector3(.06,.204,0),joint+Vector3(0,.123,0),.055,.035,wood)
	for i in 5:
		var angle:=i*TAU/5
		var n:=Vector3(0,cos(angle),sin(angle))
		var n2:=Vector3(0,cos(angle+TAU/5),sin(angle+TAU/5))
		_triangle(fallen,butt-Vector3.RIGHT*.012,butt+n*.231,butt+n2*.231,wood)
		var root_tip:=Vector3(-1.98-.08*(i%3),.06+maxf(0,n.y)*.63,.13+n.z*.54)
		_tube(fallen,butt+n*.15,root_tip,.088,.026,wet_bark)
	meshes.wood=_mesh(fallen)
	var young:=SurfaceTool.new();young.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(young,Vector3.ZERO,Vector3(.05,.65,.02),.054,.031,bark)
	_tube(young,Vector3(.05,.65,.02),Vector3(-.04,1.0,.04),.031,.007,bark)
	_tube(young,Vector3(.035,.40,.01),Vector3(-.15,.72,-.09),.034,.019,bark)
	_tube(young,Vector3(-.15,.72,-.09),Vector3(-.19,.93,-.15),.019,.005,wood)
	for i in 8:
		var angle:=i*2.4
		var stem:=Vector3(.04,.26+i*.064,.02)
		var crown:=Vector3(cos(angle),0,sin(angle))*(.19+(7-i)*.026)+stem+Vector3.UP*.15
		_tube(young,stem,crown,.025,.009,bark)
		var flank:=Vector3(-sin(angle),0,cos(angle))
		_tube(young,stem.lerp(crown,.55),crown+flank*.085+Vector3.UP*.13,.015,.004,wood)
		_tube(young,crown,crown-flank*.09+Vector3.UP*(.08+.03*(i%4)),.009,.003,bark)
		if climate!="winter" and (climate!="arid" or i%2==0):
			var leaves:=Color("748451") if climate=="temperate" else Color("83816a")
			for n in 5:
				var a:=Vector3(cos(n*TAU/5)*.16,0,sin(n*TAU/5)*.16)
				var b:=Vector3(cos((n+1)*TAU/5)*.16,0,sin((n+1)*TAU/5)*.16)
				_triangle(young,crown+a,crown+b,crown+Vector3.UP*.12,leaves.lightened((n%3)*.035))
	meshes.sapling=_mesh(young)

## Opposite pairs of folded leaflets break up the outline and leave openings
## through which the wood is visible. All geometry is shared by its instances.
func _spray(st:SurfaceTool,base:Vector3,angle:float,length:float,width:float,
		rise:float,shade:Color,seed_id:int,coarse:bool)->void:
	var ahead:=Vector3(cos(angle),0,sin(angle))
	var side:=Vector3(-ahead.z,0,ahead.x)
	var beginning:=base-ahead*length*.30
	var pairs:=2 if coarse else 3
	for j in pairs:
		var t:=float(j)/pairs
		var axis:=beginning+ahead*length*t*.68+Vector3.UP*rise*t
		var fan:=width*(1.0-.31*t)
		for sign_x:int in [-1,1]:
			var irregular:=.83+.24*absf(sin(seed_id*2.37+j*.85+sign_x))
			var tip:=axis+ahead*length*(.29+.08*t)+side*sign_x*fan*irregular
			tip.y+=rise*.2-fan*(.13+.24*t)
			var blade_color:=shade.darkened(.02+.14*absf(sin(seed_id+j+sign_x)))
			_leaflet(st,axis,tip,fan*(.32+.08*t),blade_color,coarse)
	var last:=beginning+ahead*length*.51+Vector3.UP*rise*.53
	_leaflet(st,last,beginning+ahead*length+Vector3.UP*rise*.9,width*.39,shade.lightened(.035),coarse)

func _leaflet(st:SurfaceTool,start:Vector3,tip:Vector3,width:float,leaf_color:Color,coarse:bool)->void:
	if _painting_leaf:st.set_uv(Vector2.RIGHT)
	var direction:=tip-start
	var side:=Vector3(-direction.z,0,direction.x).normalized()*width
	var arch:=start.lerp(tip,.43)+Vector3.UP*width*.44
	var left:=start.lerp(tip,.41)+side
	var right:=start.lerp(tip,.48)-side
	if coarse:
		_triangle(st,start,left,tip,leaf_color)
		_triangle(st,start,tip,right,leaf_color.darkened(.08))
	else:
		_triangle(st,start,left,arch,leaf_color)
		_triangle(st,left,tip,arch,leaf_color.lightened(.055))
		_triangle(st,start,arch,right,leaf_color.darkened(.07))
		_triangle(st,arch,tip,right,leaf_color)

func _leaf_variants(variant:int,bush:bool)->Dictionary:
	var main:=_broadleaf(variant,bush,low)
	if not low:
		var quick:=_broadleaf(variant,bush,true)
		alternate_leaf_meshes[main.parts[0].mesh]=quick.parts[0].mesh
	return main

func bind_leaf_lod(batch:MultiMeshInstance3D)->void:
	var full:=batch.multimesh.mesh
	if not alternate_leaf_meshes.has(full):return
	batch.set_meta("leaf_mesh_near",full)
	batch.set_meta("leaf_mesh_far",alternate_leaf_meshes[full])
	if batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	if coarse_canopies:batch.multimesh.mesh=alternate_leaf_meshes[full]

func select_leaf_lod(surface,span:float)->void:
	var distant:=span>185.0
	if distant==coarse_canopies or alternate_leaf_meshes.is_empty():return
	coarse_canopies=distant
	var key:="leaf_mesh_far" if distant else "leaf_mesh_near"
	for batch:MultiMeshInstance3D in surface.details.find_children("*","MultiMeshInstance3D",true,false):
		if batch.has_meta(key):batch.multimesh.mesh=batch.get_meta(key)

func _broadleaf(variant:int,bush:bool,coarse:bool)->Dictionary:
	_painting_leaf=true
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rng:=RandomNumberGenerator.new()
	rng.seed=927+variant*671+(245 if bush else 0)
	var bark:=Color("714d3b") if variant!=1 else Color("926a4c")
	var shade:Color=[Color("32764c"),Color("67863a"),Color("255d4a")][variant]
	var crown_width:float=([.72,.90][variant] if bush else [.48,.39,.54][variant])
	var lean:=Vector3(.043,0,-.024)*(variant-1.3)
	var fork:=Vector3.UP*(.18 if bush else .45)+lean*.4
	var top:=Vector3.UP*.87+lean
	_tube(st,Vector3.ZERO,fork,.050 if bush else .050,.035,bark)
	_tube(st,fork,top,.026,.007,bark)
	var limbs:int=(3 if coarse else 5) if bush else (5 if coarse else 9)
	for i in limbs:
		var tier:=float(i)/maxf(1,limbs-1)
		var angle:=i*2.39996+variant*.76+rng.randf_range(-.25,.25)
		var aim:=Vector3(cos(angle),0,sin(angle))
		var flank:=Vector3(-aim.z,0,aim.x)
		var root:=fork.lerp(top,tier*.88)
		var reach:=crown_width*(1.0-.58*tier)*rng.randf_range(.78,1.10)
		var elbow:=root+aim*reach*.52+Vector3.UP*(.08 if bush else .055)
		var tip:=root+aim*reach+Vector3.UP*(.16+.10*(1.0-tier))+flank*reach*.09
		_tube(st,root,elbow,.023 if bush else .020,.012,bark)
		_tube(st,elbow,tip,.012,.003,bark)
		# Joined opaque crowns keep a readable silhouette at the tactical camera distance.
		var size:=Vector3(reach*1.06+.064,.145+.09*(1.-tier),reach*.94+.064)
		_crown(st,tip-aim*reach*.22,size,angle,shade,tier)
		var sprays:=1 if coarse else 2
		for j in sprays:
			var side:=1.0 if j%2==0 else -1.0
			var outward:=angle+side*(.57+.14*(j%3))+rng.randf_range(-.28,.28)
			var spread:=Vector3(cos(outward),0,sin(outward))
			var base:=elbow.lerp(tip,.39+.12*(j%4))+spread*reach*(.18+.052*j)
			base.y+=rng.randf_range(-.038,.078)
			if j<2 and not coarse:
				_tube(st,elbow.lerp(tip,.24),base,.007,.0025,bark)
			var length:=reach*rng.randf_range(.73,1.10)+(.19 if bush else .082)
			var width:=length*rng.randf_range(.28,.40)
			if coarse:
				length*=1.17
				width*=1.25
			var leaf:=shade.darkened(.12*(1.0-tier)+rng.randf_range(0,.08)).lightened(rng.randf_range(0,.055))
			_spray(st,base,outward,length,width,width*rng.randf_range(-.14,.40),leaf,i*7+j,coarse)
	for j in (2 if coarse else 4):
		var angle:=j*2.4+variant*.9
		var cap:=top+Vector3(cos(angle)*.053,.015+j*.016,sin(angle)*.053)
		if j==0:_crown(st,cap,Vector3(.23,.16,.22),angle,shade,.98)
		_spray(st,cap,angle,.36 if bush else .25,.10 if bush else .085,.062,shade.lightened(.07),j+53,coarse)
	var mesh:=_mesh(st)
	var extents:=mesh.get_aabb()
	var arrays:=mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		vertices[i]=(vertices[i]-Vector3.UP*extents.position.y)/extents.size.y
	arrays[Mesh.ARRAY_VERTEX]=vertices
	var foliage:=ArrayMesh.new()
	foliage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	foliage.surface_set_material(0,leaf_paint)
	extents=foliage.get_aabb()
	var half_x:=maxf(absf(extents.position.x),absf(extents.end.x))
	var half_z:=maxf(absf(extents.position.z),absf(extents.end.z))
	# A symmetrical normalization keeps the trunk at the exact existing planted point.
	var bounds:=AABB(Vector3(-half_x,extents.position.y,-half_z),Vector3(half_x*2,extents.size.y,half_z*2))
	_painting_leaf=false
	return {"parts":[{"mesh":foliage,"transform":Transform3D.IDENTITY,"material":null}],"bounds":bounds,"bush":bush}

func _crown(st:SurfaceTool,at:Vector3,radii:Vector3,spin:float,shade:Color,tier:float)->void:
	if _painting_leaf:st.set_uv(Vector2.RIGHT)
	var sides:=13
	var mid:=PackedVector3Array()
	var upper:=PackedVector3Array()
	for i in sides:
		var angle:=spin+i*TAU/sides
		var rim:=.95+.12*sin(angle*3.+spin)+.085*cos(angle*5.2+at.y*19.)
		mid.append(at+Vector3(cos(angle)*rim,-.13,sin(angle)*rim)*radii)
		upper.append(at+Vector3(cos(angle+.16)*.69,.56+.11*sin(angle*2.),sin(angle+.16)*.69)*radii)
	var top:=at+Vector3(-.12,1.,.08)*radii
	var foot:=at-Vector3.UP*radii.y*.72
	for i in sides:
		var j:=(i+1)%sides
		var low:=shade.darkened(.17-.09*tier)
		var high:=shade.lerp(Color("bbcf65"),.26+.33*tier+.09*cos(spin+i))
		_triangle(st,foot,mid[j],mid[i],low)
		_triangle(st,mid[i],mid[j],upper[j],shade)
		_triangle(st,mid[i],upper[j],upper[i],shade)
		_triangle(st,top,upper[i],upper[j],high)
		# Small asymmetric sprays break the silhouette even at the cheapest LOD.
		var tip:=mid[i].lerp(mid[j],.39)
		var reach:=tip-at
		var fringe:=tip+Vector3(reach.x*.22,-radii.y*(.14+.22*sin(float(i)+spin)),reach.z*.22)
		_triangle(st,mid[i],upper[i],fringe,shade.lerp(high,.25))
		_triangle(st,fringe,upper[i],mid[j],shade.darkened(.08))

func _tube(st:SurfaceTool,a:Vector3,b:Vector3,r1:float,r2:float,shade:Color)->void:
	if _painting_leaf:st.set_uv(Vector2.ZERO)
	var axis:=(b-a).normalized()
	var x:=axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	var z:=axis.cross(x).normalized()
	for j in 5:
		var n1:=x*cos(j*TAU/5)+z*sin(j*TAU/5)
		var n2:=x*cos((j+1)*TAU/5)+z*sin((j+1)*TAU/5)
		_triangle(st,a+n1*r1,b+n1*r2,a+n2*r1,shade)
		_triangle(st,a+n2*r1,b+n1*r2,b+n2*r2,shade)

func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color)->void:
	for v in [a,b,c]:
		st.set_color(color)
		st.add_vertex(v)

func _mesh(st:SurfaceTool)->ArrayMesh:
	st.generate_normals()
	var mesh:=st.commit()
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.roughness=.96
	mesh.surface_set_material(0,material)
	return mesh
