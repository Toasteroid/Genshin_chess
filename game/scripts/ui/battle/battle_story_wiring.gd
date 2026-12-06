class_name BattleStoryWiring
extends RefCounted
## 表现层：剧本装配与回调（从 BattleScene 拆出的模块 8，也是最后一个）。
##
## 职责边界：本类只做「剧本 ↔ 场景」的接线与少量纯判定，**不实现战斗规则**：
##   · 建端口（StoryActionPort）并连信号；
##   · 启动 BattleStoryHost（含失败回退）；
##   · 剧本待机单位的标记、切场景的目标校验、BGM 规格、收尾时交回胜负判定。
##
## 依赖方向：ui/battle（表现）→ systems/script（接口/逻辑）+ core（只读）。

## 剧本待机单位（引导 NPC）：数据声明 → UnitState 标记；缺失单位必须报错，不静默
static func apply_idle_units(scenario: BattleScenario, script_data: Dictionary) -> void:
	if scenario == null:
		return
	for raw_id: Variant in (script_data.get("idle_units", []) as Array):
		var idle_unit: UnitState = scenario.unit_by_id(int(raw_id))
		if idle_unit == null:
			push_error("BattleScene: script.idle_units 指向不存在的单位 %s" % str(raw_id))
			continue
		idle_unit.set_scripted_idle(true)


## 切场景前的校验（纯判定）：空路径 / 文件不存在都返回可报错的原因。
static func scene_change_check(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "reason": "路径为空"}
	if not ResourceLoader.exists(path):
		return {"ok": false, "reason": "场景不存在：%s" % path}
	return {"ok": true, "reason": ""}


## 剧本换 BGM 的播放规格：random_paths 非空 = 随机清单，否则按 path 播。
static func bgm_spec(path: String, random_paths: Array) -> Dictionary:
	return {"random": random_paths} if not random_paths.is_empty() else {"path": path}


## 剧本跑完：临时交回「清空波次 = 胜利」的常规判定。
## session 为空是装配错误（老代码在这里 NPE 过）：报错但不崩，返回 false。
static func enable_victory(session: BattleSession, flow_gate: bool) -> bool:
	if not flow_gate:
		return false
	if session == null:
		push_error("BattleScene: 剧本跑完但没有会话，无法交回胜负判定")
		return false
	session.set_victory_enabled(true)
	return true


## 建端口 + 启动宿主。hooks 需提供：
##   scene_change(path) / bgm(path, random_paths) / beacon(cell, active) / lead(...)
##   ammo_refilled(unit_id) / camera_input(event) / finished()
## 返回 {port, host}；失败时 host 为 null 且已 push_error（不静默）。
static func start(level_data: Dictionary, session: BattleSession, scenario: BattleScenario,
		grid: GridState, director: WaveDirector, parent: Node, hud: Callable,
		hooks: Dictionary, on_battle_start: Callable, start_chapter: String,
		unit_views: BattleUnitViews, camera_controller: BattleCameraController) -> Dictionary:
	var port: StoryActionPort = StoryActionPort.new()
	if not port.setup(scenario, session, grid):
		push_error("BattleScene: 剧本执行端口装配失败")
		return {"port": null, "host": null}
	# 端口在场景后半段才创建：这里必须补绑视图/相机，否则新 spawn 的 NPC 没有 UnitView。
	port.bind_views(unit_views, camera_controller)
	port.scene_change_requested.connect(hooks["scene_change"])
	port.bgm_requested.connect(hooks["bgm"])
	port.beacon_changed.connect(hooks["beacon"])
	port.lead_requested.connect(hooks["lead"])
	port.ammo_refilled.connect(hooks["ammo_refilled"])
	var host: BattleStoryHost = BattleStoryHost.new()
	if not host.start(level_data, session, scenario, grid, director, parent, hud, port,
			on_battle_start, start_chapter):
		return {"port": port, "host": null}
	host.finished.connect(hooks["finished"])
	if host.view != null:
		host.view.camera_input.connect(hooks["camera_input"])
	return {"port": port, "host": host}


## 剧本视图建好后挂在它自己的 CanvasLayer 上，用来画边缘指引箭头。
static func mount_beacon(host: BattleStoryHost, camera: Camera2D) -> StoryBeacon:
	if host == null or host.view == null:
		return null
	var layer: CanvasLayer = host.view.get_parent() as CanvasLayer
	if layer == null:
		return null
	var beacon: StoryBeacon = StoryBeacon.new()
	beacon.name = "StoryBeacon"
	layer.add_child(beacon)
	beacon.setup(camera)
	return beacon
