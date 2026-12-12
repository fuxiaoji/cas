extends SceneTree
## Exercises pointer and touch against the actual projected harbor models.
const Economy = preload("res://scripts/economy.gd")
const Story = preload("res://scripts/canon_story_service.gd")
var app
var story
var checks := 0
var issues: Array[String] = []
var output: String
var profile: String

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		issues.append(message)
		push_error(message)
	return ok

func frames(count: int = 3) -> void:
	for i in count: await process_frame

func pointer(position: Vector2, touch: bool) -> void:
	if not touch:
		var move := InputEventMouseMotion.new()
		move.position = position
		root.push_input(move,true)
		await frames()
	for down: bool in [true,false]:
		if touch:
			var press := InputEventScreenTouch.new()
			press.index=0;press.pressed=down;press.position=position
			root.push_input(press,true)
		else:
			var click := InputEventMouseButton.new()
			click.button_index=MOUSE_BUTTON_LEFT;click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			click.pressed=down;click.position=position
			root.push_input(click,true)
		await frames(2)

func stage(): return app.page.get_node_or_null("CanonStory")
func ledger() -> Dictionary: return Story.Charter.manifest(story.node(),story.chapter())

func button(name: String) -> void:
	var item: Button = stage().controls.get_node_or_null(name)
	if not check(item != null and not item.disabled,"enabled interactive control "+name): return
	await pointer(item.get_global_transform_with_canvas()*(item.size*.5),false)

func lens_key() -> void:
	for down: bool in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=KEY_V;event.physical_keycode=KEY_V;event.pressed=down
		root.push_input(event,true)
		await frames(2)

func pick_model(port: String, touch: bool, at_arrival: bool = false) -> void:
	var map = stage().get_node("CharterHarbor")
	var dock := Story.Charter.berth(story.node(),port)
	var surface_position: Vector2 = map.camera.unproject_position(dock+dock.normalized()*4.0)
	var pixel: Vector2 = surface_position / Vector2(map.surface.size) * map.size
	await pointer(map.get_global_transform_with_canvas()*pixel,touch)
	if at_arrival:
		check(ledger().port==port and ledger().get("voyage",{}).is_empty(),"touch moors at the actual harbor geometry")
	else:
		check(ledger().get("voyage",{}).get("target","")==port,("touch" if touch else "mouse")+" hits projected harbor geometry")

func snap(filename: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+filename)

func wait_for_dock() -> bool:
	var timeout := Time.get_ticks_msec()+16000
	while Time.get_ticks_msec()<timeout:
		var arrival: Button = stage().controls.get_node_or_null("DockAtDestination")
		if arrival != null and not arrival.disabled: return true
		await process_frame
	return check(false,"berth becomes available after physical travel")

