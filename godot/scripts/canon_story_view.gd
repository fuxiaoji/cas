@tool
extends "res://scripts/chapter_stage.gd"
## Reuses the editable cinematic stage, while keeping v2 script/progress separate.
const CanonData=preload("res://scripts/canon_story_data.gd")
const Service=preload("res://scripts/canon_story_service.gd")
const Actions=preload("res://scripts/canon_story_actions.gd")
const Reader=preload("res://scripts/chapter_dialogue_player.gd")
const ChapterLog=preload("res://scripts/first_chapter_log.gd")
const ACTION_LABELS := {
	"native_battle":"开始当前行动",
	"salvage_tutorial":"进入打捞海域",
	"arena_ranked":"进入人机演习",
	"arena_3v3":"进入 3v3 人机演习",
	"littoral_sea":"进入海上训练",
	"littoral_landing":"进入登岸训练",
	"littoral_combined":"开始联合训练",
	"island_defense":"出发迎敌",
	"home_build":"打开母港建设",
	"home_garrison":"打开母港驻防",
	"fixed_recruit":"同步灯鲨协议",
	"growth":"打开舰娘整备",
	"harbor_tour":"开始港口巡览",
	"port_orientation":"打开港务中心",
}
@export_enum("first-five-01","first-five-02","first-five-03","first-five-04","first-five-05","chapter-01","chapter-02","chapter-03") var preview_chapter:String="first-five-01"
var app
var service
var reader:Node
var controls:Control
var committing:bool=false
var outgoing_backdrop:TextureRect
var backdrop_fade:Tween
func bind(owner)->void:
	app=owner;service=Service.new(app.economy)
	if not service.enabled():
		var response:Dictionary=service.select("first-five-01")
		if not response.get("ok",false):app.notify(response);return
	_render()
func _preview()->void:
	if not is_node_ready():return
	CanonData.cache.clear();var data:Dictionary=CanonData.chapter(preview_chapter)
	var current:Dictionary=CanonData.scene(preview_chapter,preview_scene if not CanonData.scene(preview_chapter,preview_scene).is_empty() else str(data.get("entry","")))
	if current.is_empty():return
	var lines:Array=current.get("lines",[]);var line:Dictionary=lines[clampi(preview_line,0,maxi(0,lines.size()-1))] if not lines.is_empty() else {}
	var path:String=CanonData.background(current,line)
	$Backdrop.texture=load(path) if ResourceLoader.exists(path) else null
	$Speaker.text=str(line.get("name",data.get("cast",{}).get(str(line.get("speaker","")),{}).get("name","旁白")))
	$Body.text=str(line.get("text",current.get("objective","")))
	layout_dialogue(false,$Body.text)
