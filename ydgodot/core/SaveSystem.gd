class_name SaveSystem
extends RefCounted
## 快照 / 撤销栈 / 案件存档（对齐 Web `02-state.js` + `16-cases.js`）
##
## 快照只装「玩家玩出来的运行时态」：节点（含位置 / 点亮 / 钉住 / 零件 / 收纳去向）、
## 边、已探索 / 已捕获 / 已试、TEC 进度、折叠、五感阵列、已达成结局、时刻与花园。
## 人物档案备注属于「玩家知识」，但需要跨读档保留，故单独存 notes；撤销时不回滚。
## 可重算的 hidden 不存。
##
## 存档路径固定为 `user://tec_case_<id>.save`；撤销栈最多 60 步。

const FORMAT := 1
const HISTORY_MAX := 60
const SAVE_PREFIX := "user://tec_case_"
const SAVE_SUFFIX := ".save"
const BAD_PATH_CHARS := ["\\", "/", ":", "*", "?", "\"", "<", ">", "|"]

var graph: GraphState
var case_id: String = ""
var path: String = ""
var history: Array = []
var last_error: String = ""
## F4：最近一次已入账 / 已写盘的快照 JSON。提交判脏不再序列化 before 与 current 两份，
## 只序列化 current 一次并与它比较；自动写盘可直接复用这份字符串。
var last_json := ""
var pending_json := ""
## F4 基准：快照 / JSON 序列化次数（测试用）。
var dbg_snapshot_calls := 0
var dbg_json_calls := 0


func _init(p_graph: GraphState, p_case_id: String = "", p_path: String = "") -> void:
	graph = p_graph
	case_id = p_case_id
	path = p_path if p_path != "" else save_path_for(case_id)


static func save_path_for(id: String) -> String:
	var safe := id.strip_edges()
	if safe == "":
		safe = "unknown"
	for ch in BAD_PATH_CHARS:
		safe = safe.replace(ch, "_")
	return SAVE_PREFIX + safe + SAVE_SUFFIX


# ── 快照 ────────────────────────────────────────────────────────────────

func snapshot() -> Dictionary:
	dbg_snapshot_calls += 1
	var nodes_out := {}
	for key in graph.nodes.keys():
		var item: Dictionary = graph.node(String(key)).to_dict()
		var where := String(graph.stored.get(key, ""))
		item["stored"] = where != ""
		item["storedIn"] = where
		nodes_out[key] = item
	return {
		"format": FORMAT,
		"caseId": case_id,
		"nodes": nodes_out,
		"edges": graph.edges.duplicate(true),
		"explored": graph.explored.keys(),
		"captured": graph.captured.keys(),
		"tried": graph.tried.keys(),
		"talkProg": graph.talk_prog.duplicate(true),
		"tecProg": graph.tec_prog.duplicate(true),
		"lastScene": graph.last_scene,
		"collapsed": graph.collapsed.keys(),
		"time": graph.time,
		"cardSeen": graph.card_seen.duplicate(true),
		"debuted": graph.debuted.duplicate(true),
		"mentioned": graph.mentioned.duplicate(true),
		"personUnread": graph.person_unread.duplicate(true),
		"personBadgeNew": graph.person_badge_new,
		"matrix": _matrix_copy(),
		"endings": graph.endings.keys(),
		"garden": graph.garden.duplicate(true),
		"notes": graph.notes.duplicate(true),
		"claims": graph.claims.duplicate(true),
		"confirmedFields": graph.confirmed_fields.duplicate(true),
	}


func snapshot_json() -> String:
	dbg_json_calls += 1
	return JSON.stringify(snapshot())


