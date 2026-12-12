extends SceneTree
## Offline production of the ordinary islands' frozen metre-scale geography.
## Run with Godot --headless --path godot --script res://scripts/compact_island_export.gd

const DIRECTORY := "res://data/compact-islands"
const NATIVE_CENTER := Vector2(14600, 13000)
const CELL_M := 4
const PROFILES := {
	"shoal_watch": {"seed": 18031, "extent": Vector2i(344, 344), "radii": Vector2(276, 245), "offset": Vector2(-12, 49)},
	"rust_quay": {"seed": 28471, "extent": Vector2i(416, 432), "radii": Vector2(350, 312), "offset": Vector2(-16, 74)},
	"cloudbreak": {"seed": 39563, "extent": Vector2i(516, 552), "radii": Vector2(444, 394), "offset": Vector2(4, 102)},
	"iron_citadel": {"seed": 50389, "extent": Vector2i(504, 516), "radii": Vector2(442, 379), "offset": Vector2(-8, 94)},
	"storm_relay": {"seed": 61751, "extent": Vector2i(544, 584), "radii": Vector2(449, 407), "offset": Vector2(4, 114)},
	"old_arsenal": {"seed": 72817, "extent": Vector2i(600, 616), "radii": Vector2(478, 405), "offset": Vector2(-11, 115)}
}

class Island extends "res://scripts/coastal_map_source_v1.gd":
	var island_id: String
	var radii: Vector2
	var offset: Vector2

	func _init(id: String, profile: Dictionary) -> void:
		super(int(profile.seed))
		island_id = id
		radii = profile.radii
		offset = profile.offset

	func _bell(value: float, center: float, spread: float) -> float:
		return exp(-pow((value - center) / spread, 2.0))

	func coast_z(x: float) -> float:
		var shore := super.coast_z(x)
		match island_id:
			"shoal_watch": return shore - 13.0 * _bell(x, -193, 45) + 9.0 * _bell(x, 154, 58)
			"rust_quay": return shore + 47.0 * _bell(x, -245, 58) - 43.0 * _bell(x, 225, 69)
			"cloudbreak": return shore + 42.0 * _bell(x, 252, 70) - 51.0 * _bell(x, -272, 84) - 29.0 * _bell(x, 365, 55)
			"iron_citadel": return shore - 42.0 * _bell(x, 298, 66) + 50.0 * _bell(x, 183, 50) - 17.0 * _bell(x, -297, 112)
			"storm_relay": return shore + 65.0 * _bell(x, -294, 69) - 57.0 * _bell(x, 275, 85) + 21.0 * _bell(x, 390, 42)
			_: return shore + 70.0 * _bell(x, 336, 59) - 44.0 * _bell(x, -224, 106) - 21.0 * _bell(x, 205, 82)

	func land_distance(x: float, z: float) -> float:
		var normalized := (Vector2(x, z) - offset) / radii
		var angle := atan2(normalized.y, normalized.x)
		var rim := (1.0 - normalized.length()) * minf(radii.x, radii.y)
		match island_id:
			"shoal_watch": rim += 5.0 * sin(3.0 * angle + phase)
			"rust_quay": rim += 14.0 * sin(3.0 * angle - 0.6) + 7.0 * cos(5.0 * angle)
			"cloudbreak": rim += 24.0 * sin(4.0 * angle + 0.65) + 9.0 * cos(6.0 * angle - phase)
			"iron_citadel": rim += 26.0 * cos(3.0 * angle + 0.25) + 11.0 * sin(6.0 * angle - phase)
			"storm_relay": rim += 31.0 * sin(5.0 * angle - 0.76) + 13.0 * cos(3.0 * angle)
			_: rim += 37.0 * cos(3.0 * angle + 1.53) + 17.0 * cos(5.0 * angle - 0.47)
		rim += relief.get_noise_2d(x + 1700.0, z) * 5.0
		return minf(z - coast_z(x), rim)

	func river_x(z: float) -> float:
		var river := super.river_x(z)
		match island_id:
			"rust_quay": return river - 58.0 * _bell(z, 106, 65)
			"cloudbreak": return river - 81.0 * smoothstep(24.0, 152.0, z)
			"iron_citadel": return river - 52.0 * _bell(z, 67, 49)
			"storm_relay": return river - 96.0 * smoothstep(-12.0, 131.0, z)
			"old_arsenal": return river - 70.0 * _bell(z, 103, 59)
		return river

	func swamp_weight(x: float, z: float) -> float:
		match island_id:
			"rust_quay": return super.swamp_weight(x + 61.0, z - 16.0)
			"cloudbreak": return super.swamp_weight(x + 92.0, z - 39.0)
			"iron_citadel": return super.swamp_weight(x + 48.0, z - 7.0)
			"storm_relay": return super.swamp_weight(x + 103.0, z - 49.0)
			"old_arsenal": return super.swamp_weight(x + 73.0, z + 11.0)
		return super.swamp_weight(x, z)

	func height_at(x: float, z: float) -> float:
		var height := super.height_at(x, z)
		if height <= 0.0 or island_id == "shoal_watch":
			return height
		var relief_m: float
		if island_id == "rust_quay":
			# Weathered east headland and a separate western terrace.
			relief_m = 33.0 * _bell(x, 268, 43) * _bell(z, 149, 91)
			relief_m += 19.0 * _bell(x, -243, 64) * _bell(z, 239, 53)
		elif island_id == "cloudbreak":
			# Two ridges flank the high northern saddle.
			relief_m = 64.0 * _bell(x, -186, 75) * _bell(z, 320, 64)
			relief_m += 47.0 * _bell(x, 148, 109) * _bell(z, 377, 51)
		elif island_id == "iron_citadel":
			# A high ribbon of rock wraps along the eastern headland.
			relief_m = 55.0 * _bell(x, 271 + 0.13 * z, 57) * _bell(z, 156, 130)
			relief_m += 31.0 * _bell(x, -81, 114) * _bell(z, 324, 56)
		elif island_id == "storm_relay":
			# An exposed western spine and gently rounded northern knoll.
			relief_m = 73.0 * _bell(x, -280 + 0.22 * z, 68) * _bell(z, 252, 112)
			relief_m += 31.0 * _bell(x, 61, 121) * _bell(z, 416, 51)
		else:
			# The older island has low central terrain and two steep peripheral bluffs.
			relief_m = 45.0 * _bell(x, -322, 52) * _bell(z, 166, 100)
			relief_m += 63.0 * _bell(x, 275, 79) * _bell(z, 277, 55)
		var hinterland := smoothstep(178.0, 220.0, absf(x)) if z < 245.0 else smoothstep(245.0, 280.0, z)
		var inland := smoothstep(9.0, 37.0, land_distance(x, z))
		height += relief_m * hinterland * inland
		if island_id == "rust_quay":
			return height
		# Alluvial benches occupy the inland extensions of these larger islands.
		# Taper into existing relief before the channel, marsh and sea cliffs.
		var east := _bench(x, z, Vector2(245, 112), Vector2(71, 96))
		var north := _bench(x, z, Vector2(-22, 280), Vector2(142, 52))
		var northwest := _bench(x, z, Vector2(-224, 277), Vector2(71, 47))
		var bench := maxf(east, maxf(north, northwest)) * inland
		bench *= 1.0 - smoothstep(0.1, 0.30, maxf(swamp_weight(x, z), river_weight(x, z)))
		var bench_height := 11.0 + 0.012 * z + sin(x * 0.017 + phase) * 0.5
		return lerpf(height, bench_height, bench)

	func _bench(x: float, z: float, center: Vector2, radii_m: Vector2) -> float:
		var distance := ((Vector2(x, z) - center) / radii_m).length()
		return 1.0 - smoothstep(1.0, 1.42, distance)

