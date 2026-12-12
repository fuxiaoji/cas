extends "res://scripts/world3d/coastal_architecture.gd"
## Terrain-fitted private yards attached to existing urban parcels. Buildings,
## roads and the water surface decide where a yard can actually fit.
var _surface:RefCounted
var _climate:String
var _excluded:Array[Dictionary]=[]
var _street_lines:Array[PackedVector2Array]=[]
var _plots:Array[Dictionary]=[]
var _yards:Array[Rect2]=[]
var _frame:=Transform3D.IDENTITY
const COURT_SOIL:=preload("res://scripts/world3d/courtyard_ground.gdshader")

func place(surface, climate:String)->void:
	_surface=surface
	_climate=climate
	_palette()
	var palette:Dictionary={"earth":"B2825D","adobe":"C29867","adobe_top":"D7BA88","palm_bark":"8B7453",
		"palm_light":"9B9955","palm_mid":"627E51","palm_dark":"476247","snow":"DCE5E2","wooden":"796B5A",
		"winter_bark":"71685C","twigs":"756F65","slate":"626F71","yard_stone":"A59D87","yard_cap":"C1BFAB",
		"foliage_1":"536E4D","foliage_2":"80905E","foliage_3":"98A566","petals":"CC8E78",
		"shed_panel":"698882","shed_roof":"635D51","yard_path":"BCAE8D","lamp":"D6C994","rust":"98694F"}
	for key:String in palette:
		var paint:=StandardMaterial3D.new()
		paint.resource_name="Yard_"+key
		paint.albedo_color=Color(palette[key])
		paint.roughness=.91
		if key.begins_with("palm_") or key.begins_with("foliage"):
			paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		_materials[key]=paint
	var roads:Array=surface.land.get("terrain",{}).get("roads",[]).duplicate()
	roads.append_array(surface.land.get("town",{}).get("roads",[]))
	for lane:Dictionary in roads:
		var path:PackedVector2Array=surface.points(lane.get("points",[]))
		if path.size()<2:
			continue
		for k in range(1,path.size()):
			if not path[k-1].is_equal_approx(path[k]):
				_street_lines.append(PackedVector2Array([path[k-1],path[k]]))
		var clearance:=float(lane.get("width",6))*.5+2.55
		for poly in Geometry2D.offset_polyline(path,clearance,Geometry2D.JOIN_SQUARE,Geometry2D.END_SQUARE):
			_excluded.append({"polygon":poly,"bounds":_bounds(poly)})
	for feature:Dictionary in surface.land.get("terrain",{}).get("features",[]):
		if str(feature.get("kind","")) not in ["cliff","road","river","ford","landing_zone"]:
			continue
		var shape:PackedVector2Array=surface.points(feature.get("polygon",[]))
		if shape.size()>=3:
			_excluded.append({"polygon":shape,"bounds":_bounds(shape)})
	for identity:String in surface.facilities:
		var site:Node3D=surface.facilities[identity]
		var size:Vector2=site.get_meta("footprint_m",Vector2(15,15))
		var border:=PackedVector2Array()
		for sign:Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var p:=site.transform*Vector3(sign.x*size.x*.5,0,sign.y*size.y*.5)
			border.append(Vector2(p.x,p.z)+Vector2(surface.origin))
		_plots.append({"identity":identity,"polygon":border,"bounds":_bounds(border)})
	for identity:String in surface.facilities:
		var site:Node3D=surface.facilities[identity]
		if not identity.begins_with("town:"):
			continue
		var yard:=_parcel(site,identity)
		if yard!=null:
			site.set_meta("courtyard_name",str(yard.name))
	surface.set_meta("settlement_yard_bounds",_yards.duplicate())
	set_meta("courtyards",_yards.size())
	_surface=null

func _bounds(poly:PackedVector2Array)->Rect2:
	var rect:=Rect2(poly[0],Vector2.ZERO)
	for p in poly:
		rect=rect.expand(p)
	return rect

