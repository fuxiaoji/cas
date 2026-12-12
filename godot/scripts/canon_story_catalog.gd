extends RefCounted
const Data=preload("res://scripts/canon_story_data.gd")
const Service=preload("res://scripts/canon_story_service.gd")

static func render(app)->void:
	var service=Service.new(app.economy)
	var legacy:bool=app.get_meta("canon_legacy_book",false)
	var ids:Array=Data.IDS if legacy else Data.FIRST_FIVE
	var covers:Array=["res://assets/story/canon-v2/c1-rescue.png","res://assets/story/canon-v2/c2-waterline.png","res://assets/story/canon-v2/c3-white-tower.png"] if legacy else ["res://assets/story/canon-v2/c1-rescue.png","res://assets/story/first-five-v3/c2-freshwater.png","res://assets/story/first-five-v3/c3-return.png","res://assets/story/first-five-v3/c4-agreement.png","res://assets/story/first-five-v3/c5-storm.png"]
	app.panel(app.page,0,0,1600,900,Color("101e2a"))
	app.button(app.page,"‹ 返回",34,24,130,51,app.go_back)
	app.button(app.page,"母港",176,24,105,51,app.go_home)
	app.label(app.page,"第五小队旧航线" if legacy else "返航灯岛 · 航海日志",65,103,1300,68,40,Color("edf2ee"))
	for i in ids.size():
		var id:String=ids[i]
		var data:Dictionary=Data.chapter(id)
		var available:bool=service.available(id)
		var saved:Dictionary=service.state().chapters[id]
		var width:float=475.0 if legacy else 284.0
		var x:float=55+i*(width+17)
		app.panel(app.page,x,235,width,486,Color("1c3544"))
		if ResourceLoader.exists(covers[i]):app.picture(app.page,covers[i],x,235,width,253,true)
		app.label(app.page,"第%d章"%(i+1),x+13,510,width-26,40,21,Color("e3c38b"))
		app.label(app.page,str(data.get("title","")),x+13,558,width-26,69,26,Color("eef3ef"))
		var title:String="回顾航海日志" if saved.complete else "继续" if not saved.seen.is_empty() else "翻开本章" if available else "完成上一章后解锁"
		var button:Button=app.button(app.page,title,x+11,643,width-22,60,func():
			if saved.complete:_recap(app,data,saved);return
			var response:Dictionary=service.select(id)
			if response.get("ok",false):app.show_page("canon_story")
			else:app.notify(response), available)
		button.disabled=not available or data.is_empty();button.name="CanonChapter_"+id
	app.button(app.page,"返回前五章" if legacy else "旧三章与已有进度",55,795,335,54,func():
		app.set_meta("canon_legacy_book",not legacy);app.show_page("canon_catalog"))
	if legacy:app.button(app.page,"早期章节",418,795,220,54,func():app.show_page("story_catalog"))
	else:
		app.button(app.page, "首都篇 · 前线演练", 418, 795, 246, 54, func():app.show_page("capital_frontline"), true).name = "CapitalFrontlineEntry"
	app.toast_label=app.label(app.page,"",685,800,820,44,19,Color("eef4f3"))

static func _recap(app, book:Dictionary, saved:Dictionary)->void:
	var body:Control=app.open_modal(str(book.title))
	var scroll:=ScrollContainer.new()
	app.place(scroll,body,371,230,850,478)
	var lines:=VBoxContainer.new()
	lines.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation",15)
	scroll.add_child(lines)
	var overview:String=str(book.get("recap","你们完成了这一段航程。"))
	_row(lines,overview,25)
	for scene in book.scenes:
		var image:String=str(scene.get("background_asset",""))
		if scene.id in saved.seen and scene.get("cg",false) and not image.is_empty() and ResourceLoader.exists(image):
			var still:=TextureRect.new()
			still.texture=load(image);still.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;still.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			still.custom_minimum_size=Vector2(0,300);lines.add_child(still)
			_row(lines,scene.title,20)
		if saved.choices.has(scene.id):
			for option in scene.get("choices",[]):
				if option.id==saved.choices[scene.id]:_row(lines,scene.title+"　"+str(option.get("text",option.get("label",""))),20)
		var proof:Dictionary=saved.proofs.get(scene.id,{})
		if proof.get("kind")=="charter":
			for receipt in proof.arrivals:
				_row(lines,"%s　%s · %d%s · %s签收" % [receipt.port,receipt.label,receipt.count,receipt.unit,receipt.receiver],20)
		elif proof.has("actual_success"):
			_row(lines,scene.title+"　"+("目标已完成" if proof.actual_success else "已记录撤退与损失"),20)

static func _row(parent:Control, value:String, size:int)->void:
	var label:=Label.new()
	label.text=value;label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",Color("254353"))
	parent.add_child(label)
