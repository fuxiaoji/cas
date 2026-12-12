extends RefCounted
## Pure HUD presentation. No commands, target queries, hidden observations or
## predictions. Callers only submit rows already displayed by the game.
const NEAR_SPAN: float = 160.0
const MID_SPAN: float = 360.0
const NEAR_LIMIT: int = 32
const MID_LIMIT: int = 22
const FAR_LIMIT: int = 12
const PANEL := Color("142c38")
const OUTLINE := Color("e4f2ef")
const STATE_COLORS := {"fire":Color("ffd36c"),"reload":Color("c4a1fd"),"empty":Color("e59781"),"move":Color("8cdce8"),"idle":Color("cde3dc"),"action":Color("efcc80")}
const STATE_LABELS := {"flight":"飞入","airdrop":"投伞","return":"返航","move":"移动","idle":"待命","action":"行动","fire":"开火","reload":"换弹","empty":"无弹"}

static func public_summary(row: Dictionary, rendered: bool, moving: bool, presentation_state: String, visible_opponents:bool=false) -> Dictionary:
	if not rendered or (str(row.get("side",""))!="allies" and not (visible_opponents and bool(row.get("visible",false)))) or not bool(row.get("visible",true)):
		return {}
	if not row.has("hp") or not row.has("max_hp") or float(row.hp)<=0.0 or float(row.max_hp)<=0.0:
		return {}
	# Do not create markers for unpictured occupants, returned bodies or
	# other actors that have left the currently displayed scene.
	if str(row.get("phase","")) in ["aboard","embarked","recovered"] or str(row.get("status","")) in ["aboard","embarked","recovered"] or row.get("carried_by")!=null:
		return {}
	if bool(row.get("seated",false)) and str(row.get("vehicle_kind","")).is_empty():
		return {}
	if presentation_state in ["fall","defeated"]:
		return {}
	var state: String = "move" if moving or presentation_state=="walk" else "action" if presentation_state not in ["","idle"] else "idle"
	if float(row.get("reloading_in",0.))>0.:state="reload"
	elif bool(row.get("firing",false)) or presentation_state in ["fire","shoot","attack"]:state="fire"
	elif row.has("ammo") and int(row.ammo)==0 and row.has("weapon_id"):state="empty"
	if str(row.get("kind",""))=="parachute_aircraft":
		state=str({"inserting":"flight","unloading":"airdrop","returning":"return"}.get(row.get("phase",""),state))
	return {"side":str(row.get("side","allies")),"hp":ceili(float(row.hp)),"specialist":bool(row.get("specialist",false)),"id":str(row.get("id","")),"ratio":clampf(float(row.hp)/float(row.max_hp),0.0,1.0),"state":state}

static func presentation_mode(span: float) -> String:
	return "near" if span<=NEAR_SPAN else "mid" if span<=MID_SPAN else "far"

static func compact_selection_points(points: PackedVector2Array, viewport_size: Vector2) -> Array[Dictionary]:
	# Group only the existing selection's projected markers. The native
	# actors/collision/positions remain untouched and no new selection is made.
	var result: Array[Dictionary] = []
	var safe := Rect2(Vector2.ZERO,viewport_size)
	for at: Vector2 in points:
		if not safe.has_point(at):continue
		var found: bool = false
		for group: Dictionary in result:
			if (group.at as Vector2).distance_squared_to(at)<=28.0*28.0:
				group.count=int(group.count)+1
				found=true
				break
		if not found and result.size()<FAR_LIMIT:
			result.append({"at":at,"count":1})
	return result

