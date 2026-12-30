extends SceneTree
## T11 特效：SkillEffectLayer 通用扩展（区域/飞行物/连接/常驻）、FX 事件规则、帧重命名/导入、飘字收口。
## 运行：godot --headless --path game -s res://tests/test_vol3_effects.gd

const MAP_PATH: String = "res://data/maps/fairy_village_trainground.json"
const BattleScenarioClass = preload("res://scripts/core/battle_scenario.gd")
const CombatBalanceClass = preload("res://scripts/systems/combat/combat_balance.gd")
const WeaponRegistryClass = preload("res://scripts/systems/combat/weapon_registry.gd")
const HediffRegistryClass = preload("res://scripts/systems/combat/hediff_registry.gd")
const BattleEventClass = preload("res://scripts/core/battle_event.gd")
const FloatTextComponentsClass = preload("res://scripts/ui/battle/float_text_components.gd")

const A: String = "res://assets/ui/char_skill_assets/"
const EFFECT_DIRS: Dictionary = {
	"explosion": [A + "fatui_blizzard_artillery/explosion", 17],
	"bomber": [A + "fatui_mutant/bomber", 16],
	"anisya_fly": [A + "npc_Anisya_Gorbunov_IV/Anisya_skill2_flying/flying", 6],
	"anisya_onhit": [A + "npc_Anisya_Gorbunov_IV/Anisya_skill2_onhit", 14],
	"anisya_s3": [A + "npc_Anisya_Gorbunov_IV/Anisya_skill3", 15],
	"maxim_s1": [A + "npc_Maxim_Kozyrev_X/Maxim_skill1", 9],
	"maxim_s3": [A + "npc_Maxim_Kozyrev_X/Maxim_skill3", 25],
	"visage_s1": [A + "npc_Visage_Petrov_III/Visage_skill1", 8],
	"visage_s3": [A + "npc_Visage_Petrov_III/Visage_skill3", 14],
}
const NEW_EFFECTS: Array[String] = [
	"anisya_slam", "anisya_slam_onhit", "anisya_whirlwind", "maxim_crowbar",
	"maxim_middle_finger", "prasatige_wings",
	"visage_splitter", "visage_flail", "fatui_artillery_burning_wings",
	"fatui_mutant_spring_rocket",
]

var _checks: int = 0
var _failures: int = 0
var _balance: CombatBalance = null
var _weapons: WeaponRegistry = null
var _hediffs: HediffRegistry = null
var _log_steps: Array[String] = []


func _log_step(step: String) -> void:
	_log_steps.append(step)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== T11 特效（序列帧适配 / 事件规则 / 飘字收口） ===")
	_balance = CombatBalanceClass.load_from()
	_weapons = WeaponRegistryClass.new()
	_weapons.load_all()
	_hediffs = HediffRegistryClass.new()
	_hediffs.load_all()
	await _test_assets_and_config()
	await _test_layer_primitives()
	await _test_fx_director()
	_test_float_text()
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


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _fresh_layer() -> SkillEffectLayer:
	var layer: SkillEffectLayer = SkillEffectLayer.new()
	root.add_child(layer)
	await process_frame
	return layer


func _pairs(n: int) -> Array:
	var out: Array = []
	for i: int in n:
		out.append([Vector2(100.0 + float(i) * 40.0, 100.0), Vector2(140.0 + float(i) * 40.0, 100.0)])
	return out


func _with_meta(layer: SkillEffectLayer, key: String, value: String) -> int:
	var count: int = 0
	for child: Node in layer.get_children():
		if child.has_meta(key) and str(child.get_meta(key)) == value:
			count += 1
	return count