func _render()->void:
	if not is_instance_valid(app):return
	var focus_name := &""
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(controls) and focused != null and controls.is_ancestor_of(focused):
		focus_name=focused.name
	if is_instance_valid(reader):remove_child(reader);reader.queue_free();reader=null
	if is_instance_valid(controls):remove_child(controls);controls.queue_free()
	controls=Control.new();controls.name="StoryControls";controls.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(controls);controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var current:Dictionary=service.node();var saved:Dictionary=service.chapter();var data:Dictionary=CanonData.chapter(str(service.state().selected))
	var harbor=get_node_or_null("CharterHarbor")
	if harbor:harbor.hide()
	$DialogueShade.show();$Body.show();$Speaker.show();$SpeakerAccent.show()
	var lines:Array=service.visible_lines(current);var index:int=clampi(int(saved.get("line",0)),0,maxi(0,lines.size()-1));var line:Dictionary=lines[index] if not lines.is_empty() else {}
	var kind:String=str(current.get("kind","dialogue"))
	_show_backdrop(CanonData.background(current,line),kind=="dialogue")
	_render_cast(data,current,line)
	app.button(controls,"‹ 章节",24,10,138,48,func():app.show_page("canon_catalog"))
	app.button(controls,"母港",170,10,100,48,app.go_home)
	var port_shortcut:bool=str(current.get("id","")) in ["c2-surety","c2-tap"]
	var can_review:bool=data.get("id")=="first-five-01" and (kind=="dialogue" or not saved.seen.is_empty())
	var heading_width:=730 if port_shortcut else (805 if can_review else 923)
	var heading:Label=app.label(controls,str(data.get("title","航海日志"))+" / "+str(current.get("title","")),295,16,heading_width,42,21,Color("ecf3f0"))
	if can_review:
		var log_button:Button=app.button(controls,"回看",1110,12,150,45,_open_log)
		log_button.name="ReviewDialogue"
		log_button.tooltip_text="回看本章已到达的对白与回答"
	heading.autowrap_mode=TextServer.AUTOWRAP_OFF
	heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if app.audio!=null and app.audio.has_method("set_port_ambience"):
		app.audio.set_port_ambience(str({"first-five-02":"pump","first-five-03":"calm","first-five-04":"calm","first-five-05":"storm"}.get(data.get("id",""),"")))
	if app.audio!=null:app.audio.set_dialogue_active(kind=="dialogue");app.audio.set_scene(str(current.get("music_scene","story_tension" if str(current.get("background","")) in ["night","storm","court"] else "story")))
	if kind=="dialogue":
		var key:String=str(line.get("speaker",""));var row:Dictionary=data.get("cast",{}).get(key,{})
		$Speaker.text=str(line.get("name",row.get("name","旁白" if key.is_empty() else key)))
		$Body.text=str(line.get("source_text",""))+"\n"+str(line.get("text","")) if line.has("source_text") else str(line.get("text",""))
		$Environment.text=str(line.get("caption",current.get("location","")))
		var choices:Array=current.get("choices",[]) if index>=lines.size()-1 else []
		layout_dialogue(not choices.is_empty(),$Body.text)
		var dialogue=Reader.new()
		if choices.is_empty():
			var next:Button=app.button(controls,"展开本句",1370,759,180,55,func():
				if reader!=null:reader.continue_reading())
			next.name="ContinueStory"
			var advance_label:String=line.get("advance_label","继续  ›") if index==lines.size()-1 and current.has("next") else "继续  ›"
			dialogue.line_revealed.connect(func(): next.text=advance_label)
		else:
			for i in choices.size():
				var choice:Dictionary=choices[i]
				var answer:Button=app.button(controls,str(choice.get("text",choice.get("label","回答"))),835,480+i*72,700,62,func():_move("choice",str(choice.id)))
				answer.name="Choice_"+str(choice.id)
		var skip:Button=app.button(controls,"跳过本段",1392,12,170,45,func():_move("skip"));skip.name="SkipDialogue"
		if port_shortcut:
			app.button(controls,"打开港务中心",1040,12,234,45,func():app.show_page("first_five_port"))
		if lines.size()>1:
			var page_marker:Label=app.label(controls,"%d / %d"%[index+1,lines.size()],1280,12,104,45,17,Color("c6d1cc"))
			page_marker.name="StoryLinePosition"
			page_marker.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		reader=dialogue
		reader.name="CanonDialogueReader"
		reader.app=app
		reader.text_label=$Body
		reader.advance=func():_move("next")
		reader.reduced_motion=bool(app.get_meta("reduced_motion",false))
		reader.text_effect=str(line.get("text_effect","none"))
		reader.characters_per_second=float(line.get("characters_per_second",34.0))
		reader.waiting_for_choice=not choices.is_empty()
		add_child(reader)
	elif kind=="desk":
		$Speaker.text=str(current.title);$Body.text=str(current.clue);$Environment.text=str(current.location)
		layout_dialogue(true,$Body.text)
		for i in current.answers.size():
			var answer:Dictionary=current.answers[i]
			var verify:Button=app.button(controls,answer.label,835,445+i*69,700,58,func():_move("verify",answer.id))
			verify.name="Document_"+str(answer.id)
	elif kind=="charter":
		$DialogueShade.hide();$Body.hide();$Speaker.hide();$SpeakerAccent.hide();$Environment.text=""
		preload("res://scripts/first_five_charter_view.gd").render(self,current,saved)
	elif kind=="complete":
		$Speaker.text="航海日志";$Body.text=str(current.get("text","这一程已经安全记下。"));$Environment.text="";layout_dialogue(false,$Body.text)
		service.move("complete")
		app.button(controls,"下一章 / 章节目录",1115,742,420,65,func():app.show_page("canon_catalog"),true)
		if service.state().selected=="first-five-05":
			app.button(controls,"回港接取自由委托",60,742,420,65,func():app.show_page("first_five_port"))
	else:
		$Speaker.text=str(current.get("title","一起试一次"));$Body.text=CanonData.objective(current);$Environment.text="";layout_dialogue(false,$Body.text)
		$DialogueShade.anchor_top=.43;$Speaker.anchor_top=.49;$Speaker.anchor_bottom=.55
		$SpeakerAccent.anchor_top=.50;$SpeakerAccent.anchor_bottom=.54;$Body.anchor_top=.59;$Body.anchor_bottom=.70
		var action:String=CanonData.action(current)
		var pending:Dictionary=service.state().pending
		var active_run:Dictionary=app.economy.state.get("active_run",{})
		var run_id:String=str(pending.get("run_id",""))
		var has_receipt:bool=not run_id.is_empty() and active_run.is_empty() and app.economy.state.get("settled",{}).has(run_id)
		var launch_text:String=str(ACTION_LABELS.get(action,"前往当前行动"))
		if has_receipt:launch_text="核对战报 · 继续故事"
		elif not run_id.is_empty() and run_id==str(active_run.get("run_id","")):launch_text="回到进行中的行动"
		var launch:Button=app.button(controls,launch_text,1030,690,505,65,_check if has_receipt else _launch,true);launch.name="LaunchCanonAction"
		if not has_receipt and run_id.is_empty() and not current.get("guide_pages",[]).is_empty():
			var goal:Label=app.label(controls,current.get("guide_goal",""),84,391,1350,47,25,Color("f0f5ed"))
			goal.name="PreviewGoal"
			app.place_reposition(launch,1164,690,342,65)
			_preview_steps(current.guide_pages)
		if action in ["harbor_tour","growth","home_build","home_garrison","port_orientation"]:
			var verify:Button=app.button(controls,"已完成 · 继续故事",1030,768,505,56,_check);verify.name="CheckCanonAction"
		if bool(current.get("optional",false)):app.button(controls,"稍后再学，继续故事",57,744,450,54,func():_move("defer"))
	app.toast_label=app.label(controls,"",72,845,1450,36,19,Color("eef4f3"))
	_style_cinematic_controls(kind=="charter" or kind=="desk")
	if not focus_name.is_empty():
		var next_focus:Control=controls.get_node_or_null(NodePath(focus_name))
		if next_focus is Button and not next_focus.disabled:next_focus.grab_focus.call_deferred()

