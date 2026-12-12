extends SceneTree
## Exercise the real page controls on a disposable normal profile. No time
## travel or direct receipt injection is used in the transport leg.
const Boot = preload("res://scenes/boot.tscn")
const Port = preload("res://scripts/first_five_port_economy.gd")
var app
var output: String
var failures: Array[String] = []
var checks := 0
var arrived := false
var finished := false

func _initialize() -> void:
	run.call_deferred()
	watchdog()

func watchdog() -> void:
	await create_timer(120).timeout
	if not finished:
		push_error("Port page review timed out")
		quit(2)

func check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)
	return value

func frames(count: int = 4) -> void:
	for _index in count:
		await process_frame

func click(control: Control) -> void:
	if not check(control != null, "visible requested control"):
		return
	var ancestor := control.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(control)
		ancestor = ancestor.get_parent()
	await frames()
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * .5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)
		await frames()
	await create_timer(.12).timeout

func capture(filename: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output + filename)

func find_button(holder: Node, label: String) -> Button:
	for node in holder.find_children("*", "Button", true, false):
		if node.text == label and node.is_visible_in_tree():
			return node
	return null

func action(view, id: String) -> Button:
	var entry: Dictionary = view.action_views.get(id, {})
	return entry.get("button")

func run() -> void:
	output = ProjectSettings.globalize_path("res://../artifacts/first-five-ui/ui-%d/" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	var original := FileAccess.get_sha256("user://cas_port_v1.json")
	var original_backup := FileAccess.get_sha256("user://cas_port_v1.json.bak")
	root.content_scale_size = Vector2i(1600, 900)
	root.size = Vector2i(1280, 720)
	if DisplayServer.get_name() != "headless":
		root.position = Vector2i(5000, 5000)
	var boot = Boot.instantiate()
	boot.profile_override = output + "ordinary.json"
	boot.immersive_fullscreen = false
	var ready: Array = []
	boot.boot_completed.connect(func(result): ready.append(result))
	root.add_child(boot)
	while ready.is_empty():
		await process_frame
	if not check(bool(ready[0].get("ok", false)), "normal boot with test profile"):
		await finish(original, original_backup)
		return
	app = boot.app
	app.page_motion = false
	app.immersive_fullscreen = false
	if app.screen != "harbor":
		await click(find_button(app.page, "母港"))
		await app.wait_for_page("harbor")
	if not check(app.screen == "harbor", "ordinary harbor entry"):
		await finish(original, original_backup)
		return
	await click(app.page.get_node_or_null("FirstFivePortEntry"))
	await app.wait_for_page("first_five_port")
	var view = app.page.get_node_or_null("FirstFivePort")
	if not check(view != null and app.screen == "first_five_port", "port opens from actual harbor UI"):
		await finish(original, original_backup)
		return
	check(is_instance_valid(view.model) and view.model.get_child_count() > 0, "imported harbor scene renders in real page")
	check(app.audio.current_music_path.ends_with("home.ogg"), "original home music selected")
	check(app.audio._ambience_kind == "calm", "calm harbor ambience selected")
	await capture("01-port-overview.png")
	var service = Port.new(app.economy)
	var before: Dictionary = service.overview().balances
	await click(action(view, "charter"))
	var charter: Dictionary = service.overview().get("charter", {})
	check(not charter.is_empty() and int(charter.get("hull", 0)) == 100, "transport charter recorded")
	await click(action(view, "sail/post"))
	var working: Dictionary = service.overview()
	check(not working.charter.get("voyage", {}).is_empty(), "real departure reserves a trip")
	check(int(working.balances.building_material) == int(before.building_material), "no advance delivery")
	await capture("02-transport-in-progress.png")
	var deadline := Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		var deliver := action(view, "deliver")
		if is_instance_valid(deliver) and not deliver.disabled:
			arrived = true
			break
		await create_timer(.3).timeout
	if check(arrived, "ordinary timer enables contract receipt on arrival"):
		await click(action(view, "deliver"))
		var after: Dictionary = service.overview()
		check(int(after.balances.building_material) == int(before.building_material) + 6, "mail delivery adds six building materials")
		check(int(after.deliveries) == 1 and int(after.charter.hull) < 100, "delivery receipt and wear saved")
		await capture("03-delivery-receipt.png")
		await click(action(view, "repair"))
		check(int(service.overview().charter.get("hull", 0)) == 100, "repair restores charter hull")
		await click(action(view, "return"))
		check(service.overview().charter.is_empty(), "returned boat released from account")
		await capture("04-port-returned.png")
	var kit := action(view, "building_supplies")
	if check(is_instance_valid(kit), "construction material conversion offered"):
		var old_scrap: int = int(app.home.state().resources.get("scrap", 0))
		await click(kit)
		check(int(app.home.state().resources.get("scrap", 0)) > old_scrap, "port feeds the existing home construction ledger")
	var recruit: Button = view.tabs.get_node_or_null("Tab_recruit")
	await click(recruit)
	check(action(view, "draw/tactical") != null, "newcomer recruitment tab accessible")
	await capture("05-recruit-tab.png")
	await click(view.tabs.get_node_or_null("Tab_research"))
	var research_button := action(view, "research/build/ur")
	if check(research_button != null and not research_button.disabled, "long-term research tab offers a real installation"):
		var cost_before: int = int(service.overview().balances.building_material)
		await click(research_button)
		check(int(service.overview().balances.building_material) == cost_before - 120, "research installation spends its published material cost")
		check(service.overview().orders.any(func(row):return str(row.title).contains("UR")), "research installation becomes a persisted work order")
	await capture("05b-research-tab.png")
	await click(find_button(view, "继续剧情"))
	await app.wait_for_page("canon_catalog")
	check(app.screen == "canon_catalog", "port rejoins the main chapter catalogue")
	await capture("06-chapter-catalog.png")
	await finish(original, original_backup)

func finish(original: String, original_backup: String) -> void:
	check(FileAccess.get_sha256("user://cas_port_v1.json") == original, "formal profile unchanged")
	check(FileAccess.get_sha256("user://cas_port_v1.json.bak") == original_backup, "formal backup unchanged")
	var receipt := FileAccess.open(output + "receipt.json", FileAccess.WRITE)
	receipt.store_string(JSON.stringify({"checks":checks,"failures":failures,"real_arrival":arrived}, "\t"))
	receipt.close()
	print("First five port UI: ", checks, " checks; failures=", failures)
	finished = true
	if app != null and app.audio != null:
		app.audio.shutdown()
	quit(0 if failures.is_empty() else 1)
