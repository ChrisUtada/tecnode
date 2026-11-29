class_name GraphState
extends RefCounted
## 画布图状态（纯逻辑，不依赖场景树 —— 无头测试可直接 new）
##
## 与 Web 版 `02-state.js` 的最小同构子集：节点表 / 边表 / 已探索 / 已捕获 / 点亮 / 分析进度。
## P0 只保留切片需要的字段；P1 补齐快照、撤销栈、收纳、时间档等。

## P2：卡片尺寸收进 8px 网格。场景 160×56、实体 128×48 ——
## 视觉框（NodeCard 的 position + 8px PAD）落在网格上时，卡片本身也正好对齐。
const SCENE_W := 160.0
const SCENE_H := 56.0
const ENT_W := 128.0
const ENT_H := 48.0

const PRESENT_TIME := "present"
const MEM_CAST_DX := 60.0
const MEM_CAST_DY := 150.0
const MEM_CAST_STEP := 96.0

var case_def: CaseLoader

## ── 领域状态 ────────────────────────────────────────────────────────
## 批次 4 起，时间轴 / 推演桌布 / 人物档案 / 花园各自持有数据；
## GraphState 保留同名属性作为**兼容视图**，存档字段与外部调用点都不变。
var timeline: TimelineState = TimelineState.new()
var matrix_state: MatrixState = MatrixState.new()
var persona: PersonaState = PersonaState.new()
var garden_state: GardenState = GardenState.new()

## 兼容视图：`graph.time` / `graph.matrix` 等仍是原来的字典 / 字符串。
var time: String:
	get:
		return timeline.time
	set(value):
		timeline.time = value
var card_seen: Dictionary:
	get:
		return timeline.card_seen
	set(value):
		timeline.card_seen = value
var debuted: Dictionary:
	get:
		return timeline.debuted
	set(value):
		timeline.debuted = value
## 名册行「新」角标：首次进列表置位，点开档案卡清除（随 timeline 存档）。
var person_unread: Dictionary:
	get:
		return timeline.person_unread
	set(value):
		timeline.person_unread = value
## 人物 app 图标「新」：有新人进列表亮，打开名册窗清（与行尾角标解耦）。
var person_badge_new: bool:
	get:
		return timeline.person_badge_new
	set(value):
		timeline.person_badge_new = value
var matrix: Dictionary:
	get:
		return matrix_state.slots
	set(value):
		matrix_state.slots = value
var endings: Dictionary:
	get:
		return matrix_state.endings
	set(value):
		matrix_state.endings = value
var notes: Dictionary:
	get:
		return persona.notes
	set(value):
		persona.notes = value
var claims: Dictionary:
	get:
		return persona.claims
	set(value):
		persona.claims = value
var confirmed_fields: Dictionary:
	get:
		return persona.confirmed_fields
	set(value):
		persona.confirmed_fields = value
var talk_prog: Dictionary:
	get:
		return persona.talk_prog
	set(value):
		persona.talk_prog = value
var garden: Dictionary:
	get:
		return garden_state.data
	set(value):
		garden_state.from_dict(value)

## 「纸面提及」：{人物 id: 首次读到的场景/容器 id}。名字出现在文本里、但 debut 不在该处 ⇒
## 不建画布卡，只进人物记录（名册 + 档案卡）。与 `debuted` 分开：后者才是「真正遇到」。
var mentioned: Dictionary = {}
var nodes: Dictionary = {}        # key -> {key, kind, id, label, x, y, lit, home_scene, pinned, bag_from}
var edges: Array = []             # {a: key, b: key, rel: "entity"|"move"|"cond"}
var explored: Dictionary = {}     # 容器 id -> true（场景与容器物品共用）
var captured: Dictionary = {}     # clue id -> true
var tec_prog: Dictionary = {}     # scene id -> 已分析条数
var collapsed: Dictionary = {}    # 容器 id -> true（展开过又收起）
var stored: Dictionary = {}       # node key -> 收纳去向（"BAG" / "LEDGER" / "MATRIX" / 场景 id）
var hidden: Dictionary = {}       # node key -> true（被更高层级的动作隐藏）
var tried: Dictionary = {}        # "tool>target" -> true（失败组合的痕迹，Web 的 tried）
var selected: String = ""
var last_scene: String = ""
## 因果追踪（SYS_LOGS）的条目：{text, kind}，kind ∈ "" / "sys" / "warn" / "err" / "cap" / "act"。
## **不进快照**、不随撤销回滚 —— 对齐 Web：日志是 DOM 节点，重来 / 换案才清（17-boot.js:20）。
var logs: Array = []
## F6：日志历史上限。超出后从最旧开始丢，避免长局把 ScrollContainer 撑成无限 DOM。
const LOG_MAX := 200

## 名册常驻成员（Web `ROSTER_PINNED`）：一进游戏就在册，不靠「已结识」判定；
## 两者都没有画布节点，点一行 = 打开人物档案卡。
const ROSTER_PINNED := ["CHARS_TEC", "CHARS_EXEC"]
## 调查员（玩家自己）不是 CharDef，名册与档案卡共用这个 id 作 notes key。
const INVESTIGATOR_ID := "INVESTIGATOR"
const ROSTER_PINNED_TAG := {"CHARS_TEC": "助手窗", "CHARS_EXEC": "推演"}
const ROSTER_PINNED_NAME := {"CHARS_EXEC": "执行者"}
const ROSTER_PINNED_DESC := {"CHARS_EXEC": "推演桌布中央的执行者，长按 2.5 秒执行推演。"}

## 三个收纳落点（与 Web 版 06-storage.js / 12-panels.js / 13-matrix.js 同名）
const BAG := "BAG"                # 物品：收物与词
const LEDGER := "LEDGER"          # 证据：只收证
const MATRIX := "MATRIX"          # 推演桌布：归位的证
## 档案：收「时刻节点」。时刻不是现场的一部分，用不到时就收进档案，
## 要回顾再从档案取出放回画布 —— 与袋 / 册同一套收纳语义。
const ARCHIVE := "ARCHIVE"