func _open_log()->void:
	if committing or is_instance_valid(app.modal):return
	ChapterLog.new().open(app,service,controls.get_node("ReviewDialogue"))

# Browsing is optional. It never arms, launches or confirms a native tutorial.
func _preview_steps(pages:Array)->void:
	var previous:Button=app.button(controls,"‹  上一步",78,690,160,65,func():_show_step(pages,-1))
	var forward:Button=app.button(controls,"下一步  ›",277,690,160,65,func():_show_step(pages,1))
	previous.name="PreviewPrevious"
	forward.name="PreviewNext"
	$Body.visible_characters=-1
	_show_step(pages,0)

func _show_step(pages:Array,delta:int)->void:
	var index:=clampi(int(controls.get_meta("preview_index",0))+delta,0,pages.size()-1)
	controls.set_meta("preview_index",index)
	controls.get_node("PreviewPrevious").disabled=index==0
	controls.get_node("PreviewNext").disabled=index==pages.size()-1
	$Speaker.text="操作预览    %d / %d      %s"%[index+1,pages.size(),pages[index][0]]
	$Body.text=pages[index][1]

func _show_backdrop(path:String,cinematic:bool)->void:
	if str($Backdrop.get_meta("asset",""))==path:return
	if is_instance_valid(backdrop_fade):backdrop_fade.kill()
	if is_instance_valid(outgoing_backdrop):
		remove_child(outgoing_backdrop)
		outgoing_backdrop.queue_free()
	var previous:Texture2D=$Backdrop.texture
	$Backdrop.texture=load(path) if ResourceLoader.exists(path) else null
	$Backdrop.set_meta("asset",path)
	if not cinematic or previous==null or $Backdrop.texture==null or not app.page_motion or bool(app.get_meta("reduced_motion",false)):return
	outgoing_backdrop=TextureRect.new()
	outgoing_backdrop.name="OutgoingStoryBackdrop"
	outgoing_backdrop.texture=previous
	outgoing_backdrop.expand_mode=$Backdrop.expand_mode
	outgoing_backdrop.stretch_mode=$Backdrop.stretch_mode
	outgoing_backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(outgoing_backdrop)
	move_child(outgoing_backdrop,$Backdrop.get_index()+1)
	outgoing_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop_fade=create_tween()
	backdrop_fade.tween_property(outgoing_backdrop,"modulate:a",0.0,.22).set_trans(Tween.TRANS_SINE)
	backdrop_fade.tween_callback(outgoing_backdrop.queue_free)