func _test_assets_and_config() -> void:
	print("-- 资源/配置 --")
	for key: String in EFFECT_DIRS:
		var entry: Array = EFFECT_DIRS[key] as Array
		var dir: String = str(entry[0])
		var expected: int = int(entry[1])
		var da: DirAccess = DirAccess.open(dir)
		var pngs: Array[String] = []
		var bad_names: Array[String] = []
		if da != null:
			for name: String in da.get_files():
				if name.to_lower().ends_with(".png"):
					pngs.append(name)
					if not name.begins_with("frame_"):
						bad_names.append(name)
		pngs.sort()
		_check("%s 帧数 = %d 且全部重命名为 frame_NNN（实际 %d，坏名 %d）" % [key, expected, pngs.size(), bad_names.size()],
			pngs.size() == expected and bad_names.is_empty() and pngs[0] == "frame_000.png")
		_check("%s 首帧已导入可加载" % key, ResourceLoader.exists(dir + "/frame_000.png"))
		_check("%s 无重复导入缺失（每帧都有 .import）" % key,
			pngs.size() == expected and _count_imports(dir) == expected)
	var layer: SkillEffectLayer = await _fresh_layer()
	var missing: Array[String] = []
	for id: String in NEW_EFFECTS:
		if layer.effect_of(id).is_empty():
			missing.append(id)
	_check("skill_effects.json 含全部新特效映射（缺 %s）" % str(missing), missing.is_empty())
	var rules: Array = layer.event_rules()
	_check("_event_rules 规则数 ≥ 7（实际 %d）" % rules.size(), rules.size() >= 7)
	var rule_keys: Dictionary = {}
	for raw: Variant in rules:
		if raw is Dictionary:
			rule_keys["%s|%s|%s|%s" % [
				str((raw as Dictionary).get("kind", "")),
				str((raw as Dictionary).get("text", "")),
				str((raw as Dictionary).get("text_prefix", "")),
				str((raw as Dictionary).get("tag", ""))]] = true
	# AREA_STRIKE 规则自 vol5 起按技能 id 分条（不再一条通配全部）：
	# 翔风剑整行整列有几千格、视差 154 格 → 各自抽稀（max_cells），不能共用一条无差别爆炸规则。
	_check("规则覆盖 区域爆炸（按技能分条）/火箭/翔坠落击/分裂人/颅具链枷/以牙还牙",
		rule_keys.has("AREA_STRIKE|fatui_artillery_burning_wings||")
		and rule_keys.has("AREA_STRIKE|fatui_meteorology_fire_support||")
		and rule_keys.has("AREA_STRIKE|vesna_alter_wind_sword||")
		and rule_keys.has("AREA_STRIKE|vesna_alter_parallax||")
		and rule_keys.has("AREA_STRIKE|vesna_alter_slash||")
		and rule_keys.has("ACTION|rocket_burst||")
		and rule_keys.has("ACTION|slam_hit||") and rule_keys.has("TARGET_DESTROYED|||anisya_slam")
		and rule_keys.has("DAMAGE||splitter:|") and rule_keys.has("DAMAGE||flail:|")
		and rule_keys.has("DAMAGE|retaliate||"))
	var flags: Dictionary = {
		"anisya_slam": "loop_only", "anisya_whirlwind": "travel_loop",
		"maxim_middle_finger": "persistent_taunt", "prasatige_wings": "persistent_condition",
		"visage_splitter": "skip_cast", "visage_flail": "skip_cast",
		"fatui_mutant_spring_rocket": "projectile", "prasatige_retaliate": "projectile",
	}
	var bad_flags: Array[String] = []
	for id: String in flags:
		if not layer.effect_of(id).has(str(flags[id])):
			bad_flags.append(id)
	_check("配置标志位（loop_only/travel_loop/persistent_taunt/persistent_condition/skip_cast/projectile）齐全（缺 %s）" % str(bad_flags),
		bad_flags.is_empty())
	var slam_data: Dictionary = ConfigLoader.read_json("res://data/skills/anisya_slam.json")
	_check("anisya_slam 技能数据 flying_effect=true（飞行循环由 SkillEffectLayer 走 anisya_slam）",
		bool(slam_data.get("flying_effect", false)))
	layer.queue_free()
	await _frames(1)