## 五感顺序与显示名以 MatrixState.SENSES / SENSE_NAMES 为唯一来源。


func _init(p_case: CaseLoader) -> void:
	case_def = p_case
	_blank_matrix()


func _blank_matrix() -> void:
	matrix_state.reset()


## 数据侧的 [loc:SCENES_0602] 与画布侧的 time:SCENES_0602 必须收敛到同一个键。
## 这是 GraphState 的「nodeKeyOfRef」边界：凡是从引用推节点键的地方都走这里。
func normalize_kind(kind: String, id: String) -> String:
	if kind == "scene":
		kind = "loc"
	if kind == "clue" or kind == "data":
		kind = "evidence"
	if kind == "loc" and case_def != null:
		## 时间档优先（它的 id 也在 scenes 表）。其余若 id 实为容器物品（抽屉 / 暗格 /
		## 尸体等由 loc 迁到 item），统一收敛到 item，让所有 scene_key / key_of("loc") 调用点自动适配。
		if case_def.is_time_id(id):
			return "time"
		if case_def.item_of(id) != null and case_def.scene_of(id) == null:
			return "item"
	return kind


static func is_scene_kind(kind: String) -> bool:
	return kind == "loc" or kind == "time" or kind == "scene"


func key_of(kind: String, id: String) -> String:
	return "%s:%s" % [normalize_kind(kind, id), id]


func scene_key(id: String) -> String:
	return key_of("loc", id)


func has(kind: String, id: String) -> bool:
	return nodes.has(key_of(kind, id))


func node(key: String) -> NodeState:
	var value = nodes.get(key)
	if value is NodeState:
		return value
	if value is Dictionary:
		## 兼容入口：测试 / 旧调用若直接塞了字典，就地升级成实体。
		var upgraded := NodeState.from_dict(value)
		nodes[key] = upgraded
		return upgraded
	return NodeState.new()


func add_node(kind: String, id: String) -> NodeState:
	kind = normalize_kind(kind, id)
	var key := key_of(kind, id)
	if nodes.has(key):
		return node(key)
	## 字段名 / 类型 / 默认值只在 NodeState 里写一次。
	## -1 = **还没落过位**。布局只给「未落位」的节点播种，已落位的一律保留
	## （Web 用 `x == null` 判同一件事；Godot 的 Dictionary 没法存 null 语义的 float）
	var ns := NodeState.make_new(kind, id, key, case_def.label_of(kind, id))
	ns.pinned = false     # 钉住：折叠容器时不跟着藏（Web 版右键钉住）
	ns.bag_from = ""      # 进袋前的来源容器 id（袋清单标注「来自 ×××」）
	ns.installed = {}     # 装在本节点上的零件（item id -> true）
	ns.captured = kind == "evidence" and captured.has(id)
	ns.fresh = false      # 本次新出现（档案 / 卡片的「新」角标）
	ns.unread = false     # 玩家还没点过它
	if kind == "evidence":
		var ev := case_def.evidence_of(id) if case_def != null else null
		## 证据是玩家已经拿到的知识，不随时刻 / 折叠容器消失。
		ns.apply_evidence(ev, captured.has(id))
	## 时间节点是**画布上的常驻根**：切到哪一档都要在，也不能被折叠容器藏掉。
	## （位置 / 拖动与其它节点同规则，交给布局，不另设「时间轴」）
	if kind == "time":
		ns.always_visible = true
	nodes[key] = ns
	return ns


func link(a: String, b: String, rel: String) -> void:
	if a == b:
		return
	for e in edges:
		if e["rel"] == rel and ((e["a"] == a and e["b"] == b) or (e["a"] == b and e["b"] == a)):
			return
	edges.append({"a": a, "b": b, "rel": rel})


func has_edge(a: String, b: String, rel: String = "") -> bool:
	for e in edges:
		if rel != "" and e["rel"] != rel:
			continue
		if (e["a"] == a and e["b"] == b) or (e["a"] == b and e["b"] == a):
			return true
	return false


## 删节点（连同它的边）—— 对齐 Web 的 deleteNode
func delete_node(key: String) -> bool:
	if not nodes.has(key):
		return false
	var gone_id := node(key).id
	nodes.erase(key)
	hidden.erase(key)
	stored.erase(key)
	## 删掉的容器不能留下 collapsed 记账：否则同 id 再出现 / 子节点还在时会被旧状态藏掉。
	if gone_id != "":
		collapsed.erase(gone_id)
	var kept: Array = []
	for e in edges:
		if e["a"] != key and e["b"] != key:
			kept.append(e)
	edges = kept
	## 删掉节点后，「试过」虚线键也要一起清；否则节点日后再出现会带着旧虚线还魂。
	for raw in tried.keys():
		var pair := String(raw).split(">", false, 1)
		if pair.size() == 2 and (pair[0] == key or pair[1] == key):
			tried.erase(raw)
	return true


## 工具是不是「可复用」（config.reusableTools）—— 可复用的工具用完不消失
func is_reusable_tool(id: String) -> bool:
	if case_def == null or case_def.case_def == null:
		return false
	for it in case_def.case_def.reusable_tools:
		if it != null and it.id == id:
			return true
	return false


func neighbors(key: String) -> Array:
	var out: Array = []
	for e in edges:
		if e["a"] == key:
			out.append(e["b"])
		elif e["b"] == key:
			out.append(e["a"])
	return out


