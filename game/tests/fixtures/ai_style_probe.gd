extends AiCombatStyle
## 测试夹具：一个「只往 +x 方向站」的自定义 AI 风格模块。
## 用来证明「新增特殊逻辑 = 新增一个模块 + 数据里写 ai_style」，不改 TacticalAi。

static func id() -> StringName:
	return &"probe"


static func matches(_actor: UnitState, _weapon: WeaponState) -> bool:
	return false    # 只能被显式 id 选中，避免污染自动匹配


## 第 6 个参数是路线距离（AiPathField）；自定义模块可以忽略它，但签名要跟上接口。
static func band_value(cell: Vector2i, _targets: Array, _grid: GridState,
		_weapon: WeaponState, _weights: AiWeights, _route_steps: int = 0) -> float:
	return float(cell.x) * 10.0


static func move_reason() -> String:
	return "probe_move"


static func allow_door_route() -> bool:
	return false


static func describe() -> String:
	return "probe(测试夹具：站到 x 最大处)"