func _count_imports(dir: String) -> int:
	var da: DirAccess = DirAccess.open(dir)
	if da == null:
		return 0
	var count: int = 0
	for name: String in da.get_files():
		if name.ends_with(".png.import"):
			count += 1
	return count


func _test_layer_primitives() -> void:
	print("-- SkillEffectLayer 通用原语 --")
	var layer: SkillEffectLayer = await _fresh_layer()
	# 区域爆炸（AREA_STRIKE.cells 逐格）
	var made: int = layer.play_area("fatui_artillery_burning_wings",
		[Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3)])
	await process_frame
	_check("play_area 3 格生成 3 个爆炸（实际 %d）" % made, made == 3 and _with_meta(layer, "fx_kind", "area") == 3)
	_check("爆炸节点是 17 帧不循环 AnimatedSprite2D",
		_with_meta(layer, "fx_kind", "area") == 3 and _all_looping_frames(layer, "fx_kind", "area") == false)
	# 火箭齐射：2 枚循环帧炮弹，从发射者飞到目标
	var shots: Array = layer.play_projectile("fatui_mutant_spring_rocket", Vector2(100, 100), Vector2(200, 100))
	await process_frame
	_check("喀秋莎 2 连发创建 2 枚炮弹（实际 %d）" % shots.size(), shots.size() == 2)
	var rocket_anim: AnimatedSprite2D = shots[0] as AnimatedSprite2D if not shots.is_empty() else null
	_check("炮弹是循环序列帧（16 帧，loop=true）", rocket_anim != null
		and rocket_anim.sprite_frames.get_frame_count("default") == 16
		and rocket_anim.sprite_frames.get_animation_loop("default"))
	var rocket_ys: Array[float] = []
	for raw_node: Variant in shots:
		var node: Node2D = raw_node as Node2D
		if node != null:
			rocket_ys.append(node.position.y)
	_check("两枚炮弹有横向错位（y 不同：%s）" % str(rocket_ys),
		rocket_ys.size() == 2 and absf(rocket_ys[0] - rocket_ys[1]) > 1.0)
	if rocket_anim != null:
		_check("炮弹节点带 fx 元数据且初始朝向目标（rotation≈0）",
			str(rocket_anim.get_meta("fx_kind", "")) == "projectile" and is_zero_approx(rocket_anim.rotation))
	await create_timer(0.3).timeout
	if rocket_anim != null and is_instance_valid(rocket_anim):
		_check("飞行中炮弹已向目标推进（x=%.1f）" % rocket_anim.position.x, rocket_anim.position.x > 105.0)
	await create_timer(0.5).timeout
	_check("炮弹到点后自动清理（remaining=%d）" % _with_meta(layer, "fx_kind", "projectile"),
		_with_meta(layer, "fx_kind", "projectile") == 0)
	# 金血弹：单图飞行物，朝目标旋转
	var blood: Array = layer.play_projectile("prasatige_retaliate", Vector2(100, 140), Vector2(100, 80))
	await process_frame
	var blood_sprite: Sprite2D = blood[0] as Sprite2D if not blood.is_empty() else null
	_check("金血弹创建 1 个 Sprite2D fs0004.png 并朝上旋转（%.2f）" % (blood_sprite.rotation if blood_sprite != null else 99.0),
		blood_sprite != null and blood_sprite.texture != null
		and str(blood_sprite.texture.resource_path).ends_with("fs0004.png")
		and is_equal_approx(blood_sprite.rotation, -PI * 0.5))
	await create_timer(0.5).timeout
	_check("金血弹 0.35s 后自动清理", _with_meta(layer, "fx_kind", "projectile") == 0)
	# 两点连接（颅具链枷）：中点、旋转、跨距缩放
	var link: Node2D = layer.play_link("visage_flail", Vector2(100, 100), Vector2(140, 100))
	await process_frame
	var expect_scale: float = 40.0 * 1.35 / 3322.0
	_check("链枷特效在中点 (%.1f, %.1f)" % ([link.position.x, link.position.y] if link != null else [0.0, 0.0]),
		link != null and link.position.is_equal_approx(Vector2(120, 100)))
	_check("链枷特效按 from→to 旋转 0°、跨距缩放 %.4f（实际 %.4f）" % [expect_scale, link.scale.x if link != null else 0.0],
		link != null and is_zero_approx(link.rotation) and absf(link.scale.x - expect_scale) < 0.001)
	_check("链枷特效 14 帧并带 link 元数据", link is AnimatedSprite2D
		and (link as AnimatedSprite2D).sprite_frames.get_frame_count("default") == 14
		and str(link.get_meta("fx_kind", "")) == "link")
	var diag: Node2D = layer.play_link("visage_flail", Vector2(100, 100), Vector2(132, 132))
	await process_frame
	_check("链枷斜向 45° 旋转（%.3f）" % (diag.rotation if diag != null else 99.0),
		diag != null and is_equal_approx(diag.rotation, PI * 0.25))
	# 常驻盾形 PNG
	var shield_node: Node2D = layer.spawn_persistent("prasatige_wings", Vector2(50, 60))
	await process_frame
	_check("帕拉萨提盾形常驻节点（372x383 PNG，scale=0.35）",
		shield_node is Sprite2D and (shield_node as Sprite2D).texture != null
		and str((shield_node as Sprite2D).texture.resource_path).ends_with("Prasatige_Skill1/skill1.png")
		and absf(shield_node.scale.x - 0.35) < 0.001)
	_check("常驻节点带 persistent 元数据且未入循环计数", shield_node != null
		and str(shield_node.get_meta("fx_kind", "")) == "persistent" and layer.loop_count() == 0)
	layer.stop_loop(shield_node)
	# 一次性/循环帧
	_check("翔坠落击帧（14 帧）可播放", layer.play("anisya_slam_onhit", Vector2i(2, 2)))
	_check("撬棍打击帧（9 帧）可播放", layer.play("maxim_crowbar", Vector2i(3, 2)))
	var slam_loop: Node = layer.play_loop("anisya_slam", Vector2i(2, 2))
	_check("翔坠飞行循环帧（6 帧，loop=true）",
		slam_loop is AnimatedSprite2D
		and (slam_loop as AnimatedSprite2D).sprite_frames.get_frame_count("default") == 6
		and (slam_loop as AnimatedSprite2D).sprite_frames.get_animation_loop("default"))
	layer.queue_free()
	await _frames(1)


