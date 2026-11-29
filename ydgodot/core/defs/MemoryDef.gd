class_name MemoryDef
extends Resource
## 一段回忆：when（哪一天）× where（在哪）× who（谁的视角）+ 剧本。

@export var id: String = ""
## when 是时间档（SceneDef）；where 是发生地点，可能是场景或容器物品。
## 统一存 Resource，按实际 id 判 kind。
@export var when: Resource = null
@export var where: Resource = null
@export var who: CharDef = null
@export var title: String = ""
@export var script_lines: Array[DialogueLineDef] = []   # 不能叫 script：Resource 自己有个 script
## 首次完整播放后掉落的「词」级证据（与对话同口径）。
@export var drops_evidence: Array[EvidenceDef] = []
## 这条回忆的解锁条件（场景 id 或证据 id）。为空 = 始终可见；
## 非空 = 该场景已展开 / 该证据已捕获，这条回忆的 who 才会在对应时刻现身。
## 用途：同一人物跨多个时刻、但有先后（后期时刻要等事件推进才出现）。
@export var after: String = ""