## 展开一个场景：建容器节点 + 正文里点名的实体（item / char / clue / 互通的 loc）。
## 幂等；返回本次新建的 key 列表。
## 展开一个场景：建容器节点 + 把**资源里那四栏节点**摆上桌面。
## 幂等；返回本次新建的 key 列表。
##
## ⚠ 节点清单**只读** `SceneDef.node_items / node_chars / node_locs / node_clues`，
## 绝不解析 `content`。正文随便改、标签删干净，画布上该有的东西一个不少；
## 要让某个东西出现在场景里，就去 Godot 检查器里加进那四栏。
func reveal_scene(sid: String) -> Array:
	var s := case_def.scene_of(sid)
	if s == null:
		return []
	var fresh: Array = []
	## 「新」角标只给首次出现的节点：宿主卡若已在画布上（双击展开的场景），
	## 玩家按下时清过的角标不能被这里重新点亮 —— Web ensureNode 对已存在节点原样返回。
	var host_existed := has("loc", sid)
	var sn := add_node("loc", sid)
	if not explored.has(sid):
		fresh.append(sn.key)
		if not host_existed:
			mark_fresh(sn.key)
	explored[sid] = true
	last_scene = sid

	for tag in case_def.nodes_of_scene(s):
		var kind: String = tag["kind"]
		var id: String = tag["id"]
		## 文本提及 ≠ 遇到：只有 debut 正是这一处的人物才建画布卡。
		## 访客记录里写到的朱穗（debut 7/4）、傅柏（debut 6/2）只记「纸面提及」，
		## 进人物记录，不在 7/5 的桌面上凭空冒出人物卡。
		if kind == "char" and char_debut(id) != sid:
			note_mention(id, sid)
			continue
		var existed := has(kind, id)
		var n := add_node(kind, id)
		## 场景 / 时间点通过 `node_locs` 连过来是「通路」，不是「被场景装下」。
		## 若把目的地场景的 home_scene 写成当前场景，会和反向通路组成环，
		## 两边都折叠时会互相隐藏，最后整张画布清空。
		_assign_home(n, sn.key)
		if not existed:
			fresh.append(n.key)
			mark_fresh(n.key)
		if kind == "char":
			meet_char_at(id, sid)         # 这个场景正是 debut 点的，此刻置位
		link(sn.key, n.key, "move" if is_scene_kind(n.kind) else "entity")
	return fresh


# ── 容器（场景 / 书桌这类能倒出东西的物品）──────────────────────────────

## 是不是「容器」：场景，或**节点清单非空**的物品（书桌 / 抽屉 / 垃圾桶）。
## 早先按「content 里有没有标签」判，结果正文一改写，书桌就不是容器了 ——
## 现在只看显式清单。
func is_container(kind: String, id: String) -> bool:
	var k := normalize_kind(kind, id)
	if k == "loc" or k == "time":
		return case_def.scene_of(id) != null
	if k != "item":
		return false
	var it := case_def.item_of(id)
	return it != null and case_def.nodes_of_item(it).size() > 0


func container_content(kind: String, id: String) -> String:
	var k := normalize_kind(kind, id)
	if k == "loc" or k == "time":
		var s := case_def.scene_of(id)
		return s.content if s != null else ""
	var it := case_def.item_of(id)
	return it.content if it != null else ""


## 展开任意容器（场景或容器物品）：长出它 content 里点名的实体，连 entity 边。
## 与 reveal_scene 的唯一区别：容器本身不一定是 loc。幂等，返回新 key 列表。
func reveal_container(kind: String, id: String) -> Array:
	if not is_container(kind, id):
		return []
	var fresh: Array = []
	var host_key := key_of(kind, id)
	## 同 reveal_scene：宿主卡已存在时（双击展开容器）不重新点亮玩家清过的角标。
	var host_existed := nodes.has(host_key)
	var host := add_node(kind, id)
	if not explored.has(id):
		fresh.append(host.key)
		if not host_existed:
			mark_fresh(host.key)
	explored[id] = true
	collapsed.erase(id)

	for tag in case_def.container_nodes(kind, id):
		var k: String = tag["kind"]
		var cid: String = tag["id"]
		## 与 reveal_scene 同口径：debut 不在此处的只是文本提及，不建卡。
		if k == "char" and char_debut(cid) != id:
			note_mention(cid, id)
			continue
		var existed := has(k, cid)
		var n := add_node(k, cid)
		## 同 reveal_scene：`node_locs` 是通路，不是归属。书桌的 node_locs 里
		## 回指花园，不能把花园的 home_scene 改成书桌，否则折叠会成环。
		_assign_home(n, host_key)
		if not existed:
			fresh.append(n.key)
			mark_fresh(n.key)
		if k == "char":
			meet_char_at(cid, id)
		link(host_key, n.key, "move" if is_scene_kind(n.kind) else "entity")
	return fresh


## 写入归属前先做环检查：容器自己不能是子节点的后代。
## 例：书桌 node_locs 指回花园（通路），垃圾桶 node_items 又写了书桌（上下文提及），
## 若直接写 home_scene 会得到「书桌属于垃圾桶、垃圾桶属于书桌」，折叠时互相藏光。
func _assign_home(n: NodeState, host_key: String) -> void:
	if n.home_scene != "":
		return
	if is_scene_kind(n.kind):
		return
	if _home_would_cycle(n.key, host_key):
		return
	var host := node(host_key)
	if host.is_empty():
		return
	n.home_scene = host.id


func _home_would_cycle(child_key: String, host_key: String) -> bool:
	if child_key == host_key:
		return true
	var cursor := host_key
	var seen := {}
	while cursor != "":
		if cursor == child_key:
			return true
		if seen.has(cursor):
			return true
		seen[cursor] = true
		var host := node(cursor)
		if host.is_empty():
			return false
		var home_id := host.home_scene
		if home_id == "":
			return false
		cursor = _key_of_id(home_id)
	return false


func _key_of_id(id: String) -> String:
	for k in nodes.keys():
		if node(String(k)).id == id:
			return String(k)
	return ""


## 折叠：把容器自己标记为「已收起」（画面上保留节点，内容不再展开）
func collapse(id: String) -> void:
	collapsed[id] = true
	recompute_hidden()


func uncollapse(id: String) -> void:
	collapsed.erase(id)
	recompute_hidden()


func is_collapsed(id: String) -> bool:
	return collapsed.has(id)


# ── 收纳 / 隐藏 ────────────────────────────────────────────────────────

func store(key: String, where: String) -> void:
	stored[key] = where


func take(key: String) -> String:
	var where := String(stored.get(key, ""))
	if where == MATRIX:
		_remove_from_matrix(node(key).id)
	stored.erase(key)
	hidden.erase(key)
	return where


