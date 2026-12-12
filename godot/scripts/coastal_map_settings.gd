extends RefCounted
## Explicit new-map opt-in. Published accounts and historical battles stay frozen.
const VERSION:String="cas-island-war-coastal-v1"
const COMBAT_TUNING:String="coastal-combat-v2"
const SOURCE:String="res://data/coastal-demo-v1-714.json"
const COMPACT_TARGETS := ["shoal_watch","rust_quay","cloudbreak","iron_citadel","storm_relay","old_arsenal"]
static var _geography:Dictionary={}
static var compact_maps:Dictionary={}
static func compact_geography(target:String)->Dictionary:
	if not target in COMPACT_TARGETS:return {}
	if not compact_maps.has(target):
		var path:String="res://data/compact-islands/%s.json"%target
		if not FileAccess.file_exists(path):return {}
		var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Dictionary or data.get("id")!="compact-%s-v1"%target.replace("_","-"):return {}
		compact_maps[target]=data
	return compact_maps[target]
static func enabled()->bool:return OS.get_environment("CAS_COASTAL_V1")=="1"
static func geography()->Dictionary:
	if _geography.is_empty():
		var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
		if parsed is Dictionary:_geography=parsed
	return _geography
