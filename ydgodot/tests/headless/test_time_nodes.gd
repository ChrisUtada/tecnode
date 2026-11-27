extends "res://tests/headless/_test_base.gd"
## 时间场景节点化：时刻以「时」字牌卡片上画布，与普通节点同规则（可拖、参与布局），
## 双击 = 展开那一刻。关键不变量：任何时刻都可见（always_visible），不被折叠容器藏掉。

func _initialize() -> void:
	print("=== 时间场景节点化 ===")
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var g: GraphState = scene.graph
	g.explored["SCENES_0602"] = true
	g.explored["SCENES_0704"] = true
	var n602 := g.add_node("time", "SCENES_0602")
	var n704 := g.add_node("time", "SCENES_0704")
	check("时间节点带 always_visible", n602.always_visible and n704.always_visible)

	scene.canvas._spawn_card("time:SCENES_0602")
	scene.canvas._spawn_card("time:SCENES_0704")
	await process_frame

	var c602: NodeCard = scene._cards.get("time:SCENES_0602", null)
	var c704: NodeCard = scene._cards.get("time:SCENES_0704", null)
	check("时刻建出了卡片", c602 != null and c704 != null)
	if c602 == null or c704 == null:
		_finish()
		return
	check("卡片类型是 time", c602.node_data.kind == "time")
	check("卡面标题是日期", c602.node_data.label == scene.case_def.time_label_of("SCENES_0602"),
		c602.node_data.label)
	check("时刻卡在画布上可见", c602.visible)

	## 与普通容器同规则：参与布局、被排出各自的坐标（不是叠在同一个点）。
	scene.canvas._layout_force(true, true)
	await process_frame
	check("布局后仍在画布上", c602.visible and c704.visible)
	check("两张时刻卡分处不同位置", c602.position != c704.position,
		"%s vs %s" % [c602.position, c704.position])

	## 时刻卡只是「现在」档的入口：进到回忆里就不显示（页签已经标着当前是哪一档）。
	g.time = "SCENES_0602"
	scene.card_ui._apply_hidden()
	check("回忆档里不显示时刻卡", not c602.visible and not c704.visible)
	g.time = GraphState.PRESENT_TIME
	scene.card_ui._apply_hidden()
	check("回到现在档时刻卡重新出现", c704.visible)

	## 折叠容器也不该连带藏掉它（现在档）。
	g.collapsed["SCENES_0602"] = true
	scene.card_ui._apply_hidden()
	check("容器折叠后时刻卡仍可见", c704.visible)
	g.collapsed.erase("SCENES_0602")

	## 档案 = 时刻的收纳处（与物品 / 证据同一套语义）：收进去离开画布，取出回到画布。
	check("收进档案", g.archive_store("time:SCENES_0704"))
	scene.card_ui._apply_hidden()
	check("收纳后时刻卡离开画布", not c704.visible)
	check("非时刻节点不能进档案", not g.archive_store("loc:SCENES_garden"))
	var win: ArchiveWin = scene.debug.dbg_open_archive()
	await process_frame
	check("档案清单列出该档", win != null and win.items().has("SCENES_0704"))
	if win != null:
		win.press_time("SCENES_0704")
	await process_frame
	await process_frame
	check("取出后回到画布", c704.visible and not g.stored.has("time:SCENES_0704"))

	## 双击 = 展开那一刻（切档）。页签是「翻页」不弹卡，节点是「打开」。
	c704.activated.emit("time:SCENES_0704")
	await process_frame
	await process_frame
	check("双击时刻卡切到该档", g.time == "SCENES_0704", g.time)
	_finish()
