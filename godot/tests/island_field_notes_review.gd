extends "res://tests/solo_terrain_release_review.gd"
## Exercise the actual home route and ordinary mouse controls with a cloned profile.

func run() -> void:
	output = OS.get_temp_dir().path_join("cas-island-studies/notes/")
	temp_dir = OS.get_temp_dir().path_join("cas-notes-profile-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	DirAccess.make_dir_recursive_absolute(temp_dir)
	root.content_scale_size = Vector2i(1600,900)
	root.size = Vector2i(1280,720)
	root.position = Vector2i(5100,5100)
	var source := FileAccess.get_sha256(SOURCE)
	if not await start_boot("notes"): finish(); return
	app.go_home()
	if not check(await app.wait_for_page("harbor"), "normal boot"): finish(); return
	await click(app.page.get_node("HomeIslandEntry"))
	if not check(await app.wait_for_page("home"),"normal home"): finish(); return
	await click(app.page.find_child("IslandAffairs",true,false))
	await frames(6)
	var before: String = JSON.stringify(app.economy.state)
	for w in [1280,960]:
		root.size = Vector2i(w,w*9/16)
		await frames(5)
		await _capture("atlas-%d"%w)
		if not await click(app.modal.find_child("IslandFieldNotes",true,false)): finish(); return
		await frames(4)
		var note = app.modal
		if not check(note.name=="IslandFieldNotes","available from normal catalogue"): finish(); return
		for i in note.PAGES.size():
			var id := str(note.PAGES[i][0])
			var start := Time.get_ticks_msec()
			await click(note.find_child("Note_"+id,true,false))
			await frames(4)
			if not check(note.page==i and is_instance_valid(note.model),"model "+id): continue
			var model: Node3D = note.model
			check(model.tree_count>0 and model.peak>20.,"terrain & vegetation "+id)
			check(model.get_child_count()<=5 and model.find_children("*","CollisionObject3D",true,false).is_empty(),"static meshes only")
			check(note.viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"idle renderer sleeps")
			shots.append({"id":id,"size":w,"trees":model.tree_count,"height":model.peak,"click_and_wait_ms":Time.get_ticks_msec()-start})
			await _capture(id+"-%d"%w)
			var original: Transform3D = note.camera.transform
			await click(note.get_node("TurnLeft"))
			check(not note.camera.transform.is_equal_approx(original),"manual turn")
			await click(note.get_node("ChangeScale"))
			check(note.zoom>1. and note.model==model,"zoom without rebuilding")
			await click(note.get_node("ResetRelief"))
			check(note.zoom==1. and note.camera.transform.is_equal_approx(original),"reset")
			if i==0: await _pointer_review(note)
		await click(note.get_node("ModalNavigateBack"))
		await frames(4)
		check(app.modal.name=="HomeConflictPanel","return to the same catalogue")
		check(before==JSON.stringify(app.economy.state),"no resource or progress mutation")
	for pair: Array in [["HomeCGGallery","ModalNavigateBack"],["HomeCarrierArchiveEntry","CarrierArchiveBack"],["HomeTab_storage","HomeTab_islands"],["HomeTab_records","HomeTab_islands"]]:
		if not await click(app.modal.find_child(pair[0],true,false)): break
		await frames(4)
		if not await click(app.modal.find_child(pair[1],true,false)): break
		await frames(5)
		check(is_instance_valid(app.modal) and app.modal.name=="HomeConflictPanel" and app.modal.has_node("IslandFieldNotes"),"back from "+str(pair[0]))
	check(FileAccess.get_sha256(SOURCE)==source,"preserved source")
	await click(app.modal.get_node("CloseHomeConflict"))
	check(app.modal==null and app.screen=="home","close catalogue")
	await close_boot()
	finish()

func _capture(file: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+file+".png")==OK,"captured "+file)

func _pointer_review(note: Control) -> void:
	var picture: Control = note.get_node("Relief")
	var p := picture.get_global_transform_with_canvas()*(picture.size*.5)
	var original: float = note.bearing
	var start := InputEventMouseMotion.new()
	start.position = p
	root.push_input(start,true)
	for pressed in [true,false]:
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = pressed
		tap.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		tap.position = p
		root.push_input(tap,true)
		if pressed:
			var motion := InputEventMouseMotion.new()
			motion.relative = Vector2(75,0)
			p += motion.relative
			motion.position = p
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(motion,true)
	await frames(4)
	check(absf(original-note.bearing)>.1 and not note.dragging, "drag and release")
	for down in [true,false]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_UP
		wheel.pressed=down
		wheel.position=p
		root.push_input(wheel,true)
	await frames(4)
	check(note.zoom>1., "wheel zoom")
	await click(note.get_node("ResetRelief"))
	check(note.zoom==1. and is_equal_approx(original,note.bearing),"pointer released after zoom")
