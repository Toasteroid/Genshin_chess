extends SceneTree
## 技能特效层：帧序列（slot 逐帧特效）+ Spine38（骨骼动画）两条路径。

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== 技能特效层（frames + Spine 3.8） ===")
	var layer: SkillEffectLayer = SkillEffectLayer.new()
	get_root().add_child(layer)
	await process_frame

	_check("映射含 5 个特效", layer.effect_of("vodyanitsa_charm").size() > 0
		and layer.effect_of("alyosha_terrain").size() > 0
		and layer.effect_of("alyosha_high_ground").size() > 0
		and layer.effect_of("prasatige_retaliate").size() > 0
		and layer.effect_of("vesna_takeoff").size() > 0)

	# 帧序列：沃雅妮莎 7 帧
	_check("帧特效创建（vody）", layer.play("vodyanitsa_charm", Vector2i(3, 3)))
	await process_frame
	var anim: AnimatedSprite2D = null
	for child: Node in layer.get_children():
		if child is AnimatedSprite2D:
			anim = child
	_check("帧节点是 AnimatedSprite2D", anim != null)
	if anim != null:
		var sf: SpriteFrames = anim.sprite_frames
		_check("帧数 = 7（实际 %d）" % sf.get_frame_count("default"), sf.get_frame_count("default") == 7)
		_check("不循环", not sf.get_animation_loop("default"))

	# 地形战术：蓝色冰块单图，朝发射方向旋转
	_check("地形战术特效创建", layer.play("alyosha_terrain", Vector2i(4, 4), Vector2i.RIGHT))
	await process_frame
	var terrain_sprite: Sprite2D = null
	for child: Node in layer.get_children():
		if child is Sprite2D and (child as Sprite2D).texture != null 				and str((child as Sprite2D).texture.resource_path).ends_with("bs_wbb9.png"):
			terrain_sprite = child
	_check("地形战术使用 bs_wbb9.png", terrain_sprite != null)
	if terrain_sprite != null:
		_check("向右发射时旋转 180°（%.2f）" % terrain_sprite.rotation,
			is_equal_approx(terrain_sprite.rotation, PI))

	# 薇斯纳入场（帧序列 6 帧）
	_check("帧特效创建（vesna_takeoff）", layer.play("vesna_takeoff", Vector2i(5, 5)))
	await process_frame
	var vesna_anim: AnimatedSprite2D = null
	for child: Node in layer.get_children():
		if child is AnimatedSprite2D and (child as AnimatedSprite2D).sprite_frames.get_frame_count("default") == 6:
			vesna_anim = child
	_check("薇斯纳帧数 = 6", vesna_anim != null)

	# 未映射技能不崩溃、返回 false（T11：visage_splitter 已有映射，改用真正未映射的 id）
	_check("没有映射不崩溃（not_mapped_skill）", not layer.play("not_mapped_skill", Vector2i(1, 1)))

	layer.queue_free()
	await process_frame
	print("")
	print("检查 %d 项，失败 %d 项" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  OK   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
