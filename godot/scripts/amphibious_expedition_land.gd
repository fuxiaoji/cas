@tool
extends "res://scripts/littoral_land.gd"
## Extraction has its own external header, so reserve only a small map inset.
## Projection and hit testing still use this same invertible area.
func _projection_area()->Rect2:
	if miniature:return super._projection_area()
	return Rect2(Vector2(24,44),Vector2(maxf(1,size.x-48),maxf(1,size.y-68)))

func _uses_world3d(value:Dictionary)->bool:
	return bool(value.get("expedition_grid_confirmed",false)) and not Engine.is_editor_hint() and (not OS.has_environment("CAS_WORLD3D") or World3DSettings.enabled())

func _observe_world3d(value:Dictionary,is_playing:bool)->void:
	# Existing search locations remain clickable symbols. Only snapshot objects
	# may create scenery in a compact mission on the shared 3D surface.
	var geometry_view:=value.duplicate()
	geometry_view["ruins"]=value.get("snapshot_ruins",[])
	super._observe_world3d(geometry_view,is_playing)

func target_at(point:Vector2)->Dictionary:
	if is_instance_valid(world3d):
		# The map draws the search symbol over nearby bodies. Its centre must
		# resolve to the task the player sees, including after camera zoom.
		for site:Dictionary in land.get("ruins",[]):
			if project(pos(site)).distance_squared_to(point)<=14.*14.:
				return {"kind":"ruins","id":int(site.id),"row":site}
	return super.target_at(point)

func _select_point(point:Vector2)->void:
	if is_instance_valid(world3d):
		var hit:=target_at(point)
		if hit.get("kind","")=="ruins":
			point_selected.emit(unproject(point),int(hit.id),"ruins")
			return
	super._select_point(point)

func _draw_world3d_overlay()->void:
	super._draw_world3d_overlay()
	if miniature:return
	var chosen:Dictionary=land.get("task_beach",{})
	for beach:Dictionary in land.get("registered_beaches",[]):
		var shore:Dictionary=beach.get("shore",{})
		if shore.is_empty():continue
		var at:=project(pos(shore))
		var current:bool=not chosen.is_empty() and pos(chosen).distance_to(pos(beach.get("land",{})))<.2
		draw_arc(at,6.0 if current else 3.0,0,TAU,18,Color("d5dcab"),1.4,true)
		if current:draw_string(font,at+Vector2(9,2),"接驳滩",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("eef1d4"))
