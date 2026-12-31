extends Node
## P5+ 看板遥测桥：只读监听 BattleSession.telemetry_event，把行动/AI 决策/棋盘快照
## 以非阻塞 HTTP POST 推给本机测试看板（/api/ai/event）。不写任何游戏状态；
## 找不到看板时静默且有界缓存，不影响战斗与测试。headless/测试默认关闭。

const Payload = preload("res://scripts/ui/battle/telemetry/ai_dashboard_payload.gd")
const MAX_QUEUE: int = 300
const RETRY_DELAY_MS: int = 900
const REDISCOVER_MS: int = 3000

var enabled: bool = false
var base_url: String = ""
var battle_id: String = ""
var level_id: String = ""
var title: String = ""
var _explicit_url: bool = false
var _scenario: BattleScenario = null
var _session: BattleSession = null
var _balance: CombatBalance = null
var _pathfinder: BattlePathfinder = null
var _grid: GridState = null
var _transport: Callable = Callable()
var _http: HTTPRequest = null
var _queue: Array[Dictionary] = []
var _sending: bool = false
var _connected: bool = false
var _started: bool = false
var _ended: bool = false
var _retry_at_ms: int = 0
var _last_rediscover_ms: int = 0
var _failure_logged: bool = false
var _sent_count: int = 0
var _dropped_count: int = 0


static func normalize_base_url(url: String) -> String:
	var s: String = url.strip_edges()
	if s.is_empty():
		return ""
	if not (s.begins_with("http://") or s.begins_with("https://")):
		s = "http://" + s
	if not s.ends_with("/"):
		s += "/"
	return s


static func scheduler_data_dir() -> String:
	var override_dir: String = OS.get_environment("GMAT_SCHEDULER_DATA_DIR").strip_edges()
	if not override_dir.is_empty():
		return override_dir
	var local: String = OS.get_environment("LOCALAPPDATA").strip_edges()
	if not local.is_empty():
		return local.path_join("GenshinChess").path_join("test_scheduler")
	return ""


static func discover_from_run_files() -> String:
	var dir: String = scheduler_data_dir()
	if dir.is_empty():
		return ""
	for file_name: String in ["active_run.json", "idle_run.json"]:
		var path: String = dir.path_join(file_name)
		if not FileAccess.file_exists(path):
			continue
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var text: String = f.get_as_text()
		f.close()
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			var url: String = str((parsed as Dictionary).get("url", ""))
			if not url.is_empty():
				return normalize_base_url(url)
	return ""


## 解析开关/URL（不修改状态；测试可直接断言）。
static func resolve_config() -> Dictionary:
	var args: Array = OS.get_cmdline_user_args() + OS.get_cmdline_args()
	var enable_env: String = OS.get_environment("GMAT_AI_DASHBOARD").strip_edges().to_lower()
	if enable_env == "0" or enable_env == "false" or enable_env == "off":
		return {"enabled": false, "base_url": "", "explicit": false, "reason": "disabled_env"}
	var url: String = OS.get_environment("GMAT_AI_DASHBOARD_URL").strip_edges()
	if url.is_empty():
		for arg: String in args:
			if arg.begins_with("--ai-dashboard-url="):
				url = arg.substr("--ai-dashboard-url=".length()).strip_edges()
	if not url.is_empty():
		return {"enabled": true, "base_url": normalize_base_url(url), "explicit": true, "reason": "explicit_url"}
	var headless: bool = DisplayServer.get_name() == "headless" or args.has("--headless")
	if headless and not (enable_env == "1" or enable_env == "true" or enable_env == "on"):
		return {"enabled": false, "base_url": "", "explicit": false, "reason": "headless_default_off"}
	var discovered: String = discover_from_run_files()
	if not discovered.is_empty():
		return {"enabled": true, "base_url": discovered, "explicit": false, "reason": "scheduler_files"}
	return {"enabled": true, "base_url": "http://127.0.0.1:8787/", "explicit": false, "reason": "default_port"}


static func make_battle_id(scenario: BattleScenario) -> String:
	var raw_id: String = "battle"
	if scenario != null:
		var sid: String = str(scenario.id)
		if not sid.is_empty():
			raw_id = sid
	var safe: String = ""
	for i: int in range(raw_id.length()):
		var ch: String = raw_id.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-" or ch == ".":
			safe += ch
		else:
			safe += "_"
	var ms: int = int(Time.get_unix_time_from_system() * 1000.0)
	return "%s-%d-%d" % [safe, ms, OS.get_process_id()]


