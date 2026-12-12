extends RefCounted
## Display-only treatment for the eight existing approved 3D props.
const SHELL := preload("res://scripts/world3d/vehicle_shell.gdshader")
const RELEASED := [
	"cas_tank_cc0", "cas_amphibious_apc", "cas_self_propelled_artillery",
	"cas_transport_helicopter", "cas_attack_helicopter", "cas_fast_assault_boat",
	"cas_heavy_landing_craft", "cas_landing_craft"
]
const GROUND := ["cas_tank_cc0", "cas_amphibious_apc", "cas_self_propelled_artillery"]

const Parts = preload("res://scripts/world3d/island_air_art.gd")

static func _loadout_model(model:Node3D, row:Dictionary)->void:
	var kind:String=str(row.get("vehicle_kind",row.get("kind","")))
	var turret:=model.find_child("Turret",true,false) as Node3D
	if turret==null:return
	var box:=BoxMesh.new()
	match kind:
		"tank":
			if not row.has("secondary_ammo"):return
			Parts.part(turret,box,Vector3(.55,.85,.15),Vector3(.45,.35,.65),"435257")
			Parts.part(turret,box,Vector3(.55,.91,-.65),Vector3(.11,.12,1.15),"303a40")
		"amphibious_wheeled_ifv":
			var wheel:=CylinderMesh.new()
			wheel.radial_segments=12
			for side:float in [-1.,1.]:
				for z:float in [-2.35,-.8,.8,2.35]:
					var tire:=Parts.part(model,wheel,Vector3(1.72*side,.55,z),Vector3(1.18,.19,1.18),"323f44")
					tire.rotation.z=PI/2.
			Parts.part(turret,box,Vector3(-.34,.54,-1.8),Vector3(.22,.25,2.45),"53686d")
		"amphibious_tracked_gun":
			for side:float in [-1.,1.]:
				Parts.part(model,box,Vector3(1.65*side,.48,.15),Vector3(.58,.85,6.1),"394951")
				Parts.part(model,box,Vector3(1.65*side,1.02,.15),Vector3(.7,.23,6.3),"718581")
			Parts.part(turret,box,Vector3(0,.51,-2.28),Vector3(.33,.33,3.15),"45595d")

static func attach(model:Node3D, model_id:String, row:Dictionary)->Dictionary:
	if model == null or model_id not in RELEASED:
		return {}
	var hull := model.find_child("Hull", true, false) as MeshInstance3D
	if hull == null or hull.mesh == null:
		return {}
	_loadout_model(model,row)
	var bounds := hull.mesh.get_aabb()
	var material := ShaderMaterial.new()
	material.resource_name = "CAS Vehicle Enamel"
	material.shader = SHELL
	material.set_shader_parameter("bounds_origin", bounds.position)
	material.set_shader_parameter("bounds_size", bounds.size)
	material.set_shader_parameter("ground_contact", model_id in GROUND)
	material.set_shader_parameter("accent", Color("75a8a2") if posmod(hash(str(row.get("id",0))), 2) == 0 else Color("d7b882"))
	var surfaces: Array = []
	for i:int in hull.mesh.get_surface_count():
		var previous := hull.get_surface_override_material(i)
		hull.set_surface_override_material(i, material)
		surfaces.append(previous)
	hull.set_meta("vehicle_enamel", true)
	var skin:Dictionary = {
		"hull":hull, "material":material, "original_surfaces":surfaces,
		"ground":model_id in GROUND, "damage":-1.0, "phase":0.0,
		"last":Vector3.ZERO, "primed":false,
		"visual_model":model, "rest_rotation":model.rotation,
		"rest_position":model.position, "motion_envelope":0.0,
		"lean":Vector2.ZERO, "half_extent":bounds.size*0.5,
		"tail_rotor":model.find_child("TailRotor", true, false)
	}
	update_condition(skin, row)
	return skin

static func update_condition(skin:Dictionary, row:Dictionary)->void:
	if skin.is_empty():
		return
	var hp:float = float(row.get("hp",1.0))
	var maximum:float = maxf(1.0,float(row.get("max_hp",hp)))
	var grade:float = 0.0
	if hp <= 0.0:
		grade = 3.0
	elif hp / maximum < 0.3:
		grade = 2.0
	elif hp / maximum < 0.65:
		grade = 1.0
	if grade != float(skin.damage):
		skin.damage = grade
		skin.material.set_shader_parameter("damage_grade", grade)