static func layout_candidates(candidates: Array[Dictionary], span: float, viewport_size: Vector2, reserved: Array[Rect2]=[], expand_selection:bool=false) -> Array[Dictionary]:
	var mode: String = presentation_mode(span)
	var limit: int = NEAR_LIMIT if mode=="near" else MID_LIMIT if mode=="mid" else FAR_LIMIT
	var marker_size := Vector2(85,17) if mode=="near" else Vector2(27,8) if mode=="mid" else Vector2(9,6)
	var spacing: float = 5.0 if mode=="near" else 6.0 if mode=="mid" else 11.0
	var extent := Rect2(Vector2(10,10),viewport_size-Vector2(20,20))
	var ordered: Array[Dictionary] = candidates.duplicate()
	# Prioritize the existing selection, then reading-order proximity to screen
	# centre. Health/state never affect ordering or create a targeting cue.
	var centre: Vector2 = viewport_size*.5
	ordered.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		var first: bool = bool(a.get("selected",false))
		var second: bool = bool(b.get("selected",false))
		if first!=second:return first
		var ad: float = (a.anchor as Vector2).distance_squared_to(centre)
		var bd: float = (b.anchor as Vector2).distance_squared_to(centre)
		return str(a.get("id",""))<str(b.get("id","")) if is_equal_approx(ad,bd) else ad<bd)
	var placed: Array[Dictionary] = []
	var detailed_selected:=0
	var occupied: Array[Rect2] = reserved.duplicate()
	for entry: Dictionary in ordered:
		if placed.size()>=limit:break
		var at: Vector2 = entry.anchor
		var detailed:=expand_selection and mode!="near" and bool(entry.get("selected",false)) and detailed_selected<2
		var dimensions:=Vector2(85,17) if detailed else marker_size
		var rect := Rect2((at-dimensions*Vector2(.5,1.0)).round(),dimensions)
		if not extent.encloses(rect):continue
		var clear: bool = true
		for existing: Rect2 in occupied:
			if existing.intersects(rect.grow(spacing)):
				clear=false
				break
		if not clear:continue
		occupied.append(rect)
		var result: Dictionary = entry.duplicate()
		result.rect=rect;result.mode="near" if detailed else mode
		if detailed:detailed_selected+=1
		placed.append(result)
	return placed

static func team_pin(canvas:CanvasItem,at:Vector2,hostile:bool,radius:float)->void:
	if hostile:
		canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(0,-radius),at+Vector2(radius,0),at+Vector2(0,radius),at+Vector2(-radius,0)]),Color("ff806d"))
	else:canvas.draw_circle(at,radius*.92,Color("66dbf5"))

static func paint(canvas: CanvasItem, markers: Array[Dictionary], font: Font) -> void:
	for marker: Dictionary in markers:
		var rect: Rect2=marker.rect
		var selected: bool=bool(marker.get("selected",false))
		var ratio: float=clampf(float(marker.get("ratio",0.0)),0.0,1.0)
		var state: String=str(marker.get("state","idle"))
		var health_color: Color=Color("73cbb4") if ratio>=.5 else Color("dfbc70") if ratio>=.25 else Color("db907d")
		var background:=Color(PANEL,.88 if selected else .69)
		canvas.draw_rect(rect,background)
		var hostile:bool=marker.get("side","allies")=="axis"
		var tint:=Color("ff806d") if hostile else Color("66dbf5")
		var badge:=rect.position+Vector2(-6,rect.size.y*.5)
		team_pin(canvas,badge,hostile,4.)
		canvas.draw_line(rect.position,rect.position+Vector2(0,rect.size.y),tint,2)
		if selected:canvas.draw_rect(rect,Color(OUTLINE,.65),false,1.0)
		var state_color: Color=STATE_COLORS.get(state,STATE_COLORS.idle)
		if marker.mode=="near":
			# Short, neutral presentation state + proportional game-health bar.
			canvas.draw_string(font,rect.position+Vector2(3,13),str(STATE_LABELS.get(state,"待")),HORIZONTAL_ALIGNMENT_LEFT,-1,12,state_color)
			canvas.draw_string(font,rect.position+Vector2(58,13),str(marker.get("hp","")),HORIZONTAL_ALIGNMENT_LEFT,26,10,Color.WHITE)
			if marker.get("specialist",false):canvas.draw_circle(rect.position+Vector2(57,3),2.5,Color("ffda69"))
			var track:=Rect2(rect.position+Vector2(33,6),Vector2(24,5))
			canvas.draw_rect(track,Color("37515d"))
			if ratio>0.0:canvas.draw_rect(Rect2(track.position,Vector2(track.size.x*ratio,track.size.y)),health_color)
		elif marker.mode=="mid":
			canvas.draw_rect(Rect2(rect.position+Vector2(2,2),Vector2(4,4)),state_color)
			var track:=Rect2(rect.position+Vector2(8,2),Vector2(17,4))
			canvas.draw_rect(track,Color("37515d"))
			if ratio>0.0:canvas.draw_rect(Rect2(track.position,Vector2(track.size.x*ratio,track.size.y)),health_color)
		else:
			# Overview never reveals a label, number, or additional identity.
			canvas.draw_rect(Rect2(rect.position+Vector2(1,1),Vector2(2,4)),state_color)
			canvas.draw_rect(Rect2(rect.position+Vector2(4,1),Vector2(4*ratio,4)),health_color)
