extends SceneTree
## Staged image/layout review using an isolated ordinary account and production views.
const Economy=preload("res://scripts/economy.gd")
const Story=preload("res://scripts/canon_story_service.gd")
const CHARTERS=["c2-patients","c3-two-routes","c4-signatures","c5-regional"]
var app
var service
var errors:=PackedStringArray()
var guest_seen: Dictionary = {}

func _initialize()->void:
	call_deferred("_capture")

func _capture()->void:
	var dir:String=ProjectSettings.globalize_path("res://../artifacts/first-five-story-gallery/")
	DirAccess.make_dir_recursive_absolute(dir)
	root.content_scale_size=Vector2i(1600,900);root.size=Vector2i(1280,720);root.position=Vector2i(6000,6000)
	var account=Economy.new(OS.get_temp_dir().path_join("cas-story-gallery-%s/preview.json"%OS.get_process_id()))
	account.new_profile()
	app=load("res://scenes/main.tscn").instantiate()
	app.economy=account;app.boot_to_title=false;app.immersive_fullscreen=false
	root.add_child(app);app.page_motion=false
	service=Story.new(account);service.ensure()
	for n in range(1,6):
		var chapter:String="first-five-0%d"%n
		service.state().selected=chapter
		var book:Dictionary=Story.Data.chapter(chapter)
		for scene in book.scenes:
			if n==1 and scene.id!="v2c1-rent":continue
			if n>1 and not scene.get("cg",false) and scene.id!=CHARTERS[n-2] and scene.kind!="desk":continue
			service.chapter().node=scene.id
			service.chapter().line=0
			app.show_page("canon_story")
			if not await app.wait_for_page("canon_story"):errors.append("missing story route");continue
			for frame in range(8):await process_frame
			var stage=app.page.get_node_or_null("CanonStory")
			if stage==null:errors.append("missing stage");continue
			if is_instance_valid(stage.reader):stage.reader.continue_reading()
			if scene.get("cg",false):
				if not ResourceLoader.exists(scene.background_asset) or stage.get_node("Backdrop").get_meta("asset")!=scene.background_asset:
					errors.append("missing CG "+str(scene.id));continue
			await RenderingServer.frame_post_draw
			var saved:int=root.get_texture().get_image().save_png(dir+str(scene.id)+".png")
			if saved!=OK:errors.append("capture failed "+str(scene.id))
		if n>1:
			for scene in book.scenes:
				if scene.kind!="dialogue" or bool(scene.get("cg",false)):continue
				service.chapter().node=scene.id
				var lines:Array = service.visible_lines(scene)
				for row_index in range(lines.size()):
					var speaker:=str(lines[row_index].get("speaker",""))
					if guest_seen.has(speaker) or not book.get("guests",{}).has(speaker):continue
					var cast_row:Dictionary=book.cast.get(speaker,{})
					var portrait_path:=str(cast_row.get("portrait",""))
					if portrait_path.is_empty() and not str(cast_row.get("ship_id","")).is_empty():
						portrait_path = str(app.cards.get(str(cast_row.ship_id),{}).get("portrait",""))
					if portrait_path.is_empty() or not ResourceLoader.exists(portrait_path):continue
					service.chapter().line=row_index
					app.show_page("canon_story")
					if not await app.wait_for_page("canon_story"):errors.append("missing guest route "+speaker);continue
					for frame in range(8):await process_frame
					var stage=app.page.get_node_or_null("CanonStory")
					var actor:TextureRect=stage.get_node_or_null("Cast/Actor_"+speaker) if stage!=null else null
					if actor==null or not actor.visible or actor.texture==null:
						errors.append("guest portrait not visible "+speaker);continue
					await RenderingServer.frame_post_draw
					var image_status:int=root.get_texture().get_image().save_png(dir+"guest-"+speaker+".png")
					if image_status!=OK:errors.append("guest capture failed "+speaker)
					guest_seen[speaker]=true
	app.running=false;app.core.close();app.queue_free()
	for frame in range(4):await process_frame
	print("STORY_GALLERY ", errors, " guests=", guest_seen.keys())
	quit(0 if errors.is_empty() else 1)
