extends "res://scripts/world3d/coastal_architecture.gd"
## CAS facility art pass. Existing world positions, plots and game rules remain authoritative.
## The additions are scenery meshes only: no CollisionObject, gameplay radius or new facility.

const REVISION := "salvage-facility-finish-v2"
const DEFENSE_FAMILIES := ["coastal_gun","air_defense","machine_gun","mortar","anti_ship","repair_node","trench"]
const CREW_PALETTES := {
	"coastal_gun": "sf_enamel_teal",
	"air_defense": "sf_enamel_indigo",
	"machine_gun": "sf_enamel_ochre",
	"mortar": "sf_enamel_coral",
	"anti_ship": "sf_enamel_blue",
	"repair_node": "sf_enamel_green",
	"trench": "sf_enamel_clay"
}
static var _finish_cache: Dictionary = {}
static var _patina_textures: Dictionary = {}

func _palette() -> void:
	super._palette()
	var colors := {"sf_mortar":"9a9782","sf_chips":"b2aa8d","sf_tar":"6c6f64","sf_rust":"915a47","sf_dark":"4e5651","sf_seagreen":"5b8179","sf_new":"72958b","sf_cream":"d6c8a4","sf_gold":"d6ab5c","sf_canvas":"a8a98a","sf_cloth":"b6c5b6","sf_crate":"907d60","sf_enamel_cream":"eee2c6","sf_enamel_teal":"409e90","sf_enamel_indigo":"847abc","sf_enamel_ochre":"d8a05c","sf_enamel_coral":"bf776c","sf_enamel_blue":"5799bc","sf_enamel_green":"82a461","sf_enamel_clay":"c48e72"}
	for key: String in colors:
		if _materials.has(key):continue
		var material := StandardMaterial3D.new()
		material.resource_name=key
		material.albedo_color=Color(colors[key])
		material.roughness=.91
		material.albedo_texture=_patina("metal" if key in ["sf_dark","sf_rust","sf_seagreen","sf_new"] else "stone")
		material.uv1_triplanar=true
		material.uv1_scale=Vector3(.18,.18,.18)
		_materials[key]=material

static func _patina(style: String) -> ImageTexture:
	if _patina_textures.has(style):return _patina_textures[style] as ImageTexture
	var image:=Image.create(128,128,false,Image.FORMAT_RGB8)
	var broad:=FastNoiseLite.new()
	broad.seed=227
	broad.frequency=.043
	broad.fractal_octaves=3
	var grain:=FastNoiseLite.new()
	grain.seed=681
	grain.frequency=.44
	for y in 128:
		for x in 128:
			# Broad salt bleaching, small weather spots and warm exposed underpaint.
			var field:=broad.get_noise_2d(x,y)
			var fine:=grain.get_noise_2d(x,y)
			var shade:=clampf(.94+field*.12+fine*.035,.72,1.0)
			var color:=Color(shade,shade,shade)
			if style=="metal" and field<-.25:
				var rust:=smoothstep(.25,.59,-field)*.45
				color=color.lerp(Color(.71,.47,.31),rust)
			else:
				color=color.lerp(Color(.98,.96,.90),maxf(0,field)*.26)
			image.set_pixel(x,y,color)
	image.generate_mipmaps()
	var result:=ImageTexture.create_from_image(image)
	_patina_textures[style]=result
	return result

static func _weathered(source: StandardMaterial3D, is_defense: bool) -> StandardMaterial3D:
	var label:=source.resource_name.to_lower()
	# Keep windows, plants, lamps and already textured authored materials legible.
	if source.albedo_texture!=null or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or label.contains("glass") or label.contains("glint") or label.contains("leaf") or label.contains("flower") or label.contains("snow"):
		return source
	var key:=str(source.albedo_color)+":"+label+":"+str(is_defense)
	if _finish_cache.has(key):return _finish_cache[key] as StandardMaterial3D
	var weather:=source.duplicate() as StandardMaterial3D
	var metal:=label.contains("iron") or label.contains("steel") or label.contains("teal") or label.contains("rust") or label.contains("blue") or label.contains("copper")
	weather.albedo_texture=_patina("metal" if metal else "stone")
	weather.uv1_triplanar=true
	weather.uv1_scale=Vector3(.18,.18,.18)
	weather.roughness=.91
	if is_defense:
		weather.albedo_color=source.albedo_color.lerp(Color("a8aa92") if metal else Color("b9b09b"),.16 if metal else .12)
	weather.resource_name="CoastalPatina_"+source.resource_name
	_finish_cache[key]=weather
	return weather

