extends RefCounted
## Account research and physical sample commissioning. Historic cards remain independent.
const KEY := "first_five_port_v1"
const FILE := "res://data/first-five-research.json"
const Academy := preload("res://scripts/first_five_academy.gd")
const SHIP_UR := ["IBS-U-USN-GEARING","IBS-U-USN-ERMA-WORCESTER","IBS-U-USN-ERMA-DES-MOINES","IBS-U-USN-ERMA-IOWA","IBS-U-USN-MIDWAY"]
static var rules: Dictionary = {}
var harbor
var account

func _init(service) -> void:
	harbor=service
	account=service.account
	if rules.is_empty(): rules=JSON.parse_string(FileAccess.get_file_as_string(FILE))

static func initial() -> Dictionary:
	return {"built":{},"batches":{},"stock":{"ur":0,"sr":0},"windows":[],"research_carry":{},
		"selected_sr":"","sr_projects":{},"constellations":{},"study_target":"",
		"samples":{},"calibrators":0,"sample_receipts":{},"modules":{},"sequence":0,
		"adviser":"","selected_module":""}

func _known() -> Dictionary:
	var result: Dictionary={}
	for id: String in account.state.get("home_v1",{}).get("units",{}):
		for pool: Dictionary in harbor.config.tactical.values():
			if not pool.has(id):continue
			var credential: Dictionary=account.state.home_v1.units[id].get("civilian_fellowship",{})
			result[id]=str(pool[id])+(" · "+str(credential.certificate.title) if credential.get("equipped",false) and credential.has("certificate") else "")
	for id: String in account.state.owned:
		result[id]=account._cards.get(id,{}).get("name",id)
	return result

func _ur(id: String) -> bool:
	if harbor.config.tactical.UR.has(id): return true
	return account.state.owned.has(id) and SHIP_UR.has(id)

func _add(rows: Array, id: String,title: String,detail: String,why: String="") -> void:
	harbor._action(rows,id,title,detail,why)

func append_view(port: Dictionary,r: Dictionary,now: int,rows: Array,jobs: Array) -> void:
	var people := _known()
	for type: String in rules.lines:
		var line: Dictionary=rules.lines[type]
		var title:=str(line.name)
		var built: int=int(r.built.get(type,-1))
		if built<0:
			var cost:={"building_material":line.setup_material,"silver":line.setup_silver}
			_add(rows,"research/build/"+type,"安装"+title+"工位","%s，施工%d小时"%[harbor._cost_text(cost),line.setup_hours],harbor._shortage(port,cost))
			continue
		if built>now:
			jobs.append({"title":title+"安装","remaining_seconds":built-now})
			continue
		var job: Dictionary=r.batches.get(type,{})
		if job.is_empty():
			for mode: String in line.modes:
				var recipe: Array=line.modes[mode]
				var cost:={"building_material":recipe[1],"silver":recipe[2]}
				var affordable:=mini(floori(float(harbor._balance(port,"building_material"))/int(recipe[1])),floori(float(harbor._balance(port,"silver"))/int(recipe[2])))
				var count:=mini(floori(168.0/int(recipe[0])),affordable)
				var mode_name:="标准" if mode=="normal" else "高负荷"
				_add(rows,"research/start/"+type+"/"+mode,title+" · "+mode_name,"%s/批，%d小时，排入%d批；库存%d%s。"%[harbor._cost_text(cost),recipe[0],count,int(r.stock[type]),line.item],"库存不足一批" if count<=0 else "")
		else:
			var ready:=harbor._ready_batches(job,now) as int
			var left:=maxi(0,int(job.start)+(int(job.claimed)+1)*int(job.seconds)-now)
			jobs.append({"title":title,"remaining_seconds":left})
			_add(rows,"research/claim/"+type,"领取"+str(line.item),"已完成可领%d，港内库存%d"%[ready,int(r.stock[type])],"下一批还需%d秒"%left if ready==0 else "")
			_add(rows,"research/stop/"+type,"暂停"+title,"完成件入库，尚未完成的批次退还原料")
	if int(r.stock.ur)>=int(rules.lines.ur.quota):
		for id: String in people:
			if _ur(id) and int(r.constellations.get(id,0))<6:
				_add(rows,"research/sync/"+id,"校准同调 · "+str(people[id]),"120份成果登记本人命座 +1，现有%d/6"%int(r.constellations.get(id,0)))
	for id: String in port.imprints:
		if people.has(id) and int(port.imprints[id])>0 and int(r.constellations.get(id,0))<6:
			_add(rows,"research/imprint/"+id,"使用本人印记 · "+str(people[id]),"本人命座 +1，现有%d/6"%int(r.constellations.get(id,0)))
	for id: String in people:
		if harbor.config.tactical.SR.has(id) and int(r.built.get("sr",-1))>=0 and id!=r.selected_sr:
			_add(rows,"research/choose/"+id,"研修对象 · "+str(people[id]),"选用这名已取得的原生SR，其他学员的已交付项目继续保留")
	var student:=str(r.selected_sr)
	if people.has(student):
		var project: Dictionary=r.sr_projects.get(student,{})
		var phase:=int(project.get("phase",0))
		if phase<3:
			var units: int=[28,56,28][phase]
			var reason: String=harbor._shortage(port,{"building_material":200,"silver":1000})
			if int(r.stock.sr)<units: reason="还缺%d研修资料"%(units-int(r.stock.sr))
			_add(rows,"research/submit/"+student,"交付研修 · "+str(people[student]),"第%d/3阶段 · %d资料、200材、1000银；本人成果保留"%( [phase+1,units] ),reason)
		else:
			var material:=int(rules.install[student])
			_add(rows,"research/record/"+student,"领取研修档案 · "+str(people[student]),"112资料已交齐。港务结业可办理个人证章（%d材%d银，2小时）。"%[material,material*5],"档案已领取" if bool(project.get("record",false)) else "")
		Academy.append(harbor,port,r,student,rules,now,rows,jobs)
	_module_view(port,r,people,rows)

