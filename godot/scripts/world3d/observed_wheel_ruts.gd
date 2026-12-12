extends RefCounted
## Paired scenic impressions from consecutive public positions of a visible land vehicle.
## Rendering only: native geometry, unit positions and movement are read-only.
const GROUND_MODELS := ["cas_tank_cc0","cas_amphibious_apc","cas_self_propelled_artillery"]
const TONES := {
	"winter":[Color("65737d"),Color("a8b0b4"),Color("e6e9e5")],
	"sand":[Color("8d7050"),Color("b29872"),Color("d6bf98")],
	"grass":[Color("5b6047"),Color("778163"),Color("9b9c74")],
	"road":[Color("606366"),Color("7d7c75"),Color("94938a")]
}
var segments:Array[Dictionary]=[]
var anchors:Dictionary={}
var node:MeshInstance3D
var material:StandardMaterial3D
var ground_id:=0
var last_tick:=-1.0
var wet_shapes:Array[PackedVector2Array]=[]
var sand_shapes:Array[PackedVector2Array]=[]

func _bind(surface)->void:
	segments.clear()
	anchors.clear()
	last_tick=-1
	ground_id=surface.get_instance_id()
	wet_shapes.clear()
	sand_shapes.clear()
	if is_instance_valid(node):node.free()
	node=MeshInstance3D.new()
	node.name="ObservedWheelRuts"
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.details.add_child(node)
	if material==null:
		material=StandardMaterial3D.new()
		material.cull_mode=BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo=true
		material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		material.render_priority=1
	if not surface.has_grid:
		for f:Dictionary in surface.land.get("terrain",{}).get("features",[]):
			var kind:=str(f.get("kind",""))
			if kind in ["river","swamp","ford"]:
				wet_shapes.append(surface.points(f.get("polygon",[])))
			elif kind=="beach":sand_shapes.append(surface.points(f.get("polygon",[])))

func _ground(surface,p:Vector2)->String:
	if not surface.frame.has_point(p) or not Geometry2D.is_point_in_polygon(p,surface.polygon):return ""
	var sandy:=false
	if surface.has_grid:
		var g=surface.native_grid
		if not g.contains(p) or g.water_at(p)>g.height_at(p)+.015:return ""
		var q:Vector2=(p-g.origin)/g.cell_size
		var kind:String=g.biome_at(roundi(q.x),roundi(q.y))
		if kind in ["sea","river","swamp","sea_cliff","cliff"]:return ""
		sandy=kind in ["sand","beach"]
	else:
		for poly in wet_shapes:
			if Geometry2D.is_point_in_polygon(p,poly):return ""
		for poly in sand_shapes:
			if Geometry2D.is_point_in_polygon(p,poly):sandy=true;break
	if is_instance_valid(surface.verge):
		for road in surface.verge.roads:
			if not road.bounds.has_point(p):continue
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,road.from,road.to))<=float(road.clear)-1:return "road"
	return "sand" if sandy else "grass"

func _usable(record:Dictionary)->bool:
	var row:Dictionary=record.row
	return record.model_id in GROUND_MODELS and record.node.visible and bool(row.get("visible",true)) and bool(row.get("active",true)) and float(row.get("hp",1))>0 and not bool(row.get("air",false)) and float(row.get("altitude_m",0))<.15 and str(row.get("movement_domain","land")) not in ["water","air","sea"] and row.get("carried_by")==null and row.has("x") and row.has("y")

func observe(surface,actors:Dictionary,tick:float,low:bool)->void:
	if not is_instance_valid(surface.details):return
	if ground_id!=surface.get_instance_id():_bind(surface)
	if tick<last_tick:
		segments.clear()
		anchors.clear()
		node.mesh=null
	if is_equal_approx(tick,last_tick):
		for id in anchors.keys():
			if not actors.has(id) or not _usable(actors[id]):anchors.erase(id)
		return
	if last_tick>=0 and tick-last_tick>1.6:anchors.clear()
	last_tick=tick
	var next:Dictionary={}
	var changed:=false
	var limit:=55 if low else 180
	for id in actors:
		var rec:Dictionary=actors[id]
		if not _usable(rec):continue
		var p:=Vector2(rec.row.x,rec.row.y)
		if not p.is_finite() or _ground(surface,p).is_empty():continue
		var sample:Dictionary=anchors.get(id,{"last":p,"mark":p,"side":Vector2.ZERO})
		var prior:Vector2=sample.last
		var start:Vector2=sample.mark
		var delta:=p-start
		if p.distance_squared_to(prior)>16*16 or delta.length_squared()>18*18:
			sample={"mark":p,"side":Vector2.ZERO}
		elif delta.length_squared()>.45*.45:
			var side:=delta.orthogonal().normalized()
			var start_side:Vector2=sample.side
			if start_side.dot(side)<.5:start_side=side
			var strip:=_section(surface,start,p,start_side,side)
			if not strip.is_empty():
				segments.append({"verts":strip.verts,"colors":strip.colors,"time":tick,"kind":strip.kind})
				changed=true
			sample={"mark":p,"side":side}
		sample.last=p
		next[id]=sample
	anchors=next
	while not segments.is_empty() and (segments.size()>limit or tick-float(segments.front().time)>75):
		segments.pop_front()
		changed=true
	if changed:_rebuild()

func _section(surface,start:Vector2,finish:Vector2,from_side:Vector2,to_side:Vector2)->Dictionary:
	var sections:=maxi(1,ceili(start.distance_to(finish)/1.6))
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()
	var climate:=str(surface.get_meta("landscape","temperate"))
	var previous:Array=[]
	var prior_height:float=surface.height_at(start)
	var style:=""
	for j in sections+1:
		var t:=float(j)/sections
		var center:=start.lerp(finish,t)
		var side:=from_side.lerp(to_side,t).normalized()
		var kind:=_ground(surface,center)
		var h:float=surface.height_at(center)
		if kind.is_empty() or absf(h-prior_height)>1.2:return {}
		prior_height=h
		style="winter" if climate=="winter" else "sand" if climate=="arid" and kind!="road" else kind
		var palette:Array=TONES[style]
		var row:Array=[]
		for sign_x in [-1,1]:
			var wheel:=center+side*float(sign_x)*1.10
			var h_wheel:float=surface.height_at(wheel)
			var wheel_ground:=_ground(surface,wheel)
			if wheel_ground.is_empty() or absf(h_wheel-h)>.85:return {}
			var lift:=.19 if wheel_ground=="road" else .062
			var lines:Array=[]
			for k in 4:
				var lateral:float=[-.23,-.13,.11,.23][k]
				var pp:=wheel+side*lateral
				var ledge:=.025 if k in [0,3] else 0.0
				var shade:Color=palette[[1,0,0,2][k]]
				shade.a=[.48,.76,.68,.49][k]
				lines.append([surface.world(pp,lift+ledge),shade])
			row.append(lines)
		if not previous.is_empty():
			for lane in 2:
				for k in 3:
					for point in [previous[lane][k],row[lane][k],row[lane][k+1],previous[lane][k],row[lane][k+1],previous[lane][k+1]]:
						vertices.append(point[0]);colors.append(point[1])
		previous=row
	return {"verts":vertices,"colors":colors,"kind":style}

func _rebuild()->void:
	if segments.is_empty():node.mesh=null;return
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()
	for section:Dictionary in segments:
		vertices.append_array(section.verts)
		colors.append_array(section.colors)
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_COLOR]=colors
	var batch:=ArrayMesh.new()
	batch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	batch.surface_set_material(0,material)
	node.mesh=batch