func setup(p_scenario: BattleScenario, p_session: BattleSession, p_balance: CombatBalance,
		p_pathfinder: BattlePathfinder, opts: Dictionary = {}) -> void:
	_scenario = p_scenario
	_session = p_session
	_balance = p_balance
	_pathfinder = p_pathfinder
	_grid = p_scenario.grid if p_scenario != null else null
	var config: Dictionary = resolve_config()
	if opts.has("enabled"):
		config["enabled"] = bool(opts.get("enabled"))
	if opts.has("base_url"):
		config["base_url"] = normalize_base_url(str(opts.get("base_url")))
		config["explicit"] = true
	enabled = bool(config.get("enabled", false))
	_explicit_url = bool(config.get("explicit", false))
	if not enabled or p_scenario == null or p_session == null or _grid == null:
		enabled = false
		set_process(false)
		return
	base_url = normalize_base_url(str(config.get("base_url", "")))
	level_id = str(opts.get("level_id", "")) if opts.has("level_id") else str(p_scenario.id)
	title = str(opts.get("title", level_id)) if opts.has("title") else level_id
	battle_id = str(opts.get("battle_id", make_battle_id(p_scenario))) if opts.has("battle_id") else make_battle_id(p_scenario)
	if opts.has("transport"):
		_transport = opts.get("transport") as Callable
	if not _transport.is_valid():
		_http = HTTPRequest.new()
		_http.name = "Http"
		_http.timeout = 1.5
		add_child(_http)
		_http.request_completed.connect(_on_request_completed)
	if not _session.telemetry_event.is_connected(_on_telemetry):
		_session.telemetry_event.connect(_on_telemetry)
	_started = true
	_ended = false
	_last_rediscover_ms = Time.get_ticks_msec()
	_enqueue({
		"type": "battle_start",
		"battleId": battle_id,
		"title": title,
		"levelId": level_id,
		"board": Payload.board_static(_scenario, _grid),
		"units": Payload.units_snapshot(_scenario, _grid),
		"doors": Payload.doors_snapshot(_grid),
	})
	set_process(true)


func _exit_tree() -> void:
	if _session != null and is_instance_valid(_session) and _session.has_method("emit_telemetry"):
		if _session.telemetry_event.is_connected(_on_telemetry):
			_session.telemetry_event.disconnect(_on_telemetry)
	if enabled and _started and not _ended:
		_ended = true
		_enqueue({
			"type": "battle_end",
			"battleId": battle_id,
			"round": _session.round_number() if _session != null and is_instance_valid(_session) else 0,
			"result": _session_result_text(),
		})
		_pump()


func _session_result_text() -> String:
	if _session == null:
		return ""
	for method_name: String in ["over_text", "result_text", "result_summary"]:
		if _session.has_method(method_name):
			var v: Variant = _session.call(method_name)
			if v != null and not str(v).is_empty():
				return str(v)
	return "over" if _session.is_over() else ""


func _process(_delta: float) -> void:
	if not enabled or _ended:
		return
	if _session != null and _session.is_over():
		_ended = true
		_enqueue({
			"type": "battle_end",
			"battleId": battle_id,
			"round": _session.round_number(),
			"result": _session_result_text(),
		})
	if not _explicit_url and not _connected and Time.get_ticks_msec() - _last_rediscover_ms >= REDISCOVER_MS:
		_last_rediscover_ms = Time.get_ticks_msec()
		var found: String = discover_from_run_files()
		if not found.is_empty() and found != base_url:
			base_url = found
			_retry_at_ms = 0
	if not _sending and not _queue.is_empty() and Time.get_ticks_msec() >= _retry_at_ms:
		_pump()


func pending_count() -> int:
	return _queue.size()


func sent_count() -> int:
	return _sent_count


func dropped_count() -> int:
	return _dropped_count


func is_connected_to_dashboard() -> bool:
	return _connected


func flush_now() -> void:
	_retry_at_ms = 0
	_pump()


func _enqueue(event: Dictionary) -> void:
	event["battleId"] = battle_id
	if not event.has("at"):
		event["at"] = int(Time.get_unix_time_from_system() * 1000.0)
	if _queue.size() >= MAX_QUEUE:
		_queue.pop_front()
		_dropped_count += 1
	_queue.append(event)
	_pump()