func _finish(root:Node3D,b:Dictionary)->void:
	# Unlike the original architecture factory, this painter is a sibling of
	# the facility. Set ownership on the actual model, not on the painter.
	var triangles:=0
	for key:String in b:
		var st:SurfaceTool=b[key]
		st.index()
		var mesh:=st.commit()
		var part:=MeshInstance3D.new()
		part.name="Geometry_"+key
		part.mesh=mesh
		part.material_override=_materials[key]
		root.add_child(part)
		part.owner=root
		triangles+=(mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()/3
	root.set_meta("triangle_count",triangles)
	root.set_meta("material_batches",b.size())

func apply(facility: Node3D, family: String, native_kind: String, level: int) -> void:
	if facility.has_meta("salvage_finish"):return
	var plot:Vector2=facility.get_meta("footprint_m",Vector2.ZERO)
	if plot.x<8.0 or plot.y<8.0:return
	_palette()
	var defense:=family in DEFENSE_FAMILIES or native_kind in ["machine_gun","mortar","anti_ship"]
	var art_level:=clampi(level,1,3)
	for child:Node in facility.get_children():
		if child is MeshInstance3D and child.material_override is StandardMaterial3D:
			child.material_override=_weathered(child.material_override,defense)
	var b:Dictionary={}
	var hx:=plot.x*.5
	var hz:=plot.y*.5
	# All local markings and props are inside the original plot and share the plinth.
	# The front approach (-Z) and the centre of the building stay untouched.
	_paved_patches(b,hx,hz,art_level,defense)
	var side:float=1.0 if absi(native_kind.hash())%2==0 else -1.0
	var corner:=Vector3(side*(hx-2.0),.13,hz-2.05)
	match family:
		"command":_notice_board(b,corner,"sf_seagreen",art_level)
		"recycler":_salvage_pallet(b,corner,art_level)
		"workshop":_tool_cart(b,corner,art_level)
		"power":_service_cabinet(b,corner,"sf_seagreen",art_level)
		"farm":_water_box(b,corner,art_level)
		"warehouse":_salvage_pallet(b,corner,art_level)
		"medical":_notice_board(b,corner,"sf_cloth",art_level)
		"research":_service_cabinet(b,corner,"sf_new",art_level)
		"dock":_tool_cart(b,corner,art_level)
		"barracks":_notice_board(b,corner,"sf_canvas",art_level)
		"coastal_gun":_service_cabinet(b,corner,"sf_seagreen",art_level)
		"air_defense":_service_cabinet(b,corner,"sf_gold",art_level)
		"machine_gun":_salvage_pallet(b,corner,art_level)
		"mortar":_rolled_canvas(b,corner,art_level)
		"anti_ship":_tool_cart(b,corner,art_level)
		"repair_node":_repair_supplies(b,corner,art_level)
		"trench":_rolled_canvas(b,corner,art_level)
		_:_salvage_pallet(b,corner,art_level)
	if defense:
		_remnant_details(b,family,hx,hz,art_level)
		var crew_tint:String=CREW_PALETTES.get(family,"sf_enamel_teal")
		_crew_identity(b,family,hx,hz,art_level,crew_tint)
		facility.set_meta("decorative_identity",crew_tint)
	if defense and art_level>=2:
		var tint:String=CREW_PALETTES.get(family,"sf_enamel_teal")
		# A visible reused maintenance awning; no change to the device itself.
		_yard_awning(b,Vector3(-side*(hx-2.3),.14,hz-2.3),tint,art_level)
	var old_triangles:=int(facility.get_meta("triangle_count",0))
	var old_materials:=int(facility.get_meta("material_batches",0))
	_finish(facility,b)
	facility.set_meta("triangle_count",old_triangles+int(facility.get_meta("triangle_count",0)))
	facility.set_meta("material_batches",old_materials+int(facility.get_meta("material_batches",0)))
	facility.set_meta("salvage_finish",REVISION)
	facility.set_meta("salvage_art_level",art_level)
	facility.set_meta("salvage_art_family",family)

func _crew_identity(b:Dictionary,family:String,hx:float,hz:float,level:int,tint:String)->void:
	# These invented resident-painted emblems and service markers are purely
	# decorative. The original device, plinth, occupied plot and state are unchanged.
	var plaque:=Vector3(-hx+2.22,.210,-hz+1.48)
	_box(b,"sf_dark",plaque,Vector3(3.3,.049,2.3))
	_box(b,tint,plaque+Vector3(0,.035,0),Vector3(3.04,.036,2.04))
	var cream:="sf_enamel_cream"
	var emblem:=plaque+Vector3(0,.061,-.16)
	match family:
		"coastal_gun":
			for z:float in [-.36,.12]:
				for x:float in [-.47,.47]:
					_box(b,cream,emblem+Vector3(x,0,z),Vector3(1.07,.025,.17),Basis(Vector3.UP,.30 if x<0 else -.30))
		"air_defense":
			for i in 6:
				var angle:=float(i)*TAU/6
				_box(b,cream,emblem+Vector3(cos(angle)*.43,0,sin(angle)*.43),Vector3(.49,.025,.13),Basis(Vector3.UP,-angle+.5*PI))
		"machine_gun":
			for x:float in [-.59,0,.59]:
				_box(b,cream,emblem+Vector3(x,0,0),Vector3(.42,.025,.48),Basis(Vector3.UP,PI*.25))
		"mortar":
			for i in 3:
				_box(b,cream,emblem+Vector3(-.65+i*.65,0,.17-float(i%2)*.45),Vector3(.45,.025,.45),Basis(Vector3.UP,PI*.25))
		"anti_ship":
			_box(b,cream,emblem,Vector3(.95,.025,.95),Basis(Vector3.UP,PI*.25))
			_box(b,tint,emblem+Vector3(0,.022,0),Vector3(.54,.025,.54),Basis(Vector3.UP,PI*.25))
		"repair_node":
			_box(b,cream,emblem,Vector3(1.20,.025,.28))
			_box(b,cream,emblem,Vector3(.28,.025,1.20))
		_:
			_box(b,cream,emblem,Vector3(1.5,.025,.22))
	# Grade tabs use the actual level's visual tier. No extra gameplay meaning.
	for i in level:
		_box(b,cream,plaque+Vector3(-.37*(level-1)+.74*i,.064,.67),Vector3(.44,.028,.18))
	# A short decorative waymarker echoes the paving emblem from normal eye angles.
	var p:=Vector3(hx-1.67,.12,-hz+1.10)
	_box(b,"sf_chips",p+Vector3(0,.13,0),Vector3(1.2,.26,.86))
	for x:float in [-.39,.39]:
		_box(b,"sf_rust",p+Vector3(x,.62,0),Vector3(.12,.98,.14))
	_box(b,"sf_dark",p+Vector3(0,1.02,-.06),Vector3(1.29,.54,.16))
	_box(b,tint,p+Vector3(0,1.02,-.15),Vector3(1.15,.41,.08))
	for i in level:
		_box(b,cream,p+Vector3(-.32+.32*i,1.02,-.21),Vector3(.18,.24,.026))
	if level>=2:
		_box(b,cream,p+Vector3(0,1.33,.03),Vector3(1.45,.11,.38),Basis(Vector3.RIGHT,.09))
	if level>=3:
		for x:float in [-.54,.54]:
			_box(b,"sf_gold",p+Vector3(x,1.39,.03),Vector3(.12,.13,.24))

func _paved_patches(b:Dictionary,hx:float,hz:float,level:int,defense:bool)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=271+roundi(hx*10.0)+roundi(hz*10.0)
	# Discoloured slabs along the two side strips, never an extra wall or barrier.
	for side:float in [-1.0,1.0]:
		for n in 4:
			var z:float=-hz*.68+n*hz*.43
			_box(b,"sf_mortar" if n%2==0 else "sf_chips",Vector3(side*(hx-.74),.163,z),Vector3(.87,.042,hz*.27),Basis(Vector3.UP,rng.randf_range(-.06,.06)))
		for n in 3:
			var z:float=hz*.75+n*.23
			_box(b,"sf_tar",Vector3(side*(hx-.71),.192,z),Vector3(.48,.025,.04),Basis(Vector3.UP,rng.randf_range(-.2,.2)))
	# Small irregular, low masonry chips. Art only, no extra collision.
	for i in 8:
		var side:float=-1.0 if i%2==0 else 1.0
		var p:=Vector3(side*(hx-.65-rng.randf_range(0,.25)),.22,hz*.55+rng.randf_range(0,hz*.24))
		_box(b,"sf_chips",p,Vector3(rng.randf_range(.18,.43),.14,rng.randf_range(.20,.48)),Basis(Vector3.UP,rng.randf()*TAU))
	if defense:
		for i in 6:
			_box(b,"sf_gold",Vector3(-2.1+i*.76,.178,hz-.58),Vector3(.42,.035,.22),Basis(Vector3.UP,-.36))
	if level>1:
		_box(b,"sf_cream",Vector3(0,.168,hz-.86),Vector3(3.1,.029,.34))
		for i in level-1:
			_box(b,"sf_new",Vector3(-.5+i*1.03,.192,hz-.86),Vector3(.63,.034,.28))

func _service_cabinet(b:Dictionary,at:Vector3,tint:String,level:int)->void:
	_box(b,"sf_dark",at+Vector3(0,.12,0),Vector3(2.2,.24,1.36))
	_box(b,tint,at+Vector3(0,.96,0),Vector3(1.88,1.58,1.10))
	_box(b,"sf_rust",at+Vector3(0,1.82,0),Vector3(2.06,.16,1.23))
	for x:float in [-.48,.48]:
		_box(b,"sf_dark",at+Vector3(x,.93,-.57),Vector3(.82,1.30,.05))
		_box(b,tint,at+Vector3(x,.93,-.61),Vector3(.72,1.18,.07))
		_box(b,"sf_cream",at+Vector3(x+.25,1.09,-.67),Vector3(.09,.22,.08))
		for y in 3:_box(b,"sf_dark",at+Vector3(x,1.30-y*.12,-.66),Vector3(.42,.046,.045))
	_box(b,"sf_gold",at+Vector3(.64,1.57,-.66),Vector3(.23,.11,.05))
	if level>=2:
		_box(b,"sf_new",at+Vector3(0,2.12,.06),Vector3(1.8,.45,.93))
		for x:float in [-.54,.54]:_box(b,"sf_cream",at+Vector3(x,2.12,-.43),Vector3(.7,.15,.06))
	if level>=3:
		_box(b,"sf_canvas",at+Vector3(0,2.62,-.23),Vector3(2.5,.14,1.7),Basis(Vector3.RIGHT,-.12))
		for x:float in [-1.01,1.01]:_box(b,"sf_dark",at+Vector3(x,2.33,-.76),Vector3(.13,.62,.13))

func _notice_board(b:Dictionary,at:Vector3,tint:String,level:int)->void:
	for x:float in [-.8,.8]:_box(b,"sf_dark",at+Vector3(x,1.0,0),Vector3(.12,2.0,.16))
	_box(b,"sf_rust",at+Vector3(0,1.72,0),Vector3(1.85,1.02,.17))
	_box(b,tint,at+Vector3(0,1.72,-.12),Vector3(1.68,.88,.075))
	for i in 3:_box(b,"sf_cream",at+Vector3(-.46+i*.47,1.72,-.18),Vector3(.31,.61,.027),Basis(Vector3.FORWARD,float(i-1)*.07))
	_box(b,"sf_canvas",at+Vector3(0,2.31,.06),Vector3(2.0,.13,.66))
	if level>1:_box(b,"sf_new",at+Vector3(0,.45,.02),Vector3(1.4,.33,.64))
	if level>2:_box(b,"sf_gold",at+Vector3(0,2.52,.03),Vector3(.64,.23,.17))

func _salvage_pallet(b:Dictionary,at:Vector3,level:int)->void:
	_box(b,"sf_crate",at+Vector3(0,.12,0),Vector3(2.5,.24,1.9))
	for x:float in [-.62,.62]:
		_box(b,"sf_dark",at+Vector3(x,.65,.05),Vector3(1.0,.76,1.34))
		_box(b,"sf_rust" if x<0 else "sf_seagreen",at+Vector3(x,1.08,.05),Vector3(1.03,.16,1.32))
		for z:float in [-.40,.42]:_box(b,"sf_crate",at+Vector3(x,1.18,z),Vector3(1.06,.09,.13))
		for y in 3:_box(b,"sf_chips",at+Vector3(x,.46+y*.21,-.65),Vector3(.93,.037,.04))
	if level>1:_box(b,"sf_new",at+Vector3(.3,1.45,.15),Vector3(1.32,.58,1.20))
	if level>2:_box(b,"sf_canvas",at+Vector3(0,1.83,.0),Vector3(2.4,.16,1.7),Basis(Vector3.RIGHT,.04))

func _tool_cart(b:Dictionary,at:Vector3,level:int)->void:
	for x:float in [-.86,.86]:
		for z:float in [-.60,.60]:_cylinder(b,"sf_dark",at+Vector3(x,.25,z),.25,.14,10,Basis(Vector3.FORWARD,PI*.5))
	_box(b,"sf_rust",at+Vector3(0,.52,0),Vector3(2.1,.24,1.54))
	_box(b,"sf_seagreen",at+Vector3(-.38,.93,-.05),Vector3(1.13,.62,1.17))
	_box(b,"sf_gold",at+Vector3(.53,.91,.14),Vector3(.71,.50,.94))
	for x:float in [-1.0,1.0]:_box(b,"sf_cream",at+Vector3(x,1.36,.65),Vector3(.10,1.10,.12))
	_beam(b,"sf_dark",at+Vector3(-1,1.85,.65),at+Vector3(1,1.85,.65),.12,.12)
	if level>1:_box(b,"sf_new",at+Vector3(-.38,1.55,-.05),Vector3(1.02,.44,1.02))
	if level>2:_box(b,"sf_canvas",at+Vector3(0,2.09,.1),Vector3(2.42,.12,1.7))

func _water_box(b:Dictionary,at:Vector3,level:int)->void:
	_box(b,"sf_dark",at+Vector3(0,.14,0),Vector3(2.15,.26,1.8))
	_box(b,"sf_seagreen",at+Vector3(0,.58,0),Vector3(1.79,.67,1.47))
	_box(b,"sf_cloth",at+Vector3(0,.96,0),Vector3(1.92,.14,1.53))
	for x:float in [-.57,.57]:_box(b,"sf_rust",at+Vector3(x,.65,-.77),Vector3(.11,.58,.1))
	if level>1:_box(b,"sf_new",at+Vector3(0,1.30,0),Vector3(1.56,.5,1.27))
	if level>2:_box(b,"sf_canvas",at+Vector3(0,1.66,0),Vector3(2.26,.14,1.77))

func _rolled_canvas(b:Dictionary,at:Vector3,level:int)->void:
	_box(b,"sf_crate",at+Vector3(0,.14,0),Vector3(2.5,.24,1.74))
	for i in 3+level:
		var x:float=-.9+float(i%3)*.89
		var y:float=.41+float(i/3)*.45
		_cylinder(b,"sf_canvas" if i%2==0 else "sf_cloth",at+Vector3(x,y,0),.34,1.38,12,Basis(Vector3.RIGHT,PI*.5))
		for z:float in [-.46,.46]:_box(b,"sf_dark",at+Vector3(x,y+.31,z),Vector3(.69,.06,.1))

func _repair_supplies(b:Dictionary,at:Vector3,level:int)->void:
	_service_cabinet(b,at,"sf_new",level)
	_box(b,"sf_cream",at+Vector3(0,1.62,-.7),Vector3(.48,.13,.05))
	_box(b,"sf_cream",at+Vector3(0,1.62,-.71),Vector3(.13,.48,.05))

func _yard_awning(b:Dictionary,at:Vector3,tint:String,level:int)->void:
	var span:=3.5 if level==2 else 3.9
	for x:float in [-1.46,1.46]:
		for z:float in [-1.36,1.36]:
			_box(b,"sf_dark",at+Vector3(x,1.28,z),Vector3(.13,2.56,.14))
			_box(b,"sf_chips",at+Vector3(x,.12,z),Vector3(.35,.24,.39))
	var yaw:=Basis(Vector3.RIGHT,.08)
	_box(b,tint,at+Vector3(0,2.62,0),Vector3(span,.12,3.22),yaw)
	for i in 8:_box(b,"sf_rust",at+Vector3(-span*.44+i*span*.124,2.70,0),Vector3(.045,.05,3.04),yaw)
	_box(b,"sf_cloth",at+Vector3(.64,2.71,.66),Vector3(.61,.04,1.14),yaw)
	_box(b,"sf_crate",at+Vector3(-.74,.35,.25),Vector3(1.11,.62,1.05))
	if level==3:
		_box(b,"sf_dark",at+Vector3(.58,.51,.10),Vector3(1.16,.92,1.34))
		_box(b,"sf_new",at+Vector3(.58,1.07,.10),Vector3(1.20,.16,1.36))
		_box(b,"sf_cream",at+Vector3(.58,.80,-.60),Vector3(.65,.16,.05))

func _remnant_details(b:Dictionary,family:String,hx:float,hz:float,level:int)->void:
	# Weathered architectural equipment and signs on the existing modeled
	# shell. No alterations to the moving equipment or its in-game properties.
	var rear:=hz-1.8
	var tint:String=str({"coastal_gun":"sf_rust","air_defense":"sf_seagreen","machine_gun":"sf_canvas","mortar":"sf_cloth","anti_ship":"sf_rust","repair_node":"sf_new"}.get(family,"sf_dark"))
	for n in 4:
		var x:float=-1.32+n*.88
		_box(b,"sf_chips",Vector3(x,.185,rear),Vector3(.62,.04,.36),Basis(Vector3.UP,float(n%2)*.04))
	if family=="coastal_gun":
		# Surface decoration for the generic salvaged housing: discolored paint
		# squares and invented markings. The original model geometry remains.
		for x:float in [-1.04,1.04]:
			_box(b,tint,Vector3(x,1.92,2.00),Vector3(.92,.66,.05))
			_box(b,"sf_cream",Vector3(x,1.93,2.035),Vector3(.36,.11,.04))
		for n in 3:
			_box(b,"sf_chips",Vector3(-.96+n*.94,.63,6.63),Vector3(.42,.08,.54),Basis(Vector3.UP,.05*float(n)))
	elif family=="air_defense":
		for n in 3:
			_box(b,"sf_rust",Vector3(3.7+n*1.1,2.00,6.57),Vector3(.86,.67,.065))
			_box(b,"sf_cream",Vector3(3.7+n*1.1,2.04,6.615),Vector3(.44,.12,.04))
		# Dress the existing scenery hut with painted facade panels, trim and
		# old metal signage. The roof fixture and device model are left alone.
		_box(b,"sf_rust",Vector3(5,3.23,4),Vector3(5.12,.09,5.12))
		_box(b,"sf_enamel_cream",Vector3(5,3.29,4),Vector3(4.89,.055,4.89))
		_box(b,"sf_dark",Vector3(5,1.30,1.46),Vector3(1.64,2.27,.08))
		_box(b,"sf_enamel_indigo",Vector3(5,1.32,1.40),Vector3(1.40,2.10,.065))
		_box(b,"sf_enamel_cream",Vector3(5.48,1.30,1.355),Vector3(.10,.42,.05))
		for x:float in [3.45,6.55]:
			_box(b,"sf_dark",Vector3(x,2.05,1.44),Vector3(.95,.70,.10))
			_box(b,"sf_cloth",Vector3(x,2.05,1.37),Vector3(.76,.51,.05))
		for z:float in [2.37,3.97,5.57]:
			_box(b,"sf_rust",Vector3(7.54,1.65,z),Vector3(.095,1.40,1.20))
			_box(b,"sf_enamel_indigo",Vector3(7.61,1.65,z),Vector3(.042,1.24,1.04))
			_box(b,"sf_enamel_cream",Vector3(7.646,1.98,z),Vector3(.04,.13,.68))
		if level>=2:
			_box(b,"sf_enamel_indigo",Vector3(5,2.90,1.43),Vector3(3.00,.34,.09))
			for i in level:
				_box(b,"sf_enamel_cream",Vector3(4.32+.68*i,2.91,1.36),Vector3(.38,.145,.045))
	elif family=="machine_gun":
		# A reused roof sheet on the old concrete lid, with worn seams.
		_box(b,tint,Vector3(3.3,4.67,2.75),Vector3(3.1,.06,1.65),Basis(Vector3.UP,-.08))
		for n in 5:_box(b,"sf_rust",Vector3(1.89+n*.67,4.72,2.74),Vector3(.04,.025,1.50),Basis(Vector3.UP,-.08))
	elif family=="mortar":
		for n in 4:
			_box(b,"sf_canvas" if n%2 else "sf_cloth",Vector3(-1.4+n*.84,.20,rear-1.45),Vector3(.58,.11,.8),Basis(Vector3.UP,float(n)*.12))
	elif family=="anti_ship":
		for n in 3:
			_box(b,"sf_rust",Vector3(-2.05+n*1.5,3.20,3.78),Vector3(.95,.62,.05))
			_box(b,"sf_chips",Vector3(-2.05+n*1.5,3.20,3.82),Vector3(.48,.12,.025))
	if level>1:
		for n in 3:
			var x:float=hx-1.1-n*.68
			_box(b,"sf_cream",Vector3(x,.187,-hz+1.18),Vector3(.44,.034,.28),Basis(Vector3.UP,.35))
