extends SceneTree
## CPU-only 3D presentation benchmark. No account, battle or native process.
const VIEW := preload("res://scripts/world3d/world3d_view.gd")
const SCENERY := "res://data/island-sandbox-scenery.json"
const IDS := ["MCP-011", "MCP-034", "MCP-006", "MCP-022", "MCP-052"]
const COUNT := 80
const SAMPLES := 300
const STEP := 1.0 / 24.0
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	OS.set_environment("CAS_VISUAL_QUALITY", "balanced")
	var world := VIEW.new()
	root.add_child(world)
	world.set_process(false)
	world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scenery: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCENERY))
	world.observe(scenery, true)
	_check(world.surface.has_grid, "Expected the compact island scenery")
	for resting: int in [0, 40, 80]:
		_check(_measure(world, scenery, resting), "Timing run completed")
	_check(_transitions(world, scenery), "Transition checks completed")
	world.free()
	print("POSE_BENCH ", checks, " checks / ", failures, " failures")
	quit(1 if failures else 0)

func _batch(scenery: Dictionary, resting: int) -> Dictionary:
	var data := scenery.duplicate()
	data.entities = []
	data.corpses = []
	for index: int in COUNT:
		var row := {"id":index + 1, "unit_id":IDS[index % IDS.size()], "side":"allies",
			"visible":true, "x":440.0 + (index % 10) * 4, "y":440.0 + floorf(index / 10.0) * 4,
			"hp":0.0 if index < resting else 1.0, "max_hp":1.0, "phase":"active"}
		if index < resting:
			data.corpses.append(row)
		else:
			data.entities.append(row)
	return data

func _appearance(record: Dictionary) -> Array:
	var image: Sprite3D = record.fallen if record.state == "defeated" else record.sprite
	return [record.node.position, record.state, image.texture.resource_path, image.visible,
		image.region_rect, image.pixel_size, image.flip_h, image.offset, image.position, image.scale]

func _summary(times: Array[int]) -> Array:
	times.sort()
	return [times[floori(times.size() * .5)], times[ceili(times.size() * .95) - 1]]

func _measure(world: VIEW, scenery: Dictionary, resting: int) -> bool:
	var data := _batch(scenery, resting)
	var pose_us: Array[int] = []
	var observe_us: Array[int] = []
	var trace: Array = []
	var original := hash([data.entities, data.corpses])
	for tick: int in range(-30, SAMPLES):
		if tick % 3 == 0:
			data.tick = float(tick + 30) * STEP
			var start := Time.get_ticks_usec()
			world.observe(data, true)
			if tick >= 0:
				observe_us.append(Time.get_ticks_usec() - start)
		var start := Time.get_ticks_usec()
		world._process(STEP)
		if tick >= 0:
			pose_us.append(Time.get_ticks_usec() - start)
		if tick >= 0 and tick % 50 == 0:
			for record: Dictionary in world.actors.values():
				trace.append(_appearance(record))
	_check(world.actors.size() == COUNT, "All staged bodies remain in the scene")
	_check(original == hash([data.entities, data.corpses]), "Observation rows stay read-only")
	_check(trace.size() == COUNT * 6, "Expected all six appearance samples")
	print("POSE_BENCH resting=", resting, " p50/p95 us process=", _summary(pose_us),
		" observe=", _summary(observe_us), " trace=", str(trace).sha256_text())
	return true

func _transitions(world: VIEW, scenery: Dictionary) -> bool:
	var data := _batch(scenery, COUNT)
	world.observe(data, true)
	var first: Dictionary = world.actors["entity:1"]
	var before := _appearance(first)
	var cached: Dictionary = first.fallen_key
	world._process(STEP)
	_check(before == _appearance(first), "Static pose remains stable")
	_check(is_same(cached, first.fallen_key), "Unchanged pose reuses its cached data")
	data.corpses[0].unit_id = "missing-test-identity"
	world.observe(data, true)
	_check(not first.sprite.visible and not first.fallen.visible, "Unknown identity cannot inherit the previous art")
	data.corpses[0].unit_id = "MCP-034"
	world.observe(data, true)
	_check(first.fallen.visible and before != _appearance(first), "Changing identity refreshes the image")
	var old_anchor: Vector3 = first.node.position
	data.corpses[0].x += 12.0
	data.tick = .125
	world.observe(data, true)
	world._process(STEP)
	_check(first.node.position != old_anchor, "Ground interpolation is preserved")
	_check(first.fallen_key.at == first.node.position, "Pose is sampled at the interpolated position")
	world.set_view_mode("sea")
	var at_sea := _appearance(first)
	_check(first.fallen_key.basis == world.camera.global_basis and first.fallen_key.view == "sea", "Camera change refreshes placement")
	world._process(STEP)
	_check(first.node.position != at_sea[0], "Interpolation survives a camera change")
	world.set_view_mode("land")
	_check(first.fallen_key.basis == world.camera.global_basis and first.fallen_key.view == "land", "Land view restores placement")
	var row: Dictionary = data.corpses.pop_front()
	row.hp = 1.0
	data.entities.append(row)
	world.observe(data, true)
	_check(first.sprite.visible and not first.fallen.visible, "Returning body switches back to live art")
	data.entities.clear()
	row.hp = 0.0
	data.corpses.append(row)
	world.observe(data, true)
	_check(not first.sprite.visible and first.fallen.visible, "Reused pose becomes visible again")
	data.tick = 0.0
	data.corpses.clear()
	world.observe(data, false)
	_check(world.actors.is_empty(), "Replay rewind discards stale visuals")
	return true
