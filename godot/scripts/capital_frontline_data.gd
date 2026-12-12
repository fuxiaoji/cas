extends RefCounted
## Read-only view of the capital story ledger for the local practice board.

const SOURCE := "res://data/tactical-capital-frontline-v1.json"
const ART_DIR := "res://assets/tactical/capital-frontline-20261127/"
const GROUPS := {
	"allies": "地方协作战斗单位",
	"hardline": "城防协作战斗单位",
	"parliament": "议会后续救援战斗单位",
}

static func rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not FileAccess.file_exists(SOURCE):
		return result
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not data is Dictionary or int(data.get("schema_version", 0)) != 1:
		return result
	for entry: Dictionary in data.get("units", []):
		var row := entry.duplicate()
		row["portrait"] = ART_DIR + str(row.id) + "-portrait.png"
		row["sd"] = ART_DIR + str(row.id) + "-sd.png"
		row["story_group"] = GROUPS.get(str(row.side), "首都篇战斗单位")
		result.append(row)
	return result
