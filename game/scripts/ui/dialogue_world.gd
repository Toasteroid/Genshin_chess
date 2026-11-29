class_name DialogueWorld
extends ScriptWorld
## 只在「纯对话场景」（房子/尾声）用的世界实现：
## 对话播完就推进，其余触发（移动/波次/击杀…）永远不成立——避免尾聲里误用战斗触发条件。
## 依赖方向：ui → systems/script（接口），无反向边。

var view: StoryView = null


func setup(p_view: StoryView) -> void:
	view = p_view


func dialogue_busy() -> bool:
	return view != null and view.is_busy()


func chapter_seconds() -> float:
	return 0.0