func _xy(p:Vector2)->Vector2:
	var q:=_frame*Vector3(p.x,0,p.y)
	return Vector2(q.x,q.z)+Vector2(_surface.origin)

func _floor(p:Vector2)->Vector3:
	var xy:=_xy(p)
	return Vector3(p.x,_surface.surface_at(xy),p.y)

func _can_build(half:float,depth:float,identity:String)->bool:
	# A small extra rim accounts for wall thickness and tree crowns.
	var poly:=PackedVector2Array()
	for p:Vector2 in [Vector2(-half-.45,-.12),Vector2(half+.45,-.12),Vector2(half+.45,-depth-.65),Vector2(-half-.45,-depth-.65)]:
		poly.append(_xy(p))
	var rect:=_bounds(poly)
	for candidate:Dictionary in _excluded:
		if rect.intersects(candidate.bounds) and not Geometry2D.intersect_polygons(poly,candidate.polygon).is_empty():
			return false
	for other:Dictionary in _plots:
		if str(other.identity)!=identity and rect.grow(.5).intersects(other.bounds):
			return false
	for used:Rect2 in _yards:
		if rect.grow(.75).intersects(used):
			return false
	var lo:=INF
	var hi:=-INF
	for x:float in [-half,0.0,half]:
		for z:float in [-depth,-depth*.50,-.1]:
			var xy:=_xy(Vector2(x,z))
			if not Geometry2D.is_point_in_polygon(xy,_surface.polygon):
				return false
			var floor_m:float=_surface.height_at(xy)
			if _surface.has_grid and floor_m<_surface.native_grid.water_at(xy)+.045:
				return false
			lo=minf(lo,floor_m)
			hi=maxf(hi,floor_m)
	return hi-lo<minf(depth,half)*.32

func _street_distance(point:Vector2)->float:
	var shortest:=INF
	for line:PackedVector2Array in _street_lines:
		shortest=minf(shortest,point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,line[0],line[1])))
	return shortest

