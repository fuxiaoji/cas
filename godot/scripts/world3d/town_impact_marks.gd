extends RefCounted
## Cosmetic overlays on real registered residential geometry. No state enters the simulation.
const SOOT:=preload("res://shaders/town_impact_soot.gdshader")
var patches:Array[Dictionary]=[]
var houses:Dictionary={}
var history:Array[String]=[]
var sites:Array[Dictionary]=[]
var surface_id:=0
var chip_paint:StandardMaterial3D

func clear()->void:
	for entry:Dictionary in patches:
		if is_instance_valid(entry.chips):entry.chips.free()
	for record:Dictionary in houses.values():
		for part in record.previous:
			if is_instance_valid(part):part.material_overlay=record.previous[part]
	patches.clear()
	houses.clear()
	history.clear()

func observe(surface,point:Vector2,event_id:String,radius:float,low:bool)->bool:
	if surface_id!=surface.get_instance_id():
		clear()
		sites.clear()
		surface_id=surface.get_instance_id()
		for row:Dictionary in surface.land.get("town",{}).get("buildings",[]):
			var b:Node3D=surface.facilities.get("town:"+str(row.get("id","")))
			if not is_instance_valid(b) or not b.has_meta("native_roof_style"):continue
			var poly:PackedVector2Array=surface.points(row.get("footprint",[]))
			if poly.size()>2:
				var bounds:=Rect2(poly[0],Vector2.ZERO)
				for p:Vector2 in poly:bounds=bounds.expand(p)
				sites.append({"building":b,"poly":poly,"bounds":bounds})
	if history.has(event_id):return true
	for site in sites:
		if not site.bounds.has_point(point) or not Geometry2D.is_point_in_polygon(point,site.poly):continue
		var b:Node3D=site.building
		var local:=b.to_local(surface.root.to_global(surface.world(point)))
		var near_faces:=_roof_faces(b,Vector2(local.x,local.z),radius*1.25)
		var anchor:=_top(near_faces,Vector2(local.x,local.z),float(b.get_meta("native_height_m"))+8)
		if not anchor.is_finite() or anchor.y<float(b.get_meta("native_height_m"))*.5:continue
		var on_house:=0
		for entry in patches:
			if entry.building==b:on_house+=1
		if on_house>=(2 if low else 4):
			for i in patches.size():
				if patches[i].building==b:_remove(i);break
		if patches.size()>=(6 if low else 12):_remove(0)
		if not houses.has(b):
			var paint:=ShaderMaterial.new();paint.shader=SOOT;paint.render_priority=2
			houses[b]={"paint":paint,"previous":{}}
		var chips:=_chips(b,near_faces,anchor,radius,event_id.hash(),low)
		patches.append({"building":b,"anchor":anchor,"radius":radius,"chips":chips,"id":event_id})
		history.append(event_id)
		if history.size()>96:history.pop_front()
		_refresh(b)
		return true
	return false

func _roof_faces(b:Node3D,point:Vector2,r:float)->PackedVector3Array:
	var result:=PackedVector3Array()
	var vicinity:=Rect2(point-Vector2.ONE*r,Vector2.ONE*r*2)
	for child in b.get_children():
		if not child is MeshInstance3D or not str(child.name).begins_with("Settlement_") or child.mesh==null:continue
		var box:AABB=child.transform*child.get_aabb()
		if not vicinity.intersects(Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)),true):continue
		var faces:PackedVector3Array=child.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var a:Vector3=child.transform*faces[i]
			var c:Vector3=child.transform*faces[i+1]
			var d:Vector3=child.transform*faces[i+2]
			if absf((c-a).cross(d-a).y)<.001:continue
			var bounds:=Rect2(Vector2(a.x,a.z),Vector2.ZERO).expand(Vector2(c.x,c.z)).expand(Vector2(d.x,d.z))
			if vicinity.intersects(bounds,true):result.append(a);result.append(c);result.append(d)
	return result

func _top(faces:PackedVector3Array,at:Vector2,y:float)->Vector3:
	var high:=-INF
	var origin:=Vector3(at.x,y,at.y)
	for i in range(0,faces.size(),3):
		var hit=Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,faces[i],faces[i+1],faces[i+2])
		if hit is Vector3:high=maxf(high,hit.y)
	return Vector3(at.x,high,at.y)

func _chips(b:Node3D,faces:PackedVector3Array,origin:Vector3,r:float,seed_id:int,low:bool)->MeshInstance3D:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rng:=RandomNumberGenerator.new();rng.seed=seed_id
	var emitted:=0
	for i in (6 if low else 13):
		var direction:=Vector2.from_angle(rng.randf()*TAU)
		var at:=Vector2(origin.x,origin.z)+direction*r*rng.randf_range(.12,.82)
		var p:=_top(faces,at,origin.y+5)
		if not p.is_finite() or absf(p.y-origin.y)>1.35:continue
		p.y+=.04
		var length:=rng.randf_range(.13,.34)
		var ahead:=Vector3(direction.x,0,direction.y)*length
		var side:=Vector3(-direction.y,0,direction.x)*length*.52
		var tip:=p+Vector3.UP*length*.50
		var shade:=Color("958675") if i%3==0 else Color("514b45") if i%3==1 else Color("a29e91")
		for v in [p-ahead,p+side,tip,p+side,p+ahead,tip,p+ahead,p-side,tip,p-side,p-ahead,tip]:
			st.set_color(shade);st.add_vertex(v)
		emitted+=1
	var node:=MeshInstance3D.new();node.name="ImpactRoofChips"
	if emitted>0:
		st.generate_normals();node.mesh=st.commit()
		if chip_paint==null:
			chip_paint=StandardMaterial3D.new();chip_paint.vertex_color_use_as_albedo=true;chip_paint.roughness=1;chip_paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		node.material_override=chip_paint
	b.add_child(node,true)
	return node

func _remove(index:int)->void:
	var old:Dictionary=patches.pop_at(index);old.chips.free()
	_refresh(old.building)

func _refresh(b:Node3D)->void:
	var record:Dictionary=houses[b]
	var visible_centers:=PackedVector4Array()
	for entry in patches:
		if entry.building!=b:continue
		var p:=b.to_global(entry.anchor)
		visible_centers.append(Vector4(p.x,p.y,p.z,entry.radius))
	var count:=visible_centers.size()
	visible_centers.resize(4)
	record.paint.set_shader_parameter("centers",visible_centers)
	record.paint.set_shader_parameter("count",count)
	for child in b.get_children():
		if not child is MeshInstance3D or not str(child.name).begins_with("Settlement_"):continue
		var box:AABB=child.transform*child.get_aabb()
		var overlaps:=false
		for entry in patches:
			if entry.building==b and box.grow(entry.radius*1.62).has_point(entry.anchor):overlaps=true;break
		if overlaps and not record.previous.has(child):
			record.previous[child]=child.material_overlay;child.material_overlay=record.paint
		elif not overlaps and record.previous.has(child):
			child.material_overlay=record.previous[child];record.previous.erase(child)
	if count==0:houses.erase(b)
