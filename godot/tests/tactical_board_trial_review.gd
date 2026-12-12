extends SceneTree

const Trial = preload("res://scripts/tactical_board_trial.gd")
var count:=0
var failures:=0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,description:String)->void:
	count+=1
	if not ok:
		failures+=1
		push_error(description)

func run()->void:
	root.size=Vector2i(1600,900)
	var scene:Control=load("res://scenes/demos/tactical_board_trial.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	check(scene.identities.size()==27,"every published identity is selectable")
	var id:String=scene.identities[0].id
	var other_id:String=scene.identities[1].id
	scene.roster=[[id],[other_id]]
	scene._swap_sides()
	check(scene.roster==[[other_id],[id]],"side swap keeps the selected identities")
	scene._mirror_blue()
	check(scene.roster==[[other_id],[other_id]],"mirror enables symmetric character testing")
	scene._clear_rosters()
	check(scene.roster==[[],[]],"both rosters can be cleared")
	scene.tiles[1]=2
	scene._prepare_plain_arena()
	check(scene.tiles.all(func(tile:int):return tile==0),"plain arena removes every special board tile")
	scene.roster=[[id],[id]]
	scene._clear_board()
	scene._start()
	for i in Trial.MAX_TURNS:
		if scene.finished:break
		scene._step()
	check(scene.finished,"blank board reaches a result")
	check(scene.totals[0].attempts>0 and scene.totals[1].attempts>0,"both sides play")
	var first:Array=scene.history.duplicate()
	scene._reset()
	scene._start()
	for i in Trial.MAX_TURNS:
		if scene.finished:break
		scene._step()
	check(scene.history==first,"same seed reproduces the result")
	scene._reset()
	scene.tiles[1]=2
	scene.tiles[2]=5
	scene.tiles[7]=4
	scene._start()
	scene._step()
	check(scene.tokens[0].pos==Vector2i(1,0) and scene.tokens[0].rest==1,"slow square takes a board turn")
	check(scene.tokens[1].pos==Vector2i(7,0),"room tile can be occupied")
	scene._step()
	check(scene.tokens[0].pos==Vector2i(1,0),"rest turn consumed")
	scene._step()
	check(scene.live_tiles[2]==0 and scene.tiles[2]==5,"barrier consumed only in the match")
	scene._step()
	scene._step()
	scene._reset()
	check(scene.tiles[2]==5,"reset retains layout")
	scene.layout_path=OS.get_temp_dir().path_join("cas-arcade-board-review-%d.json"%OS.get_process_id())
	var arrangement:Array=scene.tiles.duplicate()
	scene._save_layout()
	scene._clear_board()
	scene._load_saved()
	check(scene.tiles==arrangement,"saved layout round-trips")
	DirAccess.remove_absolute(scene.layout_path)
	print("TACTICAL_BOARD_REVIEW ",count," checks / ",failures," failures")
	if OS.get_environment("CAS_BOARD_SCREENSHOT")!="":
		for i in 5:await process_frame
		scene._start()
		for i in 6:scene._step()
		for i in 5:await process_frame
		if DisplayServer.get_name()!="headless":
			root.get_texture().get_image().save_png(OS.get_environment("CAS_BOARD_SCREENSHOT"))
	quit(0 if failures==0 else 1)
