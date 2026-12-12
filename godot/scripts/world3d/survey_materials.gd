extends RefCounted
const BASE:="res://assets/world3d/survey_ground/"

static func configure(mat:ShaderMaterial, landscape:String, layer:int)->void:
	var pair:=["aerial_grass_rock","aerial_sand"]
	if landscape=="winter":pair=["snow_field_aerial","dirt_aerial_03"]
	elif landscape=="arid":pair=["dirt_aerial_03","aerial_sand"]
	if layer==2:pair=["aerial_asphalt_01","dirt_aerial_03"]
	if layer==3:pair=["dirt_aerial_03","aerial_sand"]
	for i in 2:
		for entry in [["diffuse","color"],["nor_gl","relief"]]:
			var path:=BASE+str(pair[i])+"_"+str(entry[0])+".jpg"
			if not ResourceLoader.exists(path):return
			mat.set_shader_parameter(str(entry[1])+str(i),load(path))
	mat.set_shader_parameter("landscape",1 if landscape=="winter" else 2 if landscape=="arid" else 0)
	mat.set_shader_parameter("survey_layer",layer)
