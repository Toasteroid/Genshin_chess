class_name UnitView
extends Node2D
## 表现层：一个单位在棋盘上的样子（圆点 + 血条 + 状态描边）。
##
## 只读 UnitState（A-17）：位置/血量都由外部（战斗场景）在收到事件后调用 refresh 更新。
## 这个类不参与任何战斗规则，也不写逻辑状态。

const RADIUS: float = 11.0
const BAR_WIDTH: float = 26.0
const BAR_HEIGHT: float = 4.0
const BAR_OFFSET: float = 16.0

## ---- 血条美术（用户 2026-12-05 指定）----
## 用 assets/ui/button/HPBar*.png 做条体（贴图本身是白色，按阵营染色）：
##   我方 = 绿色渐变 + 滚动流光；敌方 = 红色渐变 + 滚动流光；
##   护盾 = 白色，贴在血条右侧、**和血条共享同一段宽度**；
##   护甲 = 框**外侧右侧**一个小银盾，里面写护甲点数。
## 档位取图：普通/我方 HPBar；精英 HPBar_Elite；铭记 HPBar_Inscribe；BOSS HPBar_Boss（经 BattleStyle 统一取图）。
## 键必须与 LevelContract.VALID_RANKS / UnitState.rank 实际值一致：Normal / Elite / Inscribed / BOSS。
const BattleStyleClass = preload("res://scripts/ui/battle/battle_style.gd")
const HP_BAR_WIDTH: float = 44.0
## Inscribed 级敌人血条视觉长度长于 Normal/Elite（用户 2026-12-21 口径）。
const INSCRIBED_BAR_WIDTH: float = 64.0
## BOSS 血条不在棋盘头顶画，固定在 BattleHUD 屏幕上方（见 BossHealthBars）。
const BOSS_RANK: String = "BOSS"
## 条高固定（贴图按比例拉伸）：边框要更粗，条也得更高，否则内区被边框吃光
const HP_BAR_HEIGHT: float = 8.0
## 边框厚度（世界单位）
const HP_FRAME_PX: float = 1.8
## 外置护甲：素材图标 + 静态三色条纹 layer（不流动）+ 金字暗金描边
const ARMOR_ICON_SIZE: float = 20.0
## 图标离血条右端的空隙（世界单位）；用户要求「离血条近一些」
const ARMOR_ICON_GAP: float = 1.5
## armor.png 里可见盾牌占整个贴图宽度的比例（实测 67/128），用来算「贴条一侧」的位置
const ARMOR_ICON_VISIBLE: float = 0.52
const ARMOR_STRIPE_PERIOD: float = 3.0
const ARMOR_COLORS: Array[Color] = [Color(0.97, 0.98, 1.0), Color(0.78, 0.81, 0.86),
	Color(0.45, 0.48, 0.54)]
const ARMOR_TEXT_COLOR: Color = Color(0.98, 0.83, 0.30)
const ARMOR_TEXT_OUTLINE: Color = Color(0.36, 0.26, 0.06)
const ARMOR_FONT_PATH: String = "res://assets/fonts/cambria.ttc"
const HpBarViewClass = preload("res://scripts/ui/battle/hp_bar_view.gd")
const HpTextLayoutClass = preload("res://scripts/ui/battle/hp_text_layout.gd")
const TextStyleClass = preload("res://scripts/ui/text_style.gd")
## 多目标技能（伴尔共沦）选中敌人的头顶顺序数字：蓝→白渐变、Cambria Math、字号 22（血条字 10、倒计时 18）。
## 数值口径来自用户 2026-12-28 确认；与倒地倒计时共用同一份 Cambria Math 系统字体。
const SELECTION_NUMBER_FONT_SIZE: int = 22
const SELECTION_NUMBER_COLOR_TOP: Color = Color(0.31, 0.66, 1.0, 1.0)
const SELECTION_NUMBER_COLOR_BOTTOM: Color = Color(1.0, 1.0, 1.0, 1.0)
const SELECTION_NUMBER_RECT: Rect2 = Rect2(-30.0, -64.0, 60.0, 28.0)
## 敌人意图图标：贴在血条外侧左端，边长 = 血条高 × 1.2（用户 2026-12-06 口径）
const INTENT_ICON_SCALE: float = 1.2
const INTENT_ICON_GAP: float = 2.0
## 图标边缘阴影的偏移半径（像素，世界单位）
const INTENT_ICON_SHADOW_RADIUS: float = 1.1
## 敌人意图展开按钮（2026-12-31）：血条外侧右端，白色黑边的尖三角。
## 向右 = 面板收起；向左 = 面板已展开。边长与左侧意图图标同口径（血条高 × 1.2）。
const INTENT_BUTTON_GAP: float = 2.0
const INTENT_BUTTON_HIT_PAD: float = 4.0
const INTENT_BUTTON_FILL: Color = Color(1.0, 1.0, 1.0, 0.98)
const INTENT_BUTTON_OUTLINE: Color = Color(0.02, 0.02, 0.03, 0.96)
const HP_COLOR_OWN: Color = Color(0.36, 0.86, 0.42)
const HP_COLOR_FOE: Color = Color(0.88, 0.30, 0.26)
const HP_COLOR_LOW: Color = Color(0.95, 0.72, 0.25)
## 护盾段：银白色（用户口径「护盾白色/银色」），和绿色血条、暗色空槽都能分开
const SHIELD_COLOR: Color = Color(0.90, 0.92, 0.97)
const ARMOR_FILL: Color = Color(0.74, 0.78, 0.86)
const ARMOR_LINE: Color = Color(0.28, 0.31, 0.38)
const HP_SHINE_SPEED: float = 0.55
const HP_SHINE_HALF: float = 0.07
const HP_STRIPS: int = 16

## ---- UI-19 状态指示器（用户 2026-11-23 按 RimWorld 口径提的改法）----
## 三条硬口径：
##   ① **阵亡的叉直接打在小人身上**（居中，不是旁边一个徽章）；
##   ② **其余状态（倒地/撤离/眩晕）在小人右上角，并且上下晃动**；
##   ③ **不垫黑底**（之前那层暗色圆底已去掉），且**全部落在本格内**（一格 32）。
## 倒地单位头上的「距死亡回合数」：红色数字 + 黑色描边 + Cambria Math（用户 2026-12-13 口径）。
const COUNTDOWN_FONT_NAMES: Array[String] = ["Cambria Math", "Cambria", "Times New Roman", "serif"]
const COUNTDOWN_FONT_SIZE: int = 18
const COUNTDOWN_OUTLINE_SIZE: int = 4
const COUNTDOWN_COLOR: Color = Color(0.92, 0.13, 0.13, 1.0)
const COUNTDOWN_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 1.0)
## 数字底边相对单位原点的位置（负 = 头顶上方）
const COUNTDOWN_BASELINE_Y: float = -40.0
const COUNTDOWN_BOX_WIDTH: float = 44.0

const CELL_SIZE: float = 32.0
## 右上角图标：13 ≈ 素材 36 的 0.36×。整行**右对齐**贴在本格右上角，
## 配合 1.2 的晃幅，最外沿也不会出格（一格 32）。
const STATUS_ICON_SIZE: float = 13.0
const STATUS_ICON_GAP: float = 1.0
## 图标行最右侧的边界（离格中心 14.5 < 半格 16）
const STATUS_ICON_RIGHT: float = 14.5
## 图标行中心的高度（格子上部，中心为原点）
const STATUS_ICON_CENTER_Y: float = -8.0
## 同时最多画 2 个（撤离会被移出棋盘 R-50，现实里只会剩「倒地 + 眩晕」）
const MAX_FLOATING_ICONS: int = 2
## 晃动：幅度与速度（RimWorld 的状态图标是上下轻浮，不是原地不动）
const STATUS_BOB_AMPLITUDE: float = 1.2
const STATUS_BOB_SPEED: float = 5.0
## 阵亡叉画在身上的尺寸（相对半径）
const DEAD_CROSS_SCALE: float = 1.9
## 眩晕是 Hediff 推导出来的（本项目 Hediff id 约定），不是独立布尔状态
const STUN_HEDIFF_ID: String = "stun"
const ICON_DEAD: String = "pawnisdead.png"
const ICON_DOWNED: String = "pawnisdown.png"
const ICON_FLEEING: String = "pawnisfleeing.png"
const ICON_STUN: String = "stun.png"

