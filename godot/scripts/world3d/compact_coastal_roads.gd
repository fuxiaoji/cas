extends RefCounted
## Single coverage atlas for the published street ribbons. Crossing streets share
## one surface. Heights and water are sampled on the exact native triangle mesh.
const PIXEL_M:=.34
const LIFT_M:=.035
const GRADE_LIMIT:=.45
const BLOCKED:=["sea","sea_cliff","river","swamp"]
var raster_origin:=Vector2.ZERO
var dims:=Vector2i.ZERO
var paint:=PackedByteArray()
var owners:=PackedInt32Array()
var cells:Dictionary={}

func build(s,roads:Array)->void:
	var lines:Array[Dictionary]=[]
	var bounds:=Rect2()
	var seen:Dictionary={}
	for row:Dictionary in roads:
		var points:PackedVector2Array=s.points(row.get("points",[]))
		if points.size()<2:continue
		var signature:=hash(points)
		if seen.has(signature):continue
		seen[signature]=true
		var local:=PackedVector2Array()
		for xy:Vector2 in points:
			var p:=xy-Vector2(s.origin)
			if local.size()>0 and local[-1].distance_squared_to(p)<.000001:continue
			# Collapse only contiguous, collinear points from this single route.
			if local.size()>=2:
				var a:=local[-2]
				var b:=local[-1]
				if a.direction_to(b).dot(b.direction_to(p))>.999995 and b.distance_to(Geometry2D.get_closest_point_to_segment(b,a,p))<.008:
					local[-1]=p
					continue
			local.append(p)
		if local.size()<2:continue
		var width:=float(row.get("width",5.))
		var box:=Rect2(local[0],Vector2.ZERO)
		for p:Vector2 in local:box=box.expand(p)
		box=box.grow(width*.5+1.5)
		bounds=box if lines.is_empty() else bounds.merge(box)
		lines.append({"points":local,"width":width})
	if lines.is_empty():return
	raster_origin=(bounds.position/PIXEL_M).floor()*PIXEL_M
	dims=Vector2i(((bounds.end-raster_origin)/PIXEL_M).ceil())+Vector2i.ONE
	paint.resize(dims.x*dims.y*4)
	owners.resize(dims.x*dims.y)
	owners.fill(-1)
	for owner in lines.size():
		var line:PackedVector2Array=lines[owner].points
		var open_start:=not _meets_street(lines,owner,line[0])
		var open_end:=not _meets_street(lines,owner,line[-1])
		var distance:=0.
		for k in range(1,line.size()):
			_stamp(s,line[k-1],line[k],lines[owner].width,owner,distance,k==1 and open_start,k==line.size()-1 and open_end)
			distance+=line[k-1].distance_to(line[k])
	var image:=Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_RGBA8,paint)
	image.generate_mipmaps()
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://shaders/compact_street.gdshader")
	mat.set_shader_parameter("ribbon_atlas",ImageTexture.create_from_image(image))
	mat.set_shader_parameter("grain",s.grain)
	mat.set_shader_parameter("road_grit",preload("res://assets/world3d/survey_ground/aerial_asphalt_01_diffuse.jpg"))
	mat.set_shader_parameter("climate",{"winter":1,"arid":2}.get(str(s.get_meta("landscape","temperate")),0))
	s._materials["compact_streets"]=mat
	var data:=_mesh(s)
	var node:=MeshInstance3D.new()
	node.name="NativeRoads"
	node.mesh=data.mesh
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("source_roads",lines.size())
	node.set_meta("height_lift_m",LIFT_M)
	node.set_meta("native_triangles",data.triangles)
	node.set_meta("steep_faces_excluded",data.steep)
	s.root.add_child(node)

func _meets_street(lines:Array[Dictionary],owner:int,tip:Vector2)->bool:
	for j in lines.size():
		if owner==j:continue
		var line:PackedVector2Array=lines[j].points
		var half:float=lines[j].width*.5
		for k in range(1,line.size()):
			if tip.distance_squared_to(Geometry2D.get_closest_point_to_segment(tip,line[k-1],line[k]))<half*half:return true
	return false

