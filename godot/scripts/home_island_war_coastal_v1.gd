extends RefCounted
## Explicit new procedural coast. Old island versions keep their own maps and ledger.
const VERSION:String="cas-island-war-coastal-v1"
const Coastal=preload("res://scripts/coastal_map_settings.gd")
const DATA:String="res://data/island-war-v4-published.json"
const DEPLOYABLES:Dictionary={
	"trench":{"name":"战壕","cost":{"scrap":30},"limit":10,"placement":"步兵可通行地面"},
	"house":{"name":"驻防民居","cost":{"scrap":45,"alloy":10},"limit":8,"placement":"步兵可通行地面"},
	"wall":{"name":"围墙","cost":{"scrap":30,"alloy":5},"limit":12,"placement":"步兵可通行地面"},
	"wire":{"name":"铁丝网","cost":{"scrap":15},"limit":12,"placement":"步兵可通行地面"},
	"land_mine":{"name":"地雷阵","cost":{"scrap":25,"alloy":20,"energy":10},"limit":12,"placement":"陆地通道"},
	"beach_position":{"name":"滩头阵地","cost":{"scrap":60,"alloy":40},"limit":8,"placement":"近岸陆地"},
	"sea_mine":{"name":"近海水雷","cost":{"scrap":35,"alloy":30,"energy":20},"limit":12,"placement":"岸外水域"}
}
const Core=preload("res://scripts/core_bridge.gd")
const Receipts=preload("res://scripts/island_account_receipt.gd")
var home
var account
var growth
var compact_battlefields:bool=false
func _init(owner,compact:bool=false)->void:
	compact_battlefields=compact
	home=owner;account=home.account;growth=load("res://scripts/home_development.gd").new(home,true)
func catalogue()->Array:
	if not FileAccess.file_exists(DATA):return []
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return raw.get("islands",raw.get("npc_islands",[])).duplicate(true) if raw is Dictionary else []
func npc(identity:String)->Dictionary:
	for row in catalogue():
		if str(row.get("id",row.get("npc_id","")))==identity:return row.duplicate(true)
	return {}
func _core_build()->String:
	if compact_battlefields:return Core.rts_sha()
	var path:String=OS.get_environment("CAS_SIM_PATH")
	if not path.is_empty() and FileAccess.file_exists(path):return FileAccess.get_sha256(path)
	var manifest:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://bin/core-current.json")) if FileAccess.file_exists("res://bin/core-current.json") else null
	return str(manifest.get("sha256",VERSION)) if manifest is Dictionary else VERSION
func _forts()->Array:
	var result:Array=[]
	var preview:Dictionary=home.geometry_v4();var grid:Dictionary=preview.get("construction_grid",{});var placement:Dictionary=preview.get("placement",{})
	if not bool(preview.get("ok",false)) or grid.is_empty() or placement.is_empty():return result
	var origin:Dictionary=grid.get("origin",{});var corner:Dictionary=placement.get("origin",{});var step:float=float(grid.get("cell_size_m",0))
	for building in home.state().buildings:
		var kind:String=str(building.kind)
		if not growth.FORT_KINDS.has(kind):continue
		var world:Vector2=Vector2(float(origin.get("x",0)),float(origin.get("y",0)))+(Vector2(float(building.cell.x),float(building.cell.y))+Vector2(.5,.5))*step
		result.append({"id":str(building.id),"kind":str(growth.FORT_KINDS[kind]),"level":int(building.level),"x":(world.x-float(corner.get("x",0)))/float(placement.width_m),"y":(world.y-float(corner.get("y",0)))/float(placement.height_m),"hp":int(building.get("hp",100))})
	return result
