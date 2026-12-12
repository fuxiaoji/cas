extends RefCounted

const Maps = preload("res://scripts/coastal_map_settings.gd")

static func generate(seed_value: int) -> Dictionary:
	var geo: Dictionary = Maps.compact_geography("cloudbreak").duplicate(true)
	var grid: Dictionary = geo.heightfield
	var cell := float(grid.cell_size_m)
	# Interior of the source island, clear of its registered beaches and sea routes.
	var mid := Vector2(143,195)
	var center := Vector2(float(grid.origin.x),float(grid.origin.y)) + mid * cell
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase := rng.randf_range(0.0,TAU)
	var shift := float(rng.randi_range(-12,12))
	var ground: Array = geo.biomes
	var heights: Array = grid.heights
	for row in int(grid.rows):
		for col in int(grid.columns):
			var p := (Vector2(col,row)-mid)*cell
			var distance := p.length()
			if distance >= 210.0: continue
			var index := row * int(grid.columns) + col
			var blend := 1.0-smoothstep(153.0,210.0,distance)
			var band := absf(p.x) + 11.0*sin(p.y/34.0+phase)
			var along := p.y+shift+9.0*cos(absf(p.x)/30.0+phase)
			var hill := smoothstep(36.0,76.0,absf(along))*smoothstep(24.0,65.0,band)
			heights[index] = snappedf(lerpf(float(heights[index]),11.0+5.0*hill,blend),0.01)
			if blend < 0.5: continue
			geo.water_levels[index] = -100.0
			if hill > 0.63:
				ground[index] = "mountain"
			elif band < 20.0 and along < -9.0:
				ground[index] = "swamp"
			elif band > 15.0 and fposmod(along + 0.48*band,65.0) < 24.0:
				ground[index] = "forest"
			else:
				ground[index] = "grassland"
	geo.id = "compact-arena-v2-%d" % seed_value
	geo.seed = seed_value
	var fixtures: Array = []
	for side in [-1,1]:
		var prefix := "blue" if side < 0 else "red"
		for kind: String in ["trench","house"]:
			var y := -12.0 if kind=="trench" else 16.0
			fixtures.append({"id":prefix+"-"+kind,"kind":kind,"x":center.x+side*23.0,"y":center.y+y+shift})
	for i in 5:
		var kind := "wall" if i%2==0 else "wire"
		fixtures.append({"id":"center-%d"%i,"kind":kind,"x":center.x,"y":center.y+(i-2)*19.0+(0.0 if i==2 else shift*0.5)})
	return {"geography":geo,"fixtures":fixtures}
