class_name PeopleWin
extends SysWindow
## 人物名册（对齐 Web `people-win` / `ROSTER // 人物`）
##
## 点行统一 = 打开人物档案卡（PEOPLE_CARD_PLAN），不再直接跳转 / 叫人；
## 点行只开档案卡，不叫人、不跳转。调查员（玩家自己）常驻首位，其后 TEC / 执行者 / 已结识角色。
## 左侧 48×48 小头像：有素材用像素图（TEC / 执行者复用各自窗里那张），
## 没有的用「首字方块」占位（2026-10-14 用户决定；24×24 在真机上认不出是谁）。
## 状态列只给状态词、**不给 x/y 计数**（用户要求）。

signal row_clicked(id: String)

const AvatarFrameScript = preload("res://ui/AvatarFrame.gd")

var graph: GraphState
var case_def: CaseLoader
var _investigator: Dictionary = {}
var _list: VBoxContainer
var _scroll: ScrollContainer
var _list_sig := ""


## h 是 **body 高**（SysWindow 会再加 PAD*2）。Web `.people-win .syswin-body{max-height:356px}`，
## 而 body 还要扣掉标题栏 23 与上下 20 —— 所以传 399 才能得到 356 的列表区。
func setup_people(p_graph: GraphState, p_case: CaseLoader, w: float = 324.0,
		h: float = 399.0, p_investigator: Dictionary = {}) -> void:
	graph = p_graph
	case_def = p_case
	_investigator = p_investigator.duplicate(true)
	setup("人物", w, h)
	_scroll = ScrollContainer.new()
	_scroll.name = "people_scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "people_list"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	## 6 行 × (48 头像 + 上下 4) + 5 × 2 = 346，默认 body 351 内完整露出。
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)
	refresh_people()


func set_investigator(p_investigator: Dictionary) -> void:
	_investigator = p_investigator.duplicate(true)
	refresh_people()


func refresh_people() -> void:
	if _list == null:
		return
	var ids: Array = []
	if not _investigator.is_empty():
		ids.append(GraphState.INVESTIGATOR_ID)
	if graph != null:
		ids.append_array(graph.met_char_ids())
	var sig := "v2:" + String(_investigator.get("name", "")) + ":" \
		+ String(_investigator.get("id", "")) + String.chr(30)
	for id in ids:
		var pr: Dictionary = graph.char_progress(String(id)) if graph != null else {}
		## 「仅见于记录」→「已结识」也会换状态词，签名要带这一位才会重画。
		var met_tag := "K"
		if graph != null and graph.mentioned_only(String(id)):
			met_tag = "M"
		## 名册行「新」角标的状态位：点开档案卡后要立刻重画把胶囊去掉。
		var unread_tag := "U" if graph != null and graph.person_is_unread(String(id)) else "-"
		sig += String(id) + String.chr(31) + met_tag + unread_tag + ":" \
			+ str(int(pr.get("prog", 0))) + "/" + str(int(pr.get("total", 0))) + String.chr(30)
	if sig == _list_sig:
		return
	_list_sig = sig
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if ids.is_empty():
		var empty := TecTheme.label("（还没有结识任何人）展开场景、读一读文本，就会记下遇到的人",
			TecTheme.FS_BODY, TecTheme.FAINT)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(body.size.x - 10.0, 0)
		_list.add_child(empty)
		return
	for id in ids:
		_list.add_child(_make_row(String(id)))