func _pump() -> void:
	if not enabled or _sending or _queue.is_empty() or base_url.is_empty():
		return
	var event: Dictionary = _queue[0]
	if _transport.is_valid():
		_sending = true
		var ok: bool = bool(_transport.call(base_url, event))
		_sending = false
		if ok:
			_queue.pop_front()
			_sent_count += 1
			_connected = true
			_failure_logged = false
			_retry_at_ms = 0
			if not _queue.is_empty():
				_pump()
		else:
			_connected = false
			_retry_at_ms = Time.get_ticks_msec() + RETRY_DELAY_MS
			if not _failure_logged:
				_failure_logged = true
				print("[AI-TELEMETRY] 看板不可用，事件保留在内存队列中（不阻塞游戏）")
		return
	if _http == null:
		return
	_sending = true
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	var err: int = _http.request(base_url + "api/ai/event", headers, HTTPClient.METHOD_POST, JSON.stringify(event))
	if err != OK:
		_sending = false
		_connected = false
		_retry_at_ms = Time.get_ticks_msec() + RETRY_DELAY_MS
		if not _failure_logged:
			_failure_logged = true
			print("[AI-TELEMETRY] 看板不可用，事件保留在内存队列中（不阻塞游戏）")


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_sending = false
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		if not _queue.is_empty():
			_queue.pop_front()
			_sent_count += 1
		_connected = true
		_failure_logged = false
		_retry_at_ms = 0
		if not _queue.is_empty():
			_pump()
		return
	_connected = false
	if response_code >= 400 and response_code < 500 and not _queue.is_empty():
		# 载荷被后端拒绝：丢弃该事件避免卡死后续队列，同时留下一次控制台记录（不刷屏）。
		_queue.pop_front()
		_dropped_count += 1
		if not _failure_logged:
			_failure_logged = true
			push_warning("[AI-TELEMETRY] 看板拒绝了遥测事件（HTTP %d），已跳过该事件" % response_code)
		_retry_at_ms = 0
		if not _queue.is_empty():
			_pump()
		return
	_retry_at_ms = Time.get_ticks_msec() + RETRY_DELAY_MS
	if not _failure_logged:
		_failure_logged = true
		print("[AI-TELEMETRY] 看板不可用，事件保留在内存队列中（不阻塞游戏）")


func _on_telemetry(payload: Dictionary) -> void:
	if not enabled or _ended:
		return
	var kind: String = str(payload.get("type", ""))
	var actor_id: int = int(payload.get("actor_id", -1))
	var actor: UnitState = _scenario.unit_by_id(actor_id) if _scenario != null and actor_id >= 0 else null
	if actor == null:
		return
	var actor_info: Dictionary = Payload.actor_summary(actor, _scenario, _grid)
	if kind == "action":
		var raw_action: Variant = payload.get("action", null)
		var action_obj: Variant = raw_action if raw_action is BattleAction else null
		var synthetic: String = str(payload.get("synthetic", ""))
		var at: Dictionary = Payload.action_telemetry(action_obj, actor, _scenario, _grid, synthetic)
		var ev: Dictionary = {
			"type": "action",
			"seq": int(payload.get("seq", 0)),
			"round": int(payload.get("round", 0)),
			"actor": actor_info,
			"action": at.get("action", {}),
			"overlay": at.get("overlay", {}),
			"units": Payload.units_snapshot(_scenario, _grid),
			"doors": Payload.doors_snapshot(_grid),
		}
		_enqueue(ev)
	elif kind == "ai_decision":
		var raw_decision: Variant = payload.get("decision", null)
		if not (raw_decision is AiDecision):
			return
		var decision: AiDecision = raw_decision as AiDecision
		var action_seq: int = int(payload.get("action_seq", -1))
		var submitted: bool = bool(payload.get("submitted", false))
		var ev2: Dictionary = {
			"type": "ai_decision",
			"round": int(payload.get("round", 0)),
			"actor": actor_info,
			"action_seq": action_seq,
			"submitted": submitted,
			"decision": Payload.decision_telemetry(decision, actor, _scenario),
		}
		if action_seq < 0 or not submitted:
			var actor_cell: Vector2i = _grid.get_cell_of(actor.unit_id) if _grid.has_unit(actor.unit_id) else Vector2i(-1, -1)
			ev2["overlay"] = Payload.overlay_from_decision(decision, actor_cell, _grid)
			ev2["units"] = Payload.units_snapshot(_scenario, _grid)
			ev2["doors"] = Payload.doors_snapshot(_grid)
		_enqueue(ev2)
