class_name PawnPreview
extends Node2D
## 选人界面里的小人预览：复用战斗里同一个 PawnSprite，按前/右/后/左切换朝向。
const PawnSpriteClass = preload("res://scripts/ui/battle/pawn_sprite.gd")
const FACINGS: Array[String] = ["south", "east", "north", "west"]

var pawn = null


func setup(layers: Dictionary) -> void:
	pawn = PawnSpriteClass.new()
	pawn.setup(layers)
	queue_redraw()


func facing() -> String:
	return pawn.facing() if pawn != null else ""


## 前 → 右 → 后 → 左 循环
func rotate_next() -> String:
	if pawn == null:
		return ""
	var index: int = FACINGS.find(pawn.facing())
	pawn.set_facing(FACINGS[(index + 1) % FACINGS.size()])
	queue_redraw()
	return pawn.facing()


func _draw() -> void:
	if pawn == null:
		return
	pawn.draw_into(self)
