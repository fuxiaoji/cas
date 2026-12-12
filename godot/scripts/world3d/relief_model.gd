extends Node3D
## Shared presentation mesh for the survey studies and the delta chapter.
const Studies = preload("res://scripts/world3d/island_studies.gd")
const Mason = preload("res://scripts/forks/terrain_mesh.gd")
const PALETTE := {
	"caldera": ["234f65","227889","56aaa1","dbc181","77a34f","397b54","88513e","593e44","b27f56","shoal_watch"],
	"tidal_forks": ["1a5064","2d7886","69b19f","d3ad6d","91ac54","448657","957854","958763","d2ac67","storm_relay"],
	"blue_fjord": ["21415f","347794","74bbc5","d7c69a","83aa9e","396e79","8799a9","57627e","ddeaed","cloudbreak"]
}
const LANDMARKS := {
	"caldera":Vector2i(-20,310), "tidal_forks":Vector2i(-225,200), "blue_fjord":Vector2i(-295,130),
}
const WIDTH := 181
const COUNT := WIDTH*WIDTH
const TIDE_SCALE := 1.91
var peak := 0.0
var tree_count := 0

static func _valid(id: String,data: Variant) -> bool:
	if not data is Dictionary or data.get("id") != "study-"+id.replace("_","-")+"-v1": return false
	var field: Dictionary = data.get("heightfield",{})
	if field.get("columns")!=WIDTH or field.get("rows")!=WIDTH or field.get("cell_size_m")!=5: return false
	return field.get("heights",[]).size()==COUNT and data.get("biomes",[]).size()==COUNT and data.get("water_levels",[]).size()==COUNT

static func read_grid(id: String) -> Dictionary:
	if not PALETTE.has(id): return {}
	var file := FileAccess.open("res://data/island-studies/"+id+".json",FileAccess.READ)
	if not file: return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	return data if _valid(id,data) else {}

