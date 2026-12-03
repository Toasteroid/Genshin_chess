extends SceneTree
## Hediff 显示：所有状态都要带剩余回合（以及叠层）。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Hediff 剩余回合显示 ===")
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/alyosha.json")
	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.PLAYER, cfg)
	var definition: HediffDefinition = HediffDefinition.new()
	definition.id = "probe_hediff"
	definition.display_name = "探针状态"
	definition.duration_turns = 3
	definition.max_stacks = 2
	unit.apply_hediff(definition)
	var panel: BattleInfoPanel = BattleInfoPanel.new()
	_check("Hediff 默认展开，剩余回合可见", not panel.is_collapsed("hediffs"))
	var lines: PackedStringArray = panel._hediff_lines(unit)
	_check("状态表头 + 一行", lines.size() == 2)
	_check("表头是【命名】【效果】【持续时间】", lines.size() > 0
		and lines[0] == "【命名】【效果】【持续时间】")
	_check("包含持续时间（%s）" % str(lines), lines.size() > 1 and lines[1].contains("3 回合"))
	_check("包含状态名", lines.size() > 1 and lines[1].contains("探针状态"))
	unit.apply_hediff(definition)
	lines = panel._hediff_lines(unit)
	_check("叠层显示（%s）" % str(lines), lines.size() > 1 and lines[1].contains("×2"))
	unit.remove_hediff("probe_hediff")
	_check("无状态显示「无」", panel._hediff_lines(unit)[0] == "无")
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
