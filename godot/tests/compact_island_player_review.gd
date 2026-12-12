extends "res://tests/solo_terrain_desktop_performance.gd"
## Normal NPC and home-defense entries, published-core selection and account custody.
const NEW_RULES := "cas-island-war-coastal-v1"
const OLD_RULES := "cas-island-war-v4"
const DISPLAY_ISLANDS := ["shoal_watch","rust_quay","cloudbreak"]
const OTHER_ISLANDS := ["iron_citadel","storm_relay","old_arsenal"]
const Runtime = preload("res://scripts/core_bridge.gd")
var result_rows:Array[Dictionary]=[]
var legacy_check:Dictionary={}
var regeneration:Dictionary={}
var staged_shots:Array[String]=[]
var ordinary_start_hash:String
var logic_only:=false

func watchdog()->void:
	await create_timer(720).timeout
	if not done:failures.append("compact ordinary UI check timed out");finish()

func run()->void:
	output=ProjectSettings.globalize_path("res://../artifacts/compact-island-player-review/")
	DirAccess.make_dir_recursive_absolute(output)
	temp_dir=OS.get_temp_dir().path_join("cas-compact-player-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	for key in ["CAS_WORLD3D","CAS_COASTAL_V1","CAS_SIM_PATH"]:OS.unset_environment(key)
	root.content_scale_size=Vector2i(1600,900);root.size=Vector2i(1600,900);root.position=Vector2i(5150,5150)
	logic_only=OS.get_environment("CAS_COMPACT_LOGIC_ONLY")=="1"
	if not logic_only and not check(DisplayServer.get_name()!="headless","graphics desktop required"):finish();return
	ordinary_start_hash=FileAccess.get_sha256(SOURCE)
	if not await start_boot("ordinary"):finish();return
	await go_to_home_island()
	if failures.is_empty():await test_legacy()
	var case_set:=OS.get_environment("CAS_COMPACT_CASESET")
	var partial:=case_set=="early"
	for target:String in ([] if case_set=="high" else DISPLAY_ISLANDS.slice(0,2) if partial else DISPLAY_ISLANDS):
		if not failures.is_empty():break
		await ordinary("raid",target,true)
	if failures.is_empty() and case_set!="high":
		ensure_depot()
		if failures.is_empty():await ordinary("defense","shoal_watch",true)
		if failures.is_empty() and not partial:restore_minimum_condition()
	for target:String in ([] if partial else OTHER_ISLANDS):
		if not failures.is_empty():break
		await ordinary("raid",target,false)
	await close_boot()
	check(FileAccess.get_sha256(SOURCE)==ordinary_start_hash,"read-only source remains byte-identical")
	finish()

func go_to_home_island()->void:
	if app.screen=="home":return
	if app.screen!="harbor":
		app.go_home()
		if not check(await app.wait_for_page("harbor"),"back in mother port"):return
	await click(app.page.get_node_or_null("HomeIslandEntry"))
	check(await app.wait_for_page("home"),"ordinary mother-port home entry")

func ensure_depot()->void:
	var home=app.home
	for site:Dictionary in home.state().buildings:
		if site.get("kind")=="depot":return
	home.collect()
	for p:Dictionary in home.geometry_v4().construction_grid.buildable_cells:
		var cell:=Vector2i(int(p.x),int(p.y))
		if home.building_at(cell).is_empty() and home.place("depot",cell).ok:return
	check(false,"ordinary paid supply depot construction for defense")

func restore_minimum_condition()->void:
	for id in app.home.state().units:
		if app.home.condition(str(id))>=10 and not app.home.latest_profile(str(id)).is_empty():return
	var id:="MCP-011"
	var before:float=app.home.condition(id)
	var port=preload("res://scripts/first_five_port_economy.gd").new(app.economy)
	port.overview()
	var service=app.home.development()
	var quote:Dictionary=service.replenishment_preview(id,10)
	var purchases:=0
	while not quote.ready and purchases<16:
		var bought:Dictionary=port.execute("building_supplies","compact-return-materials-%d"%purchases)
		if not bought.get("ok",false):break
		purchases+=1
		quote=service.replenishment_preview(id,10)
	var paid:Dictionary=service.replenish(id,10,"compact-return-minimum",quote.get("cost",{}))
	regeneration={"unit_id":id,"condition_before":before,"condition_after":app.home.condition(id),"supply_purchases":purchases,"cost":quote.get("cost",{}),"paid":paid.get("ok",false)}
	check(paid.get("ok",false) and float(regeneration.condition_after)>=10,"home supply purchase and ordinary paid recovery make next sortie available")

func test_legacy()->void:
	var preview:Dictionary=app.home.prepare_island_v4("raid","shoal_watch",["MCP-011"],["IBS-U-USN-MAURY"],"transport",[],4132)
	if not check(preview.get("ok",false) and preview.get("request",{}).get("version")==OLD_RULES,"original v4 preview stays available"):return
	var bridge=Runtime.new()
	var opening:Dictionary=bridge.request(preview.request)
	if not check(opening.get("ok",false) and not bridge.get("compact_runtime"),"old v4 new request uses original release"):bridge.close();return
	var raw:=str(bridge.request({"op":"save","serialized":true}).get("serialized",""))
	var restored:Dictionary=bridge.request({"op":"load","serialized":raw})
	var replayed:Dictionary=bridge.request({"op":"replay","serialized":raw})
	check(restored.get("ok",false) and replayed.get("ok",false) and not bridge.get("compact_runtime"),"old v4 load and replay stay on original release")
	legacy_check={"ruleset":opening.data.get("version"),"compact_runtime":bridge.get("compact_runtime"),"snapshot_bytes":raw.to_utf8_buffer().size(),"original_release_sha256":JSON.parse_string(FileAccess.get_file_as_string("res://bin/core-current.json")).sha256}
	bridge.close()

func ordinary(mode:String,id:String,photograph:bool)->void:
	var label:=id if mode=="raid" else "home-defense"
	var account=app.economy
	var before:int=account.state.wallet.ammo_stock
	var saved_guard:Array=app.home.state().tactical_garrison.duplicate()
	var saved_fleet:Array=app.home.state().garrison.duplicate()
	if id=="shoal_watch":
		var armed:Dictionary=account.plan_ammo(str(saved_fleet[0]),60,"ordinary-preparation-"+label)
		if not check(armed.get("ok",false),"ordinary preparation reserves a nonzero load for "+label):return
	await click(app.page.find_child("IslandAffairs",true,false));await frames(4)
	var select:Button=app.modal.find_child("InspectIsland_"+id if mode=="raid" else "StartLocalDefense",true,false)
	if not await click(select):return
	if not await click(app.modal.find_child("PreviewIslandV2",true,false)):return
	var launch:Button=app.modal.find_child("LaunchLittoral",true,false)
	var dialog=app.modal.get_meta("ui_owner",null)
	var preview_status:=str(dialog.status.text) if dialog!=null else str(app.toast_label.text)
	if not check(is_instance_valid(launch) and not launch.disabled and account.state.wallet.ammo_stock==before,"normal preview valid, no debit before launch "+label+" · "+preview_status):return
	await click(launch)
	var opened:bool=await app.wait_for_page("battle")
	if not check(opened,"ordinary island menu opens "+label+" · "+str(app.toast_label.text)):return
	app.running=false
	var active:Dictionary=account.state.active_run
	var request:Dictionary=active.get("request",{})
	if not check(request.get("version")==NEW_RULES and request.get("mode")==mode and app.core.get("compact_runtime")==true,"ordinary entry uses compact rules and core "+label):return
	var run_id:=str(active.get("run_id"))
	var reserved:int=before-int(account.state.wallet.ammo_stock)
	if id=="shoal_watch" and not check(reserved>0,"live account stock debited on a positive booking "+label):return
	var raw:=str(active.get("snapshot",""))
	if not check(not raw.is_empty() and not run_id.is_empty() and reserved>=0,"native snapshot bound to a paid account action "+label):return
	if mode=="defense":check(request.get("roster")==saved_guard and request.ships[0].id==saved_fleet[0],"own defense uses ordinary persisting duty assignments")
	var land:Dictionary=app.core.view.littoral.land
	var geo:Dictionary=land.get("geography",{})
	var map_id:=str(geo.get("id",geo.get("header",{}).get("id","")))
	var hash_value:=str(geo.get("geometry_hash",""))
	if not check(not hash_value.is_empty() and geo.has("heightfield"),"official geometry snapshot supplements actual view "+label):return
	if mode=="raid" and not check(map_id=="compact-"+id.replace("_","-")+"-v1","exact selected compact landscape "+id+" got "+map_id):return
	var scale:=dimensions(land,app.core.view)
	scale.merge(surface_area(geo))
	scale.native_facilities=land.get("buildings",[]).size()
	scale.native_ruins=land.get("ruins",[]).size()
	geography[label]=scale
	var bridge=Runtime.new()
	var cross:Dictionary=bridge.request({"op":"load","serialized":raw})
	if not check(cross.get("ok",false) and bridge.get("compact_runtime")==true,"new disk save selects compact core after reopening "+label):bridge.close();return
	var relit:Dictionary=bridge.request({"op":"replay","serialized":raw})
	check(relit.get("ok",false) and bridge.get("compact_runtime")==true and bridge.view.littoral.land.geography.get("geometry_hash","")==hash_value,"new saved opening replay retains geometry on compact core "+label)
	bridge.close()
	if photograph and not logic_only:
		var controller=app.battle_controller
		controller.set_primary_map("land");await frames(12)
		var map:Control=controller.ui.get_node("LandWindow/Map")
		var world:Control=map.world3d
		if not check(is_instance_valid(world) and world.surface.has_grid,"ordinary 3D surface consumes compact grid "+label):return
		await shot(label+"-overview",world)
		var overview_center:Vector2=world.center
		var overview_span:float=world.statistics().camera_span_m
		var real_center:Vector2=world.surface.frame.get_center()
		var geo_box:Rect2=world.surface.frame
		var projected_center:Vector2=world.project(real_center)
		var in_scene:=Rect2(Vector2.ZERO,world.size).has_point(projected_center)
		check(in_scene and geo_box.has_point(overview_center),"ordinary overview camera contains actual island "+label)
		scale["overview_center_m"]=[overview_center.x,overview_center.y]
		scale["overview_span_m"]=overview_span
		var focus:Button=controller.ui.get_node("FocusMap")
		if not await click(focus):return
		await shot(label+"-focus",world)
		scale["focus_span_m"]=world.statistics().camera_span_m
		scale["focus_center_m"]=[world.center.x,world.center.y]
		check(focus.text=="概览" and float(scale.focus_span_m)<overview_span and geo_box.has_point(world.center),"district button focuses compact island "+label)
		if not await click(focus):return
		check(focus.text=="街区" and absf(float(world.statistics().camera_span_m)-overview_span)<1.,"ordinary compact district toggles back to overview "+label)
	if mode=="raid" and id=="shoal_watch":
		# Leave a live new-format action and enter the same ordinary account again.
		app.go_home()
		if not check(await app.wait_for_page("harbor"),"live island checkpoint reached home port"):return
		var disk:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(temp_dir.path_join("ordinary.json")))
		if not check(disk.active_run.run_id==run_id and not str(disk.active_run.snapshot).is_empty(),"actual on-disk new save bound to same account action"):return
		app.resume_run()
		if not check(await app.wait_for_page("battle"),"ordinary continue restores active action"):return
		app.running=false
		check(app.core.get("compact_runtime")==true and account.state.active_run.run_id==run_id and int(account.state.wallet.ammo_stock)==before-reserved,"resume kept identity and never repeated charge")
	app.battle_controller.set_primary_map("land")
	await frames(6)
	var menu:Button=app.battle_controller.ui.get_node("Top/Menu")
	if not await click(menu):return
	var end:Button
	for control:Node in app.modal.find_children("*","Button",true,false):
		if control.text.begins_with("结束行动"):end=control
	if not await click(end):return
	if not check(await app.wait_for_page("result"),"ordinary withdrawal opens result "+label):return
	var receipt:Dictionary=app.last_receipt
	var received:=int(receipt.get("ammo_returned",-1))
	var spent:=int(receipt.get("ammo_spent",int(receipt.get("ammo_loaded",0))-received))
	if not check(str(receipt.get("run_id",""))==run_id and account.state.active_run.is_empty() and int(receipt.get("ammo_loaded",-1))==reserved and before-int(account.state.wallet.ammo_stock)==spent,"same action settled and wallet balances "+label):return
	var result:Dictionary={"id":id,"mode":mode,"run_id":run_id,"geo_id":map_id,"geometry_hash":hash_value,"original_request_version":request.version,"compact_runtime":true,"opening_snapshot_bytes":raw.to_utf8_buffer().size(),"ammo_before":before,"debit":reserved,"credit":received,"spent":spent,"ammo_after":account.state.wallet.ammo_stock,"result_success":receipt.get("success"),"terminal_snapshot_bytes":0}
	var history:Dictionary=app.home.replay_record(run_id)
	if check(history.get("ok",false),"ordinary local account archives result "+label):
		var archive:=str(history.record.get("snapshot",""))
		result.terminal_snapshot_bytes=archive.to_utf8_buffer().size()
		if not archive.is_empty():
			if id=="shoal_watch":
				var save_data:Dictionary=JSON.parse_string(archive)
				if check(save_data.get("commands",[]).size()>0,"archive retains real terminal action "+label):
					var filename:="shoal-terminal.json" if mode=="raid" else "home-defense-terminal.json"
					if FileAccess.file_exists(output+filename) and FileAccess.get_sha256(output+filename)!=archive.sha256_text():
						filename=filename.get_basename()+"-"+archive.sha256_text().left(10)+".json"
					if not FileAccess.file_exists(output+filename):
						var f:=FileAccess.open(output+filename,FileAccess.WRITE)
						f.store_string(archive);f.close()
					result.terminal_file=filename
					result.terminal_sha256=FileAccess.get_sha256(output+filename)
			var reader=Runtime.new()
			var terminal:Dictionary=reader.request({"op":"replay","serialized":archive})
			check(terminal.get("ok",false) and reader.get("compact_runtime")==true and reader.view.get("result")!=null,"archived new-format terminal reconstructs genuine result "+label)
			reader.close()
	result_rows.append(result)
	if not await click(app.page.find_child("Return",true,false)):return
	check(await app.wait_for_page("home"),"ordinary result returns to island home "+label)