var unit: UnitState = null
var side_color: Color = Color.WHITE

## 当前正在跑的位移动画。**必须保留引用并在下次移动前 kill**：
## 否则多个 tween 同时改 `position`，旧的那个会朝过期目标跑，
## 表现就是「单位瞬移回上一个位置」（用户 2026-11-21 报的 bug）。
var _tween: Tween = null
## 位移的**目标**位置（不是当前位置）。仍在补间时它已经等于终点，
## 外部据此判断「要不要再发一次移动」，避免每帧新建 tween。
var _target: Vector2 = Vector2.ZERO
## 状态图标纹理缓存（同一张图只 load 一次；缺失记 null，_draw 里走自绘兜底）
var _icon_cache: Dictionary = {}
## 意图图标纹理缓存：必须在 _draw 之外预加载（在 _draw 里 load 的 CompressedTexture2D 首帧会被画成白块）
var _intent_tex: Texture2D = null
## 该敌人的意图详情面板当前是否展开（由 BattleScene 通过 set_intent_panel_open 写入；只影响箭头方向）
var intent_panel_open: bool = false
## Hediff 覆盖贴图缓存（同上：_draw 里只读缓存，不在绘制中 load）
var _hediff_tex_cache: Dictionary = {}
## 右上角图标的**晃动相位**（每帧推进；没有图标时不重绘）
var _icon_phase: float = 0.0
## 血条流光相位（0..1 循环；_draw 里按帧推进）
var _hp_shine_phase: float = 0.0
## 血条视图（shader 版）：改成子节点后条纹/流动全在 GPU 里算
var _hp_bar = null
var _hp_bar_key: String = ""
## 敌人意图图标（用户 2026-12-06 极简口径）：move / shoot / wait / other，空 = 不画。
var intent_icon: StringName = &""
## 护甲图标 + 条纹 layer 的缓存（同一张图只生成一次）
static var _armor_tex: Texture2D = null
static var _armor_striped: Texture2D = null
static var _armor_font: Font = null
## UI-17：分层小人（单位配置里没有 `pawn` 段时为空，退回自绘圆点）
var _pawn: PawnSprite = null
## 演出走位（用户 2026-12-30 第 2 轮 bug 9/10）：剧本阶段走位专用表现开关。
##   _staging_pose：把已阵亡单位按站立小人画（不画尸体/叉/血条/状态图标）；
##   _lock_facing：走位时不自动转向（薇斯纳正对镜头后退 = 朝南锁朝向往北走；阿廖莎背对镜头朝北走）；
##   _stage_walking：剧本走位补间进行中（BattleUnitViews.sync_positions 必须跳过，避免抢走位置/瞬移）。
var _staging_pose: bool = false
var _lock_facing: bool = false
var _stage_walking: bool = false

## ---- 监视（回合外技能）的表现（用户 2026-11-24 指定，缺一不可）----
## ① 待机时**脚底一圈蓝圈**（不是身体外面套环）；
## ② 真正开火的那一刻，**我方头顶血条上方**出现「OVERWATCH」。
const OVERWATCH_RING_COLOR: Color = Color(0.36, 0.72, 1.0, 0.95)
## 椭圆压扁比例：脚底是斜着看的圈，正圆会像「站进一个盆里」
const OVERWATCH_RING_FLATTEN: float = 0.42
const OVERWATCH_RING_RADIUS: float = 13.0
## （OVERWATCH 文字已搬进 FloatTextLayer 的 overwatch 组件；这里只剩脚底蓝圈）


func configure(p_unit: UnitState, p_color: Color) -> void:
	unit = p_unit
	side_color = p_color
	_target = position
	_pawn = null
	_staging_pose = false
	_lock_facing = false
	_stage_walking = false
	if unit != null and not unit.pawn_layers().is_empty():
		var sprite: PawnSprite = PawnSprite.new()
		sprite.setup(unit.pawn_layers())
		if sprite.has_sprite():
			_pawn = sprite
	_prewarm_draw_textures()
	queue_redraw()


## 枪口的世界坐标（子弹从这里出发）。没有武器/素材时退回单位锚点。
func muzzle_position() -> Vector2:
	if _pawn == null or not _pawn.has_weapon():
		return global_position
	return to_global(_pawn.muzzle_point())


## 逻辑状态变化后刷新外观（血量、倒地、阵亡）。
func refresh() -> void:
	if unit != null and unit.is_dead():
		hide_health_bar()
	_prewarm_draw_textures()
	queue_redraw()


## 预加载所有 _draw 会用到的贴图（必须在 _draw 之外调用）：
## Godot 4 在 _draw() 内首次 load() CompressedTexture2D 时，GPU 上传尚未完成，首帧会画成纯白矩形；
## 若之后没有再次重绘，就会一直白着（意图图标 / 蛛网旧贴图 / 阵亡叉都踩过）。
func _prewarm_draw_textures() -> void:
	_intent_tex = null
	if not intent_icon.is_empty():
		_intent_tex = BattleStyleClass.intent_icon(intent_icon)
	_hediff_tex_cache.clear()
	if unit != null:
		for overlay: Dictionary in unit.hediff_overlays():
			var path: String = str(overlay.get("texture", ""))
			if path.is_empty() or _hediff_tex_cache.has(path):
				continue
			_hediff_tex_cache[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	# 阵亡叉 / 右上角状态图标 / 护甲图标与字体：都提前进缓存，_draw 只读缓存
	icon_texture(status_icon_path(ICON_DEAD))
	for path: String in floating_icon_paths():
		icon_texture(path)
	_armor_icon_texture()
	_armor_striped_texture()
	_armor_number_font()


## 敌人意图图标（只改表现；数据由场景算好推过来）。空串 = 收起。
func set_intent_icon(icon: StringName) -> void:
	if intent_icon == icon:
		return
	intent_icon = icon
	# 在 _draw 之外取贴图：绘制中 load 会先画一帧白色方块
	_intent_tex = BattleStyleClass.intent_icon(icon) if not icon.is_empty() else null
	queue_redraw()


## 敌人意图三角按钮开关状态（表现层；Scene 切换面板时同步）。
func set_intent_panel_open(open: bool) -> void:
	if intent_panel_open == open:
		return
	intent_panel_open = open
	queue_redraw()


## 这个敌人现在是否显示展开按钮：存活/在场/有意图快照，且血条在棋盘头顶（BOSS 屏幕条另行处理）。
func has_intent_button() -> bool:
	if unit == null:
		return false
	if unit.side != UnitState.Side.ENEMY or not unit.is_active() or unit.is_dead() \
			or unit.is_downed() or unit.is_retreating() or unit.is_scripted_idle():
		return false
	if uses_screen_boss_bar():
		return false
	return intent_icon != &""


## 三角按钮外框（纯函数，测试直接断言）：在血条外侧右端；有护甲徽章时排在护甲右侧，避免叠在一起。
func intent_button_rect(bar_y: float, bar_h: float = HP_BAR_HEIGHT, bar_w: float = HP_BAR_WIDTH, armor: int = -1) -> Rect2:
	var side: float = bar_h * INTENT_ICON_SCALE
	var armor_value: int = armor
	if armor_value < 0 and unit != null:
		armor_value = int(unit.attributes.get_final(AttributeSet.ARMOR))
	var armor_extent: float = 0.0
	if armor_value > 0:
		armor_extent = ARMOR_ICON_GAP + ARMOR_ICON_SIZE * (ARMOR_ICON_VISIBLE + 1.0) * 0.5
	var left: float = bar_w * 0.5 + armor_extent + INTENT_BUTTON_GAP
	var top: float = bar_y + bar_h * 0.5 - side * 0.5
	return Rect2(Vector2(left, top), Vector2(side, side))


func intent_button_hit_rect(bar_y: float, bar_h: float = HP_BAR_HEIGHT, bar_w: float = HP_BAR_WIDTH, armor: int = -1) -> Rect2:
	return intent_button_rect(bar_y, bar_h, bar_w, armor).grow(INTENT_BUTTON_HIT_PAD)


## 当前帧可点击的三角按钮世界矩形（Scene 点击命中用；没有按钮返回空 Rect2）。
func intent_button_rect_now() -> Rect2:
	if not has_intent_button():
		return Rect2()
	var armor: int = int(unit.attributes.get_final(AttributeSet.ARMOR))
	return intent_button_hit_rect(_bar_offset_y(), HP_BAR_HEIGHT, hp_bar_width(), armor)


## 意图图标的外框（纯函数，血条左侧、边长 = 血条高 × ICON_SCALE，测试直接断言位置）。
func intent_icon_rect(bar_y: float, bar_h: float = HP_BAR_HEIGHT, bar_w: float = HP_BAR_WIDTH) -> Rect2:
	var side: float = bar_h * INTENT_ICON_SCALE
	var center: Vector2 = Vector2(
		-bar_w * 0.5 - INTENT_ICON_GAP - side * 0.5,
		bar_y + bar_h * 0.5)
	return Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side))


