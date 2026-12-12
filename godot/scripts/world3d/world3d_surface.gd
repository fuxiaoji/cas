extends RefCounted
## Read-only display of the published native geography. No collision/AI authority.
## The old v4 step model is partitioned exactly, rather than smoothed into false ramps.
const NativeProjection = preload("res://scripts/home_projection_v4.gd")
const Grid = preload("res://scripts/world3d/geography_grid.gd")
const BaseArchitecture = preload("res://scripts/world3d/coastal_architecture.gd")
const HomeArchitecture = preload("res://scripts/world3d/home_architecture.gd")
const WastelandArchitecture = preload("res://scripts/world3d/wasteland_architecture.gd")
const SalvageFacilityFinish = preload("res://scripts/world3d/salvage_facility_finish.gd")
const VergeArt = preload("res://scripts/world3d/battle_verge_art.gd")
const IslandStudies = preload("res://scripts/world3d/island_studies.gd")
var study_id := ""
var study_canopy: Dictionary = {}
var scenic_anchor := Vector2.INF
var land: Dictionary = {}
var projection = NativeProjection.new()
var native_grid=Grid.new()
var has_grid:bool=false
var origin: Vector2
var polygon: PackedVector2Array
var frame: Rect2
var levels: Array[float] = [0.0]
var root: Node3D
var details: Node3D
var water_material: ShaderMaterial
var facilities: Dictionary = {}
var _materials: Dictionary = {}
var _pieces: Array[Dictionary] = []
var _shore_depth: Texture2D
var _water:MeshInstance3D
var _water_frame:Rect2
var _low: bool = false
var _tree_meshes:Array[Dictionary]=[]
var painted_shadows:RefCounted
var _palm_parts:Array[Dictionary]=[]
var _palm_bounds:AABB
var _prop_meshes:Array[Dictionary]=[]
var _grass_mesh:Mesh
var _grass_material:ShaderMaterial
var verge: VergeArt
var _forest_shapes:Array[PackedVector2Array]=[]
var _forest_exclusions:Array[PackedVector2Array]=[]
var _decoration_road_segments:Array[Dictionary]=[]
var _forest_chunks:Dictionary={}
var _forest_window:=Rect2i()
var _forest_road_segments:Array[Dictionary]=[]
var _color_noise:=FastNoiseLite.new()
var _color_micro:=FastNoiseLite.new()
static var grain:ImageTexture

func bind(value: Dictionary, low_detail: bool = false) -> void:
	land = value
	_low = low_detail
	projection.bind({"land": land})
	has_grid=native_grid.bind(land.get("geography",{}))
	_color_noise.seed=int(land.get("geography",{}).get("seed",714));_color_noise.frequency=.009;_color_noise.fractal_octaves=4
	_color_micro.seed=_color_noise.seed+71;_color_micro.frequency=.026;_color_micro.fractal_octaves=3
	polygon = points(land.get("polygon", []))
	if polygon.size() < 3: return
	frame = Rect2(polygon[0], Vector2.ZERO)
	for point: Vector2 in polygon: frame = frame.expand(point)
	origin = frame.get_center()
	_decoration_road_segments.clear()
	_forest_road_segments.clear()
	var roads:Array=land.get("terrain",{}).get("roads",[]).duplicate()
	var terrain_road_count:=roads.size()
	roads.append_array(land.get("town",{}).get("roads",[]))
	for road_index in roads.size():
		var road:Dictionary=roads[road_index]
		var path:=points(road.get("points",[]))
		var half_width:=float(road.get("width",6))*.5
		for i in range(path.size()-1):
			var a:=path[i]
			var b:=path[i+1]
			_decoration_road_segments.append({"a":a,"b":b,"width":half_width,"bounds":Rect2(a,Vector2.ZERO).expand(b).grow(half_width)})
			if road_index<terrain_road_count:
				var margin:=float(road.get("width",24))*.5+6.0
				_forest_road_segments.append({"a":a,"b":b,"radius_sq":margin*margin,"bounds":Rect2(a,Vector2.ZERO).expand(b).grow(margin)})
	levels = [0.0]
	for zone: Dictionary in land.get("terrain", {}).get("elevation_zones", []):
		var elevation: float = float(zone.get("height_m", 0))
		if not levels.has(elevation): levels.append(elevation)
	levels.sort()
	if has_grid:
		levels=[native_grid.height_bounds.x,native_grid.height_bounds.y]

static func points(raw: Variant) -> PackedVector2Array:
	if raw is PackedVector2Array: return raw
	var result: PackedVector2Array = []
	if raw is Array:
		for point: Variant in raw:
			if point is Vector2: result.append(point)
			elif point is Dictionary: result.append(Vector2(float(point.get("x", 0)), float(point.get("y", 0))))
	return result

func height_at(point: Vector2) -> float:
	if has_grid:return native_grid.height_at(point)
	return projection.height(point)

func surface_at(point:Vector2)->float:
	return native_grid.surface_at(point) if has_grid else height_at(point)