func _party(units:Array,ships:Array,preset:String,transports:Array,sandbox:bool=false)->Dictionary:
	var cap:int=home.v4_limit("roster_per_side")
	if cap<=0:return home._fail("新版部队目录尚未就绪")
	if units.is_empty() or units.size()>cap:return home._fail("请选择1至%d个已拥有的战术人格"%cap)
	var naval:Dictionary=home._ships(ships,preset) if not sandbox else _sandbox_ships(ships,preset)
	if not naval.get("ok",false):return naval
	var unique:Array=[];var ready:Array=[];var choices:Dictionary={};var selected:Array=[]
	for row in transports:
		if not row is Dictionary or not units.has(row.get("id")) or choices.has(row.get("id")):return home._fail("运输方案须与所选本人一一对应")
		choices[str(row.id)]=str(row.get("kind",""))
	if not transports.is_empty() and choices.size()!=units.size():return home._fail("固定投送配置须覆盖所选的每个战术人格")
	for identity in units:
		var id:String=str(identity)
		if not identity is String or unique.has(id) or not home.state().units.has(id) or home.v4_profile(id).is_empty():return home._fail("部队未拥有、重复或新版数据未就绪")
		var hp:float=home.condition(id)
		if hp<10:return home._fail("请先补充部队整备，最低需要10%")
		var option:Dictionary=home.v4_transport_option(id,str(choices.get(id,"")))
		if option.is_empty():return home._fail("本人的固定投送配置无效，不能自由替换登陆载具")
		for vehicle in home.v4_vehicle_profiles(id):
			if float(vehicle.hp_percent)<=0:return home._fail("%s第%d连的作战载具未整备，请先在部队档案维修"%[str(home.v4_profile(id).get("name",id)),int(vehicle.company)])
		unique.append(id);ready.append({"id":id,"hp":floor(hp*100.0)/100.0});selected.append({"id":id,"kind":str(option.kind)})
	return {"ok":true,"ships":naval.ships,"roster":unique,"unit_condition":ready,"vehicle_condition":home.v4_vehicle_condition(unique),"unit_growth":growth.growth_payload(unique),"company_transports":selected,"loaded_ammo":int(naval.loaded_ammo)}
func _sandbox_ships(ids:Array,preset:String)->Dictionary:
	var cap:int=home.v4_limit("ships_per_side")
	if cap<=0:return home._fail("新版载舰目录尚未就绪")
	if ids.is_empty() or ids.size()>cap or preset not in ["combat","balanced","transport"]:return home._fail("请选择1至%d艘自己的舰娘及运输计划"%cap)
	var unique:Array=[];var result:Array=[]
	for identity in ids:
		var id:String=str(identity)
		if not identity is String or unique.has(id) or not account.state.owned.has(id) or not bool(account._cards.get(id,{}).get("playable",false)):return home._fail("演习舰队必须使用自己已拥有的舰娘")
		var row:Dictionary=account.state.owned[id]
		if int(row.get("hp",100))<=0:return home._fail("请先修复无法行动的舰娘")
		unique.append(id);result.append({"id":id,"hp":clampi(int(row.get("hp",100)),0,100),"ammo":clampi(int(row.get("ammo",100)),0,100)})
	return {"ok":true,"ships":result,"loaded_ammo":0}
