extends SceneTree
## Pure presentation fixture on the existing compact scenery. No simulation,
## new battle parameters, actual casualties, commands, or targeting are used.
const VIEW := preload("res://scripts/world3d/world3d_view.gd")
const LAND_MAP := preload("res://scripts/littoral_land.gd")
const ART := preload("res://scripts/tactical_art_v2.gd")
const SCENERY := "res://data/island-sandbox-scenery.json"
var failures:Array[String]=[]
var checks:int=0
var output:String
var world:Control
var land:Dictionary

func _initialize()->void:run.call_deferred()
func check(condition:bool,description:String)->void:
	checks+=1
	if not condition:failures.append(description);push_error(description)
func frames(n:int)->void:
	for i:int in n:await process_frame
func screenshot(title:String)->void:
	if DisplayServer.get_name()=="headless":return
	await frames(8)
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+"/"+title+".png")==OK,"save screenshot "+title)

func _open_patch()->Vector2:
	var center:Vector2=world.surface.frame.get_center()
	for radius:int in [32,48,80,110,150]:
		for direction:int in 16:
			var point:Vector2=center+Vector2.from_angle(TAU*float(direction)/16.0)*radius
			var valid:=true
			for x:int in [-10,0,10]:
				for y:int in [-5,0,5]:
					var cell:=point+Vector2(x,y)
					if not world.surface.native_grid.contains(cell) or world.surface.height_at(cell)<world.surface.native_grid.water_at(cell)+.3:
						valid=false;break
					if is_instance_valid(world.surface.verge) and world.surface.verge.clearance_at(cell)<0:valid=false
			if valid:return point
	return center

func _body(id:int,identity:String,at:Vector2,hp:float)->Dictionary:
	return {"id":id,"unit_id":identity,"side":"allies","visible":true,"hp":hp,"max_hp":1.0,"x":at.x,"y":at.y,"phase":"active"}

func run()->void:
	output=ProjectSettings.globalize_path("res://../artifacts/sd-readability/run-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(output)
	OS.set_environment("CAS_VISUAL_QUALITY","balanced")
	root.size=Vector2i(1280,720)
	root.content_scale_size=root.size
	land=JSON.parse_string(FileAccess.get_file_as_string(SCENERY))
	world=VIEW.new()
	root.add_child(world);world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.observe(land,false)
	await frames(5)
	check(world.surface.has_grid,"existing compact geography")
	var patch:=_open_patch()
	var ids:Array[String]=["MCP-011","MCP-034","MCP-006","MCP-022","MCP-052"]
	var props:Array=[]
	for index:int in ids.size():
		check(ART.available(ids[index]),"existing own SD "+ids[index])
		props.append(_body(index+1,ids[index],patch+Vector2((index-2)*3.2,0),0.0))
	land.tick=1.0
	land.corpses=props
	var original:=hash(land)
	world.observe(land,false)
	world.set_camera(patch,maxf(world.surface.frame.size.x,world.surface.frame.size.y)/25.0)
	for row:Dictionary in props:
		var record:Dictionary=world.actors.get("entity:"+str(row.id),{})
		check(not record.is_empty(),"staged own pose")
		if record.is_empty():continue
		var fallen:Sprite3D=record.get("fallen") as Sprite3D
		check(is_instance_valid(fallen) and fallen.visible and not record.sprite.visible,"approved defeat frame replaces living art")
		if not is_instance_valid(fallen):continue
		check(fallen.billboard==BaseMaterial3D.BILLBOARD_ENABLED and fallen.rotation.is_zero_approx(),"upright camera alignment")
		check(not fallen.no_depth_test,"terrain/buildings can occlude")
		check(fallen.position.x==0.0 and fallen.position.z==0.0,"no horizontal displacement")
		check(record.node.position.is_equal_approx(world.surface.world(Vector2(row.x,row.y))),"original anchor unchanged")
		check(fallen.position.y>=.08 and fallen.position.y<3.5,"conservative art lift")
	check(hash(land)==original,"input art snapshot untouched")
	await screenshot("01-billboard-fallen-poses")
	world.set_camera(patch+Vector2(2,1),maxf(world.surface.frame.size.x,world.surface.frame.size.y)/45.0)
	await screenshot("02-fallen-zoomed-out")
	for record:Dictionary in world.actors.values():
		check(record.fallen.billboard==BaseMaterial3D.BILLBOARD_ENABLED,"camera change preserves billboard")
	land.tick=0.0;land.corpses=[]
	land.entities=[]
	for i:int in ids.size():land.entities.append(_body(101+i,ids[i],patch+Vector2((i-2)*3.2,0),1.0))
	world.observe(land,false)
	check(not world.actors.has("entity:1"),"rewind clears obsolete art")
	world.set_camera(patch,maxf(world.surface.frame.size.x,world.surface.frame.size.y)/25.0)
	# Stage the already authored animation without any combat command or target.
	world.playing=true
	for record:Dictionary in world.actors.values():
		record["fire_until"]=world._clock+2.0
		world._animate_body(record)
	world.action_glints.rebuild()
	check(world.action_glints.visible_count==5,"one source-local decorative glint group per displayed active pose")
	check(world.action_glints.mesh.get_surface_count()==1,"all glints share one mesh")
	await screenshot("03-decorative-action-glints")
	world.event_motion_strength=0.
	world.action_glints.rebuild()
	check(world.action_glints.visible_count==0 and world.action_glints.mesh.get_surface_count()==0,"disabled effects remove glints")
	world.event_motion_strength=1.
	world.playing=false
	world.action_glints.rebuild()
	check(world.action_glints.visible_count==0,"paused display clears glints")
	# Use the actual land HUD on the same art fixture. These health values are
	# arbitrary percentages for the visual regression, with no battle session.
	var map_frame:Rect2=world.surface.frame
	world.queue_free()
	await frames(2)
	var map:Control=LAND_MAP.new()
	root.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	land["bounds"]={"x":map_frame.position.x,"y":map_frame.position.y,"width":map_frame.size.x,"height":map_frame.size.y}
	land["groups"]=[]
	land["equipment_version"]="tactical-vehicles-v4"
	for index:int in land.entities.size():
		land.entities[index].hp=[1.0,.75,.50,.25,1.0][index]
	map.observe(land,false)
	check(is_instance_valid(map.world3d),"production land HUD shares the same display")
	if is_instance_valid(map.world3d):
		map.camera_center=patch
		map.zoom=maxf(map_frame.size.x,map_frame.size.y)/25.0
		map._sync_world3d_camera()
		await frames(10)
		check(map.status_marker_count>=3,"visible friendly artwork has actual HUD markers")
		await screenshot("04-public-status-above-characters")
		map.show_status_markers=false
		await frames(3)
		check(map.status_marker_count==0,"developer display toggle clears markers")
	var report:Dictionary={"checks":checks,"failures":failures,"gpu":RenderingServer.get_video_adapter_name(),"scope":"staged read-only art samples, existing display renderer"}
	FileAccess.open(output+"/receipt.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("SD READABILITY ",checks," checks / ",failures.size()," failures ",output)
	quit(0 if failures.is_empty() else 1)
