extends RefCounted
const Art=preload("res://scripts/world3d/island_defense_models.gd")

static var unit_names:Dictionary={}
static func snapshot(land:Dictionary)->Array:
	if unit_names.is_empty():
		var catalogue:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/island-war-v4-published.json"))
		for unit:Dictionary in catalogue.cards:unit_names[unit.id]=unit.name
	var groups:Dictionary={}
	var result:Array=[]
	for b:Dictionary in land.get("buildings",[]):
		if b.hp<=0:continue
		var limits:=Vector2(float(b.min_range_m),float(b.range_m)) if b.has("min_range_m") and b.has("range_m") else Art.ranges(b.kind)
		result.append({"id":str(b.id),"label":Art.NAMES.get(b.kind,b.kind),"point":Vector2(b.x,b.y),"ranges":limits,"tower":true})
	for b:Dictionary in land.get("entities",[]):
		if b.get("side","")!="axis" or b.hp<=0 or b.get("seated",false) or b.get("phase","active")!="active":continue
		var point:=Vector2(b.x,b.y)
		var id:=str(b.get("company_id",b.id))
		var weapon:Dictionary=b.get("weapon",{})
		var ordinal:=id.get_slice("-C",1).to_int()
		var title:="驻防 · %s %d连"%[unit_names.get(b.get("unit_id",""),"守军"),ordinal]
		var row:Dictionary=groups.get_or_add(id,{"id":id,"label":title,"point":Vector2.ZERO,"n":0,"weapons":{},"tower":false})
		row.point+=point
		row.n+=1
		var arms:Array=[weapon]
		if b.get("secondary_weapon") is Dictionary:arms.append(b.secondary_weapon)
		if b.get("secondary") is Dictionary and b.secondary.get("weapon") is Dictionary:arms.append(b.secondary.weapon)
		for w:Dictionary in arms:
			if w.has("range_m") and not row.weapons.has(w.id):
				row.weapons[w.id]={"point":point,"name":str(w.get("name","武器")),"radius":float(w.range_m)}
	for row:Dictionary in groups.values():
		row.point/=float(row.n)
		result.append(row)
	return result

static func range_display(canvas:Control,world:Control,center:Vector2,radii:Vector2,label:String,ink:Color,line:int=0)->void:
	if radii.y<=0:return
	for r:float in [radii.x,radii.y]:
		if r<=0:continue
		var poly:=PackedVector2Array()
		for i in 65:
			poly.append(world.project(center+Vector2.from_angle(TAU*i/64.)*r))
		canvas.draw_polyline(poly,Color(ink,.85),2,true)
	var y:=80.+line*24.
	canvas.draw_rect(Rect2(16,y,360,23),Color("1d303de8"))
	canvas.draw_string(ThemeDB.fallback_font,Vector2(23,y+17),"%s   %s%d m"%[label,"%d–"%int(radii.x) if radii.x>0 else "",roundi(radii.y)],HORIZONTAL_ALIGNMENT_LEFT,347,15,ink)
	# At zoomed-in scales the range can cover the whole island.
	if line==0 and radii.y>world.camera.size*.6:
		var anchor:=Vector2(canvas.size.x-92,canvas.size.y-76)
		canvas.draw_rect(Rect2(anchor-Vector2(62,61),Vector2(124,122)),Color("17303fe6"))
		var scale_m:=52./maxf(radii.y,world.surface.frame.size.length()*.5)
		var coast:=PackedVector2Array()
		for p:Vector2 in world.surface.polygon:coast.append(anchor+(p-center)*scale_m)
		if coast.size()>2:coast.append(coast[0]);canvas.draw_polyline(coast,Color("88baa7"),1,true)
		canvas.draw_arc(anchor,radii.y*scale_m,0,TAU,64,ink,1.4,true)
		if radii.x>0:canvas.draw_arc(anchor,radii.x*scale_m,0,TAU,40,Color(ink,.6),1,true)
		canvas.draw_circle(anchor,2.5,Color.WHITE)

static func paint(map:Control)->void:
	for row:Dictionary in map.intel_rows:
		var at:Vector2=map.world3d.project(row.point)
		var color:=Color("ffad78") if row.tower else Color("ff8791")
		var selected:bool=row.id==map.intel_selected
		if Rect2(Vector2.ZERO,map.size).has_point(at):
			if row.tower:map.draw_rect(Rect2(at-Vector2(5,5),Vector2(10,10)),color,false,2)
			else:map.draw_circle(at,6,color);map.draw_arc(at,9,0,TAU,20,color,1.5)
			if selected or not row.tower:map.draw_string(map.font,at+Vector2(10,-6),row.label,HORIZONTAL_ALIGNMENT_LEFT,-1,15,color)
		if selected:
			if row.tower:range_display(map,map.world3d,row.point,row.ranges,row.label,color)
			else:
				var line:=0
				for weapon:Dictionary in row.weapons.values():
					range_display(map,map.world3d,weapon.point,Vector2(0,weapon.radius),weapon.name,color.lightened(.08*line),line)
					line+=1

static func pick(map:Control,p:Vector2)->String:
	var best:=""
	var gap:=28.
	for row:Dictionary in map.intel_rows:
		var d:float=map.world3d.project(row.point).distance_to(p)
		if d<gap:gap=d;best=row.id
	return best

