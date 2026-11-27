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

	var left := c.scene_of("SCENES_choutiyi")
	check("左侧抽屉定义存在", left != null)
	if left == null:
		return
	check("左侧抽屉 node_locs 指向访客记录", left.node_locs.has("SCENES_fkjl"),
		str(left.node_locs))
	check("左侧抽屉仍留手电筒", left.node_items.has("ITEM_shoudiantong"),
		str(left.node_items))

	# 展开左抽屉：应同时长出访客记录节点，但不直接长出时间节点
	g.reveal_scene("SCENES_choutiyi")
	check("展开左侧抽屉长出访客记录节点", g.has("loc", "SCENES_fkjl"), str(g.nodes.keys()))
	check("展开左侧抽屉长出手电筒", g.has("item", "ITEM_shoudiantong"))
	check("展开左侧抽屉不直接产出时间节点",
		not g.nodes.has("time:SCENES_0704") and not g.nodes.has("time:SCENES_0602"),
		str(g.nodes.keys()))

	# 展开访客记录：长出两档时间节点，档案窗才有行
	g.reveal_scene("SCENES_fkjl")
	check("展开访客记录长出 7/4 时间节点", g.nodes.has("time:SCENES_0704"), str(g.nodes.keys()))
	check("展开访客记录长出 6/2 时间节点", g.nodes.has("time:SCENES_0602"), str(g.nodes.keys()))
	check("时间档已知包含 7/4 与 6/2",
		g.timeline_known() == ["SCENES_0602", "SCENES_0704"], str(g.timeline_known()))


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
		scene.debug.dbg_cards().has("loc:SCENES_choutiyi")
		and scene.debug.dbg_cards().has("loc:SCENES_choutier"))

	scene.debug.dbg_activate("loc:SCENES_choutiyi")
	await process_frame
	check("双击左抽屉：访客记录卡出现", scene.debug.dbg_cards().has("loc:SCENES_fkjl"),
		str(scene.debug.dbg_cards().keys()))

	scene.debug.dbg_activate("loc:SCENES_fkjl")
	await process_frame
	check("双击访客记录：两档时刻已知",
		scene.debug.dbg_time_known() == ["SCENES_0602", "SCENES_0704"],
		str(scene.debug.dbg_time_known()))
	check("新时刻点亮档案「新」角标", scene.debug.dbg_archive_new())

	var win: ArchiveWin = scene.debug.dbg_open_archive()
	await process_frame
	check("档案窗打开", win != null and is_instance_valid(win))
	if win == null or not is_instance_valid(win):
		return
	var rows: Array = win.rows_info()
	check("档案初始为空（时刻都在画布上）", rows.is_empty(), str(rows.size()))
	scene.graph.archive_store(scene.graph.key_of("time", "SCENES_0704"))
	scene.graph.archive_store(scene.graph.key_of("time", "SCENES_0602"))
	win.refresh_archive()
	rows = win.rows_info()
	check("收纳后档案两档", rows.size() == 2, str(rows.size()))
	if rows.size() >= 2:
		check("第一行是 7月4日", String(rows[0]["label"]) == "7月4日", str(rows[0]))
		check("第二行是 6月2日", String(rows[1]["label"]) == "6月2日", str(rows[1]))
	scene.graph.take_back(scene.graph.key_of("time", "SCENES_0704"))
	scene.graph.take_back(scene.graph.key_of("time", "SCENES_0602"))
	win.refresh_archive()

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