func world(point: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(point.x-origin.x, surface_at(point)+lift, point.y-origin.y)

func build(parent: Node3D) -> Node3D:
	root = Node3D.new()
	root.name = "AuthorityGeography"
	parent.add_child(root)
	if polygon.size() < 3: return root
	root.set_meta("authority", "published native land; display only")
	root.set_meta("units", "metres")
	root.set_meta("core_origin", origin)
	study_id = IslandStudies.for_grid(land.get("geography",{})) if has_grid and bool(get_meta("compact_illustration",false)) and bool(get_meta("battlefield_presentation",false)) else ""
	_build_ground()
	_build_water()
	if has_grid:_build_inland_water()
	_build_features()
	details = Node3D.new(); details.name = "NearDetails"; root.add_child(details)
	_build_architecture()
	if _low and has_grid and bool(get_meta("compact_illustration",false)):
		painted_shadows=preload("res://scripts/world3d/island_ground_shadows.gd").new()
		painted_shadows.houses(self)
	if bool(get_meta("battlefield_presentation",false)):
		var streets:Array=land.get("terrain",{}).get("roads",[]).duplicate()
		streets.append_array(land.get("town",{}).get("roads",[]))
		preload("res://scripts/world3d/roadside_furnishings.gd").new().build(self,streets,_low)
	_build_forest()
	IslandStudies.plant(self,study_id)
	if has_grid and is_instance_valid(verge) and verge.climate=="temperate":
		preload("res://scripts/world3d/island_lagoon_art.gd").new().build(self)
		if _has_temperate_headlands() and not _palm_parts.is_empty():
			preload("res://scripts/world3d/island_headland_art.gd").new().build(self)
	if is_instance_valid(verge):preload("res://scripts/world3d/battlefield_landscape_groups.gd").new().build(self)
	if _low and OS.get_environment("CAS_FIXED_SURF")=="1":preload("res://scripts/world3d/island_static_batches.gd").bake(details)
	return root

func _surface_material(color: Color, stone: bool = false, layer:int=1) -> ShaderMaterial:
	var key: String = color.to_html()+str(stone)+str(layer)
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/coastal_surface_detail.gdshader")
		material.set_shader_parameter("ground_tint", color)
		material.set_shader_parameter("rock", 1.0 if stone else 0.0)
		if grain==null:
			grain=ImageTexture.create_from_image(preload("res://assets/world3d/painted_grain.res"))
		material.set_shader_parameter("grain",grain)
		if layer==1 and has_grid and bool(get_meta("compact_illustration",false)):
			material.shader=preload("res://shaders/island_painted_ground.gdshader")
			material.set_shader_parameter("grain",grain)
			material.set_shader_parameter("landscape",["temperate","winter","arid"].find(str(get_meta("landscape","temperate"))))
			if not study_id.is_empty():
				material.set_shader_parameter("coast",IslandStudies.SERIES[study_id][3])
		elif bool(get_meta("battlefield_presentation",false)) and layer>0:
			preload("res://scripts/world3d/survey_materials.gd").configure(material,str(get_meta("landscape","temperate")),layer)
		_materials[key] = material
	return _materials[key]

func _mesh_node(label: String, vertices: PackedVector3Array, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new(); node.name = label
	var surface := SurfaceTool.new(); surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var raw_tint:Variant=material.get_shader_parameter("ground_tint") if material is ShaderMaterial else Color.WHITE
	var tint:Color=raw_tint if raw_tint is Color else Color.WHITE
	for vertex: Vector3 in vertices:
		surface.set_color(tint);surface.add_vertex(vertex)
	surface.generate_normals(); node.mesh = surface.commit(); node.material_override = material
	(parent if parent != null else root).add_child(node)
	return node

func set_wear_cutouts(holes: PackedVector4Array, count: int) -> void:
	for material: ShaderMaterial in _materials.values():
		material.set_shader_parameter("cutouts",holes)
		material.set_shader_parameter("cutout_count",count)

func _triangles(shape: PackedVector2Array, elevation: float, lift: float = 0.0) -> PackedVector3Array:
	if has_grid:return _grid_triangles(shape,lift)
	var vertices: PackedVector3Array = []
	var indices: PackedInt32Array = Geometry2D.triangulate_polygon(shape)
	if str(land.get("terrain",{}).get("height_model",""))=="inset_edge_blend_v1":
		var pending:Array[PackedVector2Array]=[]
		for offset:int in range(0,indices.size(),3):pending.append(PackedVector2Array([shape[indices[offset]],shape[indices[offset+1]],shape[indices[offset+2]]]))
		var edge_m:float=64.0 if _low else 32.0
		while not pending.is_empty():
			var triangle:PackedVector2Array=pending.pop_back();var longest:float=0.0;var edge:int=0
			for i:int in range(3):
				var length:float=triangle[i].distance_squared_to(triangle[(i+1)%3])
				if length>longest:longest=length;edge=i
			if longest>edge_m*edge_m:
				var a:int=edge;var b:int=(edge+1)%3;var c:int=(edge+2)%3;var middle:Vector2=(triangle[a]+triangle[b])*.5
				pending.append(PackedVector2Array([triangle[a],middle,triangle[c]]));pending.append(PackedVector2Array([middle,triangle[b],triangle[c]]));continue
			for corner:int in [0,1,2]:vertices.append(world(triangle[corner],lift))
		return vertices
	for offset: int in range(0, indices.size(), 3):
		for corner: int in [0, 1, 2]:
			var point: Vector2 = shape[indices[offset+corner]]
			vertices.append(Vector3(point.x-origin.x, elevation+lift, point.y-origin.y))
	return vertices

func _grid_triangles(shape:PackedVector2Array,lift:float)->PackedVector3Array:
	var result:=PackedVector3Array()
	if shape.size()<3:return result
	# Geometry2D's triangulator uses float polygon areas. Small 4-m triangles
	# around 14-km coordinates lose area to cancellation; clip in island-local
	# space, then restore the untouched native command coordinates for sampling.
	var local_shape:=PackedVector2Array()
	for point:Vector2 in shape:local_shape.append(point-origin)
	var bounds:=Rect2(shape[0],Vector2.ZERO)
	for point:Vector2 in shape:bounds=bounds.expand(point)
	var lo:Vector2=(bounds.position-native_grid.origin)/native_grid.cell_size
	var hi:Vector2=(bounds.end-native_grid.origin)/native_grid.cell_size
	for row:int in range(clampi(floori(lo.y),0,native_grid.rows-2),clampi(ceili(hi.y),0,native_grid.rows-2)+1):
		for col:int in range(clampi(floori(lo.x),0,native_grid.columns-2),clampi(ceili(hi.x),0,native_grid.columns-2)+1):
			var a:Vector2=native_grid.origin-origin+Vector2(col,row)*native_grid.cell_size
			var b:Vector2=a+Vector2(native_grid.cell_size,0);var c:Vector2=a+Vector2(0,native_grid.cell_size);var d:Vector2=a+Vector2.ONE*native_grid.cell_size
			for triangle:PackedVector2Array in [PackedVector2Array([a,b,c]),PackedVector2Array([b,d,c])]:
				for clipped:PackedVector2Array in Geometry2D.intersect_polygons(local_shape,triangle):
					var indices:PackedInt32Array=Geometry2D.triangulate_polygon(clipped)
					for index:int in indices:result.append(world(clipped[index]+origin,lift))
	return result

func _build_ground() -> void:
	if has_grid:
		_build_grid_ground();return
	_pieces = [{"shape": polygon, "height": 0.0}]
	var zones: Array = land.get("terrain", {}).get("elevation_zones", []).duplicate()
	var blended:bool=str(land.get("terrain",{}).get("height_model",""))=="inset_edge_blend_v1"
	if blended:zones=[]
	zones.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("level", 0)) < int(b.get("level", 0)))
	var by_height:Dictionary={}
	for zone:Dictionary in zones:
		var shape:PackedVector2Array=points(zone.get("polygon",[]));var h:float=float(zone.get("height_m",0))
		if shape.size()<3 or h<=0:continue
		if not by_height.has(h):by_height[h]=[]
		for clipped:PackedVector2Array in Geometry2D.intersect_polygons(shape,polygon):
			var merged:bool=false
			for index:int in range(by_height[h].size()):
				var union:Array[PackedVector2Array]=Geometry2D.merge_polygons(by_height[h][index],clipped)
				if union.size()==1:by_height[h][index]=union[0];merged=true;break
			if not merged:by_height[h].append(clipped)
	for h:float in by_height:
		for shape:PackedVector2Array in by_height[h]:_pieces.append({"shape":shape,"height":h})
	var ground: PackedVector3Array = []
	var walls: PackedVector3Array = []
	var escarpment:=preload("res://scripts/world3d/plateau_escarpment.gd").new() if bool(get_meta("battlefield_presentation",false)) and not blended else null
	for piece: Dictionary in _pieces:
		var shape: PackedVector2Array = piece.shape
		ground.append_array(_triangles(shape, float(piece.height)))
		var contour_metres:=0.
		for index: int in range(shape.size()):
			if blended:break
			var a: Vector2 = shape[index]; var b: Vector2 = shape[(index+1)%shape.size()]
			var edge_start:=contour_metres
			contour_metres+=a.distance_to(b)
			if escarpment!=null and float(piece.height)>0.:
				escarpment.add_rim(shape,index,origin,float(piece.height),edge_start)
			var outward: Vector2 = (b-a).orthogonal().normalized()
			var outside_height: float = minf(height_at((a+b)*.5+outward*.03),height_at((a+b)*.5-outward*.03))
			if outside_height >= float(piece.height)-.01: continue
			var bottom: float = maxf(0.0, outside_height)
			if escarpment!=null:
				escarpment.add_face(shape,index,origin,float(piece.height),bottom,edge_start)
				continue
			var high_a := Vector3(a.x-origin.x, float(piece.height), a.y-origin.y)
			var high_b := Vector3(b.x-origin.x, float(piece.height), b.y-origin.y)
			walls.append_array(PackedVector3Array([high_a, high_b, Vector3(high_a.x,bottom,high_a.z), high_b,Vector3(high_b.x,bottom,high_b.z),Vector3(high_a.x,bottom,high_a.z)]))
	if not ground.is_empty():
		var ground_node:MeshInstance3D=_mesh_node("NativeGround",ground,_surface_material(Color("8eb759")))
		ground_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not walls.is_empty(): _mesh_node("NativeCliffFaces", walls, _surface_material(Color("c4b593"), true))
	if escarpment!=null:escarpment.finish(root,str(get_meta("landscape","temperate")),grain,_materials)
	# Sand is drawn only from native beach/landing polygons below. An all-round
	# decorative beach would falsely suggest every coast is a legal unloading site.

