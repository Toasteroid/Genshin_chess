extends RefCounted
## 图鉴 ↔ 选人页（敌情简报）之间的临时导航上下文（跨场景切换的一次性交接；不落盘）。
## 唯一入口：
##   · 选人页点击敌情简报里的敌人超链接 → begin_from_briefing(...) → 切到图鉴；
##   · 图鉴 _ready 用 take_target_unit() 取要定位的图鉴条目；
##   · 图鉴标题栏若 has_briefing_return() 为真 → 在「返回主页」上方多出「返回敌情简报」按钮；
##   · 点「返回敌情简报」切回选人页 → 选人页 _ready 用 take_party_snapshot() 还原队伍/配装/
##     选中单位/详情页签并自动重新打开敌情简报；
##   · 从主页直接进图鉴（或图鉴里点「返回主页」）→ clear()，不显示该按钮。

const PARTY_SELECT_SCENE: String = "res://scenes/ui/party_select.tscn"
const CODEX_SCENE: String = "res://scenes/ui/codex.tscn"

static var _target_unit_id: String = ""
static var _return_to_briefing: bool = false
static var _party_snapshot: Dictionary = {}
static var _party_scene_path: String = PARTY_SELECT_SCENE


static func begin_from_briefing(unit_id: String, party_snapshot: Dictionary,
		party_scene_path: String = PARTY_SELECT_SCENE) -> void:
	_target_unit_id = unit_id
	_return_to_briefing = not party_snapshot.is_empty()
	_party_snapshot = party_snapshot.duplicate(true)
	_party_scene_path = party_scene_path if not party_scene_path.is_empty() else PARTY_SELECT_SCENE


static func take_target_unit() -> String:
	var target: String = _target_unit_id
	_target_unit_id = ""
	return target


static func has_briefing_return() -> bool:
	return _return_to_briefing and not _party_snapshot.is_empty()


static func party_scene_path() -> String:
	return _party_scene_path


## 选人页还原用：取走快照并清空本次交接（一次性）。
static func take_party_snapshot() -> Dictionary:
	var snapshot: Dictionary = _party_snapshot.duplicate(true)
	clear()
	return snapshot


static func clear() -> void:
	_target_unit_id = ""
	_return_to_briefing = false
	_party_snapshot = {}
	_party_scene_path = PARTY_SELECT_SCENE