func _parcel(site:Node3D,identity:String)->Node3D:
	var size:Vector2=site.get_meta("footprint_m")
	var salt:=absi(identity.hash())
	for extent:float in [1.0,.75,.50]:
		var candidates:Array[Dictionary]=[]
		for i in 4:
			var side:=(i+salt%4)%4
			var outward:=site.transform.basis*Basis(Vector3.UP,-side*PI*.5)
			var frontage:=size.x if side%2==0 else size.y
			var back:=size.y if side%2==0 else size.x
			var half:=clampf(frontage*.39,8.2,18.5)*maxf(.76,extent)
			var depth:=clampf(frontage*.38,9.5,17.7)*extent
			var offset:float=(1 if salt%2==0 else -1)*(frontage*.5-half)*.52
			var location:=site.position+outward*Vector3(offset,0,-back*.5)
			location.y=0
			var frame:=Transform3D(outward,location)
			var gate:float=(1 if salt%2 else -1)*half*.22
			var probe:=frame*Vector3(gate,0,-depth)
			var distance:=_street_distance(Vector2(probe.x,probe.z)+Vector2(_surface.origin))
			candidates.append({"frame":frame,"side":side,"depth":depth,"half":half,"gate":gate,"offset":offset,"back":back,"distance":distance})
		candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.distance<b.distance)
		for candidate:Dictionary in candidates:
			_frame=candidate.frame
			var half:float=candidate.half
			var depth:float=candidate.depth
			if not _can_build(half,depth,identity):
				continue
			var side:int=candidate.side
			var back:float=candidate.back
			var offset:float=candidate.offset
			var gate:float=candidate.gate
			var yard:=Node3D.new()
			yard.name="Court_"+identity.trim_prefix("town:").replace(":","_")
			yard.transform=_frame
			add_child(yard)
			var b:Dictionary={}
			var a:=Vector2(-half,-depth)
			var c:=Vector2(half,-depth)
			_wall(b,Vector2(-half,-.22),a)
			_wall(b,a,Vector2(gate-1.83,-depth))
			_wall(b,Vector2(gate+1.83,-depth),c)
			_wall(b,c,Vector2(half,-maxf(.35,depth*.18)))
			for x:float in [gate-1.83,gate+1.83]:
				_pier(b,Vector2(x,-depth),1.86)
			_surface_patch(yard,half,depth,gate,salt)
			# A short threshold connects the worn yard route to its own service door.
			var inset:=1.65 if side%2==1 else 1.94 if side==0 else 1.86
			_lane(b,Vector2(gate*.34,-.18),Vector2(gate*.34,inset),1.44)
			var direct:=Basis(Vector3.UP,-PI*.5*side)
			var door:=direct*Vector3(offset+gate*.34,0,-back*.5+inset-.07)
			if site.get_parent().has_method("add_court_door"):
				site.get_parent().add_court_door(site,Transform3D(direct,door))
			var tree_side:float=-1.0 if gate>0 else 1.0
			var tree_at:=Vector2(tree_side*maxf(1.5,half-3.15),-maxf(2.0,depth*.57))
			var shed_at:=Vector2(-tree_side*(half-3.11),-depth*.49)
			var tree:=_floor(tree_at)
			if _climate=="arid":
				_palm(b,tree,6.9+(salt%4)*.63,salt)
				if depth>=7.5:
					_palm(b,_floor(tree_at+Vector2(-tree_side*2.5,1.2)),5.9,salt+31)
			elif _climate=="winter":
				_bare_tree(b,tree,6.7+(salt%4)*.67,salt)
				if depth>=9:
					_bare_tree(b,_floor(tree_at+Vector2(-tree_side*3.15,2.1)),5.1,salt+8)
			else:
				_green_tree(b,tree,5.9+(salt%3)*.69,salt)
				_flowerbed(b,_floor(Vector2(tree_side*(half-3.45),-depth+.90)),minf(4.5,half*.6))
			if depth>=7.25:
				_shed(b,shed_at,tree_side,salt)
			_finish(yard,b)
			var outer:=_bounds(PackedVector2Array([_xy(Vector2(-half,-.06)),_xy(Vector2(half,-.06)),_xy(c),_xy(a)]))
			_yards.append(outer.grow(.55))
			yard.set_meta("parcel_world_bounds",outer)
			yard.set_meta("owner_plot",identity)
			yard.set_meta("gate_world",_xy(Vector2(gate,-depth)))
			yard.set_meta("gate_outward",(_xy(Vector2(gate,-depth-1.))-_xy(Vector2(gate,-depth))).normalized())
			yard.set_meta("ground_truth_base",tree.y)
			yard.set_meta("tree_ground_world",_xy(tree_at))
			return yard
	return null

func _surface_patch(parent:Node3D,half:float,depth:float,gate:float,salt:int)->void:
	var width:=half*2.0
	var nx:=maxi(3,ceili(width/1.5))
	var nz:=maxi(3,ceili(depth/1.35))
	var vertices:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for z in nz+1:
		for x in nx+1:
			var uv:=Vector2(float(x)/nx,float(z)/nz)
			var point:=Vector2(lerpf(-half+.055,half-.055,uv.x),lerpf(-.055,-depth+.055,uv.y))
			vertices.append(_floor(point)+Vector3.UP*.092)
			uvs.append(uv)
	for z in nz:
		for x in nx:
			var a:=z*(nx+1)+x
			indices.append_array(PackedInt32Array([a,a+nx+1,a+1,a+1,a+nx+1,a+nx+2]))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vertices.size():
		st.set_uv(uvs[i])
		st.set_normal(Vector3.UP)
		st.add_vertex(vertices[i])
	for i in indices:
		st.add_index(i)
	var fill:=MeshInstance3D.new()
	fill.name="CourtyardSoil"
	fill.mesh=st.commit()
	fill.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint:=ShaderMaterial.new()
	paint.shader=COURT_SOIL
	paint.set_shader_parameter("metres",Vector2(width,depth))
	paint.set_shader_parameter("gate_x",gate)
	paint.set_shader_parameter("variant",float(salt%97))
	var biome:=1 if _climate=="arid" else 2 if _climate=="winter" else 0
	paint.set_shader_parameter("climate",biome)
	var colors:Array=[["8E846C","AB9A7E","AAAD91"],["B49A75","D0B48C","C7AE83"],["A0A9AD","897C69","D6DBD9"]][biome]
	paint.set_shader_parameter("soil",Color(colors[0]))
	paint.set_shader_parameter("worn",Color(colors[1]))
	paint.set_shader_parameter("aggregate",Color(colors[2]))
	fill.material_override=paint
	parent.add_child(fill)

