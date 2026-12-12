extends RefCounted
## P2 sortie economy ledger v1 (original coastal mode only).
## Quote → reserve (idempotent, bound to an action id) → settle/release.
## Every movement is recorded under home_v1.sortie_ledger; retries with the
## same action id never deduct or pay twice. Lossless exercises cost nothing.
class Quote extends RefCounted:
	var fuel:int=0
	var ammo:int=0
	var food:int=0
	var credits:int=0
	var rows:Array=[]
	func total()->Dictionary:
		return {"fuel":fuel,"ammo":ammo,"food":food,"credits":credits}

const RATES := {
	# Per selected company (from island-tactical-roster-proposal-20261116.csv).
	"company_fuel": {"MCP-001":12,"MCP-034":3,"MCP-076":12,"MCP-009":4,"MCP-022":15,"MCP-011":2,
		"MCP-018":4,"MCP-027":18,"MCP-041":3,"MCP-052":3,"MCP-063":3,"MCP-087":12,"MCP-103":10,
		"MCP-116":4,"MCP-128":4,"MCP-145":3,"MCP-167":3,"MCP-184":4,"MCP-203":3,"MCP-240":12,
		"MCP-088":12,"MCP-006":16,"MCP-301":3,"MCP-302":4,"MCP-303":2,"MCP-304":9,"MCP-305":12},
	"company_ammo": {"MCP-001":7,"MCP-034":7,"MCP-076":8,"MCP-009":6,"MCP-022":16,"MCP-011":6,
		"MCP-018":6,"MCP-027":16,"MCP-041":5,"MCP-052":3,"MCP-063":10,"MCP-087":18,"MCP-103":12,
		"MCP-116":5,"MCP-128":7,"MCP-145":11,"MCP-167":7,"MCP-184":10,"MCP-203":6,"MCP-240":3,
		"MCP-088":8,"MCP-006":14,"MCP-301":7,"MCP-302":9,"MCP-303":6,"MCP-304":11,"MCP-305":14},
	"company_food": {"MCP-001":4,"MCP-034":5,"MCP-076":4,"MCP-009":3,"MCP-022":4,"MCP-011":4,
		"MCP-018":3,"MCP-027":4,"MCP-041":3,"MCP-052":5,"MCP-063":4,"MCP-087":4,"MCP-103":5,
		"MCP-116":6,"MCP-128":3,"MCP-145":4,"MCP-167":5,"MCP-184":4,"MCP-203":3,"MCP-240":5,
		"MCP-088":5,"MCP-006":3,"MCP-301":4,"MCP-302":5,"MCP-303":3,"MCP-304":4,"MCP-305":4},
	# Ship fuel by hull category, per sortie (design §2 baseline).
	"ship_fuel": {"cv":90,"lha":60,"bb":75,"ca":40,"cl":30,"dd":20,"apv":25,"warship":30},
	"ship_credits": {"cv":120,"lha":90,"bb":100,"ca":50,"cl":35,"dd":25,"apv":30,"warship":35},
}
const KIND_TO_HULL := {"cv":"cv","lha":"lha","bb":"bb","ca":"ca","cl":"cl","dd":"dd","apv":"apv"}

static func _hull_of(ship:Dictionary)->String:
	var kind:String=str(ship.get("kind","warship"))
	return KIND_TO_HULL.get(kind,"warship")

## Build the cost quote for a raid request. Companies are counted per company
## card actually selected (multi-company layout), ships per hull category.
static func quote_for(request:Dictionary)->Quote:
	var q:=Quote.new()
	var layout:String=str(request.get("company_layout",""))
	var roster:Array=request.get("roster",[])
	var unit_counts:={}
	if layout=="multi-company-v1":
		# Roster entries are personas; each expands to its published company count.
		var catalogue:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/island-war-v4-published.json"))
		if catalogue is Dictionary:
			for card:Dictionary in catalogue.get("cards",[]):
				var pid:String=str(card.get("id",""))
				if pid in roster and roster.has(pid):
					unit_counts[pid]=int(card.get("company_count",1))
	if unit_counts.is_empty():
		for pid in roster: unit_counts[pid]=1
	for pid:String in unit_counts:
		var n:int=unit_counts[pid]
		q.fuel+=int(RATES.company_fuel.get(pid,4))*n
		q.ammo+=int(RATES.company_ammo.get(pid,7))*n
		q.food+=int(RATES.company_food.get(pid,4))*n
		q.rows.append({"id":pid,"companies":n,"fuel":int(RATES.company_fuel.get(pid,4))*n,"ammo":int(RATES.company_ammo.get(pid,7))*n,"food":int(RATES.company_food.get(pid,4))*n})
	for ship:Dictionary in request.get("ships",[]):
		var hull:String=_hull_of(ship)
		q.fuel+=int(RATES.ship_fuel.get(hull,30))
		q.credits+=int(RATES.ship_credits.get(hull,35))
		q.rows.append({"id":str(ship.get("id","")),"hull":hull,"fuel":int(RATES.ship_fuel.get(hull,30)),"credits":int(RATES.ship_credits.get(hull,35))})
	return q

