extends RefCounted
## Visual finish for the exposed boundaries of published stepped land.
## Walls use the exact original two triangles. The upper lip is a narrow
## surface overlay inside the high parcel and above the vegetation paint.
const FACE := preload("res://shaders/plateau_rock_face.gdshader")
const LIP := preload("res://shaders/plateau_weathered_lip.gdshader")
const LIP_WIDTH := 4.4
const LIP_LIFT := 0.045

var walls := SurfaceTool.new()
var rims := SurfaceTool.new()
var segments := 0
var rim_segments := 0

func _init() -> void:
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	rims.begin(Mesh.PRIMITIVE_TRIANGLES)

func _inside_normal(shape:PackedVector2Array, i:int) -> Vector2:
	var start:=shape[posmod(i,shape.size())]
	var end:=shape[posmod(i+1,shape.size())]
	# Native islands use 14-km coordinates. Subtract the first vertex before
	# computing orientation so a very close test point never swaps sides.
	var signed_area:=0.
	for k in shape.size():
		signed_area+=(shape[k]-shape[0]).cross(shape[(k+1)%shape.size()]-shape[0])
	return (end-start).orthogonal().normalized()*(-1. if signed_area>0 else 1.)

func _lip_inset(previous:Vector2,following:Vector2) -> Vector2:
	var join:Vector2=(previous+following).normalized()
	return join*(LIP_WIDTH/maxf(.55,join.dot(following)))

func add_face(shape:PackedVector2Array, i:int, origin:Vector2, high:float, low:float, along:float) -> void:
	var first:Vector2=shape[i]-origin
	var last:Vector2=shape[(i+1)%shape.size()]-origin
	var end_along:=along+first.distance_to(last)
	var inward:=_inside_normal(shape,i)
	var normal:=Vector3(-inward.x,0,-inward.y)
	var top_a:=Vector3(first.x,high,first.y)
	var top_b:=Vector3(last.x,high,last.y)
	var low_a:=Vector3(first.x,low,first.y)
	var low_b:=Vector3(last.x,low,last.y)
	var points:=PackedVector3Array([top_a,top_b,low_a,top_b,low_b,low_a])
	var tex:=PackedVector2Array([Vector2(along,high),Vector2(end_along,high),Vector2(along,low),Vector2(end_along,high),Vector2(end_along,low),Vector2(along,low)])
	for k in points.size():
		walls.set_normal(normal)
		walls.set_uv(tex[k])
		walls.set_uv2(Vector2(high-points[k].y,0.))
		walls.add_vertex(points[k])
	segments+=1

func add_rim(shape:PackedVector2Array, i:int, origin:Vector2, high:float, along:float) -> void:
	var first:Vector2=shape[i]-origin
	var last:Vector2=shape[(i+1)%shape.size()]-origin
	var end_along:=along+first.distance_to(last)
	var inward:=_inside_normal(shape,i)
	var top_a:=Vector3(first.x,high,first.y)
	var top_b:=Vector3(last.x,high,last.y)
	var left:=_lip_inset(_inside_normal(shape,i-1),inward)
	var right:=_lip_inset(inward,_inside_normal(shape,i+1))
	var ia:=top_a+Vector3(left.x,0,left.y)
	var ib:=top_b+Vector3(right.x,0,right.y)
	var band:=PackedVector3Array([top_a,top_b,ia,top_b,ib,ia])
	var distances:=PackedVector2Array([Vector2(along,0),Vector2(end_along,0),Vector2(along,LIP_WIDTH),Vector2(end_along,0),Vector2(end_along,LIP_WIDTH),Vector2(along,LIP_WIDTH)])
	for k in band.size():
		rims.set_normal(Vector3.UP)
		rims.set_uv(distances[k])
		rims.add_vertex(band[k]+Vector3.UP*LIP_LIFT)
	rim_segments+=1

func finish(parent:Node3D,climate:String,grain:Texture2D,material_registry:Dictionary) -> void:
	for is_rim:bool in [false,true]:
		if (is_rim and rim_segments==0) or (not is_rim and segments==0):continue
		var st:=rims if is_rim else walls
		st.index()
		var part:=MeshInstance3D.new()
		part.name="WeatheredPlateauRims" if is_rim else "NativeCliffFaces"
		part.mesh=st.commit()
		var paint:=ShaderMaterial.new()
		paint.shader=LIP if is_rim else FACE
		paint.set_shader_parameter("grain",grain)
		paint.set_shader_parameter("climate",1 if climate=="winter" else 2 if climate=="arid" else 0)
		material_registry["plateau_lip" if is_rim else "plateau_face"]=paint
		part.material_override=paint
		if is_rim:part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.set_meta("published_edges",rim_segments if is_rim else segments)
		parent.add_child(part)
