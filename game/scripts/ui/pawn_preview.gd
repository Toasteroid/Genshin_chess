class_name PawnPreview
extends Node2D
## 选人界面里的小人预览：复用战斗里同一个 PawnSprite，按前/右/后/左切换朝向。
const PawnSpriteClass = preload("res://scripts/ui/battle/pawn_sprite.gd")
const FACINGS: Array[String] = ["south", "east", "north", "west"]

var pawn = null
var _facing: String = "south"


func setup(layers: Dictionary) -> void:
	pawn = PawnSpriteClass.new()
	pawn.setup(layers)
	set_facing("south")
	queue_redraw()


## 逻辑朝向（south/east/north/west）。PawnSprite 把 west 存成 east+镜像，
## 所以不能直接读 pawn.facing()，否则「前右后左」会在第三档卡死（用户报的 bug）。
func facing() -> String:
	return _facing


func set_facing(direction: String) -> void:
	if not FACINGS.has(direction):
		direction = "south"
	_facing = direction
	if pawn != null:
		pawn.set_facing(direction)
		queue_redraw()


## 前 → 右 → 后 → 左 循环
func rotate_next() -> String:
	if pawn == null:
		return ""
	var index: int = FACINGS.find(_facing)
	set_facing(FACINGS[(index + 1) % FACINGS.size()])
	return _facing


func _draw() -> void:
	if pawn == null:
		return
	pawn.draw_into(self)