static func _ledger(state:Dictionary)->Dictionary:
	var home:Dictionary=state.get("home_v1",{})
	if not home.has("sortie_ledger"):home["sortie_ledger"]={}
	state["home_v1"]=home
	return home["sortie_ledger"]

## Reserve the quote for one action id. Idempotent: a retry with the same id
## returns the original record without deducting again. Returns {ok, record}.
static func reserve(state:Dictionary,action_id:String,q:Quote)->Dictionary:
	var ledger:=_ledger(state)
	if ledger.has(action_id):
		return {"ok":true,"record":ledger[action_id],"replayed":true}
	var home:Dictionary=state.get("home_v1",{})
	var res:Dictionary=home.get("resources",{})
	var wallet:Dictionary=state.get("wallet",{})
	var fuel_have:int=int(wallet.get("fuel",0))
	var cred_have:int=int(wallet.get("credits",0))
	if int(res.get("credits",0))<q.ammo or int(res.get("scrap",0))<q.food or fuel_have<q.fuel or cred_have<q.credits:
		return {"ok":false,"message":"出征资源不足：油%d 弹%d 粮%d 银%d"%[q.fuel,q.ammo,q.food,q.credits]}
	wallet["fuel"]=fuel_have-q.fuel
	wallet["credits"]=cred_have-q.credits
	res["credits"]=int(res.get("credits",0))-q.ammo
	res["scrap"]=int(res.get("scrap",0))-q.food
	state["wallet"]=wallet
	home["resources"]=res
	var record:={"action_id":action_id,"quote":q.total(),"state":"reserved","created_at":Time.get_unix_time_from_system()}
	ledger[action_id]=record
	return {"ok":true,"record":record,"replayed":false}

## Settle an action: on failure, refund the reservation; on success the
## reservation becomes spent and spoils come from the battle result itself.
## Double settle is rejected. Returns {ok, record}.
static func settle(state:Dictionary,action_id:String,success:bool,repairs:Dictionary={})->Dictionary:
	var ledger:=_ledger(state)
	if not ledger.has(action_id):
		return {"ok":false,"message":"未知出征行动"}
	var record:Dictionary=ledger[action_id]
	if str(record.get("state"))!="reserved":
		return {"ok":false,"message":"该行动已结算"}
	var home:Dictionary=state.get("home_v1",{})
	var res:Dictionary=home.get("resources",{})
	var wallet:Dictionary=state.get("wallet",{})
	var quote:Dictionary=record.get("quote",{})
	if not success:
		wallet["fuel"]=int(wallet.get("fuel",0))+int(quote.get("fuel",0))
		wallet["credits"]=int(wallet.get("credits",0))+int(quote.get("credits",0))
		res["credits"]=int(res.get("credits",0))+int(quote.get("ammo",0))
		res["scrap"]=int(res.get("scrap",0))+int(quote.get("food",0))
		record["state"]="refunded"
	else:
		var mats:int=int(repairs.get("materials",0))
		if mats>0:
			res["alloy"]=max(0,int(res.get("alloy",0))-mats)
			record["repair_materials"]=mats
		record["state"]="settled"
	state["wallet"]=wallet
	home["resources"]=res
	ledger[action_id]=record
	return {"ok":true,"record":record}

## Lossless exercises never touch the ledger.
static func is_free(mode:String)->bool:
	return mode!="raid"
