extends SceneTree
## Full chapter scene, without booting an account or a simulation.
const WHARF := preload("res://scripts/harbor/wharf_props.gd")
const SCENE := preload("res://scenes/first_five/harbor_landmarks.tscn")
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(pass_test: bool, label: String) -> void:
	checks += 1
	if not pass_test:
		failures += 1
		push_error(label)

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1600, 900)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)
	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	viewport.add_child(ambient)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-47, -31, 0)
	sun.shadow_enabled = true
	viewport.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 24.5
	viewport.add_child(camera)
	camera.position = Vector3(21, 19, -27)
	camera.look_at(Vector3(0, 2.6, 1.5))
	camera.current = true
	var harbor = SCENE.instantiate()
	viewport.add_child(harbor)
	harbor.configure(1)
	var set_node := harbor.get_node("ChapterWaterfront/PortSet") as Node3D
	var wharf := set_node.get_node_or_null("PostalWharf") as Node3D
	_check(wharf != null and wharf.get_child_count() == 6, "First chapter contains six postal props")
	if failures:
		quit(1)
		return
	_check(WHARF.populate(set_node, 1) == wharf, "Re-entry avoids duplicate props")
	_check(WHARF.place(wharf, "missing", Vector3.ZERO) == null, "Unknown ID rejected")
	_check(wharf.find_children("*", "CollisionObject3D", true, false).is_empty(), "No physics objects")
	var triangles := 0
	var surfaces := 0
	for key: String in WHARF.LAYOUT:
		var item := wharf.get_node(key) as Node3D
		_check(item.position == WHARF.LAYOUT[key], "Placement of " + key)
		var meshes := item.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.size() == 1, "One mesh per item " + key)
		var node := meshes[0] as MeshInstance3D
		var bounds := node.get_aabb()
		_check(bounds.size.y >= .75 and bounds.size.y < 3.2, "Metre scale of " + key)
		_check(absf(bounds.position.y) < .01 if item.position.y > 0.0 else bounds.position.y < 0.0, "Pivot of " + key)
		for k: int in node.mesh.get_surface_count():
			surfaces += 1
			_check(node.get_active_material(k) is ShaderMaterial, "Shared harbor finish on " + key)
			triangles += floori(node.mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX].size() / 3.0)
	_check(triangles > 0 and triangles < 8000 and surfaces <= 48, "Mesh budget")
	if DisplayServer.get_name() != "headless":
		var folder := ProjectSettings.globalize_path("res://../output/return-wharf-20261212/")
		DirAccess.make_dir_recursive_absolute(folder)
		for shot: String in ["chapter-1", "detail"]:
			if shot == "detail":
				camera.size = 8.7
				camera.position = Vector3(13, 7.8, -11)
				camera.look_at(Vector3(6.8, 1.0, -.54))
			for i: int in 8:
				await RenderingServer.frame_post_draw
			_check(viewport.get_texture().get_image().save_png(folder+shot+".png") == OK, "Capture " + shot)
	harbor.configure(2)
	_check(not harbor.has_node("ChapterWaterfront/PortSet/PostalWharf"), "No leaking across chapters")
	viewport.queue_free()
	await process_frame
	await process_frame
	print("WHARF ", checks, " checks / ", failures, " failures, ", triangles, " triangles / ", surfaces, " surfaces")
	quit(1 if failures else 0)
