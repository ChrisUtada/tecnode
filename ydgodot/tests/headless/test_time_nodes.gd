extends "res://tests/headless/_test_base.gd"
## 时间不做画布卡片：时间节点是数据锚点（timeline_known / 登场门控依赖它），
## 但画布上一律不建卡；时刻只在档案窗的清单里出现，单击一行 = 切档。

func _initialize() -> void:
	print("=== 时间节点 = 档案目录 ===")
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

	## 尝试建卡：一律不建（数据节点仍在 graph.nodes 里）。
	scene.debug.dbg_spawn_card("time:SCENES_0602")
	scene.debug.dbg_spawn_card("time:SCENES_0704")
	await process_frame
	check("时刻不建画布卡", scene.debug.dbg_card("time:SCENES_0602") == null
		and scene.debug.dbg_card("time:SCENES_0704") == null)
	check("数据节点仍在图上", g.nodes.has("time:SCENES_0602") and g.nodes.has("time:SCENES_0704"))

	## 新标：给 7/4 挂未读，档案行内应显示「新」。
	g.mark_fresh("time:SCENES_0704")
	g.mark_fresh("time:SCENES_0602")
	scene.narrative._refresh_archive_badge()
	check("未读时刻点亮档案图标角标", scene.debug.dbg_archive_new())
	check("角标节点与状态同步", scene._archive_badge != null and scene._archive_badge.visible)

	var win: ArchiveWin = scene.debug.dbg_open_archive()
	await process_frame
	check("档案窗打开", win != null and is_instance_valid(win))
	if win == null or not is_instance_valid(win):
		_finish()
		return
	## 已解锁的时刻自动列在档案里，不再需要「收进档案」这个动作。
	var rows: Array = win.rows_info()
	check("已解锁时刻自动入档", rows.size() == 2, str(rows.size()))
	check("按日期倒序（7/4 在上）", rows.size() == 2
		and String(rows[0]["id"]) == "SCENES_0704"
		and String(rows[1]["id"]) == "SCENES_0602", str(rows))
	check("档案行不是按钮", rows.size() == 2 and not (scene.get_node_or_null("desk/archive_win/rows") is Button))
	check("未读时刻行内有「新」标", rows.size() == 2 and bool(rows[0]["unread"]) and bool(rows[1]["unread"]), str(rows))

	## 单击一行 = 切到那一天，与页签同一口径（只翻页，不弹放映卡）。
	check("点档案行切档", win.press_time("SCENES_0704"))
	await process_frame
	await process_frame
	check("切到 7/4", g.time == "SCENES_0704", g.time)
	check("切档不弹放映卡", scene.get_node_or_null("desk/mem_card") == null)
	## 接触即清：切过去的那一天「新」标熄灭，另一天不动。
	rows = win.rows_info()
	check("点过后该档「新」标熄灭", rows.size() == 2 and not bool(rows[0]["unread"]), str(rows))
	check("没点的另一档「新」标还在", rows.size() == 2 and bool(rows[1]["unread"]), str(rows))

	## 页签同步：切到的那天自动开一个页签。
	var strip = scene.get_node_or_null("desk/case_win/bar/time_tabs/tabs")
	check("切档后页签重开", strip != null and strip.get_node_or_null("tab_SCENES_0704") != null)

	## 图标角标与行内「新」同源：还有未读的日子就一直亮，全读过才灭。
	check("还有未读时刻，图标角标仍亮", scene.debug.dbg_archive_new(),
		str(scene.debug.dbg_archive_new()))
	check("打开档案窗不清角标", scene.debug.dbg_archive_new())
	check("点掉最后未读的档", win.press_time("SCENES_0602"))
	await process_frame
	check("全部读过角标熄灭", not scene.debug.dbg_archive_new(),
		str(scene.debug.dbg_archive_new()))
	check("角标节点同步熄灭", scene._archive_badge != null and not scene._archive_badge.visible)

	## 档案不再接「收纳」：stored 里没有时刻，也不该有 ARCHIVE 残留。
	check("时刻不进 stored", not g.stored.has("time:SCENES_0704") and not g.stored.has("time:SCENES_0602"))

	## 人物「事件解锁后现身」：给 0602 的朱穗回忆动态挂 after=SCENES_garden，
	## 未展开花园时她在 0602 档不现身，展开后现身；0704 档那条无 after 不受影响。
	## 测完还原 after，避免污染同进程后续断言。
	var mem_zs_0602: MemoryDef = null
	for m in scene.case_def.memories:
		if m.id == "MEM_0602_zs":
			mem_zs_0602 = m
			break
	check("找到 0602 朱穗回忆", mem_zs_0602 != null)
	if mem_zs_0602 != null:
		var zkey: String = g.key_of("char", "CHARS_zs")
		g.add_node("char", "CHARS_zs")
		g.meet_char_at("CHARS_zs", "SCENES_0704")   # debut 已达成，排除登场门槛干扰
		g.explored.erase("SCENES_garden")
		mem_zs_0602.after = "SCENES_garden"
		scene.debug.dbg_set_time("SCENES_0602")
		await process_frame
		check("after 未满足：朱穗在 0602 不现身", not g.visible_node(g.node(zkey)),
			str(g.visible_node(g.node(zkey))))
		check("after 未满足：0704 的朱穗回忆（无 after）仍解锁",
			g.char_revealed_at("CHARS_zs", "SCENES_0704"))
		g.explored["SCENES_garden"] = true
		check("展开花园后：朱穗在 0602 现身", g.visible_node(g.node(zkey)),
			str(g.visible_node(g.node(zkey))))
		mem_zs_0602.after = ""
		scene.debug.dbg_set_time("present")
		await process_frame
	_finish()
