extends SceneTree
const Account=preload("res://scripts/economy.gd")
const Port=preload("res://scripts/first_five_port_economy.gd")
var failures:=PackedStringArray()
var checks:=0
var sequence:=0
var harbor

func check(success: bool,label: String) -> void:
	checks+=1
	if not success:
		failures.append(label)
		push_error(label)

func act(action: String,clock: int) -> void:
	sequence+=1
	var result: Dictionary=harbor.execute(action,"qa-fellow-%d"%sequence,clock)
	check(result.get("ok",false),action+" "+str(result.get("message","")))

func _initialize() -> void:
	var dir:=OS.get_temp_dir().path_join("cas-fellow-%d"%OS.get_process_id())
	var path:=dir.path_join("account.json")
	var account=Account.new(path)
	account.new_profile()
	harbor=Port.new(account)
	var now:=int(Time.get_unix_time_from_system())
	harbor.overview(now)
	var home=load("res://scripts/home_service.gd").new(account)
	home._own_unit("MCP-011")
	home._own_unit("MCP-034")
	account.state.home_v1.resources.building_material=1300
	account.state.wallet.credits=10000
	account.state.wallet.materials=0
	var port: Dictionary=account.state[Port.KEY]
	var initial_count:int=account.state.home_v1.units.size()
	act("research/build/sr",now)
	now+=7200
	act("research/choose/MCP-011",now)
	check(harbor.overview(now).selected_fellow.level==1,"untrained actual role")
	act("research/assign/MCP-011",now)
	act("charter",now)
	var stamina:int=account.state.stamina.value
	act("sail/post",now)
	check(account.state.stamina.value==stamina-30,"first duty reserves thirty actual stamina")
	act("research/choose/MCP-034",now+1)
	act("research/assign/MCP-034",now+1)
	act("deliver",now+30)
	check(harbor.overview(now+31).selected_fellow.assignments.is_empty(),"a changed student cannot claim another person's frozen slip")
	act("research/choose/MCP-011",now+32)
	act("research/assign/MCP-011",now+32)
	act("sail/medical",now+33)
	act("deliver",now+90)
	check(port.pages==6 and port.seals==2 and account.state.wallet.materials==21,"two valid deliveries one daily stipend")
	check(harbor.overview(now+91).selected_fellow.assignments.size()==2,"two actual signed reports on the same day")
	for day in range(1,5):
		act("sail/post",now+86400*day)
		act("deliver",now+86400*day+30)
	now+=4*86400+31
	check(port.pages==30 and port.seals==10 and account.state.wallet.materials==97,"five dispatches fund full original training stock")
	var silver:int=account.state.wallet.credits
	var material:int=account.state.home_v1.resources.building_material
	for level in [20,40,60]:act("research/term/MCP-011/"+str(level),now)
	for skill in [2,3,4,5,6]:act("research/lesson/MCP-011/"+str(skill),now)
	check(silver-int(account.state.wallet.credits)==1500 and material-int(account.state.home_v1.resources.building_material)==90,"Lv60 and skill6 exactly cost 90 material and 1500 silver")
	check(port.pages==6 and port.seals==4 and account.state.wallet.materials==7,"no duplicated training credits or receipts")
	check(not harbor.execute("research/certify/MCP-011","early-fellow",now).ok,"research dossier required")
	port.research.stock.sr=112
	for phase in 3:act("research/submit/MCP-011",now)
	act("research/record/MCP-011",now)
	var prior_silver:int=account.state.wallet.credits
	var prior_mat:int=account.state.home_v1.resources.building_material
	act("research/certify/MCP-011",now)
	check(prior_silver-int(account.state.wallet.credits)==60 and prior_mat-int(account.state.home_v1.resources.building_material)==12,"named certificate is actually paid")
	check(not harbor.execute("research/graduate/MCP-011","one-second-early",now+7199).ok,"two real hours gate collection")
	act("research/graduate/MCP-011",now+7200)
	var card: Dictionary=harbor.overview(now+7200).selected_fellow
	check(card.graduated and card.equipped and card.card_label=="灯塔联络员" and ResourceLoader.exists(card.portrait),"visible credential, unique portrait and equipment")
	check(card.certificate.evidence.post.manifest!=card.certificate.evidence.medical.manifest and card.certificate.evidence.post.person==card.id,"individual physical certificate retains two distinct source receipts")
	check(not harbor.execute("research/graduate/MCP-011","again-fellow",now+7300).ok and initial_count==account.state.home_v1.units.size(),"cannot issue twice and no extra person created")
	act("research/plain/MCP-011",now+7301)
	check(harbor.overview(now+7301).selected_fellow.card_label=="港务结业生","unequip changes visible collection title")
	act("research/badge/MCP-011",now+7302)
	var reload=Account.new(path)
	check(reload.load_state().ok and Port.new(reload).overview(now+7303).selected_fellow.certificate.id=="harbor-fellow/MCP-011","same original identity after reloading")
	var record_dir:=OS.get_environment("CAS_FELLOWSHIP_ARTIFACTS")
	if not record_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(record_dir)
		var output:=FileAccess.open(record_dir.path_join("fellowship-receipt.json"),FileAccess.WRITE)
		var actual: Dictionary=Port.new(reload).overview(now+7303).selected_fellow
		output.store_string(JSON.stringify({"checks":checks,"failures":failures,"source":"temporary ordinary-account profile; service clocks advanced for multi-day research and timed certification","person":actual.id,"name":actual.name,"level":actual.level,"skill":actual.skill,"title":actual.card_label,"credential":actual.certificate,"portrait":actual.portrait,"ownership_count_unchanged":initial_count==reload.state.home_v1.units.size(),"pages_remaining":actual.pages,"seals_remaining":actual.seals,"record":"civilian fellowship","combat_ssr":false}, "  "))
		output.close()
	for ext in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path+ext):DirAccess.remove_absolute(path+ext)
	DirAccess.remove_absolute(dir)
	print("First-five fellowships: %d checks, %d failures"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
