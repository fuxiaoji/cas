extends "res://tests/dual_command_entry_review.gd"
## Isolated boot, real pointer events. Accelerate only the chapter clock.
func capture(filename: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(output+filename+".jpg",.92)

func exercise() -> void:
	var original: Dictionary = app.economy.state.duplicate(true)
	await capture("harbor")
	await click(app.page.get_node("ForksQuickStart"))
	var layer = app.modal
	if not check(is_instance_valid(layer),"chapter opened"): return
	await capture("intro")
	await click(layer.controls.Build)
	if not check(is_instance_valid(layer.overlay),"roster"): return
	await click(layer.overlay.find_child("Confirm",true,false))
	await click(layer.controls.Primary)
	layer.set_process(false)
	for i in 20: layer._process(.25)
	await frames()
	await capture("sail")
	for i in 35: layer._process(.25)
	check(layer.game.phase=="landing","arrival")
	await click(layer.controls.Build)
	for b in layer.lots:
		check(b.visible and layer.world.get_rect().encloses(b.get_rect()),"buildable "+b.name)
		for other in layer.lots:
			if other!=b: check(not b.get_rect().intersects(other.get_rect()),"separate pads "+b.name+other.name)
	await capture("pads")
	await click(layer.lots[0])
	if not check(is_instance_valid(layer.overlay),"construction"): return
	await click(layer.overlay.find_child("Works_ward",true,false))
	check(layer.game.perks.ward==1,"first ward")
	await click(layer.controls.Primary)
	await click(layer.markers.village)
	await click(layer.controls.Team1)
	await click(layer.markers.farm)
	check(layer.game.units[0].target=="village" and layer.game.units[1].target=="farm","split")
	for i in 27: layer._process(.25)
	await frames()
	await capture("rescue")
	if DisplayServer.get_name() != "headless":
		layer.set_process(true)
		await frames()
		var samples := []
		var before := Time.get_ticks_usec()
		for i in 120:
			await process_frame
			var now := Time.get_ticks_usec()
			samples.append((now-before)/1000.0)
			before = now
		layer.set_process(false)
		samples.sort()
		print("RESCUE ",root.size," ",RenderingServer.get_video_adapter_name()," p50=",samples[59],"ms p95=",samples[113],"ms")
	await click(layer.controls.Track)
	for i in 8: layer._process(.25)
	await frames()
	await capture("follow")
	var elapsed: int = layer.game.ticks
	await click(layer.controls.Leave)
	check(app.economy.state==original,"harbor chapter preserves full port state")
	root.size = Vector2i(960,540)
	await frames()
	await click(app.page.get_node("Harbor/Sail"))
	if not await route("modes"): return
	await capture("sortie")
	# Opening sortie changes the existing canon navigator. Sample again before entering the chapter.
	original = app.economy.state.duplicate(true)
	await click(app.page.get_node("Mode_tidal_forks"))
	layer = app.modal
	check(layer.paused and layer.game.ticks==elapsed and layer.game.perks.ward==1,"resumed")
	await capture("resume")
	await click(layer.controls.Track)
	check(layer.world.cam.size < 250. and layer.game.ticks==elapsed,"paused focus")
	await click(layer.controls.Track)
	await click(layer.controls.Guide)
	check(not layer.controls.Hint.visible,"hide guide")
	await click(layer.controls.Guide)
	await click(layer.controls.Pause)
	await click(layer.controls.Delegate)
	layer.set_process(false)
	for i in 800:
		layer._process(.25)
		if layer.game.phase=="home" or layer.game.done(): break
	for i in 23: layer._process(.25)
	await frames()
	await capture("home")
	for i in 40: layer._process(.25)
	await frames()
	check(layer.game.phase=="won" and layer.journal.data.wins==1 and not layer.failed_save,"completed")
	await capture("won")
	await click(layer.controls.Primary)
	await capture("receipt")
	await click(find_button(layer.overlay,"返回"))
	await click(layer.controls.Leave)
	await click(app.page.get_node("Mode_tidal_forks"))
	check(app.modal.game.phase=="intro" and app.modal.journal.data.wins==1,"no double credit")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc,true)
	await frames()
	check(app.modal==null and app.screen=="modes","escape only leaves the chapter")
	check(app.economy.state==original,"port record unchanged")
	finished = true
