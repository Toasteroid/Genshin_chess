extends SceneTree
## 用户 2026-12-28 报障：角色背向（north/背面）时武器露在最外侧，而不是最内侧。
## 根因：武器层序是「每单位显式配置 weapon_below_dirs 才生效」；敌人/新角色没配就默认最上层。
## 修复口径：背向默认一律把武器画在最内层（先画，被身体挡住），数据仍可显式覆盖。

class CanvasProbe:
	extends Node2D
	var sprite: PawnSprite = null
	var drawn: Array = []
	func _draw() -> void:
		if sprite != null:
			sprite.draw_into(self)
			drawn = sprite.last_drawn_layers.duplicate()

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 背向武器层级：默认最内层（全部角色） ===")
	await _test_default_and_override()
	await _test_all_units()
	await _test_real_draw()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)


func _layers_without_below() -> Dictionary:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/layla.json")
	var layers: Dictionary = (cfg.get("pawn", {}) as Dictionary).duplicate(true)
	layers.erase("weapon_below_dirs")
	return layers


func _test_default_and_override() -> void:
	var sprite: PawnSprite = PawnSprite.new()
	sprite.setup(_layers_without_below())
	sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	# 默认无 weapon_below_dirs：北向=最内层；其他=最外层
	sprite.set_facing("north")
	var north: Array = sprite.active_layers()
	_check("缺省无 weapon_below_dirs：背向（north）weapon_below=true 且 weapons 在第 0 层（%s）" % str(north),
		sprite.weapon_below() and north.size() > 0 and north[0] == PawnSprite.WEAPON_LAYER)
	sprite.set_facing("south")
	var south: Array = sprite.active_layers()
	_check("缺省：正面（south）武器在最外层（末位=%s）" % (south[south.size() - 1] if south.size() > 0 else "?"),
		not sprite.weapon_below() and south.size() > 0 and south[south.size() - 1] == PawnSprite.WEAPON_LAYER)
	for direction: String in ["east", "west"]:
		sprite.set_facing(direction)
		var layers: Array = sprite.active_layers()
		_check("缺省：%s 武器在最外层" % direction,
			not sprite.weapon_below() and layers[layers.size() - 1] == PawnSprite.WEAPON_LAYER)
	# 数据显式覆盖仍生效
	var off_layers: Dictionary = _layers_without_below()
	off_layers["weapon_below_dirs"] = []
	var off_sprite: PawnSprite = PawnSprite.new()
	off_sprite.setup(off_layers)
	off_sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	off_sprite.set_facing("north")
	var off_list: Array = off_sprite.active_layers()
	_check("显式 weapon_below_dirs=[] 可取消默认（north 武器回到最外层）",
		not off_sprite.weapon_below() and off_list[off_list.size() - 1] == PawnSprite.WEAPON_LAYER)
	var on_layers: Dictionary = _layers_without_below()
	on_layers["weapon_below_dirs"] = ["north"]
	var on_sprite: PawnSprite = PawnSprite.new()
	on_sprite.setup(on_layers)
	on_sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	on_sprite.set_facing("north")
	var on_list: Array = on_sprite.active_layers()
	_check("显式 weapon_below_dirs=[north] 保持生效",
		on_sprite.weapon_below() and on_list[0] == PawnSprite.WEAPON_LAYER)


func _test_all_units() -> void:
	var dir: DirAccess = DirAccess.open("res://data/units")
	var checked_absent: Array[String] = []
	var bad_absent: Array[String] = []
	var bad_explicit: Array[String] = []
	if dir == null:
		_check("能打开单位配置目录", false)
		return
	for file_name: String in dir.get_files():
		if not file_name.ends_with(".json") or file_name.begins_with("_"):
			continue
		var cfg: Dictionary = ConfigLoader.read_json("res://data/units/" + file_name)
		if not (cfg.get("pawn", {}) is Dictionary) or (cfg.get("pawn", {}) as Dictionary).is_empty():
			continue
		var pawn_layers: Dictionary = (cfg.get("pawn", {}) as Dictionary).duplicate(true)
		var unit_id: String = str(cfg.get("id", file_name.get_basename()))
		var sprite: PawnSprite = PawnSprite.new()
		sprite.setup(pawn_layers)
		sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
		sprite.set_facing("north")
		var north_layers: Array = sprite.active_layers()
		var north_first: bool = north_layers.size() > 0 and north_layers[0] == PawnSprite.WEAPON_LAYER
		if not pawn_layers.has("weapon_below_dirs"):
			checked_absent.append(unit_id)
			if not (sprite.weapon_below() and north_first):
				bad_absent.append(unit_id)
		else:
			var want: bool = (pawn_layers.get("weapon_below_dirs", []) as Array).has("north")
			if sprite.weapon_below() != want or north_first != want:
				bad_explicit.append(unit_id)
		sprite.set_facing("south")
		var south_layers: Array = sprite.active_layers()
		if not (south_layers.size() > 0 and south_layers[south_layers.size() - 1] == PawnSprite.WEAPON_LAYER):
			bad_explicit.append(unit_id + "(south)")
	_check("所有缺省 weapon_below_dirs 的单位（%d 个，含线列军/队长等敌人）背向默认最内层；异常 %s" % [
		checked_absent.size(), str(bad_absent)],
		checked_absent.size() > 10 and bad_absent.is_empty())
	_check("所有显式配置/正面朝向均符合数据与默认规则；异常 %s" % str(bad_explicit), bad_explicit.is_empty())


func _test_real_draw() -> void:
	var cfg: Dictionary = ConfigLoader.read_json("res://data/units/fatui_line_infantry.json")
	var layers: Dictionary = (cfg.get("pawn", {}) as Dictionary).duplicate(true)
	var sprite: PawnSprite = PawnSprite.new()
	sprite.setup(layers)
	sprite.set_weapon("res://assets/equipment/weaponranged/assaultrifle")
	var probe: CanvasProbe = CanvasProbe.new()
	probe.sprite = sprite
	get_root().add_child(probe)
	sprite.set_facing("north")
	probe.queue_redraw()
	await process_frame
	await process_frame
	_check("真实敌人（线列军）背向 draw_into：武器最先画（最内层，实际 %s）" % str(probe.drawn),
		probe.drawn.size() > 0 and probe.drawn[0] == PawnSprite.WEAPON_LAYER)
	sprite.set_facing("south")
	probe.queue_redraw()
	await process_frame
	await process_frame
	_check("真实敌人（线列军）正面 draw_into：武器最后画（最外层，实际 %s）" % str(probe.drawn),
		probe.drawn.size() > 0 and probe.drawn[probe.drawn.size() - 1] == PawnSprite.WEAPON_LAYER)
	probe.queue_free()
