extends RefCounted
## One map of static shore crowns, their reflections, and exposed sandy banks.
## Projection is fixed to the land camera's azimuth. Only the water shader uses reflections.
const SIZE:=384
const TOWARD_CAMERA:=Vector2(.602,-.799)
var _map:Image
var _area:Rect2

func _init(surface)->void:
	_area=surface.frame.grow(28.)
	_map=Image.create_empty(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	_map.fill(Color(0,0,0,0))

func tree(point:Vector2,height:float,width:float)->void:
	_ellipse(point+Vector2(.69,-.33)*height*.39,Vector2(.90,.43),Vector2(width*1.25,width),0,.93)
	_ellipse(point+TOWARD_CAMERA*height*.27,TOWARD_CAMERA,Vector2(height*.38,maxf(.60,height*.055)),2,.78)
	var middle:=point+TOWARD_CAMERA*height*.98
	_ellipse(middle,TOWARD_CAMERA,Vector2(width*1.14,width*.90),1,.96)
	_ellipse(middle+TOWARD_CAMERA.orthogonal()*width*.59,TOWARD_CAMERA,Vector2(width*.81,width*.53),1,.87)

func bank(point:Vector2,axis:Vector2)->void:
	_ellipse(point,axis,Vector2(10.,3.6),3,.96)

func _ellipse(center:Vector2,axis:Vector2,radii:Vector2,channel:int,strength:float)->void:
	var extent:=maxf(radii.x,radii.y)
	var pixel:Vector2=(_area.size/float(SIZE))
	var c:Vector2=(center-_area.position)/pixel
	var r:Vector2=Vector2.ONE*extent/pixel
	for y in range(maxi(0,floori(c.y-r.y)),mini(SIZE,ceili(c.y+r.y)+1)):
		for x in range(maxi(0,floori(c.x-r.x)),mini(SIZE,ceili(c.x+r.x)+1)):
			var v:Vector2=(Vector2(x+.5,y+.5)-c)*pixel
			var dist:=Vector2(v.dot(axis)/radii.x,v.dot(axis.orthogonal())/radii.y).length()
			if dist>=1.:continue
			var ink:=_map.get_pixel(x,y)
			ink[channel]=maxf(ink[channel],(1.-smoothstep(.37,1.,dist))*strength)
			_map.set_pixel(x,y,ink)

func bind(surface)->void:
	_map.generate_mipmaps()
	var tex:=ImageTexture.create_from_image(_map)
	for node_name in ["NativeContinuousGround","NativeInlandWater"]:
		var node:=surface.root.get_node_or_null(node_name) as MeshInstance3D
		if not node:continue
		var mat:=node.material_override as ShaderMaterial
		mat.set_shader_parameter("grove_map",tex)
		mat.set_shader_parameter("grove_rect",Vector4(_area.position.x-surface.origin.x,_area.position.y-surface.origin.y,_area.size.x,_area.size.y))
		mat.set_shader_parameter("has_groves",true)
