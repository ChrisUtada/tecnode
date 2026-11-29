class_name CharDef
extends Resource
## 人物。`debut` = 最早能见到他/她的地方（门控用，见 03-utils.js 的双门）。

@export var id: String = ""
@export var name: String = ""
@export_multiline var desc: String = ""
@export var avatar: String = ""
## 人物档案卡（PEOPLE_CARD_PLAN）：身份 / 状态 / 案件关联。
## `fate` 留空时档案卡按「存活」显示；死者由案件数据显式写死因（如「死亡 · 吊颈」）。
@export var role: String = ""
@export var fate: String = ""
@export var relation: String = ""
## 最早见到此人的地方：场景或容器物品（尸体等）。统一存 Resource，按实际 id 判 kind。
@export var debut: Resource = null
@export var talk_queue: Array[String] = []
## 双击人物的默认产出命令（与地点 / 物品同一条 `commands[0]` 通路）：
## 可产词卡，也可产物品 / 场景，不再写死「产词卡 + 弹话语窗」。
@export var commands: Array[CommandDef] = []
@export var scene_talks: Array[SceneTalkDef] = []
@export var clue_reactions: Array[ReactionDef] = []
@export var item_reactions: Array[ReactionDef] = []
@export var hidden_clue: HiddenClueDef = null
## 挂载的证言卡（tier=ci 的词卡）：双击此人直接产出并弹出详情；话语全文由它承载，
## 不再走对话窗。空 = 这个人物只按 talkQueue 双击说下一句。
@export var testimony: EvidenceDef = null
## 指定证物叠到此人身上时产出证言卡。空 = 不接受叠放产出（双击仍可拿）。
@export var testimony_trigger: String = ""
## 档案卡关键字段（死因 / 真名级字段等）。空 = 这个人物不参与证据字段玩法。
@export var evidence_fields: Array[EvidenceFieldDef] = []