func build(id: String, reserved := PackedByteArray(), source := {}) -> bool:
	if not PALETTE.has(id): return false
	if not reserved.is_empty() and reserved.size()!=COUNT: return false
	var data := read_grid(id) if source.is_empty() else source
	if not _valid(id,data): return false
	var field: Dictionary = data.heightfield
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var triangles := PackedInt32Array()
	vertices.resize(COUNT)
	normals.resize(COUNT)
	colors.resize(COUNT)
	triangles.resize((WIDTH-1)*(WIDTH-1)*6)
	var paint: Array[Color] = []
	for k in 9: paint.append(Color(PALETTE[id][k]))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	var trees: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var brush: Array[Transform3D] = []
	var signpost: Vector2i = LANDMARKS[id]
	var detail := RandomNumberGenerator.new()
	detail.seed = int(data.seed)+873
	var accents := Mason.new()
	var surf_scale := 1.55 if id!="tidal_forks" else TIDE_SCALE
	var cursor := 0
	for j in COUNT:
		var x := j%WIDTH
		var z := floori(float(j)/WIDTH)
		var h := float(field.heights[j])
		peak = maxf(peak,h)
		var lake := float(data.water_levels[j])
		var kind := str(data.biomes[j])
		var v := Vector3(x*5.-450.,maxf(maxf(0.,lake),h)*surf_scale,z*5.-450.)
		vertices[j] = v
		var tone := paint[0]
		if h<=0:
			tone = paint[0].lerp(paint[1],smoothstep(-24.,-8.,h))
			tone = tone.lerp(paint[2],smoothstep(-10.,-1.8,h))
			tone = tone.lerp(Color("a4dbc0"),smoothstep(-1.2,0.,h))
			var margin := mini(mini(x,z),mini(WIDTH-1-x,WIDTH-1-z))
			tone = paint[0].lerp(tone,smoothstep(0.,9.,margin))
			if margin>2 and detail.randf()<.013:
				_glint(accents,v,h,detail,id=="blue_fjord")
		elif lake>h:
			tone = paint[2].lerp(Color("3895af"),smoothstep(0.,9.,lake-h))
			if detail.randf()<.046: _glint(accents,v,-4.,detail,true)
		else:
			match kind:
				"sand": tone = paint[3]
				"forest": tone = paint[5].lerp(paint[4],.28)
				"swamp": tone = paint[5].lerp(paint[2],.46)
				"mountain": tone = paint[6].lerp(paint[8],smoothstep(38.,97.,h))
				"sea_cliff": tone = paint[7]
				_: tone = paint[4]
			if id=="blue_fjord":
				tone = tone.lerp(Color("d1e4ec"),smoothstep(58.,83.,h+sin(x*.42)*6))
			tone = tone.lightened(rng.randf_range(0.,.053))
			var vacant := (reserved.is_empty() or not reserved[j]) and Vector2(v.x-signpost.x,v.z-signpost.y).length_squared()>225.
			if h>1.8 and kind in ["forest","mountain","grassland"] and rng.randf() < (.096 if kind=="forest" else .016):
				var batch := trees if kind=="forest" else (rocks if kind=="mountain" else brush)
				var scale_amount := rng.randf_range(1.06,1.79)
				var yaw := rng.randf()*TAU
				if vacant:
					if kind=="mountain": scale_amount *= 1.52
					var sink := scale_amount*1.35 if kind=="mountain" else .45
					batch.append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_amount),v-Vector3.UP*sink))
			if vacant and kind in ["swamp","sea_cliff","sand"]:
				var chance := .133 if kind=="swamp" else (.024 if kind=="sea_cliff" else .009)
				if detail.randf()<chance:
					var size := detail.randf_range(.95,2.08)
					var set_pieces := brush if kind=="swamp" else rocks
					var base := v-Vector3.UP*(.3 if kind=="swamp" else size*.85)
					set_pieces.append(Transform3D(Basis(Vector3.UP,detail.randf()*TAU).scaled(Vector3.ONE*size),base))
		colors[j] = tone
		if x<WIDTH-1 and z<WIDTH-1:
			triangles[cursor]=j
			triangles[cursor+1]=j+1
			triangles[cursor+2]=j+WIDTH
			triangles[cursor+3]=j+1
			triangles[cursor+4]=j+WIDTH+1
			triangles[cursor+5]=j+WIDTH
			cursor+=6
	for j in COUNT:
		var x := j%WIDTH
		var dx := vertices[j-1].y-vertices[j+1].y if x>0 and x<WIDTH-1 else 0.
		var dz := vertices[j-WIDTH].y-vertices[j+WIDTH].y if j>=WIDTH and j<COUNT-WIDTH else 0.
		normals[j] = Vector3(dx,10.,dz).normalized()
		if x<WIDTH-1 and j<COUNT-WIDTH and field.heights[j]<2. and field.heights[j]>-5.:
			_breaker(accents,vertices,field.heights,j,detail)
	# Keep the outer swell off the grid boundary when the view pans beyond it.
	for i in 460:
		var az := detail.randf_range(0.,TAU)
		var radius := detail.randf_range(450.,985.)
		var p := Vector3(cos(az),0,sin(az))*radius
		if maxf(absf(p.x),absf(p.z))>450.: _glint(accents,p,-27.,detail,id=="blue_fjord")
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = triangles
	var terrain := ArrayMesh.new()
	terrain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var surface := MeshInstance3D.new()
	surface.mesh = terrain
	surface.material_override = material
	add_child(surface)
	accents.place(surface,"SurfaceRipples")
	var monument := Studies.asset(PALETTE[id][9],"landmark") as ArrayMesh
	if monument:
		var marker := MeshInstance3D.new()
		marker.name = "CoastalHeritage"
		marker.mesh = monument
		marker.position = vertices[(90+roundi(signpost.y/5.))*WIDTH+90+roundi(signpost.x/5.)]
		marker.rotation.y = .42
		marker.scale = Vector3.ONE*(1.44 if id=="tidal_forks" else 2.)
		surface.add_child(marker)
	var sea := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(5000,5000)
	var sea_paint := StandardMaterial3D.new()
	sea_paint.albedo_color = paint[0]
	sea_paint.roughness = 1.
	sea_paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	sheet.material = sea_paint
	sea.mesh = sheet
	sea.position.y = -.25
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	tree_count = trees.size()
	_batch(PALETTE[id][9],"tree",trees)
	_batch(PALETTE[id][9],"rocks",rocks)
	_batch(PALETTE[id][9],"patch",brush)
	return true

func _glint(mesh,p: Vector3,h: float,rng: RandomNumberGenerator,ice: bool) -> void:
	var a := p+Vector3.UP*.22
	var run := Vector3(.91,0,-.41)*rng.randf_range(1.85,7.3)
	var tone := Color("548da3") if ice else Color("489294")
	if h> -10.: tone = Color("99d1c1")
	if rng.randf()<.26:
		mesh.strip(a-run+Vector3.BACK*2.5,a+Vector3.BACK*2.5,1.,tone)
		tone = tone.lightened(.24)
	mesh.strip(a-run,a+run,rng.randf_range(.75,1.55),tone)

# Interpolate the shallow contour rather than stamping foam on the grid axes.
func _breaker(mesh,points: PackedVector3Array,h: Array,j: int,rng: RandomNumberGenerator) -> void:
	const LINE := -1.65
	if rng.randf()<.23: return
	var prev := j+WIDTH
	var start := Vector3.INF
	for next: int in [j,j+1,j+1+WIDTH,j+WIDTH]:
		if (h[prev]<LINE)!=(h[next]<LINE):
			var pt := points[prev].lerp(points[next],inverse_lerp(h[prev],h[next],LINE))
			pt.y = .18
			if start!=Vector3.INF:
				mesh.strip(start,pt,rng.randf_range(.84,1.6),Color("aad7c1"))
				return
			start = pt
		prev = next

func _batch(palette: String, kind: String, poses: Array[Transform3D]) -> void:
	var mesh := Studies.asset(palette,kind) as ArrayMesh
	if poses.is_empty() or mesh==null: return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = poses.size()
	for index in poses.size(): batch.set_instance_transform(index,poses[index])
	var group := MultiMeshInstance3D.new()
	group.multimesh = batch
	add_child(group)