func _build_grid_ground()->void:
	var vertices:=PackedVector3Array();var normals:=PackedVector3Array();var colors:=PackedColorArray();var indices:=PackedInt32Array()
	var count:int=native_grid.columns*native_grid.rows
	var painted:=bool(get_meta("compact_illustration",false))
	var shore_rock:=PackedVector2Array();shore_rock.resize(count)
	var canopy:=PackedVector2Array();canopy.resize(count)
	vertices.resize(count);normals.resize(count);colors.resize(count)
	for row:int in range(native_grid.rows):
		for col:int in range(native_grid.columns):
			var index:int=row*native_grid.columns+col
			var point:Vector2=native_grid.origin+Vector2(col,row)*native_grid.cell_size
			vertices[index]=Vector3(point.x-origin.x,native_grid.heights[index],point.y-origin.y)
			normals[index]=native_grid.normal_at(col,row)
			var biome:String=native_grid.biome_at(col,row)
			colors[index]=Color.WHITE if painted else _biome_color(biome,native_grid.heights[index],normals[index],point)
			shore_rock[index]=Vector2(float(biome in ["beach","sand","landing_zone"]),float(biome in ["cliff","sea_cliff","rock"]))
			canopy[index]=Vector2(float(biome in ["forest","woodland","bush","swamp","marsh"]),0.)
	for row:int in range(native_grid.rows-1):
		for col:int in range(native_grid.columns-1):
			var a:int=row*native_grid.columns+col;var b:int=a+1;var c:int=a+native_grid.columns;var d:int=c+1
			indices.append_array(PackedInt32Array([a,b,c,b,d,c]))
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=indices
	arrays[Mesh.ARRAY_TEX_UV]=shore_rock;arrays[Mesh.ARRAY_TEX_UV2]=canopy
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new();node.name="NativeContinuousGround";node.mesh=mesh;node.material_override=_surface_material(Color.WHITE);root.add_child(node)
	# Features/roads follow the same authoritative triangles, not a second sampler.
	_pieces=[{"shape":polygon,"height":0.0}]

func _biome_color(biome:String,height:float,normal:Vector3,point:Vector2)->Color:
	var local:Vector2=point-(native_grid.origin+Vector2(native_grid.columns-1,native_grid.rows-1)*native_grid.cell_size*.5)
	var hue:float=_color_noise.get_noise_2d(local.x+600,local.y+50)*.5+.5
	if height<0.0:return Color("8ab7a4").lerp(Color("d2c89c"),clampf((height+10.0)/10.0,0,1))
	var sand:Color=Color("ead9a5").lerp(Color("dac18f"),hue*.4)
	match biome:
		"beach","sand","landing_zone":return sand
		"swamp","marsh","river":return Color("7e9860").lerp(Color("746b4c"),1.0-smoothstep(1.15,2.5,height)).lerp(Color("9b9868"),hue*.2)
		"cliff","sea_cliff","rock":return Color("a08c70").lerp(Color("c0af8a"),hue*.65)
	var grass:Color=Color("78a54a").lerp(Color("9ab65b"),hue)
	grass=grass.lerp(Color("b3b47b"),smoothstep(.15,.6,_color_micro.get_noise_2d(local.x,local.y))*.35)
	var slope:float=Vector2(normal.x,normal.z).length()/maxf(.001,normal.y)
	var amount:float=smoothstep(.40,.82,slope)*smoothstep(5,15,height)
	return grass.lerp(Color("a79e7a").lerp(Color("c4b58f"),hue),amount)

func _build_water() -> void:
	water_material = ShaderMaterial.new(); water_material.shader = preload("res://assets/world3d/shaders/workshop_sea.gdshader") if OS.get_environment("CAS_FIXED_SURF")=="1" else preload("res://assets/world3d/shaders/ocean.gdshader")
	water_material.set_shader_parameter("grain",grain)
	water_material.set_shader_parameter("hide_deep_seabed",1.0 if has_grid else 0.0)
	var mesh := PlaneMesh.new(); mesh.size = Vector2.ONE;mesh.subdivide_width = 0 if OS.get_environment("CAS_FIXED_SURF")=="1" else 96 if _low else 160;mesh.subdivide_depth = mesh.subdivide_width
	_water = MeshInstance3D.new();_water.name="ProceduralOcean";_water.mesh=mesh;_water.material_override=water_material;_water.position.y=-.16;_water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(_water)
	_update_water(origin,maxf(frame.size.x,frame.size.y))

