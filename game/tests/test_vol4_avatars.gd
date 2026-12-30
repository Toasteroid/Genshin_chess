extends SceneTree
## vol4 头像/行动轴横版头像/假人与靶子头像配置守卫（用户 2026-12-27 报障）：
##   · 3 名新民兵 Jeremia / Semion / Yevgeniya 的 avatar_pic 缺失 → HUD 大头像空白、行动轴横版头像空白；
##   · 假人（avatar "Alyosha"）与靶子/旧键（"Alyosha-strike"）的头像配置缺失。
## 真实入口：实例化 vol4 战斗场景，读取真实的 HeroPortrait 与 TurnOrderBar 头像纹理。

const BattleScenePack = preload("res://scenes/battle/battle.tscn")
const AVATAR_DIR: String = "res://assets/ui/avatar/"
const META_PATH: String = "res://data/ui/avatar_heads.json"
const CROP_TOOL: String = "res://tools/avatar_head_crop.py"
const VOL4_AVATARS: Array[String] = ["Jeremia", "Semion", "Yevgeniya", "Visage-strike", "Vesna-strike"]
const DUMMY_AVATAR: String = "Alyosha"
const LEGACY_AVATAR: String = "Alyosha-strike"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== vol4 头像 / 行动轴横版头像 / 假人与靶子头像配置 ===")
	_audit_assets_and_meta()
	await _audit_real_scene()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _audit_assets_and_meta() -> void:
	# ① 配置：vol4 五名我方单位配置的 avatar 与地图 units 一致
	var expected := {
		"jeremia": "Jeremia", "semion": "Semion", "visage": "Visage-strike",
		"yevgeniya": "Yevgeniya", "vesna": "Vesna-strike",
	}
	var unit_bad: Array[String] = []
	var unit_avatars: Dictionary = {}
	for id: String in expected.keys():
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % id)
		var avatar: String = str(cfg.get("avatar", ""))
		unit_avatars[id] = avatar
		if avatar != str(expected[id]):
			unit_bad.append("%s:%s!=%s" % [id, avatar, str(expected[id])])
	_check("vol4 五名我方单位配置 avatar 正确（异常 %s）" % str(unit_bad), unit_bad.is_empty())

	# ② 3 名新民兵 + 薇斯纳/维萨戈：avatar_pic（HUD 大头像/行动轴横版）与 avatar_circle 全部存在
	var missing_pic: Array[String] = []
	var missing_circle: Array[String] = []
	for avatar: String in VOL4_AVATARS:
		if not ResourceLoader.exists(AVATAR_DIR + "avatar_pic/" + avatar + ".png"):
			missing_pic.append(avatar)
		if not ResourceLoader.exists(AVATAR_DIR + "avatar_circle/" + avatar + ".png"):
			missing_circle.append(avatar)
	_check("vol4 五名我方头像 avatar_pic 全部存在，含 3 名新民兵（缺 %s）" % str(missing_pic), missing_pic.is_empty())
	_check("vol4 五名我方圆头像 avatar_circle 全部存在（缺 %s）" % str(missing_circle), missing_circle.is_empty())

	# ③ 假人（Alyosha）与靶子/旧键（Alyosha-strike）：两种头像 + 单位配置引用一致
	var dummy_ok: bool = true
	for cfg_id: String in ["vol4_training_dummy", "vol4_training_dummy_attack", "vol4_training_dummy_visage", "vol4_training_dummy_sara", "training_dummy"]:
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/%s.json" % cfg_id)
		if str(cfg.get("avatar", "")) != DUMMY_AVATAR:
			dummy_ok = false
	var dummy_files: bool = true
	for avatar: String in [DUMMY_AVATAR, LEGACY_AVATAR]:
		for sub: String in ["avatar_pic", "avatar_circle"]:
			if not ResourceLoader.exists(AVATAR_DIR + sub + "/" + avatar + ".png"):
				dummy_files = false
				missing_pic.append(sub + "/" + avatar)
	_check("假人配置引用 avatar=Alyosha 且 vol4/vol3 假人一致", dummy_ok)
	_check("假人(Alyosha) 与靶子/旧键(Alyosha-strike) 的 avatar_pic/avatar_circle 全部存在", dummy_files)

	# ④ 元数据 avatar_heads.json：48 输出包含全部 vol4 键
	var meta: Dictionary = ConfigLoader.read_json(META_PATH)
	var outputs: Dictionary = meta.get("outputs", {}) as Dictionary
	var meta_missing: Array[String] = []
	for avatar: String in VOL4_AVATARS + [DUMMY_AVATAR, LEGACY_AVATAR]:
		if not outputs.has("avatar_pic/%s.png" % avatar):
			meta_missing.append("pic:" + avatar)
		if not outputs.has("avatar_circle/%s.png" % avatar):
			meta_missing.append("circle:" + avatar)
	_check("avatar_heads.json 元数据覆盖 vol4 头像键（缺 %s）" % str(meta_missing), meta_missing.is_empty())

	# ⑤ 裁切工具配置 PIC_SOURCES / CIRCLE_SOURCES 里确实登记了新键（不是只手工丢文件）
	var tool_text: String = FileAccess.get_file_as_string(CROP_TOOL)
	var config_missing: Array[String] = []
	for avatar: String in ["Jeremia", "Semion", "Yevgeniya", "Alyosha"]:
		if not tool_text.contains("\"%s\": \"npc/" % avatar):
			config_missing.append("PIC:" + avatar)
	for avatar: String in ["Jeremia", "Semion", "Yevgeniya", "Alyosha"]:
		if not tool_text.contains("\"%s\": \"npc/" % avatar):
			config_missing.append("CIRCLE:" + avatar)
	if not tool_text.contains("\"%s\": \"pic\"" % LEGACY_AVATAR):
		config_missing.append("CIRCLE:" + LEGACY_AVATAR)
	_check("avatar_head_crop.py 配置登记了 vol4 新键与假人/靶子键（缺 %s）" % str(config_missing), config_missing.is_empty())


