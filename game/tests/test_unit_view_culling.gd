extends SceneTree
## 87 单位卡顿的两个守卫（2026-12-13 用户报障：87 单位下卡）：
##   ① 外观：每单位都有**自洽**的小人层（体型 ↔ 衣服后缀配对，贴图都存在），且确实随机；
##   ② 性能机制：屏幕外的单位**不再每帧重绘**（视野裁剪），屏幕内的照常动。
## 说明：帧时间本身不适合做 CI 断言（机器差异大），所以断言的是**机制**：
##       屏幕外单位的图标晃动相位不再推进 ⇒ 它没有在每帧 queue_redraw。

const Pack = preload("res://scenes/battle/battle.tscn")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 87 单位：外观随机化 + 视野裁剪 ===")
	var battle = Pack.instantiate()
	battle.level_id = "betegale_lake_01"
	battle.pacing_enabled = false
	battle.auto_advance = false
	root.add_child(battle)
	await _frames(12)
	_check("场景起来了（%s）" % str(battle.session != null), battle.session != null)
	if battle.session == null:
		_quit()
		return

	_test_pawns(battle)
	await _test_culling(battle)
	battle.queue_free()
	_quit()


## ① 外观：**只有 80 个倒地幸存者**随机（且随机一次就固化落盘），
##    主角与愚人众部队保持各自单位配置里的原设（用户 2026-12-13 口径）。
func _test_pawns(battle) -> void:
	var body_types: Dictionary = {}
	var apparel_kinds: Dictionary = {}
	var missing: Array[String] = []
	var mismatch: Array[String] = []
	var randomised: int = 0
	for unit: UnitState in battle.scenario.units:
		var layers: Dictionary = unit.pawn_layers()
		if layers.is_empty():
			continue
		var body_path: String = str(layers.get("body", ""))
		var apparel_path: String = str(layers.get("apparel", ""))
		if not body_path.is_empty():
			var body_type: String = body_path.get_file().replace("naked_", "")
			body_types[body_type] = true
			# 幸存者随机外观的硬约定：preset 衣服后缀必须等于体型（<item>_<type>），否则整层贴图找不到 → 小人变裸。
			# 手写配置的敌人画稿层（enemy/done）不在这条约定里，不用 _<body_type> 后缀。
			if not apparel_path.is_empty():
				apparel_kinds[apparel_path.get_file()] = true
				if str(unit.config_id) == "fae_survivor" and not apparel_path.ends_with("_" + body_type):
					mismatch.append("%s→%s" % [body_type, apparel_path.get_file()])
		# 每层贴图是否存在：路径拼装口径只认 PawnSprite.layer_path（通用层 front/side/back、角色层 south/east/north）
		var probe_sprite: PawnSprite = PawnSprite.new()
		probe_sprite.setup(layers)
		for dir: String in ["south", "east", "north"]:
			probe_sprite.set_facing(dir)
			for layer: String in PawnSprite.BODY_LAYERS:
				var base: String = str(layers.get(layer, ""))
				if base.is_empty():
					continue
				var tex_path: String = probe_sprite.layer_path(layer)
				if tex_path.is_empty() or not FileAccess.file_exists(tex_path):
					missing.append(tex_path.get_file() if not tex_path.is_empty() else "%s/%s" % [layer, dir])
		if str(unit.config_id) == "fae_survivor":
			randomised += 1
	_check("80 个幸存者都有随机外观（%d 个）" % randomised, randomised == 80)
	_check("随机出了多种体型（%s）" % str(body_types.keys()), body_types.size() >= 4)
	_check("随机出了多种衣服（%d 种）" % apparel_kinds.size(), apparel_kinds.size() >= 10)
	_check("体型与衣服后缀全部配对（%s）" % str(mismatch.slice(0, 3)), mismatch.is_empty())
	_check("所有层级贴图都存在（缺 %d 个：%s）" % [missing.size(), str(missing.slice(0, 3))],
		missing.is_empty())

	# 主角与愚人众：必须用各自单位配置里的原设（不许被随机）
	var level: Dictionary = ConfigLoader.read_json("res://data/maps/betegale_lake_01.json")
	var entries_with_pawn: int = 0
	for entry: Variant in (level.get("units", []) as Array):
		if (entry as Dictionary).has("pawn"):
			entries_with_pawn += 1
			if str((entry as Dictionary).get("config", "")) != "fae_survivor":
				_check("非幸存者也带了 pawn 覆盖（%s）" % str(entry), false)
	_check("关卡里只有幸存者写了外观覆盖（%d 条）" % entries_with_pawn, entries_with_pawn == 80)
	var alyosha_config: Dictionary = ConfigLoader.read_json("res://data/units/alyosha.json")
	var alyosha_unit: UnitState = null
	var soldier_unit: UnitState = null
	for unit: UnitState in battle.scenario.units:
		if str(unit.config_id) == "alyosha":
			alyosha_unit = unit
		elif str(unit.config_id) == "fatui_line_infantry" and soldier_unit == null:
			soldier_unit = unit
	if alyosha_unit != null:
		_check("主角用的是配置原设（%s）" % str(alyosha_unit.pawn_layers().get("body", "")),
			str(alyosha_unit.pawn_layers().get("body", ""))
				== str((alyosha_config.get("pawn", {}) as Dictionary).get("body", "")))
	if soldier_unit != null:
		var soldier_config: Dictionary = ConfigLoader.read_json("res://data/units/fatui_line_infantry.json")
		_check("愚人众用的是配置原设（%s）" % str(soldier_unit.pawn_layers().get("body", "")),
			str(soldier_unit.pawn_layers().get("body", ""))
				== str((soldier_config.get("pawn", {}) as Dictionary).get("body", "")))


