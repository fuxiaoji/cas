extends "res://tests/first_five_story_review.gd"
## UI coverage for genuine returned players. The input is a historical receipt's
## accompanying ordinary profile, copied verbatim to an isolated QA directory.
func selected_chapters()->Array:
	return Data.FIRST_FIVE.slice(1)

func run()->void:
	output_dir="res://../artifacts/first-five-story-returning/runtime-%s/"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	main_hash=FileAccess.get_sha256("user://cas_port_v1.json")
	backup_hash=FileAccess.get_sha256("user://cas_port_v1.json.bak")
	profile=ProjectSettings.globalize_path(output_dir+"ordinary.json")
	var source:=ProjectSettings.globalize_path("res://../artifacts/story-modernization-v3/runtime-10836/ordinary.json")
	if not check(DirAccess.copy_absolute(source,profile)==OK,"copy genuine prior ordinary profile"):await finish();return
	root.content_scale_size=Vector2i(1600,900);root.size=Vector2i(1280,720);root.position=Vector2i(6000,6000)
	var ready_boot:Array=[]
	boot=BootScene.instantiate();boot.profile_override=profile;boot.immersive_fullscreen=false
	boot.boot_completed.connect(func(result):ready_boot.append(result));root.add_child(boot)
	var timeout:int=Time.get_ticks_msec()+45000
	while ready_boot.is_empty() and Time.get_ticks_msec()<timeout:await process_frame
	if not check(not ready_boot.is_empty() and ready_boot[0].ok,"ordinary returning boot"):await finish();return
	app=boot.app;app.set_process(false);app.page_motion=false
	service=Service.new(app.economy);service.ensure()
	check(service.state().chapters["chapter-01"].complete and not service.state().chapters["first-five-02"].complete and service.available("first-five-02"),"legacy chapter one opens rewritten second chapter")
	full=true
	await walk()
	check(completed.size()==4,"returning account completes rewritten four chapters")
	await finish()
