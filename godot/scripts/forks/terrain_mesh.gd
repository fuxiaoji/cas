extends RefCounted
## A single opaque vertex-colour mesh for a whole set of static scenery.
## Faces take an outward direction so winding stays correct on either bank.
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _tones := PackedColorArray()
var _indices := PackedInt32Array()

func face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tone: Color,out: Vector3) -> void:
	var n := (c-a).cross(b-a).normalized()
	var start := _vertices.size()
	var flip := n.dot(out)<0
	if flip: n = -n
	for v in [a,b,c,d]:
		_vertices.append(v)
		_normals.append(n)
		_tones.append(tone)
	for index: int in ([0,2,1,2,0,3] if flip else [0,1,2,2,3,0]):
		_indices.append(start+index)

func box(base: Vector3,width: float,height: float,depth: float,tone: Color,angle := 0.) -> void:
	var u := Vector3(cos(angle),0,sin(angle))*width*.5
	var v := Vector3(-sin(angle),0,cos(angle))*depth*.5
	var h := Vector3.UP*height
	face(base-u-v+h,base-u+v+h,base+u+v+h,base+u-v+h,tone,Vector3.UP)
	for sign_value: int in [-1,1]:
		var a := base+u*sign_value
		var b := base+v*sign_value
		face(a-v,a+v,a+v+h,a-v+h,tone.darkened(.12),u*sign_value)
		face(b-u,b+u,b+u+h,b-u+h,tone.darkened(.04),v*sign_value)

func strip(a: Vector3,b: Vector3,width: float,tone: Color,depth := 0.) -> void:
	var side := Vector3.UP.cross(b-a).normalized()*(width*.5)
	face(a-side,a+side,b+side,b-side,tone,Vector3.UP)
	if depth <= 0: return
	var h := Vector3.DOWN*depth
	for edge: Vector3 in [-side,side]:
		face(a+edge,b+edge,b+edge+h,a+edge+h,tone.darkened(.26),edge)

func place(node: Node3D,label: String) -> void:
	if _vertices.is_empty(): return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _tones
	arrays[Mesh.ARRAY_INDEX] = _indices
	var model := ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 1.
	paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = model
	part.material_override = paint
	node.add_child(part)
