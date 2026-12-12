extends "res://tests/first_five_port_ui_review.gd"
## Real boot, pointer events and both native combat sessions. All writes are disposable.
func route(expected: String) -> bool:
	var reached: bool = await app.wait_for_page(expected)
	await frames(8)
	if not reached:
		print("unexpected route ", app.screen)
	return check(reached, "route " + expected)

func run() -> void:
	output = ProjectSettings.globalize_path("res://../artifacts/dual-command/%d/" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	var original := FileAccess.get_sha256("user://cas_port_v1.json")
	var backup := FileAccess.get_sha256("user://cas_port_v1.json.bak")
	root.content_scale_size = Vector2i(1600, 900)
	root.size = Vector2i(1280, 720)
	if DisplayServer.get_name() != "headless":
		root.position = Vector2i(5100, 5100)
	var boot := Boot.instantiate()
	boot.profile_override = output + "test-only.json"
	boot.immersive_fullscreen = false
	var ready: Array = []
	boot.boot_completed.connect(func(result): ready.append(result))
	root.add_child(boot)
	while ready.is_empty():
		await process_frame
	if not check(ready[0].ok, "ordinary profile"):
		quit(1)
		return
	app = boot.app
	app.page_motion = false
	app.immersive_fullscreen = false
	app.go_home()
	if await route("harbor"):
		await exercise()
	check(finished, "test reached final resume and save")
	check(FileAccess.get_sha256("user://cas_port_v1.json") == original, "personal account preserved")
	check(FileAccess.get_sha256("user://cas_port_v1.json.bak") == backup, "personal backup preserved")
	var result := {"checks": checks, "failures": failures}
	var file := FileAccess.open(output + "result.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "  "))
	file.close()
	print("DUAL COMMAND ", output, " ", result)
	app.audio.shutdown()
	app.core.close()
	boot.queue_free()
	await frames(6)
	finished = true
	quit(0 if failures.is_empty() else 1)

func exercise() -> void:
	for size: Vector2i in [Vector2i(960,540), Vector2i(1280,720), Vector2i(1920,1080)]:
		root.size = size
		await frames(5)
		var land: Button = app.page.get_node("LandQuickStart")
		var sea: Button = app.page.get_node("FleetQuickStart")
		var sail: Button = app.page.get_node("Harbor/Sail")
		check(not land.get_global_rect().intersects(sea.get_global_rect()), "separate choices")
		check(not sea.get_global_rect().intersects(sail.get_global_rect()), "regular sortie reachable")
		check(land.size.y * size.y / 900.0 >= 44, "min touch target")
		await capture("harbor-%d.png" % size.x)
	root.size = Vector2i(1280, 720)
	await frames()
	await click(app.page.get_node("Harbor/Sail"))
	if not await route("modes"): return
	await capture("sortie.png")
	for name in ["LandTraining", "FleetTraining", "VehicleTraining", "FleetLessons", "Mode_canon_catalog", "Mode_expedition", "Mode_campaign", "IslandRoute", "FleetArena"]:
		check(app.page.has_node(name), name)
	await click(app.page.get_node("VehicleTraining"))
	if not await route("battle"): return
	check(app.home_exercise_session.active and app.battle_controller.primary_map == "land", "vehicle session opens on land")
	check(app.core.view.has("littoral") and app.economy.state.active_run.is_empty(), "real loan session")
	await capture("vehicle.png")
	app.close_home_exercise()
	if not await route("modes"): return
	app.go_home()
	if not await route("harbor"): return
	await click(app.page.get_node("FirstFivePortEntry"))
	if not await route("first_five_port"): return
	var desk = app.page.get_node("FirstFivePort")
	var old := JSON.stringify(app.economy.state)
	var line_id: int = desk.orders.get_child(0).get_instance_id()
	desk._refresh_orders()
	check(line_id == desk.orders.get_child(0).get_instance_id(), "order label is reused")
	await capture("port.png")
	await click(desk.find_child("PortGuide", true, false))
	check(desk.tutorial.visible and desk.tutorial.index == 0, "opens read-only guide")
	await capture("guide.png")
	for i in range(1, 5):
		await click(desk.tutorial.next)
		check(desk.tutorial.index == i, "single step")
	await click(desk.tutorial.next)
	check(not desk.tutorial.visible, "guide closes")
	await click(desk.locate)
	check(desk.action_views.charter.button.has_focus(), "jump targets real action")
	check(JSON.stringify(app.economy.state) == old, "reading guide and locating do not spend or alter progress")
	await click(desk.find_child("BackToHarbor", true, false))
	if not await route("harbor"): return
	await click(app.page.get_node("FleetQuickStart"))
	if not await route("battle"): return
	check(app.run.mode == "training" and app.run.context.id == "day", "same academy course")
	check(not app.core.view.has("littoral"), "fleet controller")
	await capture("sea.png")
	app.save_leave()
	if not await route("harbor"): return
	var voyage: Dictionary = app.economy.state.active_run.duplicate(true)
	check(not voyage.is_empty() and not app.page.has_node("FleetQuickStart"), "active voyage protected")
	await click(app.page.get_node("LandQuickStart"))
	if not await route("battle"): return
	check(app.home_exercise_session.active and app.battle_controller.primary_map == "land", "landing in real land view")
	await capture("land.png")
	app.close_home_exercise()
	if not await route("harbor"): return
	if not await route("harbor"): return
	check(app.economy.state.active_run == voyage, "land review did not replace saved fleet")
	await click(app.page.get_node("Harbor/Sail"))
	if not await route("battle"): return
	check(app.run.mode == "training" and app.run.context.id == "day", "fleet resumes")
	app.save_leave()
	finished = await route("harbor")