func _all_looping_frames(layer: SkillEffectLayer, key: String, value: String) -> bool:
	for child: Node in layer.get_children():
		if child is AnimatedSprite2D and child.has_meta(key) and str(child.get_meta(key)) == value:
			if (child as AnimatedSprite2D).sprite_frames.get_animation_loop("default"):
				return true
	return false


func _test_fx_director() -> void:
	print("-- BattleFxDirector 事件规则/状态持续 --")
	var s: BattleScenario = BattleScenarioClass.from_json(MAP_PATH, _balance, _weapons)
	s.hediff_lookup = Callable(_hediffs, "get_definition")
	_check("T11 场景装配无错（%s）" % str(s.errors), s != null and not s.has_errors())
	if s == null or s.has_errors():
		return
	var layer: SkillEffectLayer = await _fresh_layer()
	var fx: BattleFxDirector = BattleFxDirector.new()
	var log: Array[String] = _log_steps
	_log_steps.clear()
	fx.setup(layer, s, s.grid, null, Callable(self, "_log_step"))
	# AREA_STRIKE → 逐格爆炸
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.AREA_STRIKE, 8, -1, 12.0,
		"fatui_artillery_burning_wings", [Vector2i(20, 70), Vector2i(21, 70), Vector2i(21, 71)]))
	await process_frame
	_check("AREA_STRIKE 事件 → 3 格爆炸 + 日志",
		_with_meta(layer, "fx_kind", "area") == 3
		and log.has("fx_event:area:fatui_artillery_burning_wings:3"))
	# 火箭 ACTION → 2 炮弹
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.ACTION_PERFORMED, 1, 4, 0.0,
		"rocket_burst", [], "fatui_mutant_spring_rocket"))
	await process_frame
	_check("ACTION rocket_burst 事件 → 2 枚炮弹 + 日志",
		_with_meta(layer, "fx_kind", "projectile") == 2
		and log.has("fx_event:projectile:fatui_mutant_spring_rocket:2"))
	await create_timer(0.8).timeout
	# 以牙还牙 DAMAGE retaliate → 金血弹（每个受害者 1 枚）
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.DAMAGE_DEALT, 4, 1, 1.0, "retaliate"))
	await process_frame
	_check("DAMAGE retaliate 事件 → 1 枚金血弹 + 日志",
		_with_meta(layer, "fx_kind", "projectile") == 1
		and log.has("fx_event:projectile:prasatige_retaliate:1"))
	await create_timer(0.5).timeout
	# 翔坠落击：单位目标 ACTION slam_hit → 目标格 onhit；靶标 TARGET_DESTROYED tag → event_cell
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.ACTION_PERFORMED, 3, 1, 0.0, "slam_hit"))
	await process_frame
	_check("ACTION slam_hit 事件 → 目标格播放翔坠落击（14 帧）",
		_with_meta(layer, "fx_effect", "anisya_slam_onhit") == 1
		and log.has("fx_event:play:anisya_slam_onhit@%s" % str(s.grid.get_cell_of(1))))
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.TARGET_DESTROYED, 3, -1, 0.0,
		"target@29,74", [], "anisya_slam"))
	await process_frame
	_check("TARGET_DESTROYED tag=anisya_slam → 在 target@29,74 播放落击",
		_with_meta(layer, "fx_effect", "anisya_slam_onhit") == 2
		and log.has("fx_event:play:anisya_slam_onhit@%s" % str(Vector2i(29, 74))))
	# 分裂人两段 → 两次 Visage_skill1；颅具链枷 → 连接旋转
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.DAMAGE_DEALT, 3, 1, 6.0, "splitter:1"))
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.DAMAGE_DEALT, 3, 1, 6.0, "splitter:2"))
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.DAMAGE_DEALT, 3, 1, 6.0, "flail:1"))
	fx.present_event(BattleEventClass.make(BattleEventClass.Kind.DAMAGE_DEALT, 3, 1, 6.0, "flail:2"))
	await process_frame
	_check("分裂人 2 段伤害 → 播 2 次 Visage_skill1（实际 %d）" % _with_meta(layer, "fx_effect", "visage_splitter"),
		_with_meta(layer, "fx_kind", "play") == 2 or _with_meta(layer, "fx_effect", "visage_splitter") == 2)
	_check("颅具链枷 2 段 → 2 次连接特效（实际 %d）" % _with_meta(layer, "fx_kind", "link"),
		_with_meta(layer, "fx_kind", "link") == 2 and log.has("fx_event:link:visage_flail"))
	# 施放前跳过：loop_only / skip_cast（与调用前存量对比，不删前面事件节点）
	var skipped_ids: Array[String] = ["anisya_slam", "visage_splitter", "maxim_middle_finger", "prasatige_wings"]
	var before_counts: Dictionary = {}
	for skipped_id: String in skipped_ids:
		before_counts[skipped_id] = _with_meta(layer, "fx_effect", skipped_id)
	fx.play_skill_effect("anisya_slam", Vector2i(30, 74), Vector2i.ZERO, 3)
	fx.play_skill_effect("visage_splitter", Vector2i(30, 74), Vector2i.ZERO, 3)
	fx.play_skill_effect("maxim_middle_finger", Vector2i(30, 74), Vector2i.ZERO, 1)
	fx.play_skill_effect("prasatige_wings", Vector2i(30, 74), Vector2i.ZERO, 4)
	await process_frame
	var skipped_nodes: int = 0
	for skipped_id: String in skipped_ids:
		if _with_meta(layer, "fx_effect", skipped_id) != int(before_counts[skipped_id]):
			skipped_nodes += 1
	_check("loop_only/skip_cast 的施放入口不创建一次性节点（变化 %d 项）" % skipped_nodes, skipped_nodes == 0)
	fx.play_skill_effect("maxim_crowbar", Vector2i(29, 76), Vector2i.ZERO, 1)
	await process_frame
	_check("撬棍打击施放入口播放一次性帧（9 帧）",
		_with_meta(layer, "fx_effect", "maxim_crowbar") == 1)
	# 大风车：移动循环（actor_id），stop 后清理
	fx.play_skill_effect("anisya_whirlwind", Vector2i(30, 74), Vector2i(1, 0), 3)
	await process_frame
	var whirl_ok: bool = fx.travel_effects.has(3)
	var whirl_node: Node = (fx.travel_effects[3] as Dictionary).get("node", null) if whirl_ok else null
	_check("大风车施放 → actor 循环节点（travel_effects[3]）",
		whirl_ok and whirl_node != null and is_instance_valid(whirl_node)
		and str(whirl_node.get_meta("fx_kind", "")) == "travel")
	fx.stop_travel_loop(3)
	await _frames(2)
	_check("stop_travel_loop → 清理大风车循环", not fx.travel_effects.has(3)
		and (whirl_node == null or not is_instance_valid(whirl_node)))
	# 翔坠飞行循环：flying_effect → anisya_slam 循环节点；落地清理
	var anisya: UnitState = s.unit_by_id(3)
	anisya.set_flying(1)
	fx.sync_flying_effects()
	await process_frame
	var fly_node: Node = fx.loop_effects.get(3, null) if fx.loop_effects.has(3) else null
	_check("翔坠飞行中 sync_flying_effects → anisya_slam 循环（6 帧 loop）",
		fx.flying_effect_id(anisya) == "anisya_slam" and fly_node != null
		and str(fly_node.get_meta("fx_effect", "")) == "anisya_slam"
		and (fly_node as AnimatedSprite2D).sprite_frames.get_animation_loop("default"))
	anisya.land()
	fx.sync_flying_effects()
	await _frames(2)
	_check("翔坠落地后飞行循环清理", not fx.loop_effects.has(3)
		and (fly_node == null or not is_instance_valid(fly_node)))
	# 竖中指：被嘲讽单位持续循环；清嘲讽后清理
	var victim: UnitState = s.unit_by_id(5)
	victim.set_taunt(1, "maxim_middle_finger")
	fx.sync_status_effects()
	await process_frame
	var taunt_node: Node = fx.taunt_effects.get(5, null) if fx.taunt_effects.has(5) else null
	_check("被嘲讽单位 sync_status_effects → maxim_middle_finger 持续循环（25 帧 loop）",
		taunt_node != null and str(taunt_node.get_meta("fx_kind", "")) == "taunt"
		and (taunt_node as AnimatedSprite2D).sprite_frames.get_frame_count("default") == 25
		and (taunt_node as AnimatedSprite2D).sprite_frames.get_animation_loop("default"))
	victim.clear_taunt()
	fx.sync_status_effects()
	await _frames(2)
	_check("解除嘲讽后持续循环清理", not fx.taunt_effects.has(5)
		and (taunt_node == null or not is_instance_valid(taunt_node)))
	# 帕拉萨提盾/甲：任一 >0 显示盾形常驻；两者都为 0 清理
	var prasatige: UnitState = s.unit_by_id(4)
	_check("帕拉萨提初始 护盾 %.0f / 护甲 %.0f（至少一个生效）" % [
		prasatige.get_shield(), prasatige.attributes.get_final(AttributeSet.ARMOR)],
		prasatige.get_shield() > 0.0 or prasatige.attributes.get_final(AttributeSet.ARMOR) > 0.0)
	fx.sync_status_effects()
	await process_frame
	var status_key: String = "4:prasatige_wings"
	var status_node: Node = fx.status_effects.get(status_key, null) if fx.status_effects.has(status_key) else null
	_check("盾/甲生效 → 帕拉萨提盾形常驻节点（status_effects[%s]）" % status_key,
		status_node != null and str(status_node.get_meta("fx_kind", "")) == "status"
		and status_node is Sprite2D
		and str((status_node as Sprite2D).texture.resource_path).ends_with("Prasatige_Skill1/skill1.png"))
	prasatige.set_shield(0.0)
	prasatige.attributes.remove_modifier("passive:prasatige_wings")
	if prasatige.attributes.get_final(AttributeSet.ARMOR) > 0.0:
		prasatige.attributes.set_modifier("test:no_armor", {AttributeSet.ARMOR: -999.0}, {}, {})
	_check("测试前置：帕拉萨提护盾=0 且护甲≤0（%.0f / %.0f）" % [
		prasatige.get_shield(), prasatige.attributes.get_final(AttributeSet.ARMOR)],
		prasatige.get_shield() <= 0.0 and prasatige.attributes.get_final(AttributeSet.ARMOR) <= 0.0)
	fx.sync_status_effects()
	await _frames(2)
	_check("护盾与护甲都为 0 → 盾形常驻清理", not fx.status_effects.has(status_key)
		and (status_node == null or not is_instance_valid(status_node)))
	layer.queue_free()
	await _frames(1)


