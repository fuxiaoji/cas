extends SceneTree
const Account=preload("res://scripts/economy.gd")
const Port=preload("res://scripts/first_five_port_economy.gd")
const Research=preload("res://scripts/first_five_research.gd")
var failed := PackedStringArray()
var checks := 0
var serial := 0
var service

func verify(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failed.append(label)
		push_error(label)

func act(id: String,at: int) -> Dictionary:
	serial+=1
	var result: Dictionary=service.execute(id,"r"+str(serial),at)
	verify(bool(result.ok),id+" "+str(result.message))
	return result

func _initialize() -> void:
	var dir:=OS.get_temp_dir().path_join("cas-research-review-%d"%OS.get_process_id())
	var path:=dir.path_join("research.json")
	var a=Account.new(path)
	a.new_profile()
	service=Port.new(a)
	service.overview(100)
	var store: Dictionary=a.state.home_v1.resources
	store.building_material=30000
	a.state.wallet.credits=240000
	var home=load("res://scripts/home_service.gd").new(a)
	home._own_unit("MCP-011")
	home._own_unit("MCP-022")
	var r: Dictionary=a.state[Port.KEY].research
	var today:=16000
	act("research/build/ur",1000)
	act("research/build/sr",1000)
	verify(not service.execute("research/start/ur/normal","early",1001).ok,"construction required")
	act("research/choose/MCP-011",today)
	var materials:=int(store.building_material)
	var silver:=int(a.state.wallet.credits)
	for week in 17:
		var start:=today+week*604800
		act("research/start/ur/normal",start)
		verify(not service.execute("research/claim/ur","early-batch-%d"%week,start+86399).ok,"no fractional day output")
		act("research/claim/ur",start+604800)
	verify(r.stock.ur==119 and int(store.building_material)==materials-119*54 and int(a.state.wallet.credits)==silver-119*270,"119 standard batches and direct inputs")
	var t:=today+17*604800
	verify(not service.execute("research/sync/MCP-022","before120",t).ok,"119 cannot redeem")
	act("research/start/ur/intensive",t)
	act("research/stop/ur",t+64800)
	verify(r.stock.ur==120 and int(store.building_material)==materials-119*54-72,"last accelerated 18h batch with refund")
	act("research/sync/MCP-022",t+64801)
	verify(r.stock.ur==0 and r.constellations["MCP-022"]==1 and a.state.home_v1.units["MCP-022"].first_five_constellation==1,"one selected identity imprint")
	for week in 4:
		var start:=today+week*604800
		act("research/start/sr/normal",start)
		act("research/claim/sr",start+604800)
	verify(r.stock.sr==112,"112 in 28 productive days")
	for phase in 3: act("research/submit/MCP-011",t+64802+phase)
	act("research/record/MCP-011",t+64808)
	verify(r.stock.sr==0 and r.sr_projects["MCP-011"].record and a.state.home_v1.units["MCP-011"].research_dossier=="sr-112","SR dossier retained without false battle template")
	var alt_received:=Research.reduced_output({"windows":[{"kind":"ur","start":0,"end":86400},{"kind":"sr","start":0,"end":86400}],"research_carry":{}},{"start":0,"seconds":86400,"claimed":0},{"building_material":360,"silver":1800},1)
	verify(alt_received.building_material==306 and alt_received.silver==1530,"opportunity lost only from operating workshops")
	act("module/target/return",t)
	var item:={"id":"fresh","kind":"scrap","shape":[[0,0]],"placement":[0,0,0],"loot_id":"cult_processor"}
	var active:={"research_target":"return","run_id":"run-1","content":"salvage-v4","mode":"salvage","cargo_transfer_v1":{"items":[]}}
	for n in 5:
		active.run_id="run-"+str(n)
		var old:=item.duplicate(true)
		old.id="carried"
		active.cargo_transfer_v1.items=[old]
		var left:=item.duplicate(true)
		left.placement=null
		left.id="left"
		var large:=item.duplicate(true)
		large.id="large"
		large.shape=[[0,0],[1,0]]
		item.id="sample-"+str(n)
		var cargo := [old,left,large,item]
		var slip:=Research.settle_samples(a,active,cargo)
		verify(slip.get("lot_id","")==item.id and cargo.size()==3 and cargo[0].id=="carried","only fresh carried single cell is surrendered")
		verify(Research.settle_samples(a,active,cargo).is_empty(),"one sample per run")
	verify(r.samples["return"]==5 and r.calibrators==20,"five samples and calibrators")
	act("module/craft/return/supply/0",t)
	var id:=str(r.selected_module)
	verify(r.modules[id].main=="装载工时" and r.modules[id].substats.size()==2 and r.modules[id].substats[0].stat!=r.modules[id].substats[1].stat,"chosen main and two distinct substats")
	act("module/improve/"+id,t)
	act("module/equip/"+id+"/MCP-011",t)
	act("module/advise/MCP-011",t)
	verify(Research.civilian_duration(r,{"seconds":600})<600,"equipped logistics main shortens a civilian job")
	act("module/lock/"+id,t)
	act("module/off",t)
	verify(not service.execute("module/dismantle/"+id,"locked",t).ok,"locked or equipped item cannot be scrapped")
	act("module/remove/"+id,t)
	act("module/lock/"+id,t)
	act("module/dismantle/"+id,t)
	verify(r.modules.is_empty() and r.calibrators==23 and r.samples["return"]==0,"once only dismantle and rounded upgrade recovery")
	var disk=Account.new(path)
	verify(disk.load_state().ok and disk.state[Port.KEY].research.constellations["MCP-022"]==1 and disk.state[Port.KEY].research.sample_receipts.size()==5,"actual persisted awards")
	_test_receipts(a,r)
	for ext in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path+ext):DirAccess.remove_absolute(path+ext)
	DirAccess.remove_absolute(dir)
	print("First-five research: %d checks, %d failures"%[checks,failed.size()])
	quit(0 if failed.is_empty() else 1)

