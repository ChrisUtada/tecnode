extends "res://tests/headless/_test_base.gd"
## 「新」角标在鼠标按下瞬间清除：单击 / 拖起 / 双击都覆盖。
## 修复前只有单击走 selected → clear_fresh，拖起时角标残留。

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
	print("=== 新角标：按下即清除 ===")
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
	scene.debug.dbg_activate("item:ITEMS_choutiyi")
	await process_frame
	await create_timer(0.5).timeout

	var card: NodeCard = scene.debug.dbg_cards().get(KEY, null)
	check("前提：手电筒卡在画布上", card != null)
	if card == null:
		_finish()
		return

	# 人为标成未读，模拟「新」角标
	scene.graph.mark_fresh(KEY)
	await process_frame
	check("前提：角标亮起", scene.graph.has_unread(KEY) and card._badge.visible,
		str(scene.graph.has_unread(KEY)) + " / " + str(card._badge.visible))

	# 真实拖起（按下 + 移动超过阈值），不松手
	scene.debug.dbg_center_on(card)
	await process_frame
	card.move_to_front()
	await process_frame
	var r: Vector2 = card.get_global_rect().get_center()
	_vpush_mov(r, false)
	_vpush_btn(r, true)
	await process_frame
	_vpush_mov(r + Vector2(30, 20), true)
	await process_frame

	check("拖起：moved 已触发", card.is_dragging(), str(card.is_dragging()))
	check("拖起：角标已清除", not scene.graph.has_unread(KEY), str(scene.graph.has_unread(KEY)))
	check("拖起：卡片角标控件隐藏", not card._badge.visible, str(card._badge.visible))

	# 双击展开容器：按下清掉的角标不能被 reveal_* 重新点亮（「消失了又回来」）。
	var gkey: String = scene.graph.key_of("loc", "SCENES_garden")
	var gcard: NodeCard = scene.debug.dbg_cards().get(gkey, null)
	if gcard != null:
		scene.graph.mark_fresh(gkey)
		scene.canvas._sync_card_shell(gcard)
		check("前提：花园角标亮起", scene.graph.has_unread(gkey))
		scene.card_ui._on_card_pressed(gkey)
		scene.card_ui._on_card_activated(gkey)
		await process_frame
		check("双击展开后角标不回来", not scene.graph.has_unread(gkey),
			str(scene.graph.has_unread(gkey)))
		scene.canvas._sync_card_shell(gcard)
		check("双击展开后角标控件仍隐藏", not gcard._badge.visible, str(gcard._badge.visible))
	_finish()
