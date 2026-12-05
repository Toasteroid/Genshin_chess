extends SceneTree
## 头像旁三条量表（HP / WILL / 弹匣）的守卫：
##   - 三条都走 StatBarView（HPBar 贴图框 + hp_bar shader，调色板模式）；
##   - HP/WILL 是连续条，比例来自单位真实数值（不写死）；
##   - 弹匣是分段条：段数 = 弹匣容量，已装 = 当前弹药；无限弹药时整条隐藏。
##
## 运行：godot --headless --path game -s res://tests/test_ui_vitals_bars.gd

var _checks: int = 0
var _failures: int = 0
var _root: Node = null


func _initialize() -> void:
	print("=== 头像旁三条量表契约 ===")
	_root = Node.new()
	get_root().add_child(_root)
	_run.call_deferred()


func _run() -> void:
	var bar: VitalsBars = VitalsBars.new()
	bar.size = Vector2(360.0, 80.0)
	_root.add_child(bar)
	await _frames(2)

	var hp_view = bar.get_node_or_null("HpBar")
	var will_view = bar.get_node_or_null("WillBar")
	var ammo_view = bar.get_node_or_null("AmmoBar")
	_check("三条都存在（%s / %s / %s）" % [hp_view, will_view, ammo_view],
		hp_view != null and will_view != null and ammo_view != null)
	_check("三条都用 StatBarView", hp_view is StatBarView and will_view is StatBarView
		and ammo_view is StatBarView)
	_check("三条都开了调色板模式（palA/palB）",
		hp_view._mat.get_shader_parameter("use_palette") == 1.0
		and will_view._mat.get_shader_parameter("use_palette") == 1.0
		and ammo_view._mat.get_shader_parameter("use_palette") == 1.0)
	_check("三条是分开的颜色（HP/WILL/AMMO 调色板互不相同）",
		hp_view._mat.get_shader_parameter("palA") != will_view._mat.get_shader_parameter("palA")
		and will_view._mat.get_shader_parameter("palA") != ammo_view._mat.get_shader_parameter("palA"))

	var unit: UnitState = UnitState.new()
	unit.setup(1, UnitState.Side.PLAYER, {
		"level1": {"HP": 90, "SPEED": 5, "SHOOT": 0.9, "STRIKE": 0.5, "WILL": 60.0,
			"MOTIVE": 100},
		"level2": {"DEF": 3, "ARMOR": 0},
	})
	unit.apply_direct_hp_loss(36)
	unit.change_will(-18.0)
	bar.configure(unit)
	await _frames(1)
	_check("HP 条比例 = 实际血量比（%.3f）" % float(hp_view.ratio()),
		absf(float(hp_view.ratio()) - 54.0 / 90.0) < 0.01)
	_check("WILL 条比例 = 实际意志比（%.3f）" % float(will_view.ratio()),
		absf(float(will_view.ratio()) - 42.0 / 60.0) < 0.01)
	_check("HP/WILL 是连续条（segments=1）",
		hp_view.segments() == 1 and will_view.segments() == 1)

	bar.configure_ammo(3, 5, false)
	await _frames(1)
	_check("弹匣条可见", ammo_view.visible)
	_check("弹匣分段 = 容量（%d）" % ammo_view.segments(), ammo_view.segments() == 5)
	_check("弹匣已装段 = 当前弹药（%d）" % ammo_view.filled_segments(),
		ammo_view.filled_segments() == 3)
	_check("弹匣条的 shader 段参数同步（%s / %s）" % [
		str(ammo_view._mat.get_shader_parameter("segments")),
		str(ammo_view._mat.get_shader_parameter("seg_filled"))],
		ammo_view._mat.get_shader_parameter("segments") == 5.0
		and ammo_view._mat.get_shader_parameter("seg_filled") == 3.0)

	bar.configure_ammo(0, 0, true)
	await _frames(1)
	_check("无限弹药时弹匣条隐藏", not ammo_view.visible)

	bar.configure(null)
	await _frames(1)
	_check("传 null 清空（HP 比例 0）", float(hp_view.ratio()) == 0.0)

	bar.queue_free()
	await _frames(1)
	_root.queue_free()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
