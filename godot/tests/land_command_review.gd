extends "res://scripts/coastal_controls_review_v1.gd"
## Use the real training menu and isolated account, including the native
## vehicle movement preview. No fake receipts or scenario edits.

func run()->void:
	var directory:=OS.get_environment("CAS_LAND_REVIEW_DIR")
	if directory.is_empty():directory="res://../artifacts/land-command-20261212"
	output_dir=ProjectSettings.globalize_path(directory.path_join("%d-%d/"%[OS.get_process_id(),Time.get_unix_time_from_system()]))
	DirAccess.make_dir_recursive_absolute(output_dir)
	for file:String in ["cas_port_v1.json","cas_port_v1.json.bak"]:
		normal[file]=FileAccess.get_sha256("user://"+file)
	root.content_scale_size=Vector2i(1600,900)
	root.size=Vector2i(1280,720)
	if DisplayServer.get_name()!="headless":root.position=Vector2i(5100,5100)
	app=load("res://scenes/main.tscn").instantiate()
	app.economy=load("res://scripts/economy.gd").new(output_dir+"review.json")
	app.economy.new_profile()
	app.immersive_fullscreen=false
	app.boot_to_title=false
	root.add_child(app)
	app.page_motion=false
	app.set_meta("reduced_motion",true)
	app.show_page("home")
	await frames(5)
	check(await _review(),"live selection and movement review reached its final checkpoint")
	print("LAND_COMMAND_DIR ",output_dir)
	app.running=false
	if app.screen=="battle":
		app.close_home_exercise()
		await frames()
		check(app.screen=="home","returned to home with the exercise closed")
	await finish()

