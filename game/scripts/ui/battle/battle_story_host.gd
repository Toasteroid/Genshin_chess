class_name BattleStoryHost
extends RefCounted
## 剧本在战斗场景里的**唯一宿主**：装配 runner/adapter/view，转发剧本动作，处理 SKIP 与 F 交互。
##
## 为什么单独成类：BattleScene 的职责是「装配与转发」（AGENTS §8.6 脚本 >300 行或两类职责就要拆）。
## 之前剧本的构造、动作分发、F 交互都写在场景里，场景同时管棋盘/输入/剧本，是最容易被继续塞东西的地方。
## 依赖方向：ui/battle（本类）→ systems/script（接口/逻辑）+ core（只读）——方向不变，没有新增反向边。
## 本类不改战斗状态，除了 session.set_victory_enabled（胜负开关，所有者是 BattleSession，通过公开 setter）。

const DevModeClass = preload("res://scripts/core/dev_mode.gd")

var view: StoryView = null
var runner: StoryRunner = null
var adapter: StoryWorldAdapter = null
var definition: ScriptDefinition = null

var session: BattleSession = null
var scenario: BattleScenario = null
var grid: GridState = null
## 动作执行端口（spawn/move/remove/camera/scene_change）；为空时这些动作会被拒绝并报错
var port: StoryActionPort = null
## 剧本要求「战斗流程开始」（号角 / 第一波入场）：场景注入，剧本逻辑不碰波次系统
var on_battle_start: Callable = Callable()
## 章节被跳过/重试时的清理入口（场景注入：取消演出、解锁输入、清撤退区域）
var on_chapter_abort: Callable = Callable()

var _handlers: Dictionary = {}

var _layer: CanvasLayer = null
var _unit_config: Dictionary = {}
var _hud: Callable = Callable()

## 是否已经装好（没剧本的关卡为 false）
var active: bool = false

## 剧本全部跑完（场景据此交回常规胜负判定）
signal finished


