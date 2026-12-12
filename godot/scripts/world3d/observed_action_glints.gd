extends MeshInstance3D
## Decorative light flecks around the already displayed SD action. These
## marks have no destination, ray, trajectory, range or gameplay authority.
const PALETTE: Array[Color] = [
	Color("ffcd86"),Color("b3ebff"),Color("f4b5dc"),Color("c7ee97"),Color("f2daff")
]
var host: Control
var _geometry:=ImmediateMesh.new()
var _material:=StandardMaterial3D.new()
var _elapsed:float=0.0
var _has_content:bool=false
var visible_count:int=0

func _ready()->void:
	name="SDActionGlints"
	mesh=_geometry
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo=true
	_material.vertex_color_is_srgb=true
	_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode=BaseMaterial3D.CULL_DISABLED

func clear_glints()->void:
	if _has_content:_geometry.clear_surfaces()
	_has_content=false;visible_count=0

func _process(delta:float)->void:
	if not is_instance_valid(host) or not host.is_visible_in_tree() or not is_instance_valid(host.camera):
		clear_glints();return
	if host.miniature or host.view_mode!="land" or not host.playing or host.event_motion_strength<=.001 or host.camera.size>155.0:
		clear_glints();return
	_elapsed+=delta
	if _elapsed<.075:return
	_elapsed=0.
	rebuild()

func rebuild()->void:
	clear_glints()
	if not is_instance_valid(host) or not is_instance_valid(host.camera):return
	if host.miniature or host.view_mode!="land" or not host.playing or host.event_motion_strength<=.001 or host.camera.size>155.0:return
	var camera:Camera3D=host.camera
	var right:Vector3=camera.global_basis.x.normalized()
	var up:Vector3=camera.global_basis.y.normalized()
	var metres_per_pixel:float=camera.size/maxf(1.,host.size.y)
	var radius:float=clampf(metres_per_pixel*3.0,.20,.48)
	var limit:int=8 if host.low_detail else 18
	for key:String in host.actors.keys():
		if visible_count>=limit:break
		var row:Dictionary=host.actors[key]
		var sprite:Sprite3D=row.get("sprite") as Sprite3D
		var anchor:Node3D=row.get("node") as Node3D
		if not is_instance_valid(sprite) or not is_instance_valid(anchor) or not anchor.visible or not sprite.visible:continue
		var public:Dictionary=row.get("row",{})
		if str(public.get("side",""))!="allies" or float(public.get("hp",0.0))<=0 or str(row.get("state",""))!="fire":continue
		# Local drawing bias avoids z-fighting with the character card; depth
		# testing still lets nearby scenery hide the effect.
		var point:Vector3=anchor.position+Vector3.UP*1.2+camera.global_basis.z*.12
		var screen:Vector2=camera.unproject_position(point)
		if not Rect2(Vector2.ZERO,Vector2(host.viewport.size)).grow(16.0).has_point(screen):continue
		var color:Color=PALETTE[posmod(hash(key),PALETTE.size())]
		var phase:float=fposmod(float(host._clock)*2.9+float(row.get("phase",0.0)),1.0)
		if not _has_content:
			_geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_material);_has_content=true
		# A small stationary sparkle bracket beside the SD image, never a line.
		for side:float in [-1.,1.]:
			var center:Vector3=point+right*side*(1.05+.13*sin(phase*TAU))+up*(.12+side*.15)
			_diamond(center,right*radius,up*radius,Color(color,.86))
		visible_count+=1
	if _has_content:_geometry.surface_end()

func _diamond(at:Vector3,x:Vector3,y:Vector3,color:Color)->void:
	for edge:Vector3 in [x,y,-x,-y]:
		var next:Vector3=y if edge==x else -x if edge==y else -y if edge==-x else x
		_geometry.surface_set_color(color);_geometry.surface_add_vertex(at)
		_geometry.surface_set_color(Color(color,.12));_geometry.surface_add_vertex(at+edge)
		_geometry.surface_set_color(Color(color,.12));_geometry.surface_add_vertex(at+next)
