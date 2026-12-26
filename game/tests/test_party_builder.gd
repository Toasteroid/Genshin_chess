extends SceneTree
## P2 编队契约守卫：阿廖莎自动锁定、沃雅妮莎必选、薇斯纳不在本关名单、缺人/缺武器被拒且留原因。
const PartyBuilderClass = preload("res://scripts/systems/campaign/party_builder.gd")
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 编队契约 ===")
	var builder = PartyBuilderClass.new()
	_check("准备妖精村关卡成功", builder.prepare_from_file("res://data/maps/fairy_village_01.json"))
	_check("无编队错误（%s）" % "; ".join(builder.errors), builder.errors.is_empty())
	_check("自动加入 = 阿廖莎", builder.auto_units.size() == 1 and builder.auto_units[0] == "alyosha")
	_check("必需单位 = 阿廖莎 + 沃雅妮莎", builder.required_units.size() == 2 and builder.required_units[0] == "alyosha" and builder.required_units[1] == "vodyanitsa")
	_check("阿廖莎被锁定（不可取消）", builder.is_locked("alyosha"))
	_check("沃雅妮莎也是必需（本关 2 选 2）", builder.is_locked("vodyanitsa"))
	_check("薇斯纳不在本关名单", not builder.is_locked("vesna"))
	_check("默认已选中两人", builder.selected.size() == 2 and builder.is_selected("alyosha") and builder.is_selected("vodyanitsa"))
	# 期望值从关卡 JSON 现读：出生格是数据，不是常量（改地图/出生点不该改测试）
	var level: Dictionary = ConfigLoader.read_json("res://data/maps/fairy_village_01.json")
	var alyosha_cell: Vector2i = Vector2i(-1, -1)
	for unit: Dictionary in level.get("units", []):
		if str(unit.get("config", "")) == "alyosha":
			var cell: Array = unit.get("cell", [])
			alyosha_cell = Vector2i(int(cell[0]), int(cell[1]))
	_check("阿廖莎出生格取自关卡数据（%s）" % str(alyosha_cell), builder.cell_of("alyosha") == alyosha_cell)
	_check("默认武器取自关卡数据", builder.default_weapon_of("alyosha") == "sniper_01")

	var default_loadout: Dictionary = builder.default_loadout_of("alyosha")
	_check("JSON null 护甲/小道具规范为空串（不再产生 <null>）",
		str(default_loadout.get("armor", "?")) == "" and str(default_loadout.get("gear", "?")) == "")
	_check("默认配装主/副武器仍是真实 id",
		str(default_loadout.get("main", "")) == "sniper_01" and str(default_loadout.get("side", "")) == "standard_pistol")

	var party: Array = builder.build_party()
	_check("组装出 2 人队伍", party.size() == 2)
	_check("队伍带 config/武器/格", party[0]["config"] == "alyosha" and party[0]["main_weapon"] == "sniper_01" and party[0]["cell"] == alyosha_cell)
	_check("可以出击", builder.can_launch())
	# 第二关也必须有主武器：关卡条目不许把单位预设「覆盖成空字符串」
	# （用户 2026-12-13 报障：点出击提示「阿廖莎没有主武器」，其实预设里就是岚/sniper_01）
	var vol2: PartyBuilder = PartyBuilderClass.new()
	if vol2.prepare_from_file("res://data/maps/betegale_lake_01.json"):
		var vol2_loadout: Dictionary = vol2.default_loadout_of("alyosha")
		_check("第二关的出击配装取到单位预设主武器（%s）" % str(vol2_loadout.get("main", "")),
			not str(vol2_loadout.get("main", "")).is_empty())
		_check("第二关可以出击（%s）" % str(vol2.errors), vol2.can_launch())
	else:
		_check("第二关关卡数据可装配（%s）" % str(vol2.errors), false)

	var custom: Array = builder.build_party({"vodyanitsa": "bow_01"})
	_check("可以换武器", custom[1]["main_weapon"] == "bow_01")

	var summary: Dictionary = builder.unit_summary("vodyanitsa")
	_check("单位摘要含名字/元素/技能", str(summary.get("name", "")) != "" and str(summary.get("element", "")) == "hydro" and (summary.get("skills", []) as Array).size() == 3)

	# 反例：缺必需单位 → 拒绝出击且留原因
	builder.selected.clear()
	builder.selected.append("alyosha")
	_check("缺必需单位不能出击", not builder.can_launch())
	_check("缺必需单位留下原因", "; ".join(builder.errors).contains("vodyanitsa"))

	# 反例：不存在的单位
	var broken = PartyBuilderClass.new()
	builder.selected.clear()
	builder.selected.append("alyosha")
	builder.selected.append("nobody")
	var bad_party: Array = builder.build_party()
	_check("不存在的单位被拒", bad_party.size() == 1)
	_check("不存在的单位留下原因", "; ".join(builder.errors).contains("nobody"))

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
