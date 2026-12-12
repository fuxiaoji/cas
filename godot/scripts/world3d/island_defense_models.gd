extends RefCounted
## Modular reclaimed concrete, slate armoured steel and ochre service markings.
const COST={"trench":3,"house":4,"wall":3,"wire":2,"machine_gun":6,"watchtower":6,"burst_turret":12,"cannon":12,"mortar":10,"air_defense":10,"anti_ship":26,"repair":8}
const NAMES={"hq":"指挥部","warehouse":"仓库","trench":"战壕","house":"驻防民居","wall":"围墙","wire":"铁丝网","machine_gun":"双联机枪塔","watchtower":"瞭望射手塔","burst_turret":"近防速射塔","cannon":"反装甲炮塔","mortar":"迫击炮阵地","air_defense":"近程防空塔","anti_ship":"岸防炮台","repair":"抢修节点"}
static var materials:Dictionary={}
static var specs:Dictionary={}

static func ranges(kind:String)->Vector2:
	if specs.is_empty():
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/island-arcade-balance-v2.json"))
		for kind_id:String in data.towers:
			var row:Array=data.towers[kind_id]
			specs[kind_id]=Vector2(row[0],row[1])
	return specs.get(kind,Vector2.ZERO)

static func part(parent:Node3D,mesh:Mesh,at:Vector3,color:String)->MeshInstance3D:
	if not materials.has(color):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(color)
		mat.roughness=.9
		materials[color]=mat
	var piece:=MeshInstance3D.new()
	piece.mesh=mesh
	piece.material_override=materials[color]
	parent.add_child(piece)
	piece.position=at
	return piece

static func drum(parent:Node3D,y:float,top:float,bottom:float,h:float,color:String)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.radial_segments=8
	mesh.rings=0
	mesh.top_radius=top
	mesh.bottom_radius=bottom
	mesh.height=h
	return part(parent,mesh,Vector3(0,y,0),color)

static func box(parent:Node3D,at:Vector3,dims:Vector3,color:String)->MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=dims
	return part(parent,mesh,at,color)

static func spawn(parent:Node3D,kind:String,at:Vector3)->Node3D:
	var tower:=Node3D.new()
	parent.add_child(tower)
	tower.position=at
	if kind=="house":
		box(tower,Vector3(0,2.2,0),Vector3(10,4.4,8),"cfbc96")
		box(tower,Vector3(0,4.7,0),Vector3(11,1.2,9),"637d81")
		box(tower,Vector3(0,1.4,4.1),Vector3(2,2.8,.3),"594835")
		return tower
	if kind=="wall":
		box(tower,Vector3(0,1.7,0),Vector3(19,3.4,2),"98988b")
		return tower
	if kind=="wire":
		for x in [-9,0,9]:box(tower,Vector3(x,1.4,0),Vector3(.5,2.8,.5),"594835")
		for y in [.7,1.5,2.3]:box(tower,Vector3(0,y,0),Vector3(18,.17,.25),"a9afb0")
		return tower
	if kind=="trench":
		box(tower,Vector3(0,.2,0),Vector3(13,.4,5),"534738")
		for edge in [-1,1]:
			box(tower,Vector3(0,1,edge*3),Vector3(14,2,1.5),"89795f")
		return tower
	tower.set_meta("footprint_m",Vector2(13,13))
	var heavy:bool=kind in ["anti_ship","cannon"]
	var radius:=7.0 if heavy else 5.5
	drum(tower,.7,radius-.5,radius,1.4,"837f6c")
	drum(tower,1.65,radius-.8,radius-.5,.65,"515c58")
	var height:=8. if kind=="watchtower" else 3.2 if heavy else 2.5
	drum(tower,2.+height*.5,radius*.57,radius*.70,height,"647578")
	drum(tower,2.+height,radius*.65,radius*.65,.40,"c69b56")
	var z:=2.4+height
	if kind=="repair":
		box(tower,Vector3(0,z,0),Vector3(6,1.8,5),"526468")
		box(tower,Vector3(0,z+1,0),Vector3(3,.22,1),"c7d7bf")
		box(tower,Vector3(0,z+1.02,0),Vector3(1,.22,3),"c7d7bf")
	elif kind=="watchtower":
		box(tower,Vector3(0,z,0),Vector3(5.7,1.8,4.8),"35494d")
		box(tower,Vector3(0,z+1.25,0),Vector3(6.8,.6,5.8),"768989")
		box(tower,Vector3(0,z,3),Vector3(.55,.55,4),"334245")
	else:
		drum(tower,z,2.6 if heavy else 2.,3.2 if heavy else 2.4,1.8,"394d52")
		var barrels:=2 if kind in ["machine_gun","anti_ship","air_defense"] else 3 if kind=="burst_turret" else 1
		for i in barrels:
			var length:=8.5 if heavy else 3.5 if kind=="mortar" else 5.
			var tube:=box(tower,Vector3((i-(barrels-1)*.5)*1.15,z+1.25,length*.40),Vector3(1.4 if kind=="mortar" else .7,.85,length),"29383c")
			tube.rotation.x=deg_to_rad(-57 if kind=="mortar" else -38 if kind=="air_defense" else -7)
	return tower

