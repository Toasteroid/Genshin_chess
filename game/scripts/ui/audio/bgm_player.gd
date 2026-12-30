class_name BgmPlayer
extends Node
## 表现层：BGM 播放器（战斗 / 剧情共用，唯一所有者是它自己）。
##
## 为什么单独一个类：剧本动作 `bgm` 之前没有音频总线，只能显式失败；
## 音乐切换需要「同一首不重播 / 换曲淡入淡出 / 随机清单」几件小事，
## 塞进 BattleScene 只会让那个类继续膨胀（AGENTS §8.6）。
##
## 依赖方向：ui/audio（表现层）→ 无。只 load res:// 音频资源，不引用 core/systems/其它 ui。

## 换曲淡入淡出时长（秒）。测试只断言 current_path()，与时长无关。
const FADE_SECONDS: float = 0.5
## 只写文件名（如 "village.ogg"）时补这个前缀
const AUDIO_DIR: String = "res://assets/audio/"

## 常驻实例的分组名（跨场景共享同一个播放器，切场景时音乐「接着播」而不是从头播）
const GROUP: StringName = &"bgm_player"

signal track_changed(path: String)

var _player: AudioStreamPlayer = null
var _current: String = ""
var _history: Array[String] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 上一张随机清单的签名（排序后拼接）。同一张清单且还在播 = 不重播：
## 这样「每一波章节开头都写一条 combat bgm」既能在读档续到该章时补上音乐，
## 又不会在连打三波时每波都被重新随机一首。
var _pool_signature: String = ""
## 还没挂到树上时收到的第一次请求（_ready 后补播）
var pending_spec: Dictionary = {}
var _tween: Tween = null
var _warn: Callable = Callable()
## 当前曲目是否循环（默认 true；剧本 bgm 可写 loop:false —— 仅 MV 用，播完即止，不重播）
var _looping: bool = true


## 取全局唯一的播放器（挂在 SceneTree.root 下，所以换场景不会重建/重播）。
## 为什么不用 autoload：新增 autoload 要改 project.godot 并登记；这里用分组 + root 常驻节点，
## 语义一样（全局唯一、跨场景存活），且不引入新的全局单例登记。
static func acquire(tree: SceneTree) -> BgmPlayer:
	if tree == null:
		return null
	var existing: Node = tree.get_first_node_in_group(GROUP)
	if existing is BgmPlayer and is_instance_valid(existing):
		return existing as BgmPlayer
	var created: BgmPlayer = BgmPlayer.new()
	created.name = "BgmPlayer"
	created.add_to_group(GROUP)
	# 不能在 root 装配子节点期间直接 add_child（welcome 页 _ready 里试过：
	# "Parent node is busy setting up children"）。延迟挂载，播放请求先排队，_ready 后补播。
	tree.root.add_child.call_deferred(created)
	return created


func _ready() -> void:
	_rng.randomize()
	_player = AudioStreamPlayer.new()
	_player.name = "BgmStream"
	_player.finished.connect(_on_player_finished)
	add_child(_player)
	if not pending_spec.is_empty():
		var queued: Dictionary = pending_spec
		pending_spec = {}
		play_spec(queued)


## 可选：注入「玩家可见的提示」出口（场景的 HUD）。不注入也能跑，只写控制台。
func bind_warn(callable: Callable) -> void:
	_warn = callable


## spec = {"path": "res://…"} 或 {"random": ["fight_1.ogg", …]}；可选 "loop": false（只播一遍，不循环）。
## 返回 {ok: bool, path: String, reason: String}；随机到坏文件时换下一个可用的。
func play_spec(spec: Dictionary) -> Dictionary:
	var loop: bool = bool(spec.get("loop", true))
	var pool: Array[String] = []
	var random_list: Variant = spec.get("random", [])
	if random_list is Array and not (random_list as Array).is_empty():
		for raw: Variant in random_list:
			var item: String = _resolve(str(raw))
			if not item.is_empty():
				pool.append(item)
	else:
		var single: String = _resolve(str(spec.get("path", "")))
		if not single.is_empty():
			pool.append(single)
	if pool.is_empty():
		return _refuse("bgm 未指定 path 或 random")
	if _player == null:
		# 播放器还没 _ready（常驻节点是延迟挂载的）：先记下这次请求
		pending_spec = spec.duplicate(true)
		return {"ok": true, "path": "", "reason": "queued"}
	var sorted_pool: Array[String] = pool.duplicate()
	sorted_pool.sort()
	var signature: String = "\n".join(sorted_pool)
	# 一次性曲目（loop=false，如 MV 的 BGM）每次都要重新起播：即使清单签名相同也不走 same_list。
	if loop and signature == _pool_signature and _player != null and _player.playing and not _current.is_empty():
		return {"ok": true, "path": _current, "reason": "same_list"}
	var chosen: String = pool[_rng.randi_range(0, pool.size() - 1)]
	var result: Dictionary = play(chosen, loop)
	if not bool(result["ok"]) and pool.size() > 1:
		for candidate: String in pool:
			var retry: Dictionary = play(candidate, loop)
			if bool(retry["ok"]):
				_pool_signature = signature
				return retry
	if bool(result["ok"]):
		_pool_signature = signature
	return result


