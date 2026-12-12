extends RefCounted
## A civilian coastal street for frozen coastal grids with few or no houses
## published by the game. The scene never enters the native facility index.
const HOMES := [
	["Residence",18.2,16.0,0],["Cottage",14.3,14.2,1],["Workshop",17.,13.,-1],
	["Cottage",14.3,14.2,2],["Flats",19.,14.,-1],["Cottage",14.3,14.2,1],["Residence",18.2,16.0,0]
]
const OFFSETS := [Vector2(-16,-28),Vector2(12,-34),Vector2(33,-13),Vector2(-33,-5),Vector2(-14,13),Vector2(63,44),Vector2(40,48)]
var roads:Array[Dictionary]=[]
var frontages:Array[Dictionary]=[]
var occupied:Array[Rect2]=[]
var original_yards:Array[Rect2]=[]
var reserve:Array[Rect2]=[]

func place(s,kit:Node3D,town:Array)->void:
	if not s.has_grid or s.land.get("town",{}).get("version","")!="coastal-town-v1" or town.size()>=5:return
	var public_roads:Array=s.land.get("terrain",{}).get("roads",[])
	if public_roads.is_empty():return
	_collect_streets(s,public_roads)
	if frontages.is_empty():return
	var center:=Vector2.ZERO
	var count:=0
	for row:Dictionary in s.land.get("buildings",[]):
		var p:=Vector2(float(row.get("x",0)),float(row.get("y",0)))-Vector2(s.origin)
		var facility:Node3D=s.facilities.get("building:"+str(row.get("id","")))
		var size:=Vector2(float(row.get("width_m",10)),float(row.get("length_m",10)))
		if is_instance_valid(facility):size=size.max(facility.get_meta("footprint_m",Vector2.ZERO))
		occupied.append(Rect2(p-size*.5,size).grow(1.4))
		center+=p
		count+=1
	if count>0:center/=count
	else:center=s.native_grid.origin+Vector2(s.native_grid.columns-1,s.native_grid.rows-1)*float(s.native_grid.cell_size)*.5-Vector2(s.origin)
	for row:Dictionary in town:
		var shape:PackedVector2Array=s.points(row.get("footprint",[]))
		if shape.size()>=3:occupied.append(_local_bounds(shape,s.origin).grow(1.4))
	for raw:Rect2 in s.get_meta("settlement_yard_bounds",[]):
		original_yards.append(raw)
		occupied.append(Rect2(raw.position-Vector2(s.origin),raw.size))
	for raw:Variant in s.land.get("obstacles",[]):
		var points:Variant=raw.get("polygon",[]) if raw is Dictionary else raw
		var shape:PackedVector2Array=s.points(points)
		if shape.size()>=3:occupied.append(_local_bounds(shape,s.origin).grow(1.4))
	for slot:Dictionary in s.land.get("terrain",{}).get("landing_slots",[]):
		var land_point:Dictionary=slot.get("land",{})
		var shore_point:Dictionary=slot.get("shore",{})
		if land_point.is_empty() or shore_point.is_empty():continue
		var a:=Vector2(land_point.x,land_point.y)-Vector2(s.origin)
		var b:=Vector2(shore_point.x,shore_point.y)-Vector2(s.origin)
		reserve.append(Rect2(a,Vector2.ZERO).expand(b).grow(float(slot.get("width_m",18))*.5+1.))
	var street:=Node3D.new()
	street.name="CompactCivilianStreet"
	street.set_meta("scenery_only",true)
	kit.add_child(street)
	var variant:=int(s.land.get("geography",{}).get("seed",714))%11
	for i in HOMES.size()-town.size():
		var spec:Array=HOMES[i]
		var size:=Vector2(spec[1],spec[2])
		var bias:Vector2=OFFSETS[i]
		if variant%2==1:bias.x=-bias.x
		var site:=_choose(s,size,center+bias+Vector2(variant-5,0))
		if site.is_empty():continue
		var node:Node3D
		if spec[3]>=0:
			node=kit.spawn_house(street,site.center,spec[3],site.yaw)
			_finish_cottage(kit,node,spec[3]==0,i)
			kit._old_finishes(node)
		else:
			var raised:bool=spec[0]=="Flats"
			var style:="workshop" if not raised else "terrace" if kit.climate=="arid" else "gable"
			var palette:String=["mint","ochre","coral","cobalt"][(variant+i)%4]
			var row:={"id":"scenic","floors":2 if raised else 1,"height_m":9.3 if raised else 5.5,"roof_style":style,"palette":palette,"art_variant":i+variant}
			var footprint:PackedVector2Array=site.shape.duplicate()
			for j in footprint.size():footprint[j]+=Vector2(s.origin)
			node=kit.town_block(street,row,footprint,s.origin)
			for key:String in ["native_height_m","native_center","native_floors","native_roof_style"]:
				if node.has_meta(key):node.remove_meta(key)
		node.name="%s_%02d"%[spec[0],i+1]
		node.set_meta("scenery_only",true)
		node.set_meta("plot_world",Rect2(site.bounds.position+Vector2(s.origin),site.bounds.size))
		node.set_meta("height_spread_m",site.spread)
		node.set_meta("frontage_distance_m",site.frontage)
		occupied.append(site.bounds.grow(2.8))
		original_yards.append(Rect2(site.bounds.position+Vector2(s.origin),site.bounds.size).grow(.8))
	if street.get_child_count()==0:
		street.free()
	else:
		s.set_meta("settlement_yard_bounds",original_yards)