func _update_water(focus:Vector2,span:float)->void:
	if not is_instance_valid(_water):return
	var fixed_coast:=has_grid and OS.get_environment("CAS_FIXED_SURF")=="1"
	if fixed_coast and _shore_depth!=null:return
	# One bounded moving grid supplies the visible ocean. Detail is tied to the
	# camera footprint, never to a 10-km island's full extent at every zoom level.
	var extent:float=ceilf(maxf(512.0,span*3.5)/256.0)*256.0
	var quantum:float=maxf(64.0,extent*.125)
	var snapped:Vector2=(focus/quantum).floor()*quantum
	# A wide oblique camera can see the near corner beyond a whole snap
	# interval. Center the *visual* patch on its closest grid intersection.
	if not study_id.is_empty(): snapped=(focus/quantum).round()*quantum
	var depth_frame:=Rect2(snapped-Vector2.ONE*extent*.5,Vector2.ONE*extent)
	if fixed_coast:depth_frame=frame.grow(128.)
	if depth_frame==_water_frame:return
	_water_frame=depth_frame
	(_water.mesh as PlaneMesh).size=Vector2(80000,80000) if fixed_coast else depth_frame.size
	var water_center:=depth_frame.get_center()
	_water.position=Vector3(water_center.x-origin.x,-.16,water_center.y-origin.y)
	var resolution: int = 128 if _low else 256
	var image := Image.create(resolution,resolution,false,Image.FORMAT_RF)
	for y: int in range(resolution):
		for x: int in range(resolution):
			var point: Vector2 = depth_frame.position+Vector2(float(x)/(resolution-1),float(y)/(resolution-1))*depth_frame.size
			var distance: float = 0.0
			if has_grid:distance=maxf(0.0,native_grid.water_at(point)-height_at(point))/.18
			elif not Geometry2D.is_point_in_polygon(point,polygon):
				distance = INF
				for index: int in range(polygon.size()): distance = minf(distance,point.distance_to(Geometry2D.get_closest_point_to_segment(point,polygon[index],polygon[(index+1)%polygon.size()])))
			image.set_pixel(x,y,Color(clampf(distance*.18/80.0,0,1),0,0))
	_shore_depth = ImageTexture.create_from_image(image)
	water_material.set_shader_parameter("shore_depth",_shore_depth)
	water_material.set_shader_parameter("map_min",depth_frame.position-origin)
	water_material.set_shader_parameter("map_size",depth_frame.size)

func _build_inland_water()->void:
	if native_grid.water.size()!=native_grid.heights.size():return
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangle_count:=0
	for row:int in range(native_grid.rows-1):
		for col:int in range(native_grid.columns-1):
			var a:int=row*native_grid.columns+col;var b:int=a+1;var c:int=a+native_grid.columns;var d:int=c+1
			# Sea-level cells are drawn by the ocean, and dry uplands have no inland surface.
			if maxf(maxf(native_grid.water[a],native_grid.water[b]),maxf(native_grid.water[c],native_grid.water[d]))<=.05:continue
			if native_grid.water[a]<=native_grid.heights[a] and native_grid.water[b]<=native_grid.heights[b] and native_grid.water[c]<=native_grid.heights[c] and native_grid.water[d]<=native_grid.heights[d]:continue
			for indices:PackedInt32Array in [PackedInt32Array([a,b,c]),PackedInt32Array([b,d,c])]:
				var shape:Array[Vector3]=[];var depth:Array[float]=[]
				for index:int in indices:
					var point:Vector2=native_grid.origin+Vector2(index%native_grid.columns,floori(float(index)/native_grid.columns))*native_grid.cell_size-origin
					shape.append(Vector3(point.x,native_grid.water[index]+.025,point.y));depth.append(minf(native_grid.water[index]-native_grid.heights[index]-.03,native_grid.water[index]-.05))
				var clipped:Array[Vector3]=[]
				var depths:Array[float]=[]
				for index:int in range(3):
					var prior:int=(index+2)%3
					if (depth[index]>0)!=(depth[prior]>0):
						clipped.append(shape[prior].lerp(shape[index],depth[prior]/(depth[prior]-depth[index])))
						depths.append(0.)
					if depth[index]>0 and shape[index].y>0:
						clipped.append(shape[index]);depths.append(depth[index])
				for i:int in range(1,clipped.size()-1):
					for j:int in [0,i,i+1]:
						mesh.set_uv(Vector2(depths[j],0.));mesh.set_normal(Vector3.UP);mesh.add_vertex(clipped[j])
					triangle_count+=1
	if triangle_count==0:return
	var material:=ShaderMaterial.new();material.shader=preload("res://assets/world3d/shaders/inland_water.gdshader");material.set_shader_parameter("grain",grain)
	var node:=MeshInstance3D.new()
	node.name="NativeInlandWater";node.mesh=mesh.commit();node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)

func _paint_polygons(shapes: Array, color: Color, lift: float, label: String) -> void:
	var mesh: PackedVector3Array = []
	for shape: PackedVector2Array in shapes:
		for piece: Dictionary in _pieces:
			for overlap: PackedVector2Array in Geometry2D.intersect_polygons(shape,piece.shape): mesh.append_array(_triangles(overlap,float(piece.height),lift))
	if not mesh.is_empty(): _mesh_node(label,mesh,_surface_material(color))

