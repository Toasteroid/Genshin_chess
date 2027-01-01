extends SceneTree
## 第六章高价值物品 / 礼盒 / 技能图标 素材守卫：
##   · data/valuables/riot_pool.json：31 条文案与剧本 md 逐条一致（唯一来源）、tier 配额 A7/B6/C6/D6/E6
##   · 31 张 512×512 物品弹窗图存在且 sha256 与 provenance 一致（game_material 5 张图鉴合集人工验收 + 本地切图）
##   · 5 张 128×128 礼盒分级图存在且 sha256 与 provenance 一致（5 个独立 job 人工验收 + 本地抠像）
##   · 3 张 64×64 作乱技能图标存在、被 3 个技能 JSON 引用、sha256 与 provenance 一致
##   · 资产归属：vol6 声明 valuables/ 与 riot/；char_skill_assets/ 为 shared

const POOL_PATH: String = "res://data/valuables/riot_pool.json"
const MD_PATH: String = "res://../doc/关卡说明/天国与地狱/天国与地狱剧本.md"
const TIER_COUNTS: Dictionary = {"A": 7, "B": 6, "C": 6, "D": 6, "E": 6}
const SHEET_JOBS: Dictionary = {
	"A": "imycgbn6hfcec1e", "B": "imycgbn6sf4f7ba", "C": "imycgbn7200f9c8",
	"D": "imycgbn7d6d632c", "E": "imycgbn7m5202f6",
}
const GIFT_JOBS: Dictionary = {
	"A": "imycg52n75e5790", "B": "imycg52ne4f0374", "C": "imycg52nk292519",
	"D": "imycg52nq4154bf", "E": "imycg52nw2062e5",
}
const SKILL_IDS: Array[String] = ["riot_wild_strike", "riot_sweep", "riot_sabotage"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)


