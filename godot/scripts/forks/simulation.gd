extends RefCounted
## Chapter-local fixed step rules. No account, scene tree, system time or RNG.
const Works = preload("res://scripts/forks/works.gd")
const HZ := 10
const DEADLINE := 180 * HZ
const TITLES := {"village":"北桥村","farm":"南圩田","port":"渡口"}
var graph := AStar3D.new()
var map: Dictionary
var team: Array
var units := []
var builds: Dictionary
var perks: Dictionary
var tech: Dictionary
var pending := {"village":4,"farm":3}
var rescued := 0
var light := 100
var ticks := 0
var phase := "intro"
var auto := false
var escort := true
var vessel: Dictionary
var spirits := []
var effects := []
var record := []
var commands := []
var cleared := 0
var flashes := 0
var fleet_cleared := 0
var cool := 0
var discount := 0
var road_bonus := 1.
var next_wave := 0
var wave := 0
var version := 0
var _routes := {}

func setup(layout: Dictionary, roster: Array) -> void:
	map = layout
	team = roster
	var ids := {}
	for line: Array in map.roads:
		var prev := -1
		for pos: Vector3 in line:
			if not ids.has(pos):
				ids[pos] = ids.size()
				graph.add_point(ids[pos], pos)
			if prev != -1 and prev != ids[pos]:
				graph.connect_points(prev, ids[pos])
			prev = ids[pos]
	for row: Dictionary in team:
		if row.role == "builder": discount = 1
		units.append({"pos":map.port,"last":map.port,"path":[],"target":"port","cargo":0,
			"wait":0,"saved":0,"cleared":0,"glow":0,"direction":Vector3.FORWARD})
	for key in pending:
		_routes[key] = _road(map[key], map.port)
	vessel = {"pos":map.sea[0],"last":map.sea[0],"path":map.sea.slice(1),"direction":Vector3.FORWARD}
	builds = Works.fresh(map.plots.size())
	for row: Dictionary in team:
		if row.role == "builder":
			if row.variant == 0: builds.stock += 2
			else: road_bonus = 1.08
	perks = Works.bonuses(builds)
	tech = Works.tech(builds)

func _road(start: Vector3, finish: Vector3) -> Array:
	return Array(graph.get_point_path(graph.get_closest_point(start),graph.get_closest_point(finish)))

func done() -> bool:
	return phase == "won" or phase == "lost"

func active() -> bool:
	return phase in ["sail","rescue","home"]

func log_line(line: String) -> void:
	record.append("%02d:%02d   %s" % [floori(ticks/600.0),floori(ticks/10.0)%60,line])

func target_name(target: String) -> String:
	if target in TITLES: return TITLES[target]
	return "%02d 地块" % (int(target)+1)

func _order(i: int, target: String) -> bool:
	if target not in TITLES and (not target.is_valid_int() or int(target)<0 or int(target)>=map.plots.size()): return false
	var u: Dictionary = units[i]
	if u.cargo > 0 or (target in pending and not pending[target]): return false
	if u.target == target and (u.wait or u.path.size()): return false
	var dest: Vector3 = map[target] if target in TITLES else map.plots[int(target)]
	u.path = _road(u.pos,dest)
	u.target = target
	u.wait = 0
	log_line("%s 前往%s" % [team[i].name,target_name(target)])
	return true

func _build(slot: int, choice: String) -> Dictionary:
	var reply := Works.apply(builds,slot,choice,discount)
	if reply.ok:
		version += 1
		perks = Works.bonuses(builds)
		tech = Works.tech(builds)
		log_line("%02d 地块 · %s" % [slot+1,reply.message])
	return reply

func action(key: String, index := 0, arg := "") -> Dictionary:
	var result := {"ok":false,"message":"此时无法执行。"}
	if done(): return result
	match key:
		"start":
			if phase != "intro": return result
			phase = "sail"
			log_line("弗莱彻与莫里驶入五汊洲")
		"land":
			if phase != "landing": return result
			_land()
		"auto":
			auto = not auto
			if auto:
				if phase == "intro":
					phase = "sail"
					log_line("弗莱彻与莫里驶入五汊洲")
				if phase == "landing": _land()
			log_line("委托全队行动" if auto else "收回指挥")
		"move":
			if phase != "rescue" or index not in [0,1]: return result
			if not _order(index,arg):
				result.message = "已经接到人，正自动返港。" if units[index].cargo else "请换一个目的地。"
				return result
			auto = false
			result.message = "%s → %s" % [team[index].name,target_name(arg)]
		"build":
			if phase not in ["rescue","landing"]: return result
			result = _build(index,arg)
			if not result.ok: return result
		"flare":
			if not active() or cool > 0: return result
			_flare()
		"escort":
			if not active(): return result
			escort = not escort
			log_line("舰队转为巡潮" if escort else "舰队转为护灯")
		_: return result
	commands.append([ticks,key,index,arg])
	if result.message == "此时无法执行。": result.message = ""
	result.ok = true
	return result

