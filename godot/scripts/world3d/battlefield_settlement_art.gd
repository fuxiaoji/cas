extends "res://scripts/world3d/coastal_architecture.gd"
## Meter-scale civilian facades. Each mesh is built in the owning building's
## local space, including the roof hardware. This lets the normal condition
## renderer replace or restore the whole shell from one published state.

var climate := "temperate"
var night := false
var _textures:Dictionary={}
var _finishes:Dictionary={}
const FAMILIES := {
	"command":[-2,2,13,9,6], "warehouse":[-2,2,15,12,5],
	"workshop":[-3,2,15,12,5], "recycler":[-7,4,7,7,4],
	"power":[-5,3,8,8,4.3], "medical":[0,2,16,10,4.6],
	"research":[0,2,15,11,5.5], "dock":[0,0,13.8,8.8,6.5],
	"farm":[8,5,7,6,3.8]
}

func _palette() -> void:
	if not _materials.is_empty():
		return
	super._palette()
	for brick in [true,false]:
		var image:=Image.create_empty(128,128,false,Image.FORMAT_RGB8)
		for y in 128:
			var course:=floori(float(y)/16.0)
			for x in 128:
				var u: int=(x+16*(course%2))%32
				var v: int=y%16
				var grain:=float((x*97+y*131+x*y*23)%31)/950.0
				var blot:=.028*sin(TAU*(x/128.0+y/64.0))+.02*cos(TAU*y/32.0)
				var tint:=.92+grain+blot
				if brick:
					tint=.71 if u<=1 or v<=1 else .79+.05*sin(course*13+floori(float(x+16*(course%2))/32.0)*21)+grain+blot
					if u==2 or v==2:
						tint+=.11
				image.set_pixel(x,y,Color(tint,tint,tint))
		image.generate_mipmaps()
		_textures["masonry" if brick else "render"]=ImageTexture.create_from_image(image)
	var roof_tex:=Image.create_empty(128,128,false,Image.FORMAT_RGB8)
	var fleck:=FastNoiseLite.new()
	fleck.seed=83
	fleck.frequency=.085
	for y in 128:
		for x in 128:
			var dust:=.91+fleck.get_noise_2d(x,y)*.12+float((x*47+y*97+x*y*19)%19)/560.0
			roof_tex.set_pixel(x,y,Color(dust,dust,dust))
	roof_tex.generate_mipmaps()
	_textures["roof"]=ImageTexture.create_from_image(roof_tex)
	var colors:Dictionary={"mint":"96AB97","ochre":"C3AB80","coral":"AD765E","cobalt":"81949D",
		"blocks":"A69A83","brick":"A06751","mortar":"CCBEA1","edge":"DDD1B8",
		"reveal":"534C43","pane":"3E6270","glint":"9AB5B2","steel":"546766","patina":"668B86",
		"rust":"8E5B44","roof_metal":"7C8C87","roof_tiles":"AE6450","canvas":"568684",
		"sandstone":"CAB087","lime":"D9D4BD","snow_cap":"D9E4E3","damp":"827D66","membrane":"858985",
		"lit_window":"E6BF83","cool_window":"88A9AB","porch_lamp":"F8DA9D"}
	for key:String in colors:
		var material:=StandardMaterial3D.new()
		material.resource_name="Settlement_"+key
		material.albedo_color=Color(colors[key])
		material.roughness=.88
		if key in ["pane","steel","roof_metal","patina"]:
			material.roughness=.37
			material.metallic=.28 if key!="pane" else .14
		if key in ["brick","blocks","mortar","mint","ochre","coral","cobalt"]:
			_texture_paint(material,key in ["brick","blocks","coral"])
		elif key in ["snow_cap","roof_tiles","roof_metal","membrane","sandstone"]:
			_texture_paint(material,false)
			material.albedo_texture=_textures["roof"]
			material.uv1_scale=Vector3.ONE*.117
		if key in ["lit_window","cool_window","porch_lamp"]:
			material.emission_enabled=night
			material.emission=Color(colors[key])
			material.emission_energy_multiplier=.42 if key=="lit_window" else .18 if key=="cool_window" else .78
		_materials[key]=material

