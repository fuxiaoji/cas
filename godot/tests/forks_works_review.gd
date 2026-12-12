extends SceneTree
## No session, campaign or account. All state lives in memory and receipts in TEMP.
const Works = preload("res://scripts/forks/works.gd")
const Picker = preload("res://scripts/forks/works_panel.gd")
var checks := 0
var failures: Array[String] = []
var geometry := {}
var actions: Array[String] = []
var output := ""
var graphics := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		push_error(note)
	return ok

func _run() -> void:
	output = OS.get_temp_dir().path_join("cas-forks-works/review-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	graphics = DisplayServer.get_name() != "headless"
	root.content_scale_size = Vector2i(1600,900)
	root.size = Vector2i(1280,720)
	root.position = Vector2i(5100,5100)
	_economy()
	_technology()
	_mesh({}, "empty")
	for kind: String in Works.BRANCHES:
		for i in 3: _mesh({"kind":kind, "level":i+1}, kind+str(i+1))
		_check(geometry[kind+"1"].height < geometry[kind+"2"].height and
			geometry[kind+"2"].height < geometry[kind+"3"].height, "visible upgrade "+kind)
	await _buttons()
	if graphics: await _models()
	await process_frame
	var receipt := {"checks":checks,"failures":failures,"graphics":graphics,"geometry":geometry,"callbacks":actions}
	var f := FileAccess.open(output.path_join("checks.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(receipt,"  "))
		f.close()
	print("WORKS ",checks," checks, ",failures.size()," failures, ",output)
	quit(0 if failures.is_empty() and f else 1)

func _reject(state: Dictionary, slot: int, action: String, discount := 0) -> void:
	var before := JSON.stringify(state)
	var result := Works.apply(state,slot,action,discount)
	_check(not result.ok and not result.message.is_empty() and JSON.stringify(state) == before,
		"reject without mutation "+action)

func _economy() -> void:
	var empty := Works.fresh(10)
	_check(Works.valid(empty,10) and not Works.valid(empty,9),"exact slot count")
	_check(Works.bonuses(empty) == {"ward":0,"heal":0,"supply":0},"no free effects")
	for kind: String in Works.BRANCHES:
		var state := Works.fresh(10)
		_check(Works.apply(state,9,kind).ok and int(state.stock)==3,"build at start "+kind)
		_check(Works.bonuses(state)[kind]==1 and state.plots[0].is_empty(),"independent slots")
		_reject(state,9,"upgrade")
		_reject(state,9,"heal")
		_check(Works.apply(state,9,"undo",1).ok and state==empty,"full refund despite later discount")
		state.stock = 20
		for i in 3:
			_check(Works.apply(state,4,kind if i==0 else "upgrade",i).ok,"build and upgrade "+kind)
			var path := output.path_join("roundtrip.json")
			var f := FileAccess.open(path,FileAccess.WRITE)
			if not _check(f != null,"write only to the test directory"): return
			f.store_string(JSON.stringify(state))
			f.close()
			var copy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			# Compare numbers by value. JSON may serialize 3 as 3.0 on the next write.
			_check(Works.valid(copy,10) and Works.bonuses(copy)==Works.bonuses(state)
				and copy.stock == state.stock and copy.plots[4].kind == kind
				and copy.plots[4].level == i+1, "save readback "+kind)
			for j in i+1:
				_check(copy.plots[4].paid[j] == state.plots[4].paid[j], "payment preserved")
			state = copy
		_check(int(state.stock)==11,"exact payments stored")
		_reject(state,4,"upgrade")
		for i in 3:
			_check(Works.apply(state,4,"undo").ok and int(state.stock)==14+i*3,"refund exactly paid")
		_reject(state,4,"undo")
	_reject(empty,-1,"heal")
	_reject(empty,10,"heal")
	_reject(empty,0,"unknown")
	_reject(empty,0,"upgrade")
	_reject(empty,0,"supply",-1)
	var stacked := Works.fresh(10)
	stacked.stock = 100
	for i in 6: _check(Works.apply(stacked,i,"ward",99).ok,"stack while below cap")
	_check(Works.bonuses(stacked).ward==6 and stacked.stock==94,"discount and bonus cap")
	_reject(stacked,6,"ward")
	_reject(stacked,0,"upgrade")
	for broken in [{"stock":1.5,"plots":[{}]}, {"stock":-1,"plots":[{}]},
		{"stock":false,"plots":[{}]}, {"stock":1,"plots":[null]},
		{"stock":1,"plots":[{"kind":"ward","level":1,"paid":[8]}]},
		{"stock":1,"plots":[{"kind":"ward","level":1.5,"paid":[3]}]},
		{"stock":1,"plots":[{"kind":"missing","level":1,"paid":[3]}]},
		{"stock":1,"plots":[{"kind":"heal","level":3,"paid":[3]}]},
		{"stock":1,"plots":[{"kind":"heal","level":1,"paid":["3"]}]}]:
		_check(not Works.valid(broken,1),"invalid serialized state")
		_reject(broken,0,"undo")

func _linked() -> Dictionary:
	var state := Works.fresh(10)
	state.stock = 30
	for order in [[0,"ward"],[0,"upgrade"],[1,"heal"],[2,"supply"],[2,"upgrade"]]:
		_check(Works.apply(state,order[0],order[1]).ok,"unlock through ordinary construction")
	return state

func _technology() -> void:
	var blank := {"ever":false,"fast":false,"relay":false}
	var active := {"ever":true,"fast":true,"relay":true}
	var state := Works.fresh(10)
	_check(Works.tech(state) == blank, "unbuilt")
	state.stock = 36
	for order in [[0,"ward"],[1,"ward"],[2,"heal"],[3,"supply"],[4,"supply"]]:
		_check(Works.apply(state,order[0],order[1]).ok,"separate first grades")
	_check(Works.tech(state)==blank, "two low grades cannot stand in for a higher grade")
	_check(Works.apply(state,3,"upgrade").ok and
			Works.tech(state)=={"ever":false,"fast":true,"relay":false},"fast alone")
	_check(Works.apply(state,0,"upgrade").ok and Works.tech(state)==active, "two links unlock relay")
	_check(Works.apply(state,3,"undo").ok and
			Works.tech(state)=={"ever":true,"fast":false,"relay":false},"rollback leaves ever only")
	_check(Works.apply(state,0,"undo").ok and Works.tech(state)==blank, "undo to no links")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_linked()))
	_check(Works.tech(saved)==active, "tech derived after readback")
	_check(Works.apply(saved,1,"undo").ok and
			Works.tech(saved)=={"ever":false,"fast":true,"relay":false},"loss of prerequisite")

func _mesh(plot: Dictionary,key: String) -> void:
	var item := Works.model(plot) as MeshInstance3D
	if not _check(item != null and item.mesh != null and item.mesh.get_surface_count()==1,"one surface "+key): return
	var other := Works.model(plot) as MeshInstance3D
	_check(item != other and item.mesh == other.mesh,"shared geometry "+key)
	var bounds := item.mesh.get_aabb()
	_check(is_zero_approx(bounds.position.y) and (plot.is_empty() or (bounds.end.y>=30. and bounds.end.y<=46.)), "ground and height "+key)
	var arrays := item.mesh.surface_get_arrays(0)
	var radius := 0.
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		radius = maxf(radius,Vector2(v.x,v.z).length())
	var tris := int(arrays[Mesh.ARRAY_INDEX].size()/3)
	_check(radius<=15. and tris>0 and tris<2000,"bounded footprint and triangles "+key)
	geometry[key] = {"height":bounds.end.y,"radius":radius,"triangles":tris}
	item.free()
	other.free()

func _open(state: Dictionary,discount := 0) -> Control:
	var panel := Picker.new()
	root.add_child(panel)
	panel.open(null,state,0,discount,func(key: String):actions.append(key),func():actions.append("close"))
	await process_frame
	await process_frame
	return panel

func _click(panel: Control,key: String) -> void:
	var b := panel.find_child("Works_"+key,true,false) as Button
	if not _check(is_instance_valid(b) and not b.disabled,"enabled "+key): return
	var pt := b.get_global_transform_with_canvas()*(b.size*.5)
	var motion := InputEventMouseMotion.new()
	motion.position = pt
	root.push_input(motion,true)
	await process_frame
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = pt
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)
		await process_frame