## 藏掉血条（尸体不该有血条）。幂等：重复调用不做无谓的改动。
## 血条是子节点，不随 _draw 早退自动消失，必须显式收起来。
func hide_health_bar() -> void:
	if _hp_bar != null and _hp_bar.visible:
		_hp_bar.visible = false


## 切换主/副武器后重建分层小人（贴图路径来自 UnitState.pawn_layers）。
func refresh_weapon() -> void:
	if unit == null:
		return
	var old_face: String = facing()
	var old_mirrored: bool = _pawn != null and _pawn.is_mirrored()
	configure(unit, side_color)
	if _pawn != null:
		_pawn.set_facing("west" if old_mirrored else old_face)


## 平滑移动到某格的世界坐标（表现层自己 await 自己的补间，逻辑层不等）。
## 目标与上一次相同则直接返回 —— 这样调用方可以放心地「每帧对齐一次」。
func move_to(target: Vector2, duration: float = 0.12) -> void:
	if _target == target and _tween != null and _tween.is_valid():
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_target = target
	if _pawn != null and not _lock_facing:
		var before: String = _pawn.facing()
		var mirrored_before: bool = _pawn.is_mirrored()
		_pawn.advance_facing(target - position)
		# **必须重绘**：转向改的是「画哪张图」，不是 transform。
		# 少了这一行，补间虽然每帧在移动 position，但 _draw 不会重跑 ——
		# 表现就是「小人机械平移、永远朝着一个方向」（用户 2026-11-23 报）。
		if _pawn.facing() != before or _pawn.is_mirrored() != mirrored_before:
			queue_redraw()
	_tween = create_tween()
	_tween.tween_property(self, "position", target, duration)
	await _tween.finished


## 沿真实寻路路径逐格移动：每格耗时相同，总时长正比于格数。
## 不是把起点和终点拉一条直线；路径由 BattlePathfinder 给出。
## continuous=true（用户 2026-12-31 bug 4）：整条路径用一个 Tween 串起所有路径点，逐格之间没有 await 断帧，
## 镜头跟随视图位置时不会一格一顿；演出走位（stage_walk）用这个模式。默认 false 保持旧的逐格 await 行为。
func move_along_path(path: Array[Vector2i], seconds_per_tile: float = 0.12, continuous: bool = false) -> void:
	if path.is_empty():
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var final_target: Vector2 = BoardInteraction.cell_center(path[path.size() - 1])
	_target = final_target
	var duration: float = maxf(seconds_per_tile, 0.001)
	# 从**离当前位置最近的那一格**开始补间：逻辑层是逐格落格的，presenter 每格都同步过一次，
	# 已经走过的那几格不能重放 —— 否则每段多格走位的最后一格都会把小人拉回起点重走一遍
	# （2026-12-06 真机：敌人走完之后往回弹，意图线在弹回来的路上全乱了）。
	var start_index: int = _nearest_cell_index(path)
	if continuous:
		var chain: Tween = create_tween()
		var moved_any: bool = false
		for index2: int in range(start_index, path.size()):
			var target2: Vector2 = BoardInteraction.cell_center(path[index2])
			if moved_any and position.is_equal_approx(target2):
				continue
			chain.tween_property(self, "position", target2, duration).set_trans(Tween.TRANS_LINEAR)
			moved_any = true
		if not moved_any:
			return
		if _pawn != null and not _lock_facing:
			var dir: Vector2 = final_target - position
			var before2: String = _pawn.facing()
			var mirrored_before2: bool = _pawn.is_mirrored()
			_pawn.advance_facing(dir)
			if _pawn.facing() != before2 or _pawn.is_mirrored() != mirrored_before2:
				queue_redraw()
		_tween = chain
		await chain.finished
		return
	for index: int in range(start_index, path.size()):
		var target: Vector2 = BoardInteraction.cell_center(path[index])
		if position.is_equal_approx(target):
			continue
		if _pawn != null and not _lock_facing:
			var before: String = _pawn.facing()
			var mirrored_before: bool = _pawn.is_mirrored()
			_pawn.advance_facing(target - position)
			if _pawn.facing() != before or _pawn.is_mirrored() != mirrored_before:
				queue_redraw()
		_tween = create_tween()
		_tween.tween_property(self, "position", target, duration)
		await _tween.finished


## 路径里离当前位置最近的一格下标（用于「不要重放已经走过的格子」）。
func _nearest_cell_index(path: Array[Vector2i]) -> int:
	var best: int = 0
	var best_distance: float = INF
	for index: int in path.size():
		var distance: float = position.distance_squared_to(BoardInteraction.cell_center(path[index]))
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


## 开火前把小人转向目标（只改表现朝向，不改逻辑）。
## 8 方向交给 advance_facing 归纳成 east/west/south/north；斜向允许取邻近主轴。
func face_toward_world(world: Vector2) -> void:
	if _pawn == null:
		return
	var before: String = _pawn.facing()
	var mirrored_before: bool = _pawn.is_mirrored()
	_pawn.advance_facing(world - position)
	if _pawn.facing() != before or _pawn.is_mirrored() != mirrored_before:
		queue_redraw()


func facing() -> String:
	if _pawn == null:
		return "south"
	return "west" if _pawn.is_mirrored() else _pawn.facing()


## 位移终点（仍在补间时 = 终点，而不是当前位置）。
func target_position() -> Vector2:
	return _target


## 抱人者手上抱着的单位（null = 没抱）
var _carry_target: UnitView = null
## 被谁抱着（!= null = 自己正被抱）
var _carried_by: UnitView = null


## 抱起另一个单位：套用**武器锚点**（同 weapon_rect 的位置与角度），被抱者不再画血条。
func carry(target: UnitView) -> void:
	if target == null or target == self:
		return
	_carry_target = target
	target._carried_by = self
	# 位置从此归抱人者所有：把被抱者身上**在飞**的走位补间停掉，
	# 否则那段补间会继续把他拖向自己的格子（用户 2026-12-06 报：放下后回到原本的位置）。
	target.stop_motion()
	target.z_index = z_index + 1
	target.queue_redraw()
	_place_carried()