## 把快照写回当前 GraphState（原地恢复，外部持有的 graph 引用继续有效）。
## `keep_knowledge` 只给撤销用：玩家知识（unread / cardSeen / debuted）以**当前值**为准，
## 不让撤销把「已经看过 / 已经认识」退回旧档（S8）。普通读档仍按存档里的知识恢复。
func restore(s: Dictionary, keep_knowledge := false) -> bool:
	last_error = ""
	if s.is_empty() or not (s.get("nodes") is Dictionary):
		last_error = "快照缺少 nodes"
		return false
	## S15：格式号只写不校验会导致未来旧档被按新格式静默解析。
	## 缺省 / 老档按当前格式读；比当前新的版本明确拒绝。
	var fmt := int(s.get("format", FORMAT))
	if fmt > FORMAT:
		last_error = "存档格式过新：%d（当前支持 %d）" % [fmt, FORMAT]
		return false
	## 撤销时玩家知识以当前值为准，必须在清空图之前抓取。
	var knowledge := _knowledge_now() if keep_knowledge else {}
	_reset_graph()
	graph.time = String(s.get("time", "present"))
	graph.garden = {"seed": false, "plots": []}
	graph.selected = ""
	graph.last_scene = String(s.get("lastScene", s.get("last_scene", "")))
	graph.matrix_state.reset()

	_restore_nodes(s["nodes"])
	_restore_edges(s.get("edges", []))
	_restore_flags(s)
	_restore_garden(s)
	_restore_notes(s, keep_knowledge)
	_restore_persona(s)
	if keep_knowledge:
		_merge_knowledge(knowledge)
	_prune_confirmed_claims()

	graph.recompute_hidden()
	## 图已被替换：下一次提交必须重新建立基准，不能拿旧 JSON 判「没变」。
	last_json = ""
	return true


func _reset_graph() -> void:
	graph.nodes.clear()
	graph.edges.clear()
	graph.explored.clear()
	graph.captured.clear()
	graph.tec_prog.clear()
	graph.collapsed.clear()
	graph.stored.clear()
	graph.endings.clear()
	graph.tried.clear()
	graph.claims.clear()
	graph.confirmed_fields.clear()
	graph.talk_prog.clear()
	graph.card_seen.clear()
	graph.debuted.clear()
	graph.mentioned.clear()
	graph.person_unread.clear()
	graph.person_badge_new = false


func _knowledge_now() -> Dictionary:
	var unread := {}
	for raw_key in graph.nodes.keys():
		unread[String(raw_key)] = graph.node(String(raw_key)).unread
	return {
		"card_seen": graph.card_seen.duplicate(true),
		"debuted": graph.debuted.duplicate(true),
		"mentioned": graph.mentioned.duplicate(true),
		"person_unread": graph.person_unread.duplicate(true),
		"person_badge_new": graph.person_badge_new,
		"unread": unread,
		"confirmed": graph.confirmed_fields.duplicate(true),
	}


func _restore_nodes(raw_nodes: Dictionary) -> void:
	for raw in raw_nodes.values():
		if not (raw is Dictionary):
			continue
		## 旧档归一化统一走 NodeState：缺字段补默认、类型纠偏、未知字段留底。
		var ns := NodeState.from_dict(raw)
		var key := ns.key
		if key == "":
			key = graph.key_of(ns.kind, ns.id)
		if key == ":":
			continue
		ns.key = key
		var where := ns.stored_in
		## 旧档兼容：时刻曾有「收进档案」的 ARCHIVE 收纳态，现已改为时刻总目录
		## （发现即入档、没有收纳动作）。读档时丢掉这份残留，节点本身保留。
		if where != "" and where != GraphState.ARCHIVE:
			graph.stored[key] = where
		elif where == GraphState.ARCHIVE:
			ns.stored_in = ""
		if ns.captured:
			graph.captured[ns.id] = true
		graph.nodes[key] = ns


func _restore_edges(raw_edges) -> void:
	for raw_edge in _as_array(raw_edges):
		if not (raw_edge is Dictionary):
			continue
		var e: Dictionary = raw_edge
		var a := String(e.get("a", ""))
		var b := String(e.get("b", ""))
		if a == "" or b == "" or not graph.nodes.has(a) or not graph.nodes.has(b):
			continue
		graph.edges.append({
			"a": a, "b": b,
			"rel": String(e.get("rel", e.get("kind", "entity"))),
		})