func _initialize() -> void:
	var destination := ProjectSettings.globalize_path(DIRECTORY)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			destination = ProjectSettings.globalize_path(argument.trim_prefix("--output-dir="))
	if DirAccess.make_dir_recursive_absolute(destination) != OK:
		push_error("Cannot create compact island directory")
		quit(1)
		return
	for id: String in PROFILES:
		if not _export(id, PROFILES[id], destination):
			quit(1)
			return
	quit()

func _export(id: String, profile: Dictionary, destination: String) -> bool:
	var terrain := Island.new(id, profile)
	var extent: Vector2i = profile.extent
	var columns := 1 + floori(2.0 * extent.x / CELL_M)
	var rows := 1 + floori(2.0 * extent.y / CELL_M)
	var heights: Array[float] = []
	var biomes: Array[String] = []
	var water: Array[float] = []
	for row in rows:
		for column in columns:
			var x := -extent.x + column * CELL_M
			var z := -extent.y + row * CELL_M
			heights.append(roundf(terrain.height_at(x, z) * 100.0) / 100.0)
			biomes.append(terrain.biome_at(x, z))
			water.append(roundf(terrain.water_level_at(x, z) * 100.0) / 100.0)
	var grid := {
		"version": "cas-coastal-geography-v1", "id": "compact-%s-v1" % id.replace("_", "-"), "seed": profile.seed,
		"heightfield": {"origin": {"x": NATIVE_CENTER.x - extent.x, "y": NATIVE_CENTER.y - extent.y},
			"cell_size_m": CELL_M, "columns": columns, "rows": rows, "heights": heights},
		"biomes": biomes, "water_levels": water
	}
	var path := destination.path_join(id + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write " + path)
		return false
	file.store_string(JSON.stringify(grid))
	file.close()
	print("Frozen ", id, " ", columns, " × ", rows, "  ", FileAccess.get_sha256(path))
	return true