func _module_view(port: Dictionary,r: Dictionary,people: Dictionary,rows: Array) -> void:
	var target:=str(r.study_target)
	for set_id: String in rules.sets:
		if set_id!=target:
			_add(rows,"module/target/"+set_id,"遗迹委托 · "+str(rules.sets[set_id]),"下一次自有舰队海域打捞，带回一件新发现的单格普通实物交样；目前%d份"%int(r.samples.get(set_id,0)))
	if not target.is_empty():
		var count:=int(r.samples.get(target,0))
		var recent: Dictionary=harbor.account.latest_receipt().get("research_sample",{})
		var progress:="%s样本%d/5 · 校材%d。取消后恢复完整入仓。"%[rules.sets[target],count,int(r.calibrators)]
		if recent.get("set","")==target:
			progress+=" 最近返港收到1样本、4校材"+("及1件模组" if recent.has("module_id") else "")+"。"
		_add(rows,"module/off","取消定向取样",progress)
		_add(rows,"module/bonus","停用第二件送检" if r.get("bonus",true) else "启用第二件送检","标准/高风险按25%/40%鉴定额外成品，需另带回一件可送检单格实物。近岸额外成品率0%。")
	if not target.is_empty() and int(r.samples.get(target,0))>=5:
		for slot: String in rules.slots:
			for i in 2:
				_add(rows,"module/craft/"+target+"/"+slot+"/"+str(i),"制造 · %s/%s"%[rules.slots[slot],rules.stats[slot][i]],"%s样本×5，固定岗位和主词条，另外生成两个不同的副词条"%rules.sets[target])
	for id: String in r.modules:
		var item: Dictionary=r.modules[id]
		if id!=r.selected_module:
			_add(rows,"module/inspect/"+id,"检视 · %s %s+%d"%[rules.sets[item.set],rules.slots[item.slot],item.level],str(item.main)+" · "+str(id))
	var selected:=str(r.selected_module)
	if not r.modules.has(selected): return
	var item: Dictionary=r.modules[selected]
	var magnitude: float = (1.0 if item.main=="标记保留" else 4.0)*(.4+.05*int(item.level))
	var current_subs:=PackedStringArray()
	for sub: Dictionary in item.substats:
		current_subs.append("%s %.2f%%"%[sub.stat,float(sub.permille)*(.4+.05*int(item.level))*.1])
	var detail:="%s / %s / +%d · %s %.2f%s · %s"%[rules.sets[item.set],rules.slots[item.slot],item.level,item.main,magnitude,"秒" if item.main=="标记保留" else "%","、".join(current_subs)]
	var reason: String=harbor._shortage(port,{"silver":20})
	if int(r.calibrators)<2: reason="需要2校材"
	if int(item.level)>=12: reason="已强化至＋12"
	_add(rows,"module/improve/"+selected,"强化选中模组",detail+"；20银、2校材",reason)
	_add(rows,"module/lock/"+selected,"解锁模组" if item.locked else "锁定模组",detail)
	for person: String in people:
		if person!=str(item.owner):
			_add(rows,"module/equip/"+selected+"/"+person,"装配 · "+str(people[person]),"同岗位旧件回仓；该实例只交给一人")
	if not str(item.owner).is_empty():_add(rows,"module/remove/"+selected,"卸下模组",str(people.get(item.owner,item.owner)))
	if people.has(item.owner) and str(r.get("adviser",""))!=str(item.owner):
		_add(rows,"module/advise/"+str(item.owner),"港务排程签审 · "+str(people[item.owner]),"后续民用运输委托使用这位顾问的装载、作业与归航套效；每次离港冻结工时")
	_add(rows,"module/dismantle/"+selected,"分解模组","回收%d校材，不退银"%(4+int(item.level)),"请先解锁并卸下" if item.locked or not str(item.owner).is_empty() else "")

