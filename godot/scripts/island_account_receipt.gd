extends RefCounted
## Account custody and transaction identity for current island contracts.

static func already_settled(state: Dictionary, version: String, serialized: String, run_id: String = "") -> Dictionary:
	if serialized.is_empty():return {"ok":false,"message":"缺少原行动的结算存档"}
	var digest:=serialized.sha256_text()
	var settled: Dictionary=state.get("settled",{})
	var recordings: Dictionary=state.get("home_v1",{}).get("development_v2",{}).get("replays",{})
	var candidates: Array=[run_id] if not run_id.is_empty() else settled.keys()
	var matched: Dictionary={}
	for key in candidates:
		var receipt: Dictionary=settled.get(key,{})
		if receipt.get("ruleset","")!=version:continue
		var fingerprint:=str(receipt.get("account_snapshot_sha256",""))
		if fingerprint.is_empty():
			var old:=str(recordings.get(key,{}).get("snapshot",""))
			if old.is_empty() or old!=serialized:continue
		elif fingerprint!=digest:continue
		if not matched.is_empty():
			return {"ok":false,"message":"该存档与多份历史行动一致，请使用原行动编号"}
		matched=receipt
	if matched.is_empty():return {"ok":false,"message":"未找到与这份存档一致的已结算行动"}
	return {"ok":true,"duplicate":true,"receipt":matched.duplicate(true)}

static func loads(request: Dictionary) -> Dictionary:
	var max_load: int={"transport":40,"balanced":70,"combat":100}.get(str(request.get("transport_preset","")),0)
	var result: Dictionary={}
	for ship: Dictionary in request.get("ships",[]):
		result[str(ship.id)]=clampi(int(ship.get("ammo",0)),0,max_load)
	return result

static func returned_units(row: Dictionary, loaded: Dictionary, remaining: int) -> int:
	if bool(row.get("sunk",false)) or not bool(row.get("recovered",false)):return 0
	var actual:=floori(float(row.get("ammo_percent",0)))
	return clampi(actual,0,mini(maxi(0,remaining),maxi(0,int(loaded.get(str(row.get("id","")),0)))))

static func chargeable_loss(storage: Dictionary, stock: Dictionary, resource: String, reported: int) -> int:
	var protected:=int(storage.get("protected",{}).get(resource,0))
	return mini(reported,maxi(0,int(stock.get(resource,0))-protected))

static func credit_award(home, earned: Dictionary) -> Dictionary:
	var before: Dictionary=home.state().resources.duplicate(true)
	home._give(earned)
	var credited: Dictionary={}
	var overflow: Dictionary={}
	for key in earned:
		credited[key]=int(home.state().resources.get(key,0))-int(before.get(key,0))
		overflow[key]=int(earned[key])-int(credited[key])
	return {"credited":credited,"overflow":overflow}
