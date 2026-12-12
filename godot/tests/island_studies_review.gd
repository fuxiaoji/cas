extends "res://tests/solo_terrain_release_review.gd"
## Real island catalogue -> confirmed sortie -> close-up on the native terrain.
const Studies = preload("res://scripts/world3d/island_studies.gd")
var atlas_captured := false
var quality := "high"

func run() -> void:
	if "--low" in OS.get_cmdline_user_args(): quality = "low"
	output = OS.get_temp_dir().path_join("cas-island-studies/review-"+quality+"/")
	temp_dir = OS.get_temp_dir().path_join("cas-atlas-profile-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	DirAccess.make_dir_recursive_absolute(temp_dir)
	OS.unset_environment("CAS_WORLD3D")
	OS.set_environment("CAS_VISUAL_QUALITY",quality)
	root.content_scale_size = Vector2i(1600,900)
	root.size = Vector2i(1280,720)
	root.position = Vector2i(5100,5100)
	var source_hash := FileAccess.get_sha256(SOURCE)
	check(Studies.for_grid({"id":"historic"})=="", "do not theme an unknown map")
	for id: String in Studies.SERIES:
		if not await enter(id): break
		var control = app.battle_controller
		control.set_primary_map("land")
		await frames(8)
		var map: Control = control.ui.get_node("LandWindow/Map")
		await _inspect(map.world3d,id)
		await close_boot()
		if "--single" in OS.get_cmdline_user_args(): break
	check(FileAccess.get_sha256(SOURCE)==source_hash,"preserved account source")
	var targets := Studies.SERIES.keys()
	check(shots.map(func(row): return row.id) == (targets.slice(0,1) if "--single" in OS.get_cmdline_user_args() else targets), "all expected maps inspected")
	finish()

func click(control: Control) -> bool:
	if is_instance_valid(control) and str(control.name).begins_with("InspectIsland_") and not atlas_captured:
		atlas_captured = true
		for w in [960,1280]:
			root.size = Vector2i(w,w*9/16)
			await frames(6)
			for id: String in Studies.SERIES:
				var b: Button = app.modal.find_child("InspectIsland_"+id,true,false)
				if not check(is_instance_valid(b),"button "+id): continue
				var art: TextureRect = b.get_node("IslandChart")
				check(art.texture != null and art.texture.get_size()==Vector2(792,372),"chart "+id)
				check(b.get_global_rect().end.y <= 708 and b.get_global_rect().end.x <= 1515,"visible without scrolling "+id)
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(output+"atlas-%d.png"%w)==OK,"atlas screenshot")
	return await super.click(control)

func _inspect(world: Control, id: String) -> void:
	var s = world.surface
	var group: Node3D = s.details.get_node_or_null("IslandStudy")
	if not check(is_instance_valid(group),"scenery exists "+id+" "+str(s.land.get("geography",{}).get("id"))): return
	check(group.get_meta("island")==id and s.study_id==id,"exact destination "+id)
	check(s._low == (quality=="low"), "requested quality took effect")
	check(group.find_children("*","CollisionObject3D",true,false).is_empty(),"no added collision")
	check(group.find_children("*","MultiMeshInstance3D",true,false).size()==3,"three batches "+id)
	var spots: PackedVector2Array = group.get_meta("spots")
	check(spots.size() <= (25 if s._low else 49) and spots.size()>3,"budget "+id)
	for p: Vector2 in spots:
		check(s.height_at(p)>s.native_grid.water_at(p)+.95 and s._clear_decoration(p,4.6),"dry and clear of roads and facilities")
	var anchor: Vector2 = group.get_meta("anchor")
	var wide: float = maxf(s.frame.size.x,s.frame.size.y)
	for span: float in [wide,67.]:
		world.set_camera(s.origin if span==wide else anchor,wide/span)
		await frames(7)
		await RenderingServer.frame_post_draw
		var file := id+("-wide" if span==wide else "-close")+".png"
		check(world.viewport.get_texture().get_image().save_png(output+file)==OK,"capture "+file)
	check(group==s.details.get_node_or_null("IslandStudy"),"camera preserves decoration")
	var max_height := 0.
	var species := Studies.asset(id,"tree")
	for node: MultiMeshInstance3D in s.details.find_children("*","MultiMeshInstance3D",true,false):
		if node.multimesh.mesh != species: continue
		for index in node.multimesh.instance_count:
			var pose: Transform3D = node.global_transform * node.multimesh.get_instance_transform(index)
			max_height = maxf(max_height,(pose * species.get_aabb()).size.y)
	check(max_height > 0. and max_height < 21., "metre-scale trees: %.2fm"%max_height)
	shots.append({"id":id,"quality":quality,"landmark":[anchor.x,anchor.y],"grid":s.native_grid.geometry_hash,"spots":spots.size(),"low":s._low})
	print("ISLAND STUDY ",shots.back())
