extends RefCounted
## All transfers belong to the local chapter charter. Contract goods, occupants
## and signatures are conserved independently of permanent account inventory.

static func manifest(node: Dictionary, saved: Dictionary) -> Dictionary:
	var started: Dictionary = saved.get("freight", {}).get(str(node.id), {})
	if not started.is_empty():
		return started.duplicate(true)
	return {"port": str(node.origin), "aboard": {}, "ashore": {}, "legs": 0, "signed": [], "last": "委托方已预留船只与泊位。"}

static func remaining(job: Dictionary, trip: Dictionary) -> int:
	var key: String = str(job.id)
	return int(job.count) - int(trip.aboard.get(key, 0)) - int(trip.ashore.get(key, 0))

static func used(node: Dictionary, trip: Dictionary, unit: String) -> int:
	var total := 0
	for job in node.jobs:
		if job.unit == unit:
			total += int(trip.aboard.get(job.id, 0))
	return total

static func complete(node: Dictionary, trip: Dictionary) -> bool:
	return trip.signed.size() == node.jobs.size() and trip.get("voyage", {}).is_empty()

static func berth(node: Dictionary, port: String) -> Vector3:
	var points: Array
	match node.ports.size():
		2: points = [Vector3(-16,0,8), Vector3(16,0,-8)]
		3: points = [Vector3(1,0,12), Vector3(-17,0,-10), Vector3(17,0,-9)]
		_: points = [Vector3(-16,0,10), Vector3(-17,0,-11), Vector3(18,0,-10), Vector3(17,0,11)]
	return points[node.ports.find(port)]

static func voyage_progress(voyage: Dictionary, now: float = -1.0) -> float:
	if voyage.is_empty(): return 0.0
	if now < 0: now = Time.get_unix_time_from_system()
	return clampf((now - float(voyage.departed)) / float(voyage.duration), 0.0, 1.0)

static func course(node: Dictionary, origin: String, target: String) -> PackedVector3Array:
	var start := berth(node, origin)
	var end := berth(node, target)
	return PackedVector3Array([start, start - start.normalized() * 4.0,
		end - end.normalized() * 4.0, end - end.normalized() * 1.5])

static func course_position(points: PackedVector3Array, progress: float) -> Vector3:
	var length := 0.0
	for i in range(1, points.size()): length += points[i-1].distance_to(points[i])
	var covered := length * clampf(progress, 0.0, 1.0)
	for i in range(1, points.size()):
		var segment := points[i-1].distance_to(points[i])
		if covered <= segment: return points[i-1].lerp(points[i], covered / segment)
		covered -= segment
	return points[-1]

static func update(node: Dictionary, trip: Dictionary, command: String, key: String, now: float = -1.0) -> String:
	if now < 0: now = Time.get_unix_time_from_system()
	var voyage: Dictionary = trip.get("voyage", {})
	if not voyage.is_empty():
		if command != "dock": return "请先驶抵目的泊位，确认靠泊后再作业。"
		if key != str(voyage.target) or voyage_progress(voyage, now) < 1.0:
			return "接驳船尚未抵达这个泊位。"
		trip.port = key
		trip.erase("voyage")
		trip.legs += 1
		trip.last = "已停靠" + key + "。"
		return ""
	if command == "sail":
		if not node.ports.has(key) or key == trip.port:
			return "请选择另一个已开放的泊位。"
		var distance := berth(node, str(trip.port)).distance_to(berth(node, key))
		trip.voyage = {"origin": str(trip.port), "target": key, "departed": now, "duration": 1.1 + distance / 14.0}
		trip.last = "已从%s解缆，前往%s。" % [trip.port, key]
		return ""
	for job in node.jobs:
		if str(job.id) != key:
			continue
		var quantity: int = int(trip.aboard.get(key, 0))
		if command == "load":
			var capacity: int = int(node.capacity.get(job.unit, 0)) - used(node, trip, job.unit)
			if trip.port != job.pickup or remaining(job, trip) <= 0 or capacity <= 0:
				return "请在起运泊位装载，并预留足够的座位或货格。"
			var batch := mini(remaining(job, trip), capacity)
			trip.aboard[key] = quantity + batch
			trip.last = "%s已登船 · %d%s" % [job.label, batch, job.unit]
			return ""
		if command == "deliver":
			if trip.port != job.drop or quantity <= 0:
				return "船上需要有这批人或货，请抵达签收泊位再交接。"
			trip.aboard.erase(key)
			trip.ashore[key] = int(trip.ashore.get(key, 0)) + quantity
			if int(trip.ashore[key]) == int(job.count):
				trip.signed.append(key)
			trip.last = "%s收讫%s · %d%s" % [job.receiver, job.label, quantity, job.unit]
			return ""
	return "当前委托里没有这项作业。"

static func receipt(node: Dictionary, trip: Dictionary) -> Dictionary:
	var copies := []
	for key in trip.signed:
		for job in node.jobs:
			if job.id == key:
				copies.append({"id": key, "label": job.label, "receiver": job.receiver, "count": trip.ashore[key], "unit": job.unit, "port": job.drop})
	return {"kind":"charter", "charter":node.id, "legs":trip.legs, "arrivals":copies, "returns_to":node.origin, "returned":true, "order":trip.signed.duplicate()}