func set_hidden(key: String, on: bool) -> void:
	if on:
		hidden[key] = true
	else:
		hidden.erase(key)


func is_visible(key: String) -> bool:
	return not hidden.has(key) and not stored.has(key) and nodes.has(key)


func mark_fresh(key: String) -> void:
	var n := node(key)
	if n.is_empty():
		return
	n.fresh = true
	n.unread = true


## 玩家点过这个节点 ⇒ 摘掉「新」角标（Web 的 clearFresh）
func clear_fresh(key: String) -> void:
	var n := node(key)
	if n.is_empty():
		return
	n.fresh = false
	n.unread = false


## 入场动画的一次性消费：只摘 fresh（pop 的来源），unread 还在
##（「新」角标要等玩家点过节点才摘，与 Web 的 n.unread / n.fresh 双轨一致）
func consume_fresh(key: String) -> void:
	var n := node(key)
	if n.is_empty():
		return
	n.fresh = false


func has_unread(key: String) -> bool:
	return node(key).unread


# ── 时间轴 / 时刻图层 / 登场门控（对齐 Web 03-utils.js）─────────────────

## 某时刻的节点集由回忆数据派生：该 when 下所有 where 地点 + who 人物。
## present 返回 null = 全显，不做时间过滤。
func time_stage_keys(t: String):
	if t == PRESENT_TIME:
		return null
	var keys: Array = []
	for m in case_def.memories_for(t):
		if m.where != null and not keys.has(scene_key(CaseLoader.ref_id(m.where))):
			keys.append(scene_key(CaseLoader.ref_id(m.where)))
		if m.who != null and not keys.has(key_of("char", m.who.id)):
			keys.append(key_of("char", m.who.id))
	return keys


## 时间轴各档：present 在首位，其余按 config.memoryScenes 顺序。
func timeline_stages() -> Array:
	var out: Array = [
		{"id": PRESENT_TIME, "label": case_def.now_label(), "keys": null},
	]
	for sid in case_def.memory_scene_ids():
		out.append({
			"id": sid,
			"label": case_def.scene_title(String(sid)),
			"keys": time_stage_keys(String(sid)),
		})
	return out


func current_stage() -> Dictionary:
	var stages := timeline_stages()
	for s in stages:
		if String(s["id"]) == time:
			return s
	return stages[0]


## 已经获得的时刻：画布上已有该时刻节点，或已探索过它。
func timeline_known() -> Array:
	var out: Array = []
	for sid in case_def.memory_scene_ids():
		var id := String(sid)
		if nodes.has(scene_key(id)) or explored.has(id):
			out.append(id)
	return out


func time_label_of(t: String = "") -> String:
	return case_def.time_label_of(t if t != "" else time)


func mem_place_of(t: String) -> SceneDef:
	return case_def.mem_place_of(t)


## 时间可见性：当前时刻的节点集里没有它 ⇒ 不可见；present 档全通过。
func visible_now(n: NodeState) -> bool:
	if n.is_empty():
		return false
	var st := current_stage()
	var keys = st.get("keys", null)
	return keys == null or (keys as Array).has(n.key)


func char_debut(id: String) -> String:
	var c := case_def.char_of(id)
	return CaseLoader.ref_id(c.debut) if c != null and c.debut != null else ""


func char_debuted(id: String) -> bool:
	if char_debut(id) == "":
		return true
	return timeline.has_debuted(id)


## 记一次「纸面提及」（幂等，只留首次来源）。已登场的人不再记 —— 记录的用途是
## 给「还没遇到但读到过」的人一个人物记录入口，遇到之后由 debuted 接管。
func note_mention(id: String, sid: String) -> void:
	if id == "" or sid == "" or char_debuted(id):
		return
	if not mentioned.has(id):
		mentioned[id] = sid
	## 首次进名册（纸面提及）→ 行尾挂「新」。已看过的不复活。
	timeline.mark_person_unread(id)


## 只在文本里见过、还没在 debut 处遇到（名册状态词 / 档案卡口径用）。
func mentioned_only(id: String) -> bool:
	return mentioned.has(id) and not char_debuted(id)


## 首次读到这个名字的场景 id（档案卡「首次记录」行用）。
func mention_source(id: String) -> String:
	return String(mentioned.get(id, ""))


## 到达 debut（幂等）：展开场景 / 进入回忆时刻时调用。
func meet_char_at(id: String, sid: String) -> void:
	if char_debut(id) != sid:
		return
	var first_time := not timeline.has_debuted(id)
	timeline.debut(id)
	## 真正遇到 = 首次进名册，同样挂「新」（幂等：已看过的不复活）。
	if first_time:
		timeline.mark_person_unread(id)


## 点开人物档案卡即视为查看过，清掉名册行的「新」。
func mark_person_seen(id: String) -> void:
	timeline.mark_person_seen(id)


func person_is_unread(id: String) -> bool:
	return timeline.person_is_unread(id)


## 打开人物名册窗：图标「新」清除（行尾角标不动，各自点开档案卡才清）。
func mark_people_badge_seen() -> void:
	timeline.person_badge_new = false


## 人物对话队列（对齐 Web `charTalkQueue`）：基础 talkQueue + 他 **当前所在场景** 的 sceneTalks。
## 队列里的空行会被剔掉 —— 与 Web 的 `filter(Boolean)` 同口径。
func char_talk_queue(id: String) -> Array:
	var out: Array = []
	var c := case_def.char_of(id)
	if c == null:
		return out
	for line in c.talk_queue:
		if String(line) != "":
			out.append(String(line))
	var home := ""
	var n := node(key_of("char", id))
	if not n.is_empty():
		home = n.home_scene
	if home == "":
		return out
	for st in c.scene_talks:
		if st == null or st.scene == null or CaseLoader.ref_id(st.scene) != home:
			continue
		for line in st.lines:
			if String(line) != "":
				out.append(String(line))
	return out