## 放下：归位由调用方（CinematicRunner 的 carry off → unit_views.move_view）负责。
## 这里只清状态 + 停掉在飞的补间 —— 否则释放瞬间还活着的补间会把他拖回旧格子。
func release_carried() -> void:
	if _carry_target == null:
		return
	var target: UnitView = _carry_target
	_carry_target = null
	if is_instance_valid(target):
		target._carried_by = null
		target.rotation = 0.0
		target.z_index = 0
		target.stop_motion()
		target.queue_redraw()


func carry_target() -> UnitView:
	return _carry_target


func is_carried() -> bool:
	return _carried_by != null


## 被抱时：只画小人，不画血条/名字/图标（否则会飘在抱人者身上）。
func _draw_carried_body() -> void:
	if _has_pawn():
		_pawn.draw_into(self, Color(1.0, 1.0, 1.0, 1.0))
	else:
		draw_circle(Vector2.ZERO, RADIUS, side_color)


## 每帧把被抱者摆到武器的锚点上（位置 + 角度都跟武器一致）。
func _place_carried() -> void:
	if _carry_target == null or not is_instance_valid(_carry_target):
		return
	if _pawn == null:
		_carry_target.position = position
		return
	var anchor: Dictionary = _pawn.weapon_anchor()
	var center: Vector2 = anchor.get("center", Vector2.ZERO) as Vector2
	_carry_target.position = position + center
	# 「横着抱」：小人本身是竖着画的 → 直接躺平 90°（不是叠加武器自身角度，
	# 否则遇上 rot=57° 的武器就只歪了 33°，看不出"横着"）。镜像时反向。
	var sign: float = -1.0 if (_pawn != null and _pawn.is_mirrored()) else 1.0
	_carry_target.rotation = sign * PI * 0.5
	_carry_target.queue_redraw()


## 每帧推进晃动相位。**只在真的挂着右上角图标时才重绘** —— 绝大多数单位一直是静的。
##
## 视野裁剪（2026-12-13 真机卡顿根因）：87 个单位里 80 个是倒地的幸存者，
## 它们都挂着「倒地」图标 → 每帧 queue_redraw → 整个分层小人（5 张图 + 图标）重画，
## 实测吃掉约 10ms/帧（16.8ms → 6.9ms，关掉这段就恢复 145fps）。
## 屏幕外的单位没人看得见，不必每帧重绘；滚回视野内会立刻恢复。
## 上一次画出来的倒计时文字：只要它变了（例如这一回合死亡 → 空串）就必须重绘，
## 否则「死前那一帧的数字」会一直留在屏幕上（2026-12-13 真机：尸体头上挂着 8/9/14）。
var _last_countdown_text: String = ""
## 上一次的「不可被攻击」状态：状态变化必须主动重绘（半透明虚化 ↔ 实体）。
var _last_untargetable: bool = false
## 多目标技能选择顺序数字（0 = 不显示）；表现只读，写入入口 = set_selection_number
var _selection_number: int = 0
var _selection_number_label: Label = null


func _process(delta: float) -> void:
	if _carry_target != null:
		_place_carried()
	var countdown_now: String = death_countdown_text()
	if countdown_now != _last_countdown_text:
		_last_countdown_text = countdown_now
		queue_redraw()
	var untargetable_now: bool = unit != null and unit.is_untargetable()
	if untargetable_now != _last_untargetable:
		_last_untargetable = untargetable_now
		queue_redraw()
	if floating_icon_paths().is_empty():
		return
	if not is_inside_camera_view():
		return
	_icon_phase += delta
	queue_redraw()


## 头上那个数字的字体（系统 Cambria Math；取不到时按 names 顺序回退）。
## static 缓存：88 个单位共用同一份字体，不要每个单位 new 一次。
static var _countdown_font: Font = null


static func countdown_font() -> Font:
	if _countdown_font == null:
		var font: SystemFont = SystemFont.new()
		var names: PackedStringArray = PackedStringArray()
		for name: String in COUNTDOWN_FONT_NAMES:
			names.append(name)
		font.font_names = names
		font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_countdown_font = font
	return _countdown_font


## 头上要显示的文字（空 = 不画）：只有倒地且还有倒计时才显示。
func death_countdown_text() -> String:
	if unit == null or not unit.is_downed():
		return ""
	var turns: int = unit.death_countdown()
	return str(turns) if turns > 0 else ""


## 数字的画法（颜色/描边/字号/基线）：让「红字黑边 Cambria Math」变成可断言的数据。
func countdown_style() -> Dictionary:
	return {
		"color": COUNTDOWN_COLOR,
		"outline_color": COUNTDOWN_OUTLINE_COLOR,
		"outline_size": COUNTDOWN_OUTLINE_SIZE,
		"font_size": COUNTDOWN_FONT_SIZE,
		"baseline_y": COUNTDOWN_BASELINE_Y,
		"font_names": COUNTDOWN_FONT_NAMES,
	}


## 多目标技能：头顶蓝色→白色渐变顺序数字（1..N，由 BattleScene._sync_selection_numbers 根据 pending_targets 顺序写入）。
func selection_number() -> int:
	return _selection_number


func selection_number_text() -> String:
	return str(_selection_number) if _selection_number > 0 else ""


func selection_number_label() -> Label:
	if _selection_number_label != null and is_instance_valid(_selection_number_label):
		return _selection_number_label
	var label: Label = Label.new()
	label.name = "SelectionNumber"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = SELECTION_NUMBER_RECT.position
	label.size = SELECTION_NUMBER_RECT.size
	label.add_theme_font_override("font", countdown_font())
	label.add_theme_font_size_override("font_size", SELECTION_NUMBER_FONT_SIZE)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.material = TextStyleClass.make_gradient_material(SELECTION_NUMBER_COLOR_TOP, SELECTION_NUMBER_COLOR_BOTTOM)
	add_child(label)
	TextStyleClass.bind_line_height(label)
	label.visible = false
	_selection_number_label = label
	return label


## 唯一写入入口：0 隐藏；1..N 直接显示（用户确认无弹出动画、无描边）。
func set_selection_number(value: int) -> void:
	var number: int = maxi(0, value)
	_selection_number = number
	if number <= 0:
		if _selection_number_label != null and is_instance_valid(_selection_number_label):
			_selection_number_label.visible = false
		return
	var label: Label = selection_number_label()
	label.text = str(number)
	label.visible = true


## 样式契约（测试用）：字体/字号/渐变色/位置，与绘制实现同源。
func selection_number_style() -> Dictionary:
	return {
		"font_size": SELECTION_NUMBER_FONT_SIZE,
		"font_names": COUNTDOWN_FONT_NAMES,
		"color_top": SELECTION_NUMBER_COLOR_TOP,
		"color_bottom": SELECTION_NUMBER_COLOR_BOTTOM,
		"rect": SELECTION_NUMBER_RECT,
		"outline_size": 0,
	}


func _draw_death_countdown() -> void:
	var text: String = death_countdown_text()
	if text.is_empty():
		return
	var font: Font = countdown_font()
	if font == null:
		return
	var origin: Vector2 = Vector2(-COUNTDOWN_BOX_WIDTH * 0.5, COUNTDOWN_BASELINE_Y)
	# 先画黑描边再画红字：描边是**外扩**的，压在小人/水下都看得清
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
		COUNTDOWN_BOX_WIDTH, COUNTDOWN_FONT_SIZE, COUNTDOWN_OUTLINE_SIZE, COUNTDOWN_OUTLINE_COLOR)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
		COUNTDOWN_BOX_WIDTH, COUNTDOWN_FONT_SIZE, COUNTDOWN_COLOR)


## 是否落在相机可见范围内（留一格余量，避免边缘闪烁）。
## 只用于「要不要每帧重绘」这种纯表现决策，不参与任何规则判定。
func is_inside_camera_view(margin_px: float = 96.0) -> bool:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return true
	var visible_rect: Rect2 = viewport.get_visible_rect().grow(margin_px)
	var screen_pos: Vector2 = viewport.get_canvas_transform() * get_global_position()
	return visible_rect.has_point(screen_pos)