func set_light(lighting:String)->void:
	night=lighting.to_lower() in ["night","darkness","dusk"]
	for key:String in ["lit_window","cool_window","porch_lamp"]:
		if _materials.has(key):
			_materials[key].emission_enabled=night

func _texture_paint(paint:StandardMaterial3D,brick:bool)->void:
	paint.uv1_triplanar=true
	paint.uv1_scale=Vector3.ONE*(.35 if brick else .19)
	paint.albedo_texture=_textures["masonry" if brick else "render"]
	paint.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

func _old_finishes(node:Node3D)->void:
	for child in node.get_children():
		var mesh:=child as MeshInstance3D
		if mesh==null or not mesh.material_override is StandardMaterial3D:
			continue
		var original:=mesh.material_override as StandardMaterial3D
		var key:=original.resource_name.trim_prefix("Architecture_")
		if key not in ["mint","ivory","apricot","stone","cream","tile","tile_light","tile_dark","paving"]:
			continue
		if not _finishes.has(key):
			var changed:=original.duplicate() as StandardMaterial3D
			_texture_paint(changed,key in ["stone","mint","apricot"])
			var weathered:Color=original.albedo_color.lerp(Color("8F9184"),.24)
			if key.begins_with("tile") and climate=="winter":
				weathered=Color("C6D3CD").lerp(weathered,.19 if key=="tile_light" else .32)
			changed.albedo_color=weathered
			_finishes[key]=changed
		mesh.material_override=_finishes[key]

## Keep all vertex positions facility-local. The parent condition material
## measures fracture height in this space and saves each normal finish.
func _attach_batches(building:Node3D,b:Dictionary,prefix:String="Settlement_")->void:
	for key:String in b:
		var st:SurfaceTool=b[key]
		st.index()
		var part:=MeshInstance3D.new()
		part.name=prefix+key
		part.mesh=st.commit()
		part.material_override=_materials[key]
		building.add_child(part)

func _face(b:Dictionary,material:String,frame:Transform3D,x0:float,y0:float,x1:float,y1:float,depth:float=0.0)->void:
	if x1-x0<.001 or y1-y0<.001:
		return
	_quad(b,material,frame*Vector3(x0,y0,depth),frame*Vector3(x0,y1,depth),frame*Vector3(x1,y1,depth),frame*Vector3(x1,y0,depth))

func _recess(b:Dictionary,frame:Transform3D,x:float,y:float,w:float,h:float,flavor:int)->void:
	var xl:=x-w*.5
	var xr:=x+w*.5
	var top:=y+h
	var deep:=.18
	for ex:float in [xl,xr]:
		_quad(b,"reveal",frame*Vector3(ex,y,0),frame*Vector3(ex,top,0),frame*Vector3(ex,top,deep),frame*Vector3(ex,y,deep))
	_quad(b,"reveal",frame*Vector3(xl,top,0),frame*Vector3(xr,top,0),frame*Vector3(xr,top,deep),frame*Vector3(xl,top,deep))
	_face(b,"reveal",frame,xl,y,xr,top,deep)
	var glazing:="lit_window" if flavor%9==0 else "cool_window" if flavor%7==1 else "pane"
	_face(b,glazing,frame,xl+.075,y+.09,xr-.075,top-.075,deep-.015)
	_face(b,"steel",frame,x-.048,y+.04,x+.048,top-.05,deep-.042)
	_face(b,"glint",frame,xl+.09,top-.17,xr-.12,top-.10,deep-.05)
	if flavor%4==0:
		_face(b,"steel",frame,xl+.065,y+h*.57,xr-.065,y+h*.57+.075,deep-.048)
	_fbox(b,"edge",frame,Vector3(x,y-.025,-.087),Vector3(w+.26,.13,.32))

