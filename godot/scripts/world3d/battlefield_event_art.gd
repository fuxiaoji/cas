extends Node3D
## Local scenery animation for a point already present in a public observation.
## A stroke curls around its own origin. It has no destination or travel path.

const VOLUME := preload("res://scripts/world3d/event_dust_volume.gdshader")
const LIFETIME := 1.48
const BUDGET := 12
const DRY_PIGMENTS := [
	{"name":"ochre","shade":"766659","sunlit":"F4D6A2","curl":"FFF0AE"},
	{"name":"peach","shade":"776160","sunlit":"EDC1A9","curl":"FFD7BF"},
	{"name":"cream","shade":"79776E","sunlit":"E9DCCE","curl":"FFF4E0"}
]
var _tick := -1.0
var _seen: Dictionary = {}
var _active: Array[Dictionary] = []
var _box := BoxMesh.new()
var _dust_template := ShaderMaterial.new()
var _stroke: ArrayMesh
var _inks: Array[StandardMaterial3D]=[]
var _foam: StandardMaterial3D

func _ready() -> void:
	name = "PublicSceneryEvents"
	_box.size = Vector3.ONE
	_stroke = _brush_mesh()
	for pigment:Dictionary in DRY_PIGMENTS:
		_inks.append(_paint(Color(pigment.curl)))
	_foam = _paint(Color("B8F3E6"))
	# Register the mesh and shader together while the scene loads. The first
	# observed impact can then reuse the prepared material and render pipeline.
	_dust_template.shader=VOLUME
	_box.material=_dust_template
	_box.get_rid()
	_dust_template.get_rid()

