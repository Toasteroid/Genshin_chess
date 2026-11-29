class_name TargetPresenter
extends RefCounted
## 表现层：靶子被打掉后要做什么（擦贴图 / 清家具标记 / 刷新棋盘）。
##
## 为什么单独成类：BattleScene 不应同时响应「剧情」「波次」「靶子」三套表现信号（AGENTS §8.6）。
## 依赖方向：ui/battle（本类）→ 表现层组件（MapView / GridState 的公开方法），只做表现，不改战斗状态。

var map_view: MapView = null
var grid: GridState = null
var refresh: Callable = Callable()


func setup(p_map_view: MapView, p_grid: GridState, p_refresh: Callable = Callable()) -> void:
	map_view = p_map_view
	grid = p_grid
	refresh = p_refresh


## 返回擦掉了几片贴图（0 表示这格没有对应贴图，调用方应告警）
func on_destroyed(cell: Vector2i) -> int:
	var erased: int = 0
	if map_view != null:
		erased = map_view.erase_prop_at(cell)
		if erased == 0:
			push_warning("TargetPresenter: 靶子 %s 没有对应贴图" % str(cell))
	if grid != null:
		grid.clear_prop(cell)
	if refresh.is_valid():
		refresh.call()
	return erased
