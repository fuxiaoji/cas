extends RefCounted
## Display preferences and a shared palette for the fictional coastal scenery.
## No game state, simulation time, map geometry or object state is modified.

const MODES: Array[String] = ["auto", "low", "balanced", "high"]
const LABELS := {"auto":"自动", "low":"省电", "balanced":"均衡", "high":"精细"}
const LIGHTING_MODES: Array[String] = ["auto","clear","dusk","rain","fog"]
const LIGHTING_LABELS := {"auto":"随时段","clear":"晴昼","dusk":"暮色","rain":"阴雨","fog":"大雾"}
const PALETTES := {
	"clear": {
		"top":"67b8e9", "horizon":"e1f2ec", "ground":"70a8af",
		"ambient":"d7e9ef", "ambient_energy":0.52,
		"sun":"fff1d1", "sun_energy":0.81, "fog":"d1e9e6", "density":0.00012,
		"brightness":1.025,"contrast":1.015,"saturation":1.13
	},
	"dusk": {
		"top":"829add", "horizon":"f9d2b1", "ground":"718eaa",
		"ambient":"d9e3fa", "ambient_energy":0.52,
		"sun":"ffdda8", "sun_energy":0.65, "fog":"e1ced3", "density":0.00015,
		"brightness":1.04,"contrast":1.015,"saturation":1.12
	},
	"night": {
		"top":"415d9d", "horizon":"acc4e8", "ground":"637d9d",
		"ambient":"d5e4f7", "ambient_energy":0.54,
		"sun":"b8d2ff", "sun_energy":0.47, "fog":"afc5e1", "density":0.00013,
		"brightness":1.045,"contrast":1.0,"saturation":1.16
	},
	"rain": {
		"top":"849aaf", "horizon":"c3d6dc", "ground":"74959c",
		"ambient":"d7e7ee", "ambient_energy":0.58,
		"sun":"d2e2ea", "sun_energy":0.39, "fog":"b9cfd5", "density":0.00031,
		"brightness":1.015,"contrast":0.98,"saturation":1.04
	},
	"fog": {
		"top":"b1c8d3", "horizon":"e0e8ea", "ground":"a5bdc2",
		"ambient":"e1ecf1", "ambient_energy":0.57,
		"sun":"e6ebed", "sun_energy":0.40, "fog":"d9e7eb", "density":0.0015,
		"brightness":1.005,"contrast":0.96,"saturation":1.02
	}
}

static func requested() -> String:
	var config := ConfigFile.new()
	var choice := "auto"
	if config.load("user://settings.cfg") == OK:
		choice = str(config.get_value("display", "scene_quality", "auto"))
	return choice if MODES.has(choice) else "auto"

static func requested_lighting() -> String:
	var config := ConfigFile.new()
	var choice := "auto"
	if config.load("user://settings.cfg")==OK:
		choice = str(config.get_value("display","home_lighting","auto"))
	return choice if LIGHTING_MODES.has(choice) else "auto"

static func home_weather() -> String:
	var choice := requested_lighting()
	if choice!="auto":return choice
	var hour := int(Time.get_datetime_dict_from_system().get("hour",12))
	return "dusk" if hour<7 or hour>=17 else "clear"

static func next_lighting(current: String) -> String:
	return LIGHTING_MODES[(LIGHTING_MODES.find(current)+1)%LIGHTING_MODES.size()]

static func quality() -> String:
	var choice := requested()
	if OS.has_environment("CAS_VISUAL_QUALITY"):
		var override := OS.get_environment("CAS_VISUAL_QUALITY")
		if MODES.has(override):
			choice = override
	if choice == "auto":
		return "low" if OS.has_feature("mobile") else "balanced"
	return choice

static func next_mode(current: String) -> String:
	return MODES[(MODES.find(current) + 1) % MODES.size()]

