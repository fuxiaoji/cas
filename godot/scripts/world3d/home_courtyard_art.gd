class_name HomeCourtyardArt
extends Node3D
## Civilian visual kit. Coordinates are local to the existing plinth, with its front at -Z.

const ID := "CivilianFrontCourt"
const CIVILIAN := ["command","recycler","farm","workshop","warehouse","power","medical","research","dock"]
const BENCH := preload("res://assets/world3d/home_courtyard/promenade_bench.glb")
const FLOWERS := preload("res://assets/world3d/home_courtyard/raised_flowers.glb")
const FENCE := preload("res://assets/world3d/home_courtyard/harbor_fence.glb")
const KIOSK := preload("res://assets/world3d/home_courtyard/tide_kiosk.glb")
const ARBOR := preload("res://assets/world3d/home_courtyard/shade_arbor.glb")
const CART := preload("res://assets/world3d/home_courtyard/trades_cart.glb")
const BARRIER := preload("res://assets/world3d/home_courtyard/service_barrier.glb")
const AWNING := preload("res://assets/world3d/home_courtyard/striped_awning.glb")
const UPPER_WINDOW := preload("res://assets/world3d/home_courtyard/upper_window.glb")
const INLAY := preload("res://assets/world3d/home_courtyard/compass_inlay.glb")
const LIGHT := preload("res://assets/world3d/first_five/quay_lamp.glb")
const PAVING := preload("res://scripts/first_five/harbor_surface.gdshader")

var _daily: Array[Node3D] = []
var _service: Array[Node3D] = []
var _in_service := false

static func attach(facility: Node3D, family: String) -> Node3D:
	if family not in CIVILIAN or not is_instance_valid(facility):
		return null
	var existing := facility.get_node_or_null(ID)
	if existing is Node3D:
		return existing
	var size: Vector2 = facility.get_meta("footprint_m",Vector2.ZERO)
	if size.x<6.0 or size.y<6.0:
		return null
	var court := HomeCourtyardArt.new()
	court.name = ID
	facility.add_child(court)
	# Regular facilities have a 0.13m floor; the dock office's stone tiles top out at 0.06m.
	court.position.y = 0.066 if family=="dock" else 0.135
	var compression := minf(1.0,minf(size.x/19.0,size.y/19.0))
	court.scale = Vector3.ONE * compression
	court._furnish(family,size/compression)
	court._switch(false)
	return court

static func set_maintenance(facility: Node3D, needs_service: bool) -> void:
	if not is_instance_valid(facility):
		return
	var yard := facility.get_node_or_null(ID) as HomeCourtyardArt
	if yard != null and yard._in_service != needs_service:
		yard._switch(needs_service)

func _switch(needs_service: bool) -> void:
	_in_service = needs_service
	for part: Node3D in _daily:
		part.visible = not needs_service
	for part: Node3D in _service:
		part.visible = needs_service

func _place(prefab: PackedScene, label: String, pos: Vector2, angle: float = 0.0, factor: float = 1.0) -> Node3D:
	var item := prefab.instantiate() as Node3D
	item.name = label
	item.position = Vector3(pos.x,0.04,pos.y)
	item.rotation.y = angle
	item.scale = Vector3.ONE*factor
	add_child(item)
	return item

func _pavement(label: String, pos: Vector2, dimensions: Vector2, tint: Color) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = PAVING
	mat.set_shader_parameter("paint",tint)
	mat.set_shader_parameter("finish",8)
	var slab := BoxMesh.new()
	slab.size = Vector3(dimensions.x,0.052,dimensions.y)
	slab.material = mat
	var paved := MeshInstance3D.new()
	paved.name = label
	paved.mesh = slab
	paved.position = Vector3(pos.x,0.009,pos.y)
	add_child(paved)

func _furnish(family: String, plot: Vector2) -> void:
	var left := -plot.x*.5
	var right := plot.x*.5
	var street := -plot.y*.5
	var civic := family in ["command","medical","research","dock"]
	var workshop := family in ["recycler","warehouse","workshop","power"]
	# Leave the central approach and all existing doors, beds, crates and vehicle bays clear.
	_pavement("FrontApron",Vector2(0,street+1.39),Vector2(plot.x-1.26,2.06),Color("C4B698"))
	var east := right-3.55
	var west := left+3.15
	_place(FENCE,"WestRail",Vector2(west,street+0.55))
	_place(FENCE,"EastRail",Vector2(east,street+0.55))
	_place(LIGHT,"YardLantern",Vector2(left+1.02,street+1.62),0.0,.78)
	_place(KIOSK,"Notices",Vector2(2.01,street+1.67),-.05,.78)
	_place(FLOWERS,"WestPlanter",Vector2(west+.56,street+2.17),0.0,.76)
	var sit := Vector2(east,street+2.33)
	if family=="command":
		for window_x in [-6.16,2.16]:
			var canopy := _place(AWNING,"WindowShade",Vector2(window_x,-2.62))
			canopy.position.y = 3.49
		for window_x in [-5.65,-2.0,1.65]:
			var window := _place(UPPER_WINDOW,"UpperWindow",Vector2(window_x,-2.54))
			window.position.y = 4.46
		var rose := _place(INLAY,"GableCompass",Vector2(-2.0,-2.57),0.0,.79)
		rose.position.y = 7.37
		rose.rotation.x = -PI*.5
		_pavement("EntranceWalk",Vector2(-2.0,street+4.045),Vector2(3.76,3.25),Color("BCAA8D"))
		_place(INLAY,"EntranceMedallion",Vector2(-2.0,street+3.38))
		_pavement("SideWalk",Vector2(right-1.18,1.33),Vector2(1.19,plot.y-3.25),Color("B8AF99"))
		_place(FLOWERS,"RearHerbs",Vector2(right-2.51,plot.y*.5-3.63),PI*.5,0.94)
		_pavement("ReadingCourt",Vector2(east-.21,street+3.975),Vector2(4.68,3.11),Color("B5A58A"))
		sit = Vector2(east,street+3.93)
		var pergola := _place(ARBOR,"ReadingPergola",sit)
		for part: Node3D in pergola.find_children("Daily*","Node3D",true,false):
			_daily.append(part)
		for part: Node3D in pergola.find_children("Service*","Node3D",true,false):
			_service.append(part)
		_place(FLOWERS,"ReadingFlowers",Vector2(right-.99,street+3.74),PI*.5,.77)
		_place(LIGHT,"ReadingLantern",Vector2(right-1.39,street+1.43),PI,.72)
	if civic:
		_place(BENCH,"PublicSeat",sit,PI,.91)
	elif workshop:
		_place(CART,"TradesCart",Vector2(east+0.38,street+2.07),-.13)
		_place(BENCH,"BreakSeat",Vector2(left+7.31,street+1.06),PI,.65)
	else:
		_place(FLOWERS,"NurserySample",sit)
	var barrier := _place(BARRIER,"MaintenanceKit",Vector2(east-1.02,street+1.36),-.13)
	_service.append(barrier)