func _review()->bool:
	var home:Control=app.page.get_node("HomeIsland")
	await click(home.get_node("Layout/Top/Training"))
	var lesson:Button=app.modal.find_child("Lesson-combined_arms",true,false)
	app.modal.get_node("TrainingLessonScroll").ensure_control_visible(lesson)
	await frames()
	await click(lesson)
	await frames(5)
	check(app.screen=="battle","home training opened the real borrowed-company session")
	if app.screen!="battle":return false
	var battle=app.battle_controller
	battle.interaction_event.connect(event)
	battle.set_primary_map("land")
	var map:Control=battle.ui.get_node("LandWindow/Map")
	if battle.tutorial!=null and battle.tutorial.active:await click(battle.tutorial._close)
	await frames(3)
	var first=company_card(battle,"MCP-022-C01")
	var second=company_card(battle,"MCP-022-C02")
	var third=company_card(battle,"MCP-022-C03")
	check(first.payload.unit_id==second.payload.unit_id and first.payload.company_id!=second.payload.company_id,"one identity keeps separate authority per company")
	check(first.portrait.visible and not second.portrait.visible and not third.portrait.visible,"one portrait per adjacent company run")
	check(first.designation_label.visible and first.company_label.text=="01连" and second.company_label.text=="02连" and third.company_label.text=="03连","authored ordinal and full leading designation")
	check(first.size.x>second.size.x and second.size.x>=132 and first.title_label.text==second.title_label.text,"compact siblings retain their own name and full target")
	await screenshot("00-landing")
	var beach:Dictionary=app.core.view.littoral.beaches[1].land
	var shore:=Vector2(float(beach.x),float(beach.y))
	for id:String in ["MCP-022-C01","MCP-103-C01"]:
		var card:=company_card(battle,id)
		battle.ui.get_node("Tray/Scroll").ensure_control_visible(card)
		await frames(3)
		await drag(card.get_global_rect().get_center(),world_point(map,shore))
		app.running=false
	var landed:Dictionary={}
	for step in 120:
		var reply:Dictionary=app.core.request({"op":"step","seconds":5})
		if not reply.get("ok",false):return false
		for vehicle:Dictionary in app.core.view.littoral.land.get("combat_vehicles",[]):
			if vehicle.get("company_id") in ["MCP-022-C01","MCP-103-C01"] and vehicle.get("phase") in ["active","loading","unloading"]:
				landed[vehicle.company_id]=vehicle
		if landed.size()==2:break
	check(landed.size()==2,"both different vehicles reached shore in the simulation")
	if landed.size()!=2:return false
	battle.update()
	await frames()
	var strip=battle.coastal_commands
	var readout=strip.readout
	var vehicle:Dictionary=landed["MCP-022-C01"]
	var start:=Vector2(vehicle.x,vehicle.y)
	map.zoom=2.25
	map.camera_center=start+Vector2(25,35)
	map._sync_world3d_camera()
	await frames()
	var prior_orders:=commands.size()
	var rejected_before:=ui_events.filter(func(e):return e.kind=="drag_rejected").size()
	await _select(battle,"MCP-022-C02")
	check(commands.size()==prior_orders,"sibling selection without a target never moves a company")
	check(battle.coastal_pending.is_empty() and ui_events.filter(func(e):return e.kind=="drag_rejected").size()==rejected_before,"tap the same waiting company twice to cancel cleanly")
	await _select(battle,"MCP-022-C01")
	check(readout.subject.text.contains("铁潮") and not readout.detail.button_pressed,"company identity and compact default")
	await create_timer(2.6).timeout
	check(readout.receipt.is_empty(),"temporary cancellation feedback expires even while paused")
	check(strip.portrait.texture!=null and readout.line.text.contains("移动"),"company artwork and next gesture")
	var company_image:Texture2D=strip.portrait.texture
	await screenshot("01-company")
	await click(chip(battle,"vehicle"))
	check(battle.selected_vehicle_id==int(vehicle.id) and readout.subject.text.contains("独立"),"vehicle context selected")
	check(strip.portrait.texture!=null and strip.portrait.texture!=company_image,"vehicle uses separate artwork")
	var before:=commands.size()
	await click(readout.detail)
	check(readout.detail.button_pressed and readout.line.text.contains("第01连") and commands.size()==before,"details cannot issue orders")
	await click(readout.detail)
	await click(chip(battle,"move"))
	check(readout.line.text.contains("取消") and strip.cancel_button.visible,"pending target has an exit")
	map.grab_focus()
	await _shortcut(KEY_BRACKETRIGHT)
	check(not battle.coastal_pending.is_empty() and battle.selected_unit=="MCP-022-C01" and commands.size()==before,"switch cannot confirm or interrupt pending movement")
	await screenshot("02-pending")
	await click(strip.cancel_button)
	check(battle.coastal_pending.is_empty() and commands.size()==before and readout.line.text.contains("已取消"),"cancel is visible and side-effect free")
	var destination:=Vector2.INF
	for offset:Vector2 in [Vector2(75,0),Vector2(-75,0),Vector2(0,75),Vector2(0,-75),Vector2(130,50),Vector2(-130,50)]:
		var point:=world_point(map,start+offset)
		var location:Dictionary=battle._drop_location(point)
		if not location.get("valid",false):continue
		var preview:Dictionary=battle._preview(chip(battle,"move").payload,location)
		if preview.get("valid",false):
			destination=point
			break
	check(destination.is_finite(),"game validates a destination")
	if not destination.is_finite():return false
	await drag(chip(battle,"move").get_global_rect().get_center(),destination)
	app.running=false
	check(commands.size()==before+1 and commands.back().command.action=="move","one movement order reaches the core")
	check(readout.line.text.contains("已接收") and map.get_node("CommandReceipt").accepted,"map and selection agree on acceptance")
	check(not battle.ui.get_node("Hint").visible,"the same order is acknowledged only once in text")
	await screenshot("03-accepted")
	before=commands.size()
	await drag(chip(battle,"move").get_global_rect().get_center(),Vector2(20,865))
	check(commands.size()==before and readout.line.text.contains("未下令"),"invalid drop speaks without issuing")
	check(not map.get_node("CommandReceipt").world_point.is_finite(),"invalid drop clears the previous marker")
	await screenshot("04-rejected")
	await _select(battle,"MCP-103-C01")
	check(readout.subject.text.contains("潮梭") and not readout.line.text.contains("未下令"),"selection change clears old receipt")
	var selector:=chip(battle,"vehicle")
	selector.grab_focus()
	for pressed:bool in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_ENTER
		key.pressed=pressed
		await inject(key)
	check(battle.selected_vehicle_id==int(landed["MCP-103-C01"].id),"keyboard selects the other vehicle")
	await click(readout.detail)
	check(readout.line.text.contains("乘员") and readout.line.text.contains("第103"),"transport details show current occupancy")
	root.size=Vector2i(960,540)
	await frames(3)
	check(readout.line.get_global_rect().end.x<=readout.detail.get_global_rect().position.x,"details leave room for the toggle")
	check(chip(battle,"more").get_global_rect().end.x<=strip.get_global_rect().end.x,"advanced actions remain in the visible strip")
	check(company_card(battle,"MCP-103-C01").status.get_global_rect().end.y<=battle.ui.get_node("Tray/Scroll").get_global_rect().end.y,"small card fits the tray")
	check(strip.get_global_rect().end.x<battle.ui.get_node("BoxSelect").get_global_rect().position.x,"small viewport leaves map controls clear")
	check(strip.get_global_rect().end.y<=battle.ui.get_node("Tray").get_global_rect().position.y+1,"small viewport leaves roster clear")
	await screenshot("05-transport-960")
	var amount:=commands.size()
	await click(chip(battle,"body"))
	check(battle.selected_vehicle_id==0 and readout.subject.text.contains("全连"),"960 pointer selects company scope")
	await click(chip(battle,"move"))
	check(strip.cancel_button.visible,"960 pointer requests a destination")
	await click(strip.cancel_button)
	check(battle.coastal_pending.is_empty() and commands.size()==amount,"960 pointer cancels without issuing")
	await screenshot("06-company-960")
	map.grab_focus()
	await _shortcut(KEY_BRACKETLEFT)
	check(battle.selected_unit=="MCP-022-C01" and map.selected_unit==battle.selected_unit and battle.selected_vehicle_id==0,"previous deployed company without taking over a vehicle")
	await _shortcut(KEY_BRACKETRIGHT)
	check(battle.selected_unit=="MCP-103-C01" and battle.coastal_pending.is_empty(),"next deployed company skips embarked siblings")
	await click(chip(battle,"vehicle"))
	map.grab_focus()
	map.reset_camera()
	await _shortcut(KEY_F)
	var focused:=Vector2(map.camera_center)
	var transport:Dictionary=landed["MCP-103-C01"]
	check(map.zoom>1 and map.bounds().has_point(Vector2(transport.x,transport.y)) and battle.selected_vehicle_id==int(transport.id),"focus current vehicle from overview")
	await _shortcut(KEY_F)
	check(map.camera_center.is_equal_approx(focused) and map.zoom>1,"focus is idempotent")
	map.camera_pointer_down=true
	await _shortcut(KEY_BRACKETRIGHT)
	map.camera_pointer_down=false
	check(battle.selected_unit=="MCP-103-C01","pointer gesture blocks switching")
	await _shortcut(KEY_BRACKETLEFT,true)
	check(battle.selected_unit=="MCP-103-C01","modified shortcut is ignored")
	check(commands.size()==amount and battle.coastal_pending.is_empty(),"map shortcuts never submit orders")
	await screenshot("07-focused-960")
	battle.set_primary_map("sea")
	await frames()
	check(not strip.is_visible_in_tree(),"land-only selection hides at sea")
	return true

func _shortcut(code:Key,modified:=false)->void:
	for pressed:bool in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=code
		key.pressed=pressed
		key.ctrl_pressed=modified
		await inject(key)

func _select(battle,id:String)->void:
	var card:=company_card(battle,id)
	battle.ui.get_node("Tray/Scroll").ensure_control_visible(card)
	await frames()
	await click(card)
	if not battle.coastal_pending.is_empty():
		if battle.coastal_commands.cancel_button.is_visible_in_tree():await click(battle.coastal_commands.cancel_button)
		else:await click(card)
	check(battle.selected_unit==id,"pointer selects "+id)