func _balcony_bay(b:Dictionary,frame:Transform3D,x:float,y:float,w:float,patio:bool)->void:
	var depth:=.95 if patio else 1.28
	_fbox(b,"blocks",frame,Vector3(x,y,-depth*.47),Vector3(w,.20,depth))
	_fbox(b,"edge",frame,Vector3(x,y+.14,-depth+.03),Vector3(w+.10,.11,.18))
	for i in 6:
		var across:=x-w*.48+float(i)*w*.96/5.0
		_fbox(b,"steel",frame,Vector3(across,y+.58,-depth+.03),Vector3(.073,.86,.073))
	_fbox(b,"patina",frame,Vector3(x,y+.97,-depth+.03),Vector3(w+.06,.10,.10))
	for side in [-1,1]:
		_fbox(b,"mortar",frame,Vector3(x+side*w*.48,y+.48,-depth*.45),Vector3(.125,.77,depth*.92))
	if patio:
		_fbox(b,"rust",frame,Vector3(x+.23*w,y+.29,-depth*.58),Vector3(.74,.35,.37))
		_fbox(b,"leaf",frame,Vector3(x+.23*w,y+.52,-depth*.58),Vector3(.85,.26,.44))

func _wall_unit(b:Dictionary,frame:Transform3D,x:float,y:float)->void:
	_fbox(b,"mortar",frame,Vector3(x,y,-.23),Vector3(1.06,.67,.46))
	for i in 4:
		_fbox(b,"steel",frame,Vector3(x-.30+i*.20,y,-.47),Vector3(.075,.46,.026))

func add_court_door(site:Node3D,frame:Transform3D)->void:
	var b:Dictionary={}
	_fbox(b,"blocks",frame,Vector3(0,1.25,-.11),Vector3(1.78,2.50,.25))
	_fbox(b,"reveal",frame,Vector3(0,1.18,-.252),Vector3(1.47,2.36,.10))
	_fbox(b,"patina",frame,Vector3(0,1.15,-.313),Vector3(1.31,2.24,.08))
	_fbox(b,"lit_window",frame,Vector3(0,1.65,-.363),Vector3(.87,.43,.035))
	_fbox(b,"edge",frame,Vector3(.47,1.02,-.389),Vector3(.09,.21,.055))
	_fbox(b,"steel",frame,Vector3(1.14,1.99,-.18),Vector3(.32,.38,.31))
	_fbox(b,"porch_lamp",frame,Vector3(1.14,1.99,-.347),Vector3(.24,.25,.045))
	_attach_batches(site,b,"CourtEntrance_")

func _awning(b:Dictionary,frame:Transform3D,x:float,height:float,width:float,depth:float)->void:
	for i in 8:
		var mid:=x-width*.5+(i+.5)*width/8.0
		_fbox(b,"canvas" if i%2==0 else "lime",frame,Vector3(mid,height,-depth*.49),Vector3(width/8.0,.10,depth))
		_fbox(b,"canvas" if i%2==0 else "lime",frame,Vector3(mid,height-.14,-depth+.035),Vector3(width/8.0,.24,.09))
	for sx:float in [x-width*.42,x+width*.42]:
		_beam(b,"steel",frame*Vector3(sx,height-.82,-.05),frame*Vector3(sx,height-.08,-depth*.83),.085,.085)

func _pipe_run(b:Dictionary,frame:Transform3D,x:float,height:float)->void:
	_fbox(b,"patina",frame,Vector3(x,height*.51,-.16),Vector3(.16,height*.94,.20))
	for i in 3:
		_fbox(b,"rust",frame,Vector3(x,height*(.18+i*.31),-.17),Vector3(.25,.10,.28))
	_beam(b,"patina",frame*Vector3(x,height*.055,-.16),frame*Vector3(x-.25,height*.026,-.34),.15,.15)

func _vent(b:Dictionary,base:Vector3,height:float,size:float)->void:
	_box(b,"steel",base+Vector3.UP*.08,Vector3(size*1.4,.16,size*1.32))
	_box(b,"rust",base+Vector3.UP*height*.49,Vector3(size*.82,height,size*.86))
	for i in 3:
		_box(b,"reveal",base+Vector3(0,height*.36+i*height*.18,-size*.44),Vector3(size*.62,.055,size*.04))
	_box(b,"roof_metal",base+Vector3.UP*height,Vector3(size*1.18,.13,size*1.15))

func _pallet(b:Dictionary,center:Vector3)->void:
	_box(b,"dark_wood",center+Vector3.UP*.14,Vector3(2.4,.26,1.27))
	for i in 3:
		_box(b,"wood_light",center+Vector3(0,.27,i*.39-.39),Vector3(2.47,.12,.26))
	for i in 2:
		_crate(b,center+Vector3(-.52+i*1.12,.33,0),.94)