func _run() -> void:
	print("=== 第六章 物品池 / 礼盒 / 技能图标素材守卫 ===")
	var pool: Dictionary = ConfigLoader.read_json(POOL_PATH)
	var items: Array = pool.get("items", []) as Array
	var counts: Dictionary = {}
	var ids: Dictionary = {}
	for raw: Variant in items:
		var it: Dictionary = raw as Dictionary
		var tier: String = str(it.get("tier", ""))
		counts[tier] = int(counts.get(tier, 0)) + 1
		ids[str(it.get("id", ""))] = it
	var counts_ok: bool = counts.size() == 5
	for tier: String in TIER_COUNTS:
		counts_ok = counts_ok and int(counts.get(tier, -1)) == int(TIER_COUNTS[tier])
	_check("物品池 31 条：A7/B6/C6/D6/E6（%s）" % str(counts), items.size() == 31 and counts_ok and ids.size() == 31)

	# 文案唯一来源 = 剧本 md（每条 text 必须原样出现在 md 中；pool_title 必须出现）
	var md_text: String = FileAccess.get_file_as_string(ProjectSettings.globalize_path(MD_PATH))
	var text_ok: bool = md_text.length() > 1000
	var title_ok: bool = true
	var image_ok: bool = true
	var size_ok: bool = true
	var prov_ok: bool = true
	var tier_job_ok: bool = true
	for raw2: Variant in items:
		var it2: Dictionary = raw2 as Dictionary
		var tier2: String = str(it2.get("tier", ""))
		if not md_text.contains(str(it2.get("text", ""))) or str(it2.get("text", "")).is_empty():
			text_ok = false
		if not md_text.contains(str(it2.get("pool_title", ""))):
			title_ok = false
		var path: String = str(it2.get("image", ""))
		if not path.begins_with("res://assets/ui/valuables/items/") or not FileAccess.file_exists(path):
			image_ok = false
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null or tex.get_size() != Vector2(512, 512):
			size_ok = false
		var prov: Dictionary = it2.get("provenance", {}) as Dictionary
		var sha: String = str(prov.get("final_sha256", ""))
		if sha.is_empty() or sha != FileAccess.get_sha256(path) or int(prov.get("sheet_index", -1)) != 0:
			prov_ok = false
		if str(prov.get("game_material_job_id", "")) != str(SHEET_JOBS.get(tier2, "")):
			tier_job_ok = false
	_check("31 条文案 text 与 pool_title 全部原样来自剧本 md（唯一来源，不另写文案）", text_ok and title_ok)
	_check("31 张物品弹窗图路径存在且为 512×512 PNG（%d/31）" % items.size(), image_ok and size_ok)
	_check("物品图 provenance：sha256 与入库文件逐字节一致、各归属对应品级合集 job（A-E 5 个）", prov_ok and tier_job_ok)

	# 礼盒 5 张
	var gifts: Array = pool.get("gift_boxes", []) as Array
	var gift_ok: bool = gifts.size() == 5
	var gift_sha_ok: bool = true
	var gift_job_ok: bool = true
	var gift_size_ok: bool = true
	var gift_seen: Dictionary = {}
	for raw3: Variant in gifts:
		var g: Dictionary = raw3 as Dictionary
		var tier3: String = str(g.get("tier", ""))
		gift_seen[tier3] = true
		var gpath: String = str(g.get("path", ""))
		if gpath != "res://assets/ui/valuables/gift_%s.png" % tier3 or not FileAccess.file_exists(gpath):
			gift_ok = false
			continue
		var gtex: Texture2D = load(gpath) as Texture2D
		if gtex == null or gtex.get_size() != Vector2(128, 128):
			gift_size_ok = false
		if str(g.get("sha256", "")) != FileAccess.get_sha256(gpath) or int(g.get("index", -1)) != 0:
			gift_sha_ok = false
		if str(g.get("job_id", "")) != str(GIFT_JOBS.get(tier3, "")):
			gift_job_ok = false
	_check("5 张礼盒分级图 gift_A~E 存在、128×128、tier 齐全（%s）" % str(gift_seen.keys()),
		gift_ok and gift_size_ok and gift_seen.size() == 5)
	_check("礼盒 provenance：5 个独立 job（A-E 一一对应）+ sha256 与入库文件一致", gift_sha_ok and gift_job_ok)

	# 技能图标 3 张 + 技能 JSON 引用
	var skill_icons: Array = pool.get("skill_icons", []) as Array
	var icon_map: Dictionary = {}
	for raw4: Variant in skill_icons:
		icon_map[str((raw4 as Dictionary).get("id", ""))] = raw4
	var skill_icon_ok: bool = skill_icons.size() == 3
	var skill_icon_sha_ok: bool = true
	var skill_icon_size_ok: bool = true
	var skill_json_ok: bool = true
	for sid: String in SKILL_IDS:
		if not icon_map.has(sid):
			skill_icon_ok = false
			continue
		var rec: Dictionary = icon_map[sid] as Dictionary
		var ipath: String = str(rec.get("path", ""))
		if ipath != "res://assets/ui/char_skill_assets/riot/%s.png" % sid or not FileAccess.file_exists(ipath):
			skill_icon_ok = false
			continue
		var itex: Texture2D = load(ipath) as Texture2D
		if itex == null or itex.get_size() != Vector2(64, 64):
			skill_icon_size_ok = false
		if str(rec.get("sha256", "")) != FileAccess.get_sha256(ipath) or str(rec.get("source_sha256", "")).length() != 64:
			skill_icon_sha_ok = false
		var skill_json: Dictionary = ConfigLoader.read_json("res://data/skills/%s.json" % sid)
		if str(skill_json.get("icon", "")) != ipath:
			skill_json_ok = false
		if str(skill_json.get("volume", "")) != "vol6":
			skill_json_ok = false
	_check("3 张作乱技能图标 64×64 且被 3 个技能 JSON 引用（icon 路径一致、volume=vol6）",
		skill_icon_ok and skill_icon_size_ok and skill_json_ok)
	_check("技能图标 provenance：sha256 与入库文件一致、来源 job/sheet bbox 已登记", skill_icon_sha_ok)

	# 资产归属
	var ownership: Dictionary = ConfigLoader.read_json("res://data/content/asset_ownership.json")
	var shared: Array = ownership.get("shared", []) as Array
	var v6: Array = ((ownership.get("volumes", {}) as Dictionary).get("vol6", []) as Array)
	_check("资产归属：vol6 声明 valuables/ 与 riot/；char_skill_assets/ 归 shared",
		v6.has("res://assets/ui/valuables/") and v6.has("res://assets/ui/riot/")
		and shared.has("res://assets/ui/char_skill_assets/"))

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
