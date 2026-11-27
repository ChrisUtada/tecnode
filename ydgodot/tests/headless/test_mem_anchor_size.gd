extends "res://tests/headless/_test_base.gd"
## 记忆卡重锚兜底不压缩卡高：节点移动后四方位塞不下时，卡保持完整内容高度，
## 允许盖住节点，但正文不溢出框外（修复前会 set_inner_height 压高导致文字溢出）。

func _initialize() -> void:
	print("=== 记忆卡重锚不压缩高度 ===")
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.debug.dbg_expand("SCENES_garden")
	await process_frame
	await create_timer(0.5).timeout

	# 打开真实的 7月4日 记忆卡（内容多，fit 后卡片较高）
	scene.narrative._open_time_card("SCENES_0704")
	await process_frame
	await process_frame
	await create_timer(0.5).timeout
	var m: MemCard = scene.debug.dbg_mem_card()
	check("记忆卡存在", m != null)
	if m == null:
		_finish()
		return
	var full_h: float = m.size.y
	check("记忆卡已按内容撑高", full_h > 300.0, str(full_h))
	check("记忆卡有足够行", (m.get_node_or_null("body/content/mem_lines") as VBoxContainer).get_child_count() >= 8)

	# 强制走「四方位塞不下」兜底：把锚点节点 key 指向一张可见卡，
	# 并反复重锚（模拟节点移动触发的重锚），验证卡高始终不被压缩。
	var anchor_key: String = "loc:SCENES_garden"
	for i in range(6):
		scene.narrative._anchor_card_to(m, anchor_key)
		await process_frame
		check("重锚%d后卡高未压缩" % i, is_equal_approx(m.size.y, full_h),
			"%f -> %f" % [full_h, m.size.y])

	# 收尾：末行底部仍在窗口内（内容不溢出）
	var lb: VBoxContainer = m.get_node_or_null("body/content/mem_lines") as VBoxContainer
	var last: Control = lb.get_child(lb.get_child_count() - 1) as Control
	check("末行底部在卡内（无溢出）", last.position.y + last.size.y <= m.size.y,
		"bottom=%f card_h=%f" % [last.position.y + last.size.y, m.size.y])
	_finish()