## 返回是否成功启动；失败必须已在控制台报错（不静默，AGENTS §11）。
func start(
	level_data: Dictionary,
	p_session: BattleSession,
	p_scenario: BattleScenario,
	p_grid: GridState,
	director: WaveDirector,
	parent: Node,
	hud: Callable,
	p_port: StoryActionPort = null,
	p_on_battle_start: Callable = Callable(),
	start_chapter: String = ""
) -> bool:
	var raw: Variant = level_data.get("script", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return false
	if parent == null:
		push_error("BattleStoryHost: 缺少父节点")
		return false
	session = p_session
	scenario = p_scenario
	grid = p_grid
	port = p_port
	on_battle_start = p_on_battle_start
	_hud = hud

	definition = ScriptDefinition.from_dict(raw)
	if not definition.is_valid():
		push_error("BattleStoryHost: 剧本配置非法 %s" % str(definition.errors))
		Reject.warn("剧本", "配置非法：%s" % str(definition.errors))
		return false

	adapter = StoryWorldAdapter.new()
	if not adapter.setup(session, scenario, grid, director):
		push_error("BattleStoryHost: 剧本世界接口装配失败")
		return false

	view = StoryView.new()
	_layer = CanvasLayer.new()
	_layer.name = "StoryLayer"
	_layer.layer = 20
	parent.add_child(_layer)
	_layer.add_child(view)
	view.busy_changed.connect(func(busy: bool) -> void: adapter.set_dialogue_busy(busy))
	view.skip_requested.connect(skip)

	# 剧本闸门（battle_start / story_end / story_start）属于**结束条件**的一部分，
	# 由 BattleScene 按 LevelClearRule.gate 统一开合；本类不碰胜负开关。

	_unit_config.clear()
	for unit: Dictionary in (level_data.get("units", []) as Array):
		_unit_config[int(unit.get("unit_id", 0))] = str(unit.get("config", ""))

	runner = StoryRunner.new()
	if not runner.setup(definition, adapter):
		push_error("BattleStoryHost: 剧本运行时装配失败")
		return false
	_build_handlers()
	runner.action_requested.connect(_on_action)
	runner.chapter_started.connect(_on_chapter_started)
	runner.finished.connect(func() -> void:
		active = false
		_say("剧本结束")
		finished.emit())
	runner.stopped.connect(func(reason: String) -> void:
		push_error("StoryRunner: " + reason)
		_say("[剧本] " + reason))
	active = true
	if start_chapter.is_empty() or not runner.start_at_chapter(start_chapter):
		runner.start()
	return true


func tick(delta: float) -> void:
	if not active:
		return
	adapter.tick(delta)
	runner.tick(delta)


## 对话进行中：场景应吃掉棋盘输入（避免台词期间误点移动）
func blocks_input() -> bool:
	return view != null and view.is_busy()


## SKIP（开发者模式）：
##   · 正在等待「第 N 波清空」时：**只跳这一波**（撤场 + 标记清空），下一波按正常 wave_cleared 链入场，
##     章节不结束；再按一次 SKIP 才跳下一波（vol4 把三波 wait 写在同一个 chapter，
##     直接 runner.skip_chapter() 会把整场战斗连同后续波次一起跳掉）；
##   · 其余章节：仍是跳到下一个章节节点（StoryRunner.skip_chapter）。
## 唯一的门槛：必须勾选开发者模式（主页右下角）；未勾选时按钮根本不显示，
## 这里再挡一次，防止别的入口绕过按钮（拒绝要留痕，AGENTS §11）。
func skip() -> void:
	if runner == null:
		return
	if not DevModeClass.is_enabled():
		Reject.warn("SKIP", "跳过章节需要开发者模式", "主页右下角勾选「开发者模式」")
		_say("跳过章节需要开发者模式（主页右下角勾选）")
		return
	var wait: Dictionary = runner.current_wait()
	if str(wait.get("type", "")) == "wave_cleared" and port != null:
		var wave_id: int = int(wait.get("wave", 0))
		if wave_id > 0:
			var result: Dictionary = port.force_wave_clear(wave_id)
			if bool(result.get("ok", false)):
				print("[SKIP] %s：跳过第 %d 波（只跳这一波，下一波按正常 wave_cleared 链入场）" % [runner.current_chapter(), wave_id])
				return
			Reject.warn("SKIP", "跳过波次失败：%s" % str(result.get("reason", "")), "wave=%d" % wave_id)
			_say("跳过波次失败")
			return
	runner.skip_chapter()


## F 交互：把按键转成剧本能查询的「某单位与某目标的交互请求」
func press_interact() -> void:
	if adapter == null or session == null or grid == null:
		return
	for from_unit: UnitState in session.units:
		if from_unit.side != UnitState.Side.PLAYER or from_unit.is_dead():
			continue
		var from_cell: Vector2i = grid.get_cell_of(from_unit.unit_id)
		for to_unit: UnitState in session.units:
			if to_unit.unit_id == from_unit.unit_id or to_unit.is_dead():
				continue
			var to_cell: Vector2i = grid.get_cell_of(to_unit.unit_id)
			if maxi(absi(from_cell.x - to_cell.x), absi(from_cell.y - to_cell.y)) > 2:
				continue
			adapter.note_interact(from_unit.unit_id, str(_unit_config.get(to_unit.unit_id, "")), "F")


func _on_chapter_started(chapter_id: String) -> void:
	# 上一章可能留下演出表现（如灵能漩涡）；换章先收干净（幂等）
	if port != null:
		port.clear_story_fx()
	adapter.reset_chapter()
	_say("章节：%s" % chapter_id)


## 动作表：op → 处理函数。加新动作 = 加一行注册 + 一个函数，不改分发逻辑（AGENTS §8.6）。
func _build_handlers() -> void:
	_handlers = {
		"say": _act_say,
		"narrate": _act_narrate,
		"objective_set": _act_objective_set,
		"objective_clear": _act_objective_clear,
		"set_background": _act_background,
		"chapter_restart": _act_chapter_restart,
		"battle_start": _act_battle_start,
		"spawn_unit": _act_spawn_unit,
		"move_unit": _act_move_unit,
		"lead_unit": _act_lead_unit,
		"remove_unit": _act_remove_unit,
		"camera": _act_camera,
		"beacon": _act_beacon,
		"input_lock": _act_input_lock,
		"cine": _act_cine,
		"wave_force_clear": _act_wave_force_clear,
		"refill_ammo": _act_refill_ammo,
		"enemies_leave": _act_enemies_leave,
		"spawn_targets": _act_spawn_targets,
		"remove_targets": _act_remove_targets,
		"control_units": _act_control_units,
		"scene_change": _act_scene_change,
		"bgm": _act_bgm,
		"title_card": _act_title_card,
		"title_card_hide": _act_title_card_hide,
		"scripted_shot": _act_scripted_shot,
		"video": _act_video,
		"psionic_vortex": _act_psionic_vortex,
		"psionic_teleport": _act_psionic_teleport,
	}


func _on_action(action: Dictionary) -> void:
	var op: String = str(action.get("op", ""))
	var handler: Variant = _handlers.get(op, null)
	if handler is Callable:
		(handler as Callable).call(action)
		return
	# 未注册的动作：绝不静默（AGENTS §11）
	push_warning("BattleStoryHost: 剧本动作未实现 %s" % op)
	Reject.warn("剧本", "动作未实现：%s" % op)
	_say("[剧本] 动作未实现：%s" % op)


func _act_say(action: Dictionary) -> void:
	view.show_line(str(action.get("speaker", "")), str(action.get("text", "")), str(action.get("portrait", "")))


func _act_narrate(action: Dictionary) -> void:
	view.show_line("", str(action.get("text", "")))


func _act_objective_set(action: Dictionary) -> void:
	view.show_objective(str(action.get("text", "")), bool(action.get("manual_done", false)))


func _act_spawn_targets(action: Dictionary) -> void:
	if port == null:
		_fail_action("spawn_targets", "没有执行端口")
		return
	var result: Dictionary = port.spawn_targets(action.get("targets", []) as Array)
	if not bool(result.get("ok", false)):
		_fail_or_warn(action, "spawn_targets", str(result.get("reason", "")))


func _act_remove_targets(action: Dictionary) -> void:
	if port == null:
		push_error("BattleStoryHost: remove_targets 缺少执行端口")
		return
	port.remove_targets(action.get("cells", []) as Array)


func _act_control_units(action: Dictionary) -> void:
	if port == null:
		_fail_action("control_units", "没有执行端口")
		return
	var result: Dictionary = port.set_controlled_units(action.get("units", []) as Array)
	if not bool(result.get("ok", false)):
		_fail_or_warn(action, "control_units", str(result.get("reason", "")))


func _act_objective_clear(_action: Dictionary) -> void:
	view.hide_objective()


func _act_background(action: Dictionary) -> void:
	view.show_background(str(action.get("image", "")))


## 开场红框：纯表现（文本来自剧本数据；停留时长由剧本 wait time 控制）。
func _act_title_card(action: Dictionary) -> void:
	var text: String = str(action.get("text", ""))
	if text.is_empty():
		_fail_action("title_card", "缺少 text")
		return
	view.show_title_card(text)


func _act_title_card_hide(_action: Dictionary) -> void:
	view.hide_title_card()


## 灵能漩涡（用户 2026-12-31 决战开场）：不在中央区域的我方脚下出现灵能漩涡贴图（纯表现，不阻塞）。
func _act_psionic_vortex(action: Dictionary) -> void:
	if port == null:
		_fail_action("psionic_vortex", "没有执行端口")
		return
	var area: Rect2i = _rect_of(action.get("area", null))
	if area.size.x <= 0 or area.size.y <= 0:
		_fail_action("psionic_vortex", "缺少合法 area [x,y,w,h]")
		return
	var side: int = UnitState.side_from_name(str(action.get("side", "PLAYER")))
	if side < 0:
		_fail_action("psionic_vortex", "未知阵营：%s" % str(action.get("side", "")))
		return
	var result: Dictionary = port.psionic_vortex(area, side, str(action.get("effect", "psionic_vortex")))
	if not bool(result.get("ok", false)):
		_fail_or_warn(action, "psionic_vortex", str(result.get("reason", "")))
		return
	_say("[剧本] 灵能漩涡：%d 人脚下出现（贴图 %d）" % [int(result.get("count", 0)), int(result.get("shown", 0))])


## 灵能传送（用户 2026-12-31 决战开场）：把不在中央区域的我方传送到广场中心空地，准备 BOSS 战。
func _act_psionic_teleport(action: Dictionary) -> void:
	if port == null:
		_fail_action("psionic_teleport", "没有执行端口")
		return
	var area: Rect2i = _rect_of(action.get("area", null))
	if area.size.x <= 0 or area.size.y <= 0:
		_fail_action("psionic_teleport", "缺少合法 area [x,y,w,h]")
		return
	var dest_area: Rect2i = _rect_of(action.get("dest_area", null))
	if dest_area.size.x <= 0 or dest_area.size.y <= 0:
		dest_area = area
	var side: int = UnitState.side_from_name(str(action.get("side", "PLAYER")))
	if side < 0:
		_fail_action("psionic_teleport", "未知阵营：%s" % str(action.get("side", "")))
		return
	var dest_cells: Array = action.get("dest_cells", []) as Array if action.get("dest_cells", []) is Array else []
	var anchor: Vector2i = _cell_of(action.get("anchor", []))
	var result: Dictionary = port.psionic_teleport(area, dest_area, dest_cells, anchor, side, str(action.get("face", "")))
	if not bool(result.get("ok", false)):
		_fail_action("psionic_teleport", str(result.get("reason", "")))
		return
	_say("[剧本] 灵能传送：%d 人 → 广场中心" % int(result.get("count", 0)))


## 剧本矩形参数 [x, y, w, h] → Rect2i；非法返回空矩形（调用方报错）。
func _rect_of(raw: Variant) -> Rect2i:
	if raw is Array and (raw as Array).size() == 4:
		var arr: Array = raw as Array
		var w: int = int(arr[2])
		var h: int = int(arr[3])
		if w > 0 and h > 0:
			return Rect2i(int(arr[0]), int(arr[1]), w, h)
	return Rect2i(0, 0, 0, 0)


## 剧本视频（结尾 MV）：交给场景的唯一视频播放层；播完/跳过由场景写 flag。
func _act_video(action: Dictionary) -> void:
	if port == null:
		_fail_action("video", "没有执行端口")
		return
	var path: String = str(action.get("path", ""))
	var skippable: bool = bool(action.get("skippable", true))
	var flag: String = str(action.get("flag", ""))
	var subtitles: Array = action.get("subtitles", []) as Array if action.get("subtitles", []) is Array else []
	var ending: Dictionary = action.get("ending", {}) as Dictionary if action.get("ending", {}) is Dictionary else {}
	var result: Dictionary = port.play_video(path, skippable, flag, subtitles, ending)
	if not bool(result.get("ok", false)):
		_fail_action("video", str(result.get("reason", "")))


## 剧本驱动的一次性射击（训练假人）：交给场景用统一开火链执行。
func _act_scripted_shot(action: Dictionary) -> void:
	if port == null:
		_fail_action("scripted_shot", "没有执行端口")
		return
	var shots: Array = action.get("shots", []) as Array
	var flag: String = str(action.get("flag", ""))
	var result: Dictionary = port.scripted_shots(shots, flag)
	if not bool(result.get("ok", false)):
		_fail_action("scripted_shot", str(result.get("reason", "")))


func _act_chapter_restart(_action: Dictionary) -> void:
	if port != null:
		port.clear_story_fx()
	view.hide_all()
	# 章节被跳过/重试：把演出收干净（取消 + 解锁 + 清撤退区域）
	if on_chapter_abort.is_valid():
		on_chapter_abort.call()


func _act_battle_start(_action: Dictionary) -> void:
	if not on_battle_start.is_valid():
		_fail_action("battle_start", "场景没有提供战斗开始入口")
		return
	on_battle_start.call()


func _act_spawn_unit(action: Dictionary) -> void:
	if port == null:
		_fail_action("spawn_unit", "没有执行端口")
		return
	var entry: Dictionary = action.get("entry", {}) if action.get("entry", {}) is Dictionary else {}
	# 旧剧本把 cell 写在 entry 里；两种写法都支持，否则会落到 (0,0) 左上角。
	var raw_cell: Variant = action.get("cell", entry.get("cell", []))
	var cell: Vector2i = _cell_of(raw_cell)
	var result: Dictionary = port.spawn_unit(entry, cell)
	if not bool(result["ok"]):
		_fail_or_warn(action, "spawn_unit", str(result["reason"]))
		return
	_say("[剧本] 单位入场：u%d" % int(result["unit_id"]))


func _act_move_unit(action: Dictionary) -> void:
	if port == null:
		_fail_action("move_unit", "没有执行端口")
		return
	var unit_id: int = int(action.get("unit", -1))
	# 演出走位（bug 9/10）：带 these 任一可选字段 → 走 stage_walk（相对锚点/朝向锁定/普通速度视觉先行）
	var stage_opts: Dictionary = {}
	for key: String in ["relative_to", "offset", "face", "keep_facing", "paced", "stage_pose"]:
		if action.has(key):
			stage_opts[key] = action[key]
	var result: Dictionary
	if stage_opts.is_empty():
		result = port.move_unit(unit_id, _cell_of(action.get("cell", [])))
	else:
		result = port.stage_walk(unit_id, _cell_of(action.get("cell", [])), stage_opts)
	if not bool(result["ok"]):
		_fail_action("move_unit", str(result["reason"]))


func _act_lead_unit(action: Dictionary) -> void:
	if port == null:
		_fail_action("lead_unit", "没有执行端口")
		return
	var result: Dictionary = port.lead_unit(
		int(action.get("unit", -1)), _cell_of(action.get("target", [])),
		int(action.get("follower", 1)), int(action.get("max_gap", 4)))
	if not bool(result["ok"]):
		_fail_action("lead_unit", str(result["reason"]))


func _act_remove_unit(action: Dictionary) -> void:
	if port == null:
		_fail_action("remove_unit", "没有执行端口")
		return
	var recycle: bool = bool(action.get("recycle", false))
	var result: Dictionary = port.remove_unit(int(action.get("unit", -1)), not recycle)
	if not bool(result["ok"]):
		_fail_or_warn(action, "remove_unit", str(result["reason"]))


func _act_camera(action: Dictionary) -> void:
	if port == null:
		_fail_action("camera", "没有执行端口")
		return
	var mode: String = str(action.get("mode", "focus"))
	if mode == "follow":
		# 演出：镜头跟随某个单位（每帧平滑推向它所在格）
		var result_follow: Dictionary = port.follow_unit(int(action.get("unit", -1)))
		if not bool(result_follow["ok"]):
			_fail_action("camera", str(result_follow["reason"]))
		return
	if mode == "stop":
		port.stop_follow()
		return
	if mode != "focus":
		_fail_action("camera", "暂不支持的镜头模式：%s" % mode)
		return
	var cells: Array = action.get("cells", []) if action.get("cells", []) is Array else []
	var result: Dictionary = port.focus_cells(cells) if not cells.is_empty() else port.focus_cell(_cell_of(action.get("cell", [])))
	if not bool(result["ok"]):
		_fail_action("camera", str(result["reason"]))


func _act_refill_ammo(action: Dictionary) -> void:
	if port == null:
		_fail_action("refill_ammo", "没有执行端口")
		return
	var result: Dictionary = port.refill_ammo(int(action.get("unit", 1)))
	if not bool(result["ok"]):
		_fail_or_warn(action, "refill_ammo", str(result["reason"]))


func _act_beacon(action: Dictionary) -> void:
	if port == null:
		_fail_action("beacon", "没有执行端口")
		return
	var on: bool = bool(action.get("on", true))
	port.show_beacon(_cell_of(action.get("cell", [])), on)


## 剧本跳过某波（SKIP）：把它算作已清空，并让该波还活着的敌人撤场。
## 不补这一步的话，后续波（trigger=wave_cleared）永远不会刷。
func _act_wave_force_clear(action: Dictionary) -> void:
	if port == null:
		_fail_action("wave_force_clear", "没有执行端口")
		return
	var result: Dictionary = port.force_wave_clear(int(action.get("wave", 0)))
	if not bool(result["ok"]):
		_fail_action("wave_force_clear", str(result["reason"]))


## 演出编排：把一串原语交给场景的 CinematicRunner 顺序执行；
## 跑完会写 cine_<id>_done 标志，剧本用 wait type=flag 等它（数据驱动，无地图专属代码）。
func _act_cine(action: Dictionary) -> void:
	if port == null:
		_fail_action("cine", "没有执行端口")
		return
	var sequence_id: String = str(action.get("id", ""))
	if sequence_id.is_empty():
		_fail_action("cine", "缺少 id")
		return
	var steps: Array = action.get("steps", []) as Array
	var result: Dictionary = port.start_cinematic(sequence_id, steps)
	if not bool(result["ok"]):
		_fail_action("cine", str(result["reason"]))


## 演出输入锁：演出期间玩家只能看着（用户 2026-12-05）。
## on=true 上锁、on=false 解锁（解锁会把「轮到你了」的选中与技能栏还回去）。
func _act_input_lock(action: Dictionary) -> void:
	if port == null:
		_fail_action("input_lock", "没有执行端口")
		return
	port.set_input_lock(bool(action.get("on", true)))


func _act_enemies_leave(action: Dictionary) -> void:
	if port == null:
		_fail_action("enemies_leave", "没有执行端口")
		return
	var result: Dictionary = port.remove_enemies()
	if not bool(result["ok"]):
		_fail_or_warn(action, "enemies_leave", str(result["reason"]))


func _act_scene_change(action: Dictionary) -> void:
	if port == null:
		_fail_action("scene_change", "没有执行端口")
		return
	var result: Dictionary = port.request_scene(str(action.get("path", "")))
	if not bool(result["ok"]):
		_fail_action("scene_change", str(result["reason"]))


## 剧本换 BGM：交给场景的 BgmPlayer（表现层唯一所有者）。
## spec = {"path": "res://…"} 或 {"random": ["fight_1.ogg", …]}（战斗开始随机一首）。
func _act_bgm(action: Dictionary) -> void:
	if port == null:
		_fail_action("bgm", "没有执行端口")
		return
	var result: Dictionary = port.play_bgm(action)
	if not bool(result["ok"]):
		_fail_or_warn(action, "bgm", str(result["reason"]))


## 世界副作用补跑（SKIP）时的失败出口：warning 而不是 error。
## 为什么要区分：补跑是"尽力而为"，本章的动作在场上已经没有作用对象（例如没敌人可撤场）
## 属于正常情况，不该在控制台刷红；但仍然必须留痕（AGENTS §11 禁止静默）。
func _fail_or_warn(action: Dictionary, op: String, reason: String) -> void:
	if bool(action.get("world_skip", false)):
		push_warning("BattleStoryHost: 跳过章节补跑 %s 未生效：%s" % [op, reason])
		return
	_fail_action(op, reason)


func _fail_action(op: String, reason: String) -> void:
	push_error("BattleStoryHost: 剧本动作失败 %s：%s" % [op, reason])
	Reject.warn("剧本", "%s 失败：%s" % [op, reason], "")
	_say("[剧本] %s 失败：%s" % [op, reason])


func _cell_of(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() == 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i(-1, -1)


func _say(text: String) -> void:
	if _hud.is_valid():
		_hud.call(text)