## 播放一首；同一首正在播 = 不重播（loop=true 时）。返回 {ok, path, reason}。
## loop=false：只播一遍（AudioStreamPlayer.finished 后清空当前曲目，不重播）；默认 true。
func play(path: String, loop: bool = true) -> Dictionary:
	if _player == null:
		return _refuse("播放器未就绪：%s" % path)
	var full: String = _resolve(path)
	if full.is_empty():
		return _refuse("bgm 路径为空")
	if loop and full == _current and _player.playing:
		return {"ok": true, "path": full, "reason": "already_playing"}
	if not ResourceLoader.exists(full):
		return _refuse("找不到音频：%s" % full)
	var stream: AudioStream = load(full) as AudioStream
	if stream == null:
		return _refuse("音频加载失败：%s" % full)
	_apply_loop(stream, loop)
	_looping = loop
	_current = full
	_pool_signature = ""
	_history.append(full)
	_player.stream = stream
	_player.volume_db = -40.0
	_player.play()
	_fade_to(0.0)
	track_changed.emit(full)
	return {"ok": true, "path": full, "reason": ""}


func stop() -> void:
	if _player == null:
		return
	_player.stop()
	_current = ""
	_pool_signature = ""
	pending_spec = {}
	_kill_tween()


func current_path() -> String:
	return _current


## 播放过的曲目（按时间顺序，测试/诊断用）。
func history() -> Array[String]:
	return _history.duplicate()


## 当前播放位置（秒）。跨场景「接着播」的守卫用：换场景后不能回到 0。
func playback_seconds() -> float:
	if _player == null:
		return 0.0
	return _player.get_playback_position()


func is_playing() -> bool:
	return _player != null and _player.playing


## 当前曲目是否循环（诊断/测试用）。
func is_looping() -> bool:
	return _looping


# ---------------------------------------------------------------- 内部

## BGM 默认循环（ogg/mp3 暴露 loop 属性；wav 不循环由作者保证）。
## loop=false 时显式关闭循环：用于 MV 段「只播一遍、不循环」（用户 2026-12-27 口径：仅在 MV 里面 BGM 不循环）。
func _apply_loop(stream: AudioStream, loop: bool = true) -> void:
	var ogg: AudioStreamOggVorbis = stream as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = loop
		return
	var mp3: AudioStreamMP3 = stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = loop


## 一次性曲目播完：清空当前曲目（不重播、也不需要再 fade）。
func _on_player_finished() -> void:
	if _looping:
		return
	_current = ""
	_pool_signature = ""
	_kill_tween()


func _resolve(path: String) -> String:
	var trimmed: String = path.strip_edges()
	if trimmed.is_empty():
		return ""
	return trimmed if trimmed.begins_with("res://") else AUDIO_DIR + trimmed


func _fade_to(target_db: float) -> void:
	_kill_tween()
	if not is_inside_tree():
		_player.volume_db = target_db
		return
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_property(_player, "volume_db", target_db, FADE_SECONDS)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


## 失败出口：控制台 + （可选）HUD，绝不静默（AGENTS §11）
func _refuse(reason: String) -> Dictionary:
	push_warning("BgmPlayer: %s" % reason)
	Reject.warn("BGM", reason, "")
	if _warn.is_valid():
		_warn.call("音乐：%s" % reason)
	return {"ok": false, "path": "", "reason": reason}
