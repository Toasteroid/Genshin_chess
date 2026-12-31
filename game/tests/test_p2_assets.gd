extends SceneTree
## P2 植被波（B2 高频草 + B3 低频草 + B4 树/碎石）接入守卫（2026-12-31）。
## 守：52 张成品的母版/LOD/运行时/回滚/清单/提示词/任务来源齐全；草 256、树 512、碎石 256；
##   旧 32/64 原样进 assets_map_rollback；P0/P1 的 hd_plan/hd_prompts 67 条不被改动。

const PLAN_PATH: String = "res://tools/map_assets/p2_plan.json"
const PROMPTS_PATH: String = "res://tools/map_assets/p2_prompts.json"
const MANIFEST_PATH: String = "res://tools/map_assets/p2_manifest.json"
const SAMPLES_PATH: String = "res://tools/map_assets/map_asset_hd_manifest.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== P2 植被波接入守卫 ===")
	_check("P2 plan 存在", FileAccess.file_exists(PLAN_PATH))
	_check("P2 prompts 存在", FileAccess.file_exists(PROMPTS_PATH))
	_check("P2 manifest 存在", FileAccess.file_exists(MANIFEST_PATH))
	if not (FileAccess.file_exists(PLAN_PATH) and FileAccess.file_exists(PROMPTS_PATH) and FileAccess.file_exists(MANIFEST_PATH)):
		_finish()
		return
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN_PATH))
	var prompts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROMPTS_PATH))
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	_check("plan/prompts/manifest schema_version = 1",
		int(plan.get("schema_version", 0)) == 1 and int(prompts.get("schema_version", 0)) == 1 and int(manifest.get("schema_version", 0)) == 1)
	var assets: Array = plan.get("assets", [])
	_check("P2 计划 52 张（B2 15 + B3 20 + B4 17）", assets.size() == 52)
	var b2: int = 0
	var b3: int = 0
	var b4: int = 0
	var bad: Array[String] = []
	var seen_ids: Dictionary = {}
	for a: Dictionary in assets:
		var batch: String = str(a.get("batch", ""))
		if batch == "B2":
			b2 += 1
		elif batch == "B3":
			b3 += 1
		elif batch == "B4":
			b4 += 1
		var pid: String = str(a.get("prompt_id", ""))
		var aid: String = str(a.get("id", ""))
		if pid.is_empty() or aid.is_empty() or seen_ids.has(aid):
			bad.append("id/prompt:" + aid)
		seen_ids[aid] = true
		var kind: String = str(a.get("kind", ""))
		var want_rt: int = 512 if kind == "tree" else 256
		var rt: Array = a.get("runtime_size", [0, 0])
		if int(rt[0]) != want_rt or int(rt[1]) != want_rt:
			bad.append(aid + ":runtime_size")
		if str(a.get("status", "")) != "applied" or not bool(a.get("runtime_written", false)):
			bad.append(aid + ":status")
		var bodies: Dictionary = prompts.get("bodies", {})
		if not bodies.has(pid) or str(bodies.get(pid, "")).strip_edges().is_empty():
			bad.append(aid + ":prompt_body")
		var rt_path: String = str(a.get("path", ""))
		if not _size_is(rt_path, want_rt, want_rt):
			bad.append(aid + ":runtime")
		if not _size_is("res://assets_map_rollback/" + str(a.get("rollback_rel", "")), int((a.get("old_size", [0, 0]) as Array)[0]), int((a.get("old_size", [0, 0]) as Array)[1])):
			bad.append(aid + ":rollback")
		if not _size_is("res://assets_map_master/" + str(a.get("master_rel", "")), 2048, 2048):
			bad.append(aid + ":master")
		if not _size_is("res://assets_map_master/" + str(a.get("lod_rel", "")), want_rt, want_rt):
			bad.append(aid + ":lod")
		if str(a.get("job_id", "")).is_empty():
			bad.append(aid + ":job_id")
	_check("B2 = 15 / B3 = 20 / B4 = 17（实际 %d / %d / %d）" % [b2, b3, b4], b2 == 15 and b3 == 20 and b4 == 17)
	_check("52 张：运行时 256/512、母版 2048、LOD、回滚旧 32/64、prompt/body/job 齐全（异常 %s）" % str(bad), bad.is_empty())
	_check("P2 参考块与额外负面非空", not str(prompts.get("ref_block", "")).strip_edges().is_empty() and not str(prompts.get("extra_neg", "")).strip_edges().is_empty())
	var p2_assets: Dictionary = manifest.get("assets", {})
	_check("P2 manifest 52 条（B2 15 + B3 20 + B4 17）", p2_assets.size() == 52)
	_check("P2 manifest 用户通过记录", not str(manifest.get("user_approval", "")).strip_edges().is_empty())
	var sample_count: int = 0
	for a2: Dictionary in assets:
		if bool(a2.get("sample", false)):
			sample_count += 1
	_check("样张 2 张计入成品（grassa / treepinea）", sample_count == 2)
	_check("样张 job 保留", str((_find(assets, "grassa") as Dictionary).get("job_id", "")) == "imybi8bsn972e49"
		and str((_find(assets, "treepinea") as Dictionary).get("job_id", "")) == "imybi8bssef34ba")
	# P0/P1 契约不被 P2 改动
	var hd_plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/map_assets/hd_plan.json"))
	var hd_prompts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/map_assets/hd_prompts.json"))
	_check("P0/P1 hd_plan 仍 67 条、5 锚点", (hd_plan.get("assets", []) as Array).size() == 67 and (hd_plan.get("anchors", []) as Array).size() == 5)
	_check("P0/P1 hd_prompts 未被 P2 污染（67 个 assets prompt）", (hd_prompts.get("assets", {}) as Dictionary).size() == 67)
	# 旧 P0 manifest 仍只登记 14 张 P0（P2 独立 manifest）
	var p0_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAMPLES_PATH))
	_check("P0 manifest 仍 14 条", (p0_manifest.get("assets", {}) as Dictionary).size() == 14)
	_finish()


func _find(assets: Array, id: String) -> Dictionary:
	for a: Dictionary in assets:
		if str(a.get("id", "")) == id:
			return a
	return {}


func _size_is(res_path: String, w: int, h: int) -> bool:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return false
	var img: Image = Image.load_from_file(abs_path)
	if img == null:
		return false
	return img.get_width() == w and img.get_height() == h


func _finish() -> void:
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