func prepare(mode:String,npc_id:String,units:Array=[],ships:Array=[],preset:String="balanced",transports:Array=[],seed_override:int=-1,deployable_override:Variant=null)->Dictionary:
	if mode not in ["raid","defense","exercise"]:return home._fail("请选择人机突袭、防御或自家演习")
	if mode!="exercise" and not home._idle():return home._fail("请先结束当前行动")
	if not bool(home.state().unlocked):return home._fail("请先完成海岛入驻引导")
	var target:Dictionary={} if mode=="exercise" else npc(npc_id)
	if mode!="exercise" and target.is_empty():return home._fail("新版人机岛屿目录尚未就绪")
	if mode in ["defense","exercise"] and not bool(home.geometry_v4().get("ok",false)):return home._fail("自己的岛屿地形尚未就绪，请稍后重试")
	var seed:int=seed_override if seed_override>=0 else int(home.state().seed) if mode in ["defense","exercise"] else int(target.get("seed",18031))
	var chosen_ships:Array=home.state().garrison.duplicate() if mode=="defense" else ships.duplicate()
	var chosen_units:Array=home.state().tactical_garrison.duplicate() if mode=="defense" else units.duplicate()
	var party:Dictionary=_party(chosen_units,chosen_ships,preset,transports,mode=="exercise")
	if not party.get("ok",false):return party
	var storage:Dictionary=growth.storage_profile()
	var island:Dictionary={"npc_id":npc_id,"island_level":growth.level() if mode in ["defense","exercise"] else int(target.get("level",1)),"unit_growth":party.unit_growth,"deployables":[]}
	var request:Dictionary={"op":"new_island_battle","version":VERSION,"mode":mode,"seed":seed,"ships":party.ships,"roster":party.roster,"unit_condition":party.unit_condition,"transport_preset":preset,"company_layout":home.COMPANY_LAYOUT,"company_transports":party.company_transports,"defense":[],"island":island}
	request["geography"]=Coastal.compact_geography(npc_id if mode=="raid" else "shoal_watch") if compact_battlefields else Coastal.geography()
	if request.geography.is_empty():return home._fail("本岛的海岸地形文件尚未就绪。")
	request["coastal_tuning"]=Coastal.COMBAT_TUNING
	request["vehicle_condition"]=party.vehicle_condition.duplicate(true)
	if mode in ["defense","exercise"]:
		island["forts"]=_forts();island["storage"]={};island["deployables"]=deployables() if deployable_override==null else deployable_override.duplicate(true)
		if not island.forts.any(func(building):return building.get("kind","")=="warehouse"):
			return home._fail("先到家园建设一座补给仓库，再开启本岛防御或无损演习。")
		for key in ["credits","scrap","alloy","protocols"]:island.storage[key]=int(storage.exposed.get(key,0))
	if mode=="exercise":
		var defender:Dictionary=_party(home.state().tactical_garrison,home.state().garrison,"balanced",[],true)
		if not defender.get("ok",false):return home._fail("先安排自己的驻防舰娘与战术部队，再开始无损演习")
		request["defender"]={}
		for key in ["ships","roster","unit_condition","vehicle_condition","unit_growth","company_transports"]:request.defender[key]=defender[key].duplicate(true)
	if mode=="raid" or compact_battlefields:
		var adapted:Dictionary=preload("res://scripts/coastal_battle_plan_v1.gd").adapt(request)
		if not adapted.get("ok",false):return adapted
		request=adapted.request
		if compact_battlefields and mode in ["defense","exercise"]:
			var plan=preload("res://scripts/coastal_battle_plan_v1.gd")
			var key: String="%s/%d"%[request.geography.id,clampi(int(request.island.island_level),1,5)]
			var placement:Dictionary=plan.previews[key].placement
			var legacy:Array=[]
			var fixtures:Array=[]
			for entry:Dictionary in request.island.deployables:
				if entry.kind in ["house","trench","wall","wire"]:
					fixtures.append({"id":entry.id,"kind":entry.kind,"x":placement.origin.x+entry.x*placement.width_m,"y":placement.origin.y+entry.y*placement.height_m})
				else:legacy.append(entry)
			request.island.deployables=legacy
			if not fixtures.is_empty():request["island_fixtures"]=fixtures
	var verifier=Core.new();var verified:Dictionary=verifier.request(request);verifier.close()
	if not verified.get("ok",false):return home._fail(str(verified.get("error","新版岛屿战配置检查失败")))
	var result:Dictionary={"ok":true,"request":request,"loaded_ammo":party.loaded_ammo,"storage":storage,"npc":target,"local_simulation":true,"exercise":mode=="exercise","preview":verified.get("data",{}).duplicate(true)}
	# The optional coastal campaign has its own ledger. Ordinary NPCs keep
	# the published island account rules when only their geography changes.
	if mode=="raid" and not compact_battlefields:
		var ledger=preload("res://scripts/sortie_ledger_v1.gd")
		var q=ledger.quote_for(request)
		result["sortie_quote"]={"total":q.total(),"rows":q.rows,"action_scope":"sortie_ledger_v1"}
	return result
