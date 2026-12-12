extends RefCounted
## Independent chapter record. A replay ends in either a live chapter or a
## completed receipt, never both. There is no call into the port economy.
var path: String
var data := {"version":1,"wins":0,"best":0,"marks":{},"run":{},"last":{}}
var warning := ""
var writable := true

static func _count(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 2147483647 and value == floor(value)

static func _pair(ids: Variant) -> bool:
	return ids is Array and ids.size()==2 and ids[0] is String and ids[1] is String and ids[0]!=ids[1]

static func _valid(saved: Variant) -> bool:
	if not saved is Dictionary or saved.get("version")!=1: return false
	if not saved.get("marks") is Dictionary or not saved.get("run") is Dictionary or not saved.get("last") is Dictionary: return false
	if not _count(saved.get("wins")) or not _count(saved.get("best")): return false
	for mark in saved.marks.values():
		if not _count(mark): return false
	var run: Dictionary = saved.run
	if run and (not _pair(run.get("ids")) or not _count(run.get("ticks")) or not run.get("commands") is Array): return false
	var last: Dictionary = saved.last
	if last.is_empty(): return true
	if not _pair(last.get("ids")) or not last.get("won") is bool or not last.get("log") is Array: return false
	for line in last.log:
		if not line is String: return false
	for key in ["ticks","saved","cleared","light"]:
		if not _count(last.get(key)): return false
	if not last.get("results") is Array or last.results.size()!=2: return false
	for unit in last.results:
		if not unit is Dictionary or not _count(unit.get("saved")) or not _count(unit.get("cleared")): return false
	return true

func open(profile: String) -> void:
	path = ProjectSettings.globalize_path(profile)+".forks.json"
	for suffix in ["",".tmp",".bak"]:
		if not FileAccess.file_exists(path+suffix): continue
		var envelope = JSON.parse_string(FileAccess.get_file_as_string(path+suffix))
		if envelope is Dictionary and envelope.get("body") is String and envelope.body.sha256_text()==envelope.get("hash"):
			var saved = JSON.parse_string(envelope.body)
			if _valid(saved):
				data = saved
				if suffix: warning = "已从上一个记录点恢复。"
				writable = true
				return
		warning = "章节记录损坏，本次仅试玩，已保留原文件。"
		writable = false

func _commit() -> bool:
	if not writable: return false
	var body := JSON.stringify(data)
	var f := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not f: return false
	f.store_string(JSON.stringify({"body":body,"hash":body.sha256_text()}))
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok: return false
	if FileAccess.file_exists(path) and warning.is_empty():
		if DirAccess.copy_absolute(path,path+".bak") != OK: return false
	if DirAccess.rename_absolute(path+".tmp",path) != OK: return false
	warning = ""
	return true

func retry() -> bool:
	# Retry the same receipt, never compute a reward a second time.
	return _commit()

func save_run(game, ids: Array) -> bool:
	if game.done(): return false
	data.run = {"ticks":game.ticks,"commands":game.commands.duplicate(true),"ids":ids.duplicate()}
	return _commit()

func finish(game, ids: Array) -> bool:
	if not game.done() or data.run.is_empty(): return false
	data.run = {}
	var won: bool = game.phase=="won"
	if won:
		data.wins += 1
		if not data.best or game.ticks < data.best: data.best = game.ticks
		for id in ids: data.marks[id] = int(data.marks.get(id,0))+1
	data.last = {"won":won,"ticks":game.ticks,"ids":ids.duplicate(),"saved":game.rescued,
		"cleared":game.cleared,"light":game.light,"log":game.record.duplicate(),"results":[]}
	for u: Dictionary in game.units:
		data.last.results.append({"saved":u.saved,"cleared":u.cleared})
	return _commit()
