extends RefCounted
## Civilian fellowships attach to the original person's ownership record.
## Duty evidence comes from completed port manifests, including the actual assignee.

const ROUTES := {"post":"灯塔邮袋交接","medical":"医疗物资接驳"}
const META := preload("res://scripts/meta_economy.gd")

static func profile(harbor, port: Dictionary, person: String, rules: Dictionary) -> Dictionary:
	var owned: Dictionary=harbor.account.state.get("home_v1",{}).get("units",{})
	if not owned.has(person) or not rules.certificates.has(person):return {}
	var row: Dictionary=owned[person].get("civilian_fellowship",{})
	var reports: Dictionary=row.get("assignments",{})
	var title:=str(rules.certificates[person])
	var equipped:=bool(row.get("equipped",false))
	var portrait:="res://assets/tactical/portraits/%s.png"%person
	if not ResourceLoader.exists(portrait):portrait="res://assets/tactical/expansion-20261115/%s-portrait.png"%person
	return {"id":person,"name":harbor.config.tactical.SR[person],"level":int(row.get("level",1)),"skill":int(row.get("skill",1)),
		"title":title,"equipped":equipped,"graduated":row.has("certificate"),"certificate":row.get("certificate",{}).duplicate(true),
		"portrait":portrait,"assignments":reports.duplicate(true),
		"due":int(row.get("due",-1)),"card_label":title if equipped else ("港务结业生" if row.has("certificate") else "港务研修生"),"pages":int(port.get("pages",0)),"seals":int(port.get("seals",0))}

static func append(harbor, port: Dictionary, research: Dictionary, person: String, rules: Dictionary, now: int, rows: Array, jobs: Array) -> Dictionary:
	var f:=profile(harbor,port,person,rules)
	if f.is_empty():return f
	var name:=str(f.name)
	var day:=int(harbor._service_day(now))
	var assigned: bool=port.get("fellow_duty","")==person
	var duty: String="release" if assigned else "assign"
	var allowance: String="本港今日已签收见习补贴" if int(port.get("fellow_day",-1))>=day else "当日首份签收附18训练记录、6技能页、2突破章，开船时扣30体力"
	harbor._action(rows,"research/"+duty+"/"+person,("解除值班 · " if assigned else "登记随船见习 · ")+name,allowance+"。两条民用航线分别产生本人署名的交接报告。")
	var detail:="%s · 研修等级%d/60 · 勤务技能%d/6 · %d页/%d章 · 本人签收%d/2"%( [name,f.level,f.skill,f.pages,f.seals,f.assignments.size()] )
	for term: Dictionary in rules.terms:
		if int(f.level)>=int(term.level):continue
		var needed:=harbor._shortage(port,{"building_material":term.building_material,"silver":term.silver}) as String
		if int(harbor.account.state.wallet.get("materials",0))<int(term.records):needed="训练记录不足"
		if int(f.seals)<int(term.seals):needed="还需突破章%d"%(int(term.seals)-int(f.seals))
		harbor._action(rows,"research/term/"+person+"/"+str(int(term.level)),"修毕学期 · %s Lv.%d"%[name,term.level],"%s；%d记录、%d材、%d银、%d章"%[detail,term.records,term.building_material,term.silver,term.seals],needed)
		break
	if int(f.skill)<6:
		var lesson: Dictionary=rules.lessons[int(f.skill)-1]
		var required:=harbor._shortage(port,{"silver":lesson.silver}) as String
		if int(f.pages)<int(lesson.pages):required="技能页不足"
		if int(f.level)<int(lesson.level):required="需研修等级%d"%int(lesson.level)
		harbor._action(rows,"research/lesson/"+person+"/"+str(int(f.skill)+1),"勤务实习 · %s 技能%d"%[name,int(f.skill)+1],"%s；%d页、%d银"%[detail,lesson.pages,lesson.silver],required)
	var material:=int(rules.install[person])
	if bool(f.graduated):
		var badge: String="plain" if f.equipped else "badge"
		harbor._action(rows,"research/"+badge+"/"+person,("收起证章 · " if f.equipped else "佩戴证章 · ")+str(f.title),detail+"。领证时的两份签收单永久随本人收藏。")
	elif int(f.due)>=0:
		var remaining:=maxi(0,int(f.due)-now)
		jobs.append({"title":name+" · 民用证章制作","remaining_seconds":remaining})
		harbor._action(rows,"research/graduate/"+person,"领取证章 · "+str(f.title),detail,"制证还需%d秒"%remaining if remaining>0 else "")
	else:
		var why:=harbor._shortage(port,{"building_material":material,"silver":material*5}) as String
		if f.assignments.size()<2:why="需本人值班并签收灯塔邮件、医疗物资各一趟"
		if int(f.level)<60 or int(f.skill)<6:why="需本人研修等级60、勤务技能6"
		if not research.sr_projects.get(person,{}).get("record",false):why="需先领取112份资料对应的三阶段研修档案"
		harbor._action(rows,"research/certify/"+person,"制作结业证章 · "+str(f.title),"%s。支付%d材、%d银，制作2小时。"%[detail,material,material*5],why)
	return f

