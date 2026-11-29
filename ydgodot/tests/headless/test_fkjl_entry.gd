extends "res://tests/headless/_test_base.gd"
## 访客记录入口回归：左侧抽屉 → 访客记录 → 时间节点 → 档案窗 7/4 行。
## 修复前 fkjl 是不可达孤岛：其入边只在 0602/0704 上，而这两个时刻又只能由 fkjl 展开产出。

func _initialize() -> void:
	print("=== 访客记录入口：左侧抽屉 ===")
	var c := CaseLoader.new(CaseCatalog.path_of("A001"))
	check("案件数据装载", c.load_case(), c.load_error)
	if c.case_def == null:
		_finish()
		return
	_test_data(c)
	await _test_desktop()
	_finish()


func _test_data(c: CaseLoader) -> void:
	var g := GraphState.new(c)
	check("开局画布为空（只有调试/起始卡另建）", g.nodes.is_empty(), str(g.nodes.keys()))

	var left := c.item_of("ITEMS_choutiyi")
	check("左侧抽屉定义存在", left != null)
	if left == null:
		return
	check("左侧抽屉 nodeItems 指向访客记录（物）", left.node_items.has("ITEMS_fkjl"),
		str(left.node_items))
	check("左侧抽屉仍留手电筒", left.node_items.has("ITEM_shoudiantong"),
		str(left.node_items))

	# 展开左抽屉：应同时长出访客记录节点，但不直接长出时间节点
	g.reveal_container("item", "ITEMS_choutiyi")
	check("展开左侧抽屉长出访客记录物品", g.has("item", "ITEMS_fkjl"), str(g.nodes.keys()))
	check("展开左侧抽屉长出手电筒", g.has("item", "ITEM_shoudiantong"))
	check("展开左侧抽屉不直接产出时间节点",
		not g.nodes.has("time:SCENES_0704") and not g.nodes.has("time:SCENES_0602"),
		str(g.nodes.keys()))

	# 展开访客记录（容器物品）：长出两档时间节点，档案窗才有行
	g.reveal_container("item", "ITEMS_fkjl")
	check("展开访客记录长出 7/4 时间节点", g.nodes.has("time:SCENES_0704"), str(g.nodes.keys()))
	check("展开访客记录长出 6/2 时间节点", g.nodes.has("time:SCENES_0602"), str(g.nodes.keys()))
	check("时间档已知包含 7/4 与 6/2",
		g.timeline_known() == ["SCENES_0602", "SCENES_0704"], str(g.timeline_known()))
	## 数据层：文本提及只记不建卡，且属于玩家知识（读档 / 撤销都不丢）。
	check("展开访客记录记下两人提及",
		g.mentioned.has("CHARS_zs") and g.mentioned.has("NPC_FB"), str(g.mentioned))
	check("展开访客记录不建人物卡",
		not g.nodes.has("char:CHARS_zs") and not g.nodes.has("char:NPC_FB"), str(g.nodes.keys()))
	var sav := SaveSystem.new(g, "A001")
	var snap: Dictionary = sav.snapshot()
	check("快照写入纸面提及", (snap.get("mentioned", {}) as Dictionary).has("NPC_FB"),
		str(snap.get("mentioned", {})))
	g.mentioned.clear()
	check("读档恢复纸面提及", sav.restore(snap) and g.mentioned.has("NPC_FB"), str(g.mentioned))
	g.mentioned.clear()
	check("撤销不清纸面提及", sav.restore(snap, true) and g.mentioned.has("NPC_FB"), str(g.mentioned))