## 当前晃动偏移（像素，测试断言「真的在动」用）。
func icon_bob_offset() -> float:
	return sin(_icon_phase * STATUS_BOB_SPEED) * STATUS_BOB_AMPLITUDE


## 需要画在**本格右上角**的图标（阵亡的叉是打在身上的，不在其中）。
func floating_icon_paths() -> PackedStringArray:
	var out: PackedStringArray = []
	for path: String in status_icon_paths():
		if not path.ends_with(ICON_DEAD):
			out.append(path)
		if out.size() >= MAX_FLOATING_ICONS:
			break
	return out


## 第 index 个右上角图标在本格坐标系里的矩形（含晃动）。
## 单独抽出来是为了让「图标不许越出本格」变成**可断言**的事。
func status_icon_rect(index: int) -> Rect2:
	var count: int = maxi(1, floating_icon_paths().size())
	var step: float = STATUS_ICON_SIZE + STATUS_ICON_GAP
	var half: float = STATUS_ICON_SIZE * 0.5
	# 右对齐：最后一个图标贴右边，前面的往左排
	var last_center_x: float = STATUS_ICON_RIGHT - half
	var center: Vector2 = Vector2(
		last_center_x - float(count - 1 - index) * step,
		STATUS_ICON_CENTER_Y + icon_bob_offset())
	return Rect2(center - Vector2(half, half), Vector2(STATUS_ICON_SIZE, STATUS_ICON_SIZE))


## ---- UI-19：当前该显示哪些状态指示器 ----
## 返回**素材路径**（不是纹理）：让「该显示什么」变成可断言的纯数据，
## `_draw` 再去取纹理，取不到就画自绘兜底符号。
## 顺序固定「阵亡 → 倒地 → 撤离 → 眩晕」，保证同时出现多个时画面稳定。
func status_icon_paths() -> PackedStringArray:
	var out: PackedStringArray = []
	if unit == null:
		return out
	if unit.is_dead():
		out.append(status_icon_path(ICON_DEAD))
	if unit.is_downed():
		out.append(status_icon_path(ICON_DOWNED))
	if unit.is_retreating():
		out.append(status_icon_path(ICON_FLEEING))
	if is_stunned():
		out.append(status_icon_path(ICON_STUN))
	return out


## 状态图标路径经 BattleStyle 统一解析（不在词表里的文件返回空串）。
static func status_icon_path(icon_file: String) -> String:
	return BattleStyleClass.status_icon_path(icon_file)


## 是否处于眩晕（由 Hediff 推导，禁止另立布尔状态）。
func is_stunned() -> bool:
	return unit != null and unit.has_hediff(STUN_HEDIFF_ID)


## 取图标纹理（带缓存）。素材不存在时返回 null，调用方画兜底符号。
func icon_texture(path: String) -> Texture2D:
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	_icon_cache[path] = texture
	return texture


## 剧本演出表现开关（唯一写入者是 StoryActionPort.stage_walk；别的脚本不直接调用）。
func set_stage_pose(enabled: bool) -> void:
	if _staging_pose == enabled:
		return
	_staging_pose = enabled
	if enabled and _hp_bar != null:
		_hp_bar.visible = false
	queue_redraw()


func is_staging_pose() -> bool:
	return _staging_pose


## 某层当前朝向的素材路径（测试/诊断用；没有分层小人返回空串）。
func pawn_layer_path(layer: String) -> String:
	return _pawn.layer_path(layer) if _pawn != null else ""


## 现在会不会画成「尸体」（压暗躯体+叉）：dead 且数据不是 death_visual="stand" 且未开演出站立姿态。
func draws_corpse() -> bool:
	return unit != null and unit.is_dead() and not _staging_pose and unit.death_visual() != "stand"


## 指定演出朝向并锁定（走位时不自动转向）；direction = south/north/east/west。
func set_stage_facing(direction: String, lock: bool = true) -> void:
	_lock_facing = lock
	if _pawn != null:
		var before: String = _pawn.facing() + ("|w" if _pawn.is_mirrored() else "|e")
		_pawn.set_facing(direction)
		var after: String = _pawn.facing() + ("|w" if _pawn.is_mirrored() else "|e")
		if before != after:
			queue_redraw()


func is_facing_locked() -> bool:
	return _lock_facing


func set_stage_walking(value: bool) -> void:
	_stage_walking = value


func is_stage_walking() -> bool:
	return _stage_walking


## 是否正在播走位补间。
func is_moving() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


## 等当前这段走位补间播完（没有在播就立即返回）。
func await_move() -> void:
	if is_moving():
		await _tween.finished


## 停掉在飞的走位补间（不改位置，只终结补间）。抱人/放下时用：
## 这两件事会夺走「位置归谁」的所有权，残留补间会造成位置被拖回去。
func stop_motion() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_target = position


## 直接落位（初始化 / 瞬移），无动画。
func snap_to(target: Vector2) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_target = target
	position = target


## 小人绘制用 tint（可断言）：不可被攻击（幽灵隐现）= 半透明虚化；其余与旧绘制完全一致。
func pawn_tint() -> Color:
	if unit == null:
		return Color(1, 1, 1, 1)
	if unit.is_untargetable():
		return Color(1, 1, 1, 0.5)
	if unit.is_downed():
		return Color(0.72, 0.64, 0.64, 0.85)
	if unit.is_retreating():
		return Color(1, 1, 1, 0.45)
	return Color(1, 1, 1, 1)


func _draw() -> void:
	if unit == null:
		return
	if _carried_by != null:
		# 被抱着：只画人，不画血条/名字/状态图标
		_draw_carried_body()
		return
	if unit.is_dead() and (_staging_pose or unit.death_visual() == "stand"):
		# 用户 2026-12-30 第 2 轮 bug 9：数据 death_visual="stand"（元帅）—— 不显示尸体/叉/血条；
		# 小人保持站立外观，由剧本 stage_walk 走位并 remove_unit 消失。
		if _hp_bar != null:
			_hp_bar.visible = false
		if _has_pawn():
			_pawn.draw_into(self, Color(1.0, 1.0, 1.0, 1.0))
		else:
			draw_circle(Vector2.ZERO, RADIUS, side_color)
			draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 24, side_color.lightened(0.45), 2.0)
		return
	if unit.is_dead():
		# 阵亡：先画一个**暗掉的躯体**，再把叉**直接打在身上**（RimWorld 口径，用户 2026-11-23 要求）。
		# 早先是「旁边一个黑底徽章」，看起来像给别的单位挂了个牌子。
		# 血条是**子节点**（HpBarView），早退前必须显式藏掉，否则会停在死前那一帧的 8/8
		# （用户 2026-12-05 真机截图：活人身上盖着红叉 + 满血条）。
		if _hp_bar != null:
			_hp_bar.visible = false
		if _has_pawn():
			_pawn.draw_into(self, Color(1.0, 1.0, 1.0, 0.45))   # 尸体：整体压暗
		else:
			var corpse: Color = Color(side_color.r, side_color.g, side_color.b, 0.35)
			draw_circle(Vector2.ZERO, RADIUS, corpse)
			draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 24, Color(0.45, 0.30, 0.30, 0.7), 2.0)
		_draw_body_cross()
		_draw_floating_icons()
		return

	# 监视蓝圈必须**先画**：让小人站在圈上，而不是在身体外面套一个环
	if unit.is_on_overwatch():
		_draw_overwatch_ring()

	if _has_pawn():
		_pawn.draw_into(self, pawn_tint())
	else:
		var body: Color = side_color
		if unit.is_untargetable():
			body = Color(side_color.r, side_color.g, side_color.b, 0.5)   # 幽灵隐现：虚化
		elif unit.is_downed():
			body = Color(0.45, 0.35, 0.35, 0.9)      # 倒地：灰暗
		elif unit.is_retreating():
			body = Color(0.4, 0.4, 0.45, 0.6)
		draw_circle(Vector2.ZERO, RADIUS, body)
		draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 24, body.lightened(0.45), 2.0)

	# Hediff 覆盖贴图（如【被困网中】的摊开的网）：数据来自 HediffDefinition.overlay_texture
	_draw_hediff_overlays()

	if unit.is_downed() or unit.is_retreating():
		# 倒地/撤离不显示血条：子节点不会因为父节点 _draw 提前 return 而自动隐藏
		if _hp_bar != null:
			_hp_bar.visible = false
		_draw_floating_icons()
		# 倒地单位头上显示「还有几个回合死」（红色黑边 Cambria Math）
		if unit.is_downed():
			_draw_death_countdown()
		return

	# BOSS：血条固定在屏幕上方（BossHealthBars），棋盘头顶不重复画血条/数字。
	if uses_screen_boss_bar():
		if _hp_bar != null:
			_hp_bar.visible = false
		_draw_floating_icons()
		return

	# 血条（贴图框 + 渐变流光 + 护盾 + 护甲徽章）
	var bar_y: float = _bar_offset_y()
	var font: Font = ThemeDB.fallback_font
	_draw_hp_bar(bar_y, font)
	_hp_shine_phase = fmod(_hp_shine_phase + get_process_delta_time() * HP_SHINE_SPEED, 1.0)

	_draw_floating_icons()


