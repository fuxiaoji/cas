extends RefCounted
## Reusable meshes for the transport silhouette and opening cloth canopy.
static var paints:Dictionary={}
static var cloth:ArrayMesh
static var cables:ImmediateMesh

static func paint(color:String)->StandardMaterial3D:
	if not paints.has(color):
		var m:=StandardMaterial3D.new()
		m.albedo_color=Color(color)
		m.roughness=.76
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
		paints[color]=m
	return paints[color]

static func part(parent:Node3D,mesh:Mesh,at:Vector3,dimensions:Vector3,color:String)->MeshInstance3D:
	var piece:=MeshInstance3D.new()
	piece.mesh=mesh
	piece.position=at
	piece.scale=dimensions
	piece.material_override=paint(color)
	parent.add_child(piece)
	return piece

static func aircraft()->Node3D:
	var plane:=Node3D.new()
	var round_body:=SphereMesh.new()
	round_body.radial_segments=12
	round_body.rings=6
	var box:=BoxMesh.new()
	part(plane,round_body,Vector3(0,0,.2),Vector3(3.5,2.7,17),"657e79")
	part(plane,round_body,Vector3(0,.48,-5.65),Vector3(2.65,1.75,3.8),"263c48")
	part(plane,box,Vector3(0,.33,0),Vector3(5,.48,3.2),"788984")
	for side:float in [-1.,1.]:
		var wing:=part(plane,round_body,Vector3(side*5.8,.37,.5),Vector3(12,.52,3.6),"80928b")
		wing.rotation.y=-side*.14
		var stripe:=part(plane,box,Vector3(side*7.15,.62,.63),Vector3(.72,.08,2.70),"e1ce98")
		stripe.rotation.y=wing.rotation.y
		part(plane,round_body,Vector3(side*4.45,.05,-.8),Vector3(1.45,1.45,4.0),"50665e")
		var hub:=Node3D.new()
		hub.name="PropL" if side<0 else "PropR"
		hub.position=Vector3(side*4.45,.10,-2.82)
		plane.add_child(hub)
		for angle:float in [0.,PI/2.]:
			var blade:=part(hub,box,Vector3.ZERO,Vector3(3.3,.19,.14),"29383d")
			blade.rotation.z=angle
		part(plane,round_body,Vector3(side*1.85,1.0,6.1),Vector3(4.3,.36,1.75),"7c908a")
	part(plane,round_body,Vector3(0,1.7,6),Vector3(.42,3.2,3.2),"a76946")
	return plane

static func gunship_pods(model:Node3D)->void:
	var box:=BoxMesh.new()
	var pod:=SphereMesh.new()
	pod.radial_segments=8
	pod.rings=4
	for side:float in [-1.,1.]:
		part(model,box,Vector3(side*1.7,1.2,0),Vector3(2.3,.18,1.1),"566b66")
		part(model,pod,Vector3(side*2.55,.97,-.2),Vector3(.85,.85,2.7),"354952")
		part(model,box,Vector3(side*2.55,1.02,-1.48),Vector3(.48,.23,.16),"bc975e")

static func canopy()->Node3D:
	if cloth==null:
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var fabric:=paint("f3eddb")
		fabric.vertex_color_use_as_albedo=true
		fabric.vertex_color_is_srgb=true
		surface.set_material(fabric)
		cables=ImmediateMesh.new()
		cables.surface_begin(Mesh.PRIMITIVE_LINES,paint("514d3f"))
		for i in 32:
			var a:=TAU*i/32.
			var b:=TAU*(i+1)/32.
			var rim:=Vector3(cos(a)*3.1,3.92+.17*(i%2),sin(a)*3.1)
			var next:=Vector3(cos(b)*3.1,3.92+.17*((i+1)%2),sin(b)*3.1)
			var inner:=Vector3(cos(a)*1.8,5.25,sin(a)*1.8)
			var near:=Vector3(cos(b)*1.8,5.25,sin(b)*1.8)
			for point:Vector3 in [Vector3(0,5.6,0),near,inner,inner,near,next,inner,next,rim]:
				surface.set_color(Color("a6754d") if i%8<2 else Color("d5c5a1") if i%2==0 else Color("ede2bc"))
				surface.add_vertex(point)
			if i%4==0:
				cables.surface_add_vertex(Vector3(cos(a)*.27,.85,sin(a)*.27))
				cables.surface_add_vertex(rim)
		cables.surface_end()
		surface.generate_normals()
		cloth=surface.commit()
	var rig:=Node3D.new()
	for mesh:Mesh in [cloth,cables]:
		var piece:=MeshInstance3D.new()
		piece.mesh=mesh
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(piece)
	return rig