func _restore_flags(s: Dictionary) -> void:
	for id in _as_array(s.get("explored", [])):
		graph.explored[String(id)] = true
	for id in _as_array(s.get("captured", [])):
		graph.captured[String(id)] = true
	for id in _as_array(s.get("tried", [])):
		graph.tried[String(id)] = true
	var tec_in = s.get("tecProg", s.get("tec_prog", {}))
	if tec_in is Dictionary:
		for key in (tec_in as Dictionary).keys():
			graph.tec_prog[String(key)] = int((tec_in as Dictionary)[key])
	var talk_in = s.get("talkProg", {})
	if talk_in is Dictionary:
		for key in (talk_in as Dictionary).keys():
			graph.talk_prog[String(key)] = int((talk_in as Dictionary)[key])
	for id in _as_array(s.get("collapsed", [])):
		graph.collapsed[String(id)] = true
	var seen_in = s.get("cardSeen", {})
	if seen_in is Dictionary:
		for key in (seen_in as Dictionary).keys():
			graph.card_seen[String(key)] = bool((seen_in as Dictionary)[key])
	var debuted_in = s.get("debuted", {})
	if debuted_in is Dictionary:
		for key in (debuted_in as Dictionary).keys():
			graph.debuted[String(key)] = bool((debuted_in as Dictionary)[key])
	var mentioned_in = s.get("mentioned", {})
	if mentioned_in is Dictionary:
		for key in (mentioned_in as Dictionary).keys():
			graph.mentioned[String(key)] = String((mentioned_in as Dictionary)[key])
	var unread_people = s.get("personUnread", {})
	if unread_people is Dictionary:
		for key in (unread_people as Dictionary).keys():
			graph.person_unread[String(key)] = bool((unread_people as Dictionary)[key])
	graph.person_badge_new = bool(s.get("personBadgeNew", false))


func _restore_garden(s: Dictionary) -> void:
	var garden_in = s.get("garden", null)
	if garden_in is Dictionary:
		graph.garden_state.from_dict(garden_in)
	elif _as_array(s.get("endings", [])).has("TRUE_E"):
		# P2.5 老档迁移：走完真名但存档还没有 garden 字段 → 补一枚种子
		graph.garden_state.reset()
		graph.garden_state.set_seed(true)


## 人物档案卡备注：读档按存档恢复；撤销（keep_knowledge）保持当前值不覆盖。
func _restore_notes(s: Dictionary, keep_knowledge: bool) -> void:
	if keep_knowledge:
		return
	graph.notes.clear()
	var notes_in = s.get("notes", {})
	if notes_in is Dictionary:
		for key in (notes_in as Dictionary).keys():
			graph.notes[String(key)] = String((notes_in as Dictionary)[key])


func _restore_persona(s: Dictionary) -> void:
	var matrix_in = s.get("matrix", {})
	if matrix_in is Dictionary:
		graph.matrix_state.from_dict(matrix_in)
	for id in _as_array(s.get("endings", [])):
		graph.endings[String(id)] = true
	var claims_in = s.get("claims", {})
	if claims_in is Dictionary:
		for pid in (claims_in as Dictionary).keys():
			var row = (claims_in as Dictionary)[pid]
			if row is Dictionary:
				graph.claims[String(pid)] = (row as Dictionary).duplicate(true)
	var confirmed_in = s.get("confirmedFields", {})
	if confirmed_in is Dictionary:
		for pid in (confirmed_in as Dictionary).keys():
			var row = (confirmed_in as Dictionary)[pid]
			if row is Dictionary:
				graph.confirmed_fields[String(pid)] = (row as Dictionary).duplicate(true)


