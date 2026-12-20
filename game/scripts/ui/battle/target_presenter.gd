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


## 靶子按章生成：把该格道具贴图显示出来 + 重新登记家具格 + 刷新棋盘。
func on_spawned(cell: Vector2i) -> int:
	var shown: int = 0
	if map_view != null:
		shown = map_view.show_prop_at(cell)
		if shown == 0:
			push_warning("TargetPresenter: 靶子 %s 没有对应贴图（生成）" % str(cell))
	if grid != null:
		grid.mark_prop(cell)
	if refresh.is_valid():
		refresh.call()
	return shown


## 未激活的训练道具：只隐藏贴图、清掉家具格（不销毁，轮到该训练时再显示）。
func on_hidden(cell: Vector2i) -> int:
	var hidden: int = 0
	if map_view != null:
		hidden = map_view.hide_prop_at(cell)
	if grid != null:
		grid.clear_prop(cell)
	return hidden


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