func _build_features() -> void:
	for feature: Dictionary in land.get("terrain",{}).get("features",[]):
		if has_grid:continue # Native per-vertex biomes already supply this coverage.
		var kind: String=str(feature.get("kind","")); var shape: PackedVector2Array=points(feature.get("polygon",[]))
		if shape.size()<3: continue
		var tint: Color = Color("8eb759")
		match kind:
			"beach","landing_zone": tint=Color("e7d2a0")
			"forest","bush": tint=Color("6b9b4b")
			"swamp": tint=Color("788f6b")
			"river": tint=Color("4eaaa8")
			"road","ford": tint=Color("ac9f7d")
			"cliff": tint=Color("b2aa8b")
			"highland","lowland","ramp": continue
			_: continue
		_paint_polygons([shape],tint,.025,"NativeFeature_"+str(feature.get("id",kind)))
	var roads: Array=land.get("terrain",{}).get("roads",[]).duplicate()
	roads.append_array(land.get("town",{}).get("roads",[]))
	if has_grid and bool(get_meta("battlefield_presentation",false)) and (bool(land.get("expedition_grid_confirmed",false)) or str(land.get("town",{}).get("version",""))=="coastal-town-v1" and land.get("town",{}).get("buildings",[]).size()<4):
		preload("res://scripts/world3d/compact_coastal_roads.gd").new().build(self,roads)
		return
	var road_vertices:=PackedVector3Array();var marking_vertices:=PackedVector3Array()
	var road_uv:=PackedVector2Array()
	var sidewalk:=PackedVector3Array()
	var urban:bool=bool(get_meta("battlefield_presentation",false)) and land.get("town",{}).get("buildings",[]).size()>=4
	var seen_roads:Dictionary={}
	for road: Dictionary in roads:
		var path: PackedVector2Array=points(road.get("points",[])); var width: float=float(road.get("width",20))
		var rid:=hash([path,width])
		if seen_roads.has(rid):continue
		seen_roads[rid]=true
		var along:float=0.0;var next_dash:float=3.0
		for index: int in range(path.size()-1):
			var normal: Vector2=(path[index+1]-path[index]).orthogonal().normalized()*width*.5
			var first:=_road_join(path,index,width)
			var last:=_road_join(path,index+1,width)
			var shape:=PackedVector2Array([path[index]-first,path[index+1]-last,path[index+1]+last,path[index]+first])
			if urban and width>=4.0:
				var walk_width:=clampf(width*.13,1.1,2.35)
				for side:float in [-1.,1.]:
					var a:=path[index]+first*side
					var b:=path[index+1]+last*side
					var walk:=PackedVector2Array([a,b,b+last.normalized()*walk_width*side,a+first.normalized()*walk_width*side])
					sidewalk.append_array(_paint_walk(walk))
			for part:PackedVector2Array in Geometry2D.intersect_polygons(shape,polygon):
				for piece:Dictionary in _pieces:
					for clipped:PackedVector2Array in Geometry2D.intersect_polygons(part,piece.shape):
						var new_verts:=_triangles(clipped,float(piece.height),.14)
						road_vertices.append_array(new_verts)
						for v in new_verts:
							var delta:=Vector2(v.x,v.z)+origin-path[index]
							road_uv.append(Vector2(delta.dot(normal)/maxf(.01,normal.length_squared()),along+delta.dot((path[index+1]-path[index]).normalized())))
			var length:float=path[index].distance_to(path[index+1]);var direction:Vector2=(path[index+1]-path[index]).normalized()
			while next_dash<=along+length and width>=5.5:
				var at:Vector2=path[index]+direction*(next_dash-along)
				marking_vertices.append_array(_road_mark(at-direction*.85,at+direction*.85,.13,.20))
				next_dash+=7.0
			along+=length
	if not road_vertices.is_empty():
		var road_mesh:=SurfaceTool.new()
		road_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in road_vertices.size():
			road_mesh.set_uv(road_uv[i])
			road_mesh.set_color(Color("6f7d7c"))
			road_mesh.add_vertex(road_vertices[i])
		road_mesh.generate_normals()
		var node:=MeshInstance3D.new()
		node.name="NativeRoads"
		node.mesh=road_mesh.commit()
		node.material_override=_surface_material(Color("6f7d7c"),false,2)
		root.add_child(node)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not marking_vertices.is_empty():
		var node:MeshInstance3D=_mesh_node("RoadMarkings",marking_vertices,_surface_material(Color("c4bda3"),false,0))
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if urban:
		for house:Dictionary in land.get("town",{}).get("buildings",[]):
			var foot:=points(house.get("footprint",[]))
			if foot.size()<3:continue
			var building_center:=Vector2.ZERO
			for corner in foot:building_center+=corner
			building_center/=float(foot.size())
			var nearest:=building_center
			var distance_sq:=42.*42.
			for road:Dictionary in roads:
				var line:=points(road.get("points",[]))
				for i in range(1,line.size()):
					if line[i]==line[i-1]:continue
					var nearest_point:=Geometry2D.get_closest_point_to_segment(building_center,line[i],line[i-1])
					var d:=nearest_point.distance_squared_to(building_center)
					if d<distance_sq:
						distance_sq=d
						nearest=nearest_point
			if nearest.distance_squared_to(building_center)<4:continue
			var edge:=(nearest-building_center).normalized().orthogonal()*1.05
			sidewalk.append_array(_paint_walk(PackedVector2Array([building_center-edge,nearest-edge,nearest+edge,building_center+edge])))
	if not sidewalk.is_empty():
		_mesh_node("FootwaysAndKerbs",sidewalk,_surface_material(Color("a6a293"),false,4))

func _paint_walk(shape:PackedVector2Array)->PackedVector3Array:
	var result:=PackedVector3Array()
	for clipped:PackedVector2Array in Geometry2D.intersect_polygons(shape,polygon):
		for piece:Dictionary in _pieces:
			for part:PackedVector2Array in Geometry2D.intersect_polygons(clipped,piece.shape):
				result.append_array(_triangles(part,float(piece.height),.075))
	return result

func _road_mark(a:Vector2,b:Vector2,width:float,lift:float)->PackedVector3Array:
	var normal:Vector2=(b-a).orthogonal().normalized()*width*.5
	var shape:=PackedVector2Array([a-normal,b-normal,b+normal,a+normal]);var result:=PackedVector3Array()
	for piece:Dictionary in _pieces:
		for clipped:PackedVector2Array in Geometry2D.intersect_polygons(shape,piece.shape):result.append_array(_triangles(clipped,float(piece.height),lift))
	return result

func _road_join(path:PackedVector2Array,index:int,width:float)->Vector2:
	var before:=(path[index]-path[maxi(0,index-1)]).normalized().orthogonal()
	var after:=(path[mini(path.size()-1,index+1)]-path[index]).normalized().orthogonal()
	if before==Vector2.ZERO:return after*width*.5
	if after==Vector2.ZERO:return before*width*.5
	var joint:=(before+after).normalized()
	return joint*(width*.5/maxf(.55,joint.dot(after)))

