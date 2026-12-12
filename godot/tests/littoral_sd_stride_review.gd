extends SceneTree
## Display-only fixture. Uses public positions and existing identity assets.
const ART := preload("res://scripts/tactical_art_v2.gd")
const SPRITE := preload("res://scenes/ui/tactical_sprite.tscn")
const WORLD := preload("res://scripts/world3d/world3d_view.gd")
const SCENERY := "res://data/island-sandbox-scenery.json"

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func body(id: int, unit: String, at: Vector2) -> Dictionary:
	return {"id":id, "unit_id":unit, "side":"allies", "kind":"rifle",
		"visible":true, "hp":1.0, "max_hp":1.0, "x":at.x, "y":at.y, "phase":"active"}

func run() -> void:
	var full: Dictionary = {}
	for i: int in 12:
		var frame: Dictionary = ART.frame("MCP-034", "walk", (float(i)+.5)/12.0)
		full[str(frame.get("rect",[]))] = true
		check(str(frame.get("source","")).ends_with("MCP-034-walk-20261123.png"), "Only the approved 12-pose identity atlas is read")
	check(full.size() == 12, "Each authored MCP-034 pose has its own runtime slot")
	check(ART.walk_slot(2,0.0) != ART.walk_slot(2,.44), "A short sheet alternates at the contact time")
	check(ART.walk_slot(2,0.0) == ART.walk_slot(2,.84), "The two-contact cycle repeats after .84 seconds")
	check(ART.walk_scale("MCP-088",0,1) != ART.walk_scale("MCP-088",.21,1), "Short sheets interpolate visible planted poses")
	check(ART.walk_scale("MCP-034",0,1) == Vector2.ONE, "Extended art keeps its source silhouette")

	var sprite = SPRITE.instantiate()
	root.add_child(sprite)
	sprite.configure(body(1, "MCP-034", Vector2.ZERO), str(ART.entry("MCP-034").sprite_sheet), 62.0)
	check(sprite.has_own_walk and not sprite.art_v2, "The legacy 2D battle sprite uses its approved identity walk")
	sprite.observe(body(1, "MCP-034", Vector2.ZERO), Vector2.ZERO, 0, 0, false)
	sprite.observe(body(1, "MCP-034", Vector2(8,0)), Vector2(40,0), .2, .2, false)
	sprite.advance(.1,.3,true)
	check(sprite.state_name == "walk" and sprite.walk_time > 0, "2D movement drives the stride")
	var paused: float = sprite.walk_time
	sprite.advance(.2,.5,false)
	check(sprite.walk_time == paused, "2D pause preserves its current visual stride")
	var position_before: Vector2 = sprite.position
	sprite.observe(body(1, "MCP-034", Vector2(8,0)), Vector2(40,0), .2, 0, false)
	check(sprite.moving and sprite.position == position_before, "A duplicate observation does not restart walking")
	sprite.observe(body(1, "MCP-034", Vector2(8,0)), Vector2(40,0), .4, .2, false)
	sprite.advance(.1,.5,true)
	check(sprite.state_name == "idle" and sprite.walk_weight == 0, "2D slows to its stable rest silhouette")
	check(sprite.target_position == Vector2(40,0), "The visual gait never alters the authoritative destination")
	sprite.queue_free()

	OS.set_environment("CAS_VISUAL_QUALITY","balanced")
	var world = WORLD.new()
	root.add_child(world)
	world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.set_process(false)
	var land: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCENERY))
	var at: Vector2 = Vector2(460,460)
	land["corpses"] = []
	land["transports"] = []
	land["entities"] = [body(101,"MCP-034",at),body(102,"MCP-088",at+Vector2(1,2))]
	land["tick"] = 0
	world.observe(land,true)
	land["entities"] = [body(101,"MCP-034",at+Vector2(8,0)),body(102,"MCP-088",at+Vector2(9,2))]
	land["tick"] = .2
	var contents: int = hash(land)
	world.observe(land,true)
	var long: Dictionary = world.actors["entity:101"]
	var short: Dictionary = world.actors["entity:102"]
	check(long.moving and short.moving, "3D renderer reads actual displacement")
	var observed: Dictionary = {}
	var smallest: float = 1.0
	var largest: float = 1.0
	for i: int in 72:
		world._process(1.0/60.0)
		observed[str(long.active_frame.rect)] = true
		smallest = minf(smallest,short.sprite.scale.y)
		largest = maxf(largest,short.sprite.scale.y)
	check(observed.size() == 12, "3D foreground playback actually displays the full 12-pose loop")
	check(smallest < .97 and largest > 1.01, "3D short sheet visibly transitions between contact and rise")
	var anchor: Vector3 = short.node.position
	check(short.sprite.position.is_zero_approx(), "The 3D sprite does not lift from its planted foot pivot")
	world.playback_rate = 10
	var begin: float = long.walk_time
	world._process(.1)
	check(is_equal_approx(float(long.walk_time)-begin,.2), "Accelerated battle caps cosmetic stride at 2×")
	check(short.node.position.is_equal_approx(anchor), "Stride poses do not move the world anchor")
	world.playing = false
	begin = long.walk_time
	world._process(.2)
	check(long.walk_time == begin, "3D pause freezes the stride clock")
	check(hash(land)==contents, "Public observation stays untouched")
	world.queue_free()
	await process_frame
	print("LITTORAL SD STRIDE: ",checks," checks / ",failures," failures")
	quit(1 if failures else 0)