func _stamp(s,a:Vector2,b:Vector2,width:float,owner:int,station:float,first:bool,last:bool)->void:
	var length:=a.distance_to(b)
	var direction:=(b-a)/length
	var half:=width*.5
	var margin:=half+.45
	var box:=Rect2(a,Vector2.ZERO).expand(b).grow(margin)
	var lo:=Vector2i(((box.position-raster_origin)/PIXEL_M).floor()).max(Vector2i.ZERO)
	var hi:=Vector2i(((box.end-raster_origin)/PIXEL_M).ceil()).min(dims-Vector2i.ONE)
	var grid=s.native_grid
	var grid_corner:Vector2=grid.origin-Vector2(s.origin)
	var grid_lo:=Vector2i(((box.position-grid_corner)/grid.cell_size).floor()).max(Vector2i.ZERO)
	var grid_hi:=Vector2i(((box.end-grid_corner)/grid.cell_size).floor()).min(Vector2i(grid.columns-2,grid.rows-2))
	for z in range(grid_lo.y,grid_hi.y+1):
		for x in range(grid_lo.x,grid_hi.x+1):
			var p:=grid_corner+(Vector2(x,z)+Vector2(.5,.5))*float(grid.cell_size)
			if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,a,b))<=pow(margin+grid.cell_size*.71,2):cells[Vector2i(x,z)]=true
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var p:=raster_origin+(Vector2(x,y)+Vector2(.5,.5))*PIXEL_M
			var along:float=(p-a).dot(direction)
			var dist:=p.distance_to(a+direction*clampf(along,0.,length))
			if dist>=margin:continue
			var taper:=1.
			var fade_span:=minf(length*.7,1.5+half*1.28)
			if first:taper*=smoothstep(0.,fade_span,along)
			if last:taper*=smoothstep(0.,fade_span,length-along)
			# Open ends wear down into soil inside the published width. A real
			# intersection retains its full shoulder and shares the one paint mask.
			var edge_width:=half*lerpf(.53,1.,taper)
			var cover:=(1.-smoothstep(edge_width-.78,edge_width+.15,dist))*taper
			if cover<=.002:continue
			var pixel:=y*dims.x+x
			var pos:=pixel*4
			var rut_center:=minf(.91,half*.48)
			var rut:=1.-smoothstep(.12,.47,absf(dist-rut_center))
			var dash:=0.
			if width>=7.5:
				var phase:=fposmod(station+along,7.)
				dash=(1.-smoothstep(.06,.24,dist))*smoothstep(0.,.35,phase)*(1.-smoothstep(1.6,2.0,phase))
			if owners[pixel]>=0 and owners[pixel]!=owner and cover>.27 and paint[pos]>68:paint[pos+3]=255
			if cover>.27 and owners[pixel]<0:owners[pixel]=owner
			paint[pos]=maxi(paint[pos],roundi(cover*255.))
			paint[pos+1]=maxi(paint[pos+1],roundi(rut*cover*255.))
			paint[pos+2]=maxi(paint[pos+2],roundi(dash*cover*255.))

func _mesh(s)->Dictionary:
	var grid=s.native_grid
	var vertices:=SurfaceTool.new()
	vertices.begin(Mesh.PRIMITIVE_TRIANGLES)
	vertices.set_custom_format(0,SurfaceTool.CUSTOM_R_FLOAT)
	var triangles:=0
	var steep:=0
	for cell:Vector2i in cells:
		for second:bool in [false,true]:
			var px:Array=[cell,cell+Vector2i.RIGHT,cell+Vector2i.DOWN] if not second else [cell+Vector2i.RIGHT,cell+Vector2i.ONE,cell+Vector2i.DOWN]
			var ids:=PackedInt32Array()
			var valid:=PackedFloat32Array()
			for point:Vector2i in px:
				var id:int=point.y*grid.columns+point.x
				ids.append(id)
				valid.append(0. if str(grid.biomes[id]) in BLOCKED else 1.)
			var h0:float=grid.heights[ids[0]]
			var h1:float=grid.heights[ids[1]]
			var h2:float=grid.heights[ids[2]]
			var gradient:=Vector2(h1-h0,h2-h0) if not second else Vector2(h1-h2,h1-h0)
			gradient/=float(grid.cell_size)
			if gradient.length()>GRADE_LIMIT:
				steep+=1
				continue
			if valid[0]+valid[1]+valid[2]<.5:continue
			for i in 3:
				var p:Vector2=grid.origin-Vector2(s.origin)+Vector2(px[i])*float(grid.cell_size)
				var y:float=grid.heights[ids[i]]
				var dry:float=y-maxf(0.,grid.water[ids[i]])
				vertices.set_color(Color(valid[0],valid[1],valid[2],1.))
				vertices.set_uv((p-raster_origin)/(Vector2(dims)*PIXEL_M))
				vertices.set_uv2(Vector2(1.,0.) if i==0 else Vector2(0.,1.) if i==1 else Vector2.ZERO)
				vertices.set_normal(grid.normal_at(px[i].x,px[i].y))
				# Dry clearance is linear on the native face, including at shore.
				vertices.set_custom(0,Color(dry,0.,0.,0.))
				vertices.add_vertex(Vector3(p.x,y+LIFT_M,p.y))
			triangles+=1
	return {"mesh":vertices.commit(),"triangles":triangles,"steep":steep}
