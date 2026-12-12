extends RefCounted

const Manifest = preload("res://scripts/first_five_manifest.gd")
const Chart = preload("res://scripts/first_five/charter_map.gd")

static func render(reader, node: Dictionary, saved: Dictionary) -> void:
	var app = reader.app
	var page: Control = reader.controls
	var trip := Manifest.manifest(node,saved)
	var voyage: Dictionary = trip.get("voyage",{})
	var underway := not voyage.is_empty()
	var guidance := _berth_guidance(node,trip) if not underway else {}
	var expanded: bool = reader.get_meta("chart_expanded",false)
	var close_view: bool = reader.get_meta("chart_close",false)
	var map = reader.get_node_or_null("CharterHarbor")
	if map == null:
		map = Chart.new()
		map.name = "CharterHarbor"
		app.place(map,reader,0,0,1600,900)
		map.port_chosen.connect(func(port): _select_port(reader,port))
		map.approach_ready.connect(func():
			if is_instance_valid(reader) and reader.service.node().kind == "charter":
				reader._render())
	if map.get_index() > page.get_index():
		reader.move_child(map,page.get_index())
	map.sync(int(str(reader.service.state().selected).right(2)),node,trip,saved,app.get_meta("reduced_motion",false))
	map.set_framing(expanded,close_view)
	var head = app.panel(page,0,0,1600,66,Color("102c35ef"))
	page.move_child(head,0)
	var toggle: Button = app.button(page,"展开运单" if expanded else "收起运单",1402,9,172,47,func():
		reader.set_meta("chart_expanded",not expanded)
		reader._render())
	toggle.name = "ToggleManifest"
	var lens: Button = app.button(page,"返回全景 · V" if close_view else "港区近景 · V",1190,9,196,47,func():
		reader.set_meta("chart_close",not close_view)
		reader._render())
	lens.name = "ToggleHarborCamera"
	var key := InputEventKey.new()
	key.physical_keycode=KEY_V
	lens.shortcut=Shortcut.new()
	lens.shortcut.events=[key]
	var dock_selector_y := 632 if expanded else 696
	if close_view and not underway:
		app.panel(page,30,dock_selector_y,125+node.ports.size()*179,55,Color("102d36ed"))
		app.label(page,"航往",49,dock_selector_y+7,87,37,21,Color("f7dfaf"))
	for i in node.ports.size():
		var port: String = node.ports[i]
		var at: Vector2 = map.label_position(port) * Vector2(1600,900)
		var caption := port
		if underway and port == voyage.target and Manifest.voyage_progress(voyage) >= 1: caption += "  ·  靠泊"
		elif not underway and port == trip.port: caption += "  ·  已泊"
		elif port == guidance.get("port",""): caption += "  ·  "+str(guidance["tag"])
		var pin: Button = app.button(page,caption,at.x-99,at.y+25,198,45,func(): _select_port(reader,port))
		pin.name = "Sail_"+str(i)
		pin.tooltip_text = "驶往"+port if port != trip.port else str(trip.last)
		pin.disabled = (port == trip.port) if not underway else (port != voyage.target or Manifest.voyage_progress(voyage)<1)
		map.pins[port]=pin
		if close_view and not underway:
			var stop: Button=app.button(page,caption,132+i*179,dock_selector_y+5,173,44,func(): _select_port(reader,port))
			stop.name="CloseSail_"+str(i)
			stop.disabled=port==trip.port
	map.position_pins()
	var status := str(trip.port)+"  ·  已靠泊"
	if underway:
		status = "%s  →  %s" % [voyage.origin,voyage.target]
	var x: int = 200 if expanded else 35
	var width: int = 1200 if expanded else 1000
	app.panel(page,x,767,width,109,Color("102d37f2"))
	app.label(page,status,x+20,777,width-250,37,24,Color("ffe5b3"))
	var progress:Label=app.label(page,"运单签收 %d / %d"%[trip.signed.size(),node.jobs.size()],x+width-243,769,211,29,19,Color("b9e2db"))
	progress.name="CharterReceiptProgress"
	progress.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var advice: String = str(guidance.get("text",""))
	if underway:
		var reached := Manifest.voyage_progress(voyage) >= 1
		advice = "已到达系泊浮标，请确认靠泊。" if reached else "接驳船航行中，靠泊后即可交接。"
		var gauge := ProgressBar.new()
		gauge.show_percentage = false
		gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		app.place(gauge,page,x+20,853,width-230,7)
		map.gauge = gauge
		var dock: Button = app.button(page,"确认靠泊",x+width-190,796,162,52,func(): _command(reader,"dock",voyage.target))
		dock.name = "DockAtDestination"
		dock.disabled = not reached
	else:
		map.gauge = null
		app.label(page,str(trip.last),x+20,843,width-40,26,16,Color("9ebfc0"))
	var next_step:Label=app.label(page,advice,x+20,814,width-240 if underway else width-40,31,19,Color("d2e2dd"))
	next_step.name="CharterNextStep"
	if expanded:
		if not underway:
			var local_work: Array = []
			for job in node.jobs:
				if trip.port == job.pickup and Manifest.remaining(job,trip)>0 and Manifest.used(node,trip,job.unit)<int(node.capacity.get(job.unit,0)):
					local_work.append([("接载" if job.unit=="人" else "装船")+" · "+str(job.label),"load",str(job.id)])
				if trip.port == job.drop and int(trip.aboard.get(job.id,0))>0:
					local_work.append(["交给"+str(job.receiver),"deliver",str(job.id)])
			if Manifest.complete(node,trip) and trip.port==node.origin:
				local_work.append(["还船并收存回执","return",""])
			for i in local_work.size():
				var row: Array = local_work[i]
				var work: Button = app.button(page,row[0],x+12+i*292,699,280,52,func(): _command(reader,row[1],row[2]))
				work.name = "Map_"+str(row[1])+"_"+str(row[2])
		return
	app.panel(page,1080,86,493,665,Color("102d38f2"))
	app.label(page,"委托运单",1105,102,440,35,20,Color("a9c9c9"))
	app.label(page,node.title,1105,139,440,49,28,Color("ffe5b3"))
	app.label(page,node.objective,1105,199,438,91,21,Color("d9e9e8"))
	var capacity: PackedStringArray = []
	for unit in ["人","格"]:
		if int(node.capacity.get(unit,0))>0:
			capacity.append("%s  %d / %d" % ["座位" if unit=="人" else "货格",Manifest.used(node,trip,unit),node.capacity[unit]])
	app.label(page,"    ·    ".join(capacity),1105,293,440,42,23,Color.WHITE)
	for i in node.jobs.size():
		var job: Dictionary = node.jobs[i]
		var y: float = 348 + i*124
		var amount: int = int(trip.aboard.get(job.id,0))
		var delivered: int = int(trip.ashore.get(job.id,0))
		app.panel(page,1105,y,442,2,Color("527478"))
		app.label(page,"%s    %d / %d%s已签收" % [job.label,delivered,job.count,job.unit],1106,y+5,435,33,21,Color("f0e6cc"))
		var leg:Label=app.label(page,"%s → %s" % [job.pickup,job.drop],1106,y+40,326,30,18,Color("b8d0d1"))
		leg.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		if amount>0:
			var aboard:Label=app.label(page,"在船 %d%s"%[amount,job.unit],1428,y+40,119,30,17,Color("b9e2db"))
			aboard.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		var pickup: Button = app.button(page,"接载" if job.unit=="人" else "装船",1105,y+73,136,43,func(): _command(reader,"load",job.id))
		pickup.name="Load_"+str(job.id)
		pickup.disabled = underway or trip.port != job.pickup or Manifest.remaining(job,trip)<=0 or Manifest.used(node,trip,job.unit)>=int(node.capacity.get(job.unit,0))
		var drop: Button = app.button(page,"交给"+str(job.receiver),1250,y+73,296,43,func(): _command(reader,"deliver",job.id))
		drop.name="Deliver_"+str(job.id)
		drop.disabled = underway or trip.port!=job.drop or amount==0
	var close: Button = app.button(page,"还船并收存回执",1080,780,493,77,func(): _command(reader,"return",""),true)
	close.name = "SignCharter"
	close.disabled = not Manifest.complete(node,trip) or trip.port!=node.origin
	if close.disabled:
		close.tooltip_text="签收全部批次后回到%s还船。"%node.origin