func _capture(key: String) -> void:
	if not graphics: return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_jpg(output.path_join(key+".jpg"),.94)==OK,"screenshot "+key)

func _buttons() -> void:
	for kind: String in Works.BRANCHES:
		var state := Works.fresh(10)
		var panel := await _open(state)
		var n := actions.size()
		if kind=="ward":
			await _capture("build")
			await _click(panel,"tech")
			_check(actions.size()==n and not panel.find_child("Works_ward",true,false).is_visible_in_tree(),
				"read-only research tab")
			await _capture("tech-locked")
			await _click(panel,"build")
		await _click(panel,kind)
		await _click(panel,kind)
		_check(actions.size()==n+1 and actions.back()==kind and state.stock==6,"one intent, owner still holds stock "+kind)
		panel.free()
	var built := Works.fresh(10)
	Works.apply(built,0,"heal")
	var panel := await _open(built)
	_check(panel.find_child("Works_upgrade",true,false).disabled,"insufficient funds disabled")
	await _click(panel,"undo")
	_check(actions.back()=="undo","refund callback")
	panel.free()
	root.size = Vector2i(960,540)
	panel = await _open(built,1)
	await _capture("upgrade")
	await _click(panel,"upgrade")
	_check(actions.back()=="upgrade","upgrade callback")
	panel.free()
	built.stock = 20
	Works.apply(built,0,"upgrade")
	Works.apply(built,0,"upgrade")
	panel = await _open(built)
	_check(panel.find_child("Works_upgrade",true,false).disabled,"maximum level disabled")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc,true)
	await process_frame
	_check(actions.back()=="close","keyboard closes")
	panel.free()
	var full := _linked()
	var snapshot := JSON.stringify(full)
	var count := actions.size()
	panel = await _open(full,1)
	await _click(panel,"tech")
	await _capture("tech-active")
	await _click(panel,"close")
	_check(actions.size()==count+1 and actions.back()=="close" and JSON.stringify(full)==snapshot,
		"research view never spends stock or changes a plot")
	panel.free()

# A visual reference of all branches and all grades from the runtime meshes.
func _models() -> void:
	root.size = Vector2i(1120,630)
	var studio := Node3D.new()
	root.add_child(studio)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 165.
	camera.position = Vector3(0,62,116)
	var light := Environment.new()
	light.background_mode = Environment.BG_COLOR
	light.background_color = Color("d5e5de")
	light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	light.ambient_light_color = Color("eefaff")
	light.ambient_light_energy = .58
	camera.environment = light
	studio.add_child(camera)
	camera.look_at(Vector3(0,18,0),Vector3.UP)
	camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-47,-32,0)
	sun.light_energy = .86
	studio.add_child(sun)
	for column in 3:
		for row in 3:
			var model := Works.model({"kind":Works.BRANCHES[column],"level":row+1})
			model.position = camera.basis.y*(1-row)*55. + Vector3.RIGHT*(column-1)*79.
			model.rotation_degrees.y = -25.
			studio.add_child(model)
	await process_frame
	await process_frame
	await _capture("models")
	studio.free()
