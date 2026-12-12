extends RefCounted
## Cosmetic postal wharf. Coordinates are in metres relative to PortSet.
## Waterline for floating items, pavement for buildings. Front faces -Z.
const PATH := "res://assets/world3d/return_wharf/%s.glb"
const LAYOUT := {
	"post_shelter": Vector3(7.36, .65, 2.30),
	"mail_box": Vector3(5.62, .65, .82),
	"mail_sacks": Vector3(7.75, .65, 1.64),
	"floating_pier": Vector3(6.56, 0, -2.32),
	"tide_gauge": Vector3(4.33, 0, -.90),
	"post_skiff": Vector3(8.78, 0, -2.73)
}

static func place(parent: Node3D, kind: String, at: Vector3, yaw: float = 0.0) -> Node3D:
	if not is_instance_valid(parent) or not LAYOUT.has(kind):
		return null
	var path := PATH % kind
	if not ResourceLoader.exists(path, "PackedScene"):
		# Optional scenery may be absent from a source-only checkout.
		return null
	var source := load(path) as PackedScene
	if source == null or not source.can_instantiate():
		return null
	var instance := source.instantiate()
	if not instance is Node3D:
		if is_instance_valid(instance):
			instance.free()
		return null
	var model := instance as Node3D
	model.name = kind
	model.position = at
	model.rotation.y = yaw
	parent.add_child(model)
	return model

static func populate(stage: Node3D, chapter: int, finish: Callable = Callable()) -> Node3D:
	if not is_instance_valid(stage) or chapter != 1:
		return null
	var existing := stage.get_node_or_null("PostalWharf") as Node3D
	if existing:
		return existing
	var wharf := Node3D.new()
	wharf.name = "PostalWharf"
	for kind: String in LAYOUT:
		# Keep the original waterfront if this optional set is incomplete.
		if not place(wharf, kind, LAYOUT[kind]):
			wharf.free()
			return null
	stage.add_child(wharf)
	if finish.is_valid():
		finish.call(wharf)
	return wharf
