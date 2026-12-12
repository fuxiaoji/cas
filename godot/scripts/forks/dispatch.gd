extends RefCounted
## The radio story reacts to who reached the pier first and who is still out.
const SAILOR := "IBS-U-USN-FLETCHER"
const MATE := "IBS-U-USN-MAURY"

static func readout(game, selected: int, plots: bool) -> Array:
	var lead: Dictionary = game.team[selected]
	match game.phase:
		"intro":
			return [SAILOR,"渡口的约定","五条水道，四盏灯。还有一盏呢？\n小时候，外婆说它得由最后一个回家的人来点。","带七人一起回家","两艘船开进河口，两支小队接人。\n灯火耗尽或三分钟涨潮时，行动结束。\n初次游玩可随时委托全队。"]
		"sail":
			return [MATE,"第一幕   /   入汊","听见了吗？桥那头有人拿搪瓷缸敲栏杆。三下，停一拍，又是三下。","护住引航灯","舰队会自动驱散紫色潮灵。等它们聚拢，按「引航光」一起照亮。\n点下方舰队按钮可切到护灯，慢慢恢复灯火。"]
		"landing":
			return [SAILOR,"第二幕   /   搪瓷缸","北桥村四个，南圩田三个。刚好七个座位。莫里，把你的包搁我这儿。","先看看脚下的地","时间已经停住。点「建设」看十处地块，建议在 01 建潮灯塔。\n准备好后点「小队上岸」，或委托全队接手。"]
		"rescue":
			if plots:
				return [lead.id,"岸上工事","先把靠近渡口的路照亮吧。走丢的人总是顺着光回来的。","选有编号的地块","点编号建设、升级或撤回。\n蓝绿色水井能补灯火，风帆仓多送物资。建成组合就有联动科技。\n点「收起地块」回到派遣。"]
			if not game.pending.village and not game.pending.farm:
				return [lead.id,"第二幕   /   回港","都接到了！告诉渡口，给那只搪瓷缸留个靠窗的位置。","护住返港的路","两处都已接完，小队会自动返港。\n点跟随视角看队员过桥，或用引航光照亮回家的路。"]
			var underway := []
			for u in game.units:
				if u.target in game.pending and game.pending[u.target] and (u.path.size() or u.wait): underway.append(u.target)
			if "village" in underway and "farm" in underway:
				return [lead.id,"第二幕   /   桥上","田里的人也听到了。你听，桥那头又敲了三下。","两队都在路上","沿着亮线看小队的位置。圆环走满就会接到人，随后自动返港。\n可以跟随小队，或趁现在建一口回潮井。"]
			if underway and (not game.pending.farm or not game.pending.village):
				return [lead.id,"第二幕   /   回信","我们给渡口回了三下。告诉船上的人，再等一小会儿。","两处都有人接应","另一队已经出发，无需再派人。\n留意灯火，切换到护灯可以慢慢恢复。"]
			if underway:
				var other := "南圩田" if underway[0]=="village" else "北桥村"
				return [lead.id,"第二幕   /   岔路","我走这条路，另一头交给你了。","派一队去"+other,"选另一支小队，点地图上的%s。\n如果两队走到一起，选一队重新点目的地就能改道。"%other]
			if not game.rescued and (not game.pending.village or not game.pending.farm):
				var remaining := "南圩田" if game.pending.farm else "北桥村"
				return [lead.id,"第二幕   /   过桥","第一队接到人了。桥面有点滑，我们慢慢走。","还有人等在"+remaining,"接到人的小队会自动返港。\n确认另一队正前往%s，或委托全队。"%remaining]
			if game.rescued:
				var first := 0 if game.units[0].saved else 1
				var next := "南圩田" if game.rescued==4 else "北桥村"
				return [game.team[first].id,"第二幕   /   等一等","刚上船的小姑娘把缸递给我。她说，%s还有人，别让他们以为船走了。"%next,"还差 %d 人"%(7-game.rescued),"点下方队名，再点%s。接到人会自动返港。\n两队都在路上时，可关注灯火或切到跟随视角。"%next]
			return [lead.id,"第二幕   /   分头走","这边路还通。到了桥上记得回头看，船灯一直在我们身后。","各去一处接人","点下方 1 队，再点北桥村。\n点 2 队，再点南圩田。\n队员沿路行进，接到人会自己回来。途中点别处可改道。"]
		"home":
			return [MATE,"第三幕   /   回声","一个，两个……七个。咦？那个一直敲杯子的孩子，怎么安静了？","送他们过最后一道弯","七个人都在船上了。还要守到出海口。\n引航光能恢复 8 点灯火，留意下一次亮起的时机。"]
		"won":
			return [SAILOR,"尾声   /   第五盏灯","她把小灯放进了搪瓷缸，举得高高的。\n原来第五盏灯，一直在船上。","全员归航   ·   七人平安","%s 和 %s 各获得一枚归航印。\n印记只记录本章经历。打开行动回顾，看看是谁先把人接回来的。"%[game.team[0].name,game.team[1].name]]
	return [MATE,"潮水合拢","杯子还在响。记住这个节拍。下一趟，我们早点来。","行动中断   ·   已接回 %d 人"%game.rescued,"灯火耗尽或涨潮都会让行动中断。\n试试在渡口建灯塔，一支队伍去村里，另一支去田里。也可以委托全队。"]

