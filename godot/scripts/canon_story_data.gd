@tool
extends RefCounted
## The authored 2026-11-14 canon is independent of the frozen v1 story.
const IDS:Array[String]=["chapter-01","chapter-02","chapter-03"]
const FIRST_FIVE:Array[String]=["first-five-01","first-five-02","first-five-03","first-five-04","first-five-05"]
const CUE_FIELDS := ["actors", "tone", "caption", "text_effect", "characters_per_second", "advance_label"]
static var cache:Dictionary={}

# Cue names survive text edits. A staging note can never redirect the scene,
# change the speaker or alter the player's choices and completion conditions.
static func apply_cues(lines:Array, cues:Dictionary)->void:
	for line:Dictionary in lines:
		if not line.has("cue_id"):continue
		var cue:Dictionary=cues.get(line.cue_id,{})
		for field:String in CUE_FIELDS:
			if cue.has(field):line[field]=cue[field]

static func chapter(id:String)->Dictionary:
	if not IDS.has(id) and not FIRST_FIVE.has(id):return {}
	if not cache.has(id):
		if FIRST_FIVE.has(id):
			var book:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/story-first-five/"+id+".json"))
			if not book is Dictionary:return {}
			var base:Dictionary=chapter("chapter-01")
			if id==FIRST_FIVE[0]:
				# The five-chapter book inherits the three original story landing
				# lessons. The old book keeps its separately versioned advanced drills.
				var opening:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/story-canon-v2/chapter-01.json"))
				opening.id=id
				opening.cast.fsm_ai.name="接口助手"
				opening.cast["neighbor"]={"name":"山上住客"}
				opening.cast["stranger"]={"name":"陌生女人"}
				var script_book:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/story-first-five/chapter-one-dialogue.json"))
				var cues:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/story-first-five/chapter-one-cues.json"))
				var voices:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/story-first-five/chapter-one-voices.json"))
				var backgrounds:Dictionary=book.get("scene_backgrounds",{})
				for index in opening.scenes.size():
					var scene_id:String=opening.scenes[index].id
					if book.replacements.has(scene_id):opening.scenes[index]=book.replacements[scene_id]
					if backgrounds.has(scene_id):
						opening.scenes[index]["background_asset"]=backgrounds[scene_id]
					if script_book.script.has(scene_id):
						opening.scenes[index].lines=script_book.script[scene_id]
						apply_cues(opening.scenes[index].lines,cues)
					elif voices.has(scene_id):
						var spoken:int=0
						for line in opening.scenes[index].lines:
							if line.speaker not in ["jintsu","fletcher","perkins","drayton","maury","lamson","shinano","hologram","shadow","missouri"]:continue
							var translation:Variant=voices[scene_id][spoken]
							line.source_locale="ja-JP" if line.speaker in ["jintsu","shinano","hologram","shadow"] else "en-US"
							if translation is Array:
								line.text=translation[0];line.source_text=translation[1]
							else:line.source_text=translation
							spoken+=1
				opening.scenes.append_array(book.get("extra",[]))
				cache[id]=opening
			else:
				book.cast=base.get("cast",{}).duplicate(true)
				book.cast.merge(book.get("guests",{}),true)
				# The guest identity is a chapter role, not a recruitable asset.
				# Prefer the authored art for that role and the existing Alaska portrait.
				for guest_id: String in book.get("guests",{}):
					var portrait := "res://assets/story/first-five-v3/guests/%s.png" % guest_id
					if ResourceLoader.exists(portrait):
						book.cast[guest_id]["portrait"] = portrait
				if book.cast.has("alaska"):
					book.cast.alaska["ship_id"] = "IBS-U-USN-ERMA-ALASKA"
				cache[id]=book
			return cache[id]
		var path:String="res://data/story-canon-v2/%s.json"%id
		if not FileAccess.file_exists(path):return {}
		var value:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not value is Dictionary:return {}
		preload("res://scripts/canon_tactical_v3.gd").enrich(value)
		cache[id]=value
	return cache[id]
static func scene(chapter_id:String,node_id:String)->Dictionary:
	for node in chapter(chapter_id).get("scenes",[]):
		if str(node.get("id",""))==node_id:return node
	return {}
static func action(node:Dictionary)->String:
	return str(node.get("action_type",node.get("action",{}).get("type","native_battle" if str(node.get("kind",""))=="battle" else "")))
static func objective(node:Dictionary)->String:
	var direct:String=str(node.get("objective",""))
	if not direct.is_empty():return direct
	var goals:Array=node.get("objectives",[])
	return str(goals[0]) if not goals.is_empty() else str(node.get("title","请完成当前实际操作，再回来继续故事。"))
static func seed(node:Dictionary)->int:
	# Authored lessons use the registered, already exercised teaching seeds.
	# An explicit chapter node seed always takes precedence.
	return int(node.get("seed",42 if action(node) in ["littoral_sea","littoral_landing","littoral_combined","island_defense"] else 6109))
static func background(node:Dictionary,line:Dictionary={})->String:
	for path in [line.get("cg_asset",""),node.get("background_asset",""),node.get("cg_asset","")]:
		if not str(path).is_empty() and ResourceLoader.exists(str(path)):return str(path)
	return "res://assets/backgrounds/night-sea-v2.png" if str(node.get("background","day")) in ["night","storm","court","silence"] else "res://assets/backgrounds/harbor-day-v2.png"
