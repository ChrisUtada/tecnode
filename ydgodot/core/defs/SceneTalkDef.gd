class_name SceneTalkDef
extends Resource
## 人物在某个场景里的对白（sceneTalks：场景 → 台词列表）。

## TEC 可解读的目标：场景或容器物品。统一存 Resource，按实际 id 判 kind。
@export var scene: Resource = null
@export var lines: Array[String] = []
