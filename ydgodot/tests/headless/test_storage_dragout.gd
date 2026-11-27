extends "res://tests/headless/_test_base.gd"
## 收纳窗「纯拖出」回归：行内无取回/去推演按钮，取回与上桌布走拖出。
## 背景：旧「取回画布」「去推演」按钮是行子节点，被行 gui_input 的
## accept_event 吞掉，真实点击永远收不到（已实证）。K2 改判统一为纯拖出。

const TORCH := "item:ITEM_shoudiantong"
const KNIFE := "evidence:EVID_Z_zs_knife"

func _initialize() -> void:
	print("=== 收纳窗纯拖出回归 ===")
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	# 真实链路拿到手电筒：花园 → 书桌 → 抽屉 → 左抽屉
	scene.debug.dbg_expand("SCENES_garden")
	await process_frame
	scene.debug.dbg_activate("item:ITEM_shuzhuo")
	await process_frame
	scene.debug.dbg_activate("item:ITEM_chouti")
	await process_frame
	scene.debug.dbg_activate("loc:SCENES_choutiyi")
	await process_frame
	await create_timer(0.5).timeout
	_test_no_buttons(scene)
	await _test_drag_out(scene)
	await _test_matrix_path(scene)
	_finish()


## ① 清单行不再有「取回画布」「去推演」按钮
func _test_no_buttons(scene: Control) -> void:
	scene.debug.dbg_store_into(GraphState.BAG, TORCH)
	scene.debug.dbg_open_storage(GraphState.BAG)
	var win: StorageWin = scene.debug.dbg_bag_win()
	check("物品窗已建起来", win != null and win.items().has(TORCH))
	if win == null:
		return

	var all_buttons: Array[String] = []
	for row in win.get_node("body/content/store_scroll/rows").get_children():
		for b in row.get_children(true):
			if b is Button:
				all_buttons.append((b as Button).text)
	check("清单行内无「取回画布」按钮", not all_buttons.has("取回画布"), str(all_buttons))
	check("清单行内无「去推演」按钮", not all_buttons.has("去推演"), str(all_buttons))
	check("_action_btns 为空（无状态按钮）", win._action_btns.is_empty(), str(win._action_btns.size()))


## ② 拖出清单行到画布 = 取回（落在松手点）
func _test_drag_out(scene: Control) -> void:
	var stage: Control = scene.get_node("desk/case_win/body/stage")
	var drop: Vector2 = stage.get_global_rect().get_center()
	check("拖出前手电筒在物品窗", String(scene.graph.stored.get(TORCH, "")) == GraphState.BAG)
	scene.debug.dbg_storage_drag(TORCH, drop)
	await process_frame
	check("拖出到画布：从物品窗移除", not scene.graph.stored.has(TORCH),
		str(scene.graph.stored))
	var card: NodeCard = scene.debug.dbg_cards().get(TORCH, null)
	check("拖出到画布：卡片重新可见", card != null and card.visible)
	if card != null:
		check("拖出到画布：不残留全透明", is_equal_approx(card.modulate.a, 1.0),
			str(card.modulate.a))
		check("拖出到画布：落在松手点", stage.get_global_rect().has_point(card.get_global_rect().get_center()),
			str(card.get_global_rect()))


## ③ 证据上推演桌布：逻辑入口仍可用（走 dbg_ledger_to_matrix）
func _test_matrix_path(scene: Control) -> void:
	scene.debug.dbg_ensure("evidence", "EVID_Z_zs_knife")
	await process_frame
	scene.debug.dbg_store_into(GraphState.LEDGER, KNIFE)
	await process_frame
	check("证收进证据窗", String(scene.graph.stored.get(KNIFE, "")) == GraphState.LEDGER)
	scene.debug.dbg_ledger_to_matrix(KNIFE)
	await process_frame
	check("上推演桌布：从证据窗移除（转 MATRIX）",
		String(scene.graph.stored.get(KNIFE, "")) == GraphState.MATRIX,
		str(scene.graph.stored))
	check("上推演桌布：桌布有证", scene.graph.matrix_count() > 0,
		str(scene.graph.matrix_count()))
