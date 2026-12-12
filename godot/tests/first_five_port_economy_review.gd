extends SceneTree

const Economy = preload("res://scripts/economy.gd")
const Port = preload("res://scripts/first_five_port_economy.gd")
var failures := PackedStringArray()
var checks := 0

func check(value: bool, message: String) -> void:
	checks+=1
	if not value:
		failures.append(message)
		push_error(message)

func _initialize() -> void:
	var dir := OS.get_temp_dir().path_join("cas-port-review-%s"%OS.get_process_id())
	var account = Economy.new(dir.path_join("port.json"))
	check(account.new_profile().ok,"normal fresh profile")
	var original: Dictionary = account.state.wallet.duplicate(true)
	var port = Port.new(account)
	var first: Dictionary = port.overview(1000)
	check(first.ok and first.balances.building_material==300 and first.balances.silver==int(original.credits)+1500,"recovery budget")
	var stable: Dictionary = port.overview(1001)
	check(first.balances==stable.balances,"repeat overview preserves cash")
	check(port.execute("charter","rent",1000).ok and port.execute("charter","rent",1001).duplicate,"rent retry")
	check(port.execute("sail/post","send",1002).ok,"manifest reserved")
	check(not port.execute("deliver","too-early",1003).ok,"premature delivery rejected")
	check(not port.execute("sail/medical","second",1004).ok,"one vessel cannot take a second job")
	var restored=Economy.new(account.save_path)
	check(restored.load_state().ok,"reload civil voyage")
	account=restored
	port=Port.new(account)
	check(port.execute("deliver","confirm",1027).ok and port.execute("deliver","confirm",1028).duplicate,"delivery replay")
	var after: Dictionary=port.overview(1029)
	check(after.balances.food==29 and after.balances.building_material==306 and after.balances.silver==first.balances.silver+40,"actual contract net")
	check(not port.execute("sail/post","repeat-route",1029).ok,"single consignment per service day")
	check(not port.execute("return","return-damaged",1030).ok and port.execute("repair","repair",1030).ok and port.execute("return","return",1030).ok,"repair and return lease")
	check(port.overview(1030).balances.building_material==304,"repair paid two actual materials")
	var prior: Dictionary=port.overview(2000).balances
	for id in ["salvage","hydroponics","market","fuel","supply"]:
		check(port.execute("start/"+id,"start-"+id,2000).ok,"production start "+id)
	for id in ["salvage","hydroponics","market","fuel","supply"]:
		check(port.execute("collect/"+id,"collect-"+id,2000+259200).ok,"production collect "+id)
	var end: Dictionary=port.overview(2000+259200).balances
	check(end.building_material-prior.building_material==180 and end.silver-prior.silver==900 and end.food-prior.food==90 and end.fuel-prior.fuel==150 and end.ammunition-prior.ammunition==180,"72 hour gross/net")
	check(port.execute("start/supply","prepay",400000).ok and port.execute("cancel/supply","stop",400001).ok,"cancel prepaid order")
	check(port.overview(400001).balances==end,"unfinished prepaid order refunded once")
	var stock: Dictionary=account.state.home_v1.resources
	var scrap_before:=int(stock.scrap)
	check(port.execute("building_supplies","supplies").ok and stock.scrap==scrap_before+25 and stock.building_material==int(end.building_material)-20,"building materials exchanged into the real home store")
	check(port.execute("building_supplies","supplies").duplicate and stock.scrap==scrap_before+25,"construction grants unique")
	var captain: String = account.formation[0]
	var records_before: int = account.state.wallet.materials
	check(port.execute("train/"+captain,"train-port").ok and account.state.wallet.materials==records_before-1,"delivery-funded training uses shared roster")
	check(port.execute("train/"+captain,"train-port").duplicate and account.state.wallet.materials==records_before-1,"training idempotent after reload")
	for key in Port.TUTORIAL:
		Port.apply_milestone(account,key)
		Port.apply_milestone(account,key)
	check(account.state.wallet.tickets==int(original.tickets)+20,"four real-event tutorial awards")
	Port.apply_milestone(account,"ch2_rescue_ssr")
	var before: Dictionary=port.overview(500000).balances
	for chapter in range(1,6):
		if chapter!=3:
			var part: Dictionary=Port.apply_chapter_part(account,chapter)
			check(part.ok and int(part.award.silver)>0 and Port.apply_chapter_part(account,chapter).duplicate,"chapter mid-action budget "+str(chapter))
		Port.apply_chapter(account,chapter)
		check(Port.apply_chapter(account,chapter).duplicate,"chapter idempotency "+str(chapter))
		check(Port.apply_chapter_part(account,chapter).duplicate,"late replay has no cash "+str(chapter))
	check(account.save_state().ok,"commit chapter rewards")
	var earned: Dictionary=port.overview(500001).balances
	check(earned.silver-before.silver==26250 and earned.building_material-before.building_material==5250,"chapter budgets")
	check(account.player_profile().level==23 and account.player_profile().xp==190,"9100 commander XP")
	check(port.execute("select/SSR/MCP-301","SSR").ok and not port.execute("select/SSR/MCP-302","another").ok,"SSR choice voucher")
	check(port.execute("select/UR/MCP-022","UR").ok and account.state.home_v1.units.has("MCP-022"),"UR roster ownership")
	var beginner: Dictionary=account.state[Port.KEY]
	beginner.draws=19
	var tickets: int=int(account.state.wallet.tickets)
	check(port.execute("draw/ship","twenty").ok and account.state.wallet.tickets==tickets-1 and beginner.beginner_done,"20th shared draw")
	check(beginner.history[-1].id in port.config.ship_ur and account.state.owned.has(beginner.history[-1].id) and not port.execute("draw/tactical","extra").ok,"one real UR identity")
	check(port.execute("draw/ship","twenty").duplicate and account.state.wallet.tickets==tickets-1,"draw idempotency")
	var legacy=Economy.new(dir.path_join("legacy.json"))
	legacy.new_profile()
	legacy.state.progression={"story_canon_v2":{"chapters":{"chapter-01":{"complete":true},"chapter-02":{"complete":true}}}}
	var migrated: Dictionary=Port.new(legacy).overview(42)
	check(migrated.chapter_claims["1"].imported_complete and migrated.balances.building_material==300 and not migrated.chapter_claims.has("2"),"old completion imported without duplicate cash")
	var advanced=Economy.new(dir.path_join("mature.json"))
	advanced.new_profile()
	var harbor=Port.new(advanced)
	harbor.overview(1000)
	advanced.state.home_v1.buildings[0].level=4
	advanced.state.wallet.credits=10000
	var initial: Dictionary=harbor.overview(1000).balances
	for id in ["salvage","hydroponics","market","fuel","supply"]:
		check(harbor.execute("start/"+id,"start-"+id,1000).ok,"tier IV schedule "+id)
	for id in ["salvage","hydroponics","market","fuel","supply"]:
		check(harbor.execute("collect/"+id,"collect-"+id,260200).ok,"tier IV completed "+id)
	var final_state: Dictionary=harbor.overview(260200)
	check(final_state.tier==4 and int(final_state.balances.building_material)-int(initial.building_material)==1080 and int(final_state.balances.silver)-int(initial.silver)==5400,"actual home tier drives gross/net recipes")
	for base in ["port.json","legacy.json","mature.json"]:
		for ext in ["",".bak",".tmp"]:
			var path:=dir.path_join(base+ext)
			if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	print("First-five port economy: %d checks, %d failures"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
