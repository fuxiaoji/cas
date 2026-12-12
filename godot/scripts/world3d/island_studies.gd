extends RefCounted
## One art record per *published fictional grid*. No authoring of simulation data.
const DIR := "res://art/island-studies/"
const SERIES := {
	"shoal_watch": ["浅滩哨所", "珊瑚浅湾", "红白灯塔", 0],
	"rust_quay": ["锈港回收站", "赤砂台地", "孔雀蓝水塔", 1],
	"cloudbreak": ["断云航空站", "积雪松岭", "红屋雪舍", 2],
	"iron_citadel": ["铁潮要塞", "玄岩海崖", "金旗石冢", 3],
	"storm_relay": ["风暴中继岛", "海风草甸", "旧风磨坊", 4],
	"old_arsenal": ["旧世军械岛", "金秋林谷", "砖砌烟囱", 5],
}
const GRID_IDS := {
	"compact-shoal-watch-v1":"shoal_watch", "compact-rust-quay-v1":"rust_quay",
	"compact-cloudbreak-v1":"cloudbreak", "compact-iron-citadel-v1":"iron_citadel",
	"compact-storm-relay-v1":"storm_relay", "compact-old-arsenal-v1":"old_arsenal"
}

static func for_grid(geography: Dictionary) -> String:
	return GRID_IDS.get(str(geography.get("id","")), "")

static func asset(id: String, kind: String) -> Resource:
	if not SERIES.has(id): return null
	var path := DIR + id + "_" + kind + ".res"
	return load(path) if ResourceLoader.exists(path) else null

# All site selection runs once at static geometry creation. The same seed and
# candidate order apply at both quality levels, independent of later camera motion.
static func plant(s, id: String) -> void:
	if id.is_empty() or not is_instance_valid(s.verge): return
	var models := {}
	for kind in ["landmark", "tree", "rocks", "patch"]:
		var mesh := asset(id,kind) as ArrayMesh
		if mesh == null: return
		models[kind] = mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.land.geography.get("seed",0)) + 4877
	var sites: Array[Vector2] = []
	var best := -INF
	var landmark := Vector2.ZERO
	var grid = s.native_grid
	for i in 448:
		var x := rng.randi_range(1,grid.columns-2)
		var y := rng.randi_range(1,grid.rows-2)
		var biome: String = grid.biome_at(x,y)
		if biome not in ["grassland", "forest", "mountain", "sand"]: continue
		var site: Vector2 = grid.origin + Vector2(x,y) * grid.cell_size
		if grid.height_at(site) <= grid.water_at(site)+1.0: continue
		if grid.normal_at(x,y).y < .962 or s.verge.clearance_at(site) != 0: continue
		if not _space(s,site,4.6): continue
		sites.append(site)
		if biome == "forest" or not _foundation(s,site): continue
		var radial: float = (site-s.origin).length()/s.frame.size.length()
		var score := radial if id in ["shoal_watch","storm_relay"] else -absf(radial-.20)
		if id == "iron_citadel": score = grid.height_at(site)
		if score > best:
			best = score
			landmark = site
	if best == -INF: return
	var group := Node3D.new()
	group.name = "IslandStudy"
	group.set_meta("scenery_only",true)
	group.set_meta("island",id)
	group.set_meta("anchor",landmark)
	s.details.add_child(group)
	# Keep this patch clear of the later cosmetic tree/grass passes only.
	s.verge.plots.append(Rect2(landmark-Vector2.ONE*17.,Vector2.ONE*34.))
	s.scenic_anchor = landmark
	var monument := MeshInstance3D.new()
	monument.name = "Silhouette"
	monument.mesh = models.landmark
	monument.position = s.world(landmark)
	monument.rotation.y = 2.25
	monument.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if s._low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	group.add_child(monument)
	var spots: Array[Vector2] = [landmark]
	var rock_set: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var trees: Array[Transform3D] = []
	for point: Vector2 in sites:
		var vacant := true
		for taken in spots:
			if point.distance_squared_to(taken) < (21.*21. if taken == landmark else 15.*15.):
				vacant = false
				break
		if not vacant: continue
		var index := spots.size()
		var size := rng.randf_range(.74,1.04)
		var turn := rng.randf_range(-.2,.2) if id == "storm_relay" else rng.randf_range(0.,TAU)
		var basis := Basis(Vector3.UP,turn).scaled(Vector3.ONE*size)
		if index % 3 == 0:
			rock_set.append(Transform3D(basis,s.world(point,-.11)))
		elif index % 3 == 1:
			trees.append(Transform3D(basis,s.world(point)))
		else:
			flowers.append(Transform3D(basis,s.world(point)))
		spots.append(point)
		if index >= (24 if s._low else 48): break
	for pack: Array in [[rock_set,"rocks"],[trees,"tree"],[flowers,"patch"]]:
		if pack[0].is_empty(): continue
		s._place_detail_batch(group,models[pack[1]],pack[0],Transform3D.IDENTITY,pack[1],null,pack[1]!="patch")
		if pack[1] == "patch":
			group.get_node("patch").visibility_range_end = 985.
	group.set_meta("spots",PackedVector2Array(spots))
	# Shoreline groves consume unit-height meshes. Keep our metre-scale variants
	# strictly local to the forest chunks, which normalize by their own AABB.
	if id in ["iron_citadel","storm_relay","old_arsenal"] and s.verge.climate == "temperate":
		var bounds: AABB = models.tree.get_aabb()
		bounds.size.y += bounds.position.y
		bounds.position.y = 0.
		var parts: Array[Dictionary] = [{"mesh":models.tree,"material":null,"transform":Transform3D.IDENTITY}]
		s.study_canopy = {"bounds":bounds,"parts":parts}
	if s.painted_shadows:
		s.painted_shadows.tree(s,landmark,10.0,s.verge.climate)
		for pose: Transform3D in trees:
			s.painted_shadows.tree(s,Vector2(pose.origin.x,pose.origin.z)+s.origin,7.,s.verge.climate)
		s.painted_shadows.flush(group)

static func _space(s, p: Vector2, r: float) -> bool:
	for plot: Rect2 in s.verge.plots:
		if plot.grow(r).has_point(p): return false
	for feature: Dictionary in s.verge.shapes:
		if feature.kind in ["landing_zone","ford","river","cliff"] and feature.bounds.grow(r).has_point(p):
			return false
	return s._clear_decoration(p,r)

static func _foundation(s, site: Vector2) -> bool:
	var h: float = s.height_at(site)
	for i in 8:
		var p := site + Vector2.from_angle(i*TAU/8.)*5.
		if absf(s.height_at(p)-h) > .62 or s.height_at(p) < s.native_grid.water_at(p)+.45:
			return false
	return true