func apply(port: Dictionary,r: Dictionary,parts: PackedStringArray,now: int,request: String) -> String:
	if parts[0]=="module": return _module_apply(port,r,parts,request)
	if parts[1] in ["assign","release","term","lesson","certify","graduate","plain","badge"]:
		return Academy.apply(harbor,port,parts,now,rules)
	var key:=str(parts[2])
	match parts[1]:
		"build":
			var line: Dictionary=rules.lines[key]
			harbor._post(port,{"building_material":line.setup_material,"silver":line.setup_silver},-1)
			r.built[key]=now+3600*int(line.setup_hours)
			return "施工已排入工位"
		"start":
			var recipe: Array=rules.lines[key].modes[parts[3]]
			var count:=mini(floori(168.0/int(recipe[0])),mini(floori(float(harbor._balance(port,"building_material"))/int(recipe[1])),floori(float(harbor._balance(port,"silver"))/int(recipe[2]))))
			var spend:={"building_material":recipe[1],"silver":recipe[2]}
			harbor._post(port,spend,-count)
			var job:={"start":now,"seconds":int(recipe[0])*3600,"batches":count,"claimed":0,"input":spend,"window":r.windows.size()}
			r.windows.append({"kind":key,"start":now,"end":now+count*int(job.seconds)})
			r.batches[key]=job
			return "已预付%d批；完成后成果可领"%count
		"claim","stop":
			var job: Dictionary=r.batches[key]
			var ready:=harbor._ready_batches(job,now) as int
			r.stock[key]=int(r.stock[key])+ready
			job.claimed=int(job.claimed)+ready
			if parts[1]=="stop":
				harbor._post(port,job.input,int(job.batches)-int(job.claimed))
				r.windows[int(job.window)].end=mini(now,int(r.windows[int(job.window)].end))
			if parts[1]=="stop" or int(job.claimed)==int(job.batches):r.batches.erase(key)
			return "%d份成果已入库"%ready
		"sync","imprint":
			if parts[1]=="sync":r.stock.ur=int(r.stock.ur)-120
			else:port.imprints[key]=int(port.imprints[key])-1
			r.constellations[key]=int(r.constellations.get(key,0))+1
			var person: Dictionary=account.state.home_v1.units.get(key,account.state.owned.get(key,{}))
			person.first_five_constellation=int(r.constellations[key])
			return "本人同调登记至 C%d；当前战斗沿用原有舰卡及连队模板"%int(r.constellations[key])
		"choose":
			r.selected_sr=key
			return "已选择研修对象"
		"submit":
			var project: Dictionary=r.sr_projects.get_or_add(key,{"phase":0,"record":false})
			var amount: int=[28,56,28][int(project.phase)]
			r.stock.sr=int(r.stock.sr)-amount
			harbor._post(port,{"building_material":200,"silver":1000},-1)
			project.phase=int(project.phase)+1
			return "本人研修交付 %d/3"%int(project.phase)
		"record":
			r.sr_projects[key].record=true
			account.state.home_v1.units[key]["research_dossier"]="sr-112"
			return "三阶段档案已签收；原生身份及现有作战编制保留"
	return ""