func _build_architecture() -> void:
	var architecture = BaseArchitecture.new();details.add_child(architecture);architecture._height_at=func(x:float,z:float)->float:return height_at(Vector2(x,z)+origin)
	var home = HomeArchitecture.new();details.add_child(home);home._height_at=architecture._height_at
	var wasteland=WastelandArchitecture.new();details.add_child(wasteland);wasteland._height_at=architecture._height_at
	var salvage_art=SalvageFacilityFinish.new();details.add_child(salvage_art)
	const Settlement = preload("res://scripts/world3d/battlefield_settlement_art.gd")
	var settlement: Settlement
	if bool(get_meta("battlefield_presentation",false)):
		settlement=Settlement.new()
		settlement.name="CoastalSettlement"
		settlement.climate=str(get_meta("landscape","temperate"))
		settlement.set_light(str(land.get("scene_light","day")))
		settlement._height_at=architecture._height_at
		details.add_child(settlement)
	var town_rows: Array=land.get("town",{}).get("buildings",[])
	for index: int in range(town_rows.size()):
		var row: Dictionary=town_rows[index]; var p:=Vector2(float(row.get("x",0)),float(row.get("y",0)))-origin
		var footprint: PackedVector2Array=points(row.get("footprint",[]))
		var node: Node3D
		if settlement!=null and footprint.size()>=4 and footprint[0].distance_to(footprint[1])>.05 and footprint[1].distance_to(footprint[2])>.05:
			node=settlement.town_block(settlement,row,footprint,origin)
		else:
			node=architecture.spawn_house(architecture,p,index%3)
		if settlement==null and footprint.size()>=4:
			var size_x:float=footprint[0].distance_to(footprint[1]);var size_z:float=footprint[1].distance_to(footprint[2]);node.scale=Vector3(size_x/12.2,1,size_z/9.0)
		facilities["town:"+str(row.get("id",index))]=node
	for row:Dictionary in land.get("ruins",[]):
		var at:=Vector2(float(row.x),float(row.y))-origin
		wasteland._relic_machine_room(at)
		var ruin:Node3D=wasteland.buildings.back()
		ruin.name="SalvageSite_"+str(row.get("id",0))
		ruin.position.y=height_at(at+origin)
		ruin.scale=Vector3.ONE*.64
	for index: int in range(land.get("buildings",[]).size()):
		var row: Dictionary=land.buildings[index];var p:=Vector2(float(row.get("x",0)),float(row.get("y",0)))-origin
		var kind:String=str(row.get("kind","warehouse"));var mapped:String=str({"hq":"command","headquarters":"command","sawmill":"recycler","alloy":"workshop","forge":"workshop","solar":"power","depot":"warehouse","refinery":"power","oil":"power","battery":"coastal_gun","cannon":"coastal_gun","aa":"air_defense","radar":"research","hospital":"medical","turret":"coastal_gun","repair_tower":"repair_node","repair":"repair_node"}.get(kind,kind))
		var node:Node3D
		var tower_kind:String=str({"aa":"air_defense","repair_tower":"repair","turret":"machine_gun"}.get(kind,kind))
		var models=preload("res://scripts/world3d/island_defense_models.gd")
		if models.COST.has(tower_kind) and (str(land.get("geography",{}).get("id","")).begins_with("compact-") or kind in ["watchtower","burst_turret"]):
			node=models.spawn(details,tower_kind,world(p+origin))
		else:
			match kind:
				"machine_gun":wasteland._machine_gun_bunker(p);node=wasteland.buildings[-1]
				"mortar":wasteland._mortar_position(p);node=wasteland.buildings[-1]
				"anti_ship":wasteland._armored_coastal_gun(p);node=wasteland.buildings[-1]
				"dock":node=architecture.spawn_harbor_office(architecture,p)
				_:node=home.spawn_facility(mapped,p)
		node.name="Facility_"+str(row.get("id",index));node.set_meta("native_id",row.get("id",index));node.set_meta("native_kind",kind);node.set_meta("art_family",mapped);facilities["building:"+str(row.get("id",index))]=node
		if settlement!=null:
			settlement.finish_facility(node,"dock" if kind=="dock" else mapped)
		salvage_art.apply(node,"dock" if kind=="dock" else mapped,kind,int(row.get("level",1)))
	if settlement!=null and not town_rows.is_empty():
		var yards:=preload("res://scripts/world3d/battlefield_courtyard_art.gd").new()
		yards.name="PrivateCourtyards"
		details.add_child(yards)
		yards.place(self,settlement.climate)
		var lanes: Array = land.get("terrain",{}).get("roads",[]).duplicate()
		lanes.append_array(land.get("town",{}).get("roads",[]))
		preload("res://scripts/world3d/settlement_footpaths.gd").new().build(self,yards,lanes)
	if settlement!=null and has_grid and not land.get("town",{}).get("enterable_residences",false):
		preload("res://scripts/world3d/compact_coastal_neighborhood.gd").new().place(self,settlement,town_rows)

func _build_forest() -> void:
	_forest_shapes.clear();_forest_exclusions.clear();_tree_meshes.clear();_prop_meshes.clear();_forest_chunks.clear()
	_forest_window=Rect2i()
	for feature:Dictionary in land.get("terrain",{}).get("features",[]):
		if str(feature.get("kind","")) in ["forest","bush"]:_forest_shapes.append(points(feature.get("polygon",[])))
		elif str(feature.get("kind","")) in ["cliff","river","road","ford","landing_zone"]:_forest_exclusions.append(points(feature.get("polygon",[])))
	var painted:bool=(bool(get_meta("battlefield_presentation",false)) or (has_grid and bool(get_meta("compact_illustration",false)))) and str(get_meta("landscape","temperate"))=="temperate"
	if painted:
		_tree_meshes.resize(3)
		_prop_meshes.resize(2)
	for variant:int in ([] if painted else [1,3,5]):
		var scene:PackedScene=load("res://assets/world3d/nature/CommonTree_%d.glb"%variant) as PackedScene
		var temp:Node=scene.instantiate();var parts:Array[Dictionary]=[];_collect_tree_meshes(temp,Transform3D.IDENTITY,parts)
		var bounds:=AABB();var first:bool=true
		for part:Dictionary in parts:
			var transformed:AABB=(part.transform as Transform3D)*(part.mesh as Mesh).get_aabb()
			bounds=transformed if first else bounds.merge(transformed);first=false
		_tree_meshes.append({"parts":parts,"bounds":bounds});temp.free()
	for model:String in (["Rock_1","Rock_2","Rock_3"] if painted else ["Bush_1","Bush_2","Rock_1","Rock_2","Rock_3"]):
		var source:PackedScene=load("res://assets/world3d/nature/"+model+".glb") as PackedScene
		if source==null:continue
		var instance:Node=source.instantiate();var parts:Array[Dictionary]=[];_collect_tree_meshes(instance,Transform3D.IDENTITY,parts)
		var bounds:=AABB();var first:bool=true
		for part:Dictionary in parts:
			var box:AABB=(part.transform as Transform3D)*(part.mesh as Mesh).get_aabb();bounds=box if first else bounds.merge(box);first=false
		_prop_meshes.append({"parts":parts,"bounds":bounds,"bush":model.begins_with("Bush")});instance.free()
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade:int in range(5):
		var x:float=(blade-2)*.14;var high:float=.30+(blade%3)*.13
		for p:Vector3 in [Vector3(x-.08,0,0),Vector3(x+.08,0,0),Vector3(x+.06,high,.03)]:
			st.set_color(Color("9cb365") if blade%2==0 else Color("748f42"));st.set_normal(Vector3.UP);st.add_vertex(p)
	_grass_mesh=st.commit();_grass_material=ShaderMaterial.new();_grass_material.shader=preload("res://assets/world3d/shaders/grass.gdshader")
	if bool(get_meta("battlefield_presentation",false)) or (has_grid and bool(get_meta("compact_illustration",false))):
		verge=VergeArt.new()
		details.add_child(verge)
		verge.prepare(self)
		if has_grid and (verge.climate=="arid" or (painted and _has_temperate_headlands())):
			var palm:Node=load("res://assets/world3d/coastal_palm/tree_palm.glb").instantiate()
			_palm_parts.clear()
			_collect_tree_meshes(palm,Transform3D.IDENTITY,_palm_parts)
			for i in _palm_parts.size():
				var part:Dictionary=_palm_parts[i]
				var palm_mesh:Mesh=part.mesh
				for surface_index in palm_mesh.get_surface_count():
					var material:StandardMaterial3D=palm_mesh.surface_get_material(surface_index) as StandardMaterial3D
					if material==null:continue
					var foliage:=material.resource_name.to_lower().contains("leaf")
					if verge.climate=="arid":material.albedo_color=Color("738447") if foliage else Color("917e69")
					else:material.albedo_color=Color("699f51") if foliage else Color("ab7853")
					material.metallic=0.0
					material.roughness=.96
				var bounds:AABB=part.transform*part.mesh.get_aabb()
				_palm_bounds=bounds if i==0 else _palm_bounds.merge(bounds)
			palm.free()