func _test_desktop() -> void:
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	# 玩家路径的 UI 等价：抽屉通过 choice 上画布；这里用调试钩子摆出并双击展开。
	scene.debug.dbg_ensure("item", "ITEM_chouti")
	scene.debug.dbg_activate("item:ITEM_chouti")
	await process_frame
	check("抽屉 choice 带出左右两个抽屉场景",
		scene.debug.dbg_cards().has("item:ITEMS_choutiyi")
		and scene.debug.dbg_cards().has("item:ITEMS_choutier"))

	scene.debug.dbg_activate("item:ITEMS_choutiyi")
	await process_frame
	check("双击左抽屉：访客记录物品卡出现", scene.debug.dbg_cards().has("item:ITEMS_fkjl"),
		str(scene.debug.dbg_cards().keys()))

	## 访客记录现在是容器物品（双击 = 展开容器），类型显示「物品」而非「场景」。
	## 它在抽屉展开时已被标记 explored，所以这里不会再弹一次叙事卡。
	scene.debug.dbg_activate("item:ITEMS_fkjl")
	await process_frame
	check("双击访客记录：两档时刻已知",
		scene.debug.dbg_time_known() == ["SCENES_0602", "SCENES_0704"],
		str(scene.debug.dbg_time_known()))
	## 类型 = 物品（不再是场景），且能收进「物品」窗 / 从清单取回。
	check("访客记录是物品类型", scene.graph.node("item:ITEMS_fkjl").kind == "item",
		scene.graph.node("item:ITEMS_fkjl").kind)
	check("访客记录可收进物品窗", scene.graph.can_bag("item:ITEMS_fkjl"))
	check("访客记录能收回再取回", scene.graph.bag_store("item:ITEMS_fkjl")
		and scene.graph.take_back("item:ITEMS_fkjl")
		and not scene.graph.stored.has("item:ITEMS_fkjl"))
	## 时刻的「新」标只在档案行内，打开档案窗不清。
	check("新时刻带「新」标",
		scene.graph.has_unread(scene.graph.key_of("time", "SCENES_0704")),
		str(scene.graph.has_unread(scene.graph.key_of("time", "SCENES_0704"))))
	check("新时刻点亮档案「新」角标", scene.debug.dbg_archive_new())

	## 7/5（现在档）的访客记录提到朱穗 / 傅柏，但两人 debut 分别是 7/4 / 6/2：
	## 不建画布卡，只进「人物记录」（名册 + 档案卡）。
	check("访客记录记下朱穗的纸面提及",
		String(scene.graph.mention_source("CHARS_zs")) == "ITEMS_fkjl",
		scene.graph.mention_source("CHARS_zs"))
	check("访客记录记下傅柏的纸面提及",
		String(scene.graph.mention_source("NPC_FB")) == "ITEMS_fkjl",
		scene.graph.mention_source("NPC_FB"))
	check("两人仍属仅见于记录",
		scene.graph.mentioned_only("CHARS_zs") and scene.graph.mentioned_only("NPC_FB"))
	check("7/5 不建朱穗卡", not scene.debug.dbg_cards().has("char:CHARS_zs"),
		str(scene.debug.dbg_cards().keys()))
	check("7/5 不建傅柏卡", not scene.debug.dbg_cards().has("char:NPC_FB"),
		str(scene.debug.dbg_cards().keys()))
	check("提及的人进名册",
		scene.graph.met_char_ids().has("CHARS_zs") and scene.graph.met_char_ids().has("NPC_FB"),
		str(scene.graph.met_char_ids()))
	## 有新人进列表 ⇒ 人物 app 图标挂「新」（此时名册窗尚未打开）。
	check("新人进列表点亮人物图标", scene.graph.person_badge_new
		and scene.debug.dbg_badge_text("people") == "新", scene.debug.dbg_badge_text("people"))
	var pw: PeopleWin = scene.debug.dbg_open_people()
	await process_frame
	check("名册标两人仅见于记录",
		pw != null and pw.row_state("CHARS_zs") == "仅见于记录"
		and pw.row_state("NPC_FB") == "仅见于记录",
		pw.row_state("NPC_FB") if pw != null else "null")
	## 首次进名册挂「新」；点开档案卡即清除。
	check("纸面提及的人进名册带新角标",
		scene.graph.person_is_unread("CHARS_zs") and pw != null and pw.row_unread("CHARS_zs"))
	## 打开名册窗清图标「新」，但行尾角标不动（各自点开档案卡才清）。
	check("打开名册清图标新角标", not scene.graph.person_badge_new
		and scene.debug.dbg_badge_text("people") == "")
	check("开窗不清行尾角标", pw != null and pw.row_unread("CHARS_zs"))
	scene.debug.dbg_people_row("NPC_FB")
	await process_frame
	var pcard := scene.debug.dbg_person_card() as PersonCard
	check("仅提及的人也能开档案卡", pcard != null and scene.debug.dbg_person_id() == "NPC_FB")
	check("点开档案卡后该行新角标消失",
		not scene.graph.person_is_unread("NPC_FB") and pw != null and not pw.row_unread("NPC_FB"))
	var pp: Dictionary = scene.debug.dbg_person_payload("NPC_FB")
	check("档案卡状态：仅见于记录", String(pp.get("state", "")) == "仅见于记录", str(pp))
	check("档案卡首次记录指向访客记录",
		(pp.get("meta_lines", []) as Array).has("首次记录 · 访客记录"), str(pp.get("meta_lines", [])))
	check("档案卡无动作按钮", String(pp.get("action", "")) == "", str(pp))
	check("档案卡未建 card_action 节点",
		pcard != null and pcard.find_child("card_action", true, false) == null)
	check("档案卡摘要同步 state", pcard != null and pcard.state_text() == "状态 · 仅见于记录",
		pcard.state_text() if pcard != null else "null")
	check("仅提及的人不上画布", not scene.debug.dbg_cards().has("char:NPC_FB"),
		str(scene.debug.dbg_cards().keys()))

	var win: ArchiveWin = scene.debug.dbg_open_archive()
	await process_frame
	check("档案窗打开", win != null and is_instance_valid(win))
	if win == null or not is_instance_valid(win):
		return
	var rows: Array = win.rows_info()
	## 时刻发现即入档，不再需要「收进档案」这个动作。
	check("档案直接列出两档", rows.size() == 2, str(rows.size()))
	if rows.size() >= 2:
		check("第一行是 7月4日", String(rows[0]["label"]) == "7月4日", str(rows[0]))
		check("第二行是 6月2日", String(rows[1]["label"]) == "6月2日", str(rows[1]))
		check("两档行内都带「新」标", bool(rows[0]["unread"]) and bool(rows[1]["unread"]), str(rows))
	## 单击 6/2 行 = 切档 + 清那一天的「新」标。
	check("点档案行切到 6/2", win.press_time("SCENES_0602"))
	await process_frame
	await process_frame
	check("切到 6/2", scene.graph.time == "SCENES_0602", scene.graph.time)
	## 6/2 是傅柏的 debut：从「仅见于记录」升级为「已结识」，名册和已开的档案卡同步。
	check("6/2 后傅柏不再仅见于记录", not scene.graph.mentioned_only("NPC_FB"))
	check("6/2 后名册改状态词", pw.row_state("NPC_FB") != "仅见于记录", pw.row_state("NPC_FB"))
	check("6/2 后档案卡摘要更新",
		pcard == null or pcard.state_text() != "状态 · 仅见于记录",
		pcard.state_text() if pcard != null else "null")
	check("6/2 傅柏卡才上画布", scene.debug.dbg_cards().has("char:NPC_FB"),
		str(scene.debug.dbg_cards().keys()))
	rows = win.rows_info()
	check("点过的档「新」熄灭", rows.size() == 2 and not bool(rows[1]["unread"]), str(rows))
	check("回到现在档继续后续断言", scene.debug.dbg_set_time("present"))

	# S6：切到 7/4 放映卡时镜头对焦到发生地点（花园），对齐 Web applyTimeNow。
	scene.debug.dbg_set_time("SCENES_0704")
	await process_frame
	var garden: NodeCard = scene.debug.dbg_cards().get("loc:SCENES_garden", null)
	check("花园卡在画布上", garden != null)
	if garden != null:
		var k: float = scene.debug.dbg_view_k()
		var expect: Vector2 = scene.debug.dbg_stage_size() * 0.5 - garden.visual_center() * k
		check("切 7/4 镜头对焦到花园", (scene.debug.dbg_view_pos() - expect).length() < 1.0,
			"实际=%s 期望=%s" % [str(scene.debug.dbg_view_pos()), str(expect)])
