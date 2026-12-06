class_name SavesResultRow
extends RefCounted
## 存档搜索结果的一行（纯建 UI，不读存档、不改状态）。
##
## 抽出来的原因：saves_page 要同时管「槽位网格 / 搜索 / 改名 / 删除」，行构造是纯表现细节，
## 留在页面里会把页面顶到 300 行以上（AGENTS §8.6）。这里只吃一行摘要 + 3 个回调。

const ROW_HEIGHT: float = 40.0


## 构造一行：[继续(含名字/时间/章节)] [新存档名输入框] [改名] [删除]
static func build(
	row: Dictionary,
	slot: int,
	level_title: String,
	on_resume: Callable,
	on_rename: Callable,
	on_delete: Callable
) -> HBoxContainer:
	var wrapper: HBoxContainer = HBoxContainer.new()
	wrapper.name = "Result%02d" % slot
	wrapper.set_meta("slot", slot)
	wrapper.add_theme_constant_override("separation", 8)
	var custom: String = str(row.get("name", ""))
	var stamp: String = str(row.get("updated_at", ""))
	var chapter: String = str(row.get("chapter", ""))
	var resume: Button = Button.new()
	resume.name = "Resume"
	resume.custom_minimum_size = Vector2(460.0, ROW_HEIGHT)
	resume.text = "存档 %02d  %s\n%s%s" % [slot,
		custom if not custom.is_empty() else level_title,
		stamp, ("  " + chapter) if not chapter.is_empty() else ""]
	resume.pressed.connect(func() -> void: on_resume.call(slot))
	wrapper.add_child(resume)
	var name_edit: LineEdit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.custom_minimum_size = Vector2(240.0, ROW_HEIGHT)
	name_edit.max_length = 24
	name_edit.placeholder_text = "新存档名"
	name_edit.text = custom
	wrapper.add_child(name_edit)
	var rename_button: Button = Button.new()
	rename_button.name = "Rename"
	rename_button.text = "改名"
	rename_button.custom_minimum_size = Vector2(86.0, ROW_HEIGHT)
	rename_button.pressed.connect(func() -> void: on_rename.call(slot, name_edit.text))
	wrapper.add_child(rename_button)
	var delete_button: Button = Button.new()
	delete_button.name = "Delete"
	delete_button.text = "删除"
	delete_button.custom_minimum_size = Vector2(86.0, ROW_HEIGHT)
	delete_button.pressed.connect(func() -> void: on_delete.call(slot))
	wrapper.add_child(delete_button)
	return wrapper
