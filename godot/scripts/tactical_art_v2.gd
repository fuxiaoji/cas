@tool
extends RefCounted
## Own-identity, semantic animation frames. Pixels never create another body.
static var catalogue:Dictionary={}
static var textures:Dictionary={}
static var loaded:bool=false
const TEXTURE_LIMIT:int=40
const WALK_LOOP_SECONDS:float=.84
static func entry(id:String)->Dictionary:
	if not loaded:
		loaded=true
		for path in ["res://data/tactical-art-v2.json","res://data/tactical-expansion-art-v4.json"]:
			if not FileAccess.file_exists(path):continue
			var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
			if not raw is Dictionary:continue
			var units:Variant=raw.get("units",{})
			if units is Dictionary:catalogue.merge(units,true)
			elif units is Array:for unit in units:catalogue[str(unit.get("id",""))]=unit
		var supplement:String="res://data/home-daily-art-v1.json"
		if FileAccess.file_exists(supplement):
			var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(supplement))
			if raw is Dictionary:
				for identity in raw.get("units",{}):
					var row:Dictionary=raw.units[identity]
					if not str(identity).begins_with("MCP-") or not bool(row.get("approved",false)) or row.get("frames",[]).is_empty():continue
					var item:Dictionary=catalogue.get(identity,{}).duplicate(true)
					item.merge(row,true);item["art_status"]="approved_identity_supplement";catalogue[identity]=item
	return catalogue.get(id,{})
static func available(id:String)->bool:
	var item:Dictionary=entry(id)
	return not item.get("frames",[]).is_empty() and str(item.get("art_status","")).begins_with("approved")

static func walk_period(steps:int,timing:Dictionary={}) -> float:
	var fps:float=float(timing.get("fps",0))
	return maxf(.05,float(steps)/fps) if fps>0 else WALK_LOOP_SECONDS

static func walk_slot(steps:int,time:float,period:float=WALK_LOOP_SECONDS) -> int:
	return mini(steps-1,int(floor(fposmod(time,period)*float(steps)/period)))

static func walk_scale(id:String,time:float,weight:float,legacy:bool=false) -> Vector2:
	if weight<=.001:return Vector2.ONE
	var period:float=WALK_LOOP_SECONDS
	if not legacy:
		var item:Dictionary=entry(id)
		var sequence:Array=item.get("animations",{}).get("walk",[])
		# A complete authored walk already encodes its own contact and rise.
		if sequence.is_empty() or sequence.size()>=8:return Vector2.ONE
		period=walk_period(sequence.size(),item.get("timing",{}).get("walk",{}))
	var contact:float=.5+.5*cos(fposmod(time,period)*TAU*2.0/period)
	# Scale around the authored foot marker. The two contacts add weight
	# between the stored drawings without hopping the ground position.
	return Vector2(1.0+lerpf(-.012,.035,contact)*weight,1.0+lerpf(.025,-.055,contact)*weight)

static func frame(id:String,state:String,time:float,seed:int=0)->Dictionary:
	var item:Dictionary=entry(id);var sequence:Array=item.get("animations",{}).get(state,[])
	if sequence.is_empty():sequence=item.get("animations",{}).get("idle",[])
	if sequence.is_empty():return {}
	var slot:int=0
	if state=="defeated":slot=posmod(seed,sequence.size())
	elif state=="idle":slot=mini(1,sequence.size()-1) if fposmod(time,3.7)>3.52 else 0
	elif state=="walk":
		slot=walk_slot(sequence.size(),time,walk_period(sequence.size(),item.get("timing",{}).get("walk",{})))
	elif state in ["fire","search","bolt","heal"]:
		var fps:=float(item.get("timing",{}).get(state,{}).get("fps",7))
		slot=posmod(int(floor(time*fps)),sequence.size())
	elif state=="fall":slot=mini(int(floor(maxf(0,time)*7)),sequence.size()-1)
	var index:int=int(sequence[slot]);var frames:Array=item.get("frames",[])
	return frames[index] if index>=0 and index<frames.size() else {}
static func texture(path:String)->Texture2D:
	if textures.has(path):
		var value:Texture2D=textures[path];textures.erase(path);textures[path]=value;return value
	if not ResourceLoader.exists(path):return null
	var value:Texture2D=load(path)
	while textures.size()>=TEXTURE_LIMIT:textures.erase(textures.keys()[0])
	textures[path]=value;return value
static func paint(canvas:CanvasItem,id:String,state:String,time:float,seed:int,height:float,offset:Vector2,flipped:bool,tint:Color=Color.WHITE,pose_scale:Vector2=Vector2.ONE)->bool:
	var cell:Dictionary=frame(id,state,time,seed)
	if cell.is_empty():return false
	var tex:Texture2D=texture(str(cell.get("source","")))
	if tex==null:return false
	var rect:Array=cell.rect;var anchor:Array=cell.pivot
	var source:=Rect2(float(rect[0]),float(rect[1]),float(rect[2]),float(rect[3]))
	var factor:Vector2=pose_scale*(height/maxf(1,float(cell.reference_height)))
	var destination:=Rect2(offset-Vector2(float(anchor[0]),float(anchor[1]))*factor,source.size*factor)
	# Reflect around the authored ground pivot, not the source rectangle centre.
	# Off-centre poses otherwise slide sideways whenever their facing changes.
	if flipped:destination.position.x=offset.x+(float(anchor[0])-source.size.x)*factor.x;destination.size.x=-destination.size.x
	canvas.draw_texture_rect_region(tex,destination,source,tint);return true