func deployables()->Array:return home.state().get("defense_v2",{}).get("deployables",[]).duplicate(true)
func placement_preview(kind:String,x:float,y:float)->Dictionary:
	if not DEPLOYABLES.has(kind) or not is_finite(x) or not is_finite(y) or x<-.6 or x>1.2 or y<-.6 or y>1.2:return home._fail("请选择有效的布防类型和岛屿位置")
	var entries:Array=deployables();var count:int=0
	for row in entries:
		if str(row.kind)==kind:count+=1
		if Vector2(float(row.x),float(row.y)).distance_to(Vector2(x,y))<.025:return home._fail("此处已有防御部署，请选择旁边的位置")
	if count>=int(DEPLOYABLES[kind].limit):return home._fail("此类部署已达到本岛上限")
	var sequence:int=int(home.state().get("defense_v2",{}).get("sequence",0))+1
	var entry:Dictionary={"id":"home-defense-%d"%sequence,"kind":kind,"x":x,"y":y};entries.append(entry)
	var verified:Dictionary=prepare("exercise","",home.state().tactical_garrison,home.state().garrison,"balanced",[],-1,entries)
	if not verified.get("ok",false):return verified
	return {"ok":true,"entry":entry,"cost":DEPLOYABLES[kind].cost.duplicate(),"preview":verified.preview,"ready":home._idle() and growth._afford(DEPLOYABLES[kind].cost)}
func place(kind:String,x:float,y:float,request_id:String="",confirmed_cost:Dictionary={})->Dictionary:
	var replay:Dictionary=account._request(request_id,["home_defense_v4",kind,x,y])
	if not replay.is_empty():return replay
	if not home._idle():return home._fail("请先返航，再更改防御部署")
	var quote:Dictionary=placement_preview(kind,x,y)
	if not quote.get("ok",false):return quote
	if not quote.ready:return home._fail("建设资源不足")
	if not confirmed_cost.is_empty() and not home._same(confirmed_cost,quote.cost):return home._fail("费用已变化，请重新确认")
	var before:Dictionary=account.state.duplicate(true)
	if not home._charge(quote.cost):return home._fail("建设资源不足")
	home.state().get_or_add("defense_v2",{"sequence":0,"deployables":[]})
	home.state().defense_v2.sequence=int(home.state().defense_v2.sequence)+1;home.state().defense_v2.deployables.append(quote.entry)
	if compact_battlefields:home.state().defense_v2["geography_id"]=Coastal.compact_geography("shoal_watch").id
	return home._commit(before,str(DEPLOYABLES[kind].name)+"已布设",{"entry":quote.entry,"cost":quote.cost})
func remove(id:String,request_id:String="")->Dictionary:
	var replay:Dictionary=account._request(request_id,["home_defense_remove_v3",id])
	if not replay.is_empty():return replay
	if not home._idle():return home._fail("请先返航，再回收部署")
	var entries:Array=deployables()
	for row in entries:
		if str(row.id)!=id:continue
		var before:Dictionary=account.state.duplicate(true);entries.erase(row);home.state().defense_v2.deployables=entries
		return home._commit(before,"部署已撤除 · 不返还已投入材料",{"removed":id})
	return home._fail("该部署不存在")
func _native(serialized:String)->Dictionary:
	var verifier=Core.new();var response:Dictionary=verifier.request({"op":"load","serialized":serialized})
	var view:Dictionary=verifier.view.duplicate(true);verifier.close()
	if not response.get("ok",false):return home._fail("岛屿战快照无法通过原核校验")
	if str(view.get("island_war",{}).get("version",""))!=VERSION:return home._fail("战报不是本地岛屿战版本")
	return {"ok":true,"view":view}
