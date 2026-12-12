extends SceneTree
## Exercise only the read-only catalogue, the picker and a separate miniature scene.
const Roster = preload("res://scripts/forks/roster.gd")
const Actor = preload("res://scripts/forks/actor.gd")
const Picker = preload("res://scripts/forks/picker.gd")
const Archive = preload("res://scripts/home_tactical_archive.gd")
var checks := 0
var failures := []
var output := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(pass_test: bool, note: String) -> void:
	checks += 1
	if not pass_test:
		failures.append(note)
		push_error(note)

func _frames(count := 3) -> void:
	for i: int in count: await process_frame

func _capture(key: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_jpg(output + key + ".jpg", .9) == OK, "GPU capture " + key)

func _click(panel: Control, key: String) -> void:
	var button: Control = panel.find_child(key, true, false)
	_check(button != null and button.is_visible_in_tree(), "visible " + key)
	if button == null: return
	var pos := button.get_global_transform_with_canvas() * (button.size / 2)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await _frames(2)

func _run() -> void:
	output = OS.get_environment("TEMP").path_join("forks-crew-%d/" % OS.get_process_id())
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(output)
		root.position = Vector2i(5200, 5200)
	root.content_scale_size = Vector2i(1600, 900)
	root.size = Vector2i(1280, 720)
	var snapshot := Archive.data()
	var rows := Roster.rows()
	var source := {}
	for row: Dictionary in snapshot.rows + snapshot.frontline_rows: source[row.id] = row
	var ids := {}
	var models := {}
	var duties := {}
	var animated := 0
	var stands := 0
	var published := 0
	_check(source.size() == 88 and rows.size() == source.size(), "both catalogue tabs represented")
	var sample := Actor.new()
	root.add_child(sample)
	for row: Dictionary in rows:
		var raw: Dictionary = source[row.id]
		_check(not ids.has(row.id) and row.name == raw.name and row.designation == raw.designation, "identity " + row.id)
		ids[row.id] = true
		_check(row.is_released == raw.get("is_released", false) and (row.is_released or row.status == "体验借用"), "publishing boundary " + row.id)
		_check(row.role in ["aid", "builder", "courier", "guard"] and row.specialty.contains(Roster.PERKS[row.role]), "duty " + row.id)
		duties[row.role] = duties.get(row.role, 0) + 1
		sample.setup(row)
		sample.animate(.18, true, true)
		var chassis: MeshInstance3D = sample.get_node("Vehicle/Chassis")
		_check(chassis.mesh.get_surface_count() == 1 and sample.halo.visible and sample.puffs[0].visible, "model and movement " + row.id)
		if row.animated:
			animated += 1
			var first: String = sample.frame_key
			sample.animate(.28, true, true)
			_check(sample.crew.texture != null and sample.frame_key != first and sample.identity == row.id, "own walking cycle " + row.id)
		elif not row.standee.is_empty():
			stands += 1
			_check(sample.crew != null and sample.crew.texture.resource_path == row.standee, "own standee " + row.id)
		else:
			_check(sample.get_node("Callsign").text == row.name, "no substitute " + row.id)
		if row.is_released: published += 1
		sample.animate(.1, false, false)
		_check(not sample.halo.visible and not sample.puffs[0].visible, "rests cleanly " + row.id)
		if row.animated: models[row.vehicle] = row
		await process_frame
	sample.queue_free()
	_check(models.size() == 8 and published == 27, "eight models with approved crew")
	print("CREW ", duties, " published ", published, " animated ", animated, " standees ", stands)
	await _picker(ids)
	await _gallery(models.values())
	print("FORKS_CREW ", checks, " checks ", failures.size(), " failures ", failures, " ", output)
	quit(0 if failures.is_empty() else 1)

func _picker(ids: Dictionary) -> void:
	var layer := Control.new()
	root.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picker := Picker.new()
	layer.add_child(picker)
	var selected := ["MCP-034", "MCP-001"]
	var log := []
	var accept := func(value): log.append(value)
	var cancel := func(): log.append("cancel")
	picker.open(null, selected, accept, cancel)
	await _frames(8)
	await _capture("entry-1280")
	var encountered := {}
	for page: int in 10:
		for card: Control in picker._results.get_children():
			if not card is Button: continue
			var id := str(card.name).trim_prefix("Pick_")
			encountered[id] = true
			_check(picker._results.get_global_rect().encloses(card.get_global_rect()), "card fits " + id)
		if page < 9: await _click(picker, "Next")
	_check(encountered.size() == ids.size() and encountered.keys().all(func(id):return ids.has(id)), "all entries selectable across ten pages")
	root.size = Vector2i(960, 540)
	await _frames()
	await _click(picker, "Pick_MCP-429")
	await _click(picker, "Filter_builder")
	await _click(picker, "Pick_MCP-022")
	_check(picker._chosen == ["MCP-429", "MCP-022"], "replace across pages and filters")
	await _click(picker, "Filter_all")
	await _click(picker, "Search")
	for ch in "429":
		var key := InputEventKey.new()
		key.keycode = ch.unicode_at(0)
		key.unicode = ch.unicode_at(0)
		key.pressed = true
		root.push_input(key)
		key.pressed = false
		root.push_input(key)
		await _frames(2)
	_check(picker._results.get_child_count() == 1, "numeric search")
	await _click(picker, "Pick_MCP-429")
	_check(picker._chosen == ["MCP-429", "MCP-022"], "a selected person cannot fill both seats")
	picker._query.clear()
	picker._query.text_changed.emit("")
	await _click(picker, "Filter_guard")
	await _capture("filtered-960")
	await _click(picker, "Confirm")
	_check(log.size() == 1 and log[0] == picker._chosen and picker.get_parent() == layer and selected == ["MCP-034","MCP-001"], "owner receives pair without mutation or modal replacement")
	picker.queue_free()
	await _frames()
	picker = Picker.new()
	layer.add_child(picker)
	picker.open(null, selected, accept, cancel)
	await _frames()
	await _click(picker, "Back")
	_check(log.size() == 2 and log.back() == "cancel", "cancel never submits a pair")
	layer.queue_free()
	await _frames()

func _gallery(rows: Array) -> void:
	root.size = Vector2i(1280, 720)
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.size = 117.
	lens.position = Vector3(0, 110, 111)
	lens.look_at(Vector3(0, 5, 0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.5
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30,155,0)
	fill.light_energy = .92
	root.add_child(fill)
	var actors := []
	for i: int in rows.size():
		var actor := Actor.new()
		root.add_child(actor)
		actor.position = Vector3((i % 4) * 49. - 79., 0, -36. + floori(i / 4.) * 72.)
		actor.rotation.y = 2.46
		actor.setup(rows[i])
		actors.append(actor)
	for i: int in 10:
		for actor in actors: actor.animate(.04, true, true)
		await process_frame
	await _capture("vehicles")
