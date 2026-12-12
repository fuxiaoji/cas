extends RefCounted
## Persistent civil port jobs. Chapter callers include grants in their own save transaction.
const KEY := "first_five_port_v1"
const CONFIG := "res://data/first-five-port-economy.json"
const WALLET := {"silver":"credits", "fuel":"fuel", "ammunition":"ammo_stock"}
const MEASURES := {"building_material":"材", "food":"粮", "fuel":"油", "ammunition":"弹", "silver":"银"}
const TUTORIAL := ["tutorial_navigation", "tutorial_combat", "tutorial_extract", "tutorial_preparation"]
const Growth = preload("res://scripts/player_growth.gd")
const Research = preload("res://scripts/first_five_research.gd")
const Academy = preload("res://scripts/first_five_academy.gd")
var account
var config: Dictionary

func _init(owner) -> void:
	account = owner
	config = _settings()

static var _config_cache: Dictionary = {}
static func _settings() -> Dictionary:
	if _config_cache.is_empty():
		_config_cache = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return _config_cache

static func _state(owner) -> Dictionary:
	if not owner.state.has(KEY):
		var wallet: Dictionary = owner.state.wallet
		# Preserve older fleets and their operating reserves on joining the new port.
		wallet["credits"] = int(wallet.get("credits", 0)) + 1500
		wallet.get_or_add("fuel", 60)
		wallet.get_or_add("ammo_stock", 60)
		var home_service = load("res://scripts/home_service.gd").new(owner)
		var resources: Dictionary = home_service.state().resources
		resources["building_material"] = int(resources.get("building_material",0)) + 300
		resources["food"] = int(resources.get("food",0)) + 30
		owner.state[KEY] = {"version":KEY,
			"chapters":{}, "milestones":{}, "coupons":{}, "imprints":{}, "jobs":{},
			"production":{}, "charter":{}, "deliveries":0, "last_delivery":{},
			"draws":0, "ssr_pity":0, "beginner_done":false, "history":[], "companies":{}}
		owner.state[KEY]["research"]=Research.initial()
	return owner.state[KEY]

static func apply_milestone(owner, key: String) -> Dictionary:
	if not TUTORIAL.has(key) and key != "ch2_rescue_ssr":
		return {"ok":false,"message":"未知的教学或章节签收项"}
	var port: Dictionary = _state(owner)
	if port.milestones.has(key):
		return {"ok":true,"duplicate":true}
	if TUTORIAL.has(key):
		owner.state.wallet.tickets = int(owner.state.wallet.get("tickets",0)) + 5
	else:
		port.coupons["SSR"] = {"pool":_settings().tactical.SSR.duplicate(true),"claimed":""}
	port.milestones[key] = true
	return {"ok":true,"milestone":key}

static func apply_chapter(owner, number: int) -> Dictionary:
	if number < 1 or number > 5:
		return {"ok":false,"message":"未登记的章节"}
	var port: Dictionary = _state(owner)
	var key := str(number)
	if port.chapters.has(key):
		return {"ok":true,"duplicate":true}
	var award: Dictionary = _settings().chapters[number-1]
	var deposit: Dictionary=port.get("chapter_parts",{}).get(key,{})
	var balance := {}
	for field: String in award:
		balance[field]=int(award[field])-int(deposit.get(field,0))
	_grant_budget(owner,balance,"first-five-chapter-%d"%number)
	port.chapters[key] = award.duplicate(true)
	if number == 2:
		port.coupons["UR"] = {"pool":_settings().tactical.UR.duplicate(true),"claimed":""}
	return {"ok":true,"award":balance,"chapter":number}

static func apply_chapter_part(owner, number: int) -> Dictionary:
	if number<1 or number>5: return {"ok":false,"message":"未登记的章节"}
	var port: Dictionary=_state(owner)
	var key:=str(number)
	if port.chapters.has(key) or port.get("chapter_parts",{}).has(key): return {"ok":true,"duplicate":true}
	var award: Dictionary=_settings().chapters[number-1]
	var part := {}
	for field: String in award: part[field]=floori(float(award[field])*0.5)
	_grant_budget(owner,part,"first-five-mid-chapter-%d"%number)
	port.get_or_add("chapter_parts",{})[key]=part.duplicate(true)
	return {"ok":true,"award":part,"chapter":number}

