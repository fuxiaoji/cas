extends RefCounted
## Low-poly bank details follow existing fresh water and stay clear of town plots.
func build(surface)->void:
	var grid=surface.native_grid
	var anchors:Array[Vector2]=[]
	var strokes:=SurfaceTool.new();strokes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trees:Array=[[],[],[]]
	var roots:Array[Vector2]=[]
	var light:=preload("res://scripts/world3d/island_grove_light.gd").new(surface)
	var rng:=RandomNumberGenerator.new();rng.seed=int(surface.land.get("seed",714))+139
	for y in range(2,grid.rows-2,2):
		for x in range(2,grid.columns-2,2):
			var k:int=y*grid.columns+x
			var depth:float=grid.water[k]-grid.heights[k]
			if grid.water[k]<1. or depth<.18 or depth>2.6:continue
			var pool:Vector2=grid.origin+Vector2(x,y)*float(grid.cell_size)
			if anchors.any(func(a:Vector2):return a.distance_squared_to(pool)<19.*19.):continue
			var bank:=Vector2.INF
			for i in 8:
				var candidate:=pool+Vector2.from_angle(TAU*i/8.)*float(grid.cell_size)*1.85
				var height:float=surface.height_at(candidate)
				if height<=grid.water_at(candidate)+.18 or absf(height-grid.water[k])>3.:continue
				if surface.verge.clearance_at(candidate)<0 or not surface._clear_decoration(candidate,2.):continue
				bank=candidate;break
			if not bank.is_finite():continue
			anchors.append(pool)
			_bank(strokes,surface,bank,pool,rng)
			var outward:=pool.direction_to(bank)
			var tangent:=outward.orthogonal()
			light.bank(bank,tangent)
			# Groves frame coves in groups and leave breaks through to the water.
			var count:=5 if anchors.size()%4 in [1,2] else 2 if anchors.size()%4==3 else 0
			for i in count:
				var tree:=bank+outward*rng.randf_range(4.2,15.5)+tangent*rng.randf_range(-12.,12.)
				if roots.any(func(p:Vector2):return p.distance_squared_to(tree)<20.):continue
				if surface.verge.clearance_at(tree)<0 or not surface._clear_decoration(tree,3.):continue
				if surface.height_at(tree)<grid.water_at(tree)+.2 or absf(surface.height_at(tree)-surface.height_at(bank))>6.:continue
				var h:=rng.randf_range(10.5,17.5) if i<3 else rng.randf_range(4.2,8.)
				var v:=rng.randi_range(0,2)
				var basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(h*1.09,h,h*1.09))
				trees[v].append(Transform3D(basis,surface.world(tree)))
				roots.append(tree)
				light.tree(tree,h,h*.43)
				if surface.painted_shadows:surface.painted_shadows.tree(surface,tree,h,"temperate")
			if count>2:
				for tuft in 8:
					var patch:=bank+tangent*rng.randf_range(-8.,8.)+outward*rng.randf_range(.4,6.2)
					if surface._clear_decoration(patch,.65) and surface.verge.clearance_at(patch)>=0:
						_meadow(strokes,surface,patch,rng)

	if anchors.is_empty():return
	var node:=MeshInstance3D.new();node.name="LagoonReedsAndStone"
	strokes.generate_normals();node.mesh=strokes.commit()
	var paint:=StandardMaterial3D.new();paint.vertex_color_use_as_albedo=true;paint.vertex_color_is_srgb=true;paint.cull_mode=BaseMaterial3D.CULL_DISABLED;paint.roughness=1.
	node.material_override=paint;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;surface.details.add_child(node)
	for i in trees.size():
		if trees[i].is_empty():continue
		var part:Dictionary=surface._tree_meshes[i].parts[0]
		surface._place_detail_batch(surface.details,part.mesh,trees[i],Transform3D.IDENTITY,"LagoonWillows",part.material,true)
	light.bind(surface)
	if surface.painted_shadows:surface.painted_shadows.flush(surface.details)

func _tri(mesh:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ink:Color)->void:
	mesh.set_color(ink)
	for p in [a,b,c]:mesh.add_vertex(p)

func _bank(mesh:SurfaceTool,s,bank:Vector2,pool:Vector2,rng:RandomNumberGenerator)->void:
	var shore_axis:=pool.direction_to(bank).orthogonal()
	for i in 4:
		var pt:=bank+shore_axis*rng.randf_range(-4.,4.)
		if s.height_at(pt)<s.native_grid.water_at(pt):continue
		var foot:Vector3=s.world(pt,-.14)
		var radius:=rng.randf_range(.65,1.9)
		var top:=foot+Vector3(-.30,radius*.78,.14)
		for k in 6:
			var a:=TAU*k/6.;var b:=TAU*(k+1)/6.
			var left:=foot+Vector3(cos(a)*1.35,.14,sin(a))*radius
			var right:=foot+Vector3(cos(b)*1.35,.14,sin(b))*radius
			_tri(mesh,left,right,top,Color("b5a489") if k<3 else Color("777e77"))
	for i in 32:
		var p:=bank+shore_axis*rng.randf_range(-5.,5.)+pool.direction_to(bank)*rng.randf_range(-2.,2.)
		if s.verge.clearance_at(p)<0 or s.native_grid.water_at(p)-s.height_at(p)>.25:continue
		var foot:Vector3=s.world(p)
		var lean:=Vector3(rng.randf_range(-.65,.65),rng.randf_range(.6,1.55),rng.randf_range(-.45,.45))
		var width:=Vector3(.18,0,.07)
		_tri(mesh,foot-width,foot+width,foot+lean,Color("5e9073") if i%3 else Color("9eae70"))
		if i%4==0:
			var tip:=foot+lean
			_tri(mesh,tip-width*1.45,tip+Vector3(0,.22,.04),tip+width*1.45,Color("b5afe3") if i%8==0 else Color("f0e3b6"))
	for i in 5:
		var p:=pool+Vector2(rng.randf_range(-2.7,2.7),rng.randf_range(-2.1,2.1))
		if s.native_grid.water_at(p)-s.height_at(p)<.15:continue
		var middle:Vector3=s.world(p,.13);var radius:=rng.randf_range(.30,.68)
		for k in 6:
			var a:=k*.92;var b:=(k+1)*.92
			_tri(mesh,middle,middle+Vector3(cos(a),0,sin(a))*radius,middle+Vector3(cos(b),0,sin(b))*radius,Color("9eae77"))


func _meadow(st:SurfaceTool,s,patch:Vector2,rng:RandomNumberGenerator)->void:
	var base:=Color("536e50") if rng.randf()<.65 else Color("8a9d59")
	for blade in 21:
		var pos:=patch+Vector2(rng.randfn(0.,1.45),rng.randfn(0.,.85))
		if s.height_at(pos)<s.native_grid.water_at(pos)+.06:continue
		var p:Vector3=s.world(pos)
		var v:=Vector3(.18,0,.06)
		var tip:=p+Vector3(rng.randf_range(-.22,.50),rng.randf_range(.45,1.18),.08)
		_tri(st,p-v,p+v,tip,base.lightened(rng.randf_range(0.,.11)))
		if blade%4:continue
		for k in 4:
			var a:=TAU*k/4.
			var axis:=Vector3(cos(a),.12,sin(a))*.22
			var side:=Vector3(-axis.z,.04,axis.x)*.52
			_tri(st,tip,tip+axis-side,tip+axis+side,Color("a3a9e2") if blade%8 else Color("f4e7c8"))