## Floors and partitions hidden behind the intact shell become visible
## through the same fracture cut as the walls. Units never enter these rooms.
func _interior(b:Dictionary,cx:float,cz:float,w:float,d:float,residence:bool)->void:
	_box(b,"blocks",Vector3(cx,.39,cz),Vector3(w-.28,.22,d-.26))
	if residence:
		var landing:=3.14
		var doorway:float=cz-d*.5+2.0
		_box(b,"mortar",Vector3(cx-w*.16,landing,cz),Vector3(w*.64,.22,d-.30))
		_box(b,"mortar",Vector3(cx+w*.32,landing,cz+d*.23),Vector3(w*.32,.22,d*.49))
		_box(b,"mortar",Vector3(cx-w*.09,1.66,doorway+d*.35),Vector3(.22,2.52,d*.69))
		_box(b,"mortar",Vector3(cx-w*.29,4.12,cz-.18),Vector3(w*.36,1.75,.21))
		_box(b,"brick",Vector3(cx+1.20,1.67,cz+1.35),Vector3(.20,2.52,d*.46))
		for step in 10:
			var rise:=.255*(step+1)
			_box(b,"wood_light",Vector3(cx+w*.32,.5+rise*.5,cz-d*.37+step*.32),Vector3(1.32,rise,.34))
	else:
		var y:=2.99
		_box(b,"wood",Vector3(cx+w*.31,y,cz+d*.20),Vector3(w*.31,.19,d*.53))
		for z:float in [cz-d*.02,cz+d*.42]:
			for x:float in [cx+w*.19,cx+w*.43]:
				_box(b,"steel",Vector3(x,1.69,z),Vector3(.17,2.81,.17))
		for i in 3:
			_box(b,"steel",Vector3(cx,4.88,cz-d*.30+i*d*.30),Vector3(w-.37,.19,.18))

func finish_facility(node:Node3D,family:String)->void:
	if not FAMILIES.has(family):
		return
	_palette()
	_old_finishes(node)
	var shape:Array=FAMILIES[family]
	var cx:=float(shape[0])
	var cz:=float(shape[1])
	var w:=float(shape[2])
	var d:=float(shape[3])
	var h:=float(shape[4])
	var roof_y:=h+.42
	var industrial:=family in ["warehouse","workshop","recycler","power"]
	var front:=Transform3D(Basis.IDENTITY,Vector3(cx,0,cz-d*.5-.17))
	var side:=Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(cx+w*.5+.12,0,cz))
	var b:Dictionary={}
	# Side panes of the old models are opaque walls. Black rebated panels and
	# outward reveals create real depth without cutting through another facade.
	for i in (4 if industrial else 3):
		var window_w:=d/(6.0 if industrial else 5.9)
		var x:float=-d*.34+i*d*.68/(3.0 if industrial else 2.0)
		var pane_y:=h*(.56 if industrial else .31)
		var face:=Transform3D(side.basis,side*Vector3(0,0,-.34))
		_fbox(b,"reveal",face,Vector3(x,pane_y+.66,.41),Vector3(window_w*1.22,1.52,.35))
		_face(b,"blocks",face,x-window_w*.62,pane_y-.12,x+window_w*.62,pane_y+1.48,.28)
		_recess(b,face,x,pane_y,window_w,1.34,i)
	if family=="command":
		for x:float in [-w*.29,0.0,w*.29]:
			var pocket:=Transform3D(front.basis,front*Vector3(0,0,-.31))
			_fbox(b,"reveal",pocket,Vector3(x,5.06,.41),Vector3(1.76,1.44,.35))
			_recess(b,pocket,x,4.42,1.55,1.28,0)
		_awning(b,front,-w*.30,3.44,2.38,1.25)
		for x:float in [-w*.44,w*.44]:
			for level in 5:
				_fbox(b,"blocks",front,Vector3(x,.68+.31*level,-.052),Vector3(.39,.23,.15))
	elif industrial:
		_awning(b,front,0,h-.32,minf(w*.62,10),1.92)
		var tag:=Transform3D(front.basis,front*Vector3(0,0,-.04))
		_fbox(b,"patina",tag,Vector3(w*.29,h-.34,-.02),Vector3(1.44,.46,.12))
		for n in 3:
			_fbox(b,"edge",tag,Vector3(w*.29-.32+n*.24,h-.34,-.092),Vector3(.12,.20,.018))
	else:
		_awning(b,front,-w*.23,h-.35,minf(2.85,w*.35),1.02)
	_pipe_run(b,front,w*.46,h+.23)
	_pipe_run(b,side,d*.40,h+.23)
	if family not in ["medical","research","dock"]:
		var x:=cx+w*.22
		var roof_height:=roof_y+w*.23*(1.0-absf(x-cx)/(w*.5))
		if family=="workshop":
			x=cx
			roof_height=7.0
		_vent(b,Vector3(x,roof_height-.12,cz+d*.16),1.14,1.15)
	if industrial:
		_pallet(b,Vector3(cx+w*.56,.17,cz-d*.44))
	if family in ["command","warehouse","workshop"]:
		_interior(b,cx,cz,w,d,family=="command")
	var plot:Vector2=node.get_meta("footprint_m")
	if family in ["warehouse","command","workshop","dock"]:
		var half_width:=plot.x*.5
		for i in 3:
			var at:=Vector3(-half_width+1.76+i*1.3,.62,-plot.y*.5+1.08)
			_box(b,"blocks",at,Vector3(1.25,.93,.34))
			_box(b,"edge",at+Vector3.UP*.51,Vector3(1.3,.12,.44))
		node.set_meta("street_fittings",true)
	_attach_batches(node,b)
	node.set_meta("settlement_detail",true)

