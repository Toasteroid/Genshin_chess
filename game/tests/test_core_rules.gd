extends SceneTree
## 逻辑层：距离度量 + AP 经济 headless 自测。
## 运行：godot --headless --path game -s res://tests/test_core_rules.gd

const Metrics = preload("res://scripts/shared/board_metrics.gd")
const Ap = preload("res://scripts/core/ap_economy.gd")
const ConfigLoader = preload("res://scripts/shared/config_loader.gd")

var _checks: int = 0
var _failures: int = 0
var _balance: Dictionary = {}


func _initialize() -> void:
	_balance = ConfigLoader.read_json("res://data/combat/balance.json")
	if _balance.is_empty():
		push_error("balance.json 读取失败")
		quit(2)
		return

	print("=== Genshin_Chess 核心规则自测 ===")
	_test_metrics()
	_test_move_cost()
	_test_action_costs()

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------- 距离度量

func _test_metrics() -> void:
	# 切比雪夫：斜向 1 格 = 1 格（移动用）
	_check("切比雪夫 斜向3格 = 3", Metrics.chebyshev(Vector2i(0, 0), Vector2i(3, 3)) == 3)
	_check("切比雪夫 横向3格 = 3", Metrics.chebyshev(Vector2i(0, 0), Vector2i(3, 0)) == 3)
	_check("切比雪夫 马步 = 2", Metrics.chebyshev(Vector2i(0, 0), Vector2i(1, 2)) == 2)

	# 欧氏 floor：斜向 3 格 = 4 格（射程/视线用）
	_check("欧氏 斜向3格 = 4", Metrics.euclidean_tiles(Vector2i(0, 0), Vector2i(3, 3)) == 4)
	_check("欧氏 斜向4格 = 5", Metrics.euclidean_tiles(Vector2i(0, 0), Vector2i(4, 4)) == 5)
	_check("欧氏 横向5格 = 5", Metrics.euclidean_tiles(Vector2i(0, 0), Vector2i(5, 0)) == 5)
	_check("欧氏 马步 = 2", Metrics.euclidean_tiles(Vector2i(0, 0), Vector2i(1, 2)) == 2)

	# 同一个位移，两种度量必须给出不同结果（这正是 P0-5 的意义）
	var d_cheb: int = Metrics.chebyshev(Vector2i(0, 0), Vector2i(3, 3))
	var d_eucl: int = Metrics.euclidean_tiles(Vector2i(0, 0), Vector2i(3, 3))
	_check("斜向3格: 切比雪夫3 != 欧氏4", d_cheb == 3 and d_eucl == 4)

	# 8 邻域
	_check("相邻正交属于身边8格", Metrics.is_adjacent8(Vector2i(0, 0), Vector2i(1, 0)))
	_check("相邻斜角属于身边8格", Metrics.is_adjacent8(Vector2i(0, 0), Vector2i(1, 1)))
	_check("2格外不属于身边8格", not Metrics.is_adjacent8(Vector2i(0, 0), Vector2i(2, 0)))
	_check("自己不属于身边8格", not Metrics.is_adjacent8(Vector2i(0, 0), Vector2i(0, 0)))
	_check("neighbors8 返回 8 格", Metrics.neighbors8(Vector2i(5, 5)).size() == 8)


# ---------------------------------------------------------------- 移动 AP

