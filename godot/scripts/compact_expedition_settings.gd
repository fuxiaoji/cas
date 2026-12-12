extends RefCounted
## A new embarked ground mission carries its island selection through save and replay.
const VERSION := "cas-compact-expedition-v1"
const RELEASE := "res://data/compact-expedition-runtime.json"
static func selection(seed_value:int)->Dictionary:
	var ids:Array[String]=[]
	for slot in 3:
		ids.append("wild1-%08x-%d"%[seed_value & 0xffffffff,slot])
	return {"version":VERSION,"map_ids":ids}

static func is_start(start:Variant)->bool:
	if not start is Dictionary:return false
	var expedition:Variant=start.get("amphibious_expedition")
	if not expedition is Dictionary:return false
	var compact:Variant=expedition.get("compact_islands")
	return compact is Dictionary and compact.get("version")==VERSION

static func installed_path()->String:
	if not FileAccess.file_exists(RELEASE):return ""
	var info:Variant=JSON.parse_string(FileAccess.get_file_as_string(RELEASE))
	if not info is Dictionary:return ""
	var digest:String=str(info.get("native_sha256",""))
	if digest.length()!=64 or not digest.is_valid_hex_number():return ""
	var path:=ProjectSettings.globalize_path("res://bin/runtime/%s/cas-sim.exe"%digest.left(16))
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=digest:return ""
	return path
