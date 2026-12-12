extends RefCounted
## Small static street fronts at the port, village and farm. The central
## squares and ten construction terraces remain clear for the chapter.
const U := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const INK := Color("284657")
const WALL := Color("f0dbad")
const TILE := Color("bd4e35")
const JADE := Color("267476")
const OCHRE := Color("d78f38")
const STONE := Color("907d63")
const LUMBER := Color("965b3f")
var reserved := PackedByteArray()
var ground
var mesh
var streets: Array[Vector3] = []
var plazas: Array[Vector3] = []

func _init(builder,surface) -> void:
	mesh = builder
	ground = surface
	reserved.resize(181*181)

func clear(x: float,z: float,w: float,d: float) -> void:
	for j in range(floori((z-d)*.2),ceili((z+d)*.2)+1):
		for i in range(floori((x-w)*.2),ceili((x+w)*.2)+1):
			reserved[(j+90)*181+i+90] = 1

func populate(plan: Dictionary) -> void:
	plazas.assign([plan.port,plan.village,plan.farm])
	for line: Array in plan.roads:
		for p: Vector3 in line:
			clear(p.x,p.z,7.,7.)
			if plan.plots.all(func(q: Vector3): return p.distance_squared_to(q)>625.):
				streets.append(p)
	for p: Vector3 in plan.plots+[plan.port,plan.village,plan.farm]:
		clear(p.x,p.z,22.,22.)
		mesh.box(Vector3(p.x,-.6,p.z),31.8,p.y-.28,31.8,STONE)
		mesh.box(p-U*.88,32.,.88,32.,Color("d5bc90"))
	# Quayside tile roofs, fish market and a second row of smaller sheds.
	_pier(plan.port)
	_house(129,76,15.,10.,TILE)
	_house(150,79,14.,8.,JADE)
	_house(131,146,16.,9.,TILE)
	_house(152,143,15.,6.,OCHRE)
	_house(136,166,17.,7.,JADE)
	_house(206,125,13.,8.,TILE)
	_house(205,144,11.,6.,JADE)
	# Inner street runs along the high shore. Crooked blocks frame the square.
	_house(-2,-134,14.,9.,TILE)
	_house(1,-78,12.,7.,OCHRE)
	_house(21,-75,18.,10.,TILE)
	_house(44,-74,17.,8.,JADE)
	_house(54,-130,16.,10.,JADE)
	_house(74,-135,13.,8.,TILE)
	_house(85,-82,17.,7.,TILE)
	_house(105,-74,13.,7.,JADE)
	_house(122,-121,17.,6.,OCHRE)
	# Grain stores, kitchen garden and low, contour-following planted terraces.
	_house(-206,199,17.,8.,TILE)
	_house(-202,219,14.,7.,OCHRE)
	_house(-122,205,17.,7.,JADE)
	_field(-209,162,36,40,Color("e3af4c"))
	_field(-209,114,44,42,Color("afc23a"))
	_field(-165,101,32,48,Color("d79a38"))
	_field(-119,168,36,36,Color("e6bb4c"))
	_field(-111,130,34,35,Color("8eb04e"))
	_field(-191,244,32,28,Color("a2b94b"))
	_field(275,7,30,46,Color("deb255"))
	_field(305,6,22,46,Color("92b243"))

func _pier(port: Vector3) -> void:
	# Leave the sailing track west of the pier clear.
	var deck := Vector3(114,port.y,110)
	mesh.box(deck-U*1.8,20.,1.8,71.,Color("b78053"))
	mesh.box(deck+X*2.-U*.95,17.,.95,70.,Color("d8aa71"))
	for i in range(-8,9):
		mesh.box(deck+Z*i*4.,19.8,.12,.34,Color("926d4d"))
	for i in range(-3,4):
		for side: int in [-1,1]:
			var p := deck+Z*i*10.+X*8.5*side
			mesh.box(Vector3(p.x,-1.,p.z),1.9,p.y+3.,1.9,LUMBER)
			mesh.box(p+U*2.,2.1,.6,2.1,WALL)
	for z in [83,135]:
		var p := Vector3(115,port.y,z)
		mesh.box(p,6.,4.4,8.,JADE if z==83 else TILE)
		mesh.box(p+U*4.4,6.3,.5,8.3,WALL)
		mesh.box(p+U*4.9,5.,2.8,4.5,OCHRE)
	# Two old timber hoists with a diagonal stay and hanging line.
	for z in [95,124]:
		var p := Vector3(112,port.y,z)
		mesh.box(p,2.,17.,2.,INK)
		mesh.box(p+U*15.-X*3.,14.,1.6,1.8,OCHRE)
		mesh.strip(p+U*9.,p+U*15.-X*7.,1.4,OCHRE,1.2)
		mesh.box(p-X*9.+U*7.,.5,8.,.5,INK)