static func _grant_budget(owner, award: Dictionary, key: String) -> void:
	var resources: Dictionary=owner.state.home_v1.resources
	resources.building_material=int(resources.get("building_material",0))+int(award.material)
	owner.state.wallet.credits=int(owner.state.wallet.credits)+int(award.silver)
	Growth.new(owner).grant(key,int(award.xp))

func _open() -> Dictionary:
	var saved: Dictionary = account.state.get(KEY,{})
	var chapters: Dictionary = account.state.get("progression",{}).get("story_canon_v2",{}).get("chapters",{})
	var earned: Array[int] = []
	var legacy_complete: bool = bool(chapters.get("chapter-01",{}).get("complete",false)) and not bool(chapters.get("first-five-01",{}).get("complete",false)) and not saved.get("chapters",{}).has("1")
	for n in range(1,6):
		var id := "first-five-%02d"%n
		var completed := bool(chapters.get(id,{}).get("complete",false))
		if completed and not saved.get("chapters",{}).has(str(n)):
			earned.append(n)
	if not saved.is_empty() and earned.is_empty() and not legacy_complete:
		return {"ok":true}
	var before: Dictionary = account.state.duplicate(true)
	_state(account)
	if legacy_complete:
		account.state[KEY].chapters["1"]={"imported_complete":true,"xp":0,"material":0,"silver":0}
	for n in earned:
		apply_chapter(account,n)
	return account._commit(before,"港务账已登记")

func _balance(port: Dictionary, resource: String) -> int:
	if WALLET.has(resource):
		return int(account.state.wallet.get(WALLET[resource],0))
	return int(account.state.home_v1.resources.get(resource,0))

func _post(port: Dictionary, values: Dictionary, multiplier: int = 1) -> void:
	for resource: String in values:
		var value := _balance(port,resource) + int(values[resource])*multiplier
		if WALLET.has(resource):
			account.state.wallet[WALLET[resource]] = value
		else:
			account.state.home_v1.resources[resource] = value