func town_block(parent:Node3D,row:Dictionary,outline:PackedVector2Array,local_origin:Vector2)->Node3D:
	_palette()
	var center:=Vector2.ZERO
	for corner in outline:
		center+=corner
	center/=float(outline.size())
	var edge:=outline[1]-outline[0]
	var size:=Vector2(edge.length(),outline[1].distance_to(outline[2]))
	var heading:=-edge.angle()
	var local_center:=center-local_origin
	var root:=_root(parent,"Town_"+str(row.get("id","")),local_center,size,heading)
	var floors:=maxi(1,int(row.get("floors",1)))
	var height:=maxf(1.8,float(row.get("height_m",floors*3.2)))
	var style:=str(row.get("roof_style","terrace"))
	var variant:=int(row.get("art_variant",0))
	var wall:=str(row.get("palette","ochre"))
	if wall not in ["mint","ochre","coral","cobalt"]:
		wall="ochre"
	var reserve:=minf(height*.24,2.65 if style=="gable" else 1.64 if style=="workshop" else 2.85)
	var wall_top:=height-reserve
	var w:=maxf(.9,size.x-3.3)
	var d:=maxf(.9,size.y-3.8)
	var z0:=.04
	var b:Dictionary={}
	var base_depth:=.26
	for corner in outline:
		base_depth=maxf(base_depth,root.position.y-float(_height_at.call(corner.x-local_origin.x,corner.y-local_origin.y))+.10)
	_box(b,"blocks",Vector3(0,-base_depth*.5+.05,z0),Vector3(w+.35,base_depth+.1,d+.33))
	for side in 4:
		var direction:=Basis(Vector3.UP,-PI*.5*side)
		var frontage:=w if side%2==0 else d
		var offset:=direction*Vector3(0,0,-(d if side%2==0 else w)*.5)
		var frame:=Transform3D(direction,offset+Vector3(0,0,z0))
		_native_face(b,frame,frontage,wall_top,floors,wall,variant+side,side)
	var roof_tint:="snow_cap" if climate=="winter" else "sandstone" if climate=="arid" else "roof_tiles" if style=="gable" else "membrane" if style=="terrace" else "roof_metal"
	_box(b,"edge",Vector3(0,wall_top-.035,z0),Vector3(w+.33,.15,d+.25))
	match style:
		"gable":
			for side in [-1,1]:
				var angle:=atan2(reserve,w*.5+.22)
				var length:=Vector2(w*.5+.22,reserve).length()
				_box(b,roof_tint,Vector3(side*(w*.25+.095),wall_top+reserve*.5-.09,z0),Vector3(length,.15,d+.32),Basis(Vector3.FORWARD,side*angle))
			for z:float in [z0-d*.5,z0+d*.5]:
				var p:=Vector3(-w*.5,wall_top-.06,z)
				var q:=Vector3(0,height-.09,z)
				var r:=Vector3(w*.5,wall_top-.06,z)
				_tri(b,wall,p,q,r)
				_tri(b,wall,r,q,p)
			_box(b,"edge",Vector3(0,height-.08,z0),Vector3(.22,.16,d+.33))
			_vent(b,Vector3(w*.30,wall_top+reserve*.32,z0+d*.20),reserve*.43,.86)
			# Shallow weather caps, skylights and brick flues follow the published
			# roof slopes, beneath the ridge. They break up the large NPC roof planes.
			var roof_angle:=atan2(reserve,w*.5+.22)
			for i in 3:
				var toward:float=-1. if i%2==0 else 1.
				var sx:=toward*w*(.21+.07*(i%2))
				var sz:=z0+d*(-.26+.24*i)
				var sy:=wall_top+reserve*(1.0-absf(sx)/(w*.5+.22))
				var basis:=Basis(Vector3.FORWARD,toward*roof_angle)
				_box(b,"steel",Vector3(sx,sy+.04,sz),Vector3(1.83,.20,3.10),basis)
				_box(b,"snow_cap" if climate=="winter" else "glint",Vector3(sx,sy+.15,sz),Vector3(1.58,.10,2.87),basis)
				for mullion in [-1,1]:
					_box(b,"steel",Vector3(sx,sy+.233,sz+mullion*.49),Vector3(1.73,.055,.064),basis)
			_vent(b,Vector3(-w*.34,wall_top+reserve*.30,z0-d*.18),reserve*.50,minf(2.16,w*.075))
			for i in 4:
				var z:float=z0-d*.34+i*d*.22
				_beam(b,"rust",Vector3(-w*.49,wall_top+.12,z),Vector3(-.26,height-.19,z),.075,.11)
			for side in [-1,1]:
				_box(b,"snow_cap" if climate=="winter" else "patina",Vector3(side*(w*.5+.18),wall_top-.005,z0),Vector3(.19,.22,d+.25))
		"workshop":
			var roofs:=clampi(roundi(w/12.0),2,6)
			var step:=w/float(roofs)
			for i in roofs:
				var x:float=-w*.5+i*step
				var top:=height-.11
				var low:=wall_top+.05
				var angle:=atan2(top-low,step)
				_box(b,roof_tint,Vector3(x+step*.5,(top+low)*.5,z0),Vector3(Vector2(step,top-low).length(),.17,d+.19),Basis(Vector3.FORWARD,-angle))
				_box(b,"pane",Vector3(x+step-.075,(top+low)*.5,z0),Vector3(.15,top-low,d))
				for z:float in [z0-d*.5,z0+d*.5]:
					var a:=Vector3(x,low,z)
					var c:=Vector3(x+step,top,z)
					var e:=Vector3(x+step,low,z)
					_tri(b,wall,a,c,e)
					_tri(b,wall,e,c,a)
		_:
			_box(b,roof_tint,Vector3(0,wall_top+.06,z0),Vector3(w+.14,.15,d+.16))
			for side in [-1,1]:
				var coping:=minf(.67,reserve*.72)
				_box(b,"blocks",Vector3(w*.5*side,wall_top+coping*.5,z0),Vector3(.22,coping,d+.18))
				_box(b,"edge",Vector3(w*.5*side,wall_top+coping-.02,z0),Vector3(.31,.09,d+.25))
				_box(b,"blocks",Vector3(0,wall_top+coping*.5,z0+d*.5*side),Vector3(w,coping,.22))
			for i in 3:
				var x:float=-w*.32+i*w*.18
				_vent(b,Vector3(x,wall_top+.12,z0+d*.23),reserve*.52,minf(2.10,w*.075))
				_box(b,"patina",Vector3(x+.5,wall_top+.28,z0+d*.05),Vector3(.27,.28,d*.35))
			var cabin:=Vector3(w*.20,wall_top+reserve*.44,z0-d*.21)
			var cabin_w:=w*.18
			var cabin_d:=d*.17
			_box(b,"mortar",cabin,Vector3(cabin_w,reserve*.86,cabin_d))
			_box(b,"edge",cabin+Vector3.UP*reserve*.44,Vector3(cabin_w+.30,.14,cabin_d+.30))
			_box(b,"steel",cabin+Vector3(0,-.03,-cabin_d*.5-.07),Vector3(minf(1.25,cabin_w*.25),reserve*.75,.15))
			for seam in 5:
				_box(b,"patina",Vector3(-w*.40+w*.18*seam,wall_top+.155,z0),Vector3(.075,.035,d*.93))
	_attach_batches(root,b)
	root.set_meta("settlement_detail",true)
	root.set_meta("native_floors",floors)
	root.set_meta("native_height_m",height)
	root.set_meta("native_roof_style",style)
	root.set_meta("native_center",center)
	return root