func _land() -> void:
	phase = "rescue"
	next_wave = ticks + 45
	log_line("两支小队抵达渡口")

func _assist() -> void:
	if phase == "landing": _land()
	if phase == "rescue" and ticks % 10 == 0:
		for i in 2:
			var u: Dictionary = units[i]
			if u.cargo or u.wait or u.path.size(): continue
			var far := 0 if team[0].role == "courier" else 1
			for target in (["farm","village"] if i == far else ["village","farm"]):
				if pending[target] and units[1-i].target != target:
					_order(i,target)
					break
		# Fill missing branches first. Respect occupied pads and improve useful structures.
		for item in [[0,"ward"],[1,"heal"],[8,"supply"]]:
			if perks[item[1]]: continue
			if builds.stock >= 3-discount:
				var slot: int = item[0] if builds.plots[item[0]].is_empty() else builds.plots.find({})
				if slot >= 0: _build(slot,item[1])
			break
		if perks.ward and perks.heal and perks.supply and builds.stock >= 4-discount:
			for branch in ["ward","supply","heal"]:
				if Works.highest(builds)[branch] >= 2: continue
				for slot in builds.plots.size():
					if builds.plots[slot].get("kind")==branch:
						_build(slot,"upgrade")
						break
				break
	if cool == 0 and (spirits.size() >= 3 or light < 65): _flare()

func _move(obj: Dictionary, distance: float) -> void:
	obj.last = obj.pos
	while obj.path.size() and distance > .001:
		var d: Vector3 = obj.path.front()-obj.pos
		if d.length() > .01: obj.direction = d.normalized()
		if d.length() > distance:
			obj.pos += obj.direction*distance
			break
		distance -= d.length()
		obj.pos = obj.path.pop_front()

func _pulse(start: Vector3, end: Vector3, tint: Color, radius := 15) -> void:
	effects.append({"a":start,"b":end,"color":tint,"size":radius,"birth":ticks})

func _flare() -> void:
	flashes += 1
	cool = 90 if tech.relay else 140
	light = mini(100,light+8)
	_pulse(vessel.pos,vessel.pos,Color("ffe79c"),175)
	for s: Dictionary in spirits:
		if s.life > 0 and s.life <= 3: fleet_cleared += 1
		s.life -= 3
		_pulse(vessel.pos,s.pos,Color("ffe5a0"),28)
	log_line("莫里放出引航光 · 潮灵 %d" % spirits.size())

func _spawn() -> void:
	wave += 1
	var count := 2 if phase == "sail" else 3 + mini(2,floori(wave/5.))
	for n in count:
		var lane := "sea"
		if phase == "rescue" and n > 0:
			lane = "farm" if (n+wave)%2 else "village"
		var route: Array = map.waves.duplicate() if lane == "sea" else _routes[lane].duplicate()
		if phase == "sail": route = route.slice(2+wave)
		elif phase == "home": route = route.slice(3)
		elif lane == "sea": route = route.slice(4)
		var p: Vector3 = route.pop_front()
		spirits.append({"pos":p,"last":p,"path":route,"direction":Vector3.FORWARD,
			"lane":lane,"life":3 if wave < 6 else 4,"delay":n*6})
	next_wave = ticks + (52 if phase != "rescue" else 78)

func _shine(origin: Vector3, reach: float, amount: int, tint: Color, who := -1) -> void:
	var closest := {}
	for s: Dictionary in spirits:
		if s.life <= 0 or s.delay > 0: continue
		var distance: float = origin.distance_to(s.pos)
		if distance <= reach:
			reach = distance
			closest = s
	if closest.is_empty(): return
	closest.life -= amount
	if who == -1 and closest.life <= 0: fleet_cleared += 1
	_pulse(origin,closest.pos,tint)
	if who >= 0:
		units[who].glow = 5
		if closest.life <= 0: units[who].cleared += 1

