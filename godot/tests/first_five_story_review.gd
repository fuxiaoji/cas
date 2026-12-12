extends "res://tests/canon_story_v2_review.gd"
## Exercise the same normal story, native chapter-one actions and charter controls
## the player uses, with independent profile and first-run identity.
func selected_chapters()->Array:
	return Data.FIRST_FIVE

func advance(seconds:float)->void:
	if DisplayServer.get_name()=="headless" or not is_equal_approx(seconds,.1):
		await super.advance(seconds)
		return
	# Let the authoritative simulator tick between input changes without
	# requiring one GPU redraw per internal tenth of a simulated second.
	var response:Dictionary=app.core.request({"op":"step","seconds":.5})
	if not check(response.get("ok",false),"advance rendered real tutorial"):return
	app.update_battle()
	await process_frame

func graph()->bool:
	check(service.state().selected=="first-five-01","normal fresh boot opens current story")
	var task:Dictionary=Data.scene("first-five-04","c4-signatures")
	for first in range(3):
		for second in range(3):
			if first==second:continue
			var trip:Dictionary=Service.Charter.manifest(task,{})
			var expected:Array=[]
			for idx in [first,second,3-first-second]:
				var job:Dictionary=task.jobs[idx]
				check(Service.Charter.update(task,trip,"load",job.id).is_empty(),"three-port load")
				check(Service.Charter.update(task,trip,"sail",job.drop,100).is_empty(),"three-port depart")
				check(not Service.Charter.update(task,trip,"deliver",job.id,101).is_empty(),"cannot unload on passage")
				check(not Service.Charter.update(task,trip,"dock",job.drop,100).is_empty(),"cannot moor before arrival")
				check(Service.Charter.update(task,trip,"dock",job.drop,110).is_empty(),"moor at the selected station")
				check(Service.Charter.update(task,trip,"deliver",job.id).is_empty(),"receiver signs")
				check(Service.Charter.update(task,trip,"sail",task.origin,150).is_empty(),"return to source")
				check(Service.Charter.update(task,trip,"dock",task.origin,160).is_empty(),"moor at source")
				expected.append(job.id)
			check(trip.signed==expected and Service.Charter.complete(task,trip),"six station-order permutations persist")
	return super.graph()

func walk()->void:
	await super.walk()
	if completed.size()!=5:return
	var port:Dictionary=app.economy.state.get("first_five_port_v1",{})
	for key in ["tutorial_navigation","tutorial_combat","tutorial_extract","tutorial_preparation","ch2_rescue_ssr"]:
		check(port.milestones.has(key),"actual milestone "+key)
	check(port.coupons.has("SSR") and port.coupons.has("UR"),"both chapter-two vouchers available")
	check(port.chapters.size()==5,"all five chapter settlements saved")
	check(await go("first_five_port"),"chapter five can enter production port")

func perform(node:Dictionary)->bool:
	if Data.action(node)=="port_orientation":
		if not await go("first_five_port"):return false
		for id in ["recruit","research"]:
			var tab:Button=app.page.find_child("Tab_"+id,true,false)
			if not check(tab!=null,"real port tab "+id):return false
			tab.pressed.emit()
		return check(service.check_action(app.home).ok,"all three real port surfaces visited")
	if node.kind=="desk":
		if not await go("canon_story"):return false
		var stage=app.page.get_node_or_null("CanonStory")
		for answer in node.answers:
			if not answer.get("accept",false):
				if not check(not service.move("verify",answer.id).ok,"wrong source document cannot pass "+node.id):return false
			else:
				var verify:Button=stage.controls.get_node_or_null("Document_"+str(answer.id))
				if not check(verify!=null,"visible source-matching button"):return false
				verify.pressed.emit()
				return check(service.chapter().proofs.has(node.id),"persistent verified document "+node.id)
	if node.kind!="charter":return await super.perform(node)
	if not await go("canon_story"):return false
	if DisplayServer.get_name()!="headless":
		await frames(8)
		root.get_texture().get_image().save_png(output_dir+str(node.id)+".png")
	check(not service.ship_freight("return","").ok,"cannot return unsigned charter "+node.id)
	for job in node.jobs:
		while int(chapter_freight(node).ashore.get(job.id,0))<int(job.count):
			if not await _dock(node,job.pickup):return false
			if not _press_freight("Load_"+str(job.id)):return false
			if not await _dock(node,job.drop):return false
			if not _press_freight("Deliver_"+str(job.id)):return false
	if not await _dock(node,node.origin):return false
	if not _press_freight("SignCharter"):return false
	var disk=Economy.new(profile)
	if not check(disk.load_state().ok and disk.state.progression[Service.KEY].chapters[service.state().selected].proofs.has(node.id),"persisted charter receipt "+node.id):return false
	records.append({"node":node.id,"receipt":service.chapter().proofs[node.id]})
	return true

func chapter_freight(node:Dictionary)->Dictionary:
	return Service.Charter.manifest(node,service.chapter())

func _dock(node:Dictionary, port:String)->bool:
	if chapter_freight(node).port==port:return true
	var old_port:String=chapter_freight(node).port
	if not _press_freight("Sail_"+str(node.ports.find(port))):return false
	if not check(chapter_freight(node).port==old_port and chapter_freight(node).voyage.target==port,"unmooring persists the actual route"):return false
	if not check(not service.ship_freight("dock",port).ok,"reject an early docking command"):return false
	var timeout:=Time.get_ticks_msec()+18000
	while Time.get_ticks_msec()<timeout:
		var stage=app.page.get_node_or_null("CanonStory")
		var dock:Button=stage.controls.get_node_or_null("DockAtDestination") if stage else null
		if dock and not dock.disabled:break
		await process_frame
	if not _press_freight("DockAtDestination"):return false
	return check(chapter_freight(node).port==port and chapter_freight(node).get("voyage",{}).is_empty(),"actual berth confirmed")

func _press_freight(key:String)->bool:
	var stage=app.page.get_node_or_null("CanonStory")
	var button:Button=stage.controls.get_node_or_null(key) if stage else null
	if not check(button!=null and not button.disabled,"actual enabled charter button "+key):return false
	button.pressed.emit()
	return true