func run() -> void:
	output=ProjectSettings.globalize_path("res://../artifacts/first-five-charter-map/runtime-%d/"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	profile=output+"ordinary.json"
	root.content_scale_size=Vector2i(1600,900); root.size=Vector2i(1280,720); root.position=Vector2i(6000,6000)
	var account=Economy.new(profile)
	account.new_profile()
	app=preload("res://scenes/main.tscn").instantiate()
	app.economy=account;app.boot_to_title=false;app.immersive_fullscreen=false
	root.add_child(app);app.page_motion=false
	story=Story.new(account);story.ensure()
	story.state().selected="first-five-04";story.chapter().node="c4-signatures"
	app.show_page("canon_story")
	if not check(await app.wait_for_page("canon_story"),"normal story view"): await finish(); return
	await frames(6)
	await snap("three-ports.png")
	await button("ToggleHarborCamera")
	var close_map=stage().get_node("CharterHarbor")
	check(close_map.close_view and close_map.camera.size<25,"button selects closer shore composition")
	await snap("close-quay.png")
	await lens_key()
	check(not close_map.close_view and close_map.camera.size>45,"V restores full geographic extent")
	await button("ToggleManifest")
	await button("Map_load_supply")
	check(ledger().aboard.get("supply",0)==2,"full chart loads real cargo at home")
	var map=stage().get_node("CharterHarbor")
	check(map.deck_load.get_child_count()==2,"two occupied cargo slots are present on the ferry deck")
	var dock: Vector3 = map.boat.position
	await pick_model("盐栈港",false)
	if not issues.is_empty(): await finish();return
	check(not story.ship_freight("deliver","supply").ok,"cannot sign out at sea")
	check(not story.ship_freight("dock","机修港").ok,"wrong berth cannot accept docking")
	await lens_key()
	check(map.close_view,"keyboard can follow ferry underway")
	var old_camera: Vector3=map.camera.position
	await create_timer(.5).timeout
	check(map.boat.position.distance_to(dock)>1.0,"ferry moves through the world")
	check(map.camera.position.distance_to(old_camera)>.5,"camera tracks real sailing displacement")
	await snap("underway.png")
	var copy=Economy.new(profile)
	check(copy.load_state().ok,"saved trip opens on another account instance")
	var reload=Story.new(copy)
	var saved:=Story.Charter.manifest(reload.node(),reload.chapter())
	check(saved.voyage.target=="盐栈港" and saved.port=="返航灯岛" and saved.aboard.supply==2,"destination and occupants survive application restart")
	app.show_page("canon_catalog");await app.wait_for_page("canon_catalog")
	app.show_page("canon_story");await app.wait_for_page("canon_story")
	if not await wait_for_dock(): await finish();return
	await button("DockAtDestination")
	check(ledger().port=="盐栈港" and ledger().legs==1,"dock confirms exactly one leg")
	await button("Deliver_supply")
	check(ledger().ashore.supply==2 and ledger().signed==["supply"],"actual receiver signs once")
	check(stage().get_node("CharterHarbor").deck_load.get_child_count()==0,"cargo leaves the model after receiver signs")
	check(not story.ship_freight("deliver","supply").ok,"cannot sign again")
	await pick_model("机修港",true)
	if not issues.is_empty(): await finish();return
	if not await wait_for_dock():await finish();return
	var camera_button:Button=stage().controls.get_node("ToggleHarborCamera")
	await pointer(camera_button.get_global_transform_with_canvas()*(camera_button.size*.5),true)
	check(stage().get_node("CharterHarbor").close_view,"touch control selects close camera at arrival")
	await pick_model("机修港",true,true)
	check(ledger().legs==2 and ledger().port=="机修港","touch-selected trip completes")
	check(not story.ship_freight("return","").ok,"signed one of three does not close charter")
	await snap("moored.png")
	for ch in [2,3,5]:
		story.state().selected="first-five-0%d"%ch
		story.chapter().node={2:"c2-patients",3:"c3-two-routes",5:"c5-regional"}[ch]
		app.show_page("canon_story");await app.wait_for_page("canon_story");await frames(6)
		await snap("chapter-%d.png"%ch)
		await button("ToggleHarborCamera")
		await snap("close-chapter-%d.png"%ch)
	await button("CloseSail_1")
	check(ledger().get("voyage",{}).get("target","")=="西侧渡口","close camera can dispatch to a pier outside its field of view")
	await finish()

func finish() -> void:
	var report := {"checks":checks,"issues":issues,"quality":OS.get_environment("CAS_VISUAL_QUALITY"),
		"display":DisplayServer.get_name(),"scope":"Windows GPU with mouse and injected Godot touch events","folder":output}
	var receipt := FileAccess.open(output+"receipt.json",FileAccess.WRITE)
	receipt.store_string(JSON.stringify(report,"\t"));receipt.close()
	print("CHARTER_MAP ",JSON.stringify(report))
	app.running=false;app.core.close();app.queue_free()
	await frames(4)
	quit(0 if issues.is_empty() else 1)