func _pier(b:Dictionary,position:Vector2,height:float)->void:
	var p:=_floor(position)
	var w:=.57 if _climate!="winter" else .35
	var key:="adobe" if _climate=="arid" else "wooden" if _climate=="winter" else "yard_stone"
	_box(b,key,p+Vector3.UP*(height*.5-.12),Vector3(w,height+.28,w))
	_box(b,"snow" if _climate=="winter" else "adobe_top" if _climate=="arid" else "yard_cap",p+Vector3.UP*height,Vector3(w+.16,.15,w+.16))

func _wall(b:Dictionary,start:Vector2,end:Vector2)->void:
	var length:=start.distance_to(end)
	var steps:=maxi(1,ceili(length/3.25))
	var yaw:=-(end-start).angle()
	for i in steps:
		var a:=_floor(start.lerp(end,float(i)/steps))
		var z:=_floor(start.lerp(end,float(i+1)/steps))
		var soil:float=minf(a.y,z.y)-.26
		var top:float=maxf(a.y,z.y)
		var mid:=(a+z)*.5
		if _climate=="winter":
			for h:float in [.56,1.05]:
				_beam(b,"wooden",a+Vector3.UP*h,z+Vector3.UP*h,.12,.16)
			_beam(b,"snow",a+Vector3.UP*1.14,z+Vector3.UP*1.14,.075,.14)
		else:
			top+=1.44 if _climate=="arid" else .90
			var key:="adobe" if _climate=="arid" else "yard_stone"
			var cap:="adobe_top" if _climate=="arid" else "yard_cap"
			_box(b,key,Vector3(mid.x,(soil+top)*.5,mid.z),Vector3(length/steps+.04,top-soil,.42),Basis(Vector3.UP,yaw))
			_box(b,cap,Vector3(mid.x,top+.065,mid.z),Vector3(length/steps+.07,.14,.53),Basis(Vector3.UP,yaw))
		_pier(b,start.lerp(end,float(i)/steps),1.60 if _climate=="arid" else 1.25)
	_pier(b,end,1.60 if _climate=="arid" else 1.25)

func _lane(b:Dictionary,start:Vector2,end:Vector2,width:float)->void:
	var right:Vector2=(end-start).normalized().orthogonal()*width*.5
	var n:=maxi(1,ceili(start.distance_to(end)/1.15))
	for i in n:
		var a:=start.lerp(end,float(i)/n)
		var c:=start.lerp(end,float(i+1)/n)
		var lift:=Vector3.UP*.16
		var quad:=[_floor(a-right)+lift,_floor(a+right)+lift,_floor(c+right)+lift,_floor(c-right)+lift]
		_quad(b,"yard_path" if _climate!="winter" else "slate",quad[0],quad[1],quad[2],quad[3])
		_quad(b,"yard_path" if _climate!="winter" else "slate",quad[3],quad[2],quad[1],quad[0])

