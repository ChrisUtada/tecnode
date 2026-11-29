extends "res://tests/headless/_test_base.gd"
## 场景叙事只在首次展开时自动弹：折叠再展开 / 重复双击不再弹。
## 重放走详情窗「重看场景叙事」按钮（renarr_scene），不受此限制。

func _initialize() -> void:
	print("=== 场景叙事仅首次弹出 ===")
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	# 首次双击展开花园（开局卡已在画布上，explored 未标记）：应自动弹叙事
	scene.debug.dbg_activate("loc:SCENES_garden")
	await process_frame
	check("首次展开花园：叙事弹出", scene.debug.dbg_narr() != null)
	scene.debug.dbg_clear_narr()
	await process_frame
	check("清掉叙事卡", scene.debug.dbg_narr() == null)

	# 折叠花园：叙事不应弹
	var card: NodeCard = scene.debug.dbg_cards().get("loc:SCENES_garden", null)
	check("花园卡在画布上", card != null)
	if card == null:
		_finish()
		return
	scene.debug.dbg_activate("loc:SCENES_garden")
	await process_frame
	check("折叠花园：不弹叙事", scene.debug.dbg_narr() == null)

	# 再次展开（已探索过）：叙事不应弹
	scene.debug.dbg_activate("loc:SCENES_garden")
	await process_frame
	check("再次展开花园：不弹叙事（已探索）", scene.debug.dbg_narr() == null)

	# 详情窗重放按钮仍可用：手动 _show_narr
	scene.debug.dbg_show_narr("SCENES_garden")
	await process_frame
	check("详情窗重放：叙事仍可弹出", scene.debug.dbg_narr() != null)

	# 容器物品同样首次展开弹叙事（书桌 / 垃圾桶 / 访客记录都有 content）。
	## 对齐 Web renarrScene(containerData(sid))：正文取 ItemDef.content，不是 desc。
	scene.debug.dbg_clear_narr()
	await process_frame
	scene.debug.dbg_ensure("item", "ITEM_chouti")
	scene.debug.dbg_activate("item:ITEM_chouti")
	await process_frame
	scene.debug.dbg_activate("item:ITEMS_choutiyi")
	await process_frame
	scene.debug.dbg_clear_narr()
	await process_frame
	scene.debug.dbg_activate("item:ITEMS_fkjl")
	await process_frame
	var fk_narr = scene.debug.dbg_narr()
	check("首次展开访客记录：叙事弹出", fk_narr != null)
	if fk_narr != null:
		check("物品叙事正文取 content", fk_narr.text_of().contains("朱穗的清洁时间"),
			fk_narr.text_of().substr(0, 30))
		check("物品叙事标题用 label", fk_narr.title.contains("访客记录"), fk_narr.title)
	# 折叠再展开不重弹
	scene.debug.dbg_clear_narr()
	await process_frame
	scene.debug.dbg_activate("item:ITEMS_fkjl")
	await process_frame
	check("折叠访客记录：不弹叙事", scene.debug.dbg_narr() == null)
	scene.debug.dbg_clear_narr()
	await process_frame
	_finish()
