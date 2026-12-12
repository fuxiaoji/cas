extends RefCounted
## One terrain-following mesh per stationary scenery batch on the low-cost renderer.
var material:=ShaderMaterial.new()
var _points:=PackedVector3Array()
var _colors:=PackedColorArray()

func _init()->void:
	material.shader=preload("res://shaders/island_ground_shadow.gdshader")

func tree(surface,point:Vector2,height:float,climate:String)->void:
	var axis:=Vector2(.81,-.59) if climate!="winter" else Vector2(.67,-.74)
	if climate=="palm":
		var crown:=point+axis*height*.82
		_twig(surface,point,crown,height*.046)
		for i in 9:
			var angle:=TAU*i/9.+sin(point.x)*.5
			var direction:=Vector2.from_angle(angle)
			var tip:=crown+direction*height*(.39+.09*cos(i))
			var leaf_center:=crown.lerp(tip,.47)
			var side:=direction.orthogonal()*height*.070
			_patch(surface,leaf_center,PackedVector2Array([crown,leaf_center+side,tip,leaf_center-side]),.78)
		return
	if climate=="winter":
		var end:=point+axis*height*1.34
		var side:=axis.orthogonal()
		_twig(surface,point,end,height*.037)
		for i in 5:
			var t:float=.26+i*.12
			var branch:=point.lerp(end,t)
			var tip:=branch+axis*height*(.35-i*.031)+side*height*(.25-i*.022)*(-1. if i%2==0 else 1.)
			_twig(surface,branch,tip,height*.020)
		return
	var width:=height*(.32 if climate=="temperate" else .24)
	var center:=point+axis*height*.67
	var outline:=PackedVector2Array()
	for i in 10:
		var a:=TAU*i/10.
		var radius:=1.+.075*sin(a*3.+point.x)
		outline.append(center+(axis*cos(a)*height*.64+axis.orthogonal()*sin(a)*width)*radius)
	_patch(surface,center,outline,.77)

func boulder(surface,point:Vector2,radius:float)->void:
	var center:=point+Vector2(.60,-.42)*radius
	var rim:=PackedVector2Array()
	for i in 9:
		var angle:=TAU*i/9.
		rim.append(center+Vector2(cos(angle)*1.45,sin(angle)*.94)*radius)
	_patch(surface,center,rim,.73)

func _twig(surface,a:Vector2,b:Vector2,half_width:float)->void:
	var edge:Vector2=(b-a).normalized().orthogonal()*half_width
	var root_left:Vector3=surface.world(a-edge,.09)
	var root_right:Vector3=surface.world(a+edge,.09)
	var tip:Vector3=surface.world(b,.09)
	for v:Vector3 in [root_left,tip,root_right]:
		_points.append(v);_colors.append(Color(1,1,1,.65))

func houses(surface)->void:
	for row:Dictionary in surface.land.get("town",{}).get("buildings",[]):
		var footprint:PackedVector2Array=surface.points(row.get("footprint",[]))
		if footprint.size()>=3:_roof(surface,footprint,float(row.get("height_m",6.)))
	var street:=surface.details.get_node_or_null("CoastalSettlement/CompactCivilianStreet") as Node3D
	if street:
		for house:Node3D in street.get_children():
			if not house.has_meta("plot_world"):continue
			var yard:Rect2=house.get_meta("plot_world")
			var box:=PackedVector2Array([yard.position,Vector2(yard.end.x,yard.position.y),yard.end,Vector2(yard.position.x,yard.end.y)])
			_roof(surface,box,7.)
	flush(surface.details)

func _roof(surface,base:PackedVector2Array,height:float)->void:
	var silhouette:=base.duplicate()
	for p in base:silhouette.append(p+Vector2(.81,-.59)*height*1.18)
	var hull:=Geometry2D.convex_hull(silhouette)
	hull.resize(hull.size()-1)
	var center:=Vector2.ZERO
	for p in hull:center+=p
	_patch(surface,center/float(hull.size()),hull,.84)

func _patch(surface,center:Vector2,outline:PackedVector2Array,power:float)->void:
	# The inner ring keeps shadows attached on sloping ground. Soften the outer edge only.
	var middle:Vector3=surface.world(center,.085)
	for i in outline.size():
		var a:Vector2=outline[i];var b:Vector2=outline[(i+1)%outline.size()]
		var inner_a:Vector3=surface.world(center.lerp(a,.85),.085)
		var inner_b:Vector3=surface.world(center.lerp(b,.85),.085)
		var outer_a:Vector3=surface.world(a,.085);var outer_b:Vector3=surface.world(b,.085)
		for v:Vector3 in [middle,inner_a,inner_b,inner_a,outer_a,outer_b,inner_a,outer_b,inner_b]:_points.append(v)
		for alpha:float in [power,power,power,power,0.,0.,power,0.,power]:_colors.append(Color(1.,1.,1.,alpha))

func flush(parent:Node3D)->void:
	if _points.is_empty():return
	var data:=[];data.resize(Mesh.ARRAY_MAX);data[Mesh.ARRAY_VERTEX]=_points;data[Mesh.ARRAY_COLOR]=_colors
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var instance:=MeshInstance3D.new();instance.name="PaintedCastShadows";instance.mesh=mesh;instance.material_override=material
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(instance)
	_points=PackedVector3Array();_colors=PackedColorArray()
