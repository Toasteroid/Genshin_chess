extends SceneTree
## M-02：大地图契约（P0 护栏）。
## 目的：在动手做大地图之前，先把「不许被弄坏的东西」钉死。
##   A. battle.tscn 的节点结构（新增节点必须登记到 ALLOWED_EXTRA，否则红）；
##   B. 现有关卡 JSON **没有** map 字段 —— 它们走内置 TileMapLayer 的旧路径（C-2）；
##   C. 内置地图尺寸仍是 16×10（旧路径的事实基线）。
## 行为基线（同 seed 的对局结果）由 tests/test_battle_ai_3v3.gd 兜底。
const SCENE_PATH: String = "res://scenes/tests/battle_3v3.tscn"
const LEVELS: Array[String] = ["res://data/maps/skirmish_3v3_arena.json"]
## 根节点下允许出现的直接子节点（新增节点请先加到这里，并说明用途）
const REQUIRED_ROOT_CHILDREN: Array[String] = [
	"Camera2D", "Terrain", "PropsWall", "PropsFurniture", "PropsPlant",
	"BoardView", "UnitViewLayer", "FxLayer", "BubbleLayer", "BattleHUD",
]
## 预留：大地图接入时会加一个 MapRoot（M-35）；现在允许它出现但可以不出现。
const ALLOWED_EXTRA_ROOT_CHILDREN: Array[String] = ["MapRoot"]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	print("=== 大地图契约（M-02 / P0）===")
	_test_scene_structure()
	_test_levels_have_no_map()
	_test_builtin_grid_size()
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_scene_structure() -> void:
	_check("battle.tscn 存在", ResourceLoader.exists(SCENE_PATH))
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	_check("battle.tscn 可实例化", packed != null)
	if packed == null:
		return
	var scene: Node = packed.instantiate()
	var names: Array[String] = []
	var unexpected: Array[String] = []
	for child: Node in scene.get_children():
		names.append(child.name)
		if not REQUIRED_ROOT_CHILDREN.has(child.name) and not ALLOWED_EXTRA_ROOT_CHILDREN.has(child.name):
			unexpected.append(child.name)
	for required: String in REQUIRED_ROOT_CHILDREN:
		_check("根节点必须有 %s" % required, names.has(required))
	_check("没有未登记的新根节点（%s）" % str(unexpected), unexpected.is_empty())
	_check("根节点是 BattleScene", scene.name == "BattleScene")
	# 重复节点名会让 get_node 变成随机行为
	var seen: Dictionary = {}
	var dupes: Array[String] = []
	for name: String in names:
		if seen.has(name):
			dupes.append(name)
		seen[name] = true
	_check("根节点无重名（%s）" % str(dupes), dupes.is_empty())
	scene.queue_free()


func _test_levels_have_no_map() -> void:
	for path: String in LEVELS:
		_check("关卡存在：%s" % path.get_file(), FileAccess.file_exists(path))
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		var data: Dictionary = JSON.parse_string(file.get_as_text())
		file.close()
		_check("%s 目前没有 map 字段（走内置旧路径）" % path.get_file(), not data.has("map"))


func _test_builtin_grid_size() -> void:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var scene: Node = packed.instantiate()
	var terrain: TileMapLayer = scene.get_node_or_null("Terrain") as TileMapLayer
	_check("Terrain 是 TileMapLayer", terrain != null)
	if terrain != null:
		var used: Rect2i = terrain.get_used_rect()
		_check("内置地图仍是 16×10（实际 %s）" % str(used.size), used.size == Vector2i(16, 10))
	scene.queue_free()


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  [FAIL] " + label)
