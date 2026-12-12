extends RefCounted
## Repeats lightweight street furniture along published road polylines.
var elements:Array[Transform3D]=[]
var paints:Array[Color]=[]
var _plots:Array[Rect2]=[]
var _lamp_sites:Array[Vector3]=[]

func build(surface, roads:Array, low:bool)->void:
	for row:Dictionary in surface.land.get("town",{}).get("buildings",[]):
		var footprint:=PackedVector2Array(surface.points(row.get("footprint",[])))
		if footprint.is_empty():continue
		var bounds:=Rect2(footprint[0],Vector2.ZERO)
		for p in footprint:bounds=bounds.expand(p)
		_plots.append(bounds.grow(.8))
	for row:Dictionary in surface.land.get("buildings",[]):
		var center:=Vector2(row.get("x",0),row.get("y",0))
		_plots.append(Rect2(center-Vector2(12,12),Vector2(24,24)))
	var unique:Dictionary={}
	var poles:=0
	for road:Dictionary in roads:
		var path:PackedVector2Array=surface.points(road.get("points",[]))
		var signature:=hash(path)
		if path.size()<2 or unique.has(signature):continue
		unique[signature]=true
		var width:=float(road.get("width",6))
		if width<3:continue
		var previous:Variant=null
		var carry:=fmod(absi(signature),18.0)+3.0
		for i in range(1,path.size()):
			var edge:=path[i]-path[i-1]
			var length:=edge.length()
			if length<.01:continue
			var direction:=edge/length
			var normal:=direction.orthogonal()
			while carry<length:
				var center:=path[i-1]+direction*carry
				carry+=38 if low else 29
				var at:=center+normal*(width*.5+1.15)
				if not Geometry2D.is_point_in_polygon(at,surface.polygon) or _inside_plot(at):
					previous=null
					continue
				if surface.has_grid and surface.native_grid.water_at(at)>surface.height_at(at)+.02:
					previous=null
					continue
				var base:Vector3=surface.world(at,.08)
				var side:=Vector3(normal.x,0,normal.y)
				var top:=base+Vector3.UP*5.7
				_beam(base,top+Vector3.UP*.23,.16,.16,Color("67553e"))
				_beam(base,base+Vector3.UP*.76,.23,.23,Color("817f70"))
				_beam(top-side*.86,top+side*.86,.11,.14,Color("4f4841"))
				if poles%3==1:
					var bracket:=top-side*1.7-Vector3.UP*.37
					_beam(top-Vector3.UP*.92,bracket,.09,.09,Color("575e5b"))
					_beam(bracket-side*.29,bracket+side*.29,.24,.17,Color("797668"))
					_lamp_sites.append(bracket-Vector3.UP*.16)
				var tips:Array[Vector3]=[]
				for sign_value in [-1,1]:
					var pin:=top+side*float(sign_value)*.66
					_beam(pin,pin+Vector3.UP*.22,.115,.115,Color("c4c5ad"))
					tips.append(pin+Vector3.UP*.22)
				if previous!=null:
					for j in 2:_wire(previous[j],tips[j],low)
				previous=tips
				if poles%3==0 and not low:
					# A culvert kerb and low roadside posts pick up the long sun shadow.
					var axis:=Vector3(direction.x,0,direction.y)
					for k in 3:
						var foot:Vector3=surface.world(at-direction*(2.4+k*1.3),.12)
						_beam(foot-axis*.58,foot+axis*.58,.25,.27,Color("8e8976"))
					var bollard:=base+side*.52
					_beam(bollard,bollard+Vector3.UP*.85,.22,.22,Color("a49a82"))
					_beam(bollard+Vector3.UP*.57,bollard+Vector3.UP*.70,.235,.235,Color("e2d8a5"))
				poles+=1
				if poles>=(80 if low else 220):break
			carry-=length
			if poles>=(80 if low else 220):break
		if poles>=(80 if low else 220):break
	if elements.is_empty():return
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=BoxMesh.new()
	batch.instance_count=elements.size()
	for i in elements.size():
		batch.set_instance_transform(i,elements[i])
		batch.set_instance_color(i,paints[i])
	var node:=MultiMeshInstance3D.new()
	node.name="StreetPolesWiresAndKerbs"
	node.multimesh=batch
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=.91
	node.material_override=material
	surface.details.add_child(node)
	if not _lamp_sites.is_empty():
		var glow:=MultiMesh.new()
		glow.transform_format=MultiMesh.TRANSFORM_3D
		glow.mesh=BoxMesh.new()
		glow.instance_count=_lamp_sites.size()
		for i in _lamp_sites.size():
			glow.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(.43,.09,.22)),_lamp_sites[i]))
		var bulbs:=MultiMeshInstance3D.new()
		bulbs.name="QuaysideLampGlass"
		bulbs.multimesh=glow
		var glass:=StandardMaterial3D.new()
		glass.albedo_color=Color("ffe7b2")
		glass.emission_enabled=true
		glass.emission=Color("ffca79")
		bulbs.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bulbs.material_override=glass
		surface.details.add_child(bulbs)
		surface.details.set_meta("street_lamp_sites",_lamp_sites)

func _inside_plot(point:Vector2)->bool:
	for rect in _plots:
		if rect.has_point(point):return true
	return false

func _beam(a:Vector3,b:Vector3,width:float,depth:float,tint:Color)->void:
	var d:=b-a
	if d.length_squared()<.00001:return
	var rotation:=Basis(Quaternion(Vector3.UP,d.normalized()))
	elements.append(Transform3D(rotation.scaled_local(Vector3(width,d.length(),depth)),(a+b)*.5))
	paints.append(tint)

func _wire(a:Vector3,b:Vector3,low:bool)->void:
	if a.distance_to(b)>58:return
	var prev:=a
	var pieces:=3 if low else 6
	for i in range(1,pieces+1):
		var t:=float(i)/pieces
		var point:=a.lerp(b,t)-Vector3.UP*(.58*4.*t*(1.-t))
		_beam(prev,point,.042,.042,Color("514c42"))
		prev=point
