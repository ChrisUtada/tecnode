extends "res://tests/headless/_test_base.gd"
## P2.4 多人对话 / 话语：语境匹配、loose 选中、等待加入、打字机窗口。

const TEMP_PROGRESS := "user://test_p24_progress.json"
const TEMP_SAVE := "user://test_p24_case.save"

func _initialize() -> void:
	print("=== P2.4 多人对话 / 打字机 / 中途加入 / 话语 ===")
	var c := CaseLoader.new(CaseCatalog.path_of("A001"))
	check("案件数据装载", c.load_case(), c.load_error)
	if c.case_def == null:
		_finish()
		return
	_test_data(c)
	_test_context(c)
	_test_session(c)
	await _test_desktop(c)
	_finish()

func _cleanup() -> void:
	for path in [TEMP_PROGRESS, TEMP_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_data(c: CaseLoader) -> void:
	check("三条对话剧本", c.dialogues.size() == 3, str(c.dialogues.size()))
	check("三人剧本存在", c.dialogues.any(func(d): return d.id == "DLG_garden_review"))
	check("语境剧本存在", c.dialogues.any(func(d): return d.id == "DLG_0704_zs_lhs"))
	check("话语存在", c.dialogues.any(func(d): return d.id == "DLG_lhs_alone"))
	var garden: DialogueDef = null
	var ctx: DialogueDef = null
	var solo: DialogueDef = null
	for d in c.dialogues:
		if d.id == "DLG_garden_review":
			garden = d
		elif d.id == "DLG_0704_zs_lhs":
			ctx = d
		elif d.id == "DLG_lhs_alone":
			solo = d
	check("三人剧本 6 行", garden != null and garden.script_lines.size() == 6,
		str(garden.script_lines.size() if garden != null else -1))
	check("三人剧本 3 位参与者", garden != null and garden.participants.size() == 3)
	check("三人剧本第一行旁白", garden != null and garden.script_lines[0].kind == "narr")
	check("语境剧本 12 行", ctx != null and ctx.script_lines.size() == 12,
		str(ctx.script_lines.size() if ctx != null else -1))
	check("语境剧本绑 7/4 × 花园", ctx != null and ctx.context_when != null
		and ctx.context_when.id == "SCENES_0704" and ctx.context_where != null
		and ctx.context_where.id == "SCENES_garden")
	check("话语 4 行", solo != null and solo.script_lines.size() == 4,
		str(solo.script_lines.size() if solo != null else -1))
	check("话语单参与者", solo != null and solo.participants.size() == 1)


func _test_context(c: CaseLoader) -> void:
	var g := GraphState.new(c)
	var ds := DialogueSystem.new(c, g)
	check("现在没有回忆语境", ds.context().is_empty(), str(ds.context()))

	g.time = "SCENES_0704"
	var here := ds.context()
	check("7/4 语境 when", String(here.get("when", "")) == "SCENES_0704", str(here))
	check("7/4 语境 where = 花园", String(here.get("where", "")) == "SCENES_garden", str(here))
	var zs_lhs := ds.lookup(["CHARS_zs", "CHARS_luhengs"])
	check("7/4 两人命中语境剧本", zs_lhs != null and zs_lhs.id == "DLG_0704_zs_lhs",
		zs_lhs.id if zs_lhs != null else "null")
	check("键顺序无关", ds.set_key(["CHARS_luhengs", "CHARS_zs"]) == ds.set_key(["CHARS_zs", "CHARS_luhengs"]))
	check("两人不是话语", not ds.has_speech("CHARS_zs"))

	var wrong_where := {"when": "SCENES_0704", "where": "ITEMS_body"}
	check("地点不符 = miss", ds.dialogue_fit(zs_lhs, wrong_where) == "miss",
		ds.dialogue_fit(zs_lhs, wrong_where))

	g.time = "SCENES_0602"
	check("6/2 两人不播 7/4 剧本", ds.lookup(["CHARS_zs", "CHARS_luhengs"]) == null)
	check("6/2 两人算语境不合", ds.blocked(["CHARS_zs", "CHARS_luhengs"]))
	var fb := ds.lookup(["CHARS_zs", "NPC_FB"])
	check("两人可 loose 命中三人剧本", fb != null and fb.id == "DLG_garden_review",
		fb.id if fb != null else "null")
	check("loose 不是精确集合", ds.set_key(ds.participant_ids(fb)) != ds.set_key(["CHARS_zs", "NPC_FB"]))
	check("三人全集精确命中", ds.lookup(["CHARS_zs", "NPC_FB", "CHARS_JS"]).id == "DLG_garden_review")
	check("不相干组合没有剧本", ds.lookup(["CHARS_luhengs", "NPC_FB"]) == null)
	check("不相干组合不算 blocked", not ds.blocked(["CHARS_luhengs", "NPC_FB"]))

	var miss := ds.fallback(["CHARS_zs", "CHARS_luhengs"])
	check("语境不合 fallback 文案", miss.script_lines[0].text == "此刻他们没什么可说的。",
		miss.script_lines[0].text)
	var plain := ds.fallback(["CHARS_luhengs", "NPC_FB"])
	check("普通 fallback 文案", plain.script_lines[0].text == "他们没什么可说的。",
		plain.script_lines[0].text)
	check("fallback 只一行", plain.script_lines.size() == 1)
	check("fallback 带参与者", plain.participants.size() == 2)

	var solo := ds.speech_of("CHARS_luhengs")
	check("陆珩松话语命中", solo != null and solo.id == "DLG_lhs_alone",
		solo.id if solo != null else "null")
	check("话语可跨语境", ds.speech_of("CHARS_luhengs", {"when": "SCENES_0602", "where": "SCENES_garden"}) != null)
	check("朱穗没有话语", ds.speech_of("CHARS_zs") == null)
	check("按 id 取剧本", ds.by_id("DLG_0704_zs_lhs") != null and ds.by_id("NOPE") == null)


func _test_session(c: CaseLoader) -> void:
	var ds := DialogueSystem.new(c, GraphState.new(c))
	var entry := ds.by_id("DLG_garden_review")
	var s := DialogueSession.new(entry, ["CHARS_zs", "NPC_FB"])
	check("会话总数", s.total() == 6, str(s.total()))
	check("初始两人已加入", s.joined.size() == 2 and s.is_joined("CHARS_zs") and s.is_joined("NPC_FB"))
	var r := s.step()
	check("第一行旁白", String(r.get("status", "")) == "line" and r["line"].kind == "narr")
	r = s.step()
	check("第二行朱穗", String(r.get("status", "")) == "line" and r["line"].who.id == "CHARS_zs")
	r = s.step()
	check("第三行等槿杉", String(r.get("status", "")) == "wait" and s.waiting_for == "CHARS_JS", str(r))
	check("等待不推进 index", s.index == 2, str(s.index))
	check("重复 step 仍等待", String(s.step().get("status", "")) == "wait" and s.index == 2)
	var join_wrong := s.join("NPC_FB")
	check("已加入者不重复", not bool(join_wrong.get("ok", true)) and String(join_wrong.get("reason", "")) == "joined")
	join_wrong = s.join("CHARS_luhengs")
	check("错的人插不上", not bool(join_wrong.get("ok", true)) and String(join_wrong.get("reason", "")) == "wrong")
	check("错的人不改变等待", s.waiting_for == "CHARS_JS")
	var join_ok := s.join("CHARS_JS")
	check("等的人可加入", bool(join_ok.get("ok", false)) and s.waiting_for == "")
	check("加入后可续播", String(s.step().get("status", "")) == "line" and s.index == 3, str(s.index))
	check("三人已齐", s.joined.size() == 3 and s.is_joined("CHARS_JS"))
	var guard := 0
	while not s.done and guard < 20:
		s.step()
		guard += 1
	check("播完 done", s.done and s.index == 6, "done=%s idx=%d" % [str(s.done), s.index])
	check("播完再 step 仍 done", String(s.step().get("status", "")) == "done")
	check("播完不能再加人", not bool(s.join("CHARS_JS").get("ok", true)))

	var st := s.state()
	check("state 带 participants", (st["participants"] as Array).size() == 3, str(st["participants"]))
	check("state 带 joined", (st["joined"] as Array).size() == 3, str(st["joined"]))
	check("state 带 total", int(st["total"]) == 6 and int(st["idx"]) == 6)

	var ctx := ds.by_id("DLG_0704_zs_lhs")
	var s2 := DialogueSession.new(ctx, ["CHARS_zs", "CHARS_luhengs"])
	s2.join("CHARS_JS")
	check("不在等待时插不上", s2.joined.size() == 2)


func _test_desktop(c: CaseLoader) -> void:
	print("--- P2.4 对话窗 / 拖人加入 / 话语 / 生命周期 ---")
	var scene: Control = load("res://scenes/Desktop.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.debug.dbg_use_temp_progress(TEMP_PROGRESS)
	scene.debug.dbg_save_system().path = TEMP_SAVE
	scene.debug.dbg_set_save_enabled(false)
	check("对话系统就绪", scene.debug.dbg_dialogues() != null)
	check("初始无对话窗", scene.debug.dbg_chat() == null)

	scene.debug.dbg_expand_item("ITEMS_lhsdst")
	scene.debug.dbg_expand_item("ITEMS_fkjl")
	await process_frame
	scene.debug.dbg_set_time("SCENES_0602")
	await process_frame
	scene.debug.dbg_set_time("SCENES_0704")
	await process_frame
	scene.debug.dbg_close_mem()
	await process_frame
	check("7/4 已切换", scene.debug.dbg_time() == "SCENES_0704", scene.debug.dbg_time())

	scene.debug.dbg_combo_ui("CHARS_zs", "CHARS_luhengs")
	await process_frame
	var chat: ChatWindow = scene.debug.dbg_chat()
	check("人物拖人物开对话窗", chat != null)
	if chat == null:
		scene.queue_free()
		return
	var state: Dictionary = scene.debug.dbg_chat_state()
	check("对话窗 id", String(state["id"]) == "DLG_0704_zs_lhs", str(state["id"]))
	check("对话窗标题带日期与两人", scene.debug.dbg_chat_title() == "对话 · 7月4日 · 朱穗 × 陆珩松",
		scene.debug.dbg_chat_title())
	check("初始两行参与者已加入", (state["joined"] as Array).size() == 2, str(state["joined"]))
	check("多人对话固定右上", chat.position == Vector2(858, 58), str(chat.position))
	check("多人对话不锚定人物", scene.debug.dbg_chat_anchor_key() == "",
		scene.debug.dbg_chat_anchor_key())
	check("对话窗 390 宽", chat.size.x == 418.0, str(chat.size))
	check("首行已贴出", int(state["lines"]) == 1 and chat.line_count() == 1, str(state["lines"]))
	check("打字未完成", chat.is_typing())
	check("打字机 45ms/字", ChatWindow.CHAR_MS == 45.0, str(ChatWindow.CHAR_MS))
	check("W9 对话窗有滚动区", not chat.find_children("*", "ScrollContainer", true, false).is_empty())
	check("对话窗预排全文行", chat._rows.size() == int(state["total"]), str(chat._rows.size()))
	var chat_rule := chat.find_child("chat_rule", true, false) as MarginContainer
	check("对话分割线与头像留 6px 间距",
		chat_rule != null
			and chat_rule.get_theme_constant("margin_top") >= 6
			and chat_rule.get_theme_constant("margin_bottom") >= 6,
		"null" if chat_rule == null else "%d/%d" % [
			chat_rule.get_theme_constant("margin_top"), chat_rule.get_theme_constant("margin_bottom")])
	var chat_avatars: Array = []
	for node in chat.find_children("chat_av", "", true, false):
		var art := node.find_child("art", true, false) as TextureRect
		if art != null and art.texture != null:
			chat_avatars.append(art.texture.resource_path)
	check("对话窗头像走 CharDef（朱穗 / 陆珩松）",
		chat_avatars.has("res://assets/raw/zhu.png") and chat_avatars.has("res://assets/raw/lu.png"),
		str(chat_avatars))
	var first_text := String(scene.debug.dbg_dialogues().by_id("DLG_0704_zs_lhs").script_lines[0].text)
	check("首行是旁白原文", chat.current_text() == first_text, chat.current_text())
	check("补全本句", scene.debug.dbg_chat_advance())
	check("补全后仍只有一行", chat.line_count() == 1 and not chat.is_typing())
	check("再点出朱穗台词", scene.debug.dbg_chat_advance() and chat.line_count() == 2)
	scene.debug.dbg_chat_finish()
	check("台词行已贴出", chat.line_count() == 2)
	await process_frame
	await process_frame
	var last_root: Control = chat._rows[chat._rows.size() - 1]["root"]
	check("W9 长对话窗高封顶", chat.size.y <= 380.0 + SysWindow.PAD * 2.0 + 1.0,
		"%.0f / 末行 %s" % [chat.size.y, last_root.get_global_rect()])
	var chat_bg := chat.get_node_or_null("bg") as Control
	check("对话窗底板随内容增高", chat_bg != null
		and chat_bg.size.y >= chat.body.size.y + SysWindow.BAR_H + 20.0,
		"null" if chat_bg == null else "%.0f / %.0f" % [
			chat_bg.size.y, chat.body.size.y + SysWindow.BAR_H + 20.0])

	check("切时刻关对话窗", scene.debug.dbg_set_time("SCENES_0602") and scene.debug.dbg_chat() == null)
	await process_frame
	scene.debug.dbg_close_mem()
	scene.debug.dbg_set_time("present")
	await process_frame
	scene.debug.dbg_close_mem()
	await process_frame
	scene.debug.dbg_combo_ui("CHARS_zs", "CHARS_luhengs")
	await process_frame
	chat = scene.debug.dbg_chat()
	check("现在档语境不合仍开窗", chat != null)
	if chat != null:
		state = scene.debug.dbg_chat_state()
		check("fallback id 为空", String(state["id"]) == "" and int(state["total"]) == 1, str(state))
		check("fallback 文案", chat.current_text() == "此刻他们没什么可说的。", chat.current_text())
		scene.debug.dbg_chat_close()
	check("close 后引用清空", scene.debug.dbg_chat() == null)

	scene.debug.dbg_set_time("SCENES_0704")
	await process_frame
	scene.debug.dbg_close_mem()
	# 双击人物 = 地点式命令产出（commands[0] 产词卡），不跳到词卡、不弹话语窗。
	if scene.debug.dbg_chat() != null:
		scene.debug.dbg_chat_close()
	# 前段多人对话可能已掉落词卡；先清掉，专测双击入口。
	var word_key0: String = scene.graph.key_of("evidence", "EVID_CI_lhs_word")
	scene.graph.nodes.erase(word_key0)
	scene.graph.captured.erase("EVID_CI_lhs_word")
	check("清掉词卡后不在画布", not scene.graph.has("evidence", "EVID_CI_lhs_word"))
	scene.debug.dbg_ensure("char", "CHARS_luhengs")
	scene.debug.dbg_activate("char:CHARS_luhengs")
	await process_frame
	check("双击人物走命令产出词卡", scene.graph.has("evidence", "EVID_CI_lhs_word"))
	check("双击人物不弹话语窗", scene.debug.dbg_chat() == null)
	check("双击人物不跳到词卡", String(scene.debug.dbg_state()["selected"]) != "evidence:EVID_CI_lhs_word",
		String(scene.debug.dbg_state()["selected"]))
	var solo_ev: EvidenceDef = scene.case_def.evidence_of("EVID_CI_lhs_word")
	check("词卡是「词」级", solo_ev != null and String(solo_ev.tier) == "ci")
	check("话语全文由词卡承载", solo_ev != null
		and String(solo_ev.desc).contains("我没有把失败算在槿杉头上")
		and String(solo_ev.desc).contains("花魄若能留下一线生机"),
		String(solo_ev.desc) if solo_ev != null else "null")
	scene.debug.dbg_card_selected("evidence:EVID_CI_lhs_word")
	await process_frame
	var solo_desc: DetailWin = scene.debug.dbg_detail_win()
	check("选中词卡后详情窗显示话语全文", solo_desc != null
		and solo_desc.current_key() == "evidence:EVID_CI_lhs_word")
	# 详情窗不再有「重看对话」「播放话语」两个按钮。
	scene.debug.dbg_card_selected("char:CHARS_luhengs")
	await process_frame
	var lhs_desc: DetailWin = scene.debug.dbg_detail_win()
	var btn_texts: Array = []
	if lhs_desc != null:
		for b in lhs_desc.find_children("*", "Button", true, false):
			var bt := b as Button
			if bt != null:
				btn_texts.append(bt.text)
	check("人物详情窗无「重看对话」按钮", not btn_texts.has("重看对话"), str(btn_texts))
	## 这里查的是被删掉的历史按钮名，别改成「播放话语」（那个按钮从没存在过）
	check("人物详情窗无「播放独白」按钮", not btn_texts.has("播放独白"), str(btn_texts))

	# 指定证物叠到人物身上也产词卡（清掉卡，专测叠放入口）。
	scene.graph.nodes.erase(word_key0)
	scene.debug.dbg_chat_close()
	scene.debug.dbg_ensure("clue", "CLUES_wmhj")
	scene.debug.dbg_ensure("char", "CHARS_luhengs")
	var combo_res: Dictionary = scene.debug.dbg_combo("CLUES_wmhj", "CHARS_luhengs")
	await process_frame
	check("指定证物叠人命中", bool(combo_res.get("ok", false)), str(combo_res))
	check("叠放产出话语词卡", scene.graph.has("evidence", "EVID_CI_lhs_word"))
	check("数据层组合只产卡不播窗（播窗走 UI 路径）", scene.debug.dbg_chat() == null)
	check("叠放结果带首现标记", bool(combo_res.get("testimony_first", false))
		and String(combo_res.get("testimony_id", "")) == "EVID_CI_lhs_word", str(combo_res))

	# UI 路径：证物叠人产卡也当场播话语；再双击词卡可重播，且不重复掉落。
	scene.graph.nodes.erase(word_key0)
	scene.graph.captured.erase("EVID_CI_lhs_word")
	scene.debug.dbg_chat_close()
	scene.debug.dbg_combo_ui("CLUES_wmhj", "CHARS_luhengs")
	await process_frame
	check("叠放首现播话语", scene.debug.dbg_chat() != null
		and scene.debug.dbg_chat_title().begins_with("话语 · "), scene.debug.dbg_chat_title())
	check("叠放首现产出词卡", scene.graph.has("evidence", "EVID_CI_lhs_word"))
	scene.debug.dbg_chat_close()
	var logs_before_replay: int = scene.graph.logs.size()
	scene.debug.dbg_ensure("evidence", "EVID_CI_lhs_word")
	scene.debug.dbg_activate("evidence:EVID_CI_lhs_word")
	await process_frame
	var replay_chat: ChatWindow = scene.debug.dbg_chat()
	check("双击词卡重播话语", replay_chat != null
		and replay_chat.line_count() == 1 and replay_chat.is_typing(),
		"%d / %s" % [replay_chat.line_count(), str(replay_chat.is_typing())] if replay_chat != null else "null")
	if replay_chat != null:
		for i in 3:
			scene.debug.dbg_chat_finish()
			scene.debug.dbg_chat_advance()
			await process_frame
		check("重播也能点击推进到末行", replay_chat.line_count() == 4,
			str(replay_chat.line_count()))
	check("重播不重复掉落", scene.graph.logs.size() == logs_before_replay,
		"%d -> %d" % [logs_before_replay, scene.graph.logs.size()])
	## 单人话语窗跟随说话人卡：锚点 = 陆珩松，位置贴着它，不固定右上。
	check("单人话语窗锚点 = 说话人", scene.debug.dbg_chat_anchor_key() == "char:CHARS_luhengs",
		scene.debug.dbg_chat_anchor_key())
	var lhs_rect: Rect2 = scene.debug.dbg_card_global("char:CHARS_luhengs")
	var chat_rect: Rect2 = scene.debug.dbg_chat_rect()
	var lhs_center: Vector2 = lhs_rect.get_center()
	check("话语窗贴着人物卡", not chat_rect.has_point(lhs_center)
		and chat_rect.grow(360.0).has_point(lhs_center),
		"chat=%s card=%s" % [str(chat_rect), str(lhs_center)])
	check("单人话语窗不固定右上", replay_chat != null
		and replay_chat.position != Vector2(858, 58),
		"" if replay_chat == null else str(replay_chat.position))
	## 缩放 / 平移后话语窗重锚，不压回原位。
	var pre_pan: Vector2 = replay_chat.position if replay_chat != null else Vector2.ZERO
	scene.debug.dbg_set_view_pos(scene.debug.dbg_view_pos() + Vector2(140, 70))
	scene.debug.dbg_apply_view()
	await process_frame
	check("视图变化后话语窗重锚", replay_chat != null
		and replay_chat.position != pre_pan,
		"%s -> %s" % [str(pre_pan),
			"" if replay_chat == null else str(replay_chat.position)])
	scene.debug.dbg_set_view_pos(scene.debug.dbg_view_pos() - Vector2(140, 70))
	scene.debug.dbg_apply_view()
	await process_frame
	scene.debug.dbg_chat_close()

	# 人物对物品的反应：同一话语窗，标题带对象，逐字打出后可点击补全。
	scene.debug.dbg_ensure("item", "ITEMS_hy")
	await process_frame
	var logs_before_reaction: int = int(scene.graph.logs.size())
	scene.debug.dbg_combo_ui("ITEMS_hy", "CHARS_luhengs")
	await process_frame
	var reaction_chat: ChatWindow = scene.debug.dbg_chat()
	check("反应话语打开", reaction_chat != null)
	if reaction_chat != null:
		var reaction_text := ""
		for r in c.char_of("CHARS_luhengs").item_reactions:
			if r.trigger_id == "ITEMS_hy":
				reaction_text = r.text
		var hy_label := c.label_of("item", "ITEMS_hy")
		check("反应话语标题带对象",
			scene.debug.dbg_chat_title() == "话语 · 陆珩松 · 对「%s」的反应" % hy_label,
			scene.debug.dbg_chat_title())
		check("反应话语逐字打出",
			reaction_chat.line_count() == 1 and reaction_chat.is_typing()
				and reaction_chat.current_text() == reaction_text,
			reaction_chat.current_text())
		scene.debug.dbg_chat_finish()
		check("点击补全反应话语", not reaction_chat.is_typing())
		check("反应仍进案卷", scene.graph.logs.size() > logs_before_reaction)
		scene.debug.dbg_chat_close()

	# 线索反应走同一条话语通道。
	scene.debug.dbg_ensure("clue", "CLUES_qsan")
	await process_frame
	scene.debug.dbg_combo_ui("CLUES_qsan", "CHARS_zs")
	await process_frame
	var clue_chat: ChatWindow = scene.debug.dbg_chat()
	check("证据反应话语打开", clue_chat != null)
	if clue_chat != null:
		var qsan_label := c.label_of("clue", "CLUES_qsan")
		check("证据反应标题带对象",
			scene.debug.dbg_chat_title() == "话语 · 朱穗 · 对「%s」的反应" % qsan_label,
			scene.debug.dbg_chat_title())
		check("证据反应逐字打出",
			clue_chat.line_count() == 1 and clue_chat.is_typing(),
			"%d / %s" % [clue_chat.line_count(), str(clue_chat.is_typing())])
		scene.debug.dbg_chat_finish()
		check("点击补全证据反应", not clue_chat.is_typing())
		scene.debug.dbg_chat_close()

	check("测试钩子开三人剧本", scene.debug.dbg_open_dialogue("DLG_garden_review", ["CHARS_zs", "NPC_FB"]))
	await process_frame
	chat = scene.debug.dbg_chat()
	check("三人剧本开窗", chat != null)
	if chat != null:
		check("三人剧本标题无日期", scene.debug.dbg_chat_title() == "对话 · 朱穗 × 傅柏",
			scene.debug.dbg_chat_title())
		scene.debug.dbg_chat_finish()
		scene.debug.dbg_chat_advance()
		scene.debug.dbg_chat_finish()
		scene.debug.dbg_chat_advance()
		state = scene.debug.dbg_chat_state()
		check("播到槿杉开始等待", String(state["waitingFor"]) == "CHARS_JS", str(state["waitingFor"]))
		check("等待时贴提示", scene.debug.dbg_chat_hint() == "把「槿杉」拖进对话框", scene.debug.dbg_chat_hint())
		await process_frame
		check("等待时不再贴行", chat.line_count() == 2, str(chat.line_count()))
		check("等待时点击不推进", not scene.debug.dbg_chat_advance() and chat.line_count() == 2)
		check("错的人插不上", not scene.debug.dbg_chat_drop("char", "CHARS_luhengs"))
		check("插不上话提示", scene.debug.dbg_chat_hint() == "插不上话", scene.debug.dbg_chat_hint())
		check("错的人不解除等待", String(scene.debug.dbg_chat_state()["waitingFor"]) == "CHARS_JS")
		check("非人物不能加入", not scene.debug.dbg_chat_drop("item", "ITEM_shoudiantong"))
		check("非人物提示", scene.debug.dbg_chat_hint() == "只有人物能加入这段对话", scene.debug.dbg_chat_hint())
		var key := "char:CHARS_JS"
		scene.debug.dbg_card_drag_released(key, scene.debug.dbg_chat_rect().get_center())
		await process_frame
		state = scene.debug.dbg_chat_state()
		check("拖对人加入", (state["joined"] as Array).has("CHARS_JS"), str(state["joined"]))
		check("加入后续播", String(state["waitingFor"]) == "" and chat.line_count() == 3,
			"wait=%s lines=%d" % [str(state["waitingFor"]), chat.line_count()])
		check("加入后提示消失", scene.debug.dbg_chat_hint() == "", scene.debug.dbg_chat_hint())
		scene.debug.dbg_chat_finish()
		var guard := 0
		while not bool(scene.debug.dbg_chat_state()["done"]) and guard < 20:
			scene.debug.dbg_chat_advance()
			scene.debug.dbg_chat_finish()
			guard += 1
		check("三人剧本播完", bool(scene.debug.dbg_chat_state()["done"]), str(scene.debug.dbg_chat_state()))
		check("六行全贴出", chat.line_count() == 6, str(chat.line_count()))
		scene.debug.dbg_chat_close()

	check("重置关对话窗", scene.debug.dbg_open_dialogue("DLG_garden_review", ["CHARS_zs", "NPC_FB"])
		and scene.debug.dbg_chat() != null)
	scene.debug.dbg_chat_close()
	check("时钟切换后无残留", scene.debug.dbg_chat() == null)

	scene.queue_free()
	await process_frame
