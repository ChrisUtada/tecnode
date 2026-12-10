@tool
class_name ItemDef
extends Resource
## 物品（含「容器物品」：书桌 / 抽屉这类 content 里带标签的）。
## ⚠ `@tool` 与四栏 `PackedStringArray` 的默认值都不能删 —— 原因见 `SceneDef.gd` 顶部注释。

@export var id: String = ""
@export var label: String = ""
@export_multiline var desc: String = ""
@export_multiline var content: String = ""
## 详情窗「状态：」里**零件那一段**的两种说法 —— 物品状态唯一的变化源头通常是
## 「还缺零件 / 零件已装齐」，所以拆成两格，各管一种情形：
##   · missing_parts_text：还没装齐时显示（默认「待装上 唱针」）
##   · installed_parts_text：装齐之后显示（默认「已装上 唱针」）
## 写 `%s` 表示把零件名填进去；不带 `%s` 就整段照抄（例：`缺唱针` / `唱针已装好`）。
## 两格都留空 = 全部按默认推导。
@export var missing_parts_text: String = ""
@export var installed_parts_text: String = ""
## 是否可以放进「物品」窗。容器应显式关掉（默认开，普通物品不用逐条勾）。
@export var baggable: bool = true

# ── 光照 ──
@export var toggle_light: bool = false
@export var needs_lit_to_use: bool = false
@export_multiline var lit_on_message: String = ""
@export_multiline var lit_off_message: String = ""
@export_multiline var lit_fail_message: String = ""

@export var commands: Array[CommandDef] = []
@export var excerpts: Array[ExcerptDef] = []
## TEC 分析该物品时产出的证（字段名保留 hidden_clue，内容已收敛为证）。
@export var hidden_clue: HiddenClueDef = null

## ── 画布节点 ─────────────────────────────────────────────────────────────
## 容器物品（书桌 / 抽屉 / 垃圾桶）展开时倒出来的东西。与场景同一套语义：
## **只认这四栏**，正文里写了什么标签都不再决定展开出什么。四栏全空 = 不是容器。
## 与场景同一套语义与同一套 id 存储理由（见 SceneDef 的注释）。
## 检查器里由 `addons/case_nodes/` 提供资源选择列表，不用手打 id。
@export_group("画布节点")
@export var node_items: PackedStringArray = PackedStringArray()
@export var node_chars: PackedStringArray = PackedStringArray()
@export var node_locs: PackedStringArray = PackedStringArray()
@export var node_clues: PackedStringArray = PackedStringArray()