func _style_cinematic_controls(interactive:bool=false)->void:
	# A story page keeps its controls subordinate to the cast and image. The
	# shared port buttons are bright cards, which otherwise dominate this canvas.
	for control in controls.find_children("*","Button",true,false):
		var start_mission:bool=control.name=="LaunchCanonAction" and controls.has_node("PreviewGoal")
		for status in ["normal","hover","pressed","focus","disabled"]:
			var style:=StyleBoxFlat.new()
			style.bg_color=Color(.025,.08,.12,.12 if status in ["normal","disabled"] else .7)
			style.border_color=Color(.78,.84,.84,.18 if status=="normal" else .6)
			style.set_border_width_all(1 if status in ["hover","focus","pressed"] else 0)
			if interactive:
				style.bg_color=Color("214957") if status!="disabled" else Color("20333a")
				style.border_color=Color("6faaa7") if status!="disabled" else Color("384b51")
				if status in ["hover","pressed","focus"]:style.bg_color=Color("32636a")
				style.set_border_width_all(1)
			elif start_mission:
				style.bg_color=Color("efcc8c") if status=="normal" else Color("ffdf9d")
				if status=="pressed":style.bg_color=Color("d4aa66")
				style.border_color=Color("fff3cf")
				style.set_border_width_all(2 if status=="focus" else 0)
			elif str(control.name).begins_with("Preview"):
				style.set_border_width_all(1)
				if status=="disabled":style.border_color=Color("283f49")
			style.set_corner_radius_all(3)
			control.add_theme_stylebox_override(status,style)
		control.add_theme_color_override("font_color",Color("dfebe9"))
		control.add_theme_color_override("font_focus_color",Color("fff1cf"))
		control.add_theme_color_override("font_hover_color",Color("fff1cf"))
		control.add_theme_color_override("font_pressed_color",Color("f3d493"))
		if interactive or str(control.name).begins_with("Preview"):control.add_theme_color_override("font_disabled_color",Color("8fa4a7"))
		if start_mission:
			for color_key in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
				control.add_theme_color_override(color_key,Color("162b35"))
		control.add_theme_font_override("font",app.Design.font(400))
		control.add_theme_font_size_override("font_size",19 if not str(control.name).begins_with("Choice_") else 22)
