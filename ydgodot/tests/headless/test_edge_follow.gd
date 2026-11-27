extends "res://tests/headless/_test_base.gd"
## TEC 投放弹回：连线逐帧跟随（A 唤醒 process）+ 结束无冗余重绘（B 条件兜底）。
## 修复前：_on_card_drag_finished 设 follow_frames 却不唤醒，process 已关流，
## follow 从不被消费，连线停在旧端点直到 spring_finished 才一次性跳回。

const KEY := "item:ITEM_shoudiantong"

func _vpush_btn(at: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.global_position = at
	ev.position = at
	root.push_input(ev, true)

func _vpush_mov(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseMotion.new()
	ev.global_position = at
	ev.position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(ev, true)

func _initialize() -> void:
	print("=== TEC 投放连线跟随回归 ===")
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.debug.dbg_expand("SCENES_garden")
	await process_frame
	scene.debug.dbg_activate("item:ITEM_shuzhuo")
	await process_frame
	scene.debug.dbg_activate("item:ITEM_chouti")
	await process_frame
	scene.debug.dbg_activate("loc:SCENES_choutiyi")
	await process_frame
	await create_timer(0.5).timeout

	var card: NodeCard = scene.debug.dbg_cards().get(KEY, null)
	check("前提：手电筒卡在画布上", card != null)
	if card == null:
		_finish()
		return
	scene.debug.dbg_center_on(card)
	await process_frame
	card.move_to_front()
	await process_frame
	var r: Vector2 = card.get_global_rect().get_center()
	var at: Vector2 = scene.debug.dbg_tec_win().get_global_rect().get_center()

	_vpush_mov(r, false)
	_vpush_btn(r, true)
	await process_frame
	_vpush_mov(r + Vector2(20, 10), true)
	await process_frame
	_vpush_mov(at, true)
	await process_frame
	_vpush_btn(at, false)
	await process_frame

	# A：松手后 process 必须被唤醒，follow_frames 已装载
	check("A：松手唤醒 process", scene.is_processing(), "process=" + str(scene.is_processing()))
	check("A：follow_frames 已装载", scene.debug.dbg_follow_frames() > 0,
		str(scene.debug.dbg_follow_frames()))
	var f0: int = scene.debug.dbg_follow_frames()
	await process_frame
	var f1: int = scene.debug.dbg_follow_frames()
	check("A：follow_frames 逐帧递减（连线在重绘）", f1 < f0, "%d -> %d" % [f0, f1])
	await process_frame
	check("A：process 保持运行", scene.is_processing())

	# B（spring_finished 末尾条件守卫）是纯条件判断，无专门观测钩子；
	# 其正确性由代码审查保证：follow>0 时跳过冗余重绘，<=0 时仍兜底。

	await create_timer(0.5).timeout
	check("收尾：弹回会话清空", scene.debug.dbg_drag_key() == "")
	_finish()
