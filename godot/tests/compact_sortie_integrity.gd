extends SceneTree
## Exercise the ordinary coastal account path using a disposable profile copy.
const Account = preload("res://scripts/economy.gd")
const Home = preload("res://scripts/home_service.gd")
const Core = preload("res://scripts/core_bridge.gd")
const FIXTURE := "res://../artifacts/story-modernization-v3/runtime-10836/ordinary.json"
const SHIP := "IBS-U-USN-MAURY"
var checks := 0
var failures: Array[String] = []
var receipts: Array[Dictionary] = []
var core := Core.new()
var prior_opening := ""
var path: String

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)
	return ok

func _initialize() -> void:
	for key: String in ["CAS_WORLD3D", "CAS_COASTAL_V1", "CAS_SIM_PATH"]:
		OS.unset_environment(key)
	var directory := OS.get_temp_dir().path_join("cas-sorties-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	path = directory.path_join("profile.json")
	var fixture := ProjectSettings.globalize_path(FIXTURE)
	var original := FileAccess.get_sha256(fixture)
	if _check(not original.is_empty() and DirAccess.make_dir_absolute(directory) == OK
			and DirAccess.copy_absolute(fixture, path) == OK, "Create an isolated ordinary profile"):
		for target: String in ["shoal_watch", "rust_quay", "cloudbreak"]:
			if not _check(_sortie(target), "Completed " + target):
				break
		core.close()
		_check(receipts.size() == 3, "All three consecutive sorties settled")
		_check(FileAccess.get_sha256(fixture) == original, "Source profile unchanged")
		for suffix: String in ["", ".tmp", ".bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
		DirAccess.remove_absolute(directory)
	var report := {"checks":checks, "failures":failures, "receipts":receipts}
	var out := ProjectSettings.globalize_path("res://../artifacts/sortie-integrity-20261212/")
	DirAccess.make_dir_recursive_absolute(out)
	var file := FileAccess.open(out + "integrity-%d.json" % OS.get_process_id(), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	print("SORTIE_INTEGRITY ", OS.get_process_id(), " ", JSON.stringify(report))
	quit(1 if failures or not file else 0)

func _sortie(target: String) -> bool:
	var account := Account.new(path)
	if not _check(account.load_state().ok, "Reload previous account state"):
		return false
	var home := Home.new(account)
	# Reproduce a Dictionary containing ordinary String fields alongside
	# StringName keys introduced by dot assignment during plan construction.
	var sample := {"id":"sample", "level":1}
	sample.x = .625
	sample.y = .5
	var from_json: Dictionary = JSON.parse_string(JSON.stringify(sample))
	_check(home._same(sample, from_json), "StringName and JSON keys have the same textual order")
	_check(not home._same([1, 2], [2, 1]), "List order remains significant")
	if not _check(account.plan_ammo(SHIP, 60, "prepare-"+target).ok, "Prepare through account service"):
		return false
	var start := int(account.state.wallet.ammo_stock)
	var plan: Dictionary = home.prepare_latest_island("raid", target, ["MCP-011"], [SHIP], "balanced")
	if not _check(plan.get("ok", false) and int(plan.loaded_ammo) > 0, "Positive reservation preview"):
		return false
	if not _check(core.request(plan.request).get("ok", false), "Create genuine opening"):
		return false
	var raw := str(core.request({"op":"save", "serialized":true}).get("serialized", ""))
	var service = home.latest_island()
	_check(service._matches(raw, plan.request), "Native config matches the preview")
	var forged: Dictionary = plan.request.duplicate(true)
	forged.island.forts[0].x += .0001
	_check(not service._matches(raw, forged), "Changed coordinate rejected")
	var before := FileAccess.get_sha256(path)
	var prior_state := hash(account.state)
	_check(not home.begin(forged, raw).ok, "Forged request refused before charge")
	# Change only the island ID in the native JSON, preserving numeric precision.
	var tampered := raw.replace('"npc_id":"%s"' % target, '"npc_id":"unknown_island"')
	_check(tampered != raw and not service._matches(tampered, plan.request), "Modified snapshot rejected")
	_check(not home.begin(plan.request, tampered).ok, "Tampering cannot open a sortie")
	if not prior_opening.is_empty():
		var mismatch: Dictionary = home.begin(plan.request, prior_opening)
		_check(not mismatch.ok and str(mismatch.message).contains("快照与出航配置不一致"),
			"Valid snapshot from the previous island is refused")
	_check(hash(account.state) == prior_state and FileAccess.get_sha256(path) == before,
		"Rejected attempts do not mutate memory or disk")
	if not _check(home.begin(plan.request, raw).ok, "Open exact verified snapshot"):
		return false
	var run := str(account.state.active_run.run_id)
	var charged := start - int(account.state.wallet.ammo_stock)
	_check(charged == int(plan.loaded_ammo), "One charge equals the preview")
	_check(not home.begin(plan.request, raw).ok and start - int(account.state.wallet.ammo_stock) == charged,
		"Repeated opening cannot charge twice")
	prior_opening = raw
	account = Account.new(path)
	if not _check(account.load_state().ok and account.state.active_run.run_id == run, "Resume same run after reload"):
		return false
	home = Home.new(account)
	core.close()
	if not _check(core.request({"op":"load", "serialized":account.state.active_run.snapshot}).get("ok", false),
			"Reload native checkpoint"):
		return false
	if not _check(core.request({"op":"littoral_abandon"}).get("ok", false), "Ordinary withdrawal"):
		return false
	var terminal := str(core.request({"op":"save", "serialized":true}).serialized)
	var settled: Dictionary = home.settle(core.view, terminal, false, run)
	if not _check(settled.get("ok", false), "Verified terminal settles"):
		return false
	var receipt: Dictionary = settled.receipt
	var after := int(account.state.wallet.ammo_stock)
	_check(charged == int(receipt.ammo_loaded) and charged == int(receipt.ammo_returned) + int(receipt.ammo_spent)
		and start - after == int(receipt.ammo_spent), "Conservation across charge and return")
	_check(home.settle(core.view, terminal, false, run).get("duplicate", false)
		and int(account.state.wallet.ammo_stock) == after and account.state.active_run.is_empty(),
		"Repeating the same receipt never issues a second refund")
	receipts.append({"target":target, "run":run, "before":start, "charged":charged,
		"returned":receipt.ammo_returned, "spent":receipt.ammo_spent, "after":after})
	return true