func shot(key:String,world:Control)->void:
	await frames(8);await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+key+".png")==OK,"verify UI screenshot "+key)
	check(world.viewport.get_texture().get_image().save_png(output+key+"-terrain.png")==OK,"verify terrain screenshot "+key)
	staged_shots.append(key)

func positive_fraction(a:float,b:float,c:float)->float:
	var hi:=maxf(a,maxf(b,c))
	var lo:=minf(a,minf(b,c))
	var mid:=a+b+c-hi-lo
	if hi<=0.:return 0.
	if lo>=0.:return 1.
	if mid<=0.:return hi*hi/((hi-mid)*(hi-lo))
	return 1.-lo*lo/((mid-lo)*(hi-lo))

func surface_area(geo:Dictionary)->Dictionary:
	var field:Dictionary=geo.heightfield
	var heights:Array=field.heights
	var water:Array=geo.water_levels
	var cols:=int(field.columns)
	var rows:=int(field.rows)
	var step:=float(field.cell_size_m)
	var net:=PackedFloat32Array()
	net.resize(heights.size())
	for i in heights.size():net[i]=float(heights[i])-maxf(0.,float(water[i]))
	var total:=0.
	for y in rows-1:
		for x in cols-1:
			var a:=y*cols+x
			total+=positive_fraction(net[a],net[a+1],net[a+cols])+positive_fraction(net[a+cols+1],net[a+1],net[a+cols])
	return {"grid_cols":cols,"grid_rows":rows,"grid_cell_m":step,"grid_dry_area_m2":total*step*step*.5}

func finish()->void:
	if done:return
	done=true
	if is_instance_valid(app):
		if app.audio:app.audio.shutdown()
		if app.core:app.core.close()
	if not temp_dir.is_empty():
		for entry in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(entry))
		DirAccess.remove_absolute(temp_dir)
	var report:Dictionary={"time_utc":Time.get_datetime_string_from_system(true),"checks":checks,"failures":failures,"adapter":RenderingServer.get_video_adapter_name(),"ordinary_source":SOURCE,"ordinary_source_sha256":ordinary_start_hash,"legacy":legacy_check,"geography":geography,"account_runs":result_rows,"post_defense_recovery":regeneration,"screenshots":staged_shots}
	if not output.is_empty():
		var filename:="early-player-receipt.json" if OS.get_environment("CAS_COMPACT_CASESET")=="early" else "player-receipt.json"
		if logic_only:filename="logic-player-receipt.json"
		var f:=FileAccess.open(output+filename,FileAccess.WRITE)
		f.store_string(JSON.stringify(report,"  "));f.close()
	print("COMPACT_PLAYER ",checks," checks, ",failures.size()," failures: ",Array(failures))
	quit(0 if failures.is_empty() else 1)