## 档位取图：玩家和普通敌人用同一张白条，精英/铭记/BOSS 用各自贴图。
func _hp_frame_texture() -> Texture2D:
	return BattleStyleClass.hp_bar_frame(_hp_frame_key())


## 血量比例对应的颜色：我方绿、敌方红；残血偏橙（保留原来的可读性口径）。
func _hp_fill_color() -> Color:
	var base: Color = HP_COLOR_OWN if unit.side == UnitState.Side.PLAYER else HP_COLOR_FOE
	var max_hp: int = unit.get_max_hp()
	var ratio: float = 1.0 if max_hp <= 0 else clampf(float(unit.get_hp()) / float(max_hp), 0.0, 1.0)
	if ratio <= 0.3:
		return base.lerp(HP_COLOR_LOW, 0.65)
	return base


## 血条布局（纯函数，测试直接断言）：血量/护盾在条内怎么分、护甲多少、用哪档贴图。
## 口径（用户 2026-12-05）：护盾与血条**共享同一段宽度**，护盾接在血条右侧；
## 护盾超过剩余宽度时按 hp:(hp+shield) 的比例压缩，保证护盾永远看得见。
func hp_bar_layout() -> Dictionary:
	if unit == null:
		return {}
	var max_hp: int = unit.get_max_hp()
	var fractions: Dictionary = hp_bar_fractions(unit)
	return {
		"frame": _hp_frame_key(),
		"hp_frac": float(fractions.get("hp_frac", 0.0)),
		"shield_frac": float(fractions.get("shield_frac", 0.0)),
		"armor": int(unit.attributes.get_final(AttributeSet.ARMOR)),
		"max_hp": max_hp,
		"bar_width": hp_bar_width(),
		"screen_boss_bar": uses_screen_boss_bar(),
		"visible_on_map": not uses_screen_boss_bar(),
	}


## 血条内部分数（与 BOSS 顶栏共用，唯一比例来源）：护盾与血条共享同一段宽度；
## 护盾超过血量上限时按 hp+shield 压缩，保证护盾永远看得见。
static func hp_bar_fractions(p_unit: UnitState) -> Dictionary:
	if p_unit == null:
		return {"hp_frac": 0.0, "shield_frac": 0.0}
	var max_hp: int = p_unit.get_max_hp()
	var hp: float = float(maxi(0, p_unit.get_hp()))
	var shield: float = maxf(0.0, p_unit.get_shield())
	var denom: float = float(maxi(1, max_hp))
	if hp + shield > denom:
		denom = hp + shield
	return {
		"hp_frac": clampf(hp / denom, 0.0, 1.0),
		"shield_frac": clampf(shield / denom, 0.0, 1.0),
	}


## 血条视觉宽度：Inscribed 比 Normal/Elite 更长（用户 2026-12-21）；BOSS 走屏幕顶栏。
func hp_bar_width() -> float:
	if unit != null and unit.side == UnitState.Side.ENEMY and str(unit.rank) == "Inscribed":
		return INSCRIBED_BAR_WIDTH
	return HP_BAR_WIDTH


## BOSS 级敌人的血条固定显示在屏幕上方（不画在棋盘头顶）。
func uses_screen_boss_bar() -> bool:
	return unit != null and unit.side == UnitState.Side.ENEMY and str(unit.rank) == BOSS_RANK


## 用哪一档贴图（Normal / Elite / Inscribed / BOSS）。
func _hp_frame_key() -> String:
	if unit == null:
		return "Normal"
	if unit.side == UnitState.Side.ENEMY:
		var rank: String = str(unit.rank)
		if not BattleStyleClass.hp_bar_frame_key(rank).is_empty():
			return rank
	return "Normal"


## 血条：交给 HpBarView（GPU shader）画条纹/流动；这里只装配 + 喂进度 + 画外置护甲。
func _draw_hp_bar(bar_y: float, font: Font) -> void:
	if unit == null or uses_screen_boss_bar():
		return
	var tex: Texture2D = _hp_frame_texture()
	if tex == null:
		return
	var is_enemy: bool = unit.side == UnitState.Side.ENEMY
	var bar_h: float = HP_BAR_HEIGHT
	var bar_w: float = hp_bar_width()
	var key: String = "%s|%d|%.1f" % [_hp_frame_key(), 1 if is_enemy else 0, bar_w]
	if _hp_bar == null or _hp_bar_key != key:
		if _hp_bar != null:
			_hp_bar.queue_free()
		_hp_bar = HpBarViewClass.new()
		_hp_bar.name = "HpBar"
		add_child(_hp_bar)
		_hp_bar.setup(tex, is_enemy, Vector2(bar_w, bar_h), HP_FRAME_PX)
		_hp_bar_key = key
	_hp_bar.visible = true
	# 血条节点以「条的中心」为原点：bar_y 是条的顶边
	_hp_bar.position = Vector2(0.0, bar_y + bar_h * 0.5)
	var layout: Dictionary = hp_bar_layout()
	_hp_bar.set_progress(float(layout.get("hp_frac", 0.0)), float(layout.get("shield_frac", 0.0)))
	# 外置护甲：框外右侧
	var armor: int = int(layout.get("armor", 0))
	if armor > 0:
		var center: Vector2 = Vector2(
			bar_w * 0.5 + ARMOR_ICON_GAP + ARMOR_ICON_SIZE * ARMOR_ICON_VISIBLE * 0.5,
			bar_y + bar_h * 0.5)
		_draw_armor_icon(center, armor)
	# 敌人意图图标（血条外侧左端）与展开三角按钮（外侧右端）
	if intent_icon != &"":
		_draw_intent_icon(bar_y, bar_h)
	if has_intent_button():
		_draw_intent_button(bar_y, bar_h, bar_w, armor)
	# 血量数字（红 HP + 银灰护盾，整体居中）
	_draw_hp_text(font, bar_y, bar_h)


