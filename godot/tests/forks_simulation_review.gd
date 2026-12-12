extends SceneTree
const Game = preload("res://scripts/forks/simulation.gd")
const Roster = preload("res://scripts/forks/roster.gd")
const Terrain = preload("res://scripts/forks/terrain.gd")
var errors := 0
func check(ok: bool, detail: String) -> void:
	if not ok:
		printerr(detail)
		errors += 1

func _initialize() -> void:
	var layout := Terrain.layout()
	var rows := Roster.rows()
	var by_id := {}
	for r in rows: by_id[r.id] = r
	check(by_id.size()==88,"roster")
	var pair := [by_id["MCP-034"],by_id["MCP-001"]]
	var champion := Game.new()
	champion.setup(layout,pair)
	for p in layout.plots + [layout.farm,layout.village]:
		var path := champion._road(layout.port,p)
		check(path.size()>1 and path.back().is_equal_approx(p),"road "+str(p))
	for i in range(0,rows.size(),2):
		var game := Game.new()
		game.setup(layout,rows.slice(i,i+2))
		game.action("auto")
		while game.active(): game.step()
		check(game.phase=="won" and game.rescued==7,"auto %d / %s"%[i,game.phase])
		if i==0: print("AUTO ",game.ticks," ",game.light," ",game.cleared," ",game.record)
	champion.action("start")
	while champion.phase=="sail": champion.step()
	check(champion.phase=="landing","land")
	champion.action("build",0,"ward")
	champion.action("land")
	champion.action("move",0,"farm")
	for i in 35: champion.step()
	champion.action("move",0,"village")
	champion.action("move",1,"farm")
	for i in 130: champion.step()
	var resumed := Game.new()
	resumed.setup(layout,pair)
	check(resumed.replay(JSON.parse_string(JSON.stringify({"commands":champion.commands,"ticks":champion.ticks}))),"replay")
	check(resumed.units==champion.units and resumed.spirits==champion.spirits and resumed.builds==champion.builds,"identical")
	const Journal = preload("res://scripts/forks/journal.gd")
	var profile := OS.get_temp_dir().path_join("forks-save-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	var ids := [pair[0].id,pair[1].id]
	var journal := Journal.new()
	journal.open(profile)
	check(journal.save_run(champion,ids) and journal.retry(),"checkpoint and backup")
	var invalid := journal.data.duplicate(true)
	invalid.run.ids = 3
	var body := JSON.stringify(invalid)
	var file := FileAccess.open(journal.path,FileAccess.WRITE)
	file.store_string(JSON.stringify({"body":body,"hash":body.sha256_text()}))
	file.close()
	var recovered := Journal.new()
	recovered.open(profile)
	check(recovered.writable and recovered.warning!="" and recovered.data.run.ids==ids,"recover backup")
	check(not resumed.replay({"ticks":[],"commands":[]}),"reject malformed replay")
	while champion.active(): champion.step()
	recovered.writable = false
	check(not recovered.finish(champion,ids) and recovered.data.wins==1,"pending receipt")
	recovered.writable = true
	check(recovered.retry() and not recovered.finish(champion,ids),"save once")
	var receipt := Journal.new()
	receipt.open(profile)
	check(receipt.data.wins==1 and receipt.data.run.is_empty() and receipt.data.marks[ids[0]]==1,"persist receipt")
	for suffix in ["",".bak"]: DirAccess.remove_absolute(journal.path+suffix)
	print("MANUAL ",champion.phase," ",champion.ticks," ",champion.light," ",champion.record)
	check(champion.phase=="won","manual full run")
	var idle := Game.new()
	idle.setup(layout,pair)
	idle.action("start")
	while idle.active(): idle.step()
	idle.action("land")
	while idle.active(): idle.step()
	check(idle.phase=="lost" and idle.rescued==0,"idle failure")
	print("FORKS errors=",errors)
	quit(int(errors>0))
