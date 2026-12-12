extends RefCounted
## Pure projections of the service snapshot. Never re-price or execute an order here.
const TRANSPORT := ["charter", "sail", "deliver", "repair", "return"]
const VERBS := {
	"charter":"租船", "sail":"出港", "deliver":"签收", "repair":"整修", "return":"还船",
	"building_supplies":"配制", "start":"排产", "collect":"入库", "cancel":"结束排程",
	"draw":"招募", "select":"选定", "train":"训练", "build":"安装", "research/start":"排程",
	"claim":"领取", "stop":"暂停", "sync":"同调", "imprint":"使用印记", "choose":"选学员",
	"submit":"交付", "record":"领取", "assign":"值班", "release":"解除", "term":"修毕",
	"lesson":"实习", "badge":"佩戴", "plain":"收起", "graduate":"领证", "certify":"制证",
	"target":"定向", "off":"取消", "bonus":"切换", "craft":"制造", "inspect":"检视",
	"improve":"强化", "lock":"切换锁定", "equip":"装配", "remove":"卸下", "advise":"签审", "dismantle":"分解"
}

static func verb(id: String) -> String:
	var key := id.get_slice("/", 0)
	if key in ["module", "research"]:
		key = id.get_slice("/", 1)
		if key == "start":
			key = "research/start"
	return VERBS.get(key, "确认")

static func group(id: String) -> String:
	match id.get_slice("/", 0):
		"draw", "select": return "recruit"
		"research", "module", "train": return "research"
		_: return "harbor"

static func section(rows: Array, tab: String) -> Array[Dictionary]:
	var transport: Array[Dictionary] = []
	var rest: Array[Dictionary] = []
	for row: Dictionary in rows:
		var id := str(row.id)
		if group(id) != tab:
			continue
		if id.get_slice("/", 0) in TRANSPORT:
			transport.append(row)
		else:
			rest.append(row)
	transport.append_array(rest)
	return transport

static func dispatch(snapshot: Dictionary) -> Dictionary:
	var jobs: Dictionary = {}
	for row: Dictionary in snapshot.get("actions", []):
		jobs[row.id] = row
	if jobs.has("deliver"):
		var delivery: Dictionary = jobs.deliver
		var name := str(snapshot.get("charter", {}).get("voyage", {}).get("name", "运输艇"))
		if delivery.enabled:
			return {"title":"船靠岸了，货还在船上", "copy":name + " · 签收后计入库存", "target":"deliver"}
		return {"title":name, "copy":str(delivery.reason) + "，可先安排岛上生产。", "target":"deliver"}
	for row: Dictionary in jobs.values():
		if row.enabled and str(row.id).begins_with("collect/"):
			return {"title":str(row.title), "copy":str(row.detail), "target":row.id}
	if jobs.has("charter"):
		return {"title":"码头有船可租", "copy":str(jobs.charter.detail) if jobs.charter.enabled else str(jobs.charter.reason), "target":"charter"}
	for row: Dictionary in jobs.values():
		if row.enabled and str(row.id).begins_with("sail/"):
			return {"title":"运输艇在等你选一趟差事", "copy":"核对报酬和耗用。每天每份委托只能接一次。", "target":row.id}
	if jobs.has("repair"):
		return {"title":"还船之前要先整修", "copy":str(jobs.repair.detail) if jobs.repair.enabled else str(jobs.repair.reason), "target":"repair"}
	if jobs.has("return"):
		return {"title":"运输艇已停妥", "copy":"可归还运输艇，或留到下一趟委托。", "target":"return"}
	return {"title":"港内工单", "copy":"见右侧委托簿。", "target":""}

static func eta(seconds: int) -> String:
	if seconds <= 0:
		return "已到时"
	if seconds >= 86400:
		return "%d 天 %d 小时" % [seconds / 86400, (seconds % 86400) / 3600]
	if seconds >= 3600:
		return "%d 小时 %02d 分" % [seconds / 3600, (seconds % 3600) / 60]
	return "%02d:%02d" % [seconds / 60, seconds % 60]