static func _berth_guidance(node:Dictionary,trip:Dictionary)->Dictionary:
	if Manifest.complete(node,trip):
		if trip.port==node.origin:
			return {"text":"全部签收。现在可以还船并收存回执。"}
		return {"port":node.origin,"tag":"归还","text":"全部签收。回%s靠泊后还船。"%node.origin}
	for job in node.jobs:
		var aboard:int=int(trip.aboard.get(job.id,0))
		if aboard>0 and trip.port==job.drop:
			return {"text":"在这里把%s交给%s，交接后核对签收。"%[job.label,job.receiver]}
	for job in node.jobs:
		if int(trip.aboard.get(job.id,0))>0:
			return {"port":job.drop,"tag":"交接","text":"船上的%s要在%s交给%s。"%[job.label,job.drop,job.receiver]}
	for job in node.jobs:
		if trip.port==job.pickup and Manifest.remaining(job,trip)>0:
			var work:String="接载%s"%job.label if job.unit=="人" else "把%s装船"%job.label
			return {"text":"在这里%s，再前往%s。"%[work,job.drop]}
	for job in node.jobs:
		if Manifest.remaining(job,trip)>0:
			return {"port":job.pickup,"tag":"起运","text":"可先去%s，将%s接上船。"%[job.pickup,job.label]}
	return {"text":"按运单核对待交接批次。"}

static func _select_port(reader, port: String) -> void:
	var node: Dictionary = reader.service.node()
	if node.get("kind") != "charter": return
	var trip := Manifest.manifest(node,reader.service.chapter())
	var voyage: Dictionary = trip.get("voyage",{})
	if not voyage.is_empty():
		if port == voyage.target: _command(reader,"dock",port)
		return
	if port != trip.port: _command(reader,"sail",port)

static func _command(reader, command: String, key: String) -> void:
	var result: Dictionary = reader.service.ship_freight(command,key)
	if result.get("ok",false): reader._render()
	else: reader.app.notify(result)