func _audit_real_scene() -> void:
	# ④ 真实场景：vol4 开场 u1=车尔尼 的 HUD 大头像必须已有图（旧代码空白）
	var battle = BattleScenePack.instantiate()
	battle.level_id = "fairy_village_trainground_2"
	battle.pacing_enabled = false
	battle.auto_advance = false
	battle.result_navigation_enabled = false
	battle.level_exit_enabled = false
	root.add_child(battle)
	await _frames(12)
	# 进入车尔尼特训章并推进到玩家回合：此时 HUD 大头像与行动轴都已按真实流程刷新
	battle.story_runner.skip_chapter()
	await _frames(6)
	if battle.driver == null or not battle.driver.is_running():
		battle._advance_until_player_turn()
	for _i: int in 300:
		await process_frame
		if (battle.driver == null or not battle.driver.is_running()) and battle.input_unit_id >= 0:
			break
	_check("真实场景：特训章轮到车尔尼（input=u%d）" % battle.input_unit_id, battle.input_unit_id == 1)
	_check("真实场景：HUD 大头像已加载（path=%s）" % battle.hero_portrait.portrait_path,
		battle.hero_portrait.portrait_path.ends_with("/avatar_pic/Jeremia.png") and battle.hero_portrait.has_portrait())
	# 行动轴（用户 2026-12-31 口径变更）：特训章 control_units=[1] → **白名单外我方不进行动轴**
	# （以前是「五名我方全上轴，不操作的由表现层自动跳过」）。所以本章轴里只有 u1 与敌方；
	# u2..u5 必须**不在轴里**；在轴里的我方条目头像纹理必须非空（旧代码 u1/u2/u4 空白）。
	var axis: Array = battle.turn_order_bar.entries()
	var blank_entries: Array[String] = []
	var axis_uids: Array[int] = []
	for entry: Dictionary in axis:
		var uid: int = int(entry.get("unit_id", -1))
		axis_uids.append(uid)
		if uid >= 1 and uid <= 5 and battle.turn_order_bar.avatar_texture(uid) == null:
			blank_entries.append("u%d" % uid)
	_check("真实场景：行动轴显示当前可控的 u1（%s）" % str(axis_uids), axis_uids.has(1))
	var excluded_on_axis: Array[int] = []
	for uid2: int in [2, 3, 4, 5]:
		if axis_uids.has(uid2):
			excluded_on_axis.append(uid2)
	_check("真实场景：白名单外（u2..u5）不进行动轴（实际在轴：%s）" % str(excluded_on_axis), excluded_on_axis.is_empty())
	_check("真实场景：行动轴条目头像纹理均非空（空白条目 %s）" % str(blank_entries),
		blank_entries.is_empty() and axis.size() >= 1)
	# 逐个定位验证 HUD 大头像（模拟切换行动单位后的 configure）：5 人全部有图
	var hud_bad: Array[String] = []
	for uid: int in [1, 2, 3, 4, 5]:
		var avatar: String = battle.scenario.avatar_of(uid)
		battle.hero_portrait.configure(battle.scenario.role_of(uid), avatar)
		if not battle.hero_portrait.has_portrait() or not battle.hero_portrait.portrait_path.ends_with("/avatar_pic/%s.png" % avatar):
			hud_bad.append("u%d:%s" % [uid, avatar])
	_check("真实场景：五名我方 HUD 大头像均可加载（异常 %s）" % str(hud_bad), hud_bad.is_empty())
	# 假人：车尔尼特训章的假人 101 入场后其头像（Alyosha）也能取到纹理
	var dummy: UnitState = battle.scenario.unit_by_id(101)
	_check("真实场景：特训假人 101 入场且 avatar=Alyosha（%s）" % (battle.scenario.avatar_of(101) if dummy != null else "缺"),
		dummy != null and battle.scenario.avatar_of(101) == DUMMY_AVATAR)
	_check("真实场景：假人大头像纹理可加载（行动轴取图同源）", battle.turn_order_bar.avatar_texture(101) != null)
	battle.queue_free()
	await _frames(2)