func _native_face(b:Dictionary,frame:Transform3D,w:float,height:float,floors:int,wall:String,variant:int,side:int)->void:
	var bays:=clampi(roundi(w/4.45),2,18)
	var bay:=w/float(bays)
	var story:=height/float(floors)
	for level in floors:
		var y:=story*level
		var sill:=y+story*.22
		var head:=y+story*.80
		_face(b,wall,frame,-w*.5,y,w*.5,sill)
		_face(b,wall,frame,-w*.5,head,w*.5,y+story)
		for col in bays:
			var left:=col*bay-w*.5
			var right:=left+bay
			var mid:=(left+right)*.5
			var opening:=bay*(.58 if (variant+level+col)%5==0 else .47)
			_face(b,wall,frame,left,sill,mid-opening*.5,head)
			_face(b,wall,frame,mid+opening*.5,sill,right,head)
			if side==0 and col==bays/2 and level==0:
				_fbox(b,"reveal",frame,Vector3(mid,head*.5,-.06),Vector3(opening+.18,head,.16))
				_fbox(b,"patina",frame,Vector3(mid,head*.48,-.165),Vector3(opening*.83,head*.93,.07))
				_fbox(b,"glint",frame,Vector3(mid,head*.65,-.218),Vector3(opening*.65,head*.31,.025))
				_fbox(b,"steel",frame,Vector3(mid+opening*.70,head*.80,-.13),Vector3(.43,.41,.28))
				_fbox(b,"porch_lamp",frame,Vector3(mid+opening*.70,head*.80,-.275),Vector3(.29,.29,.07))
			else:
				_recess(b,frame,mid,sill,opening,head-sill,level*5+col*7+variant)
				if level>0 and side in [0,1] and ((col+variant)%4==1 or (col+variant)%7==4):
					_balcony_bay(b,frame,mid,sill-.16,minf(bay*.88,3.95),level%3==1)
				elif level>0 and side in [1,3] and (col*3+level+variant)%11==0:
					_wall_unit(b,frame,mid+opening*.58,sill-.35)
		if level>0 and (level%2==0 or side==0):
			_fbox(b,"mortar",frame,Vector3(0,y-.075,-.055),Vector3(w,.13,.16))
	if side==0:
		_awning(b,frame,bay*.5 if bays%2==0 else 0.0,story*.84,minf(w*.33,6.2),1.09)
		for s in [-1,1]:
			var entrance:float=s*w*.30
			_fbox(b,"blocks",frame,Vector3(entrance,.09,-.71),Vector3(w*.29,.18,1.40))
			_fbox(b,"brick",frame,Vector3(entrance,.43,-1.36),Vector3(w*.22,.69,.22))
			_fbox(b,"edge",frame,Vector3(entrance,.81,-1.36),Vector3(w*.22+.12,.10,.30))
			_fbox(b,"leaf",frame,Vector3(entrance,.91,-1.07),Vector3(w*.17,.42,.29))
	for x:float in [-w*.5+.44,w*.5-.49]:
		_pipe_run(b,frame,x,height)
	# Discrete chipped plaster and historic repairs stay down at street level.
	for i in clampi(roundi(w/5),3,13):
		var x:=fmod(i*4.71+variant*1.13,w*.86)-w*.43
		var low:=.10+.08*(i%3)
		_face(b,"damp",frame,x,low,x+.63+.23*(i%4),low+.09+.095*(i%2),-.025)