func _test_move_cost() -> void:
	var ap_max: int = int(_balance["ap"]["max"])
	_check("AP 常量 = 2", ap_max == 2)

	var speed: int = 6

	# 0 格：不是行动，不消耗
	var c0: Ap.Cost = Ap.move_cost(0, speed)
	_check("移动0格 -> 0 AP 不结束", c0.ap == 0 and not c0.consumes_all and not c0.ends_turn)

	# <= SPEED：1 AP 不结束
	var c1: Ap.Cost = Ap.move_cost(1, speed)
	_check("移动1格 -> 1 AP 不结束", c1.ap == 1 and not c1.ends_turn)
	var c6: Ap.Cost = Ap.move_cost(6, speed)
	_check("移动恰好 SPEED(6) -> 1 AP 不结束", c6.ap == 1 and not c6.ends_turn)

	# SPEED < d <= 2*SPEED：全部 AP 并结束回合
	var c7: Ap.Cost = Ap.move_cost(7, speed)
	_check("移动7格 -> 全部AP并结束", c7.consumes_all and c7.ends_turn)
	var c12: Ap.Cost = Ap.move_cost(12, speed)
	_check("移动恰好 2*SPEED(12) -> 全部AP并结束", c12.consumes_all and c12.ends_turn)

	# 超过 2*SPEED：不允许
	var c13: Ap.Cost = Ap.move_cost(13, speed)
	_check("移动13格 -> 不可执行", c13.impossible)
	_check("移动13格 can_purchase=false", not Ap.can_purchase(2, c13))

	# R-44（用户 2026-11-21 确认）：冲刺（SPEED < d ≤ 2*SPEED）要求**满 AP**。
	# 旧规则允许 AP=1 也能冲刺，等于「1 AP 换双倍距离」，被判定为漏洞。
	_check("AP=1 走 7 格 -> 不允许（冲刺需满 AP）", not Ap.can_purchase(1, Ap.move_cost(7, speed)))
	_check("AP=2 走 7 格 -> 允许", Ap.can_purchase(2, Ap.move_cost(7, speed)))
	_check("AP=2 走 7 格后 AP 归零", Ap.ap_after(2, Ap.move_cost(7, speed)) == 0)
	_check("AP=1 走 6 格（=SPEED）仍允许且只花 1 AP",
		Ap.can_purchase(1, Ap.move_cost(6, speed)) and Ap.ap_after(1, Ap.move_cost(6, speed)) == 0)
	_check("「收全部 AP」的非冲刺行动 AP=1 仍可发起（R-27，开火/监视/蹲伏）",
		Ap.can_purchase(1, Ap.all_remaining()))

	# 两段各判一次（C7-4）：0.5*SPEED + 0.5*SPEED = 各 1 AP
	var seg1: Ap.Cost = Ap.move_cost(3, speed)
	var seg2: Ap.Cost = Ap.move_cost(3, speed)
	var ap_left: int = Ap.ap_after(2, seg1)
	var ok: bool = Ap.can_purchase(ap_left, seg2)
	_check("两段各3格 各收1AP 合计2AP", _check_bool(ap_left == 1 and ok and Ap.ap_after(ap_left, seg2) == 0))


# ---------------------------------------------------------------- 行动 AP

func _test_action_costs() -> void:
	# 主武器开火 / 蹲伏 / 监视 / 协助撤退：消耗全部 AP 并结束，AP=1 也可发起
	for label: String in ["主武器开火", "蹲伏", "监视", "协助撤退"]:
		var c: Ap.Cost = Ap.all_remaining()
		_check("%s AP=2 可执行" % label, Ap.can_purchase(2, c))
		_check("%s AP=1 可执行" % label, Ap.can_purchase(1, c))
		_check("%s 执行后 AP 归零" % label, Ap.ap_after(2, c) == 0)
		_check("%s 结束回合" % label, c.ends_turn)

	# AP=0 时不能发起
	_check("AP=0 不能开火", not Ap.can_purchase(0, Ap.all_remaining()))

	# 换弹：1 AP，不结束回合（P0-1 修正）
	var reload: Ap.Cost = Ap.reload_cost()
	_check("换弹 1 AP", reload.ap == 1)
	_check("换弹不结束回合", not reload.ends_turn)
	_check("换弹不消耗全部", not reload.consumes_all)
	_check("AP=2 换弹后剩 1", Ap.ap_after(2, reload) == 1)
	_check("AP=0 不能换弹", not Ap.can_purchase(0, reload))

	# 换弹 -> 主武器开火（同一回合合法）
	var after_reload: int = Ap.ap_after(2, reload)
	_check("换弹后仍可开火", Ap.can_purchase(after_reload, Ap.all_remaining()))

	# 副武器射击：1 AP 不结束
	var minor: Ap.Cost = Ap.minor_action_cost()
	_check("副武器 1 AP 不结束", minor.ap == 1 and not minor.ends_turn)
	_check("AP=2 副武器后剩1 -> 可监视", Ap.can_purchase(Ap.ap_after(2, minor), Ap.all_remaining()))

	# 免费射击（连击）：0 AP
	var free: Ap.Cost = Ap.free_action()
	_check("免费射击 0 AP", free.ap == 0 and not free.consumes_all)
	_check("免费射击不结束回合", not free.ends_turn)
	_check("AP=0 也能免费射击", Ap.can_purchase(0, free))


func _check_bool(condition: bool) -> bool:
	return condition


# ---------------------------------------------------------------- 断言工具

func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
