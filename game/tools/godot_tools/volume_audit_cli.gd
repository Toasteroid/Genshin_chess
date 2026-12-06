extends SceneTree
## 章节隔离审计 CLI（供 check_volumes.ps1 调用）。
##   godot --headless --path game -s res://tools/godot_tools/volume_audit_cli.gd
const VolumeAudit = preload("res://scripts/systems/assembly/volume_audit.gd")


func _initialize() -> void:
	var errors: Array = VolumeAudit.audit()
	if errors.is_empty():
		print("AUDIT OK  章节隔离审计 0 违规")
		quit(0)
		return
	for error: Dictionary in errors:
		print("AUDIT FAIL [%s] %s —— %s" % [str(error.get("code", "")), str(error.get("path", "")), str(error.get("detail", ""))])
	print("AUDIT FAIL 共 %d 条违规" % errors.size())
	quit(1)