## 血条旁数字：HP 红色、护盾银灰色，整组居中；破盾后只剩 HP，自动回正。
func _draw_hp_text(font: Font, bar_y: float, bar_h: float) -> void:
	if font == null:
		return
	var parts: Array[Dictionary] = HpTextLayoutClass.parts_for(unit)
	var layout: Dictionary = HpTextLayoutClass.layout_for(
		parts, font, HpTextLayoutClass.DEFAULT_FONT_SIZE, HpTextLayoutClass.DEFAULT_GAP)
	var text_y: float = bar_y - 5.0 if _has_pawn() else bar_y + bar_h + 11.0
	for entry: Dictionary in (layout.get("entries", []) as Array):
		draw_string(font, Vector2(float(entry.get("x", 0.0)), text_y),
			str(entry.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, -1,
			HpTextLayoutClass.DEFAULT_FONT_SIZE,
			entry.get("color", HpTextLayoutClass.HP_TEXT_COLOR))


## 图标贴图按**原比例**塞进正方形槽位（四张图尺寸都不同：85×67 / 70×70 / 38×53 / 128×128，
## 直接拉伸会把小人图压扁、把问号拉长）。
func intent_icon_fit(tex_size: Vector2, bar_y: float, bar_h: float = HP_BAR_HEIGHT,
		bar_w: float = HP_BAR_WIDTH) -> Rect2:
	var box: Rect2 = intent_icon_rect(bar_y, bar_h, bar_w)
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return box
	var fit: float = minf(box.size.x / tex_size.x, box.size.y / tex_size.y)
	var scaled: Vector2 = tex_size * fit
	return Rect2(box.get_center() - scaled * 0.5, scaled)


## 图标**没有底板**（用户 2026-12-06）：完全透明底 + 边缘一圈暗色阴影。
## 做法：同一张图在 8 个方向各偏移一点画成暗色（重叠部分会被最后那层白色盖住，
## 于是只在边缘留下 1px 左右的阴影环），最后画白色本体。
func _draw_intent_icon(bar_y: float, bar_h: float) -> void:
	var tex: Texture2D = _intent_tex
	if tex == null:
		return
	var rect: Rect2 = intent_icon_fit(tex.get_size(), bar_y, bar_h, hp_bar_width())
	var shade: Color = Color(0.02, 0.02, 0.03, 0.92)
	for offset: Vector2 in intent_icon_shadow_offsets():
		draw_texture_rect(tex, Rect2(rect.position + offset, rect.size), false, shade)
	draw_texture_rect(tex, rect, false, Color(1.0, 1.0, 1.0, 0.98))


## 白色黑边的尖三角：向右 = 收起（默认），向左 = 已展开。
func _draw_intent_button(bar_y: float, bar_h: float, bar_w: float, armor: int) -> void:
	var rect: Rect2 = intent_button_rect(bar_y, bar_h, bar_w, armor)
	var center: Vector2 = rect.get_center()
	var half_w: float = rect.size.x * 0.34
	var half_h: float = rect.size.y * 0.38
	var pts: PackedVector2Array
	if intent_panel_open:
		pts = PackedVector2Array([center + Vector2(half_w, -half_h), center + Vector2(-half_w, 0.0), center + Vector2(half_w, half_h)])
	else:
		pts = PackedVector2Array([center + Vector2(-half_w, -half_h), center + Vector2(half_w, 0.0), center + Vector2(-half_w, half_h)])
	# 暗色投影 + 白色填充 + 黑描边（与左侧意图图标的白色黑边同一视觉口径）
	var shadow_pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		shadow_pts.append(p + Vector2(0.8, 0.9))
	draw_colored_polygon(shadow_pts, Color(0.02, 0.02, 0.03, 0.55))
	draw_colored_polygon(pts, INTENT_BUTTON_FILL)
	var outline: PackedVector2Array = PackedVector2Array([pts[0], pts[1], pts[2], pts[0]])
	draw_polyline(outline, INTENT_BUTTON_OUTLINE, 1.8, true)


## 边缘阴影的偏移（纯函数，测试直接断言）：8 个方向、半径 ~1.1px 的一圈。
static func intent_icon_shadow_offsets() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for index: int in 8:
		var angle: float = TAU * float(index) / 8.0
		out.append(Vector2(cos(angle), sin(angle)) * INTENT_ICON_SHADOW_RADIUS)
	return out


## 外置护甲：armor.png 图标 + 白/浅灰/深灰三色条纹 layer（静态，不流动）
## + 金色数字（Cambria Math，暗金描边）。
func _draw_armor_icon(center: Vector2, armor: int) -> void:
	var icon: Texture2D = _armor_icon_texture()
	if icon == null:
		return
	var s: float = ARMOR_ICON_SIZE
	var rect: Rect2 = Rect2(center - Vector2(s, s) * 0.5, Vector2(s, s))
	draw_texture_rect(icon, rect, false, Color(0.90, 0.92, 0.96, 1.0))
	var layer: Texture2D = _armor_striped_texture()
	if layer != null:
		draw_texture_rect(layer, rect, false)
	var font: Font = _armor_number_font()
	if font == null:
		return
	# 数字**居中**在盾图标里（用户口径：放正中，别溢出图标四周即可）。
	# 图标 20、字号 9：一位数约 4.7×6.3，四周都留得住余地。
	var text: String = str(armor)
	var font_size: int = 9
	var size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var pos: Vector2 = center + Vector2(-size.x * 0.5, (ascent - descent) * 0.5)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3,
		ARMOR_TEXT_OUTLINE)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ARMOR_TEXT_COLOR)


static func _armor_icon_texture() -> Texture2D:
	if _armor_tex == null:
		_armor_tex = BattleStyleClass.armor_icon()
	return _armor_tex


## 把 armor.png 的 alpha 与「白/浅灰/深灰」斜向渐变条纹相乘，得到一张静态 layer。
## 用户口径：护甲只加 layer，不需要流动特效。
static func _armor_striped_texture() -> Texture2D:
	if _armor_striped != null:
		return _armor_striped
	var icon: Texture2D = _armor_icon_texture()
	if icon == null:
		return null
	var img: Image = icon.get_image()
	if img == null:
		return null
	img.convert(Image.FORMAT_RGBA8)
	for y: int in img.get_height():
		for x: int in img.get_width():
			var alpha: float = img.get_pixel(x, y).a
			if alpha <= 0.001:
				continue
			var coord: float = (float(x) + float(y)) / ARMOR_STRIPE_PERIOD
			var k: float = 0.5 + 0.5 * sin(coord * TAU)
			var color: Color = ARMOR_COLORS[2].lerp(ARMOR_COLORS[1], k * 2.0) \
				if k <= 0.5 else ARMOR_COLORS[1].lerp(ARMOR_COLORS[0], (k - 0.5) * 2.0)
			color.a = alpha
			img.set_pixel(x, y, color)
	_armor_striped = ImageTexture.create_from_image(img)
	return _armor_striped


static func _armor_number_font() -> Font:
	if _armor_font == null and ResourceLoader.exists(ARMOR_FONT_PATH):
		_armor_font = load(ARMOR_FONT_PATH) as Font
	return _armor_font


## 脚底蓝圈：压扁的椭圆环，画在身体之前（= 站在圈里）。
## Hediff 覆盖表现（数据驱动，持续到 hediff 解除）：
##   · overlay_style == "spider_web" → 简笔画蜘蛛网（纯矢量几何，白线 + 暗描边，覆盖目标身上）
##   · 否则 overlay_texture → 预加载的贴图（_hediff_tex_cache，_draw 里绝不 load）
func _draw_hediff_overlays() -> void:
	if unit == null:
		return
	for overlay: Dictionary in unit.hediff_overlays():
		var style: String = str(overlay.get("style", ""))
		var scale: float = float(overlay.get("scale", 1.0))
		var side_len: float = RADIUS * 2.6 * scale
		if style == "spider_web":
			_draw_spider_web(side_len)
			continue
		var path: String = str(overlay.get("texture", ""))
		if path.is_empty():
			continue
		var texture: Texture2D = _hediff_tex_cache.get(path, null) as Texture2D
		if texture == null:
			continue
		# 按贴图原始宽高比缩放进「side_len × side_len」方框（不拉伸变形）
		var tex_size: Vector2 = Vector2(float(texture.get_width()), float(texture.get_height()))
		if tex_size.x <= 0.0 or tex_size.y <= 0.0:
			continue
		var fit: float = side_len / maxf(tex_size.x, tex_size.y)
		var size: Vector2 = tex_size * fit
		draw_texture_rect(texture, Rect2(-size * 0.5, size), false)