func _make_row(id: String) -> Control:
	var pinned := GraphState.ROSTER_PINNED.has(id)
	var investigator := id == GraphState.INVESTIGATOR_ID
	var ch := case_def.char_of(id) if case_def != null else null
	var nm := id
	var desc := ""
	var state := ""
	var done := false
	if investigator:
		nm = String(_investigator.get("name", "调查员"))
		desc = "T.E.C-OS 调查员"
		state = "调查员"
		done = true
	elif pinned:
		if GraphState.ROSTER_PINNED_NAME.has(id):
			nm = String(GraphState.ROSTER_PINNED_NAME[id])
		if GraphState.ROSTER_PINNED_DESC.has(id):
			desc = String(GraphState.ROSTER_PINNED_DESC[id])
		state = String(GraphState.ROSTER_PINNED_TAG.get(id, ""))
	else:
		if ch != null and ch.name != "":
			nm = ch.name
		if ch != null:
			desc = ch.desc if ch.desc != "" else ""
		if graph.mentioned_only(id):
			## 读到过名字但还没在 debut 处遇到：只给记录入口，不冒充「未交谈」。
			state = "仅见于记录"
		else:
			var pr: Dictionary = graph.char_progress(id)
			var prog := int(pr.get("prog", 0))
			var total := int(pr.get("total", 0))
			if total <= 0:
				state = "无对话文本"
			elif prog >= total:
				state = "已聊完"
				done = true
			elif prog > 0:
				state = "可继续"
			else:
				state = "未交谈"

	var row := PanelContainer.new()
	row.name = "row_" + id
	row.add_theme_stylebox_override("panel", ListRow.style(false))
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.gui_input.connect(func(ev: InputEvent): _on_row_input(ev, id))
	row.mouse_entered.connect(func(): row.add_theme_stylebox_override("panel", ListRow.style(true)))
	row.mouse_exited.connect(func(): row.add_theme_stylebox_override("panel", ListRow.style(false)))

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 8)
	row.add_child(hb)

	hb.add_child(_make_avatar(id, nm))

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	hb.add_child(box)

	var lb := TecTheme.label(nm, TecTheme.FS_TITLE, TecTheme.TEXT)
	lb.clip_text = true
	lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lb.tooltip_text = nm
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(lb)

	if desc != "":
		var ds := TecTheme.label(desc, TecTheme.FS_BODY, TecTheme.MUTED)
		ds.clip_text = true
		ds.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ds.tooltip_text = desc
		ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(ds)

	var st := TecTheme.label(state, TecTheme.FS_BODY, TecTheme.TEXT if done else TecTheme.MUTED)
	st.name = "state"
	st.clip_text = true
	st.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	st.tooltip_text = state
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(st)
	## 首次进名册（纸面提及 / 真正遇到）挂「新」胶囊，与节点卡角标同款；
	## 点开档案卡后 GraphState.person_unread 清除 → 签名变化 → 整表重画，胶囊消失。
	if graph != null and graph.person_is_unread(id):
		var badge := TecTheme.label("新", TecTheme.FS_BODY, TecTheme.TEXT)
		badge.name = "unread"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.custom_minimum_size = Vector2(20.0, 18.0)
		badge.add_theme_stylebox_override("normal", TecTheme.flat(TecTheme.CARD, TecTheme.R_PILL,
			TecTheme.EDGE, 1))
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(badge)
	return row


## 48×48 头像位：有素材放像素图，没有放首字（Web `.people-win .goto-item .av`）
func _make_avatar(id: String, name_text: String) -> Control:
	var frame := AvatarFrameScript.new()
	frame.name = "av"
	frame.setup(_avatar_path(id), 48.0,
		name_text.substr(0, 1) if name_text != "" else "?")
	return frame


func _avatar_path(id: String) -> String:
	var avatar_id := id
	if id == GraphState.INVESTIGATOR_ID:
		avatar_id = String(_investigator.get("avatarId", ""))
	return case_def.avatar_path_of(avatar_id) if case_def != null else ""


func _on_row_input(ev: InputEvent, id: String) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			row_clicked.emit(id)
			accept_event()


## ── 测试钩子 ──────────────────────────────────────────────────────────
## 名册行的「新」胶囊是否可见（首次进列表、尚未查看过档案卡）。
func row_unread(id: String) -> bool:
	if _list == null:
		return false
	for c in _list.get_children():
		if String(c.name) == "row_" + id:
			return c.find_child("unread", true, false) != null
	return false


func row_ids() -> Array:
	var out: Array = []
	if _list == null:
		return out
	for c in _list.get_children():
		var nm := String(c.name)
		if nm.begins_with("row_"):
			out.append(nm.substr(4))
	return out


func row_state(id: String) -> String:
	if _list == null:
		return ""
	var row := _list.get_node_or_null("row_" + id)
	if row == null:
		return ""
	var hb := row.get_child(0) as Control
	if hb == null:
		return ""
	## 按名字取状态标签：行尾可能挂着「新」胶囊（person_unread），不能再按最后一位猜。
	var st := hb.get_node_or_null("state") as Label
	return st.text if st != null else ""
