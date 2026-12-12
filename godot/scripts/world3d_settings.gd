extends RefCounted
## A presentation switch only. It never selects a combat ruleset or a save.
static func enabled() -> bool:
	if Engine.is_editor_hint():
		return false
	if OS.has_environment("CAS_WORLD3D"):
		return OS.get_environment("CAS_WORLD3D") == "1"
	return bool(ProjectSettings.get_setting("cas/presentation/world3d", false))

static func eligible(land: Dictionary) -> bool:
	return enabled() and _has_geometry(land)

static func eligible_battle(land: Dictionary) -> bool:
	# The local island sortie now uses its 3D land view from the normal launch.
	# Preserve explicit display overrides and the older scenic entry conditions.
	if OS.has_environment("CAS_WORLD3D") or Engine.is_editor_hint():
		return eligible(land)
	return _has_geometry(land) and (enabled() or str(land.get("equipment_version",""))=="tactical-vehicles-v4")

static func _has_geometry(land: Dictionary) -> bool:
	if land.get("polygon", []).size() < 3:
		return false
	var terrain: Dictionary = land.get("terrain", {})
	if str(land.get("geography",{}).get("version",""))=="cas-coastal-geography-v1":return true
	return str(terrain.get("version", "")) == "tactical-terrain-v4" or str(terrain.get("height_model", "")) == "inset_edge_blend_v1"
