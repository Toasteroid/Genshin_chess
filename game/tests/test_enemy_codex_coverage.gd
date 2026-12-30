extends SceneTree
## 守卫（用户 2026-12-30 报障）：新敌人没有图鉴条目、敌情简报里没有超链接 —— 因为单位 JSON 缺 codex 块。
## 图鉴（CodexCatalog）与简报超链接（CodexCatalog.has_entry）都自动读 data/units/*.json 的 codex 块 →
## 这里守「每个敌方单位都必须有 codex 块（tab=enemies、order 唯一、name_en/pressure/名称齐备、头像存在）」，
## 以后新增敌人缺 codex 直接红，不再靠记得。
const UNITS_DIR: String = "res://data/units/"
const AVATAR_DIR: String = "res://assets/ui/avatar/avatar_pic/"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 敌方单位图鉴覆盖守卫（codex 块自动读 / 简报超链接自动匹配）===")
	var dir: DirAccess = DirAccess.open(UNITS_DIR)
	var missing: Array[String] = []
	var bad: Array[String] = []
	var orders: Dictionary = {}
	var enemy_count: int = 0
	var existing_orders: Array[int] = []
	var new_ids: Array[String] = ["Vesna_alter", "fatui_biochemicals", "fatui_commander", "fatui_commissar",
		"fatui_houndtrainer", "fatui_husky", "fatui_meteorology", "fatui_psychics", "fatui_psychics_marshal"]
	for file_name: String in dir.get_files():
		if not file_name.ends_with(".json") or file_name.begins_with("_"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNITS_DIR + file_name))
		if not (parsed is Dictionary):
			continue
		var unit: Dictionary = parsed as Dictionary
		if str(unit.get("side_hint", "player")).to_lower() != "enemy":
			continue
		enemy_count += 1
		var id: String = str(unit.get("id", ""))
		var codex: Variant = unit.get("codex", null)
		if not (codex is Dictionary):
			missing.append(id)
			continue
		var codex_data: Dictionary = codex as Dictionary
		if str(codex_data.get("tab", "")) != "enemies":
			bad.append("%s:tab=%s" % [id, str(codex_data.get("tab", ""))])
		var order_raw: Variant = codex_data.get("order", null)
		if not (order_raw is float) and not (order_raw is int):
			bad.append("%s:缺 order" % id)
		else:
			var order_int: int = int(order_raw)
			if orders.has(order_int):
				bad.append("%s:order %d 与 %s 重复" % [id, order_int, str(orders[order_int])])
			orders[order_int] = id
			if id in new_ids:
				existing_orders.append(order_int)
		if str(unit.get("name", "")).strip_edges().is_empty():
			bad.append("%s:缺 name" % id)
		if str(unit.get("name_en", "")).strip_edges().is_empty():
			bad.append("%s:缺 name_en" % id)
		if str(unit.get("pressure", "")).strip_edges().is_empty():
			bad.append("%s:缺 pressure（定位）" % id)
		var avatar: String = str(unit.get("avatar", ""))
		if avatar.is_empty() or not ResourceLoader.exists(AVATAR_DIR + avatar + ".png"):
			bad.append("%s:头像缺（%s）" % [id, avatar])
	_check("所有敌方单位都有 codex 块（%d 个敌方；缺 %s）" % [enemy_count, str(missing)],
		enemy_count > 0 and missing.is_empty())
	_check("codex 块合法：tab=enemies / order 唯一 / name+name_en+pressure 齐备 / 头像存在（异常 %s）" % str(bad),
		bad.is_empty())
	var link_missing: Array[String] = []
	for raw_id: Variant in orders.values():
		if not CodexCatalog.has_entry(str(raw_id)):
			link_missing.append(str(raw_id))
	_check("CodexCatalog.has_entry 对全部图鉴敌人为真（简报超链接自动匹配）——异常 %s" % str(link_missing),
		link_missing.is_empty())
	var new_ok: bool = new_ids.all(func(x: String) -> bool: return orders.values().has(x))
	_check("新增 9 个敌人（第五章）全部在册：%s" % str(new_ids), new_ok)
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