func _finish_cottage(kit:Node3D,home:Node3D,two_storeys:bool,variant:int)->void:
	# The demo frontage faces its street. Finish the other two elevations so
	# a player looking down from the opposite street sees inhabited rooms.
	var details:Dictionary={}
	var width:=12.2 if two_storeys else 8.3
	var depth:=9. if two_storeys else 7.2
	for floor_index in (2 if two_storeys else 1):
		var y:=2.2+3.2*floor_index
		for x:float in [-width*.28,width*.28]:
			kit._window(details,Vector3(x,y,depth*.5+.08),1.12,1.45,PI,variant%2==0 and floor_index==0,false)
		for z:float in [-depth*.25,depth*.25]:
			kit._window(details,Vector3(-width*.5-.08,y,z),1.08,1.37,PI*.5,false,variant%3==0 and floor_index==0)
	kit._planter(details,Vector3(-width*.5-1.05,.21,depth*.22),1.1)
	kit._crate(details,Vector3(width*.28,.46,depth*.5+.88),.83)
	kit._attach_batches(home,details,"CottageSide_")

func _local_bounds(points:PackedVector2Array,origin:Vector2)->Rect2:
	var box:=Rect2(points[0]-origin,Vector2.ZERO)
	for p:Vector2 in points:box=box.expand(p-origin)
	return box

func _collect_streets(s,public_roads:Array)->void:
	for row:Dictionary in public_roads:
		var line:PackedVector2Array=s.points(row.get("points",[]))
		if line.size()<2:continue
		for i in line.size():line[i]-=Vector2(s.origin)
		var width:=float(row.get("width",5.))
		for border:PackedVector2Array in Geometry2D.offset_polyline(line,width*.5+1.1,Geometry2D.JOIN_SQUARE,Geometry2D.END_SQUARE):
			roads.append({"shape":border,"bounds":_local_bounds(border,Vector2.ZERO)})
		var next:=6.5
		for i in range(1,line.size()):
			var length:=line[i-1].distance_to(line[i])
			var axis:=line[i-1].direction_to(line[i])
			while next<=length:
				var verge:=line[i-1]+axis*next
				for sign_x in [-1.,1.]:
					frontages.append({"verge":verge,"out":axis.orthogonal()*sign_x,"width":width})
				next+=8.7
			next-=length

func _choose(s,size:Vector2,preferred:Vector2)->Dictionary:
	var candidates:Array[Dictionary]=[]
	for row:Dictionary in frontages:
		var out:Vector2=row.out
		var distance:float=row.width*.5+size.y*.5+2.7
		var p:Vector2=row.verge+out*distance
		if p.distance_squared_to(preferred)>142.*142.:continue
		candidates.append({"p":p,"out":out,"score":p.distance_squared_to(preferred),"frontage":distance})
	candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.score<b.score)
	for place:Dictionary in candidates:
		var p:Vector2=place.p
		var out:Vector2=place.out
		var side:=Vector2(out.y,-out.x)
		var pad:=size*.5
		var shape:=PackedVector2Array([p-side*pad.x-out*pad.y,p+side*pad.x-out*pad.y,p+side*pad.x+out*pad.y,p-side*pad.x+out*pad.y])
		var bounds:=_local_bounds(shape,Vector2.ZERO)
		var obstructed:=false
		for box:Rect2 in occupied+reserve:
			if box.intersects(bounds):obstructed=true;break
		if obstructed:continue
		for road:Dictionary in roads:
			if road.bounds.intersects(bounds) and not Geometry2D.intersect_polygons(road.shape,shape).is_empty():
				obstructed=true
				break
		if obstructed:continue
		var spread:=_dry_height_spread(s,p,side,out,pad)
		if spread>.70:continue
		return {"shape":shape,"bounds":bounds,"center":p,"yaw":atan2(out.x,out.y),"spread":spread,"frontage":place.frontage}
	return {}

func _dry_height_spread(s,p:Vector2,side:Vector2,out:Vector2,pad:Vector2)->float:
	var low:=INF
	var high:=-INF
	var grid=s.native_grid
	var nx:=ceili(pad.x*2./3.)
	var nz:=ceili(pad.y*2./3.)
	for x in nx+1:
		for z in nz+1:
			var pt:=p+side*pad.x*(2.*x/nx-1.)+out*pad.y*(2.*z/nz-1.)+Vector2(s.origin)
			if not grid.contains(pt):return INF
			var cell:Vector2=(pt-grid.origin)/grid.cell_size
			var biome:String=grid.biome_at(roundi(cell.x),roundi(cell.y))
			if biome not in ["grassland","grass","forest","woodland","bush"]:return INF
			var height:float=grid.height_at(pt)
			if height<grid.water_at(pt)+.52:return INF
			low=minf(low,height)
			high=maxf(high,height)
			if high-low>.7:return INF
	return high-low