func _matches(serialized:String,request:Dictionary)->bool:
	var saved:Variant=JSON.parse_string(serialized)
	if not saved is Dictionary or str(saved.get("version",""))!=VERSION or int(saved.get("seed",-1))!=int(request.seed):return false
	var expected:Dictionary=request.duplicate(true)
	for key in ["op","version","seed"]:expected.erase(key)
	return home._same(saved.get("config",{}),expected)
func begin(request:Dictionary,serialized:String)->Dictionary:
	if str(request.get("mode",""))=="exercise":return home._fail("无损演习必须使用独立会话，不绑定账号航次")
	if not home._idle():return home._fail("当前行动尚未结束")
	var ids:Array=[]
	for row in request.get("ships",[]):ids.append(str(row.get("id","")))
	var plan:Dictionary=prepare(str(request.get("mode","")),str(request.get("island",{}).get("npc_id","")),request.get("roster",[]),ids,str(request.get("transport_preset","")),request.get("company_transports",[]),int(request.get("seed",0)))
	if not plan.get("ok",false):return plan
	var supplied:Variant=request.get("unit_condition",[])
	if not supplied is Array or supplied.size()!=plan.request.unit_condition.size():return home._fail("部队整备配置不完整")
	for index in range(supplied.size()):
		var row:Variant=supplied[index]
		if not row is Dictionary or str(row.get("id",""))!=str(plan.request.unit_condition[index].id):return home._fail("部队整备身份不符")
		var hp:float=float(row.get("hp",-1))
		if not is_finite(hp) or hp<10 or hp>float(plan.request.unit_condition[index].hp)+.000001:return home._fail("不能提高本人实际整备率")
	plan.request.unit_condition=supplied.duplicate(true)
	if not home._same(request,plan.request):return home._fail("岛屿出航计划已变化，请重新确认")
	var proof:Dictionary=_native(serialized)
	if not proof.get("ok",false):return proof
	if float(proof.view.get("tick",-1))!=0 or proof.view.get("result")!=null:return home._fail("须使用尚未推进的岛屿战开局")
	if not _matches(serialized,request):return home._fail("岛屿战快照与出航配置不一致")
	var before:Dictionary=account.state.duplicate(true);growth.ensure();account.state.run_sequence=int(account.state.get("run_sequence",0))+1
	var run_id:String="island-%d-%d"%[int(account.state.run_sequence),int(request.seed)]
	var title:String=("防御模拟 · " if str(request.mode)=="defense" else "人机突袭 · ")+str(plan.npc.get("name",request.island.npc_id))
	var active:Dictionary={"run_id":run_id,"mode":"littoral","ruleset":VERSION,"stage_id":str(request.mode),"title":title,"request":request.duplicate(true),"snapshot":serialized,"fleet":ids.duplicate(),"home_frozen":{"units":home.state().units.duplicate(true),"ships":request.ships.duplicate(true),"resources":home.state().resources.duplicate(true),"loaded_ammo":int(plan.loaded_ammo),"borrowed_tutorial":false,"loan_units":[],"loan_ships":[],"storage":plan.storage.duplicate(true)},"home_replay":{"initial_snapshot":serialized,"initial_request":request.duplicate(true),"local_simulation":true,"core_version":_core_build()}}
	account.state.wallet.ammo_stock=int(account.state.wallet.ammo_stock)-int(plan.loaded_ammo)
	for row in request.ships:account.state.owned[str(row.id)].ammo=0
	# P2 sortie ledger v1: real raids reserve fuel/ammo/food/credits under the
	# run id; a retry of the same run never deducts twice.
	if str(request.mode)=="raid" and not compact_battlefields:
		var ledger=preload("res://scripts/sortie_ledger_v1.gd")
		var q=ledger.quote_for(request)
		var reserved:Dictionary=ledger.reserve(account.state,run_id,q)
		if not bool(reserved.get("ok")):account.state=before;return home._fail(str(reserved.get("message")))
		active["sortie_ledger"]={"action_id":run_id,"quote":q.total()}
	active.home_frozen["ammunition_by_ship"]=Receipts.loads(request)
	account.state.active_run=active
	return home._commit(before,"本地人机模拟已开始 · 实际弹药与损耗生效",active.duplicate(true))