static func recap(app, layer: Control, data: Dictionary, lookup: Dictionary, close: Callable) -> void:
	const Kit = preload("res://scripts/harbor/harbor_kit.gd")
	var last: Dictionary = data.last
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	app.panel(layer,0,0,1600,900,Color("071f29da"))
	app.panel(layer,157,83,1286,732,Kit.MILK)
	app.panel(layer,157,83,1286,107,Kit.DEPTH)
	app.label(layer,"五汊洲    /    行动回顾",198,102,660,65,34,Kit.FOAM).add_theme_font_override("font",Kit.face())
	Kit.style(app.button(layer,"返回",1248,106,151,60,close),"sea",22)
	app.label(layer,"全员归航" if last.won else "等下一次潮汐",207,211,465,78,42,Kit.SEA)
	app.label(layer,"用时 %.1f 秒     接回 %d 人\n消弭 %d 只潮灵     灯火 %d"%[last.ticks*.1,last.saved,last.cleared,last.light],209,302,478,94,24,Kit.INK)
	for i in 2:
		var id: String = last.ids[i]
		if not lookup.has(id): continue
		var row: Dictionary = lookup[id]
		var marks := int(data.marks.get(id,0))
		var title := "引航员" if marks>=5 else ("守灯人" if marks>=3 else ("同行者" if marks else "初航"))
		var y := 415+i*116
		app.panel(layer,208,y,462,105,Color("e6e5d5"))
		app.picture(layer,row.portrait,211,y,84,105,true)
		app.label(layer,"%s   ·   %s"%[row.name,title],310,y+3,355,48,23,Kit.INK)
		var unit: Dictionary = last.get("results",[{},{}])[i]
		app.label(layer,"接回 %d 人   消弭 %d   印记 %d%s"%[unit.get("saved",0),unit.get("cleared",0),marks,"（本次+1）" if last.won else ""],310,y+50,355,48,19,Kit.SEA)
	app.label(layer,"归航 %d 次    最快 %s\n称号随 1、3、5 枚归航印更新。"%[data.wins,"%.1f 秒"%(data.best*.1) if data.best else "暂无"],209,682,470,98,21,Kit.PENCIL)
	var scroll := ScrollContainer.new()
	app.place(scroll,layer,710,228,684,545)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for line in last.log:
		var row := Kit.label(line,21,Kit.INK)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size.y = 47
		list.add_child(row)
