extends SceneTree

const Economy = preload("res://scripts/economy.gd")
const Story = preload("res://scripts/canon_story_service.gd")
const Main = preload("res://scenes/main.tscn")
const CHARTER_NODES = ["c2-patients","c3-two-routes","c4-signatures","c5-regional"]
var app
var story
var checks := 0
var failures: Array[String] = []
var output: String

func _initialize() -> void:
	run.call_deferred()

func check(result: bool, message: String) -> bool:
	checks += 1
	if not result:
		failures.append(message)
		push_error(message)
	return result

func scene_at(chapter: String, scene: String, line: int = 0) -> Control:
	story.state().selected=chapter
	story.chapter().node=scene
	story.chapter().line=line
	app.show_page("canon_story")
	await app.wait_for_page("canon_story")
	await process_frame
	return app.page.get_node_or_null("CanonStory")

func capture(name_text: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+name_text+".png")==OK,"capture "+name_text)

func run() -> void:
	output=ProjectSettings.globalize_path("res://../artifacts/first-five-polish-20261202/presentation-%d/"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_size=Vector2i(1600,900)
	root.size=Vector2i(1440,810)
	if DisplayServer.get_name()!="headless":root.position=Vector2i(5100,5100)
	var account=Economy.new(output+"review-profile.json")
	account.new_profile()
	app=Main.instantiate()
	app.economy=account
	app.boot_to_title=false
	app.immersive_fullscreen=false
	root.add_child(app)
	app.page_motion=false
	story=Story.new(account)
	story.ensure()

	var stage=await scene_at("first-five-01","v2c1-drifting")
	if check(stage!=null,"current first chapter opens the live stage"):
		var button:Button=stage.controls.get_node_or_null("ContinueStory")
		if check(button!=null,"live line has one explicit reading action"):
			var before:int=story.chapter().line
			button.pressed.emit()
			check(story.chapter().line==before and button.text.begins_with("继续"),"first press reveals without advancing")
			check(stage.get_node("Body").visible_characters==-1,"revealed text stays fully shaped")
			await capture("第一章-读完对白")
			var original_advance:Callable=stage.reader.advance
			# Model a failed write: the view remains on its current dialogue line.
			stage.reader.advance=func():pass
			button.pressed.emit()
			check(story.chapter().line==before,"a failed read advance keeps the current line")
			stage.reader.advance=original_advance
			button.pressed.emit()
			check(story.chapter().line==before+1 or story.node().id!="v2c1-drifting","the retry advances exactly once")
		app.page_motion=true
		var backdrop:TextureRect=stage.get_node("Backdrop")
		var next_image: String="res://assets/backgrounds/harbor-day-v2.png"
		if backdrop.get_meta("asset","")==next_image:next_image="res://assets/backgrounds/night-sea-v2.png"
		stage._show_backdrop(next_image,true)
		var outgoing:Node=stage.find_child("OutgoingStoryBackdrop",false,false)
		check(outgoing!=null and outgoing.get_index()<stage.get_node("Cast").get_index(),"a scene transition fades below the cast")
		stage._show_backdrop(next_image,true)
		check(outgoing==stage.find_child("OutgoingStoryBackdrop",false,false),"the same background does not restart the transition")
		await create_timer(.32).timeout
		check(not is_instance_valid(outgoing),"the outgoing artwork is released")
		app.set_meta("reduced_motion",true)
		stage._show_backdrop("res://assets/story/first-five-v3/c1-private-tea.png",true)
		check(stage.find_child("OutgoingStoryBackdrop",false,false)==null,"reduced motion skips the crossfade")
		app.set_meta("reduced_motion",false)
		app.page_motion=false

	stage=await scene_at("first-five-01","v2c1-breakout")
	if check(stage!=null,"first chapter mission opens"):
		var launch:Button=stage.controls.get_node_or_null("LaunchCanonAction")
		check(launch!=null and launch.text=="开始当前行动","mission labels the action before launch")
		await capture("第一章-行动目标")

	for index in CHARTER_NODES.size():
		var chapter: String="first-five-%02d"%(index+2)
		var scene: String=CHARTER_NODES[index]
		stage=await scene_at(chapter,scene)
		if not check(stage!=null,"chapter %d opens a charter level"%(index+2)):continue
		var next_step:Label=stage.controls.get_node_or_null("CharterNextStep")
		var progress:Label=stage.controls.get_node_or_null("CharterReceiptProgress")
		check(next_step!=null and not next_step.text.is_empty(),"sailing lead in or loading instruction "+scene)
		check(progress!=null and progress.text.begins_with("运单签收 0 / "),"initial receipts counter "+scene)
		await capture("第%d章-运单目标"%(index+2))

	var receipt:={"checks":checks,"failures":failures,"folder":output,"display":DisplayServer.get_name()}
	FileAccess.open(output+"receipt.json",FileAccess.WRITE).store_string(JSON.stringify(receipt,"\t"))
	app.core.close()
	app.queue_free()
	await process_frame
	print("FIRST_FIVE_CINEMATIC ",JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