func _paint(color: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_color = color
	return paint

## Two tapered, three-sided brushstrokes, visibly curved from different angles.
func _brush_mesh() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 2:
		for segment in 18:
			var ends: Array[PackedVector3Array] = []
			for offset in 2:
				var t := float(segment+offset)/18.0
				var angle := (2.17 if side==0 else 1.46)*t + side*PI + .36
				var radius := .36+.16*t
				var edge := Vector3(cos(angle),0.0,sin(angle))
				var point := edge*radius+Vector3.UP*(.075+.20*t*t+side*.11)
				var width := .003+.062*pow(maxf(0.0,sin(PI*t)),.65)
				ends.append(PackedVector3Array([point+edge*width,point-edge*width,point+Vector3.UP*width*1.35]))
			for face in 3:
				builder.set_color(Color("487D8F") if face==0 else Color("FFBE7F") if face==1 else Color.WHITE)
				var next := (face+1)%3
				for corner: Vector3 in [ends[0][face],ends[0][next],ends[1][face],ends[1][face],ends[0][next],ends[1][next]]:
					builder.add_vertex(corner)
		# The bright nib and taper turn together, like a brush following the curl.
		var end_angle := (2.17 if side==0 else 1.46)+side*PI+.36
		var nib := Vector3(cos(end_angle)*.52,.275+side*.11,sin(end_angle)*.52)
		for i in 4:
			builder.set_color(Color.WHITE if i%2==0 else Color("ECA26F"))
			var a := float(i)*TAU/4.0
			var b := float(i+1)*TAU/4.0
			var vertex_a := nib+Vector3(cos(a)*.045,0,sin(a)*.045)
			var vertex_b := nib+Vector3(cos(b)*.045,0,sin(b)*.045)
			for corner:Vector3 in [vertex_a,vertex_b,nib+Vector3.UP*.089,vertex_b,vertex_a,nib-Vector3.UP*.059]:
				builder.add_vertex(corner)
	return builder.commit()

func clear_events() -> void:
	for event: Dictionary in _active:
		event.node.free()
	_active.clear()
	_seen.clear()
	_tick = -1.0

func observe(view: Dictionary, surface, strength: float, low_detail: bool, disabled: bool) -> void:
	var now := float(view.get("tick",0.0))
	var reset := _tick<0.0 or now<_tick or now-_tick>3.0
	if reset or disabled or strength<=.001:
		clear_events()
	elif now>_tick:
		for i in range(_active.size()-1,-1,-1):
			var event:Dictionary=_active[i]
			event.age=maxf(float(event.age),now-float(event.birth_tick))
			if float(event.age)>=float(event.duration):
				event.node.free()
				_active.remove_at(i)
	var current: Dictionary = {}
	for raw: Dictionary in view.get("impacts",[]):
		if not raw.has("id") or not raw.has("x") or not raw.has("y") or not raw.has("tick"):
			continue
		var key := str(raw.id)
		current[key] = true
		if reset or disabled or strength<=.001 or _seen.has(key) or not bool(raw.get("visible",true)):
			continue
		var age := now-float(raw.tick)
		if age<-.001 or age>.55:
			continue
		var xy := Vector2(float(raw.x),float(raw.y))
		if not xy.is_finite():
			continue
		var family:=str(raw.get("weapon_family_id",raw.get("kind","")))
		var light_hit:=family in ["pistol","shotgun","smg","carbine","rifle","lmg","machine_gun","dmr","sniper","heavy_sniper","helicopter_cannon","air_weapon"]
		if light_hit and (age>.16 or not raw.get("affected_bodies",[]).is_empty()):continue
		var at: Vector3 = surface.world(xy,.04)
		var wet := not Geometry2D.is_point_in_polygon(xy,surface.polygon)
		if surface.has_grid:
			wet = surface.native_grid.water_at(xy)>surface.height_at(xy)+.015
		elif wet:
			at.y = .06
		if light_hit:
			_open_chip(at,wet,float(raw.tick),maxf(0.,age),strength)
			continue
		_open(key,at,wet,strength,low_detail,float(raw.tick),maxf(0.0,age),str(raw.get("kind",""))=="naval")
	_seen = current
	_tick = now

func _open_chip(at:Vector3,wet:bool,birth:float,age:float,strength:float)->void:
	# A few pixels of soil or water directly at the impact; infantry silhouettes stay clear.
	var count:=0
	for event:Dictionary in _active:
		if not event.get("chip",false):continue
		count+=1
		if event.node.position.distance_squared_to(at)<2.25:return
	if count>=6:return
	var chip:=MeshInstance3D.new()
	chip.name="SmallImpact"
	chip.mesh=_stroke;chip.material_override=_foam if wet else _inks[0]
	chip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chip.position=at;add_child(chip)
	var event:={"node":chip,"chip":true,"accent":false,"age":age,"birth_tick":birth,"duration":.16,"strength":strength}
	_active.append(event)
	_pose(event,1.)

func _open(key: String, at: Vector3, wet: bool, strength: float, low: bool, birth_tick: float, initial_age: float, broad_accent:bool=false) -> void:
	# Merge nearby puffs of the same visual style. The stage cue is independent
	# of damage and does not predict where an event may take place.
	var volumes := 0
	var oldest_volume := -1
	for i in _active.size():
		var event: Dictionary = _active[i]
		if event.get("chip",false):continue
		if oldest_volume < 0:oldest_volume = i
		volumes += 1
		if event.accent==broad_accent and float(event.age)<.47 and event.node.position.distance_squared_to(at)<36.0:
			event.weight = minf(1.7,float(event.weight)+.21)
			return
	var budget := 5 if low else BUDGET
	if volumes>=budget:
		var oldest: Dictionary = _active.pop_at(oldest_volume)
		oldest.node.free()
	var node := Node3D.new()
	node.name = "WaterMist" if wet else "EarthDust"
	node.position = at
	add_child(node,true)
	var material := _dust_template.duplicate() as ShaderMaterial
	material.set_shader_parameter("steps",12 if low else 22)
	var variation := float(posmod(hash(key),173))*.104
	# Color is a decorative, stable variation of the public event identity.
	# It never encodes target class, physical strength or an extra event.
	var pigment_index:=posmod(hash(key),DRY_PIGMENTS.size())
	var pigment:Dictionary=DRY_PIGMENTS[pigment_index]
	material.set_shader_parameter("variation",variation)
	material.set_shader_parameter("shade",Color("45828D") if wet else Color("423C38") if broad_accent else Color(pigment.shade))
	material.set_shader_parameter("sunlit",Color("E2F5ED") if wet else Color("E4C2A0") if broad_accent else Color(pigment.sunlit))
	material.set_shader_parameter("glowing_core",broad_accent and not wet)
	var volume := MeshInstance3D.new()
	volume.name = "DensityVolume"
	volume.mesh = _box
	volume.material_override = material
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(volume)
	var curl := MeshInstance3D.new()
	curl.name = "PaintedCurl"
	curl.mesh = _stroke
	curl.material_override = _foam if wet else _inks[pigment_index]
	curl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(curl)
	node.set_meta("scenery_pigment","foam" if wet else "umber" if broad_accent else pigment.name)
	var event := {"node":node,"volume":volume,"material":material,"curl":curl,"age":initial_age,"birth_tick":birth_tick,"variation":variation,"strength":clampf(strength,0,1),"weight":1.0,"duration":2.7 if broad_accent else LIFETIME,"accent":broad_accent}
	if broad_accent and not low:
		var skirt:=MeshInstance3D.new()
		skirt.name="RollingDustFoot"
		skirt.mesh=_box
		var dust:=material.duplicate() as ShaderMaterial
		dust.set_shader_parameter("glowing_core",false)
		dust.set_shader_parameter("variation",variation+2.71)
		dust.set_shader_parameter("steps",12)
		skirt.material_override=dust
		skirt.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(skirt)
		event["skirt"]=skirt
	_active.append(event)
	_pose(event,1.0)

func advance(delta: float, world_metres_per_pixel: float) -> void:
	var readability := clampf(world_metres_per_pixel*6.2,1.0,5.7)
	for i in range(_active.size()-1,-1,-1):
		var event: Dictionary = _active[i]
		event.age = float(event.age)+delta
		if float(event.age)>=float(event.duration):
			event.node.free()
			_active.remove_at(i)
		else:
			_pose(event,readability)

func _pose(event: Dictionary, readability: float) -> void:
	var t := clampf(float(event.age)/float(event.duration),0.0,1.0)
	if event.get("chip",false):
		var span:float=(.48+.24*float(event.strength))*(1.-t*.48)
		event.node.scale=Vector3(span,span*(.35+.27*sin(t*PI)),span)
		return
	var eased := 1.0-pow(1.0-t,2.4)
	var strength := float(event.strength)
	var unit := (1.7+4.9*strength)*readability*float(event.weight)
	if event.accent:unit*=2.15
	var span := unit*(.51+eased*.89)
	var height := unit*(.46+eased*1.27)
	var volume: MeshInstance3D = event.volume
	volume.scale = Vector3(span,height,span)
	volume.position.y = height*.49
	event.material.set_shader_parameter("progress",t)
	if event.has("skirt"):
		var skirt:MeshInstance3D=event.skirt
		var ground_span:=span*(.94+1.38*eased)
		skirt.scale=Vector3(ground_span,height*.29,ground_span*.89)
		skirt.position.y=skirt.scale.y*.49
		skirt.material_override.set_shader_parameter("progress",minf(t*1.26,1.))
	var curl: MeshInstance3D = event.curl
	curl.visible = not event.accent and strength>.28 and t<.20
	if curl.visible:
		curl.rotation.y = float(event.variation)+eased*1.33
		var width := span*(.85+eased*.96)
		curl.scale = Vector3(width,width*maxf(.015,1.0-smoothstep(.24,.52,t)),width)