func _shed(b:Dictionary,position:Vector2,flip:float,salt:int)->void:
	var p:=_floor(position)
	var basis:=Basis(Vector3.UP,PI if flip<0 else 0)
	var slab:="earth" if _climate=="arid" else "slate" if _climate=="winter" else "yard_stone"
	var wall:="adobe_top" if _climate=="arid" else "wooden" if _climate=="winter" else "shed_panel"
	var roof:="earth" if _climate=="arid" else "snow" if _climate=="winter" else "shed_roof"
	var w:=2.8+float(salt%3)*.26
	var floor_min:=p.y
	for x:float in [-w*.5,w*.5]:
		for z:float in [-1.23,1.23]:
			floor_min=minf(floor_min,_floor(position+Vector2(x,z)).y)
	var thickness:=p.y-floor_min+.50
	_box(b,slab,p+Vector3.UP*(.19-thickness*.5),Vector3(w+.27,thickness,2.78),basis)
	_box(b,wall,p+Vector3.UP*1.22,Vector3(w,2.09,2.48),basis)
	_box(b,roof,p+Vector3.UP*2.35,Vector3(w+.54,.24,2.93),basis*Basis(Vector3.RIGHT,.12))
	var door:=p+basis*Vector3(-w*.175,1.06,-1.28)
	_box(b,"dark_wood",door,Vector3(.91,1.80,.12),basis)
	_box(b,"yard_cap",door+basis*Vector3(.29,-.05,-.11),Vector3(.09,.15,.06),basis)
	_box(b,"glass",p+basis*Vector3(w*.24,1.46,-1.265),Vector3(.71,.59,.11),basis)
	for x:float in [-w*.4,w*.4]:
		_box(b,"rust",p+basis*Vector3(x,1.26,-1.30),Vector3(.07,2.08,.09),basis)

func _limb(b:Dictionary,key:String,a:Vector3,z:Vector3,r0:float,r1:float,facets:int=6)->void:
	var axis:Vector3=(z-a).normalized()
	var x:=axis.cross(Vector3.BACK if absf(axis.z)<.84 else Vector3.RIGHT).normalized()
	var y:=axis.cross(x)
	for i in facets:
		var p:=x*cos(TAU*i/facets)+y*sin(TAU*i/facets)
		var q:=x*cos(TAU*(i+1)/facets)+y*sin(TAU*(i+1)/facets)
		_quad(b,key,a+p*r0,a+q*r0,z+q*r1,z+p*r1)
		_tri(b,key,z,z+p*r1,z+q*r1)

func _palm(b:Dictionary,base:Vector3,h:float,salt:int)->void:
	var turn:=float(salt%31)*.23
	var lean:=Vector3(cos(turn),0,sin(turn))*.78
	var prior:=base-Vector3.UP*.32
	for i in 8:
		var t:=float(i+1)/8.0
		var next:=base+lean*t*t+Vector3.UP*h*t
		_limb(b,"palm_bark",prior,next,.29-.105*(t-.125),.29-.105*t,8)
		_limb(b,"earth",next-Vector3.UP*.10,next+Vector3.UP*.065,.30-.105*t,.27-.105*t,8)
		prior=next
	var crown:=prior
	for i in 11:
		var angle:=turn+i*TAU/11.0
		var radial:=Vector3(cos(angle),0,sin(angle))
		var tangent:=Vector3(-radial.z,0,radial.x)
		var length:=h*(.34+.045*(i%3))
		var old:=crown
		for j in 6:
			var f:=float(j+1)/6.0
			var next:=crown+radial*length*f+Vector3.UP*(sin(PI*f)*1.02-.73*f)+tangent*f*f*.26
			_limb(b,"palm_light",old,next,.075*(1.1-f)+.018,.060*(1.1-f)+.012,4)
			for sign in [-1,1]:
				var width:float=(.21+.53*sin(PI*f))*(1.11-.32*f)
				var tip:Vector3=old.lerp(next,.61)+tangent*sign*width+radial*.48-Vector3.UP*(.28+.38*f)
				var ridge:=old.lerp(tip,.48)+Vector3.UP*.105
				var color:="palm_light" if (i+j)%5==0 else "palm_mid" if (i+j)%2==0 else "palm_dark"
				_tri(b,color,old,tip,ridge)
				_tri(b,color,ridge,tip,next)
				_tri(b,color,next,old,ridge)
			old=next

