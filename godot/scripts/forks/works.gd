extends RefCounted
## The delta's building ledger is local to this chapter. The turn controller
## owns when actions are legal and when a new delivery is added to stock.
const Art = preload("res://scripts/forks/works_art.gd")
const BRANCHES := ["ward", "heal", "supply"]
const NAMES := {"ward":"潮灯塔", "heal":"回潮井", "supply":"风帆仓"}
const EFFECTS := {"ward":"守护", "heal":"治愈", "supply":"补给"}
const COSTS := [3, 4, 5]
const REQUIRES := {"ever":{"ward":2,"heal":1}, "fast":{"supply":2,"ward":1}}
const LIMIT := 6
const MAX_DISCOUNT := 2
const MAX_STOCK := 1_000_000

static func fresh(count: int) -> Dictionary:
	var plots := []
	for i in count:
		plots.append({})
	return {"plots":plots, "stock":6}

# JSON.parse_string represents integer literals as floats. Never round a
# fractional balance, accept booleans as prices, or refund today's list price.
static func _integer(v: Variant, low: int, high: int) -> bool:
	return (v is int or v is float) and v >= low and v <= high and int(v) == v

static func valid(state: Dictionary, count: int) -> bool:
	var plots: Variant = state.get("plots")
	if count < 0 or not plots is Array or plots.size() != count:
		return false
	if not _integer(state.get("stock"), 0, MAX_STOCK):
		return false
	var totals := {"ward":0, "heal":0, "supply":0}
	for plot in plots:
		if not plot is Dictionary: return false
		if plot.is_empty(): continue
		if plot.size() != 3 or not plot.get("kind") is String or plot.kind not in BRANCHES:
			return false
		if not _integer(plot.get("level"), 1, COSTS.size()): return false
		if not plot.get("paid") is Array or plot.paid.size() != int(plot.level): return false
		for i in plot.paid.size():
			if not _integer(plot.paid[i], COSTS[i] - MAX_DISCOUNT, COSTS[i]): return false
		totals[plot.kind] += int(plot.level)
		if totals[plot.kind] > LIMIT: return false
	return true

static func bonuses(state: Dictionary) -> Dictionary:
	var total := {"ward":0, "heal":0, "supply":0}
	if not state.get("plots") is Array or not valid(state, state.plots.size()):
		return total
	for plot: Dictionary in state.plots:
		if not plot.is_empty(): total[plot.kind] += int(plot.level)
	return total

# The best single building in each branch qualifies. These are live
# dependencies, not unlock flags: undo and restoring a save need no migration.
static func highest(state: Dictionary) -> Dictionary:
	var levels := {"ward":0, "heal":0, "supply":0}
	if not state.get("plots") is Array or not valid(state,state.plots.size()):
		return levels
	for plot: Dictionary in state.plots:
		if plot.is_empty(): continue
		levels[plot.kind] = maxi(levels[plot.kind],int(plot.level))
	return levels

static func tech(state: Dictionary) -> Dictionary:
	var levels := highest(state)
	var result := {"ever":true, "fast":true, "relay":false}
	for node: String in REQUIRES:
		for kind: String in REQUIRES[node]:
			if levels[kind] < REQUIRES[node][kind]:
				result[node] = false
	result.relay = result.ever and result.fast
	return result

static func price(level: int, discount: int) -> int:
	return COSTS[level - 1] - clampi(discount, 0, MAX_DISCOUNT)

static func _fail(note: String) -> Dictionary:
	return {"ok":false, "message":note}

static func apply(state: Dictionary, slot: int, choice: String, discount: int = 0) -> Dictionary:
	if not state.get("plots") is Array or not valid(state, state.plots.size()):
		return _fail("建设记录有误，请重新读档。")
	if slot < 0 or slot >= state.plots.size(): return _fail("请选择岛内的地块。")
	if discount < 0: return _fail("减免物资不能为负数。")
	var plot: Dictionary = state.plots[slot]
	var level := int(plot.get("level", 0))
	var stock := int(state.stock)
	if choice == "undo":
		if level == 0: return _fail("这里还没有建筑。")
		var refund := int(plot.paid.back())
		if stock + refund > MAX_STOCK: return _fail("库房已满，请先使用物资。")
		var restored := {}
		if level > 1:
			restored = {"kind":plot.kind, "level":level - 1, "paid":plot.paid.slice(0, level - 1)}
		state.plots[slot] = restored
		state.stock = stock + refund
		return {"ok":true, "message":"已撤回%s，退还 %d 份物资。"%[title(plot), refund]}
	var kind := choice
	if choice == "upgrade":
		if level == 0: return _fail("先选一座建筑。")
		if level >= COSTS.size(): return _fail("这座建筑已经满级。")
		kind = plot.kind
	elif choice not in BRANCHES:
		return _fail("没有这条建设路线。")
	elif level != 0:
		return _fail("先撤回原建筑，再选其他路线。")
	if bonuses(state)[kind] >= LIMIT: return _fail("%s已达全岛上限。"%EFFECTS[kind])
	var cost := price(level + 1, discount)
	if stock < cost: return _fail("还差 %d 份物资。"%(cost - stock))
	var paid: Array = plot.get("paid", []).duplicate()
	paid.append(cost)
	var replacement := {"kind":kind, "level":level + 1, "paid":paid}
	state.plots[slot] = replacement
	state.stock = stock - cost
	return {"ok":true, "message":"%s已落成，%s +1。"%[title(replacement), EFFECTS[kind]]}

static func title(plot: Dictionary) -> String:
	if plot.is_empty(): return "空地"
	return "%s %d级"%[NAMES.get(plot.get("kind"), "建筑"), int(plot.get("level", 0))]

static func model(plot: Dictionary) -> Node3D:
	return Art.instance(str(plot.get("kind", "")), int(plot.get("level", 0)))