func _module_apply(port: Dictionary,r: Dictionary,parts: PackedStringArray,request: String) -> String:
	var key:=str(parts[2]) if parts.size()>=3 else ""
	match parts[1]:
		"target","off":
			r.study_target=key
			return "下一航次合同已更新"
		"bonus":
			r.bonus=not bool(r.get("bonus",true))
			return "已更新下一航次可交样本的上限"
		"craft":
			var slot:=str(parts[3])
			var main:=str(rules.stats[slot][int(parts[4])])
			r.samples[key]=int(r.samples[key])-5
			var rng:=RandomNumberGenerator.new()
			rng.seed=hash([account.state.get("draw_seed",0),request,int(r.sequence)+1])
			var id:=_manufacture(r,key,slot,main,rng)
			r.selected_module=id
			return "模组已登记："+main+"："+"/".join(r.modules[id].sub_labels)
		"inspect": r.selected_module=key
		"improve":
			r.calibrators=int(r.calibrators)-2
			harbor._post(port,{"silver":20},-1)
			r.modules[key].level=int(r.modules[key].level)+1
		"lock": r.modules[key].locked=not bool(r.modules[key].locked)
		"equip":
			var item: Dictionary=r.modules[key]
			for other: Dictionary in r.modules.values():
				if other.owner==parts[3] and other.slot==item.slot: other.owner=""
			item.owner=parts[3]
		"remove": r.modules[key].owner=""
		"advise": r.adviser=key
		"dismantle":
			r.calibrators=int(r.calibrators)+4+int(r.modules[key].level)
			r.modules.erase(key)
			r.selected_module=""
	return "模组档案已更新"

static func _manufacture(r: Dictionary,set_id: String,slot: String,main: String,rng: RandomNumberGenerator) -> String:
	r.sequence=int(r.sequence)+1
	var id:="module-%d"%int(r.sequence)
	var pool: Array=[]
	for pair: Array in rules.stats.values():
		for candidate: String in pair:
			if candidate!=main and candidate!="标记保留": pool.append(candidate)
	var subs: Array=[]
	var labels: Array=[]
	for i in 2:
		var stat: String=pool.pop_at(rng.randi_range(0,pool.size()-1))
		var permille: int=[5,10,15][rng.randi_range(0,2)]
		subs.append({"stat":stat,"permille":permille})
		labels.append("%s %.1f%%"%[stat,permille/10.0])
	r.modules[id]={"id":id,"set":set_id,"slot":slot,"main":main,"substats":subs,"sub_labels":labels,"level":0,"owner":"","locked":false}
	return id

