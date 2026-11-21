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


func _ready() -> void:
	add_theme_constant_override("separation", SEPARATION)
	alignment = BoxContainer.ALIGNMENT_CENTER
	if _slots.is_empty():
		build()


## 按目录建按钮（重复调用是幂等的）。
func build() -> void:
	for child: Node in get_children():
		child.queue_free()
	_slots.clear()
	for entry: SkillCatalog.Entry in SkillCatalog.entries():
		var slot: SkillSlot = SkillSlot.new()
		slot.name = "Skill_%s" % entry.id
		slot.configure(entry)
		slot.skill_pressed.connect(_on_slot_pressed)
		add_child(slot)
		_slots[entry.id] = slot


## 按「当前行动单位 + 它的武器」刷新整排按钮。
func refresh(unit: UnitState, main_weapon: WeaponState, side_weapon: WeaponState) -> void:
	for id: StringName in _slots:
		var slot: SkillSlot = _slots[id]
		var state: Dictionary = SkillCatalog.availability(id, unit, main_weapon, side_weapon)
		slot.set_availability(state["visible"], state["enabled"], state["reason"])


func slot_of(id: StringName) -> SkillSlot:
	return _slots.get(id, null)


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