static func apply_viewport(viewport: SubViewport, container: SubViewportContainer, tier: String) -> void:
	# Keep the game HUD native resolution. Bound the offscreen camera's pixel
	# count, including 4K monitors, rather than automatically rendering 8M pixels.
	apply_resolution_budget(container,tier)
	viewport.msaa_3d = Viewport.MSAA_2X if tier == "high" else Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 512 if tier == "low" else 1024 if tier=="balanced" else 2048

static func apply_resolution_budget(container:SubViewportContainer,tier:String)->void:
	var cap:float=1100.0 if tier=="low" else 1800.0 if tier=="balanced" else 2560.0
	var extent:float=maxf(container.size.x,container.size.y)
	var shrink:int=maxi(2 if tier=="low" else 1,ceili(extent/cap))
	if container.stretch_shrink!=shrink:container.stretch_shrink=shrink

static func palette(weather: String) -> Dictionary:
	return PALETTES.get(weather, PALETTES.clear)

static func observed_palette(look:Dictionary,landscape:String)->Dictionary:
	# Keep the authority's lighting condition independently of cloud, rain and
	# fog. The weather observation already contains the native transition curve.
	var night:float=float(look.get("night",0.0))
	var base:String="night" if night>=.9 else "dusk" if night>0.0 else "clear"
	var result:Dictionary=palette(base).duplicate()
	if base=="clear":
		result["ambient"]="b3d9dc"
		result["sun"]="ffdfac"
		result["sun_energy"]=.95
		result["ambient_energy"]=.59
	var rain:float=float(look.get("rain",0.0))
	var fog:float=float(look.get("fog",0.0))
	var overcast:float=float(look.get("overcast",0.0))
	var weathering:float=clampf(overcast*.62+rain*.36+fog*.45,0.0,1.0)
	var foggy:bool=fog>.35
	var wet:Dictionary=palette("fog" if foggy else "rain")
	for key:String in ["top","horizon","ground","ambient","sun","fog"]:
		result[key]=Color(result[key]).lerp(Color(wet[key]),weathering*.7).to_html(false)
	result["sun_energy"]=lerpf(float(result.sun_energy),float(wet.sun_energy)*lerpf(1.0,.72,night),weathering)
	result["ambient_energy"]=lerpf(float(result.ambient_energy),float(wet.ambient_energy)*lerpf(1.0,.86,night),weathering)
	result["contrast"]=lerpf(float(result.contrast),float(wet.contrast),weathering)
	result["saturation"]=lerpf(float(result.saturation),float(wet.saturation),weathering)
	result["density"]=float(result.density)+.00014*rain+.00165*fog
	if landscape=="winter":
		# Snow retains granular shading rather than clipping its diffuse texture.
		result["sun_energy"]=float(result.sun_energy)*lerpf(.54,.67,night)
		result["ambient_energy"]=float(result.ambient_energy)*lerpf(.65,.72,night)
		result["brightness"]=1.0
	return result

static func apply_environment(environment: Environment, sun: DirectionalLight3D, weather: String) -> void:
	apply_palette(environment,sun,palette(weather))

static func apply_palette(environment:Environment,sun:DirectionalLight3D,colors:Dictionary)->void:
	var sky_material: ProceduralSkyMaterial = environment.sky.sky_material as ProceduralSkyMaterial if environment.sky != null else null
	if sky_material != null:
		sky_material.sky_top_color = Color(colors.top)
		sky_material.sky_horizon_color = Color(colors.horizon)
		sky_material.ground_bottom_color = Color(colors.ground)
		sky_material.ground_horizon_color = Color(colors.horizon)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(colors.ambient)
	environment.ambient_light_energy = float(colors.ambient_energy)
	environment.fog_light_color = Color(colors.fog)
	# Color balancing is modest so icons and geography keep their readibility.
	environment.adjustment_enabled = true
	environment.adjustment_brightness = float(colors.brightness)
	environment.adjustment_contrast = float(colors.contrast)
	environment.adjustment_saturation = float(colors.saturation)
	sun.light_color = Color(colors.sun)
	sun.light_energy = float(colors.sun_energy)