static func civilian_duration(r: Dictionary, contract: Dictionary) -> int:
	var base_time:=int(contract.seconds)
	var owner_id:=str(r.get("adviser",""))
	if owner_id.is_empty():return base_time
	var load_reduction:=0.0
	var productivity:=0.0
	var return_pieces:=0
	for item: Dictionary in r.get("modules",{}).values():
		if str(item.owner)!=owner_id:continue
		if item.set=="return":return_pieces+=1
		var value:=(.4+.05*int(item.level))*.04
		if item.main=="装载工时":load_reduction=maxf(load_reduction,value)
		if item.main=="任务作业效率":productivity=maxf(productivity,value)
		for sub: Dictionary in item.substats:
			var factor: float=float(sub.permille)*(.4+.05*int(item.level))/1000.0
			if sub.stat=="装载工时":load_reduction=maxf(load_reduction,factor)
			if sub.stat=="任务作业效率":productivity=maxf(productivity,factor)
	if return_pieces>=2:load_reduction=maxf(load_reduction,.08)
	var handling:=float(base_time)*.60
	var rate:=minf(1.50,(1.0+productivity)/(1.0-load_reduction))
	return ceili(base_time-handling+handling/rate)

## The caller has verified the extraction. Surrender a new one-cell ordinary
## item for the sample, and a second only for a successful optional appraisal.
static func settle_samples(owner,active: Dictionary,items: Array) -> Dictionary:
	var port: Dictionary=owner.state.get(KEY,{})
	var r: Dictionary=port.get("research",{})
	var target:=str(active.get("research_target",""))
	var run:=str(active.get("run_id",""))
	if run.is_empty() or not target in ["shore","survey","return","hold"] or r.is_empty() or r.sample_receipts.has(run) or str(active.get("mode",""))!="salvage" or str(active.get("content",""))!="salvage-v4":
		return {}
	var carried: Array=active.get("cargo_transfer_v1",{}).get("items",[])
	var candidates: Array=[]
	for item: Dictionary in items:
		var id:=str(item.get("id",""))
		if id.is_empty() or item.get("placement")==null or item.get("shape",[]).size()!=1 or not str(item.get("kind","")) in ["alloy","scrap"]: continue
		if carried.any(func(old):return str(old.get("id",""))==id): continue
		candidates.append(item)
	if candidates.is_empty():return {}
	var first: Dictionary=candidates[0]
	items.erase(first)
	r.samples[target]=int(r.samples.get(target,0))+1
	r.calibrators=int(r.calibrators)+4
	var record:={"lot_id":first.id,"set":target,"run_id":run,"samples":1,"calibrators":4}
	if bool(active.get("research_bonus",false)) and candidates.size()>1:
		var rng:=RandomNumberGenerator.new()
		rng.seed=hash([int(active.get("seed",0)),run,target])
		var chance: int={"calm":0,"standard":25,"hazard":40}.get(str(active.get("cargo_v4",{}).get("difficulty","")),0)
		if rng.randi_range(0,99)<chance:
			if rules.is_empty():rules=JSON.parse_string(FileAccess.get_file_as_string(FILE))
			var extra: Dictionary=candidates[1]
			items.erase(extra)
			var slots: Array=rules.slots.keys()
			var slot: String=slots[rng.randi_range(0,slots.size()-1)]
			var main: String=rules.stats[slot][rng.randi_range(0,1)]
			record["bonus_lot_id"]=extra.id
			record["module_id"]=_manufacture(r,target,slot,main,rng)
	r.sample_receipts[run]=record
	return record

## Foregone output applies only when the original material/market workshop
## actually worked during the research interval. No second warehouse debit.
static func reduced_output(r: Dictionary,job: Dictionary,output: Dictionary,ready: int) -> Dictionary:
	var result: Dictionary={}
	if ready<=0:return result
	var begin:=int(job.start)+int(job.claimed)*int(job.seconds)
	var end:=begin+ready*int(job.seconds)
	for resource: String in output:
		var quantity:=int(output[resource])*ready
		if resource in ["building_material","silver"] and not r.is_empty():
			var integral:=int(r.research_carry.get(resource,0))
			for interval: Dictionary in r.windows:
				var overlap:=maxi(0,mini(end,int(interval.end))-maxi(begin,int(interval.start)))
				integral+=overlap*(36 if interval.kind=="ur" else 18)*(5 if resource=="silver" else 1)
			quantity=maxi(0,quantity-floori(float(integral)/86400))
			r.research_carry[resource]=integral%86400
		result[resource]=quantity
	return result