static func observe_position(skin:Dictionary, position:Vector3, rewind:bool = false)->void:
	if skin.is_empty():
		return
	skin.last = position
	skin.primed = true
	_restore_pose(skin)
	if rewind:
		skin.phase = 0.0
		skin.material.set_shader_parameter("travel_phase", 0.0)

static func advance(skin:Dictionary, position:Vector3, animate:bool, delta:float, full_detail_pose:bool=true)->void:
	if skin.is_empty():
		return
	if not bool(skin.primed):
		observe_position(skin, position)
	var old:Vector3 = skin.last
	skin.last = position
	if not animate:
		_restore_pose(skin)
		return
	if bool(skin.ground):
		var distance := Vector2(position.x-old.x,position.z-old.z).length()
		if distance > 0.0001:
			skin.phase = fposmod(float(skin.phase) + distance * 0.8, 1.0)
			skin.material.set_shader_parameter("travel_phase", skin.phase)
		# These are stylized render-only start/stop accents. The actual anchor,
		# heading, dimensions and collision are supplied by the observation.
		if full_detail_pose:
			_decorative_settle(skin, distance, delta)
		else:
			_restore_pose(skin)
	var tail := skin.tail_rotor as Node3D
	if is_instance_valid(tail):
		# Local axis comes from the authored decorative prop pivot.
		tail.rotation.x = fposmod(tail.rotation.x + delta * 37.0, TAU)

static func _restore_pose(skin:Dictionary)->void:
	if not bool(skin.ground) or (skin.lean==Vector2.ZERO and float(skin.motion_envelope)==0.0):
		return
	var model:=skin.visual_model as Node3D
	if not is_instance_valid(model):
		return
	if skin.lean!=Vector2.ZERO:
		model.rotation=skin.rest_rotation
		model.position=skin.rest_position
	skin.lean=Vector2.ZERO
	skin.motion_envelope=0.0

static func _decorative_settle(skin:Dictionary,distance:float,delta:float)->void:
	if distance<=.001 and float(skin.motion_envelope)==0.0 and skin.lean==Vector2.ZERO:
		return
	var model:=skin.visual_model as Node3D
	if not is_instance_valid(model):
		return
	var dt:=clampf(delta,0.0,0.1)
	var goal:float=1.0 if distance>0.001 else 0.0
	var old_envelope:float=skin.motion_envelope
	var envelope:=lerpf(old_envelope,goal,1.0-exp(-dt*5.0))
	# Small positive/negative response when the displayed model begins or
	# finishes moving, then a very subtle surface-texture-linked rock.
	var lag:=goal-envelope
	var phase:float=skin.phase
	var wanted:=Vector2(-lag*.034+sin(phase*TAU)*envelope*.006,
		cos(phase*TAU)*envelope*.007)
	var current:Vector2=skin.lean
	var lean:=current.lerp(wanted,1.0-exp(-dt*11.0))
	if goal==0.0 and envelope<.0005 and lean.length()<.0001:
		_restore_pose(skin)
		return
	if not lean.is_equal_approx(current):
		var rest:Vector3=skin.rest_rotation
		model.rotation=rest+Vector3(lean.x,0.0,lean.y)
		var half:Vector3=skin.half_extent
		# Tiny lift compensates the visual tilt at the lowest existing mesh edge.
		# No translation of the actual observed vehicle anchor or model scale.
		var lift:=minf(.11,absf(lean.x)*half.z+absf(lean.y)*half.x)
		model.position=(skin.rest_position as Vector3)+Vector3(0.0,lift,0.0)
	skin.lean=lean
	skin.motion_envelope=envelope

static func display_sample(from:Vector3,target:Vector3,fraction:float,flight:bool)->Vector3:
	var t:=clampf(fraction,0.0,1.0)
	var result:=from.lerp(target,t)
	if flight:
		# Mild easing on the existing XZ segment. Vertical interpolation keeps
		# the previously published altitude and never inserts intermediate waypoints.
		var gentle:=lerpf(t,t*t*(3.0-2.0*t),0.35)
		result.x=lerpf(from.x,target.x,gentle)
		result.z=lerpf(from.z,target.z,gentle)
	return result
