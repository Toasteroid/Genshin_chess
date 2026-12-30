extends SceneTree
## 【翔风剑】落弹直线特效守卫（用户 2026-12-30）：
## 每一道横向剑气 = 一条灵剑从行首飞到行尾（左→右，rotation 0）；每一道纵向剑气 = 一条从列首飞到列尾（上→下，rotation 90°）。
## 不再用 play_area 抽稀 12 个点播剑气。素材 = game_material job imy9nfybo39062a（审核通过）→ Vesna_Alter/skill4/lingjian.png。
const SkillEffectLayerClass = preload("res://scripts/ui/battle/skill_effect_layer.gd")
const AreaStrikeFormulaClass = preload("res://scripts/systems/combat/area_strike_formula.gd")
const LINGJIAN_PATH: String = "res://assets/ui/char_skill_assets/Vesna_Alter/skill4/lingjian.png"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _line_nodes(layer: SkillEffectLayer) -> Array:
	var out: Array = []
	for child: Node in layer.get_children():
		if child is Sprite2D and child.has_meta("fx_kind") and str(child.get_meta("fx_kind")) == "line_sweep":
			out.append(child)
	return out


func _run() -> void:
	print("=== 翔风剑落弹：每道横/纵剑气一道灵剑（左→右 / 上→下）===")
	var layer: SkillEffectLayer = SkillEffectLayerClass.new()
	root.add_child(layer)
	await process_frame
	# ① 数据：规则走 line_sweep；特效配置用新灵剑素材
	var rule_ok: bool = false
	var rule_primitive: String = ""
	for raw_rule: Variant in layer.event_rules():
		var rule: Dictionary = raw_rule as Dictionary
		if str(rule.get("kind", "")) == "AREA_STRIKE" and str(rule.get("text", "")) == "vesna_alter_wind_sword":
			rule_primitive = str(rule.get("primitive", ""))
			rule_ok = rule_primitive == "line_sweep" and str(rule.get("effect", "")) == "vesna_alter_wind_sword_area"
	_check("事件规则：AREA_STRIKE vesna_alter_wind_sword → line_sweep → vesna_alter_wind_sword_area（实际 %s）" % rule_primitive, rule_ok)
	var conf: Dictionary = layer.effect_of("vesna_alter_wind_sword_area")
	var line_conf: Dictionary = conf.get("line", {}) as Dictionary
	var image_conf: Dictionary = line_conf.get("image", {}) as Dictionary
	_check("line.image.path = Vesna_Alter/skill4/lingjian.png（实际 %s）" % str(image_conf.get("path", "")),
		str(image_conf.get("path", "")) == LINGJIAN_PATH)
	_check("灵剑素材存在且可加载（%s）" % LINGJIAN_PATH,
		ResourceLoader.exists(LINGJIAN_PATH) and load(LINGJIAN_PATH) is Texture2D)
	var tex: Texture2D = load(LINGJIAN_PATH) as Texture2D
	_check("灵剑素材 640×142（宽>>高，横向长剑）" % [],
		tex != null and tex.get_width() == 640 and tex.get_height() == 142)

	# ② 行为：band_cells(12, 6, rows=[1,3,4], cols=[2,7]) → 3 条横 + 2 条纵 = 5 把灵剑
	var width: int = 12
	var height: int = 6
	var rows: Array = [1, 3, 4]
	var cols: Array = [2, 7]
	var cells: Array = AreaStrikeFormulaClass.band_cells(width, height, rows, cols)
	var made: int = layer.play_lines("vesna_alter_wind_sword_area", cells)
	_check("整行+整列并集 → 行数+列数 把灵剑（%d == 5）" % made, made == 5)
	var nodes: Array = _line_nodes(layer)
	_check("场景里创建 5 个 line_sweep 灵剑节点（实际 %d）" % nodes.size(), nodes.size() == 5)
	var row_start_ok: bool = true
	var col_start_ok: bool = true
	for raw_y: Variant in rows:
		var y: int = int(raw_y)
		var want: Vector2 = BoardInteraction.cell_center(Vector2i(0, y))
		var hit: bool = false
		for raw_node: Variant in nodes:
			var node: Sprite2D = raw_node as Sprite2D
			if absf(node.rotation) < 0.001 and node.position.is_equal_approx(want):
				hit = true
		row_start_ok = row_start_ok and hit
	for raw_x: Variant in cols:
		var x: int = int(raw_x)
		var want2: Vector2 = BoardInteraction.cell_center(Vector2i(x, 0))
		var hit2: bool = false
		for raw_node2: Variant in nodes:
			var node2: Sprite2D = raw_node2 as Sprite2D
			if is_equal_approx(node2.rotation, PI * 0.5) and node2.position.is_equal_approx(want2):
				hit2 = true
		col_start_ok = col_start_ok and hit2
	_check("3 条横剑：rotation=0（剑尖朝右），起点 = 行首 (0,y) 格心", row_start_ok)
	_check("2 条纵剑：rotation=90°（剑尖朝下），起点 = 列首 (x,0) 格心", col_start_ok)
	# ③ 飞行终点：用户 2026-12-31 bug 2「太快看不清」→ 速度改为 cells_per_second（按格数），
	#   12 格横剑 = 12/30=0.4s → 取下限 min_duration 0.8s；等它飞完再断言终点。
	_check("翔风剑飞行改为按速度计算（cells_per_second=%s / min_duration=%s；不再固定 0.55s 一闪而过）" % [
		str(line_conf.get("cells_per_second", null)), str(line_conf.get("min_duration", null))],
		float(line_conf.get("cells_per_second", 0.0)) > 0.0 and float(line_conf.get("min_duration", 0.0)) >= 0.8
		and not line_conf.has("duration"))
	var cps: float = float(line_conf.get("cells_per_second", 0.0))
	var min_dur: float = float(line_conf.get("min_duration", 0.5))
	var duration: float = maxf(min_dur, float(width) / cps) if cps > 0.0 else float(line_conf.get("duration", 0.55))
	# 注意：节点在 duration+0.06 自动释放；在 duration 刚结束（+0.02）时检查已到终点且仍可见
	await create_timer(duration + 0.02).timeout
	var end_ok: bool = true
	var alive: Array = _line_nodes(layer)
	for raw_node3: Variant in alive:
		var n3: Sprite2D = raw_node3 as Sprite2D
		var target: Vector2
		if absf(n3.rotation) < 0.001:
			target = Vector2(BoardInteraction.cell_center(Vector2i(width - 1, 0)).x, n3.position.y)
		else:
			target = Vector2(n3.position.x, BoardInteraction.cell_center(Vector2i(0, height - 1)).y)
		if n3.position.distance_to(target) > 4.0:
			end_ok = false
	_check("到 duration 时：横剑已飞到行尾（x=width-1），纵剑已飞到列尾（y=height-1）", alive.size() == 5 and end_ok)
	# ④ 自动清理：duration + fade + 余量后节点应被释放
	await create_timer(float(line_conf.get("fade", 0.2)) + 0.35).timeout
	_check("淡出后灵剑节点自动清理（剩余 %d）" % _line_nodes(layer).size(), _line_nodes(layer).is_empty())
	layer.queue_free()
	await process_frame
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
