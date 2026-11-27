extends "res://tests/headless/_test_base.gd"
## TidyFeel 手感回归：复刻 TidyUp 2000 的倾斜 / 挤压 / 轻震数学与卡片接线。
## 只验证物理层，不碰玩法语义；坐标与 scale 的既有断言由 test_ui.gd 覆盖。

func _initialize() -> void:
	print("=== TidyFeel 拖拽手感内核 ===")
	_test_math()
	await _test_card()
	_finish()


func _test_math() -> void:
	check("同名类可实例化", TidyFeel.new() != null)
	# 静止速度不倾斜
	check("静止不倾斜", is_equal_approx(TidyFeel.tilt_for_velocity(Vector2.ZERO), 0.0))
	# 右移轻微顺时针，左移逆时针，且不超过上限
	var right := TidyFeel.tilt_for_velocity(Vector2(10, 0))
	var left := TidyFeel.tilt_for_velocity(Vector2(-10, 0))
	check("右移倾斜为正", right > 0.0, str(right))
	check("左移倾斜为负", left < 0.0, str(left))
	check("倾斜关于原点对称", absf(right + left) < 0.0001, str(right) + " / " + str(left))
	check("倾斜不超上限", absf(right) <= TidyFeel.ANGLE_MAX + 0.0001, str(right))
	# 挤压：中段 y 压缩、x 微张，首尾回到 1
	var peak: Vector2 = TidyFeel.squash_at(0.5)
	check("挤压中段 y 收缩", peak.y < 1.0, str(peak))
	check("挤压中段 x 微张", peak.x > 1.0, str(peak))
	check("挤压首尾回正",
		TidyFeel.squash_at(0.0).is_equal_approx(Vector2.ONE)
		and TidyFeel.squash_at(1.0).is_equal_approx(Vector2.ONE))
	# 轻震：从最大衰减到 0
	check("轻震首帧最大", is_equal_approx(TidyFeel.shake_at(0.0), TidyFeel.SHAKE_AMOUNT))
	check("轻震末帧归零", is_equal_approx(TidyFeel.shake_at(1.0), 0.0))
	# 弹簧一步积分朝目标收敛
	var s0: Array = TidyFeel.spring_step(0.0, 0.0, 1.0, 120.0, 14.0, 1.0 / 60.0)
	check("弹簧向目标推进", float(s0[0]) > 0.0 and float(s0[0]) < 1.0, str(s0))
	TidyFeel.play_sfx(TidyFeel.SFX_LAND)
	check("音效接口存在且静默", true)


func _test_card() -> void:
	var c := CaseLoader.new(CaseCatalog.path_of("A001"))
	check("案件数据装载", c.load_case(), c.load_error)
	if c.case_def == null:
		return
	var g := GraphState.new(c)
	g.reveal_scene("SCENES_garden")
	var key := "loc:SCENES_garden"
	var n := g.node(key)
	if n.is_empty():
		check("前提：场景节点存在", false)
		return
	var card := NodeCard.new()
	card.setup(key, "loc", n, 160.0, 56.0)
	root.add_child(card)

	# 镜像倾斜：只改 rotation，不碰 position / scale
	card.position = Vector2(100, 100)
	var before_pos := card.position
	var before_scale := card.scale
	card.mirror_tilt(Vector2(20, 0))
	check("镜像倾斜已应用", absf(card.rotation) > 0.0, str(card.rotation))
	check("镜像倾斜不移动卡片", card.position.is_equal_approx(before_pos), str(card.position))
	check("镜像倾斜不改缩放", card.scale.is_equal_approx(before_scale), str(card.scale))

	# 落定反馈：触发挤压补间（首帧把 scale.y 压下去）
	card.play_land_feedback()
	await process_frame
	check("落定挤压已触发", card.scale.y < 1.0, str(card.scale))
	check("落定不移动卡片", card.position.is_equal_approx(before_pos), str(card.position))

	# 收尾：角度与缩放都回正
	await create_timer(0.6).timeout
	check("落定后角度归零", is_equal_approx(card.rotation, 0.0), str(card.rotation))
	check("落定后缩放归正", card.scale.is_equal_approx(Vector2.ONE), str(card.scale))
	card.queue_free()
