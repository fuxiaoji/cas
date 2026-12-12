extends TextureRect
## One camera over navigable water, dry foundations and a connected road graph.
const Terrain = preload("res://scripts/forks/terrain.gd")
const Works = preload("res://scripts/forks/works.gd")
const Actor = preload("res://scripts/forks/actor.gd")
const Art = preload("res://scripts/character_art.gd")
const Water = preload("res://scripts/forks/waters.gd")
const FLEET := ["IBS-U-USN-FLETCHER","IBS-U-USN-MAURY"]
const COLORS := [Color("fff09e"),Color("96fcf2")]
var view := SubViewport.new()
var cam := Camera3D.new()
var ships := []
var crew := []
var buildings := []
var game
var version := -1
var clock := 0.
var tracking := false
var selected := 0
var center := Vector3.ZERO
var fraction := 0.
var sky: Environment
var finale := 0.
var stamps := []
var plots := false

func open(app) -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clip_contents = true
	view.size = Vector2i(1160,666)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = Viewport.MSAA_2X
	add_child(view)
	sky = Environment.new()
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("e4f0ff")
	sky.ambient_light_energy = .44
	cam.environment = sky
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 4800
	view.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44,-32,0)
	sun.light_color = Color("fff3dd")
	sun.light_energy = .48
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 2660
	view.add_child(sun)
	var terrain := Terrain.new()
	view.add_child(terrain)
	terrain.build()
	texture = view.get_texture()
	for id: String in FLEET:
		ships.append(Art.texture(Art.projection(app.cards.get(id,{})).path))
		var actor := Actor.new()
		view.add_child(actor)
		crew.append(actor)

func mount(run) -> void:
	game = run
	for i in 2: crew[i].setup(game.team[i])
	version = -1
	tracking = false
	plots = false
	finale = 0.
	refresh(0.,1.,true)

func _sync_plots() -> void:
	if version == game.version: return
	for i in game.builds.plots.size():
		var plot: Dictionary = game.builds.plots[i]
		var stamp := Works.title(plot)
		if i < stamps.size():
			if stamp == stamps[i]: continue
			buildings[i].free()
		else:
			buildings.append(null)
			stamps.append("")
		stamps[i] = stamp
		var node := Works.model(plot)
		view.add_child(node)
		node.position = game.map.plots[i]
		buildings[i] = node
	version = game.version

func point(pos: Vector3) -> Vector2:
	return cam.unproject_position(pos)*size/Vector2(view.size)

func pos(obj: Dictionary) -> Vector3:
	return obj.last.lerp(obj.pos,fraction)

func refresh(dt: float, alpha: float, snap := false) -> void:
	var rebuild: bool = version != game.version
	_sync_plots()
	fraction = alpha
	clock += dt
	if game.phase=="won": finale += dt
	var land: bool = game.phase in ["landing","rescue"]
	var near: bool = tracking and land and not plots
	var desired := Vector3(6,12,54)
	var span := 477.
	if near:
		desired = pos(game.units[selected])
		span = 203.
	elif not land:
		desired = pos(game.vessel).lerp(Vector3(120,4,130),.32)
		span = 338. if game.phase != "intro" else 423.
	var t := 1. if snap else 1.-exp(-dt*6.)
	# Water wakes and lanterns are canvas effects. Reuse the 3D surface when
	# the camera has stopped, and while the chapter is paused or covered.
	if land or snap or rebuild or center.distance_to(desired) > .005 or absf(cam.size-span) > .005:
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
	center = center.lerp(desired,t)
	cam.size = lerpf(cam.size,span,t)
	cam.position = center + Vector3(.49,.90,.87).normalized()*1850.
	cam.look_at(center,Vector3.UP)
	var together: bool = game.units.all(func(u): return u.path.is_empty() and u.pos.is_equal_approx(game.map.port))
	for i in 2:
		var u: Dictionary = game.units[i]
		var actor: Node3D = crew[i]
		actor.visible = land
		if not land: continue
		var offset := Vector3(13 if i else -13,0,0) if together else Vector3.ZERO
		actor.position = pos(u)+offset
		if u.path.size(): actor.rotation.y = lerp_angle(actor.rotation.y,atan2(-u.direction.x,-u.direction.z),minf(dt*12.,1.))
		actor.animate(dt,not u.path.is_empty(),i==selected or u.glow > 0)
	queue_redraw()

