extends SceneTree
## 新增 Chosen / fatui_inscribed 武器与子弹：数据、32×32 烘焙图、索引。

var _checks: int = 0
var _failures: int = 0
const IDS: Array[String] = [
	"Chosen_Katana", "Chosen_Arashi", "Chosen_Darkclaw", "Chosen_Darklance", "Chosen_DisruptorRifle",
	"fatui_inscribed_katana", "fatui_inscribed_lance", "fatui_inscribed_reaper",
	"fatui_inscribed_sword", "fatui_inscribed_sword2", "fatui_inscribed_lasergun",
]


func _initialize() -> void:
	print("=== 新武器 / 子弹 ===")
	var registry: WeaponRegistry = WeaponRegistry.new()
	_check("武器表加载", registry.load_all())
	for id: String in IDS:
		_check("%s 已注册" % id, registry.has_definition(id))
		var weapon: WeaponDefinition = registry.get_definition(id)
		if weapon == null:
			continue
		var sprite: Texture2D = load(weapon.sprite + ".png") as Texture2D
		_check("%s 精灵 32×32" % id, sprite != null and sprite.get_width() == 32 and sprite.get_height() == 32)
		if not weapon.projectile.is_empty():
			var bullet: Texture2D = load(weapon.projectile) as Texture2D
			_check("%s 子弹 32×32" % id, bullet != null and bullet.get_width() == 32 and bullet.get_height() == 32)

	var reaper: WeaponDefinition = registry.get_definition("fatui_inscribed_reaper")
	_check("reaper 吸血数据 50%", reaper != null and reaper.effect_value("reap", "heal_ratio", 0.0) == 0.5)
	var blood: WeaponDefinition = registry.get_definition("fatui_inscribed_sword2")
	_check("血剑成长 +1/上限5", blood != null and blood.effect_value("growth", "amount", 0.0) == 1.0
		and blood.effect_value("growth", "max", 0.0) == 5.0)

	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
