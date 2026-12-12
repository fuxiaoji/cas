extends Node3D
## Five-channel delta. All coordinates are local metres in the relief mesh.
const Relief = preload("res://scripts/world3d/relief_model.gd")
const Roads = preload("res://scripts/forks/terrain_roads.gd")
const Mason = preload("res://scripts/forks/terrain_mesh.gd")
const Town = preload("res://scripts/forks/terrain_town.gd")
const PLOTS := [
	Vector2i(160,45), Vector2i(195,220), Vector2i(295,150), Vector2i(215,-70),
	Vector2i(25,-175), Vector2i(-120,-140), Vector2i(-230,-75),
	Vector2i(-145,-25), Vector2i(-10,60), Vector2i(-40,310),
]
const PORT := Vector2i(140,110)
const VILLAGE := Vector2i(25,-105)
const FARM := Vector2i(-170,200)
static var _chart := {}
static var _plan := {}

static func _pad(surface: Roads, p: Vector2i) -> Vector3:
	var y := 0.
	for dz in range(-15,16,5):
		for dx in range(-15,16,5):
			y = maxf(y,surface.at(Vector2(p)+Vector2(dx,dz)))
	return Vector3(p.x,y+.4,p.y)

static func layout() -> Dictionary:
	if not _plan.is_empty(): return _plan.duplicate(true)
	_chart = Relief.read_grid("tidal_forks")
	if _chart.is_empty(): return {}
	var surface := Roads.new(_chart.heightfield.heights)
	var plots: Array[Vector3] = []
	var points := {}
	for xy in PLOTS:
		var pad := _pad(surface,xy)
		plots.append(pad)
		points[xy] = pad
	for xy in [PORT,VILLAGE,FARM]: points[xy] = _pad(surface,xy)
	var sea: Array[Vector3] = [
		Vector3(150,0,425),Vector3(110,0,375),Vector3(85,0,345),Vector3(70,0,290),
		Vector3(75,0,235),Vector3(85,0,180),Vector3(92,0,115),
	]
	var waves: Array[Vector3] = [
		Vector3(380,0,295),Vector3(300,0,335),Vector3(205,0,365),Vector3(110,0,375),
		Vector3(85,0,345),Vector3(70,0,290),Vector3(75,0,235),Vector3(85,0,180),Vector3(92,0,115),
	]
	var paths := [
		[PORT,Vector2i(185,100),Vector2i(195,45),Vector2i(180,5),Vector2i(170,-75),
			Vector2i(105,-100),VILLAGE,Vector2i(-80,-100),Vector2i(-155,-110),
			Vector2i(-180,-75),Vector2i(-180,-10),Vector2i(-130,35),Vector2i(-140,125),FARM],
		[Vector2i(195,45),PLOTS[0]],
		[Vector2i(185,100),Vector2i(185,160),PLOTS[1]],
		[Vector2i(185,100),Vector2i(275,100),PLOTS[2]],
		[Vector2i(170,-75),PLOTS[3]],
		[VILLAGE,PLOTS[4]],
		[Vector2i(-155,-110),PLOTS[5]],
		[Vector2i(-180,-75),PLOTS[6]],
		[Vector2i(-180,-10),PLOTS[7]],
		[Vector2i(-130,35),Vector2i(-55,40),PLOTS[8]],
		[FARM,Vector2i(-150,255),Vector2i(-125,305),PLOTS[9]],
	]
	var roads := surface.trace(paths,points)
	_plan = {"plots":plots,"port":points[PORT],"village":points[VILLAGE],"farm":points[FARM],
		"sea":sea,"waves":waves,"roads":roads}
	return _plan.duplicate(true)

func build() -> bool:
	var plan := layout()
	if plan.is_empty(): return false
	var model := Relief.new()
	add_child(model)
	var roads := Roads.new(_chart.heightfield.heights)
	var mesh := Mason.new()
	roads.draw(mesh,plan.roads,plan.plots+[plan.village,plan.port,plan.farm])
	var town := Town.new(mesh,roads)
	town.populate(plan)
	mesh.place(self,"Streets")
	return model.build("tidal_forks",town.reserved,_chart)