func _bare_tree(b:Dictionary,base:Vector3,h:float,salt:int)->void:
	var root:=base-Vector3.UP*.35
	var main:=base+Vector3(.21,h*.57,-.22)
	_limb(b,"winter_bark",root,main,.30,.19,8)
	var turn:=float(salt%23)*.37
	for i in 7:
		var angle:=turn+TAU*i/7.0
		var radial:=Vector3(cos(angle),0,sin(angle))
		var tang:=Vector3(-radial.z,0,radial.x)
		var start:=root.lerp(main,.59+i*.054)
		var elbow:=start+radial*(.70+.27*(i%3))+Vector3.UP*(h*.19)
		var fork:=elbow+radial*(.51+.18*(i%2))+Vector3.UP*(h*.14)+tang*.20
		_limb(b,"winter_bark",start,elbow,.16,.117)
		_limb(b,"winter_bark",elbow,fork,.116,.079)
		for side in [-1,1]:
			var knuckle:Vector3=fork+radial*.31+tang*side*(.42+.13*(i%3))+Vector3.UP*(h*.115)
			var tip:Vector3=knuckle+radial*.16+tang*side*.34+Vector3.UP*(h*.102)
			_limb(b,"twigs",fork,knuckle,.078,.051,5)
			_limb(b,"twigs",knuckle,tip,.051,.019,4)
			_limb(b,"twigs",knuckle,knuckle-tang*side*.21+Vector3.UP*.43,.039,.014,4)
		_limb(b,"snow",elbow+Vector3.UP*.073,fork+Vector3.UP*.062,.047,.027,4)

func _green_tree(b:Dictionary,base:Vector3,h:float,salt:int)->void:
	var main:=base+Vector3(.13,h*.58,.17)
	_limb(b,"wooden",base-Vector3.UP*.29,main,.25,.115,7)
	for i in 6:
		var angle:=i*TAU/5.0+salt*.038
		var spread:=1.22 if i<5 else .12
		var center:=main+Vector3(cos(angle)*spread,.28+h*.15+(1.0 if i==5 else .0),sin(angle)*spread)
		_limb(b,"wooden",main-Vector3.UP*.58,center,.108,.048,5)
		var r:=1.02+.16*(i%3)
		_leaf_ball(b,center,Vector3(r,r*1.14,r*.97),i+salt)

func _leaf_ball(b:Dictionary,at:Vector3,scale:Vector3,salt:int)->void:
	for ring in 3:
		var y0:float=[-1.,-.4,.48][ring]
		var y1:float=[-.4,.48,1.][ring]
		var r0:float=[.08,1.0,.88][ring]
		var r1:float=[1.,.88,.065][ring]
		for i in 7:
			var a:=TAU*i/7.0+salt*.11
			var c:=TAU*(i+1)/7.0+salt*.11
			var x0:=at+Vector3(cos(a)*r0,y0,sin(a)*r0)*scale
			var x1:=at+Vector3(cos(c)*r0,y0,sin(c)*r0)*scale
			var x2:=at+Vector3(cos(c+.22)*r1,y1,sin(c+.22)*r1)*scale
			var x3:=at+Vector3(cos(a+.22)*r1,y1,sin(a+.22)*r1)*scale
			var key:="foliage_3" if (i+salt)%4==0 and ring>0 else "foliage_2" if ring>0 else "foliage_1"
			_quad(b,key,x0,x1,x2,x3)

func _flowerbed(b:Dictionary,base:Vector3,length:float)->void:
	_box(b,"yard_stone",base+Vector3.UP*.13,Vector3(length,.55,.97))
	for i in 4:
		var p:=base+Vector3((i-1.5)*length*.21,.50,0)
		_leaf_ball(b,p,Vector3(length*.16,.43,.45),i*7)
		if i%2==1:
			_box(b,"petals",p+Vector3(.13,.36,.12),Vector3(.27,.14,.21))
