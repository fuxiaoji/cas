extends SceneTree
## Boot the live first-five route using an isolated save. The two late-choice
## fixtures exercise the log without pretending to have completed a mission.
const Boot = preload("res://scenes/first_five_boot.tscn")
const Data = preload("res://scripts/canon_story_data.gd")
const Service = preload("res://scripts/canon_story_service.gd")
const FIRST := "first-five-01"
var checks:=0
var failures:Array[String]=[]
var output:String
var boot
var app
var story
var stage

func _initialize()->void:
	_run.call_deferred()

func check(ok:bool, context:String)->bool:
	checks+=1
	if not ok:
		failures.append(context)
		push_error(context)
	return ok

func capture(slug:String)->void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+slug+".png")==OK,"capture "+slug)

func _run()->void:
	output=ProjectSettings.globalize_path("res://../artifacts/story-direction-20261212/%d-%d/"%[OS.get_process_id(),Time.get_unix_time_from_system()])
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_size=Vector2i(1600,900)
	root.size=Vector2i(1280,720)
	if DisplayServer.get_name()!="headless":root.position=Vector2i(5600,5600)
	check(_verify_data(),"direction sheet validation completed")
	boot=Boot.instantiate()
	boot.profile_override=output+"review.json"
	var results:Array=[]
	boot.boot_completed.connect(func(result):results.append(result))
	root.add_child(boot)
	var until:=Time.get_ticks_msec()+60000
	while results.is_empty() and Time.get_ticks_msec()<until:await process_frame
	if check(not results.is_empty() and results[0].ok,"ordinary boot with fresh local profile"):
		app=boot.app
		story=Service.new(app.economy)
		app.page_motion=false
		app.set_meta("reduced_motion",false)
		stage=app.page.get_node_or_null("CanonStory")
		if check(stage!=null and story.state().selected==FIRST and story.node().id=="v2c1-drifting","starts at the actual first line"):
			check(await _play_opening(),"normal route ends at the first real mission")
			check(await _check_answers(),"isolated late choice fixtures completed")
		app.core.close()
	boot.queue_free()
	await process_frame
	var receipt:={"checks":checks,"failures":failures,"display":DisplayServer.get_name(),"folder":output}
	FileAccess.open(output+"receipt.json",FileAccess.WRITE).store_string(JSON.stringify(receipt,"\t"))
	print("FIRST_CHAPTER_DIRECTION ",JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)

func _verify_data()->bool:
	var cues:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/story-first-five/chapter-one-cues.json"))
	var used:Dictionary={}
	for scene:Dictionary in Data.chapter(FIRST).scenes:
		for line:Dictionary in scene.get("lines",[]):
			if not line.has("cue_id"):continue
			var id:String=line.cue_id
			check(cues.has(id) and not used.has(id),"unique staging key "+id)
			used[id]=true
			for field:String in cues.get(id,{}):
				check(field in Data.CUE_FIELDS and line.get(field)==cues[id][field],"applied "+id+"."+field)
	check(used.size()==cues.size(),"no orphan staging keys")
	var sample:=[{"speaker":"ahe","text":"test","cue_id":"test"}]
	Data.apply_cues(sample,{"test":{"text":"wrong","if_choice":{},"speaker":"x","next":"x","tone":"calm"}})
	check(sample[0]=={"speaker":"ahe","text":"test","cue_id":"test","tone":"calm"},"directions cannot replace story data")
	for id:String in ["v2c1-drifting","v2c1-beacon","v2c1-wet-deck","v2c1-first-order","v2c1-after-breakout"]:
		var legacy:Dictionary=Data.scene("chapter-01",id)
		var current:Dictionary=Data.scene(FIRST,id)
		if id=="v2c1-first-order":
			check(legacy.lines.size()==current.lines.size() and legacy.next==current.next,"inherited handover keeps cursor and edge")
		for line:Dictionary in current.lines:
			if line.speaker in ["jintsu","drayton","perkins","fletcher"]:
				check(not line.get("source_text","").is_empty() and line.source_locale==("ja-JP" if line.speaker=="jintsu" else "en-US"),"bilingual "+id+" "+line.speaker)
	return true

func _open_log()->RichTextLabel:
	var button:Button=stage.controls.get_node("ReviewDialogue")
	button.pressed.emit()
	await process_frame
	await process_frame
	return app.modal.get_node("Transcript")

func _key(code:Key)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	root.push_input(event)
	event.pressed=false
	root.push_input(event)
	await process_frame

