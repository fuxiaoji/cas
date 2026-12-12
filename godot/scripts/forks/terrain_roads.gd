extends RefCounted
## Surface queries use the same diagonal as relief_model, including on causeways.
const Relief = preload("res://scripts/world3d/relief_model.gd")
const HEIGHT := Relief.TIDE_SCALE
const WIDTH := Relief.WIDTH
const U := Vector3.UP
const BRICK := Color("b95132")
const WOOD := Color("775646")
const STONE := Color("a18c70")
const DECK := Color("e1af6d")
var heights: Array

func _init(field: Array) -> void:
	heights = field

func at(p: Vector2) -> float:
	var gx := p.x*.2+90.
	var gz := p.y*.2+90.
	var j := floori(gx)+floori(gz)*WIDTH
	var x := gx-floorf(gx)
	var z := gz-floorf(gz)
	var u := maxf(0.,heights[j+1])
	var v := maxf(0.,heights[j+WIDTH])
	if x+z<=1.:
		return HEIGHT*((1.-x-z)*maxf(0.,heights[j])+x*u+z*v)
	return HEIGHT*((x+z-1.)*maxf(0.,heights[j+WIDTH+1])+(1.-z)*u+(1.-x)*v)

func trace(paths: Array,pads: Dictionary) -> Array[Array]:
	# Sample centre and verges before grading. A junction shares a height in
	# every line so walkers and vehicles use precisely the visible surface.
	var lines: Array[PackedVector2Array] = []
	var grade := {}
	for path: Array in paths:
		var line := PackedVector2Array()
		for j in range(1,path.size()):
			var a := Vector2(path[j-1])
			var b := Vector2(path[j])
			var steps := ceili(a.distance_to(b)/5.)
			var side := (b-a).normalized().orthogonal()*4.2
			for k in range(steps+1):
				var p := a.lerp(b,float(k)/steps)
				var h := maxf(at(p),maxf(at(p+side),at(p-side)))
				grade[p] = maxf(grade.get(p,0.),maxf(6.,h+.64))
				if k>0 or j==1: line.append(p)
		lines.append(line)
	# Spread the grade change on both approaches to each crossing.
	for pass_index in 2:
		for line in lines:
			for j in range(1,line.size()):
				var a := line[j-1]
				var b := line[j]
				grade[b] = maxf(grade[b],grade[a]-a.distance_to(b)*.42)
			for j in range(line.size()-1,0,-1):
				var a := line[j-1]
				var b := line[j]
				grade[a] = maxf(grade[a],grade[b]-a.distance_to(b)*.42)
	var roads: Array[Array] = []
	for line in lines:
		var road: Array[Vector3] = []
		for p in line:
			var y: float = grade[p]
			for anchor: Vector2i in pads:
				var d := (p-Vector2(anchor)).abs()
				var blend := smoothstep(14.,27.,maxf(d.x,d.y))
				if blend < 1.: y = maxf(at(p)+.36,lerpf(pads[anchor].y,y,blend))
			road.append(Vector3(p.x,y,p.y))
		roads.append(road)
	return roads

func draw(mesh,roads: Array,pads: Array) -> void:
	var degree := {}
	for road: Array in roads:
		for p: Vector3 in road: degree[p] = degree.get(p,0)+1
	for road: Array in roads:
		for j in range(1,road.size()):
			var a: Vector3 = road[j-1]
			var b: Vector3 = road[j]
			var mid := (a+b)*.5
			var in_square := false
			for p: Vector3 in pads:
				var delta := (p-mid).abs()
				if maxf(delta.x,delta.z)<14.:
					in_square = true
					break
			if in_square: continue
			var ground := at(Vector2(mid.x,mid.z))
			var cross_water := ground < 1.8
			var raised := mid.y-ground>3.2
			var along := (b-a).normalized()
			var side := U.cross(along).normalized()
			var start := a-along*.14
			var end := b+along*.14
			if (cross_water or raised) and degree[a]==1 and degree[b]==1:
				mesh.strip(start,end,9.4,DECK if j%2==0 else DECK.darkened(.08),1.55)
				if j%2==1:
					mesh.box(Vector3(mid.x,-.3,mid.z),4.,mid.y-.65,5.,STONE)
				for s: int in [-1,1]:
					var offset := side*4.2*s
					mesh.strip(start+offset+U*2.15,end+offset+U*2.15,.78,BRICK,.85)
					mesh.box(a+offset-U,1.,3.5,1.,WOOD)
			else:
				mesh.strip(start,end,8.9,STONE,5.2)
				mesh.strip(start+U*.13,end+U*.13,7.2,Color("e5c388"))
