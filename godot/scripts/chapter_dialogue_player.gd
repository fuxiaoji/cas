extends Node
## Local reading controls; never advance or decide a native battle.
signal line_revealed

var app
var text_label:RichTextLabel
var advance:Callable
var elapsed:=0.0
var hold:=0.0
var automatic:=false
var plain_text:=""
var text_effect:="none"
var characters_per_second:=34.0
var reduced_motion:=false
var waiting_for_choice:=false
var auto_delay:=2.2
var _settled:=false
var _finished:=false
var _advancing:=false
var _character_times:=PackedFloat64Array()

func _ready()->void:
	plain_text=text_label.get_parsed_text()
	var moment:=0.0
	var interval:=1.0/maxf(15.0,characters_per_second)
	for character in plain_text:
		moment+=interval
		_character_times.append(moment)
		if character in "。？！…":moment+=.16
		elif character in "，、；\n":moment+=.07
	text_label.visible_characters_behavior=TextServer.VC_CHARS_AFTER_SHAPING
	text_label.visible_characters=0
	if text_effect in ["tremble","echo"] and not reduced_motion:
		var amplitude:=1.7 if text_effect=="tremble" else 1.0
		text_label.text="[wave amp=%s freq=5.0 connected=1]%s[/wave]"%[amplitude,plain_text.replace("[","[lb]")]
	text_label.set_meta("chapter_text_effect",text_effect if not reduced_motion else "none")
	text_label.set_meta("chapter_effect_settled",false)

func _visible_count()->int:
	return _character_times.bsearch(elapsed,false)

func _process(delta:float)->void:
	if not is_instance_valid(text_label) or is_instance_valid(app.modal):return
	elapsed+=delta
	if not _finished:
		var visible:=_visible_count()
		if visible<_character_times.size():
			text_label.visible_characters=visible
			return
		_finish_reveal()
	if _finished:
		hold+=delta
		if hold>=.35:
			_settle()
			if not automatic or waiting_for_choice:set_process(false)
		if automatic and not waiting_for_choice and hold>=auto_delay:
			_request_advance(true)

func continue_reading()->void:
	if _advancing or not is_instance_valid(text_label):return
	if not _finished:
		elapsed=1000.0;text_label.visible_characters=-1
		_finish_reveal()
		_settle()
		if not automatic or waiting_for_choice:set_process(false)
		return
	_request_advance()

func _finish_reveal()->void:
	if _finished:return
	_finished=true
	text_label.visible_characters=-1
	line_revealed.emit()

func _request_advance(deferred:bool=false)->void:
	if waiting_for_choice or _advancing:return
	_advancing=true
	set_process(false)
	if deferred:_advance_once.call_deferred()
	else:_advance_once()

func _advance_once()->void:
	if is_inside_tree() and not is_queued_for_deletion() and advance.is_valid():
		advance.call()
	# A failed save can leave this line on screen and the player must be able to retry.
	_advancing=false

func _settle()->void:
	if _settled:return
	_settled=true
	var visible:=text_label.visible_characters
	if text_label.text!=plain_text:
		text_label.text=plain_text.replace("[","[lb]") if text_label.bbcode_enabled else plain_text
	text_label.visible_characters=visible
	text_label.set_meta("chapter_effect_settled",true)

func _unhandled_key_input(event:InputEvent)->void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE,KEY_ENTER] and not is_instance_valid(app.modal):
		get_viewport().set_input_as_handled()
		continue_reading()