func _house(x: int,z: int,w: float,h: float,tone: Color) -> void:
	clear(x,z,w*.5+5.,11.)
	var y: float = ground.at(Vector2(x,z))
	for u in [-1,1]:
		for v in [-1,1]:
			y = maxf(y,ground.at(Vector2(x+u*w*.43,z+v*5)))
	var p := Vector3(x,y+.5,z)
	var entry := _walkway(p)
	mesh.box(Vector3(x,-.2,z),w+1.4,p.y+.2,12.6,STONE)
	mesh.box(p,w,h,11.,WALL)
	mesh.box(p+U*(h-.4),w+2.,.75,13.,INK)
	for s: int in [-1,1]:
		var ridge := p+U*(h+5.)
		var eave := p+U*h+Z*7.*s
		var half_span := X*(w*.5+1.4)
		mesh.face(ridge-half_span,ridge+half_span,eave+half_span,eave-half_span,tone,U)
		var wall_end := p+U*h+X*w*.5*s
		mesh.face(wall_end-Z*6.,wall_end+Z*6.,wall_end+U*5.,wall_end+U*5.,WALL,X*s)
		for offset in [-.3,.3]:
			mesh.box(p+X*w*offset+U*(h*.45)+Z*5.53*s,2.2,2.1,.28,INK)
	mesh.box(p+U*(h+4.8),w+3.,.64,1.,tone.darkened(.22))
	mesh.box(p+Z*5.65*entry,3.2,4.,.4,LUMBER)
	mesh.box(p+Z*6.55*entry+U*4.,6.,.65,2.8,tone)
	if h>7.:
		mesh.box(p+X*w*.27-Z*2.5+U*h,2.,6.,2.2,LUMBER)
		mesh.box(p+X*w*.27-Z*2.5+U*(h+6.),2.8,.8,3.,INK)

func _walkway(p: Vector3) -> int:
	var target := streets[0]
	for q: Vector3 in streets:
		if q.distance_squared_to(p)<target.distance_squared_to(p): target = q
	var entry := 1 if target.z>p.z else -1
	var door := p+Z*5.8*entry
	for plaza in plazas:
		var delta := (target-plaza).abs()
		if maxf(delta.x,delta.z)<16.:
			var run := door-plaza
			target = plaza+run*(15.5/maxf(absf(run.x),absf(run.z)))
			target.y = plaza.y
	var previous := door
	var steps := ceili(door.distance_to(target)/4.)
	for k in range(1,steps+1):
		var to := door.lerp(target,float(k)/steps)
		to.y = maxf(to.y,ground.at(Vector2(to.x,to.z))+.4)
		mesh.strip(previous,to,3.8,Color("c49f6e"),1.2)
		if k%2==0 and k<steps:
			mesh.box(Vector3(to.x,-.2,to.z),1.5,to.y,1.5,LUMBER)
		clear(to.x,to.z,3.,3.)
		previous = to
	return entry

func _field(x: int,z: int,w: int,d: int,tone: Color) -> void:
	clear(x,z,w*.5+3.,d*.5+3.)
	var steps := ceili(w*.2)
	for row in range(0,d,5):
		var prev := Vector3.ZERO
		for k in range(steps+1):
			var point := Vector2(x-w*.5+w*float(k)/steps,z-d*.5+row)
			var p := Vector3(point.x,ground.at(point)+.97,point.y)
			if k>0:
				mesh.strip(prev,p,4.75,Color("9b763f"),1.6)
				mesh.strip(prev+U*.48,p+U*.48,3.48,tone if row%10==0 else tone.darkened(.09),.74)
			prev = p
