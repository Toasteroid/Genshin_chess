extends SceneTree
## 章节作用域（DEVELOPMENT.md §7.2 第 3 道防线）：
##   ① 正常关卡：作用域 = 本卷 + shared，装配不报错；
##   ② 跨卷引用：check_level 必须逐条记违规（注入归属，证明判定真的生效）；
##   ③ 真实入口：关卡缺 volume → 战斗**拒绝开始**（scenario 为空 + HUD 文案 + Reject 留痕）。

const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const VolumeScopeClass = preload("res://scripts/systems/assembly/volume_scope.gd")
const RejectClass = preload("res://scripts/ui/battle/reject.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 章节作用域（运行时守卫） ===")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	_test_scope_allows_shared_only_plus_own()
	_test_check_level_catches_cross_volume()
	_test_chain_catches_deep_reference()
	await _test_real_level_starts()
	await _test_chain_refuses_battle()
	await _test_missing_volume_refuses_battle()
	await _test_fixture_level_starts()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## ① 作用域集合：本卷 + shared 放行，别的卷拒绝
func _test_scope_allows_shared_only_plus_own() -> void:
	var scope = VolumeScopeClass.new()
	scope.setup("vol2")
	_check("setup 后 allowed = [vol2, shared]（%s）" % str(scope.allowed),
		scope.allowed == ["vol2", "shared"])
	_check("shared 内容放行", scope.allows("shared"))
	_check("本卷内容放行", scope.allows("vol2"))
	_check("vol1 内容拒绝", not scope.allows("vol1"))
	var empty = VolumeScopeClass.new()
	var violations: Array = empty.setup("")
	_check("缺 volume = 立即违规（%s）" % str(violations.size()), violations.size() == 1)
	_check("缺 volume 的作用域无效", not empty.is_valid())


## ② 跨卷引用：用注入的归属表构造 vol2 关卡引用 vol1 单位/武器
func _test_check_level_catches_cross_volume() -> void:
	var scope = VolumeScopeClass.new()
	scope.owners_override = {
		"units": {"vol1_unit": "vol1"},
		"weapons": {"vol1_weapon": "vol1", "shared_weapon": "shared"},
	}
	scope.setup("vol2")
	var level: Dictionary = {
		"volume": "vol2",
		"units": [{"config": "vol1_unit", "main_weapon": "shared_weapon"}],
		"waves": [{"units": [{"config": "vol1_unit", "main_weapon": "vol1_weapon"}]}],
	}
	var violations: Array = scope.check_level(level)
	_check("跨卷单位被记违规（%d 条）" % violations.size(), violations.size() >= 2)
	var has_unit: bool = false
	var has_weapon: bool = false
	for violation: Dictionary in violations:
		var detail: String = str(violation.get("detail", ""))
		if detail.contains("vol1_unit"):
			has_unit = true
		if detail.contains("vol1_weapon"):
			has_weapon = true
	_check("违规里点名了跨卷单位", has_unit)
	_check("违规里点名了跨卷武器（波次也被扫到）", has_weapon)
	var good_scope = VolumeScopeClass.new()
	good_scope.owners_override = {"units": {"shared_unit": "shared"}, "weapons": {"shared_weapon": "shared"}}
	good_scope.setup("vol2")
	var ok_level: Dictionary = {"volume": "vol2",
		"units": [{"config": "shared_unit", "main_weapon": "shared_weapon"}]}
	_check("只引用 shared 的关卡 0 违规（%s）" % str(good_scope.check_level(ok_level).size()),
		good_scope.check_level(ok_level).is_empty())


## 边界②（2026-12-07）：运行期必须走**引用链**，不能只看关卡第一层。
## 旧实现只核关卡 JSON 里的 unit/main_weapon，于是「shared 单位挂了 vol2 私有技能/装备/反应/Hediff」
## 在运行期完全看不出来（只有静态审计能发现，手改数据不跑门禁就漏了）。
func _test_chain_catches_deep_reference() -> void:
	var cases: Array = [
		{"unit": "vesna", "owners": {"units": {"vesna": "shared"}, "skills": {"vesna_takeoff": "vol2"}},
			"needle": "vesna_takeoff", "label": "技能"},
		{"unit": "vesna", "owners": {"units": {"vesna": "shared"}, "equipments": {"bandage": "vol2"}},
			"needle": "bandage", "label": "小道具(gear)"},
		{"unit": "vesna", "owners": {"units": {"vesna": "shared"}, "equipments": {"armor_light_01": "vol2"}},
			"needle": "armor_light_01", "label": "护甲(armor)"},
		# 监视已改为「任意远程武器自动授予」（bug 1），不再由角色 JSON 的 reactions 引用；
		# 这里改用显式列出 reactions 的角色（马克西姆：opportunist 借机攻击）验证引用链仍能抓到反应归属。
		{"unit": "maxim", "owners": {"units": {"maxim": "shared"}, "reactions": {"opportunist": "vol2"}},
			"needle": "opportunist", "label": "反应"},
		{"unit": "alyosha", "owners": {"units": {"alyosha": "shared"}, "hediffs": {"alyosha_aim": "vol2"}},
			"needle": "alyosha_aim", "label": "技能→Hediff"},
	]
	for case: Dictionary in cases:
		var scope = VolumeScopeClass.new()
		scope.owners_override = case["owners"]
		scope.setup("vol1")
		var level: Dictionary = {"volume": "vol1", "units": [{"config": str(case["unit"])}]}
		var violations: Array = scope.check_content_chain(level)
		var hit: bool = false
		for violation: Dictionary in violations:
			if str(violation.get("detail", "")).contains(str(case["needle"])):
				hit = true
		_check("引用链抓到「%s 属于 vol2」（%s）" % [str(case["label"]), str(case["needle"])], hit)
	# 反向：真实 vol1 关卡的引用链必须 0 违规（不能见谁都红）
	var clean = VolumeScopeClass.new()
	clean.setup("vol1")
	var real: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/maps/fairy_village_01.json"))
	_check("真实 vol1 关卡引用链 0 违规（%s）" % str(clean.check_content_chain(real).size()),
		clean.check_content_chain(real).is_empty())