func _play_opening()->bool:
	var start:Dictionary=story.state().duplicate(true)
	var log_view:RichTextLabel=await _open_log()
	check(log_view.get_parsed_text().contains("木板") and not log_view.get_parsed_text().contains("星门"),"opening reveals no future line")
	var cursor:int=stage.get_node("Body").visible_characters
	await create_timer(.18).timeout
	check(cursor==stage.get_node("Body").visible_characters,"opening log pauses the typewriter")
	await _key(KEY_ESCAPE)
	await process_frame
	check(not is_instance_valid(app.modal) and story.state()==start,"Escape resumes exactly once without writes")
	check(root.gui_get_focus_owner()==stage.controls.get_node("ReviewDialogue"),"keyboard focus returns to the trigger")
	var count:=0
	for step in 80:
		if story.node().kind!="dialogue":break
		var before:int=story.chapter().line
		var id:String=story.node().id
		var line:Dictionary=story.visible_lines(story.node())[before]
		var advance:Button=stage.controls.get_node("ContinueStory")
		var body:RichTextLabel=stage.get_node("Body")
		if body.visible_characters!=-1:advance.pressed.emit()
		if not check(story.node().id==id and story.chapter().line==before and body.visible_characters==-1,"reveal only "+id+" #"+str(before)):return false
		match line.get("cue_id",""):
			"drift.warning":
				check(body.get_meta("chapter_text_effect")=="echo","unidentified voice has an echo")
				app.set_meta("reduced_motion",true)
			"drift.cut":
				check(body.get_meta("chapter_text_effect")=="none","reduced motion suppresses the echo")
				app.set_meta("reduced_motion",false)
			"rescue.three":
				await capture("01-rescue")
			"deck.extra":
				check(stage.get_node("Backdrop").get_meta("asset").ends_with("night-sea-v2.png"),"night remains until the return")
				check(stage.get_node("Cast").get_children().all(func(actor):return not actor.visible),"roll-call focuses on narration")
				await capture("02-roll-call")
			"chart.handover":
				check(advance.text.contains("查看归航任务"),"handover explicitly previews the mission")
				await capture("03-handover")
				log_view=await _open_log()
				var text:=log_view.get_parsed_text()
				check(text.contains("四十六") and text.contains("Three check-ins") and not text.contains("第三声"),"history covers past dialogue, excludes the return")
				var scroll:=log_view.get_v_scroll_bar()
				check(scroll.max_value>scroll.page and scroll.value>=scroll.max_value-scroll.page-2,"transcript opens on the latest lines")
				await capture("04-transcript")
				await _key(KEY_HOME)
				check(scroll.value==0,"keyboard reaches the opening")
				await _key(KEY_END)
				check(scroll.value>0,"keyboard returns to the latest lines")
				app.modal.get_node("CloseTranscript").pressed.emit()
				await process_frame
		advance.pressed.emit()
		count+=1
		await process_frame
	if not check(count==64 and story.node().id=="v2c1-breakout","64 existing line positions hand off to the action"):return false
	check(stage.controls.has_node("LaunchCanonAction") and not stage.controls.has_node("SkipDialogue"),"real mission cannot be skipped")
	var pending:Dictionary=app.economy.state.duplicate(true)
	var hash_before:=FileAccess.get_sha256(boot.profile_override)
	await capture("05-action")
	var previous:Button=stage.controls.get_node("PreviewPrevious")
	var forward:Button=stage.controls.get_node("PreviewNext")
	check(previous.disabled and not forward.disabled,"first page has one direction")
	for page in story.node().guide_pages.size():
		if page>0:forward.pressed.emit()
		check(stage.get_node("Body").text==story.node().guide_pages[page][1] and stage.get_node("Body").visible_characters==-1,"single complete step "+str(page+1))
	check(forward.disabled and not previous.disabled,"last page can go back")
	await capture("06-finish-preview")
	previous.pressed.emit()
	check(stage.get_node("Body").text.contains("撤离区") and story.node().id=="v2c1-breakout","backtracking in preview cannot finish the action")
	await _open_log()
	await _key(KEY_TAB)
	check(root.gui_get_focus_owner()==app.modal.get_node("CloseTranscript"),"Tab cannot focus the mission underneath")
	await _key(KEY_ESCAPE)
	check(app.economy.state==pending and FileAccess.get_sha256(boot.profile_override)==hash_before,"action review leaves the save and receipts unchanged")
	check(not story.move("skip").ok,"reading cannot settle the mission")
	return true

func _check_answers()->bool:
	# Fixture only. Never grant a receipt or turn the opening action into a win.
	var original:Dictionary=app.economy.state.duplicate(true)
	for chosen:String in ["keep","exchange"]:
		app.economy.state=original.duplicate(true)
		var saved:Dictionary=story.chapter()
		saved.node="v2c1-protocol-choice"
		saved.line=story.visible_lines(story.node()).size()-1
		stage._render()
		var choice:Button=stage.controls.get_node("Choice_"+chosen)
		var answer:=choice.text
		var remaining:Button=stage.controls.get_node("Choice_"+("keep" if chosen=="exchange" else "exchange"))
		var rejected:=remaining.text
		var log_view:RichTextLabel=await _open_log()
		check(not log_view.get_parsed_text().contains(answer) and saved.choices.is_empty(),"no answer entered on review "+chosen)
		await _key(KEY_ESCAPE)
		check(is_instance_valid(choice) and choice.is_visible_in_tree(),"choice remains available "+chosen)
		choice.pressed.emit()
		check(story.node().id=="v2c1-"+chosen+"-word","original branch "+chosen)
		log_view=await _open_log()
		check(log_view.get_parsed_text().contains(answer) and not log_view.get_parsed_text().contains(rejected),"only selected answer appears "+chosen)
		app.close_modal()
	return true