## 名册进度：{prog, total}。有节点按真实结算，没有节点时 prog = 0。
## talk_prog 的键是**节点 key**（`char:ID`），不是裸 id —— 取错就会永远读到 0。
func char_progress(id: String) -> Dictionary:
	var key := key_of("char", id)
	var prog := int(talk_prog.get(key, 0)) if nodes.has(key) else 0
	return {"prog": prog, "total": char_talk_queue(id).size()}


## 名册收录：常驻成员在前 + 已结识的角色 + 仅在文本里读到过的人。
## 「已结识」= 画布上有已登场的人物节点 ∪ 到过某个时刻（放过放映卡）∪ 探索过 sceneTalks 覆盖的场景。
## 「纸面提及」= 展开过的场景/容器 `node_chars` 里列了、但 debut 不在此处的人 ——
## 进名册（状态「仅见于记录」），但不建画布卡、不算遇到。Web 侧仍是「纸面提及不算」，本次只改 Godot。
func met_char_ids() -> Array:
	var out: Array = []
	for id in ROSTER_PINNED:
		out.append(id)
	var met: Dictionary = {}
	for key in nodes.keys():
		var k := String(key)
		if not k.begins_with("char:"):
			continue
		var cid := k.substr(5)
		if char_debuted(cid):
			met[cid] = true
	# 「到过」的场景集合 = 读过放映卡的时刻 ∪ 已探索的场景
	var reached: Dictionary = card_seen.duplicate()
	for sid in explored.keys():
		if bool(explored[sid]):
			reached[String(sid)] = true
	for cid in case_def.chars.keys():
		var c := case_def.char_of(String(cid))
		if c == null or String(cid) == "CHARS_TEC":
			continue
		if met.has(String(cid)):
			continue
		for st in c.scene_talks:
			if st == null or st.scene == null:
				continue
			if reached.has(CaseLoader.ref_id(st.scene)):
				met[String(cid)] = true
				break
	## 纸面提及也进名册；常驻成员已在 out 里，别重复。
	for cid in mentioned.keys():
		if not ROSTER_PINNED.has(String(cid)):
			met[String(cid)] = true
	var rest: Array = []
	for cid in met.keys():
		rest.append(String(cid))
	rest.sort()
	out.append_array(rest)
	return out


## 人物在「现在」档的登场点：sceneTalks 里第一个非回忆场景；没有 = 现在档不登场。
func char_now_scene(id: String) -> String:
	var c := case_def.char_of(id)
	if c == null:
		return ""
	for st in c.scene_talks:
		if st == null or st.scene == null:
			continue
		if not case_def.is_time_id(CaseLoader.ref_id(st.scene)):
			return CaseLoader.ref_id(st.scene)
	return ""


func char_now_met(id: String) -> bool:
	if id == "CHARS_TEC":
		return true
	var sid := char_now_scene(id)
	return sid != "" and explored.has(sid)


## 某条回忆是否已解锁：after 为空 = 始终可见；
## 否则 after 指向的场景已展开（explored）或证据已捕获（captured）才算解锁。
func memory_unlocked(m: MemoryDef) -> bool:
	if m == null or m.after.is_empty():
		return true
	var cond := m.after
	return bool(explored.get(cond, false)) or bool(captured.get(cond, false))


## 人物在某一档是否已推进到「可以现身」：该档所有关于他的回忆都还锁着 ⇒ 不现身。
## 任一条解锁即现身（同一人物同档可能有多条回忆，不能因一条未解锁就藏掉）。
## present 档不查——那是「现在」这张桌面，不受回忆解锁约束。
func char_revealed_at(id: String, t: String = "") -> bool:
	var when := t if t != "" else time
	if when == PRESENT_TIME:
		return true
	var any_mem := false
	for m in case_def.memories_for(when):
		if m.who == null or m.who.id != id:
			continue
		any_mem = true
		if memory_unlocked(m):
			return true
	return not any_mem


## 综合可见（时间 × 空间 × 登场）：渲染 / 交互 / 聚焦一律认这一个。
func visible_node(n: NodeState) -> bool:
	if n.is_empty() or hidden.has(n.key) or stored.has(n.key):
		return false
	## 时刻卡只是「现在」这张桌面上的入口：进到任一刻（包括它自己那一刻）都不显示 ——
	## 页眉页签已经标着当前是哪一刻，画布上再画一张只会重复，还挡现场。
	if n.kind == "time":
		return time == PRESENT_TIME
	## 没有场景上下文的常驻节点（例如教学期由 TEC 直接调出的「调查员」人物）：
	## 显式豁免「必须在已探索场景里」的判定，避免拖拽收尾 / 收纳重算把它藏掉。
	if n.always_visible:
		return true
	if n.kind == "char":
		var id := n.id
		if not char_debuted(id):
			return false
		if not char_revealed_at(id):
			return false
		if not visible_now(n):
			return false
		var keys = current_stage().get("keys", null)
		if keys == null and not char_now_met(id):
			return false
		return true
	return visible_now(n)


## 进入回忆时刻：把那一刻 `node_chars` 里列着、且 debut 正是这一刻的人物带出画布。
## 已存在的节点不动（不重复提示、不挪坐标）；返回新增数量。
func spawn_mem_cast(t: String) -> int:
	var s := case_def.scene_of(t)
	if s == null or not case_def.is_time_id(t):
		return 0
	var place := case_def.mem_place_of(t)
	var pn := node(scene_key(place.id)) if place != null else NodeState.new()
	var hx := pn.x if not pn.is_empty() else -1.0
	var hy := pn.y if not pn.is_empty() else -1.0
	var added := 0
	var i := 0
	for tag in case_def.nodes_of_scene(s):
		var tag_i := i
		i += 1
		if String(tag["kind"]) != "char":
			continue
		var cid := String(tag["id"])
		if char_debut(cid) != t:
			continue                      # 登场点不在这一刻：文本提及 ≠ 遇到
		var existed := has("char", cid)
		var n := add_node("char", cid)
		if n.home_scene == "":
			n.home_scene = t
		meet_char_at(cid, t)
		if not existed:
			added += 1
			if hx >= 0.0:
				n.x = hx + MEM_CAST_DX + float(tag_i % 3) * MEM_CAST_STEP
				n.y = hy + MEM_CAST_DY + float(int(tag_i / 3)) * MEM_CAST_STEP
			mark_fresh(n.key)
			if not pn.is_empty():
				link(pn.key, n.key, "entity")
	return added


