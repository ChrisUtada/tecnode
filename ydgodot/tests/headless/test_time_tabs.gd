extends "res://tests/headless/_test_base.gd"
## 主窗时刻标签栏验证：切换逻辑 + 自绘页签 + 关闭后可从档案重开。
## 关键不变量：case_win/body/stage 路径不变。

func _initialize() -> void:
	print("=== 主窗时刻标签栏 ===")
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var stage: Control = scene.get_node_or_null("desk/case_win/body/stage") as Control
	check("stage 仍在 case_win/body/stage", stage != null)
	check("stage 父级是 body", stage != null and stage.get_parent().name == "body")
	var bar: Control = scene.get_node_or_null("desk/case_win/bar") as Control
	var tabs: TimeTabs = scene.get_node_or_null("desk/case_win/bar/time_tabs") as TimeTabs
	check("标签栏挂在 bar 内", tabs != null and tabs.get_parent() == bar)
	if tabs == null:
		_finish()
		return
	check("交互已开放", tabs.interactive)

	# 开局单标签 → 原样式
	var strip: HBoxContainer = tabs.get_node_or_null("tabs") as HBoxContainer
	var title0 := bar.get_node_or_null("win_title") as Label
	check("开局只有一个标签", tabs.tab_count() == 1)
	check("单标签时标签条隐藏", not tabs.is_strip_visible())
	check("单标签时原标题可见", title0 != null and title0.visible)

	## 只探索过、没打开过的时刻不该冒出页签（旧版取 timeline_known 会全列）。
	scene.graph.explored["SCENES_0705"] = true
	scene.graph.add_node("time", "SCENES_0705")
	tabs.rebuild()
	check("探索未打开不冒页签", tabs.tab_count() == 1, str(tabs.tab_count()))

	# 打开两个时刻 → 标签条显示，页签是自绘 TimeTab（不是嵌套 Button）
	_make_known(scene, "SCENES_0704", tabs)
	_make_known(scene, "SCENES_0602", tabs)
	await process_frame
	check("三标签时标签条显示", tabs.is_strip_visible(), str(tabs.tab_count()))
	check("三标签时原标题隐藏", title0 == null or not title0.visible)
	check("页签是 TimeTab 自绘", strip.get_child(0) is TimeTab)
	var t704: TimeTab = strip.get_node_or_null("tab_SCENES_0704") as TimeTab
	check("有 7月4日 页签", t704 != null)
	check("页签标题正确", t704 != null and t704.label_text == scene.case_def.time_label_of("SCENES_0704"),
		t704.label_text if t704 != null else "null")

	# 点击页签 → 切时刻 + 选中态
	t704.pressed.emit()
	await process_frame
	await process_frame
	check("点页签切到 7月4日", scene.graph.time == "SCENES_0704", scene.graph.time)
	## 点页签只是「翻页」，不该再糊一张记忆窗盖住画布（首次进档由剧情负责）。
	check("点页签不弹记忆窗", scene.get_node_or_null("desk/mem_card") == null)
	t704 = strip.get_node_or_null("tab_SCENES_0704") as TimeTab
	check("切时刻后选中态同步", t704 != null and t704.selected)

	# 关闭当前页签 → 回「现在」，页签消失
	t704.close_pressed.emit()
	await process_frame
	await process_frame
	check("关闭当前页签回现在", scene.graph.time == GraphState.PRESENT_TIME, scene.graph.time)
	check("关闭后页签消失", tabs.tab_count() == 2, str(tabs.tab_count()))
	check("关闭的页签不存在", strip.get_node_or_null("tab_SCENES_0704") == null)

	# 关掉的页签只是「视图状态」：再回到该档（画布节点 / 剧情 / 档案取出后双击）就会重开
	scene.debug.dbg_set_time("SCENES_0704")
	await process_frame
	await process_frame
	check("重回该档切到 7月4日", scene.graph.time == "SCENES_0704", scene.graph.time)
	check("重回后页签重开", strip.get_node_or_null("tab_SCENES_0704") != null)
	var reopened := strip.get_node_or_null("tab_SCENES_0704") as TimeTab
	check("重开页签选中态", reopened != null and reopened.selected)

	## 双击画布上的时间卡 = 翻页，与页签同一口径：只切档，不弹放映卡。
	scene.debug.dbg_activate("time:SCENES_0602")
	await process_frame
	check("双击时间卡切到 6/2", scene.graph.time == "SCENES_0602", scene.graph.time)
	check("双击时间卡不弹放映卡", scene.get_node_or_null("desk/mem_card") == null)
	_finish()


func _make_known(scene: Control, tid: String, tabs: TimeTabs) -> void:
	scene.graph.explored[tid] = true
	scene.graph.add_node("time", tid)
	tabs.open_tab(tid)
