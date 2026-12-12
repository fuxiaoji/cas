extends RefCounted
## Repositions original-mode targets onto real, native-approved construction plots.
## Historical scenarios and already saved operations never pass through this adapter.
const Settings=preload("res://scripts/coastal_map_settings.gd")
const Core=preload("res://scripts/core_bridge.gd")
const DATA:String="res://data/island-war-v4-published.json"
static var previews:Dictionary={}

static func adapt(source:Dictionary)->Dictionary:
	var request:Dictionary=source.duplicate(true)
	request.version=Settings.VERSION
	if not request.has("geography"):request["geography"]=Settings.geography()
	# New operations explicitly opt in; an existing operation/replay keeps its tuning.
	request["coastal_tuning"]=Settings.COMBAT_TUNING
	if str(request.geography.get("id","")).begins_with("compact-"):
		request["island_controls"]=Core.RTS_PROFILE
		request["island_airlift"]="flight-pass-v1"
		request["island_balance"]="compact-balance-v2"
		var filename:=OS.get_environment("CAS_ISLAND_FIELD_BOOK")
		var book:Variant=JSON.parse_string(FileAccess.get_file_as_string(filename if not filename.is_empty() else "res://data/island-field-book.json"))
		request["island_field_book"]=book if book is Dictionary else {"format":"invalid"}
		request.island_field_book["unit_autonomy"]="island-v3"
		request.island_field_book["vehicle_loadout"]="island-v1"
	var island:Dictionary=request.get("island",{})
	var original_forts:Array=island.get("forts",[])
	var own_layout:bool=not original_forts.is_empty()
	if own_layout and not str(request.geography.get("id","")).begins_with("compact-"):return {"ok":true,"request":request}
	var catalogue:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var targets:Array=catalogue.get("islands",[])
	if targets.is_empty():return {"ok":false,"message":"海岸行动目标尚未就绪"}
	var target:Dictionary=targets[0]
	for row:Dictionary in targets:
		if str(row.id)==str(island.get("npc_id","")):target=row;break
	var level:int=clampi(int(island.get("island_level",1)),1,5)
	var preview_key:String="%s/%d"%[str(request.geography.id),level]
	if not previews.has(preview_key):
		var core=Core.new()
		var reply:Dictionary=core.request({"op":"island_home_preview","version":Settings.VERSION,"seed":int(request.geography.get("seed",714)),"hq_level":level,"buildings":[],"geography":request.geography})
		core.close()
		if not reply.get("ok",false):return {"ok":false,"message":str(reply.get("error","海岸地理尚未就绪"))}
		previews[preview_key]={"grid":reply.data.construction_grid,"placement":reply.data.island_war.placement}
	var preview:Dictionary=previews[preview_key]
	var grid:Dictionary=preview.grid
	var origin:=Vector2(float(grid.origin.x),float(grid.origin.y))
	var spacing:float=float(grid.cell_size_m)
	var corner:Dictionary=preview.placement.origin
	var dimensions:=Vector2(float(preview.placement.width_m),float(preview.placement.height_m))
	var cells:Array=grid.buildable_cells.duplicate()
	var world:Callable=func(c:Dictionary)->Vector2:return origin+(Vector2(float(c.x),float(c.y))+Vector2(.5,.5))*spacing
	cells.sort_custom(func(a,b):return world.call(a).distance_squared_to(Vector2(14600,13045))<world.call(b).distance_squared_to(Vector2(14600,13045)))
	var occupied:Array[Vector2]=[]
	var forts:Array=[]
	var source_forts:Array=original_forts if own_layout else target.forts.duplicate(true)
	if not own_layout and request.get("island_controls","")==Core.RTS_PROFILE and request.get("mode","")=="raid":
		var bonus:String=str({"rust_quay":"burst_turret","cloudbreak":"watchtower"}.get(str(target.id),""))
		if not bonus.is_empty():
			source_forts.append({"id":"coast-"+bonus,"kind":bonus,"level":1,"hp":100})
	for original:Dictionary in source_forts:
		if own_layout:
			var desired:=Vector2(float(corner.x),float(corner.y))+dimensions*Vector2(float(original.x),float(original.y))
			cells.sort_custom(func(a,b):return world.call(a).distance_squared_to(desired)<world.call(b).distance_squared_to(desired))
		var found:bool=false
		for cell:Dictionary in cells:
			var point:Vector2=world.call(cell)
			var spacing_m:float=40.0 if own_layout or str(original.get("id","")).begins_with("coast-") else 70.0
			if occupied.any(func(p:Vector2):return p.distance_to(point)<spacing_m):continue
			var fort:Dictionary=original.duplicate(true)
			var position:Vector2=(point-Vector2(float(corner.x),float(corner.y)))/dimensions
			fort.x=position.x;fort.y=position.y;forts.append(fort);occupied.append(point);found=true;break
		if not found:return {"ok":false,"message":"该岛屿的合法建设空间不足，请选择较小规模的行动"}
	island["forts"]=forts;request["island"]=island
	return {"ok":true,"request":request}