func _forest_chunk(chunk:Vector2i)->Node3D:
	var result:=Node3D.new();result.name="CanopyChunk_%d_%d"%[chunk.x,chunk.y];details.add_child(result)
	if not frame.intersects(Rect2(Vector2(chunk)*256.,Vector2(256.,256.))):return result
	var rng:=RandomNumberGenerator.new();rng.seed=int(land.get("seed",714))+9281+chunk.x*7187+chunk.y*16927
	var groups:Array=[[],[],[]]
	var species_set := _tree_meshes
	if not study_canopy.is_empty():
		species_set = _tree_meshes.duplicate()
		for slot in range(3 if study_id=="old_arsenal" else 2):
			species_set[slot] = study_canopy
	var seasonal:bool=is_instance_valid(verge) and verge.climate!="temperate"
	var seasonal_trees:Array[Transform3D]=[]
	var palms:Array[Transform3D]=[]
	# Only loaded near-camera chunks are populated. The seed depends on absolute
	# chunk coordinates, so panning/LOD never moves trees or changes core terrain.
	for attempt:int in range(150 if _low else 230):
		var point:Vector2=Vector2(chunk)*256+Vector2(rng.randf(),rng.randf())*256
		var valid:bool=false
		if has_grid:
			var cell:Vector2=(point-native_grid.origin)/native_grid.cell_size
			var biome:String=native_grid.biome_at(clampi(roundi(cell.x),0,native_grid.columns-1),clampi(roundi(cell.y),0,native_grid.rows-1))
			var grove:=_color_noise.get_noise_2d(point.x*.48+27.,point.y*.48-31.)
			valid=biome in ["forest","woodland","bush"] or (biome=="grassland" and rng.randf()<(.69 if grove>.05 else .09))
		for shape:PackedVector2Array in _forest_shapes:
			if Geometry2D.is_point_in_polygon(point,shape):valid=true;break
		if not valid or not Geometry2D.is_point_in_polygon(point,polygon):continue
		var steep:bool=false
		var base_height:=height_at(point)
		for offset:Vector2 in [Vector2(5,0),Vector2(-5,0),Vector2(0,5),Vector2(0,-5)]:
			if absf(height_at(point+offset)-base_height)>3.0:steep=true;break
		if steep:continue
		for exclusion:PackedVector2Array in _forest_exclusions:
			if Geometry2D.is_point_in_polygon(point,exclusion):steep=true;break
		if steep:continue
		for road:Dictionary in _forest_road_segments:
			if road.bounds.has_point(point) and point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,road.a,road.b))<road.radius_sq:
				steep=true
				break
		if steep:continue
		for facility:Node3D in facilities.values():
			if Vector2(facility.position.x,facility.position.z).distance_to(point-origin)<(13. if has_grid else 30.):steep=true;break
		if steep:continue
		if is_instance_valid(verge) and verge.clearance_at(point)<0:continue
		if painted_shadows and seasonal:
			painted_shadows.tree(self,point,7. if verge.climate=="winter" else 5.,verge.climate)
		if seasonal:
			if not _palm_parts.is_empty() and height_at(point)<28.0 and _color_noise.get_noise_2d(point.x,point.y)>-.10:
				var palm_scale:=rng.randf_range(7.5,10.2)/maxf(.01,_palm_bounds.size.y)
				var palm_basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*palm_scale)
				var palm_foot:=Vector3(_palm_bounds.get_center().x,_palm_bounds.position.y,_palm_bounds.get_center().z)
				palms.append(Transform3D(palm_basis,world(point)-palm_basis*palm_foot))
				continue
			var size_m:=rng.randf_range(5.8,8.6) if verge.climate=="winter" else rng.randf_range(2.8,4.6)
			seasonal_trees.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size_m),world(point)))
			continue
		var species:int=rng.randi_range(0,maxi(0,_tree_meshes.size()-1))
		var bounds:AABB=species_set[species].bounds
		var base_scale:float=(12.2 if has_grid else 10.0)/maxf(.01,bounds.size.y)
		var basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*base_scale*rng.randf_range(.8,1.25))
		var anchor:Vector3=world(point)-basis*Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
		groups[species].append(Transform3D(basis,anchor))
		if painted_shadows:painted_shadows.tree(self,point,bounds.size.y*basis.y.length(),"temperate")
	for species:int in range(_tree_meshes.size()):
		if groups[species].is_empty():continue
		for part:Dictionary in species_set[species].parts:
			var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D;multi.mesh=part.mesh;multi.instance_count=groups[species].size()
			for index:int in range(groups[species].size()):multi.set_instance_transform(index,groups[species][index]*part.transform)
			var node:=MultiMeshInstance3D.new();node.name="Canopy_%d"%species;node.multimesh=multi;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if has_grid or not _low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part.material!=null:node.material_override=part.material
			result.add_child(node)
			if is_instance_valid(verge):verge.bind_leaf_lod(node)
	if not seasonal_trees.is_empty():
		_place_detail_batch(result,verge.meshes.sapling,seasonal_trees,Transform3D.IDENTITY,"SeasonalCanopy")
	if not palms.is_empty():
		for part:Dictionary in _palm_parts:
			_place_detail_batch(result,part.mesh,palms,part.transform,"CoastalPalms",part.material)
	if painted_shadows:painted_shadows.flush(result)
	if has_grid and not seasonal:_populate_ground_props(chunk,result)
	return result