func _tides() -> void:
	if ticks >= next_wave: _spawn()
	if ticks % (9 if escort else 18) == 0:
		_shine(vessel.pos,220 if escort else 140,2,Color("8cfff5"))
	if phase == "rescue":
		for i in 2:
			var guard: bool = team[i].role=="guard"
			var interval := 10 if guard and team[i].variant==1 else 12
			var reach := 156 if guard and team[i].variant==0 else 120
			if ticks % interval == 0:
				_shine(units[i].pos,reach,2 if guard else 1,Color("fff5b3"),i)
		if ticks % (10 if tech.fast else 15) == 0:
			for i in builds.plots.size():
				var plot: Dictionary = builds.plots[i]
				if plot.get("kind") == "ward":
					_shine(map.plots[i],175+plot.level*25,plot.level,Color("ffce85"),-2)
	if ticks % 40 == 0:
		light = mini(100,light+int(perks.heal)+(2 if tech.ever else 0)+(0 if escort else 4))
	if phase == "rescue" and ticks % 100 == 0: builds.stock += 1 + int(perks.supply)
	for i in range(spirits.size()-1,-1,-1):
		var s: Dictionary = spirits[i]
		if s.life <= 0:
			cleared += 1
			spirits.remove_at(i)
		elif s.delay > 0: s.delay -= 1
		else:
			_move(s,4.8 if s.lane == "sea" else 4.1)
			if s.path.is_empty():
				light = maxi(0,light-14)
				_pulse(s.pos,s.pos,Color("ff846f"),48)
				spirits.remove_at(i)

func pickup_ticks(i: int) -> int:
	if team[i].role != "aid": return 38
	return 12 if team[i].variant == 1 else 18

func _rescue(i: int) -> void:
	var u: Dictionary = units[i]
	if u.glow: u.glow -= 1
	var speed := 4.6 if team[i].role == "courier" else 3.3
	if u.cargo and team[i].role=="courier" and team[i].variant==1: speed *= 1.15
	_move(u,speed*road_bonus)
	if u.path.size(): return
	if u.cargo > 0 and u.target == "port":
		u.saved += u.cargo
		rescued += u.cargo
		log_line("%s 送回 %d 人" % [team[i].name,u.cargo])
		builds.stock += 3
		if team[i].variant == 0:
			if team[i].role=="aid": light = mini(100,light+8)
			if team[i].role=="courier": builds.stock += 2
		u.cargo = 0
		_pulse(map.port,map.port,Color("9effcd"),55)
		if rescued == 7:
			phase = "home"
			vessel.path = map.sea.duplicate()
			vessel.path.reverse()
			next_wave = ticks+1
			log_line("七人登船 · 两舰归航")
	elif u.target in pending and pending[u.target]:
		u.wait += 1
		if u.wait >= pickup_ticks(i):
			u.cargo = pending[u.target]
			pending[u.target] = 0
			u.wait = 0
			u.path = _road(u.pos,map.port)
			u.target = "port"
			_pulse(u.pos,u.pos,Color("9effcd"),40)
	else: u.wait = 0

func step() -> void:
	if not active(): return
	ticks += 1
	while effects.size() and ticks-effects.front().birth > 6: effects.pop_front()
	if cool: cool -= 1
	if auto: _assist()
	if phase == "rescue":
		for i in 2: _rescue(i)
	else:
		_move(vessel,3.1)
	_tides()
	if light == 0 or ticks >= DEADLINE:
		phase = "lost"
		log_line("潮水漫过渡口" if light else "引航灯熄灭")
	elif vessel.path.is_empty():
		if phase == "sail":
			vessel.last = vessel.pos
			phase = "landing"
			log_line("灯下收到两处呼救")
			if auto: _land()
		elif phase == "home":
			phase = "won"
			log_line("五盏灯全部亮起")

static func _whole(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))

func replay(saved: Dictionary) -> bool:
	if not _whole(saved.get("ticks")): return false
	var last := int(saved.ticks)
	if last < 0 or last > DEADLINE or not saved.get("commands") is Array: return false
	for event in saved.commands:
		if not event is Array or event.size() != 4 or not event[1] is String or not event[3] is String: return false
		if not _whole(event[0]) or not _whole(event[2]): return false
		var at := int(event[0])
		if at < ticks or at > last: return false
		while ticks < at and active(): step()
		if ticks != at or not action(event[1],int(event[2]),event[3]).ok: return false
	while ticks < last and active(): step()
	return ticks == last
