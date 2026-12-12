extends "res://tests/first_five_port_ui_review.gd"
## GUI events against the live Godot launcher and a second, isolated three-group run.

func run() -> void:
	output = ProjectSettings.globalize_path("user://fleet-command-review/%d/" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_size = Vector2i(1600,900)
	root.size = Vector2i(1280,720)
	if DisplayServer.get_name() != "headless":
		root.position = Vector2i(5200,5200)
	var original := FileAccess.get_sha256("user://cas_port_v1.json")
	for course: bool in [true, false]:
		var boot := Boot.instantiate()
		boot.profile_override = output + ("course.json" if course else "chapter.json")
		boot.immersive_fullscreen = false
		var results: Array = []
		boot.boot_completed.connect(func(value): results.append(value))
		root.add_child(boot)
		while results.is_empty(): await process_frame
		if not check(results[0].ok, "boot with isolated profile"): break
		app = boot.app
		app.page_motion = false
		app.immersive_fullscreen = false
		app.set_process(false)
		await frames()
		if course:
			app.go_home()
			await app.wait_for_page("harbor")
			await frames()
			await click(app.page.get_node("FleetQuickStart"))
		else:
			var stage = app.page.get_node_or_null("CanonStory")
			if not check(stage != null, "new player starts in the story"): break
			for i: int in 10:
				if stage.controls.has_node("LaunchCanonAction"): break
				await click(stage.controls.get_node("SkipDialogue"))
			await click(stage.controls.get_node("LaunchCanonAction"))
		if check(await app.wait_for_page("battle"), "normal battle controls are mounted"):
			await frames(6)
			check(await play(course), "completed play sequence")
		app.audio.shutdown()
		app.core.close()
		boot.queue_free()
		await frames(5)
	check(FileAccess.get_sha256("user://cas_port_v1.json") == original, "personal account preserved")
	finished = true
	print("FLEET_COMMAND ", output, " ", checks, " checks / ", failures.size(), " failures ", failures)
	quit(0 if failures.is_empty() else 1)

func click_map(point: Vector2) -> void:
	await frames(2)
	check(app.sea.get_rect().has_point(app.sea.project(point)), "guide brings the destination on screen")
	var card: Rect2 = app.page.get_node("ChapterBattleGuide/Card").get_global_rect()
	for ship: Dictionary in app.core.view.ships:
		var projected: Vector2 = app.sea.project(app.sea.pos(ship))
		check(app.sea.get_rect().has_point(projected) and not card.has_point(projected), "plot keeps %s clear of the lesson" % ship.name)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = app.sea.get_global_transform_with_canvas() * app.sea.project(point)
		root.push_input(event, true)
		await frames(2)

func play(course: bool) -> bool:
	var battle = app.battle_controller
	var hud = battle.hud
	var tag := "day" if course else "story"
	check(app.core.view.fleets.size() == (1 if course else 3), "native group count")
	for ship: Dictionary in app.core.view.ships:
		var data := preload("res://scripts/character_art.gd").resolve(app.cards, ship, false)
		var numbered: bool = hud.fleet_cards[int(ship.id)].button.has_node("ShipNumber")
		check(numbered == data.card.get("portrait", "").is_empty(), "%s only uses matching portrait" % ship.name)
	var before := str(app.core.request({"op":"save","serialized":true}).serialized)
	var first: int = app.core.view.ships[0].id
	if not course:
		var start: Button = app.page.get_node("ChapterBattleGuide/Card/Action")
		check(start.text == "定位并选择领舰", "new voyage opens with one selection action")
		await capture("first-action.png")
		await click(start)
		check(battle.ship_id == first and app.selection_kind == "ship", "guide selects the actual leader")
	await click(hud.fleet_cards[first].button)
	check(battle.ship_id == first and app.selection_kind == "ship", "card selects the correct ship")
	check(hud.context.get_node("FleetSelection").text.contains(battle._fleet().name), "group shown in context")
	await capture(tag + "-selected.png")
	await click(hud.help_button)
	if not check(is_instance_valid(app.modal) and app.modal.name == "FleetHelp", "help opens"):return false
	await capture(tag + "-help.png")
	for i: int in 5:
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.pressed = true
		root.push_input(tab)
		tab.pressed = false
		root.push_input(tab)
		await frames(1)
		check(app.modal.is_ancestor_of(root.gui_get_focus_owner()), "Tab stays inside help")
	await click(app.modal.get_node("CloseFleetHelp"))
	check(not app.running and not is_instance_valid(app.modal), "paused session stays paused")
	if not course:
		var visited := {}
		for i: int in 3:
			await click(hud.next_group)
			visited[battle.fleet_id] = true
			var card: Button = hud.fleet_cards[battle.ship_id].button
			check(hud.fleet_scroll.get_global_rect().encloses(card.get_global_rect()), "selected card scrolled into view")
			if i == 1: await capture("ship-three.png")
		check(visited.size()==3 and battle.ship_id==first, "group carousel wraps")
	check(str(app.core.request({"op":"save","serialized":true}).serialized)==before, "selection and help leave the native snapshot intact")
	if course:
		return true
	var guide = app.page.get_node("ChapterBattleGuide")
	var prompt: Button = guide.get_node("Card/Action")
	var focus: Control = guide.get_node("Focus")
	check(guide.get_meta("canon_native_action") == "move" and prompt.text == "准备画航线", "selection advances only the local prompt")
	await click(guide.get_node("Card/Collapse"))
	check(not guide.get_node("Card").visible and not focus.visible, "lesson can be dismissed")
	await click(guide.get_node("Reopen"))
	check(prompt.visible and prompt.text == "准备画航线", "lesson resumes at current action")
	var group: int = battle.fleet_id
	var group_name: String = battle._fleet().name
	await click(prompt)
	check(app.sea.editing and not prompt.visible and not focus.visible, "sea point is the sole next step")
	await capture("plot.png")
	await click_map(Vector2(7800, 1200))
	await create_timer(.18).timeout
	if not check(app.sea.planned.size()==1 and battle.preview.get("valid",false),"map click creates valid draft"):
		await capture("invalid.png")
		return false
	check(hud.context.get_node("FleetRouteTitle").text.contains(group_name), "draft identifies recipient")
	check(not prompt.visible and focus.get_global_rect().encloses(find_button(hud.context, "下达航线").get_global_rect()), "sole next step is commit")
	await click(hud.next_group)
	check(battle.fleet_id == group and app.sea.planned.size()==1 and app.toast_label.text.contains("还有草稿"), "draft cannot silently cross groups")
	await capture("draft.png")
	await click(find_button(hud.context, "下达航线"))
	check(app.sea.planned.is_empty() and app.toast_label.text.contains("已提交") and app.toast_label.text.contains(group_name), "successful submit returns named acknowledgement")
	check(not app.toast_label.text.contains("开始") and hud.context.get_node("FleetSelection").text.contains("已设"), "receipt and selected group give facts only")
	check(guide.get_meta("canon_native_action") == "escort" and prompt.text == "定位并选择避难船" and not focus.visible, "escort is the only next action after first order")
	check(guide.get_node("Card/Chapter").text.contains("2 / 4") and not guide.get_node("Card/Chapter").text.contains(".0"), "integer progress")
	check(before != str(app.core.request({"op":"save","serialized":true}).serialized), "native command changes actual snapshot")
	await capture("accepted.png")
	root.size = Vector2i(960,540)
	await frames(5)
	for next: int in [3, 2]:
		await click(prompt)
		if not check(battle.fleet_id == next and prompt.text == "准备画航线", "guide selects the next unassigned group %d" % next): return false
		await click(prompt)
		await click_map(Vector2(7800, 3200 if next == 3 else 2200))
		await create_timer(.18).timeout
		if not check(battle.preview.get("valid", false), "valid draft for group %d" % next):
			print("PREVIEW ", battle.preview)
			await capture("invalid-%d.png" % next)
			return false
		await click(find_button(hud.context, "下达航线"))
		check(not app.running and not battle._fleet().points.is_empty(), "submission is accepted without starting time")
		await capture("order-%d.png" % next)
	check(not prompt.visible and focus.get_global_rect().encloses(app.pause_button.get_global_rect()), "time is the only next step with all groups assigned")
	await click(app.pause_button)
	check(app.running, "clock can continue")
	await click(hud.help_button)
	check(not app.running and is_instance_valid(app.modal), "reading pauses an advancing match")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	await frames(4)
	check(not is_instance_valid(app.modal) and app.running, "Esc restores running state")
	app._process(1.0)
	check(app.core.view.tick > 0, "native tick after reading")
	await create_timer(.18).timeout
	check(not prompt.visible and not focus.visible and guide.get_node("Card/Chapter").text.contains("航行中"), "watching a running voyage asks for no extra command")
	for i: int in 80:
		if app.core.view.get("result") != null: break
		if app.core.view.chapter.tutorialSteps[2].done: break
		app._process(1.0)
		if i % 5 == 0: await frames(1)
	await create_timer(.18).timeout
	print("ARRIVAL ", app.core.view.tick, " ", prompt.text)
	await capture("arrival.png")
	if not check(prompt.text == "选择归航区" and prompt.visible, "native rendezvous offers the zone"):return false
	await click(app.pause_button)
	await click(prompt)
	if not check(app.selection_kind == "exit", "locate selects the public exit"):return false
	await click(find_button(hud.context,"开始撤离"))
	check(app.core.view.salvage.get("extracting") is Dictionary and not prompt.visible and focus.visible, "extraction waits only for time")
	await capture("boarding.png")
	if app.core.view.salvage.get("extracting") is Dictionary:
		await click(app.pause_button)
		for i: int in 15:
			if app.core.view.get("result") != null: break
			app._process(1.0)
		print("FINISH ", app.core.view.tick, " ", app.core.view.get("result"))
		check(app.core.view.get("result") is Dictionary and app.core.view.result.get("primary", false), "real chapter outcome after countdown")
	return true