func _clear_decoration(point:Vector2,radius:float)->bool:
	if not Geometry2D.is_point_in_polygon(point,polygon):return false
	for facility:Node3D in facilities.values():
		if Vector2(facility.position.x,facility.position.z).distance_to(point-origin)<18+radius:return false
	for segment:Dictionary in _decoration_road_segments:
		var bounds:Rect2=segment.bounds
		if not bounds.grow(radius).has_point(point):continue
		var clearance:=float(segment.width)+radius
		if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,segment.a,segment.b))<clearance*clearance:return false
	return true

func _populate_ground_props(chunk:Vector2i,parent:Node3D)->void:
	var rng:=RandomNumberGenerator.new();rng.seed=71817+chunk.x*37127+chunk.y*10391
	var groups:Array=[]
	for prop:Dictionary in _prop_meshes:groups.append([])
	var grass:Array[Transform3D]=[]
	for i:int in range(700 if _low else 1800):
		var p:Vector2=Vector2(chunk)*256+Vector2(rng.randf(),rng.randf())*256
		if not native_grid.contains(p):continue
		if p.distance_squared_to(scenic_anchor)<6.*6.:continue
		var cell:Vector2=(p-native_grid.origin)/native_grid.cell_size
		var biome:String=native_grid.biome_at(clampi(roundi(cell.x),0,native_grid.columns-1),clampi(roundi(cell.y),0,native_grid.rows-1))
		var h:float=height_at(p)
		if h<.15 or h< native_grid.water_at(p)+.08 or not _clear_decoration(p,1.8):continue
		var slope:float=Vector2(height_at(p+Vector2(2,0))-height_at(p-Vector2(2,0)),height_at(p+Vector2(0,2))-height_at(p-Vector2(0,2))).length()/4.0
		if slope>.65:continue
		var basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.7,1.8))
		if biome in ["forest","grassland","mountain"]:grass.append(Transform3D(basis,world(p,.02)))
		if i%12!=0 or _prop_meshes.is_empty():continue
		var species:int=rng.randi_range(0,_prop_meshes.size()-1);var prop:Dictionary=_prop_meshes[species]
		if bool(prop.bush) and biome not in ["forest","grassland"]:continue
		var bounds:AABB=prop.bounds;var target:float=1.7 if bool(prop.bush) else 2.1
		var scale:float=target/maxf(.1,bounds.size.y)*rng.randf_range(.8,1.2)
		basis=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale)
		groups[species].append(Transform3D(basis,world(p,-.03)-basis*Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)))
	for species:int in range(_prop_meshes.size()):
		if groups[species].is_empty():continue
		for part:Dictionary in _prop_meshes[species].parts:_place_detail_batch(parent,part.mesh,groups[species],part.transform,"Undergrowth",part.material)
	if not grass.is_empty():_place_detail_batch(parent,_grass_mesh,grass,Transform3D.IDENTITY,"WindInGrass",_grass_material,false)

func _place_detail_batch(parent:Node3D,mesh:Mesh,transforms:Array,local:Transform3D,label:String,material:Material=null,shadows:bool=true)->void:
	var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D;multi.mesh=mesh;multi.instance_count=transforms.size()
	for i:int in range(transforms.size()):multi.set_instance_transform(i,transforms[i]*local)
	var node:=MultiMeshInstance3D.new();node.name=label;node.multimesh=multi;node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and (not _low or label in ["SeasonalCanopy","CoastalPalms"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	if is_instance_valid(verge):verge.bind_leaf_lod(node)

func _show_forest(focus:Vector2,span:float)->void:
	if is_instance_valid(verge):verge.select_leaf_lod(self,span)
	if (_forest_shapes.is_empty() and not has_grid) or _tree_meshes.is_empty():return
	var radius:float=minf(650,maxf(200,span*.75))
	var low:=Vector2i(floori((focus.x-radius)/256),floori((focus.y-radius)/256))
	var high:=Vector2i(floori((focus.x+radius)/256),floori((focus.y+radius)/256))
	low=low.max(Vector2i((frame.position/256.).floor()))
	high=high.min(Vector2i((frame.end/256.).floor()))
	var window:=Rect2i(low,high-low+Vector2i.ONE)
	window.size=window.size.max(Vector2i.ZERO)
	if window==_forest_window:return
	_forest_window=window
	# A small island fits in a few batches. Reuse each visited batch on return.
	# Large terrain streams out as before so its memory use stays bounded.
	var retain:=has_grid and maxf(frame.size.x,frame.size.y)<=1024.
	for y:int in range(low.y,high.y+1):
		for x:int in range(low.x,high.x+1):
			var key:=Vector2i(x,y)
			if not _forest_chunks.has(key):_forest_chunks[key]=_forest_chunk(key)
			else:_forest_chunks[key].show()
	for key:Vector2i in _forest_chunks.keys():
		if window.has_point(key):continue
		if retain:_forest_chunks[key].hide()
		else:
			_forest_chunks[key].free()
			_forest_chunks.erase(key)

func _collect_tree_meshes(node:Node, transform:Transform3D, result:Array[Dictionary])->void:
	var local:Transform3D=transform
	if node is Node3D:local=transform*(node as Node3D).transform
	if node is MeshInstance3D:
		var item:MeshInstance3D=node as MeshInstance3D
		if item.mesh!=null:
			var mesh:Mesh=item.mesh.duplicate()
			for index:int in range(mesh.get_surface_count()):
				var original:StandardMaterial3D=mesh.surface_get_material(index) as StandardMaterial3D
				if original==null:continue
				var material:StandardMaterial3D=original.duplicate() as StandardMaterial3D
				if material.albedo_texture==null:
					var palette:Dictionary={"Green":"4d963f","DarkGreen":"266543","White":"d6d4b5","Black":"374b39","Wood":"795639","Rock":"a59b81"}
					if palette.has(original.resource_name):material.albedo_color=Color(str(palette[original.resource_name]))
				material.roughness=.94;mesh.surface_set_material(index,material)
			result.append({"mesh":mesh,"transform":local,"material":item.material_override})
	for child:Node in node.get_children():_collect_tree_meshes(child,local,result)

func _has_temperate_headlands()->bool:
	if study_id in ["iron_citadel","storm_relay","old_arsenal"]:return false
	return bool(get_meta("compact_illustration",false)) and str(land.get("geography",{}).get("id","")).begins_with("compact-")

func set_detail(near:bool,focus:Vector2=Vector2.ZERO,span:float=500)->void:
	if is_instance_valid(details):details.visible=near
	_update_water(focus,span)
	if near:_show_forest(focus,span)
	if is_instance_valid(verge):verge.show_near(near,focus,span)

func release()->void:
	if is_instance_valid(root):root.free()
	verge=null
	facilities.clear();_materials.clear();_pieces.clear()