static func assigned(account, port: Dictionary) -> String:
	var person:=str(port.get("fellow_duty",""))
	return person if account.state.get("home_v1",{}).get("units",{}).has(person) else ""

static func stipend_due(port: Dictionary, day: int) -> bool:
	return int(port.get("fellow_day",-1))<day

static func check_departure(account,port: Dictionary,day: int,now: int) -> String:
	if assigned(account,port).is_empty() or not stipend_due(port,day):return ""
	return "见习航次需30体力，也可先解除值班" if int(META.new(account).stamina(now).value)<30 else ""

static func dispatch(account,port: Dictionary,voyage: Dictionary,day: int,now: int) -> void:
	var person:=assigned(account,port)
	if person.is_empty() or not ROUTES.has(voyage.id):return
	voyage.fellow=person
	voyage.fellow_day=day
	voyage.stipend=stipend_due(port,day)
	if voyage.stipend:META.new(account).spend_stamina(30,now)

static func receive(account,port: Dictionary,voyage: Dictionary,at: int) -> String:
	var person:=str(voyage.get("fellow",""))
	if person.is_empty() or not account.state.home_v1.units.has(person):return ""
	var row: Dictionary=account.state.home_v1.units[person].get_or_add("civilian_fellowship",{})
	var evidence: Dictionary=row.get_or_add("assignments",{})
	if not evidence.has(voyage.id):evidence[voyage.id]={"manifest":voyage.manifest,"label":ROUTES[voyage.id],"person":person,"at":at}
	if voyage.get("stipend",false) and stipend_due(port,int(voyage.fellow_day)):
		account.state.wallet.materials=int(account.state.wallet.get("materials",0))+18
		port.pages=int(port.get("pages",0))+6
		port.seals=int(port.get("seals",0))+2
		port.fellow_day=voyage.fellow_day
		return " · 本人签收，见习补贴18记录、6页、2章"
	return " · 本人签收已归档"

static func apply(harbor,port: Dictionary,parts: PackedStringArray,now: int,rules: Dictionary) -> String:
	var person:=str(parts[2])
	var row: Dictionary=harbor.account.state.home_v1.units[person].get_or_add("civilian_fellowship",{})
	match parts[1]:
		"assign":
			port.fellow_duty=person
			return "本人将在下一笔民用运单上值班"
		"release":
			port.fellow_duty=""
			return "下一笔民用运单恢复普通排班"
		"term":
			for term: Dictionary in rules.terms:
				if int(term.level)!=int(parts[3]):continue
				harbor._post(port,{"building_material":term.building_material,"silver":term.silver},-1)
				harbor.account.state.wallet.materials=int(harbor.account.state.wallet.materials)-int(term.records)
				port.seals=int(port.get("seals",0))-int(term.seals)
				row.level=int(term.level)
				return "已修毕学期，研修等级%d"%int(row.level)
		"lesson":
			var lesson: Dictionary=rules.lessons[int(parts[3])-2]
			harbor._post(port,{"silver":lesson.silver},-1)
			port.pages=int(port.pages)-int(lesson.pages)
			row.skill=int(parts[3])
			return "已完成勤务实习，本人技能%d"%int(row.skill)
		"certify":
			var material:=int(rules.install[person])
			harbor._post(port,{"building_material":material,"silver":material*5},-1)
			row.due=now+7200
			return "研修结业证章制作中"
		"graduate":
			row.certificate={"id":"harbor-fellow/"+person,"title":rules.certificates[person],"issued_at":now,"evidence":row.assignments.duplicate(true)}
			row.equipped=true
			return "已领得并佩戴个人结业证章 · "+str(rules.certificates[person])
		"plain","badge":
			row.equipped=parts[1]=="badge"
			return "已更新角色收藏卡的佩戴状态"
	return ""
