class_name BattleSceneInnertest
extends Node2D
## 表现层：正式战斗场景的骨架（内部测试用）。
##
## 依据：TASKS_BATTLE §1 + **A-26**（三栏归 BattleHUD，CONVENTIONS §4.2 是唯一准绳）。
##
## 本脚本只做两件事：
##   ① 把约定的场景树真正摆出来，并自检每个约定节点都能解析到（§8.4：不靠猜层级）；
##   ② 自检「手绘 TileMapLayer → GridState」这条链仍然通（R-43：瓦片层只是投影）。
##
## 不做：装配战斗 / 画单位 / 接输入 —— 那些是 UI-01 之后的任务。
## 不持有可变状态：`grid` 只是 TileMapBoardBuilder 一次读出的那份棋盘，本类只读不写。

@export var terrain_path: NodePath = ^"Terrain"
@export var board_view_path: NodePath = ^"BoardView"
@export var unit_view_layer_path: NodePath = ^"UnitViewLayer"
@export var fx_layer_path: NodePath = ^"FxLayer"
@export var bubble_layer_path: NodePath = ^"BubbleLayer"
@export var top_bar_path: NodePath = ^"BattleHUD/TopBar"
@export var skill_bar_path: NodePath = ^"BattleHUD/SkillBar"
@export var info_panel_path: NodePath = ^"BattleHUD/InfoPanel"
@export var turn_order_bar_path: NodePath = ^"BattleHUD/TurnOrderBar"

var terrain: TileMapLayer = null
## 棋盘（只读）。唯一所有者仍是这份 GridState 自己（A-17 / R-43）。
var grid: GridState = null

var _nodes: Dictionary = {}


func _ready() -> void:
	var missing: Array[String] = []
	terrain = _bind("Terrain", terrain_path, missing) as TileMapLayer
	_bind("BoardView", board_view_path, missing)
	_bind("UnitViewLayer", unit_view_layer_path, missing)
	_bind("FxLayer", fx_layer_path, missing)
	_bind("BubbleLayer", bubble_layer_path, missing)
	_bind("TopBar", top_bar_path, missing)
	_bind("SkillBar", skill_bar_path, missing)
	_bind("InfoPanel", info_panel_path, missing)
	_bind("TurnOrderBar", turn_order_bar_path, missing)
	if not missing.is_empty():
		push_error("BattleSceneInnertest: 约定节点缺失 %s（见 TASKS_BATTLE §1 / A-26）" % str(missing))
		return

	grid = TileMapBoardBuilder.build(terrain)
	if grid == null:
		push_error("BattleSceneInnertest: 从 Terrain 读不出棋盘（TileMapBoardBuilder.build 返回 null）")
		return

	var size: Vector2i = grid.get_grid_size()
	print("[Innertest] 场景树就绪：%d 个约定节点全部命中" % _nodes.size())
	print("[Innertest] 棋盘 %d×%d，格子统计 %s" % [size.x, size.y, _kind_stats()])


## 按 @export 的 NodePath 取节点，取不到就记进 missing（不在 _ready 里猜层级）。
func _bind(label: String, path: NodePath, missing: Array[String]) -> Node:
	var node: Node = get_node_or_null(path)
	if node == null:
		missing.append("%s(%s)" % [label, str(path)])
	_nodes[label] = node
	return node


func _kind_stats() -> String:
	var counts: Dictionary = {}
	var size: Vector2i = grid.get_grid_size()
	for y: int in size.y:
		for x: int in size.x:
			var kind: int = grid.cell_kind_at(Vector2i(x, y))
			counts[kind] = int(counts.get(kind, 0)) + 1
	var parts: PackedStringArray = []
	for kind: int in [CellKind.Type.OPEN, CellKind.Type.PASSABLE_COVER,
			CellKind.Type.IMPASSABLE_COVER, CellKind.Type.BLOCKER]:
		parts.append("%s=%d" % [_kind_name(kind), int(counts.get(kind, 0))])
	return ", ".join(parts)


func _kind_name(kind: int) -> String:
	match kind:
		CellKind.Type.OPEN:
			return "空地"
		CellKind.Type.PASSABLE_COVER:
			return "可通过掩体"
		CellKind.Type.IMPASSABLE_COVER:
			return "不可通过掩体"
		CellKind.Type.BLOCKER:
			return "纯障碍"
	return "未知(%d)" % kind