func _cost_text(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for resource: String in values:
		parts.append("%d%s"%[int(values[resource]),MEASURES[resource]])
	return "、".join(parts)

func _shortage(port: Dictionary, cost: Dictionary, multiplier: int=1) -> String:
	for resource: String in cost:
		if _balance(port,resource) < int(cost[resource])*multiplier:
			return "%s还缺 %d"%[MEASURES[resource],int(cost[resource])*multiplier-_balance(port,resource)]
	return ""

func _action(list: Array, id: String, title: String, detail: String, reason: String="") -> void:
	list.append({"id":id,"title":title,"detail":detail,"enabled":reason.is_empty(),"reason":reason})

func _tier() -> int:
	for building: Dictionary in account.state.home_v1.buildings:
		if str(building.get("kind",""))=="hq": return clampi(int(building.get("level",1)),1,5)
	return 1

func _recipes(tier: int) -> Array:
	var rows: Array = config.production.duplicate(true)
	var spec: Dictionary = config.port_tiers[tier-1]
	for i in rows.size():
		rows[i].seconds=int(spec.seconds[i])
		if rows[i].id=="salvage": rows[i].output.building_material=int(spec.material)
		if rows[i].id=="market": rows[i].output.silver=int(spec.silver)
	return rows

func _capacities(tier: int) -> Dictionary:
	var limits: Array = config.port_tiers[tier-1].cap
	return {"building_material":int(limits[0]),"food":int(limits[1]),"fuel":int(limits[2]),"ammunition":int(limits[3]),"silver":int(limits[4])}

func _production_batches(port: Dictionary, recipe: Dictionary) -> int:
	var batches := floori(259200.0/int(recipe.seconds))
	var limits := _capacities(_tier())
	for resource: String in recipe.output:
		var space := maxi(0,int(limits[resource])-_balance(port,resource))
		batches = mini(batches,floori(float(space)/int(recipe.output[resource])))
	for resource: String in recipe.input:
		batches = mini(batches,floori(float(_balance(port,resource))/int(recipe.input[resource])))
	return batches

func _ready_batches(job: Dictionary, at: int) -> int:
	var elapsed := maxi(0,at-int(job.start))
	return mini(int(job.batches),floori(float(elapsed)/int(job.seconds))) - int(job.claimed)

func _service_day(at: int) -> int:
	# Port service orders turn over at 05:00 in UTC+8.
	return floori(float(at+10800)/86400.0)

func _view(port: Dictionary, at: int) -> Dictionary:
	var balances := {}
	var actions := []
	var orders := []
	var tier := _tier()
	var caps := _capacities(tier)
	var awaiting := {}
	for resource: String in MEASURES:
		balances[resource] = _balance(port,resource)
		awaiting[resource] = maxi(0,int(balances[resource])-int(caps[resource]))
	var kit: Dictionary = config.construction
	var unavailable := _shortage(port,kit.input)
	for resource: String in kit.output:
		if int(account.state.home_v1.resources.get(resource,0))+int(kit.output[resource])>20000: unavailable="家园施工料仓已满"
	_action(actions,"building_supplies","配制家园施工料包","20通用材、50银 → 25浮材、10合金、5能源、5岛屿补给",unavailable)
	for recipe: Dictionary in _recipes(tier):
		var id := str(recipe.id)
		var job: Dictionary = port.jobs.get(id,{})
		if job.is_empty():
			var batches := _production_batches(port,recipe)
			var detail := "每批%d分钟产%s；排入%d批，最长72小时"%[ceili(float(recipe.seconds)/60),_cost_text(recipe.output),batches]
			if not recipe.input.is_empty():
				detail += "；每批预付"+_cost_text(recipe.input)
			_action(actions,"start/"+id,str(recipe.name)+"排程",detail,"原料或仓位不足" if batches==0 else "")
		else:
			var ready := _ready_batches(job,at)
			var remaining := maxi(0,int(job.start)+(int(job.claimed)+1)*int(job.seconds)-at)
			orders.append({"title":str(recipe.name),"remaining_seconds":remaining,"completed":ready,"claimed":int(job.claimed),"total":int(job.batches)})
			_action(actions,"collect/"+id,"入库 · "+str(recipe.name),"可领%d批，已领%d/%d"%[ready,int(job.claimed),int(job.batches)],"本批还需%d秒"%remaining if ready==0 else "")
			_action(actions,"cancel/"+id,"结束排程 · "+str(recipe.name),"结清完成批次，只退未完成批次的预付款")
	var lease: Dictionary = port.charter
	if lease.is_empty():
		_action(actions,"charter","租用港务运输艇","60银 · 两格货舱，可往返承接码头民用合同",_shortage(port,{"silver":60}))
	elif not lease.get("voyage",{}).is_empty():
		var voyage: Dictionary = lease.voyage
		var remaining := maxi(0,int(voyage.due)-at)
		orders.append({"title":voyage.name,"remaining_seconds":remaining})
		_action(actions,"deliver","签收返港运单",str(voyage.name)+" · 依出港时锁定的清单收货","还有%d秒到港"%remaining if remaining>0 else "")
	else:
		var fellow:=Academy.assigned(account,port)
		var day:=_service_day(at)
		for contract: Dictionary in config.contracts:
			var why := _shortage(port,{"fuel":contract.fuel,"food":contract.food})
			var duty_cost:=Academy.check_departure(account,port,day,at)
			if not duty_cost.is_empty():why=duty_cost
			if int(lease.hull)<int(contract.wear): why="船体状况不足，请先维修"
			if int(port.get("contract_dates",{}).get(contract.id,-1))>=_service_day(at): why="今日已受托，次日05:00更新"
			var label:="%d格 · %d秒 · %d油 %d粮 · 得%d银 %d材 %d训练记录；航损%d%%"%[contract.cargo,Research.civilian_duration(port.get("research",{}),contract),contract.fuel,contract.food,contract.fee,contract.material,contract.records,contract.wear]
			if not fellow.is_empty():label+=" · "+str(config.tactical.SR.get(fellow,fellow))+"值班"+("，30体力／见习补贴" if Academy.stipend_due(port,day) else "，今日补贴已签收")
			_action(actions,"sail/"+str(contract.id),str(contract.name),label,why)
		var repair := ceili(float(100-int(lease.hull))*int(config.charter.repair_base)/100.0)
		if repair>0: _action(actions,"repair","整修运输艇","船况%d%% → 100%%，%d通用建材"%[int(lease.hull),repair],_shortage(port,{"building_material":repair}))
		_action(actions,"return","归还港务艇","检查船况并交回；损伤由承租方修复","请先付清维修" if repair>0 else "")
	if not bool(port.beginner_done):
		var need := "常驻券不足" if int(account.state.wallet.get("tickets",0))<1 else ""
		_action(actions,"draw/tactical","新手合作 · 战术娘","消耗1券 · SR 86%% / SSR 12%% / UR 2%%；两向共享，距UR至多%d抽"%(20-int(port.draws)),need)
		_action(actions,"draw/ship","新手合作 · 舰娘","消耗1券 · R 75%% / SR 20%% / SSR 3%% / UR 2%%；两向共享，距UR至多%d抽"%(20-int(port.draws)),need)
	for rarity: String in port.coupons:
		var voucher: Dictionary = port.coupons[rarity]
		if not str(voucher.claimed).is_empty(): continue
		for id: String in voucher.pool:
			var owned: bool = account.state.get("home_v1",{}).get("units",{}).has(id)
			_action(actions,"select/"+rarity+"/"+id,"%s 自选 · %s"%[rarity,voucher.pool[id]],"本人成长印记 ×1" if owned else "登记本人及首个完整连")
	for ship_id in account.formation:
		var ship: Dictionary = account.state.owned.get(ship_id,{})
		if ship.is_empty(): continue
		var reason := _shortage(port,{"silver":50})
		if int(account.state.wallet.get("materials",0)) < 1: reason="缺基础航海记录"
		if int(ship.get("level",0))>=Growth.new(account).cap(ship): reason="本阶段已满，请先在舰娘档案突破"
		_action(actions,"train/"+str(ship_id),"航海训练 · "+str(account._cards.get(ship_id,{}).get("name",ship_id)),"1训练记录、50银，计入该舰现有养成档案",reason)
	var research: Dictionary=port.get("research",{})
	if research.is_empty():research=Research.initial()
	Research.new(self).append_view(port,research,at,actions,orders)
	var fellow:=Academy.profile(self,port,str(research.selected_sr),Research.rules)
	return {"ok":true,"tier":tier,"balances":balances,"capacities":caps,"awaiting_storage":awaiting,"actions":actions,"orders":orders,"chapter_claims":port.chapters.duplicate(true),"training_records":int(account.state.wallet.get("materials",0)),"charter":lease.duplicate(true),"last_delivery":port.last_delivery.duplicate(true),"deliveries":int(port.deliveries),"coupons":port.coupons.duplicate(true),"milestones":port.milestones.duplicate(true),"research_stock":research.stock.duplicate(true),"samples":research.samples.duplicate(true),"selected_fellow":fellow}

func overview(at: int=-1) -> Dictionary:
	var opened := _open()
	if not opened.get("ok",false): return opened
	return _view(account.state[KEY],int(Time.get_unix_time_from_system()) if at<0 else at)

func _ingredient_job(port: Dictionary, action: String, recipe: Dictionary, at: int) -> String:
	var id := str(recipe.id)
	if action=="start":
		var batches := _production_batches(port,recipe)
		_post(port,recipe.input,-batches)
		port.jobs[id]={"start":at,"seconds":recipe.seconds,"batches":batches,"claimed":0,"input":recipe.input.duplicate(true),"output":recipe.output.duplicate(true)}
		return "%s已排入%d批"%[recipe.name,batches]
	var job: Dictionary = port.jobs[id]
	var ready := _ready_batches(job,at)
	_post(port,Research.reduced_output(port.get("research",{}),job,job.output,ready))
	job.claimed=int(job.claimed)+ready
	if action=="cancel":
		_post(port,job.input,int(job.batches)-int(job.claimed))
	if action=="cancel" or int(job.claimed)==int(job.batches): port.jobs.erase(id)
	return "%s已结清%d批%s"%[recipe.name,ready,"，未开完的批次已退款" if action=="cancel" else ""]

func _roster_award(port: Dictionary, id: String, name_text: String, tactical: bool) -> String:
	var owned: bool
	if tactical:
		var home = load("res://scripts/home_service.gd").new(account)
		owned=home.state().units.has(id)
		home._own_unit(id)
		if not owned: port.companies[id]=[id+"/c0-1"]
	else:
		owned=account.state.owned.has(id)
		if not owned: account.state.owned[id]=account._new_owned(id)
	if owned:
		port.imprints[id]=int(port.imprints.get(id,0))+1
		return name_text+" · 本人印记＋1"
	return name_text+" · "+("首连已到港" if tactical else "舰体已到港")

func _ship_candidates(rarity: String) -> Array:
	var result := []
	var target: String = {"R":"common","SR":"elite","SSR":"rare","UR":"ur"}[rarity]
	for card: Dictionary in account.catalog:
		var id := str(card.id)
		if not bool(card.get("playable",false)) or not bool(card.get("recruitable",true)): continue
		if rarity=="UR":
			if config.ship_ur.has(id): result.append(id)
		elif account._rarity(card)==target and not id.begins_with("CAS-"): result.append(id)
	return result

func _draw(port: Dictionary, tactical: bool) -> String:
	var random := RandomNumberGenerator.new()
	random.seed=int(account.state.get("draw_seed",11092026))+149827
	if port.has("rng"): random.state=int(port.rng)
	var roll := random.randi_range(1,100)
	var rarity := "UR" if roll<=2 else ("SSR" if roll<=(14 if tactical else 5) else ("SR" if tactical or roll<=25 else "R"))
	if int(port.draws)>=19: rarity="UR"
	elif int(port.ssr_pity)>=9 and rarity!="UR": rarity="SSR"
	var candidates: Array = config.tactical[rarity].keys() if tactical else _ship_candidates(rarity)
	if candidates.is_empty(): return ""
	var id := str(candidates[random.randi_range(0,candidates.size()-1)])
	var label_text := str(config.tactical[rarity][id]) if tactical else str(account._cards[id].name)
	port.rng=str(random.state)
	port.draws=int(port.draws)+1
	port.ssr_pity=0 if rarity in ["SSR","UR"] else int(port.ssr_pity)+1
	port.beginner_done=rarity=="UR"
	port.history.append({"id":id,"rarity":rarity,"direction":"tactical" if tactical else "ship"})
	account.state.wallet.tickets=int(account.state.wallet.tickets)-1
	return rarity+" "+_roster_award(port,id,label_text,tactical)

func execute(action_id: String, request_id: String, at: int=-1) -> Dictionary:
	if request_id.is_empty(): return account._fail("操作缺少回执编号")
	var opened := _open()
	if not opened.get("ok",false): return opened
	var signature: Array = [KEY,action_id]
	if action_id.begins_with("train/"): signature=["train_material",action_id.trim_prefix("train/"),1,1]
	var replay: Dictionary = account._request(request_id,signature)
	if not replay.is_empty(): return replay
	if not account.state.get("active_run",{}).is_empty(): return account._fail("请先返港办理")
	var now := int(Time.get_unix_time_from_system()) if at<0 else at
	var port: Dictionary = account.state[KEY]
	var valid: Dictionary = {}
	for action: Dictionary in _view(port,now).actions:
		if str(action.id)==action_id:
			valid=action
			break
	if valid.is_empty(): return account._fail("当前没有这项可办业务")
	if not valid.enabled: return account._fail(str(valid.reason))
	var before: Dictionary = account.state.duplicate(true)
	var parts := action_id.split("/")
	var message: String = str(valid.title)
	match parts[0]:
		"research","module":
			var research: Dictionary=port.get_or_add("research",Research.initial())
			message=Research.new(self).apply(port,research,parts,now,request_id)
		"building_supplies":
			var kit: Dictionary = config.construction
			_post(port,kit.input,-1)
			var stock: Dictionary=account.state.home_v1.resources
			for resource: String in kit.output:
				stock[resource]=int(stock.get(resource,0))+int(kit.output[resource])
			message="施工料已移交家园，可在岛上选址建造或升级现有设施"
		"start","collect","cancel":
			for recipe: Dictionary in _recipes(_tier()):
				if str(recipe.id)==parts[1]:
					message=_ingredient_job(port,parts[0],recipe,now)
					break
		"charter":
			_post(port,{"silver":int(config.charter.fee)},-1)
			port.charter={"id":request_id,"hull":int(config.charter.hull),"capacity":int(config.charter.capacity),"voyage":{}}
			message="运输艇已交接 · 两格货位可安排民用委托"
		"sail":
			for contract: Dictionary in config.contracts:
				if str(contract.id)==parts[1]:
					_post(port,{"fuel":contract.fuel,"food":contract.food},-1)
					port.charter.voyage=contract.duplicate(true)
					port.charter.voyage.merge({"due":now+Research.civilian_duration(port.get("research",{}),contract),"manifest":request_id})
					Academy.dispatch(account,port,port.charter.voyage,_service_day(now),now)
					port.get_or_add("contract_dates",{})[contract.id]=_service_day(now)
					message="已出港 · "+str(contract.name)
					break
		"deliver":
			var voyage: Dictionary = port.charter.voyage
			_post(port,{"silver":voyage.fee,"building_material":voyage.material})
			account.state.wallet.materials=int(account.state.wallet.get("materials",0))+int(voyage.get("records",0))
			port.charter.hull=int(port.charter.hull)-int(voyage.wear)
			port.deliveries=int(port.deliveries)+1
			port.last_delivery={"manifest":voyage.manifest,"name":voyage.name,"silver":voyage.fee,"material":voyage.material,"records":voyage.get("records",0),"at":now}
			var fellow_feedback:=Academy.receive(account,port,voyage,now)
			if voyage.has("fellow"):port.last_delivery.fellow=voyage.fellow
			port.charter.voyage={}
			message="%s签收 · 入库%d材、%d银"%[voyage.name,voyage.material,voyage.fee]+fellow_feedback
		"repair":
			var material := ceili(float(100-int(port.charter.hull))*int(config.charter.repair_base)/100.0)
			_post(port,{"building_material":material},-1)
			port.charter.hull=100
			message="已支付%d材，船况恢复"%material
			if not port.milestones.has("tutorial_preparation"):
				apply_milestone(account,"tutorial_preparation")
				message+=" · 首次整备，常驻券＋5"
		"return":
			port.charter={}
			message="承租艇已完好归还"
		"select":
			var coupon: Dictionary = port.coupons[parts[1]]
			coupon.claimed=parts[2]
			message=_roster_award(port,parts[2],str(coupon.pool[parts[2]]),true)
		"draw":
			message=_draw(port,parts[1]=="tactical")
			if message.is_empty(): return account._fail("当前档位缺少可用身份，本次未扣券")
		"train":
			return account.train_material(parts[1],1,1,request_id)
	return account._commit(before,message,{"action_id":action_id})
