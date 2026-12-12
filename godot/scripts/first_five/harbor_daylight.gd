extends Node
## Color grade for the self-contained port portrait. No external gameplay world is edited.

const GRADES := [
	# Sun, sky-fill, horizon, key intensity, fill intensity, elevation, azimuth, mist.
	["FFD899","B5D9E0","DBE5D5",0.83,0.42,-33.0,-47.0,0.06],
	["FFF1D1","C1DBE3","CFE4E4",0.71,0.45,-51.0,-24.0,0.04],
	["E4ECE1","A9C8D1","ADBFC0",0.52,0.54,-37.0,-54.0,0.15],
	["F6C98F","B9D4CD","E0CEAB",0.81,0.48,-33.0,-85.0,0.08],
	["BDCDDD","809BAB","718B9B",0.39,0.70,-30.0,-64.0,0.18]
]
var _sun: DirectionalLight3D
var _host_environment: WorldEnvironment
var _previous_environment: Environment
var _old_light: Dictionary = {}
var _base_energy := 0.68
var _chapter := 1

func apply_to_port(chapter: int) -> void:
	var viewport := get_viewport() as SubViewport
	if viewport == null or not viewport.own_world_3d:
		return
	var suns := viewport.find_children("*","DirectionalLight3D",true,false)
	var environments := viewport.find_children("*","WorldEnvironment",true,false)
	if suns.size()!=1 or environments.size()!=1:
		return
	_chapter = clampi(chapter,1,5)
	var grade: Array = GRADES[_chapter-1]
	_sun = suns[0] as DirectionalLight3D
	_host_environment = environments[0] as WorldEnvironment
	for key: String in ["rotation","light_color","light_energy","shadow_bias","directional_shadow_max_distance"]:
		_old_light[key] = _sun.get(key)
	_sun.rotation_degrees = Vector3(grade[5],grade[6],0)
	_sun.light_color = Color(grade[0])
	_base_energy = grade[3]
	_sun.light_energy = _base_energy
	_sun.shadow_bias = 0.07
	_sun.directional_shadow_max_distance = 78.0
	_previous_environment = _host_environment.environment
	var env: Environment = _previous_environment.duplicate() if _previous_environment else Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(grade[1])
	env.ambient_light_energy = grade[4]
	env.background_color = Color(grade[2])
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 34.0
	env.fog_depth_end = 87.0
	env.fog_light_color = Color(grade[2])
	env.fog_density = grade[7]
	_host_environment.environment = env

func move_clouds(time: float) -> void:
	if is_instance_valid(_sun) and _chapter in [3,5]:
		var cover := sin(time*.28) * .048 + sin(time*.16) * .026
		_sun.light_energy = _base_energy * (1.0 + cover)

func _exit_tree() -> void:
	if is_instance_valid(_sun):
		for key: String in _old_light:
			_sun.set(key,_old_light[key])
	if is_instance_valid(_host_environment):
		_host_environment.environment = _previous_environment
