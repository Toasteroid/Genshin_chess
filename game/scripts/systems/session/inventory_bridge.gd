class_name InventoryBridge
extends RefCounted
## 背包 / 战利品持久化的**接口占位**（vol4【劫越】先留接口，现在不实现持久化）。
##
## 现状（vol4）：
##   - 战斗内：偷到的武器在本场立刻禁用（WeaponState.disabled），并写进 BattleSession.loot_items；
##   - 战斗结束：BattleSession.surviving_loot() 给出「偷窃者仍存活」的战利品（本场有效，随战斗结束丢弃）；
##   - 持久化：**尚未实现**。未来做背包/存档时，只改这个类（把战利品写进存档），
##     调用方（战斗结算 / 存档层）已经统一从这里走，不再散落新的写入口。
##
## 条目结构（Array[Dictionary]）：
##   { thief_id, thief_config, unit_id, unit_config, weapon_id, slot, skill_id }
## deposit() 明确返回 {ok:false, reason:"inventory_not_implemented"}（不是静默失败）。


## 未来背包是否已经可用（现在恒为 false）。
static func is_available() -> bool:
	return false


## 提交一批战利品。现在不持久化；空列表视作成功（没有要存的）。
static func deposit(entries: Array) -> Dictionary:
	if entries.is_empty():
		return {"ok": true, "reason": "", "deposited": 0}
	return {"ok": false, "reason": "inventory_not_implemented", "deposited": 0}