## S8：撤销时用**当前值**合并知识，而不是让快照覆盖；
## 当前值里显式 false 的条目也照样覆盖（与 Web 的 Object.assign 同口径）。
func _merge_knowledge(knowledge: Dictionary) -> void:
	var card_seen: Dictionary = knowledge.get("card_seen", {})
	for key in card_seen.keys():
		graph.card_seen[String(key)] = bool(card_seen[key])
	var debuted: Dictionary = knowledge.get("debuted", {})
	for key in debuted.keys():
		graph.debuted[String(key)] = bool(debuted[key])
	## 读到过名字也是玩家知识：撤销能把节点倒回去，不能把「见过这个名字」倒掉。
	var mentioned: Dictionary = knowledge.get("mentioned", {})
	for key in mentioned.keys():
		if not graph.mentioned.has(String(key)):
			graph.mentioned[String(key)] = String(mentioned[key])
	var person_unread: Dictionary = knowledge.get("person_unread", {})
	for key in person_unread.keys():
		graph.person_unread[String(key)] = bool(person_unread[key])
	graph.person_badge_new = bool(knowledge.get("person_badge_new", false))
	var unread: Dictionary = knowledge.get("unread", {})
	for key in unread.keys():
		if graph.nodes.has(key):
			graph.node(String(key)).unread = bool(unread[key])
	## 已盖章字段是玩家知识：撤销能把主张与节点倒回去，但不能把章倒掉。
	graph.confirmed_fields = (knowledge.get("confirmed", {}) as Dictionary).duplicate(true)


## 已盖章字段不应该再留一条待核对主张（旧档 / 撤销交叉时可能出现）。
func _prune_confirmed_claims() -> void:
	for pid in graph.confirmed_fields.keys():
		for fid in (graph.confirmed_fields[pid] as Dictionary).keys():
			graph.clear_claim(String(pid), String(fid))


func restore_json(text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		last_error = "存档不是 JSON 对象"
		return false
	return restore(parsed as Dictionary)


func _matrix_copy() -> Dictionary:
	return graph.matrix_state.to_dict()


func _as_array(value) -> Array:
	return value if value is Array else []


# ── 撤销栈 ──────────────────────────────────────────────────────────────

func push_history(snap: Dictionary = {}) -> void:
	var s := snap if not snap.is_empty() else snapshot()
	history.append(s.duplicate(true))
	while history.size() > HISTORY_MAX:
		history.pop_front()


func push_history_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	history.append(snap)
	while history.size() > HISTORY_MAX:
		history.pop_front()


func can_undo() -> bool:
	return not history.is_empty()


func undo() -> bool:
	if history.is_empty():
		return false
	return restore(history.pop_back() as Dictionary, true)


func clear_history() -> void:
	history.clear()


# ── 磁盘存档 ────────────────────────────────────────────────────────────

func save_to_disk(p_path: String = "") -> bool:
	last_error = ""
	var target := p_path if p_path != "" else path
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		last_error = "无法写入 %s（错误 %d）" % [target, FileAccess.get_open_error()]
		return false
	var snap := snapshot()
	last_json = JSON.stringify(snap)
	var text := JSON.stringify(snap, "\t")
	f.store_string(text)
	f.close()
	pending_json = ""
	return true


## 自动写盘：复用 `_commit` 已经算好的 JSON，避免第三次 snapshot + stringify。
func flush_pending(p_path: String = "") -> bool:
	if pending_json == "":
		return save_to_disk(p_path)
	last_error = ""
	var target := p_path if p_path != "" else path
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		last_error = "无法写入 %s（错误 %d）" % [target, FileAccess.get_open_error()]
		return false
	f.store_string(pending_json)
	f.close()
	last_json = pending_json
	pending_json = ""
	return true


func load_from_disk(p_path: String = "") -> bool:
	last_error = ""
	var target := p_path if p_path != "" else path
	if not FileAccess.file_exists(target):
		last_error = "存档不存在：%s" % target
		return false
	var f := FileAccess.open(target, FileAccess.READ)
	if f == null:
		last_error = "无法读取 %s（错误 %d）" % [target, FileAccess.get_open_error()]
		return false
	var text := f.get_as_text()
	f.close()
	if not restore_json(text):
		return false
	history.clear()
	last_json = ""
	pending_json = ""
	return true


func has_save(p_path: String = "") -> bool:
	return FileAccess.file_exists(p_path if p_path != "" else path)


func clear_save(p_path: String = "") -> void:
	var target := p_path if p_path != "" else path
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