## 简笔画蜘蛛网（【被困网中】的持续覆盖层）：8 根辐射丝 + 3 圈带下垂的环丝。
## 直接几何绘制、不依赖贴图：随 hediff 存在而显示、解除即消失；暗色描边 + 亮白线，覆盖在小人身上。
func _draw_spider_web(side_len: float) -> void:
	var center: Vector2 = Vector2(0.0, -2.0)
	var radius: float = clampf(side_len * 0.5, 9.0, 26.0)
	const SPOKES: int = 8
	const RAY_JITTER: Array[float] = [1.0, 0.94, 1.02, 0.91, 1.0, 0.95, 1.03, 0.9]
	const RING_SCALES: Array[float] = [0.36, 0.63, 0.9]
	var line_color: Color = Color(0.93, 0.96, 1.0, 0.95)
	var edge_color: Color = Color(0.04, 0.05, 0.07, 0.86)
	var base_angle: float = -PI * 0.5 + 0.12
	var tips: Array[Vector2] = []
	for i: int in SPOKES:
		var ang: float = base_angle + TAU * float(i) / float(SPOKES)
		tips.append(center + Vector2(cos(ang), sin(ang) * 0.94) * radius * RAY_JITTER[i])
	for pass_index: int in 2:
		var col: Color = edge_color if pass_index == 0 else line_color
		var width: float = 2.6 if pass_index == 0 else 1.3
		for tip: Vector2 in tips:
			draw_line(center, tip, col, width, true)
	for k: float in RING_SCALES:
		var ring: Array[Vector2] = []
		for i: int in SPOKES:
			ring.append(center.lerp(tips[i], k))
		for pass_index: int in 2:
			var col: Color = edge_color if pass_index == 0 else line_color
			var width: float = 2.2 if pass_index == 0 else 1.1
			for i: int in SPOKES:
				var a: Vector2 = ring[i]
				var b: Vector2 = ring[(i + 1) % SPOKES]
				# 环丝边中点向中心收一点：简笔画蜘蛛网的下垂弧
				var sag: Vector2 = ((a + b) * 0.5).lerp(center, 0.16)
				draw_polyline(PackedVector2Array([a, sag, b]), col, width, true)


func _draw_overwatch_ring() -> void:
	var foot_y: float = 6.0
	if _has_pawn():
		foot_y = _pawn.content_rect().end.y - 1.0
	draw_set_transform(Vector2(0.0, foot_y), 0.0, Vector2(1.0, OVERWATCH_RING_FLATTEN))
	draw_arc(Vector2.ZERO, OVERWATCH_RING_RADIUS, 0.0, TAU, 32, OVERWATCH_RING_COLOR, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 有没有可用的分层小人（没有就全部走自绘圆点那条路）。
func _has_pawn() -> bool:
	return _pawn != null and _pawn.has_sprite()


## 分层小人（UI-17）。没有小人时返回 null，由调用方退回圆点。
func pawn_sprite() -> PawnSprite:
	return _pawn if _has_pawn() else null


## 血条的高度：小人比圆点高得多，血条要挂到**头顶上方**，不能糊在胸口。
func _bar_offset_y() -> float:
	if _has_pawn():
		return _pawn.content_rect().position.y - 6.0
	return -BAR_OFFSET


## 阵亡叉：**直接打在身上**（居中，尺寸随半径），不带底片。
## 素材在就用素材，素材缺失才自绘 —— 两条路径都画在同一个位置。
func _draw_body_cross() -> void:
	# 叉要打在**身体中段**：有分层小人时身体在格中心上方（脚在 +6），画在原点会落到脚底；
	# 而且素材本身偏深色，纯红叉压上去看不清 —— 先描一层深色再盖红。
	var center: Vector2 = Vector2.ZERO
	var size: float = RADIUS * DEAD_CROSS_SCALE
	if _has_pawn():
		var body_rect: Rect2 = _pawn.content_rect()
		center = body_rect.get_center()
		size = body_rect.size.y * 0.5
	var texture: Texture2D = _icon_cache.get(status_icon_path(ICON_DEAD), null) as Texture2D
	if texture != null:
		var rect: Rect2 = Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size))
		draw_texture_rect(texture, rect.grow(1.0), false, Color(0.05, 0.05, 0.07, 0.85))
		draw_texture_rect(texture, rect, false)
		return
	var d: float = size * 0.35
	var c: Vector2 = center
	draw_line(c + Vector2(-d, -d), c + Vector2(d, d), Color(0.05, 0.05, 0.07, 0.9), 4.0)
	draw_line(c + Vector2(-d, d), c + Vector2(d, -d), Color(0.05, 0.05, 0.07, 0.9), 4.0)
	draw_line(c + Vector2(-d, -d), c + Vector2(d, d), Color(0.92, 0.32, 0.28, 0.98), 2.5)
	draw_line(c + Vector2(-d, d), c + Vector2(d, -d), Color(0.92, 0.32, 0.28, 0.98), 2.5)


## UI-19：其余状态图标画在**本格右上角**，并上下轻浮（RimWorld 口径）。
## 不垫黑底（用户 2026-11-23 明确要求）；位置统一由 `status_icon_rect()` 给，
## 这样「不许越出本格」是可断言的事，不用靠肉眼看。
func _draw_floating_icons() -> void:
	var paths: PackedStringArray = floating_icon_paths()
	if paths.is_empty():
		return
	for index: int in paths.size():
		var path: String = paths[index]
		var rect: Rect2 = status_icon_rect(index)
		var texture: Texture2D = _icon_cache.get(path, null) as Texture2D
		if texture != null:
			draw_texture_rect(texture, rect, false)
		else:
			_draw_floating_fallback(path, rect)


## 素材缺失时的兜底符号（同一个位置，**不画底框**）。
func _draw_floating_fallback(path: String, rect: Rect2) -> void:
	var color: Color = Color(0.95, 0.85, 0.42, 0.95)   # 倒地：黄叹号
	var mark: String = "!"
	if path.ends_with(ICON_FLEEING):
		color = Color(0.80, 0.28, 0.24, 0.95)
	elif path.ends_with(ICON_STUN):
		color = Color(0.80, 0.80, 0.86, 0.95)
		mark = "*"
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var text_size: Vector2 = font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	draw_string(font,
		Vector2(rect.position.x + (rect.size.x - text_size.x) * 0.5,
			rect.position.y + rect.size.y * 0.5 + 5.0),
		mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)


## 血条旁显示的文字（同时供测试断言 —— 让「画面有没有更新」变成可验证的）。
## 有护盾时为「HP HP上限 护盾 护盾上限」（例如 "9/9 3/3"）；破盾后回正为 "9/9"。
func hp_text() -> String:
	if unit == null:
		return ""
	return HpTextLayoutClass.text_for(unit)


## 分段（text/color）：HP 红、护盾银灰；有护盾时两段，破盾后只有 HP 一段。
func hp_text_parts() -> Array[Dictionary]:
	if unit == null:
		return []
	return HpTextLayoutClass.parts_for(unit)


## 分段居中排版（纯函数，测试直接断言）：总宽度/起点/每段 x。
func hp_text_layout(font: Font, font_size: int = HpTextLayoutClass.DEFAULT_FONT_SIZE) -> Dictionary:
	if unit == null:
		return {}
	return HpTextLayoutClass.layout_for(hp_text_parts(), font, font_size, HpTextLayoutClass.DEFAULT_GAP)