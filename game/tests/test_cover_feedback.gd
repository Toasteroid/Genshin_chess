extends SceneTree
## 2026-12-31 掩体闪避与瞄准反馈守卫：
##   ① 半掩体/全掩体（目标监视探身）实际扣命中率，且「不计掩体命中率」与去掉掩体后的真实预览完全一致；
##   ② 瞄准命中率双色显示：吃掩体时 实际%(不计掩体%)，实际绿色、括号与无掩体黄色；无掩体保持单值；
##   ③ 来源标注写明掩体 +20/+40、总闪避、不计掩体命中率。

const EPS: float = 0.0001
const TacticalOverlayStyleClass = preload("res://scripts/ui/battle/tactical_overlay_style.gd")
var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _registry: WeaponRegistry = null
var _config: Dictionary = {}


func _initialize() -> void:
	print("=== 掩体闪避与瞄准反馈（2026-12-31） ===")
	_balance = CombatBalance.load_from()
	_registry = WeaponRegistry.new()
	_registry.load_all()
	_config = ConfigLoader.read_json("res://data/units/layla.json")
	_test_half_cover()
	_test_full_cover_overwatch()
	_test_without_cover_preview_matches_open_ground()
	_test_board_hit_label_dual_color()
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)


func _make_grid(size: Vector2i) -> GridState:
	var grid: GridState = GridState.new()
	grid.set_grid_size(size)
	for y: int in size.y:
		for x: int in size.x:
			grid.set_cell_kind(Vector2i(x, y), CellKind.Type.OPEN)
	return grid


func _make_unit(unit_id: int, side: int, grid: GridState, cell: Vector2i) -> UnitState:
	var unit: UnitState = UnitState.new()
	unit.setup(unit_id, side, _config)
	grid.place_unit(unit_id, cell)
	return unit


func _test_half_cover() -> void:
	var grid: GridState = _make_grid(Vector2i(20, 20))
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.PASSABLE_COVER)
	var attacker: UnitState = _make_unit(1, UnitState.Side.PLAYER, grid, Vector2i(1, 2))
	attacker.set_ap(2)
	var defender: UnitState = _make_unit(2, UnitState.Side.ENEMY, grid, Vector2i(4, 2))
	var weapon: WeaponState = _registry.create_state("bow_01")
	var r: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("半掩体后目标可被瞄准（半掩体不挡视线）", r.legal)
	_check("半掩体在目标正前方相邻且位于射线上 -> 掩体加成 +20%%（实际 %.2f）" % r.cover_bonus, absf(r.cover_bonus - _balance.cover_half) < EPS)
	_check("实际命中率低于不计掩体命中率（%.3f < %.3f）" % [r.hit_chance, r.hit_chance_without_cover], r.hit_chance_without_cover > r.hit_chance + EPS)
	_check("识别为吃掩体惩罚（has_cover_penalty）", r.has_cover_penalty())
	var display: String = r.hit_chance_display()
	_check("瞄准预览格式为 实际%%(不计掩体%%)（%s）" % display,
		display == "%d%%(%d%%)" % [int(round(r.hit_chance * 100.0)), int(round(r.hit_chance_without_cover * 100.0))] and display.contains("(") and display.ends_with("%)"))
	var src: String = " ".join(r.sources_lines())
	_check("来源标注写明掩体 +20%%、不计掩体命中率与实际命中率", src.contains("掩体") and src.contains("不计掩体命中率") and src.contains("+20%"))
	_check("说明文本也带双值格式（%s）" % r.describe()[0], r.describe()[0].contains(display))


func _test_full_cover_overwatch() -> void:
	# 沿用既有几何：墙 (3,2)+(3,3)，目标 (4,2) 贴墙监视探身，攻击方在 (2,1) 有视线。
	var grid: GridState = _make_grid(Vector2i(20, 20))
	grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.IMPASSABLE_COVER)
	grid.set_cell_kind(Vector2i(3, 3), CellKind.Type.IMPASSABLE_COVER)
	var attacker: UnitState = _make_unit(11, UnitState.Side.PLAYER, grid, Vector2i(2, 1))
	attacker.set_ap(2)
	var defender: UnitState = _make_unit(12, UnitState.Side.ENEMY, grid, Vector2i(4, 2))
	defender.set_on_overwatch(true)
	var weapon: WeaponState = _registry.create_state("bow_01")
	var r: AttackPreview = AttackPreview.compute(attacker, defender, weapon, grid, _balance)
	_check("全掩体后目标处于监视探身 -> 可被瞄准", r.legal and r.target_peeking)
	_check("全掩体加成 +40%%（实际 %.2f）" % r.cover_bonus, absf(r.cover_bonus - _balance.cover_full) < EPS)
	_check("全掩体实际命中率低于不计掩体命中率（%.3f < %.3f）" % [r.hit_chance, r.hit_chance_without_cover], r.hit_chance_without_cover > r.hit_chance + EPS)
	var display: String = r.hit_chance_display()
	_check("全掩体瞄准预览同样显示双值（%s）" % display, display == "%d%%(%d%%)" % [int(round(r.hit_chance * 100.0)), int(round(r.hit_chance_without_cover * 100.0))])