## 节点是不是「容器」—— 容器（场景 / 书桌 / 抽屉 / 垃圾桶）是不可收纳的落脚点
## （对齐 Web 的 isContainerNode：容器进不了袋，也进不了册）
func is_container_node(key: String) -> bool:
	var n := node(key)
	if n.is_empty():
		return false
	return is_container(n.kind, n.id)


## 物品窗准入：物品必须显式允许（ItemDef.baggable）。
## 容器是否可收也走同一属性，不再靠「有没有子节点」隐式决定。
func can_bag(key: String) -> bool:
	var n := node(key)
	if n.is_empty() or stored.has(key):
		return false
	var kind := n.kind
	if kind == "evidence":
		## 「物品」收物与词；证是知识，进「证据」，不进「物品」。
		return n.tier == "ci"
	if kind != "item":
		return false
	var it := case_def.item_of(n.id)
	return it != null and it.baggable


## 收进物品：记下来源，供物品清单标注「来自 ×××」。
func bag_store(key: String) -> bool:
	if not can_bag(key):
		return false
	var n := node(key)
	n.bag_from = n.home_scene
	n.pinned = false
	stored[key] = BAG
	recompute_hidden()
	return true


## 收进档案：只有「时刻」能进（现场 / 物 / 人 / 证各有自己的去处）。
func archive_store(key: String) -> bool:
	var n := node(key)
	if n.is_empty() or stored.has(key):
		return false
	if n.kind != "time":
		return false
	n.pinned = false
	stored[key] = ARCHIVE
	recompute_hidden()
	return true


## 收进证据：只有「证」能进（词进物品，物不进证据）。
func ledger_store(key: String) -> bool:
	var n := node(key)
	if n.is_empty() or stored.has(key):
		return false
	if n.kind != "evidence" or n.tier != "zheng":
		return false
	n.pinned = false
	stored[key] = LEDGER
	recompute_hidden()
	return true


## 取回画布：从任一收纳处取回。落点可选（拖出来时给落点）。
func take_back(key: String, x: float = -1.0, y: float = -1.0) -> bool:
	if not stored.has(key):
		return false
	var n := node(key)
	if String(stored[key]) == MATRIX:
		_remove_from_matrix(n.id)
	stored.erase(key)
	hidden.erase(key)
	n.pinned = false
	if x >= 0.0 and y >= 0.0:
		n.x = x
		n.y = y
	recompute_hidden()
	return true


## 两扇收纳窗之间搬运（物品 ↔ 证据）：只改去向，不重排
func restash(key: String, from: String, to: String) -> bool:
	if not stored.has(key) or String(stored[key]) != from or from == to:
		return false
	if to != BAG and to != LEDGER:
		return false
	var n := node(key)
	## 袋收物与词，册收证：两边不互通。
	var kind := n.kind
	var tier := n.tier
	if to == BAG and not (kind == "item" or (kind == "evidence" and tier == "ci")):
		return false
	if to == LEDGER and not (kind == "evidence" and tier == "zheng"):
		return false
	if from == MATRIX:
		_remove_from_matrix(n.id)
	n.pinned = false
	if to == BAG:
		n.bag_from = n.home_scene
	else:
		n.bag_from = ""
	stored[key] = to
	return true


# ── 推演桌布（五感槽位）────────────────────────────────────────────────

## 归位到推演桌布（线索 → 某感官槽位）。`sense` 省略时按线索自身的感官归位。
## 与 Web 的 assignClue 同口径：不管线索现在在画布 / 袋 / 册，都能直接改写去向；
## 同一槽位重复归位返回 false；感官不符也返回 false。
## 归位到推演桌布（证 → 某感官槽位）。词 / 物没有五感，不收。
func matrix_assign(key: String, sense: String = "") -> bool:
	var n := node(key)
	if n.is_empty() or n.kind != "evidence" or n.tier != "zheng":
		return false
	var ev := case_def.evidence_of(n.id)
	if ev == null:
		return false
	if sense == "":
		sense = ev.sense
	if ev.sense != sense or not matrix_state.assign(ev.id, sense):
		return false
	stored[key] = MATRIX
	hidden.erase(key)
	n.pinned = false
	return true


## 从推演桌布取回画布（桌布 → 证据是 restash，那条走上面）
func matrix_take(key: String, x: float = -1.0, y: float = -1.0) -> bool:
	if String(stored.get(key, "")) != MATRIX:
		return false
	return take_back(key, x, y)


## 桌布上的线索 id（按五感顺序摊平）
func matrix_ids() -> Array:
	return matrix_state.ids()


## 桌布上的节点 key（对齐 Web 的 matrixItems）
func matrix_items() -> Array:
	var out: Array = []
	for key in stored.keys():
		if String(stored[key]) == MATRIX:
			out.append(key)
	return out


func matrix_count() -> int:
	return matrix_state.count()


## 清空桌布上的线索（教学推演完成后用；线索仍保留在 stored=MATRIX，不会重新上桌）。
func clear_matrix() -> void:
	matrix_state.clear()


func matrix_has(id: String) -> bool:
	return matrix_state.has(id)


func matrix_slot_of(id: String) -> String:
	return matrix_state.slot_of(id)


func _remove_from_matrix(id: String) -> void:
	matrix_state.remove(id)


## 推演判定：当前槽位里的线索**恰好**等于某条结局的配方（Web 版 executeInference 同口径）。
## 数据顺序优先（ENDINGS.find 的等价实现），返回第一个命中的 EndingDef，否则 null。
func match_ending() -> EndingDef:
	return matrix_state.match_ending(case_def)


## 记录结局达成（供 P1.5 快照 / 结局图鉴使用）
func mark_ending(id: String) -> void:
	matrix_state.mark_ending(id)