func _render_cast(data:Dictionary,current:Dictionary,line:Dictionary)->void:
	var actors:Array=line.get("actors",current.get("actors",[])).duplicate()
	var cg_active:=bool(current.get("cg",false)) and ResourceLoader.exists(str(line.get("cg_asset",current.get("background_asset",current.get("cg_asset","")))))
	if cg_active:
		actors=[]
	else:
		var speaker_id := str(line.get("speaker",""))
		var guest: Dictionary = data.get("cast",{}).get(speaker_id,{})
		if data.get("guests",{}).has(speaker_id) and not actors.has(speaker_id) and (not str(guest.get("portrait","")).is_empty() or not str(guest.get("ship_id","")).is_empty()):
			if actors.size()>=3: actors.resize(2)
			actors.append(speaker_id)
	var keep:Array=[]
	for i in actors.size():
		var key:String=str(actors[i]);var row:Dictionary=data.get("cast",{}).get(key,{})
		var portrait:String=str(row.get("portrait",""));var hidden:bool=bool(row.get("hidden_identity",false)) or bool(row.get("silhouette",false)) or key.contains("shadow") or key.contains("silhouette")
		if hidden:portrait="res://assets/story/canon-v2/shinano-hologram.png"
		elif portrait.is_empty():portrait=str(app.cards.get(str(row.get("ship_id","")),{}).get("portrait",""))
		if portrait.is_empty() and not str(row.get("unit_id","")).is_empty():portrait=str(app.home.unit(str(row.unit_id)).get("portrait",""))
		var active:bool=str(line.get("speaker",""))==key
		var tone:String=str(line.get("actor_tones",{}).get(key,line.get("tone","calm") if active else "calm"))
		var expression:String="res://assets/story/chapter1/%s-%s.png"%[key,tone]
		if not hidden and key!="missouri" and ResourceLoader.exists(expression):portrait=expression
		if portrait.is_empty() or not ResourceLoader.exists(portrait):continue
		var actor:TextureRect=$Cast.get_node_or_null("Actor_"+key)
		if actor==null:
			actor=TextureRect.new();actor.name="Actor_"+key;$Cast.add_child(actor)
		if str(actor.get_meta("asset",""))!=portrait:actor.texture=ActorLayout.portrait(load(portrait),key);actor.set_meta("asset",portrait)
		ActorLayout.slot(actor,i,actors.size());actor.visible=true
		if not hidden and key!="missouri" and ResourceLoader.exists("res://assets/story/expressions-v2/%s-sheet.png"%key):
			var face=actor.get_node_or_null("FaceAnimation")
			if face==null:face=load("res://scripts/chapter_actor_animation.gd").new();face.name="FaceAnimation";actor.add_child(face)
			face.configure(app,actor,key,tone,active)
		actor.modulate=Color.WHITE if active else Color(.76,.82,.86,1)
		# The authored hologram already conceals her face. Preserve its readable rim
		# light instead of multiplying the entire silhouette into near-black.
		if hidden:actor.modulate=Color.WHITE
		keep.append(str(actor.name))
	for child in $Cast.get_children():child.visible=keep.has(str(child.name))
func _move(kind:String,value:String="")->void:
	if committing:return
	committing=true;var result:Dictionary=service.move(kind,value);committing=false
	if not result.get("ok",false):app.notify(result);return
	_render()
func _launch()->void:
	if committing:return
	committing=true
	var result:Dictionary=await Actions.launch(app)
	if not is_instance_valid(self):return
	committing=false
	if app.screen=="canon_story":
		if not result.get("ok",false):app.notify(result)
		else:_render()
func _check()->void:
	if committing:return
	var result:Dictionary=service.check_action(app.home)
	if not result.get("ok",false):app.notify(result);return
	_render()