func _fleet(scale: float) -> void:
	var vessel: Dictionary = game.vessel
	var base := point(pos(vessel))
	var course := (point(pos(vessel)+vessel.direction*10.)-base).normalized()
	for i in 2:
		# Keep the second ship downstream, even at the narrowest bend.
		var upstream := Vector3(0,0,53.).lerp(Vector3(20.,0.,62.),smoothstep(282.,354.,vessel.pos.z))
		var uv := base if i==0 else point(pos(vessel)+upstream)
		var art: Texture2D = ships[i]
		var span := 53.*scale
		Water.draw_wake(self,uv,course,span*.31,vessel.path.size()>0,clock)
		if art:
			var w := span*float(art.get_width())/art.get_height()
			draw_texture_rect(art,Rect2(uv+Vector2(-w*.5,-span*.91+sin(clock*3.+i)*2.),Vector2(w,span)),false)
		else:
			var label := "弗莱彻" if i==0 else "莫里"
			draw_circle(uv-Vector2(0,17),21.,Color("123541"))
			draw_string(preload("res://scripts/ui_design.gd").font(600),uv-Vector2(30,11),label,HORIZONTAL_ALIGNMENT_CENTER,60,17,COLORS[i])

func _lanterns() -> void:
	# One light for each channel. The last is carried aboard in the tin mug.
	var deck := point(game.vessel.pos)
	for i in 5:
		var t := clampf((finale-i*.47)*2.5,0.,1.)
		if t==0.: continue
		var x: float = [-235.,222.,-132.,126.,-42.][i]
		var y: float = [47.,-30.,-37.,79.,-21.][i]
		var p := deck+Vector2(x,y+sin(clock*2.4+i)*3.+(1.-t)*21.)
		for j in 6: draw_circle(p, (37.-5.*j)*t,Color(1.,.73,.26,t*.073))
		var gold := Color(1.,.75,.33,t)
		draw_rect(Rect2(p-Vector2(8.,11.),Vector2(16.,21.)),gold)
		draw_rect(Rect2(p-Vector2(4.,8.),Vector2(8.,15.)),Color(1.,1.,.81,t))
		for k in [-11,10]: draw_line(p+Vector2(-10,k),p+Vector2(10,k),Color(.6,.29,.13,t),3.)
		for j in 6:
			var c := p+Vector2(sin(clock*2.+j)*2.,17.+j*4.)
			draw_line(c-Vector2(9.-j,0.),c+Vector2(9.-j,0.),Color(1.,.81,.47,t*(.62-.09*j)),2.,true)

func _draw() -> void:
	if game == null or not is_instance_valid(cam): return
	var scale := size.y / cam.size
	if game.phase == "rescue":
		for i in 2:
			var u: Dictionary = game.units[i]
			var points := PackedVector2Array([point(pos(u))])
			for p: Vector3 in u.path: points.append(point(p))
			if points.size() > 1:
				draw_polyline(points,Color("1745498e"),5.,true)
				draw_polyline(points,COLORS[i],2.5 if i == selected else 1.6,true)
			var tag := point(crew[i].position)-Vector2(0,26*scale)
			draw_circle(tag,12.,Color("123541"))
			draw_arc(tag,11.,0,TAU,20,COLORS[i],2.,true)
			draw_string(preload("res://scripts/ui_design.gd").font(600),tag+Vector2(-5,6),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,16,COLORS[i])
			if u.wait:
				draw_arc(tag,15.,-PI/2.,TAU*u.wait/game.pickup_ticks(i)-PI/2.,24,Color("ffffff"),3.,true)
	if game.phase=="won":
		draw_rect(Rect2(Vector2.ZERO,size),Color(.04,.12,.23,.45*clampf(finale*.65,0.,1.)))
	_fleet(scale)
	if game.phase=="won":
		_lanterns()
		return
	for s: Dictionary in game.spirits:
		if s.delay: continue
		var p := point(pos(s))+Vector2(0,sin(clock*4.+s.pos.x*.1)*3.-9.)
		var r := clampf(scale*8.,8.,18.)
		draw_circle(p+Vector2(0,r),r*.84,Color("112b435c"))
		draw_circle(p,r+2.,Color("ffa180"))
		draw_circle(p,r,Color("5b376e"))
		for side in [-1,1]:
			draw_circle(p+Vector2(.36*side,-.05)*r,r*.19,Color("fff9c9"))
		for j in int(s.life): draw_circle(p+Vector2((j-1)*5.,-r-5.),1.8,Color("fff1ce"))
	for fx: Dictionary in game.effects:
		var t := clampf((game.ticks-fx.birth+fraction)/7.,0.,1.)
		var a := point(fx.a)
		var b := point(fx.b)
		var paint: Color = fx.color
		paint.a = 1.-t
		if a.distance_to(b) > 1.:
			draw_line(a,b,paint,2.3,true)
			draw_circle(a.lerp(b,t),5.,Color("fffbdb"))
		draw_arc(b,fx.size*scale*t,0,TAU,42,paint,3.,true)