## ③ 真实入口：引用链越界 → 拒绝开战（不是静默继续）
func _test_chain_refuses_battle() -> void:
	var path: String = "user://forged_level_chain.json"
	var forged: Dictionary = {
		"id": "forged_chain", "schema_version": 1, "volume": "vol1",
		"grid_size": [8, 8], "seed": 1,
		"units": [{"unit_id": 1, "config": "vesna", "side": "PLAYER", "cell": [2, 2]}],
		"waves": [],
	}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(forged))
	file.close()
	RejectClass.clear()
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	scene.scenario_path = path
	scene.story_scene_change_enabled = false
	# 真实场景入口注入归属：让 shared 单位的技能变成 vol2 私有 → 必须拒绝开战
	scene.volume_owners_override = {"units": {"vesna": "shared"},
		"skills": {"vesna_takeoff": "vol2"}}
	get_root().add_child(scene)
	await _frames(8)
	_check("引用链越界被拒绝开战（scenario=%s）" % ("null" if scene.scenario == null else "有"),
		scene.scenario == null)
	_check("引用链拒绝是终态可见的（startup_rejected）", scene.startup_rejected)
	_check("拒绝原因点名越界技能（%s）" % str(scene.startup_reject_reason),
		str(scene.startup_reject_reason).contains("vesna_takeoff"))
	_check("引用链拒绝进了 Reject", RejectClass.contains("章节隔离"))
	_check("引用链拒绝有 HUD 文案（%s）" % (str(scene.hud_label.text) if scene.hud_label != null else "-"),
		scene.hud_label != null and str(scene.hud_label.text).contains("拒绝开战"))
	scene.queue_free()
	await _frames(2)


## ③ 真实入口：fairy_village_01 属于 vol1，正常开战
func _test_real_level_starts() -> void:
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	scene.level_id = "fairy_village_01"
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(8)
	_check("vol1 关卡正常装配（%s）" % ("ok" if scene.scenario != null else "null"),
		scene.scenario != null)
	_check("作用域建立为 vol1（%s）" % (str(scene.volume_scope.volume) if scene.volume_scope != null else "null"),
		scene.volume_scope != null and scene.volume_scope.volume == "vol1")
	_check("作用域无违规（%s）" % (str(scene.volume_scope.violations) if scene.volume_scope != null else "null"),
		scene.volume_scope != null and scene.volume_scope.violations.is_empty())
	_check("场景记录了本局卷号（%s）" % str(scene.get_meta("volume", "")),
		str(scene.get_meta("volume", "")) == "vol1")
	scene.queue_free()
	await _frames(2)


## ③ 真实入口：关卡缺 volume → 拒绝开战（不是静默继续）
func _test_missing_volume_refuses_battle() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/skirmish_3v3.json"))
	raw.erase("volume")
	var path: String = "user://forged_level_no_volume.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	RejectClass.clear()
	var scene = load(SCENE_PATH).instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	scene.scenario_path = path
	scene.story_scene_change_enabled = false
	get_root().add_child(scene)
	await _frames(8)
	_check("缺 volume 的关卡被拒绝开战（scenario=%s）" % ("null" if scene.scenario == null else "有"),
		scene.scenario == null)
	_check("拒绝是**终态可见**的（startup_rejected=true）", scene.startup_rejected)
	_check("拒绝原因可读（%s）" % str(scene.startup_reject_reason), not str(scene.startup_reject_reason).is_empty())
	_check("拒绝原因进了 Reject（%s）" % str(RejectClass.recent()),
		RejectClass.contains("章节隔离"))
	_check("HUD 给玩家明确文案（%s）" % (str(scene.hud_label.text) if scene.hud_label != null else "-"),
		scene.hud_label != null and str(scene.hud_label.text).contains("拒绝开战"))
	scene.queue_free()
	await _frames(2)


## ③ 测试夹具也是「关卡」：必须声明 volume（2026-12-06 卡死三套件的根因就是它缺声明）
func _test_fixture_level_starts() -> void:
	var scene = load("res://scenes/tests/battle_visage_ui.tscn").instantiate()
	scene.pacing_enabled = false
	scene.auto_advance = false
	scene.enemy_aim_seconds = 0.0
	get_root().add_child(scene)
	await _frames(6)
	_check("夹具关卡（visage_ui_click.json）正常装配（scenario=%s）" % ("null" if scene.scenario == null else "有"),
		scene.scenario != null)
	_check("夹具关卡没有被守卫拒绝（startup_rejected=%s）" % str(scene.startup_rejected),
		not scene.startup_rejected)
	scene.queue_free()
	await _frames(2)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
