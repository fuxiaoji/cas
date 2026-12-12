extends SceneTree
## Offline only. No importer settings, source geometry or campaign files are changed.
const DEST := "res://art/island-studies/"

func _initialize() -> void:
	var staging := OS.get_environment("CAS_ART_STAGE")
	if staging.is_empty():
		staging = OS.get_temp_dir().path_join("cas-island-studies")
	var source := GLTFDocument.new()
	var state := GLTFState.new()
	if source.append_from_file(staging.path_join("islands.glb"), state) != OK:
		push_error("Run the Blender builder before baking")
		quit(1)
		return
	var scene := source.generate_scene(state)
	var error := _bake(scene, staging)
	scene.free()
	quit(error)

func _bake(scene: Node, staging: String) -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	var models := scene.find_children("*", "MeshInstance3D", true, false)
	if models.size() != 24:
		push_error("Wrong mesh count %d" % models.size())
		return 1
	var total := 0
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.94
	for part: MeshInstance3D in models:
		var mesh := part.mesh as ArrayMesh
		if mesh == null or mesh.get_surface_count() != 1 or not part.transform.is_equal_approx(Transform3D.IDENTITY):
			push_error("Model origin or surface count changed " + part.name)
			return 1
		var arrays := mesh.surface_get_arrays(0)
		if arrays[Mesh.ARRAY_COLOR] == null or mesh.get_aabb().size.y < 0.5:
			push_error("Missing vertex paint or degenerate geometry " + part.name)
			return 1
		# Strip all import metadata and embedded paths. One static, opaque surface.
		var baked := ArrayMesh.new()
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		baked.surface_set_material(0, material)
		total += int(baked.get_faces().size() / 3.0)
		if ResourceSaver.save(baked, DEST + str(part.name) + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			return 1
		if str(part.name).ends_with("_landmark") and not "--kit" in OS.get_cmdline_user_args():
			var key := str(part.name).trim_suffix("_landmark")
			var art := Image.load_from_file(staging.path_join(key + ".png"))
			if art == null or art.get_size() != Vector2i(792, 372):
				push_error("Missing atlas render " + key)
				return 1
			art.convert(Image.FORMAT_RGB8)
			art.generate_mipmaps()
			if ResourceSaver.save(ImageTexture.create_from_image(art), DEST + key + "_chart.res", ResourceSaver.FLAG_COMPRESS) != OK:
				return 1
	print("ISLAND STUDIES BAKE ", models.size(), " meshes · ", total, " triangles")
	return 0