## 只从显式结构化证据引用落地，不再解析正文标签。
func capture_evidence_refs(refs: Array, from_key: String = "", origin: String = "synth") -> Array:
	var got: Array = []
	for ref in refs:
		var eid := String((ref as EvidenceDef).id) if ref is EvidenceDef else String(ref)
		if eid == "":
			continue
		if captured.has(eid) and nodes.has(key_of("evidence", eid)):
			continue
		got.append(capture_evidence(eid, from_key, -1.0, -1.0, origin))
	return got


## 兼容旧调用名：旧“线索”现在就是证。
func capture_clue_refs(refs: Array, from_key: String = "") -> Array:
	return capture_evidence_refs(refs, from_key, "tec")


func capture_clue(cid: String, from_key: String = "") -> String:
	return capture_evidence(cid, from_key, -1.0, -1.0, "tec")


## 证据落地（TEC / 对话 / 回忆 / 配方共用）：已存在则返回同一个 key，不重复掉落。
## `origin` 记来源（tec/synth/deduce）；`词`不设 captured，`证`落地即已捕获。
func capture_evidence(eid: String, from_key: String = "", x: float = -1.0, y: float = -1.0,
		origin: String = "synth") -> String:
	var existing := key_of("evidence", eid)
	if nodes.has(existing):
		var old := node(existing)
		if old.tier == "zheng":
			captured[eid] = true
			old.captured = true
		return existing
	var n := add_node("evidence", eid)
	n.origin = origin
	if n.tier == "zheng":
		captured[eid] = true
		n.captured = true
	if from_key != "":
		link(from_key, n.key, "entity")
		var src := node(from_key)
		if n.home_scene == "":
			n.home_scene = src.home_scene
	if x >= 0.0 and y >= 0.0:
		n.x = x
		n.y = y
	mark_fresh(n.key)
	return n.key


# ── 档案字段：主张 / 核准 ───────────────────────────────────────────────

func claim_of(person_id: String, field_id: String) -> Dictionary:
	return persona.claim_of(person_id, field_id)


func set_claim(person_id: String, field_id: String, value: String = "", evidence_id: String = "") -> void:
	persona.set_claim(person_id, field_id, value, evidence_id)


func clear_claim(person_id: String, field_id: String) -> void:
	persona.clear_claim(person_id, field_id)


func pending_claims(person_id: String) -> Dictionary:
	return persona.pending_claims(person_id)


func pending_claim_count(person_id: String) -> int:
	return persona.pending_claim_count(person_id)


func confirmed_field_of(person_id: String, field_id: String) -> Dictionary:
	return persona.confirmed_field_of(person_id, field_id)


func is_field_confirmed(person_id: String, field_id: String) -> bool:
	return persona.is_field_confirmed(person_id, field_id)


func confirm_field(person_id: String, field_id: String, value: String, evidence_id: String) -> void:
	persona.confirm_field(person_id, field_id, value, evidence_id)


func all_fields_confirmed(person_id: String) -> bool:
	var ch := case_def.char_of(person_id) if case_def != null else null
	return persona.all_fields_confirmed(ch, person_id)


## 折叠后的隐藏重算（对齐 Web 的 recomputeHidden）：
##   折叠的容器住着的节点默认藏起来，但
##   · 钉住的（pinned）不藏；
##   · 与场外还有连线的（被用到别处）不藏。
## 反复迭代到稳定（Web 版同款 while(changed) 写法）。
func recompute_hidden() -> void:
	for key in nodes.keys():
		hidden.erase(key)
	## F5：先把边表折叠成邻接表、把 home_scene 折叠成索引，避免「每个折叠容器 × 每个节点
	## × 整张边表」的三重扫描。判定语义与旧版逐边扫描完全一致。
	var adj := {}
	for e in edges:
		var a := String(e.get("a", ""))
		var b := String(e.get("b", ""))
		if not nodes.has(a) or not nodes.has(b):
			continue
		if not adj.has(a):
			adj[a] = []
		if not adj.has(b):
			adj[b] = []
		(adj[a] as Array).append(b)
		(adj[b] as Array).append(a)
	var by_scene := {}
	var id_to_key := {}
	for key in nodes.keys():
		id_to_key[node(String(key)).id] = String(key)
	## 先修历史坏数据：
	## · 场景 / 时间点永远是根，home_scene 一律清空；
	## · 物品归属若成环（A→B→A），把环上节点全部改成根，否则先后折叠会互相藏光。
	var cyclic := {}
	for key in nodes.keys():
		var n := node(String(key))
		if is_scene_kind(n.kind):
			n.home_scene = ""
			continue
		if n.home_scene == "":
			continue
		if _home_chain_cycles(String(key), id_to_key):
			cyclic[key] = true
	for key in cyclic.keys():
		node(String(key)).home_scene = ""
	for key in nodes.keys():
		var home := node(String(key)).home_scene
		if home == "":
			continue
		if not by_scene.has(home):
			by_scene[home] = []
		(by_scene[home] as Array).append(String(key))
	var changed := true
	while changed:
		changed = false
		for cid in collapsed.keys():
			var scene_id := String(cid)
			var container_key := key_of("loc", scene_id)
			if not nodes.has(container_key):
				container_key = key_of("item", scene_id)
			for key in by_scene.get(scene_id, []):
				var n := node(String(key))
				if stored.has(key) or hidden.has(key) or n.pinned:
					continue
				if n.always_visible:
					continue
				if key == container_key:
					continue
				# 与「保持可见」的节点还有边 → 不藏
				var exported := false
				for other_key in adj.get(key, []):
					if other_key == container_key:
						continue
					if not nodes.has(other_key):
						continue
					if hidden.has(other_key) or stored.has(other_key):
						continue
					if node(String(other_key)).home_scene == scene_id:
						continue
					exported = true
					break
				if not exported:
					hidden[key] = true
					changed = true


