extends SceneTree

const Main = preload("res://scenes/main.tscn")
const Economy = preload("res://scripts/economy.gd")
const Archive = preload("res://scripts/home_tactical_archive.gd")
const Trial = preload("res://scripts/tactical_board_trial.gd")
const TransitionSettle = preload("res://tests/transition_settle.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(1600, 900)
	root.content_scale_size = Vector2i(1600, 900)
	var account := "user://tests/capital-frontline-%d.json" % OS.get_process_id()
	var app = Main.instantiate()
	app.boot_to_title = false
	app.immersive_fullscreen = false
	app.economy = Economy.new(account)
	root.add_child(app)
	await process_frame
	app.show_page("canon_catalog")
	await TransitionSettle.wait_for_route(self, app)
	var entry := app.page.find_child("CapitalFrontlineEntry", true, false) as Button
	check(entry != null, "Canon chapter catalog has the capital practice button")
	if entry == null:
		quit(1)
		return
	entry.pressed.emit()
	await TransitionSettle.wait_for_route(self, app)
	var scene: Control = app.page.get_node_or_null("CapitalFrontlineTrial")
	check(scene != null and app.screen == "capital_frontline", "Catalog opens the native practice scene")
	if scene == null:
		quit(1)
		return
	var state := JSON.stringify(app.economy.state)
	var ids := {}
	var available_sd := 0
	for unit: Dictionary in scene.identities:
		ids[unit.id] = unit.name
		check(unit.name == unit.designation and ResourceLoader.exists(unit.portrait), "Named formation and own portrait " + str(unit.id))
		var texture := load(unit.sd) as Texture2D if ResourceLoader.exists(unit.sd) else null
		if texture != null:
			available_sd += 1
		check(texture != null and texture.get_size() == Vector2(362, 362), "Static SD texture " + str(unit.id))
	check(ids.size() == 28 and not ids.has("MCP-405") and not ids.has("MCP-337"), "All 28 new formations appear once")
	var echelons := {}
	for designation: String in ids.values():
		var echelon := designation.right(1)
		echelons[echelon] = int(echelons.get(echelon, 0)) + 1
	check(echelons == {"师": 5, "旅": 8, "团": 13, "营": 2}, "The game shows the revised formation levels")
	check(ids.get("MCP-407") == "第407独立重型坦克营" and ids.get("MCP-416") == "第416山地特战营", "The only battalions are specialized units")
	check(scene.pickers[0].item_count == 28 and scene.pickers[1].item_count == 28, "Both sides can select every formation")
	check(str(scene.layout_path) == Trial.FRONTLINE_SAVE_PATH, "Practice board uses its own layout path")
	for side: int in range(2):
		for id: String in scene.roster[side]:
			check(scene.frontline_units[id].side == ("allies" if side == 0 else "hardline"), "Initial teams follow story sides")
	scene._clear_rosters()
	scene.pickers[0].select(0)
	scene.pickers[1].select(27)
	for picker: OptionButton in scene.pickers:
		picker.item_selected.emit(picker.selected)
	for button: Button in scene.add_buttons:
		button.pressed.emit()
	check(scene.roster == [["MCP-401"], ["MCP-429"]], "UI adds the first and last formations to opposing teams")
	scene.advance_button.pressed.emit()
	check(scene.started and scene.turn == 1 and scene.tokens.size() == 2, "Native single-step starts the selected teams")
	for id: String in ["MCP-401", "MCP-429"]:
		check(scene.token_art.has(id), "Board paints the selected formation's own SD " + id)
	for i: int in range(Trial.MAX_TURNS):
		if scene.finished:
			break
		scene.advance_button.pressed.emit()
	check(scene.finished and scene.totals[0].attempts > 0 and scene.totals[1].attempts > 0, "Both teams settle through a completed match")
	check(JSON.stringify(app.economy.state) == state, "The practice match makes no changes to the game account")
	var shot := OS.get_environment("CAS_CAPITAL_FRONTLINE_SCREENSHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		scene._reset()
		scene.roster = [["MCP-401", "MCP-402", "MCP-404"], ["MCP-403", "MCP-414", "MCP-416"]]
		scene.pickers[1].select(2)
		scene.pickers[1].item_selected.emit(2)
		scene.advance_button.pressed.emit()
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(shot) == OK, "Native board screenshot")
	var leave := scene.find_child("LeaveArena", true, false) as Button
	if leave != null:
		leave.pressed.emit()
	await TransitionSettle.wait_for_route(self, app)
	check(app.screen == "canon_catalog", "Leaving restores chapter catalog")
	Archive.open(app, Callable(), "frontline")
	await process_frame
	var card := app.modal.find_child("TacticalArchive_MCP-401", true, false) as Button
	check(card != null, "The existing tactical archive lists the new formations")
	if card != null:
		card.pressed.emit()
		await process_frame
		check(app.modal.find_child("CapitalFrontlineStandee", true, false) != null, "Archive shows its own standing SD")
		if not shot.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var archive_shot := shot.get_base_dir().path_join("战术人形图鉴.png")
			check(root.get_texture().get_image().save_png(archive_shot) == OK, "Native archive detail screenshot")
		var practice := app.modal.find_child("CapitalFrontlineArchiveEntry", true, false) as Button
		if practice != null:
			practice.pressed.emit()
			await TransitionSettle.wait_for_route(self, app)
		check(app.screen == "capital_frontline", "Archive detail opens practice")
	Archive.open(app, Callable(), "capital")
	await process_frame
	var sailor := app.modal.find_child("TacticalArchive_MCP-337", true, false) as Button
	check(sailor != null, "Existing 11th sailor regiment retains its capital roster entry")
	if sailor != null:
		sailor.pressed.emit()
		await process_frame
		var portrait := app.modal.find_child("TacticalIdentityPortrait", true, false) as TextureRect
		var standee := app.modal.find_child("TacticalStoryStandee", true, false) as TextureRect
		check(portrait != null and portrait.texture != null and portrait.texture.resource_path.ends_with("capital-arc-20261127/MCP-337-portrait.png"), "11th sailor regiment reflects the authored portrait adoption")
		check(standee != null and standee.texture != null and standee.texture.resource_path.ends_with("MCP-337-sd.png"), "11th sailor regiment has its own static SD")
		if not shot.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var sailor_shot := shot.get_base_dir().path_join("桅音首都档案.png")
			check(root.get_texture().get_image().save_png(sailor_shot) == OK, "Native sailor detail screenshot")
	var absolute_account := ProjectSettings.globalize_path(account)
	if FileAccess.file_exists(absolute_account):
		DirAccess.remove_absolute(absolute_account)
	print("CAPITAL_FRONTLINE_REVIEW %d checks / %d failures · %d native SD textures" % [checks, failures, available_sd])
	quit(0 if failures == 0 else 1)
