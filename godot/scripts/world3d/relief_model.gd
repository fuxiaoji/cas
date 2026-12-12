extends Node3D
## Small presentation mesh for the three fictional survey studies. Not a battle surface.
const Studies = preload("res://scripts/world3d/island_studies.gd")
const PALETTE := {
	"caldera": ["234f65","218892","62cdbf","f7dd9b","87b95a","397b54","88513e","593e44","b27f56","shoal_watch"],
	"tidal_forks": ["1a5064","308494","87d2b5","edd399","b0c961","448657","957854","958763","d2ac67","storm_relay"],
	"blue_fjord": ["21415f","347794","93d4db","d7c69a","96bdae","396e79","8799a9","57627e","ddeaed","cloudbreak"]
}
const WIDTH := 181
const COUNT := WIDTH*WIDTH
var peak := 0.0
var tree_count := 0

func build(id: String) -> bool:
	if not PALETTE.has(id): return false
	var file := FileAccess.open("res://data/island-studies/"+id+".json",FileAccess.READ)
	if not file: return false
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("id") != "study-"+id.replace("_","-")+"-v1": return false
	var field: Dictionary = data.get("heightfield",{})
	if field.get("columns")!=WIDTH or field.get("rows")!=WIDTH or field.get("cell_size_m")!=5: return false
	if field.get("heights",[]).size()!=COUNT or data.get("biomes",[]).size()!=COUNT or data.get("water_levels",[]).size()!=COUNT: return false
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
	var surf_scale := 1.55 if id!="tidal_forks" else 1.91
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
			tone = tone.lerp(Color("c2f1dc"),smoothstep(-1.85,0.,h))
			var margin := mini(mini(x,z),mini(WIDTH-1-x,WIDTH-1-z))
			tone = paint[0].lerp(tone,smoothstep(0.,9.,margin))
		elif lake>h:
			tone = paint[2]
		else:
			match kind:
				"sand": tone = paint[3]
				"forest": tone = paint[5].lerp(paint[4],.28)
				"swamp": tone = paint[5].lerp(paint[2],.46)
				"mountain": tone = paint[6].lerp(paint[8],smoothstep(38.,97.,h))
				"sea_cliff": tone = paint[7]
				_: tone = paint[4]
			if id=="blue_fjord":
				tone = tone.lerp(Color("f2f9f9"),smoothstep(58.,83.,h+sin(x*.42)*6))
			tone = tone.lightened(rng.randf_range(0.,.053))
			if h>1.8 and kind in ["forest","mountain","grassland"] and rng.randf() < (.096 if kind=="forest" else .016):
				var batch := trees if kind=="forest" else (rocks if kind=="mountain" else brush)
				var scale_amount := rng.randf_range(1.06,1.79)
				batch.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_amount),v-Vector3.UP*.45))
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
