extends RefCounted
## 表现层共用：血条旁「血量 + 护盾」数字分段与居中排版（唯一来源）。
## 口径（用户 2026-12-21）：有护盾时显示 `血量（红色） 护盾（银灰色）`，整体居中；
## 护盾归零后只剩血量数字，自动回正居中；BOSS 顶栏 / 普通单位头顶 / HUD 双条共用本格式化。

const HP_TEXT_COLOR: Color = Color(0.95, 0.30, 0.26, 0.98)
const SHIELD_TEXT_COLOR: Color = Color(0.78, 0.80, 0.85, 1.0)
const DEFAULT_FONT_SIZE: int = 10
const DEFAULT_GAP: float = 4.0


## 数字显示：整数直接写整数；不足整数的护盾（伤害计算可能带小数）保留 1 位小数。
static func format_number(value: float) -> String:
	var rounded: float = roundf(value)
	if absf(value - rounded) <= 0.05:
		return "%d" % int(rounded)
	return "%.1f" % value


## 分段：第一段永远是 HP；只有当前护盾 > 0 时才追加护盾段（破盾后不显示，血量自动居中）。
## hp_color / shield_color 缺省 = 通用红/银灰；BOSS 专属样式可传入自己的数字颜色（金/银等）。
static func parts_for(unit: UnitState, hp_color: Color = HP_TEXT_COLOR, shield_color: Color = SHIELD_TEXT_COLOR) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	if unit == null:
		return parts
	parts.append({
		"id": "hp",
		"text": "%d/%d" % [unit.get_hp(), unit.get_max_hp()],
		"color": hp_color,
	})
	var shield: float = unit.get_shield()
	if shield > 0.0:
		parts.append({
			"id": "shield",
			"text": "%s/%s" % [format_number(shield), format_number(unit.shield_display_max())],
			"color": shield_color,
		})
	return parts


static func text_from_parts(parts: Array) -> String:
	var labels: PackedStringArray = PackedStringArray()
	for part: Dictionary in parts:
		labels.append(str(part.get("text", "")))
	return " ".join(labels)


static func text_for(unit: UnitState) -> String:
	return text_from_parts(parts_for(unit))


## 居中排版（纯函数）：返回每段的文字/颜色/宽度/相对中心 x。整体宽度含段间距。
static func layout_for(parts: Array, font: Font, font_size: int = DEFAULT_FONT_SIZE,
		gap: float = DEFAULT_GAP) -> Dictionary:
	var entries: Array[Dictionary] = []
	var total: float = 0.0
	for part: Dictionary in parts:
		var label: String = str(part.get("text", ""))
		var width: float = 0.0
		if font != null:
			width = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		entries.append({
			"id": str(part.get("id", "")),
			"text": label,
			"color": part.get("color", HP_TEXT_COLOR),
			"width": width,
			"x": 0.0,
		})
		total += width
	if entries.size() > 1:
		total += gap * float(entries.size() - 1)
	var cursor: float = -total * 0.5
	for entry: Dictionary in entries:
		entry["x"] = cursor
		cursor += float(entry.get("width", 0.0)) + gap
	return {
		"entries": entries,
		"total_width": total,
		"start_x": -total * 0.5,
		"gap": gap,
	}