func _test_float_text() -> void:
	print("-- 飘字收口（FloatTextComponents） --")
	var cases: Array = [
		[BattleEventClass.Kind.DAMAGE_DEALT, 7.0, "slam", "-7"],
		[BattleEventClass.Kind.DAMAGE_DEALT, 3.0, "terrain_push", "-3"],
		[BattleEventClass.Kind.DAMAGE_DEALT, 1.0, "retaliate", "-1"],
		[BattleEventClass.Kind.DAMAGE_DEALT, 12.0, "fatui_artillery_burning_wings", "-12"],
		[BattleEventClass.Kind.DAMAGE_DEALT, 6.0, "splitter:1", "-6"],
		[BattleEventClass.Kind.DAMAGE_DEALT, 6.0, "flail:2", "-6"],
		[BattleEventClass.Kind.HEDIFF_DAMAGE, 2.0, "hediff", "-2"],
	]
	for case: Array in cases:
		var comp: FloatTextComponent = FloatTextComponentsClass.for_event(int(case[0]), float(case[1]), str(case[2]))
		_check("伤害事件 %s 走飘字模块 →「%s」" % [str(case[2]), str(case[3])],
			comp != null and comp.text == str(case[3]))
	var dedup_ok: bool = true
	for text: String in ["attack", "rocket_burst", "opportunist"]:
		if FloatTextComponentsClass.for_event(BattleEventClass.Kind.DAMAGE_DEALT, 9.0, text) != null:
			dedup_ok = false
	_check("逐发开火汇总文本（attack/rocket_burst/opportunist）不重复出字", dedup_ok)
	_check("0 伤害 DAMAGE_DEALT 不出字",
		FloatTextComponentsClass.for_event(BattleEventClass.Kind.DAMAGE_DEALT, 0.0, "slam") == null)
	var presenter_text: String = FileAccess.get_file_as_string("res://scripts/ui/battle/battle_presenter.gd")
	_check("battle_presenter 仍把 DAMAGE_DEALT 接到飘字层（4 个 float_text.on_event 调用点）",
		presenter_text.contains("float_text.on_event(") and presenter_text.count("float_text.on_event(") == 4)