func _test_without_cover_preview_matches_open_ground() -> void:
	# 无掩体对照：同一站位/同一武器，只把掩体格换成空地 -> 应与 preview.hit_chance_without_cover 完全一致。
	var open_grid: GridState = _make_grid(Vector2i(20, 20))
	var attacker: UnitState = _make_unit(21, UnitState.Side.PLAYER, open_grid, Vector2i(1, 2))
	attacker.set_ap(2)
	var defender: UnitState = _make_unit(22, UnitState.Side.ENEMY, open_grid, Vector2i(4, 2))
	var weapon: WeaponState = _registry.create_state("bow_01")
	var open_preview: AttackPreview = AttackPreview.compute(attacker, defender, weapon, open_grid, _balance)
	var cover_grid: GridState = _make_grid(Vector2i(20, 20))
	cover_grid.set_cell_kind(Vector2i(3, 2), CellKind.Type.PASSABLE_COVER)
	var a2: UnitState = _make_unit(21, UnitState.Side.PLAYER, cover_grid, Vector2i(1, 2))
	a2.set_ap(2)
	var d2: UnitState = _make_unit(22, UnitState.Side.ENEMY, cover_grid, Vector2i(4, 2))
	var cover_preview: AttackPreview = AttackPreview.compute(a2, d2, weapon, cover_grid, _balance)
	_check("不计掩体命中率 = 去掉掩体后同一链的命中率（%.6f vs %.6f）" % [cover_preview.hit_chance_without_cover, open_preview.hit_chance],
		absf(cover_preview.hit_chance_without_cover - open_preview.hit_chance) < EPS)
	_check("无掩体对照不显示双值（%s）" % open_preview.hit_chance_display(), not open_preview.has_cover_penalty() and not open_preview.hit_chance_display().contains("("))


func _test_board_hit_label_dual_color() -> void:
	var board: BattleBoardView = BattleBoardView.new()
	root.add_child(board)
	board.set_hit_chance(Vector2i(2, 2), 78, 98)
	var label: RichTextLabel = board._hit_label
	var green_hex: String = TacticalOverlayStyleClass.HIT_CHANCE_TEXT.to_html(false)
	var yellow_hex: String = TacticalOverlayStyleClass.HIT_NO_COVER_TEXT.to_html(false)
	_check("命中率牌为高层 RichTextLabel 且可见", label != null and label.visible and label is RichTextLabel)
	_check("纯文本为 78%%(98%%)（实际 %s）" % board.hit_chance_text(), board.hit_chance_text() == "78%(98%)")
	_check("解析文本为 78%%(98%%)", label.get_parsed_text() == "78%(98%)")
	_check("78%% 用绿色标识（#%s）" % green_hex, label.text.contains("[color=#%s]78%%[/color]" % green_hex))
	_check("括号与 98%% 用黄色标识（#%s）" % yellow_hex, label.text.contains("[color=#%s](98%%)[/color]" % yellow_hex))
	_check("绿色段在黄色段之前（先实际后不计掩体）", label.text.find("[color=#%s]78%%" % green_hex) < label.text.find("[color=#%s](98%%)" % yellow_hex))
	_check("记录实际/不计掩体百分比", board.hit_chance_actual_percent() == 78 and board.hit_chance_without_cover_percent() == 98)
	# 无掩体：只显示单值 98%（绿色）
	board.set_hit_chance(Vector2i(2, 2), 98)
	_check("无掩体时只显示单值 98%%（实际 %s）" % board.hit_chance_text(), board.hit_chance_text() == "98%" and label.get_parsed_text() == "98%" and not label.text.contains("("))
	_check("无掩体时不计掩体百分比为 -1", board.hit_chance_without_cover_percent() == -1)
	board.set_hit_chance(BoardInteraction.OUT_OF_BOUNDS, -1)
	_check("取消悬停后隐藏并清空", not label.visible and board.hit_chance_text() == "")
	board.queue_free()
