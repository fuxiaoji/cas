extends ColorRect
## A temporary transcript of reached dialogue. The story service remains the
## sole owner of the cursor, choices and action receipts.
const Data = preload("res://scripts/canon_story_data.gd")
const GOLD := Color("f2cf84")
const INK := Color("edece5")
const MUTED := Color("abc5c7")
var transcript := RichTextLabel.new()

func open(app, service, trigger:Button) -> void:
	if is_instance_valid(app.modal):return
	app.modal=self
	app.add_child(self)
	name="FirstChapterLog"
	color=Color(.01,.04,.07,.72)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.panel(self,206,52,1188,796,Color("102530"))
	app.label(self,"本章回看",260,79,195,58,30,GOLD)
	var book:Dictionary=Data.chapter(service.state().selected)
	app.label(self,book.title,458,85,670,52,22,INK)
	app.panel(self,260,158,1080,1,Color("527179"))
	var resume:Button=app.button(self,"回到剧情",1158,78,182,60,app.close_modal)
	resume.name="CloseTranscript"
	app.Design.apply_overlay_button(resume)
	resume.focus_mode=Control.FOCUS_ALL
	# Keyboard navigation must not reach a choice or an action behind the log.
	resume.focus_next=NodePath(".")
	resume.focus_previous=NodePath(".")
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		resume.set_focus_neighbor(side,NodePath("."))
	resume.grab_focus()
	tree_exited.connect(func():
		if is_instance_valid(trigger) and trigger.is_visible_in_tree():trigger.grab_focus())

	transcript.name="Transcript"
	transcript.add_theme_font_override("normal_font",app.Design.font(400))
	transcript.add_theme_font_size_override("normal_font_size",23)
	transcript.add_theme_constant_override("line_separation",5)
	transcript.focus_mode=Control.FOCUS_NONE
	transcript.get_v_scroll_bar().focus_mode=Control.FOCUS_NONE
	app.place(transcript,self,260,184,1080,615)
	_write_pages(service,book)
	_scroll_to_end.call_deferred()

func _write_pages(service,book:Dictionary) -> void:
	var saved:Dictionary=service.chapter()
	var reached:Array=saved.seen.duplicate()
	if not reached.has(saved.node):reached.append(saved.node)
	for scene_id:String in reached:
		var scene:Dictionary=Data.scene(book.id,scene_id)
		if scene.get("kind")!="dialogue":continue
		var lines:Array=service.visible_lines(scene)
		var limit:=lines.size()
		if scene_id==saved.node:limit=clampi(int(saved.line)+1,0,limit)
		if limit==0:continue
		if transcript.get_total_character_count()>0:transcript.newline()
		_write("──  "+str(scene.title)+"\n",GOLD,22)
		for index in limit:
			var line:Dictionary=lines[index]
			var key:String=line.get("speaker","")
			var speaker:String=line.get("name",book.cast.get(key,{}).get("name","旁白" if key.is_empty() else key))
			transcript.newline()
			_write(speaker+"　",GOLD if not key.is_empty() else MUTED,20)
			_write(str(line.text)+"\n",INK,23)
			if line.has("source_text"):_write(str(line.source_text)+"\n",MUTED,19)
		var selected:String=saved.choices.get(scene_id,"")
		for option:Dictionary in scene.get("choices",[]):
			if option.id==selected:
				_write("\n我的回答　"+str(option.get("text",option.get("label","")))+"\n",GOLD,22)

func _write(value:String, tint:Color, font_size:int) -> void:
	transcript.push_color(tint)
	transcript.push_font_size(font_size)
	transcript.add_text(value)
	transcript.pop()
	transcript.pop()

func _scroll_to_end() -> void:
	if is_inside_tree():transcript.scroll_to_line(maxi(0,transcript.get_line_count()-1))

func _input(event:InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:return
	var scroll:=transcript.get_v_scroll_bar()
	match event.keycode:
		KEY_UP:scroll.value-=54
		KEY_DOWN:scroll.value+=54
		KEY_PAGEUP:scroll.value-=scroll.page*.9
		KEY_PAGEDOWN:scroll.value+=scroll.page*.9
		KEY_HOME:scroll.value=0
		KEY_END:scroll.value=scroll.max_value
		_:return
	get_viewport().set_input_as_handled()