func settle(view:Dictionary,serialized:String,abandon:bool=false,expected_run:String="")->Dictionary:
	if bool(view.get("island_war",{}).get("exercise",false)):return home._fail("无损演习不结算账号或奖励")
	var active:Dictionary=account.state.get("active_run",{})
	if active.is_empty() or (not expected_run.is_empty() and expected_run!=active.get("run_id","")):
		return Receipts.already_settled(account.state,VERSION,serialized,expected_run)
	if str(active.get("ruleset",""))!=VERSION:return home._fail("当前不是新版岛屿战")
	var proof:Dictionary=_native(serialized)
	if not proof.get("ok",false):return proof
	var actual:Dictionary=proof.view
	for key in ["littoral","ships","result","tick","island_war"]:
		if not home._same(actual.get(key),view.get(key)):return home._fail("结算必须使用同一原核战况")
	if not _matches(serialized,active.request):return home._fail("岛屿战报属于其他行动")
	var outcome:Dictionary=actual.get("littoral",{}).get("outcome",{}) if actual.get("littoral",{}).get("outcome") is Dictionary else {}
	if actual.get("result")==null or outcome.is_empty():return home._fail("请先完成原核行动或明确撤退")
	if abandon and not bool(outcome.get("abandoned",false)):return home._fail("请先执行原核撤退")
	var success:bool=bool(outcome.get("success",false)) and not bool(outcome.get("abandoned",false))
	var rewards:Dictionary=outcome.get("resources",{}).duplicate(true) if success else {}
	for key in rewards:
		if not home.RESOURCE_NAMES.has(key) or int(rewards[key])<0 or int(rewards[key])>10000:return home._fail("岛屿奖励超出有效范围")
	var plundered:Dictionary=actual.get("island_war",{}).get("outcome",{}).get("plundered",{})
	var losses:Dictionary={}
	if str(active.request.mode)=="defense":
		for key in plundered:
			if not home.RESOURCE_NAMES.has(key) or int(plundered[key])<0 or int(plundered[key])>int(active.home_frozen.storage.exposed.get(key,0)):return home._fail("掠夺超过出航时公示的可掠份额")
			losses[key]=Receipts.chargeable_loss(active.home_frozen.storage,home.state().resources,key,int(plundered[key]))
	var before:Dictionary=account.state.duplicate(true);var seen:Array=[];var now:int=home._now()
	var earned_xp:int=clampi(int(actual.get("island_war",{}).get("outcome",{}).get("unit_xp",0)),0,1000)
	for row in outcome.get("units",[]):
		var id:String=str(row.get("id",""))
		if not active.request.roster.has(id) or seen.has(id) or not home.state().units.has(id):account.state=before;return home._fail("战术本人战损记录不完整或重复")
		seen.append(id)
		var hp:float=clampf(float(row.get("recovered_hp_percent",row.get("hp_percent",0))),0,100)
		if not row.has("recovered_hp_percent") and (bool(row.get("missing",false)) or bool(row.get("incapacitated",false))):hp=0
		home.state().units[id].condition=hp;home.state().units[id].at=now
		if hp<=0:home.state().units[id].losses=int(home.state().units[id].get("losses",0))+1
		if float(actual.get("tick",0))>=15:growth._gain_xp(id,earned_xp)
	if seen.size()!=active.request.roster.size():account.state=before;return home._fail("本人战损未覆盖全部出动编制")
	var expected_vehicles:Dictionary={}
	for row in active.request.get("vehicle_condition",[]):expected_vehicles[str(row.id)+":"+str(int(row.company))]=row
	var vehicle_rows:Variant=outcome.get("vehicles",[])
	if not vehicle_rows is Array:account.state=before;return home._fail("作战载具返航记录无效，已保留航次")
	var returned_vehicles:Dictionary={}
	for row in vehicle_rows:
		var id:String=str(row.get("unit_id",""));var company:int=int(row.get("company",0));var key:String=id+":"+str(company)
		var hp:float=float(row.get("recovered_hp_percent",-1))
		if not expected_vehicles.has(key) or returned_vehicles.has(key) or not is_finite(hp) or hp<0 or hp>100:account.state=before;return home._fail("作战载具记录不完整或重复，已保留航次")
		returned_vehicles[key]=true
		home.state().units[id].get_or_add("vehicle_condition_v3",{})[str(company)]=hp
	if returned_vehicles.size()!=expected_vehicles.size():account.state=before;return home._fail("原核尚未完整提供逐连载具战损，已保留航次")
	var returned:int=0;seen.clear()
	var loaded_by_ship:Dictionary=active.home_frozen.get("ammunition_by_ship",Receipts.loads(active.request))
	for row in outcome.get("ships",[]):
		var id:String=str(row.get("id",""))
		if not active.fleet.has(id) or seen.has(id):account.state=before;return home._fail("舰娘返航记录身份不一致")
		seen.append(id);account.state.owned[id].hp=clampi(int(floor(float(row.get("hp_percent",0)))),0,100);account.state.owned[id].ammo=0
		returned+=Receipts.returned_units(row,loaded_by_ship,int(active.home_frozen.loaded_ammo)-returned)
	if seen.size()!=active.fleet.size():account.state=before;return home._fail("舰娘返航记录未覆盖全部舰只")
	account.state.wallet.ammo_stock=int(account.state.wallet.ammo_stock)+returned
	if str(active.request.mode)=="defense":
		var expected_forts:Array=active.request.get("island",{}).get("forts",[]);var fort_ids:Array=[]
		for fort in expected_forts:fort_ids.append(str(fort.id))
		var received:Array=[]
		for row in outcome.get("buildings",[]):
			var id:String=str(row.get("id",""));var hp:float=float(row.get("hp_percent",-1))
			if not fort_ids.has(id) or received.has(id) or not is_finite(hp) or hp<0 or hp>100:account.state=before;return home._fail("防御设施战损未完整覆盖原部署")
			received.append(id)
			for building in home.state().buildings:
				if str(building.id)==str(row.get("id","")):building.hp=clampi(int(floor(float(row.get("hp_percent",0)))),0,100)
		if received.size()!=fort_ids.size():account.state=before;return home._fail("原核尚未提供完整设施战损，已保留航次")
		var mine_state:Dictionary={}
		for row in actual.get("island_war",{}).get("deployables",actual.get("littoral",{}).get("land",{}).get("deployables",[])):mine_state[str(row.get("id",""))]=row
		var retained:Array=deployables()
		for entry in active.request.get("island",{}).get("deployables",[]):
			var id:String=str(entry.id)
			if not mine_state.has(id):account.state=before;return home._fail("原核尚未提供完整布防消耗，已保留航次")
			if bool(mine_state[id].get("active",false)) and float(mine_state[id].get("hp",0))>0:continue
			retained=retained.filter(func(row):return str(row.id)!=id)
		if home.state().has("defense_v2"):home.state().defense_v2.deployables=retained
		for key in losses:home.state().resources[key]=maxi(0,int(home.state().resources.get(key,0))-int(losses[key]))
	# P2 ledger v1: settle the raid reservation — full refund on failure,
	# repairs from real body losses on success (design §2 tuning start).
	var ledger_repairs:int=0
	if str(active.request.mode)=="raid" and active.has("sortie_ledger"):
		for row in outcome.get("units",[]):
			var pid:String=str(row.get("id",""))
			if not active.request.roster.has(pid):continue
			var card:Dictionary=home.latest_profile(pid)
			var companies:int=int(card.get("company_count",1));var people:int=int(card.get("personnel_per_company",6))
			var hp_row:float=clampf(float(row.get("recovered_hp_percent",row.get("hp_percent",0))),0,100)
			var ratio:float=maxf(0.0,(100.0-hp_row)/100.0-0.20)
			ledger_repairs+=int(ceil(12.0*float(companies)*float(people)*ratio))
		ledger_repairs=mini(ledger_repairs,400) if success else 0
		var ledger=preload("res://scripts/sortie_ledger_v1.gd")
		var settled_ledger:Dictionary=ledger.settle(account.state,str(active.sortie_ledger.action_id),success,{"materials":ledger_repairs})
		if not bool(settled_ledger.get("ok")):account.state=before;return home._fail(str(settled_ledger.get("message")))
	var award:Dictionary=Receipts.credit_award(home,rewards)
	var credited:Dictionary=award.credited
	var overflow:Dictionary=award.overflow
	var run_id:String=str(active.run_id)
	var replay:Dictionary={"run_id":run_id,"title":str(active.title),"mode":str(active.request.mode),"at":now,"success":success,"ruleset":VERSION,"core_version":str(active.home_replay.get("core_version",VERSION)),"local_simulation":true,"snapshot":serialized,"initial_snapshot":str(active.home_replay.initial_snapshot),"initial_request":active.request.duplicate(true),"resources":credited.duplicate(true),"losses":losses.duplicate(true)}
	if serialized.length()>8*1024*1024:
		replay.snapshot="";replay.initial_snapshot="";replay["replay_unavailable_reason"]="完整记录超过本地8MB录像上限；仅保留真实战报，不提供缺失过程的回放"
	home.state().development_v2.replays[run_id]=replay
	# Full recordings are deliberately bounded; older compact records remain honest about availability.
	while home.state().development_v2.replays.size()>8:
		var oldest:String=str(home.state().development_v2.replays.keys()[0]);home.state().development_v2.replays.erase(oldest)
	var receipt:Dictionary={"run_id":run_id,"mode":"littoral","ruleset":VERSION,"success":success,"borrowed":false,"home_tutorial_loan":false,"title":str(active.title),"return_route":"home","rewards":credited,"earned":rewards,"reward_overflow":overflow,"home_losses":losses,"units":outcome.units.duplicate(true),"ships":outcome.ships.duplicate(true),"ammo_loaded":int(active.home_frozen.loaded_ammo),"ammo_returned":returned,"request":active.request.duplicate(true),"replay_id":run_id,"local_simulation":true}
	receipt["vehicles"]=vehicle_rows.duplicate(true)
	receipt["account_snapshot_sha256"]=serialized.sha256_text()
	receipt["ammo_spent"]=int(active.home_frozen.loaded_ammo)-returned
	receipt["reported_home_losses"]=plundered.duplicate(true) if str(active.request.mode)=="defense" else {}
	if active.has("sortie_ledger"):receipt["sortie_ledger"]={"quote":active.sortie_ledger.quote,"repair_materials":ledger_repairs}
	home.state().records.append({"run_id":run_id,"mode":str(active.request.mode),"success":success,"at":now,"local_simulation":true})
	while home.state().records.size()>50:home.state().records.pop_front()
	account.state.settled[run_id]=receipt.duplicate(true);account.state.last_receipt_id=run_id;account.state.active_run={}
	return home._commit(before,"本地战报、本人战损与可掠物资已单次结算",{"receipt":receipt})