## ② 性能机制：屏幕外不重绘、屏幕内照常
func _test_culling(battle) -> void:
	# 找两个幸存者：一个放到相机中心（屏内），一个留在远处（屏外）
	var survivors: Array[UnitState] = []
	for unit: UnitState in battle.scenario.units:
		if unit.is_survivor() and not unit.is_gone():
			survivors.append(unit)
	_check("有幸存者（%d）" % survivors.size(), survivors.size() >= 2)
	if survivors.size() < 2:
		return
	var near_unit: UnitState = survivors[0]
	var far_unit: UnitState = survivors[survivors.size() - 1]
	battle.camera_controller.focus_on(battle.grid.get_cell_of(near_unit.unit_id))
	await _frames(4)
	var near_view: UnitView = battle.unit_views.views.get(near_unit.unit_id, null)
	var far_view: UnitView = battle.unit_views.views.get(far_unit.unit_id, null)
	_check("两个视图都在（%s / %s）" % [str(near_view != null), str(far_view != null)],
		near_view != null and far_view != null)
	if near_view == null or far_view == null:
		return
	_check("相机中心那个在视野内", near_view.is_inside_camera_view())
	_check("远处那个在视野外", not far_view.is_inside_camera_view())
	_check("两个都挂着状态图标（前置）",
		not near_view.floating_icon_paths().is_empty() and not far_view.floating_icon_paths().is_empty())

	# 屏内：相位推进（真的在晃）；屏外：相位冻结（不再每帧重绘）
	var near_before: float = near_view.icon_bob_offset()
	var far_before: float = far_view.icon_bob_offset()
	await _frames(24)
	var near_after: float = near_view.icon_bob_offset()
	var far_after: float = far_view.icon_bob_offset()
	_check("屏内单位图标在晃（%.3f → %.3f）" % [near_before, near_after],
		not is_equal_approx(near_before, near_after))
	_check("屏外单位图标停摆（%.3f → %.3f）" % [far_before, far_after],
		is_equal_approx(far_before, far_after))
	# 把远处的那个挪进视野：它应该重新开始晃
	battle.camera_controller.focus_on(battle.grid.get_cell_of(far_unit.unit_id))
	await _frames(24)
	var far_after2: float = far_view.icon_bob_offset()
	_check("滚回视野后重新开始晃（%.3f）" % far_after2, not is_equal_approx(far_after2, far_after))


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _quit() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