## 沿着 home_scene 链走，若回到起点（或撞上链内已有节点）就是环。
func _home_chain_cycles(key: String, id_to_key: Dictionary) -> bool:
	var seen := {key: true}
	var cursor := key
	while true:
		var n := node(cursor)
		if n.is_empty():
			return false
		var home := n.home_scene
		if home == "":
			return false
		var next_key := String(id_to_key.get(home, ""))
		if next_key == "":
			return false
		if seen.has(next_key):
			return true
		seen[next_key] = true
		cursor = next_key
	return false


## 枢纽场景：入边 + 出边 >= 5（对齐 Web `isHub`）。
## 容器物品正文里的 [loc:X] 也算一条入边 —— 否则把书桌改成物品后，花园会因为
## 「承载通路的东西换了身份」平白丢掉枢纽身份，画布上的双线框也会跟着消失。
var _hub_degree: Dictionary = {}
## [loc:X] 文本入边计数（Web 03-utils.js `inbound`）：场景内容 + 容器物品内容里的
## loc 标签都指向目标场景。is_no_entry（warn 药丸谓词）的第一条排除项。
var _loc_in: Dictionary = {}
## 命令产出的场景通路（Web `condRoutes`）：物品命令的结果中所指向的场景
##（choice options 的 results.scene / use-item 与 conditional 的 onSuccess.scene）。
var _route_scene: Dictionary = {}


func is_hub(kind: String, id: String) -> bool:
	if kind != "loc":
		return false
	if _hub_degree.is_empty():
		_build_hub_degree()
	return int(_hub_degree.get(id, 0)) >= 5


## 「无文本入口」谓词（Web 07-render.js:134-135 的 `badge warn`）：
## kind=loc + 未探索 + 没有任何 [loc:X] 文本通路指向 + 没有任何命令能产出 +
## 自己也没有出口。四个条件都成立才挂药丸 —— 这是「永远走不进来的瞎掰地点」
## 的第一道提醒（若在推演 / 档案里确实有别的到达法，药丸会在数据里替它背书）。
func is_no_entry(key: String) -> bool:
	var n := node(key)
	if n.is_empty() or n.kind != "loc":
		return false
	var id := n.id
	if explored.has(id):
		return false
	if _loc_in.is_empty():
		_build_hub_degree()
	return int(_loc_in.get(id, 0)) == 0 and not _route_scene.has(id) \
		and scene_locs(id).is_empty()


func _build_hub_degree() -> void:
	_hub_degree.clear()
	_loc_in.clear()
	_route_scene.clear()
	if case_def == null:
		return
	for sid in case_def.scenes.keys():
		var sid_s := String(sid)
		_hub_degree[sid_s] = int(_hub_degree.get(sid_s, 0))
		for loc in scene_locs(sid_s):
			_hub_degree[sid_s] = int(_hub_degree[sid_s]) + 1
			_hub_degree[String(loc)] = int(_hub_degree.get(String(loc), 0)) + 1
			_loc_in[String(loc)] = int(_loc_in.get(String(loc), 0)) + 1
	for iid in case_def.items.keys():
		for loc in scene_locs(String(iid)):
			_hub_degree[String(loc)] = int(_hub_degree.get(String(loc), 0)) + 1
			_loc_in[String(loc)] = int(_loc_in.get(String(loc), 0)) + 1
	for iid2 in case_def.items.keys():
		var it2 := case_def.item_of(String(iid2))
		if it2 == null:
			continue
		for cmd in it2.commands:
			_collect_cmd_scenes(cmd)


## 命令树里所有「指向场景」的结果（Web 是对 ITEMS 原始 JSON 全嵌套遍历键名
## `scene`；这里的资源是强类型，枚举三处拥有的 PayloadDef 就是全集）
func _collect_cmd_scenes(cmd: CommandDef) -> void:
	var p := payload_of_command(cmd)
	if p != null and p.scene != null and CaseLoader.ref_id(p.scene) != "":
		_route_scene[CaseLoader.ref_id(p.scene)] = true
	if cmd is ChoiceCommandDef:
		for opt in (cmd as ChoiceCommandDef).options:
			if opt != null and opt.payload != null and opt.payload.scene != null \
					and CaseLoader.ref_id(opt.payload.scene) != "":
				_route_scene[CaseLoader.ref_id(opt.payload.scene)] = true


func payload_of_command(cmd: CommandDef) -> PayloadDef:
	if cmd is UseItemCommandDef:
		return (cmd as UseItemCommandDef).on_success
	if cmd is ConditionalCommandDef:
		return (cmd as ConditionalCommandDef).on_success
	return null


## 容器节点清单里列出的其他地点（`node_locs`）—— 拖容器到场景 = 前往的通路。
## 覆盖两类宿主：场景，以及能展开的容器物品（书桌 / 垃圾桶）。
## 清单来自资源上的 `node_locs`，与正文写了什么无关。
func scene_locs(sid: String) -> Array:
	var out: Array = []
	var s := case_def.scene_of(sid)
	var list: Array = case_def.nodes_of_scene(s) if s != null else case_def.nodes_of_item(case_def.item_of(sid))
	for tag in list:
		if String(tag["kind"]) == "loc":
			out.append(String(tag["id"]))
	return out


## ── 因果追踪（SYS_LOGS）────────────────────────────────────────────────
## 口径照抄 Web `03-utils.js:250-262`：日志是**案卷**，只记「结果」，不记操作流水。
## ✅ 记：捕获线索 / 结局 / 案件解锁、组合结果与失败、使用物品的结果、前往、
##        一切失败与拦截（缺线索 / 缺工具 / 密码错 / 推演不匹配）、开局与换案标记。
## ❌ 不记：展开与收起容器、收入与取出、卡片放映、撤销 / 重置等桌面操作、
##        可达性统计、**对话台词本身**（台词里给出线索才是结果）。
func add_log(text: String, kind: String = "") -> void:
	if text == "":
		return
	logs.append({"text": text, "kind": kind})
	while logs.size() > LOG_MAX:
		logs.pop_front()


func clear_logs() -> void:
	logs.clear()


func log_count() -> int:
	return logs.size()