func _test_receipts(a,r: Dictionary) -> void:
	var series: int=0
	for scenario: Array in [["calm",0,24,true,false],["standard",0,24,true,true],["standard",25,39,true,false],["hazard",25,39,true,true],["hazard",40,99,true,false],["hazard",0,24,false,false]]:
		var run: String
		var rng:=RandomNumberGenerator.new()
		while true:
			series+=1
			run="receipt-%d"%series
			rng.seed=hash([0,run,"return"])
			var roll:=rng.randi_range(0,99)
			if roll>=int(scenario[1]) and roll<=int(scenario[2]):break
		var difficulty: String=scenario[0]
		var amount: int={"calm":750,"standard":1050,"hazard":1425}[difficulty]
		var actual_items: Array=[]
		for ix in 3:
			actual_items.append({"id":"lot-%d"%ix,"kind":"scrap","name":"拜教推理芯片","shape":[[0,0]],"kg":12,"loot_id":"cult_processor","value":amount,"placement":[ix,0,0]})
		a.state.active_run={"mode":"salvage","content":"salvage-v4","gameplay_profile":"cas-adventure-v2","run_id":run,"fleet":[],"cargo_v4":{"difficulty":difficulty},"research_target":"return","research_bonus":scenario[3]}
		var before: int=r.modules.size()
		var warehouse_count: int=a.state.get("cargo_stash",{}).get("items",[]).size()
		var invalid: Dictionary=a.settle_sortie({"run_id":run,"success":true,"loot":{"scrap":1},"ships":[],"cargo_items":actual_items})
		verify(not invalid.ok and r.modules.size()==before and not r.sample_receipts.has(run),"invalid manifest blocks all research awards")
		var outcome: Dictionary=a.settle_sortie({"run_id":run,"success":true,"loot":{"scrap":3},"ships":[],"cargo_items":actual_items})
		var summary: Dictionary=outcome.get("receipt",{}).get("research_sample",{})
		var bonus: bool=scenario[4]
		verify(outcome.ok and bool(summary.has("module_id"))==bonus and summary.get("lot_id","")=="lot-0","validated return and difficulty threshold "+difficulty)
		verify(int(r.modules.size())==before+int(bonus) and a.state.cargo_stash.items.size()==warehouse_count+2-int(bonus),"surrendered lots and returned inventory conserved")
		var retry: Dictionary=a.settle_sortie({"run_id":run})
		verify(retry.get("duplicate",false) and r.modules.size()==before+int(bonus),"duplicate terminal receipt preserves rolled reward")
