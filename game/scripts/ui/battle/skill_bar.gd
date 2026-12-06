class_name SkillBar
extends HBoxContainer
## 表现层：底部技能栏（UI-07）。
##
## 只做两件事：按 `SkillCatalog` 摆出一排按钮、按当前局面刷新它们的可用性。
## **不认识任何战斗规则**：能不能点由 `SkillCatalog.availability()` 判定，
## 点下去之后干什么由场景接 `skill_pressed` 信号决定。

signal skill_pressed(id: StringName)

const SEPARATION: int = 6

var _slots: Dictionary = {}   # StringName -> SkillSlot
## 当前这一排里「由装备授予」的技能 id（顺序稳定，用来判断要不要重建）
var _granted_ids: Array[StringName] = []
## 当前「已瞄准」的技能 id（空 = 没有）。唯一写入者是 set_armed；rebuild 后必须恢复。
var _armed_id: StringName = &""
## 当前是否已锁定目标（只有 armed 的槽位有意义）
var _armed_locked: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", SEPARATION)
	alignment = BoxContainer.ALIGNMENT_CENTER
	if _slots.is_empty():
		build()


## 按目录建按钮（重复调用是幂等的）。
## `granted` = 该单位**由装备授予**的技能（T-108），接在通用技能后面。
func build(granted: Array[SkillCatalog.Entry] = []) -> void:
	# **只清自己建的技能槽**：悔棋按钮是 BattleHud 挂在这一排末尾的外部控件，
	# 它不属于技能目录。这里曾经 `get_children()` 全清，导致切换单位重建一次技能栏，
	# 悔棋按钮就消失了（用户 2026-11-24 报「我悔棋按钮没了」）。
	for child: Node in get_children():
		if child is SkillSlot:
			child.queue_free()
	_slots.clear()
	_granted_ids.clear()
	var entries: Array[SkillCatalog.Entry] = SkillCatalog.entries()
	for entry: SkillCatalog.Entry in granted:
		entries.append(entry)
		_granted_ids.append(entry.id)
	for entry: SkillCatalog.Entry in entries:
		var slot: SkillSlot = SkillSlot.new()
		slot.name = "Skill_%s" % entry.id
		slot.configure(entry)
		slot.skill_pressed.connect(_on_slot_pressed)
		add_child(slot)
		_slots[entry.id] = slot
	# 外部挂件（悔棋按钮）保持在最右端：新槽位插在它前面
	for child: Node in get_children():
		if not (child is SkillSlot) and not child.is_queued_for_deletion():
			move_child(child, -1)
	# 重建会丢掉「已瞄准」标记：按记住的 id 立刻恢复
	_apply_armed()


## 按「当前行动单位 + 它的武器 + 它被授予的技能」刷新整排按钮。
## 授予集合变了就重建（不同角色装备不同）；次数变化不用重建，可用性每次现算。
func refresh(
	unit: UnitState,
	main_weapon: WeaponState,
	side_weapon: WeaponState,
	granted: Array[SkillCatalog.Entry] = [],
	allies: Array = [],
	door_adjacent: bool = false,
	door_open: bool = false
) -> void:
	var wanted: Array[StringName] = []
	for entry: SkillCatalog.Entry in granted:
		wanted.append(entry.id)
	if wanted != _granted_ids:
		build(granted)
	for id: StringName in _slots:
		var slot: SkillSlot = _slots[id]
		var state: Dictionary = SkillCatalog.availability_of(
			slot.entry, unit, main_weapon, side_weapon, allies, door_adjacent, door_open)
		slot.set_availability(state["visible"], state["enabled"], state["reason"])


## 设置「已瞄准」的技能（同一时刻最多一个）。空 id = 全部取消。
## 唯一写入者：BattleHud.set_armed_skill → 这里；技能栏自己不再判规则。
func set_armed(id: StringName) -> void:
	_armed_id = id
	if id == &"":
		_armed_locked = false
	_apply_armed()


## 锁定态（第一个敌人已经点过）：只作用于当前 armed 的槽位。
func set_lock_state(locked: bool) -> void:
	_armed_locked = locked
	_apply_armed()


## 当前已瞄准的技能 id（测试/诊断用）。
func armed_id() -> StringName:
	return _armed_id


func _apply_armed() -> void:
	for id: StringName in _slots:
		var slot: SkillSlot = _slots[id]
		slot.set_armed(id == _armed_id)
		slot.set_locked(id == _armed_id and _armed_locked)


func slot_of(id: StringName) -> SkillSlot:
	return _slots.get(id, null)


## 这一排里某个技能 id 对应的条目（通用或授予都可能；没有则 null）。
func entry_of(id: StringName) -> SkillCatalog.Entry:
	var slot: SkillSlot = _slots.get(id, null)
	if slot == null:
		return null
	return slot.entry


## 当前可见且可用的技能 id（调试/断言用）。
func available_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _slots:
		var slot: SkillSlot = _slots[id]
		if slot.visible and slot.is_available():
			out.append(id)
	return out


func _on_slot_pressed(id: StringName) -> void:
	skill_pressed.emit(id)
