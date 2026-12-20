# STATE_OWNERS — 可变状态的所有权与不变量

> 规则（AGENTS §8.3 的落地版）：**每份可变状态只有一个所有者；其它人只读。**
> 改动前先查这张表；表里没有的状态 = 先登记再改。
> 每条都要能回答：谁写、读到什么不变量、哪组套件守着它。

| 状态 | 唯一所有者 | 写入入口 | 不变量 | 守卫套件 |
|---|---|---|---|---|
| 单位逻辑格 | GridState | place_unit / remove_unit | 同一格只有一个占用；落格失败必须返回 false | test_grid_state / test_bigmap_combat_parity |
| 小人视觉位置 | BattleUnitViews | sync_positions / move_view | 静止时 position == 格心；**被抱者除外** | test_ui_cinematic_runner |
| 小人身上的**一过性文字**（飘字 / OVERWATCH 提示） | FloatTextLayer（ui/battle/float_text_layer.gd；BattleHud 建在 FxLayer 下） | on_event / on_miss / on_overwatch（唯一入口；触发者 = battle_presenter / shot_presentation / battle_intents） | 只管一过性文字（常态 HP 数字 / 护甲 / 倒地倒计时 / 撤离留痕 >> 不在其中）；组件（FloatTextComponents）只声明样式，寿命/位置/上限/错开只在层里；不读也不写战斗状态 | test_float_text_layer / test_ui_battle_fx |
| 关卡目标档位与结算 | 关卡 JSON `objectives`（`MissionObjectives.from_level` 解析） | `BattleScene._evaluate_rescue_result`（唯一判定）+ `BattleResultLayer.show_result`（唯一渲染） | 档位/阈值只在数据里；未达 required 不给「继续」；「幸存者全部解决」或「救满最高档」才结算；结算页是唯一一份（vol1 不配置即不出现） | test_battle_result |
| 幸存者死亡计时 | `UnitState._survivor_turns_left`（数据 = 关卡 `dying_in`） | `SurvivorTimer.tick`（唯一调用点：`BattleSession._start_new_round`） | 每大回合 -1；被抱 / 已离场不递减；归零即死并留尸 | test_survivor_timer |
| 撤离区 | 关卡 JSON `extraction`（`ExtractionZone.cells_from_level`） | `ExtractionZone.try_extract`（场景 `_on_moved` 调用） | 只有「抱着人 + 站在撤离格」才撤；撤走必须清抱人关系并 +1 计数 | test_survivor_timer |
| 装饰性巡逻 | `BattleScenario._patrols`（关卡 units 条目的 `patrol`） | `PatrolDriver.advance`（每大回合） | 只走自己的路线；挡路即停并留痕；不占行动轴、不开火 | test_survivor_timer |
| 关卡级单位限制 | 关卡 JSON 的 `restrictions`（`LevelContract` 校验） | 装配期 `BattleScenario._apply_skill_restrictions` / `is_action_forbidden` | 内容只声明「禁用哪些动作 / 只给哪些技能」，执行在公用装配层；点到被禁动作必须 HUD + Reject 双通道留痕 | test_level_restrictions |
| 被抱关系 | **UnitState**（抱人者 `carrying_id` / 被抱者 `carried_by_id`） | **CarryAction**（pick_up / put_down，唯一写入口） | 一人只抱一个、一人只被一个抱；玩法模式下被抱者离开棋盘（不挡路不可选中）；释放必须立刻归位到格心；演出（detach=false）保留逻辑格 | test_carry_action / test_ui_cinematic_runner |
| 技能栏 / 角色技能面板 / 顶部信息栏的显示对象 | session.current_unit() | _refresh_skill_bar（唯一入口） | 永远显示当前单位，不接受陈旧 actor | test_ui_hud_layout |
| 当前音乐 | BgmPlayer（root 常驻） | play_spec / stop | 换场景必须有人显式重置；同一首不重播 | test_bgm |
| BGM 的「谁决定放哪一首」 | **剧本 bgm 动作**（唯一模型，vol1/vol2 共用） | 关卡 json 的 script.chapters[].steps 里写 `{op:"bgm"}` | 数据里只有一套：每章开头声明本章音乐（同池重复声明不重播）；`battle_start` 之后紧跟一条战斗曲；`level JSON` 不再有 bgm 段 | test_betegale_bgm / test_bgm |
| 开火交互（点两次才开火） | BattleTargetIntents.interact_target / on_click | 敌人(TARGET_ENEMY/CONFIRM) 与 靶子(INTERACT) **共用同一段两段式**；armed 只决定武器，不决定点几次 | test_skill_aim_toggle / test_skill_aim_target / test_story_tutorial_flow |
| 开火瞄准态（armed + locked） | BattleTargetIntents | arm_fire / lock / disarm（唯一入口） | armed 非空 ⇔ 绿框 + 绿三角；locked 决定「点敌人 = 锁定还是开火」；arm 重置 locked，disarm 同时清两者；换人/移动/开火/输入锁/战斗结束必须 disarm | test_skill_aim_toggle / test_weapon_range_hover / test_ui_battle_scene_flow |
| 章节归属（volume） | 内容 JSON 的 `volume` 字段（`ContentValidator` 校验存在性） | 每个内容族文件必须显式 `volN` 或 `shared`；`data/` 顶层目录必须登记（V9） | 新开一章/新增内容族时先在 manifest 登记，不许默认 shared | test_volume_audit / test_content_pipeline |
| 章节指纹基线 | `tests/fixtures/volume_fingerprints.json` | 由 `tools/godot_tools/volume_fingerprint.gd save` 生成 | 基线只在「内容/资产/全局数据确实变了」时更新，且与触发它的改动**同一次提交** | test_volume_fingerprints / test_volume_baselines |
| 引用资产与全局共享数据摘要 | 无状态（每次从磁盘现算，`VolumeFingerprint.asset_digest_of` / `global_parts`） | 只读 | 同一份内容同一字节 → 同一摘要；前缀式小人贴图必须展开成实际文件；找不到 = `missing` | test_volume_fingerprints |
| 资产归属声明 | `data/content/asset_ownership.json`（手写声明表，V10 只读） | 改表（没有代码入口） | 一卷自有内容只能引用「本卷 or shared」；同一资产被 ≥2 卷引用必须声明 shared；规则必须以 `res://assets/` 开头 | test_volume_audit |
| 内容族登记表 | `systems/assembly/content_families.gd`（唯一） | 改这张表 | 审计/指纹/校验器/运行时查表/V9 白名单/全局数据排除清单都与它一致（守卫抓漂移） | test_volume_audit / test_layer_matrix |
| 剧本控制流基线 | `tests/fixtures/volume_digest.json` 的 `story` 段 | `tools/godot_tools/volume_digest.gd save` | 每关必须有 story 段；动作序列/等待条件/SKIP 补跑一改就变；剧本必须能走完（stuck=false） | test_story_digest / check_volumes |
| 章作用域（volume_scope） | BattleScene（持有）/ VolumeScope（判定） | 开战前 `_check_volume_scope` 建立；`scenario.volume_scope` 只读 | 一个战斗只允许「本卷 + shared」；越界 = 拒绝开战 + HUD + Reject，绝不跳过单位 | test_volume_scope / test_ui_battle_scene_flow |
| 开发者模式 | DevMode（静态） | set_enabled / reload / is_enabled | 路径用进程级 env（GENSHIN_DEV_CFG），写盘后读回校验；开/关都必须重开游戏后不变 | test_home_dev_mode |
| SKIP | StoryView.refresh_skip_visibility（显示）/ BattleStoryHost.skip（语义） | 显示=DevMode.is_enabled()；语义=StoryRunner.skip_chapter() | 未开开发者模式一律不显示、不许跳过；开了=跳下一章节节点（对话中也一样） | test_story_skip_dialogue / test_story_view |
| SKIP 语义 | BattleStoryHost.skip()（唯一分流） | StoryView 只发 skip_requested | 剧情中=跳连续对话段（不换章节）；非剧情=跳章节且需开发者模式；拒绝必须留痕 | test_story_skip_dialogue / test_story_view |
| 点击语义 | ClickRouter（纯函数，只读） | 无（只返回 Result） | 可达空格 = MOVE_TO（UNIT/ATTACK_TARGET 都算） | test_ui_battle_click_router |
| 演出落点 | CinematicRunner._target_cell_of | 只读 pathfinder/grid | 落点必须**可达**（含门感知）；找不到要放宽而不是放弃 | test_ui_cinematic_runner |
| 选择模式 | SelectionState | pick_unit / pick_enemy / clear | 一次只锁一个目标；清空由场景唯一入口 _clear_selection | test_ui_battle_selection_state |
| 暂停状态 | BattleSaveCoordinator | open_pause_menu / resume_from_pause | 任何跳场景前必须解除暂停 | test_pause_menu_save |
| 战斗快照 | BattleSnapshot（只生成，不可变） | capture | 同一局面同一 seed 必须一致 | test_save_random_parity / golden |
| 开火演出门禁（一次开火一条弹道） | BattleScene._fire_in_flight | begin_fire_presentation / end_fire_presentation（唯一入口） | 一次我方开火 = 一条弹道 + 一次提交；窗口内 on_input/on_click/on_skill_pressed 一律拒绝并留痕；在 presenter 的行动提交点释放（不等敌方回合）；begin/end 必须配对，看门狗只在推进循环停下时复位 | test_fire_presentation_gate / test_pacing_timing / test_ui_battle_scene_flow |
| 反应源登记（每单位每反应一个模块） | BattleSession._reaction_keys / _modules | register_reaction（唯一入口） | 同一 (单位, 反应定义 id) 只能有一个模块；重复开启 = 替换（旧模块先从 BattleDirector 注销）；缺归属/定义的模块拒绝登记并 push_error；一次触发 = 一次已提交的齐射 | test_overwatch_single_trigger / test_overwatch_scene / test_reaction_modules |
| 关卡结束条件 | **LevelClearRule（shared）**，装配进 BattleSession | `set_clear()`（关卡 JSON 的 clear 段 → 场景装配时传入） | 会话只问规则；场景/剧本不许再写「什么时候算赢」；剧本闸门 `gate` 也由规则声明 | test_level_clear_rule / ContentValidator |
| 救援计数 | **UnitState（is_retreating）** | `SurvivorTimer.rescued(units)`（派生），会话出口 `rescued_count()` | 只有一个口径，**不另存计数器**（读档不会归零） | test_survivor_timer / test_betegale_click |
| 解锁关系 | **campaign.json 战役图**（next / requires） | `CampaignGraph.is_unlocked`（判定）+ `Save.mark_cleared`（按图推导并落盘） | 存档 `unlocked` 只是展示缓存，不参与开关卡；跨卷声明写在目标卷的 unlocks_from | test_unlock_single_truth |
| 敌方小人精灵（enemy/cut、enemy/done） | 素材表（用户提供）+ `game/tools/asset_tools/enemy_pawns.py`（唯一生成器） | `--write` 生成 cut/done；4 个接线单位的 `data/units/*.json` 的 `pawn` | 人形 done 层 256×256、参考框用 alpha>0（= Godot `get_used_rect`）；衣物等比缩放盖住 preset 身体（底边=身体底边、水平中心=身体中心）；愚人众画稿头= `head` 层（front/side/back 后缀），冬契军画稿头发= `hair` 层 + preset 头（`head_scale 0.45`）；`show_body:false`；陆巡舰 3 视图丢弃说明文字；愚人众 body=<id>_body（preset **naked_thin** 正常叠放 + leak 连通片遮罩：保留 被衣物盖住 ∪ 最底连通到衣摆开口的脚部；其他露出全裁；无 layer_fit）；调参器 ENEMY_PRESETS/ENEMY_BBOX 由 enemy_tuner_manifest.json 同步 | test_enemy_pawns / test_enemy_tuner / test_pawn_tuner |
| Hediff 的回合开始 AP 上限修正（迷茫） | `UnitState._ap` / `_ap_max`（Hediff 定义 `ap_max_delta` 数据） | `TurnStartAction` 回合开始时读一次 `hediff_ap_max_delta()` → `UnitState.apply_turn_ap_cap()`（唯一调用点） | 只在拥有者**自己的回合开始**压一次，只降不升；`本回合 AP 上限 = max(0, balance.ap_max + Σdelta)`；Hediff 之后仍按原 duration 清除；无 `ap_max_delta` 的 Hediff 不改变 AP | test_hediff_ap_max / test_turn_manager / test_hediff_and_unit |
| 入场护盾 / 技能盾上限 | `UnitState._shield` / `_shield_skill_caps`（数据：`level2.SHIELD` 入场值 + `level3.shield_cap` 上限） | `UnitState.setup()` 入场一次性读入；`set_shield` / `apply_skill_shield` / `add_shield_skill_cap` | 入场护盾 = SHIELD（护具盾，掉完不恢复）；技能给盾 = max(旧, min(旧+grant, 上限))，上限 = 所有技能盾 cap 的最大值，`level3.shield_cap` 在 setup 时并入；不自动接线旧 `level3.shield_skill_cap`（会改帕拉萨提双翼） | test_shield_init / test_hediff_and_unit / test_ui_passive_skills |
| 失衡移动（击退/牵引） | 单位逻辑格 = `GridState`（唯一所有者）；**移动唯一实现 = `Displacement.displace`** | 调用方动作传入 `direction` / `max_steps`；`Displacement` 调 `GridState.remove_unit/place_unit` | 逐格沿 direction 轴归一化方向前进，最多 max_steps；越界 / 不可走地形 / 有单位（不分敌我）即停；**只负责移动**（伤害/事件文本/Hediff 由调用方数据决定）；地形战术、塔卫盾击、撬棍打击等全部复用同一实现（AGENTS §15 判例） | test_displacement / test_remaining_skills / test_terrain_direction_range |
| 不可被攻击状态（幽灵隐现） | `UnitState._hediffs`（HediffDefinition.untargetable） | `apply_hediff` / `remove_hediff`（既有入口；真实数据在 T8） | 带 untargetable Hediff ⇔ `is_untargetable()==true` ⇔ `can_be_targeted()==false`；期间 `apply_damage` / `apply_direct_hp_loss` 一律 0 伤害；新增伤害入口只能走这两个出口或先查 can_be_targeted；表现层虚化 = `UnitView.pawn_tint()`（alpha 0.5，状态变化即重绘） | test_ghost_veil / test_hediff_and_unit |
| 幽灵显形 | `RevealRule`（纯函数）→ `BattleSession._refresh_reveals`（唯一触发点，advance 每轮循环开头） | 敌方活跃单位进入切比雪夫半径 → `remove_hediff` + 广播 `REVEALED` | 只对 `reveal_enemy_within>0` 的 Hediff 生效；显形 = 移除隐现 Hediff（直到重新施加/藏匿）；同阵营不算；表现层由 REVEALED 或 UnitView._process 状态变化重绘 | test_ghost_veil |
| 无实体（受击固定伤害） | `UnitState`（HediffDefinition.incoming_damage_fixed） | `apply_damage` / `apply_direct_hp_loss` 读 `incoming_damage_fixed()` | 正伤害按次压到 min(amount, fixed)；多个来源取最小值；0 = 不限制；不可被攻击时直接 0 | test_ghost_veil |
| 延迟区域轰炸（待落弹/预警区） | `UnitState._area_strike`（施法者自己；含 center/cells/damage/label） | 施法动作 `set_area_strike`；`AreaStrikeAction`（BattleSession 在施法者下一个自己回合开始前压栈）读后 `clear_area_strike`；死亡/撤退/离场/倒地自动清 | 每个施法者一份；落弹 = 施法者下一个自己回合开始前；必中但正常过减伤/护甲（攻方 DMGMUL/DMGPLUS 计入），不可被攻击者不受影响；范围内所有活跃单位（敌我）都吃伤；随 UnitState.to_dict 存档；预警表现层只读（AreaWarningLayer 每帧比对） | test_area_strike / test_ui_battle_scene_flow |
| 延迟单体攻击（翔坠） | `UnitState._delayed_strike`（radius/damage/label，挂在施法者自己） | `set_delayed_strike`（SlamChargeAction 蓄力）；`SlamStrikeAction`（BattleSession 在下个自己回合开始前压栈）读后清除；死亡/倒地/撤退/离场清 | 每个施法者一份；下个自己回合开始前在圆与方格相交 <radius 内选最近 1 个目标（敌方单位优先、同距按 ID/行优先，再未破坏靶标）；必中 + 近战伤害链（攻方 DMGMUL/DMGPLUS、守方 STRIKE_DIM/ARMOR/floor）；靶标直接扣 HP；随 UnitState.to_dict 存档 | test_anisya_skills / test_anisya_maxim_ui_click |
| 嘲讽标记（竖中指） | `UnitState._taunt`（source_id / label，挂在被嘲讽者身上） | `set_taunt`（MiddleFingerAction 成功）；`TauntMoveAction`（目标下个自己回合开始前压栈）读后清除；死亡/倒地/撤退/离场清 | 每个目标一份（刷新覆盖）；只在目标自己的下个回合开始前强制移动到嘲讽者周围 8 格最近合法空格（同距 x 升序、y 升序；已在 8 格内不动；无空格/来源不在场则留日志不移动）；不扣 AP；不走 MoveAction（不触发移动反应）；随 UnitState.to_dict 存档 | test_maxim_skills / test_anisya_maxim_ui_click |
| 下一次攻击闪避加成 | `UnitState._evasion_next_attack_bonus` | `grant_next_attack_evasion`（竖中指成功 +0.60，刷新不叠加）；`consume_next_attack_evasion`（唯一消耗点 = `CombatFireService.resolve_unit` 在攻击成功结算后，无论命中/被闪避）；死亡/倒地/撤退/离场清 | 读取点：`AttackResolver._prepare` 通过 CombatTarget → `CombatEvasion.total_evasion(..., evasion_bonus)` 加在总闪避上（受 evasion_min/max 夹取）；预览与真实结算共用；随 UnitState.to_dict 存档 | test_maxim_skills / test_attack_resolver |
| 被动反应模块自动登记 | `BattleScenario.make_session`（reaction JSON `passive:true` + 单位 `reactions`） | 开局遍历单位：`ReactionRegistry.granted_ids(unit, main_weapon)` 中 passive 定义构建模块并 `session.register_reaction`；非被动（监视）仍由行动开启后注册 | 仅 passive=true 自动登记；同一 (单位, 反应定义) 仍由 session.register_reaction 唯一去重；守卫 ARCH_GUARD 检查 10 + test_maxim_skills | test_maxim_skills / test_reaction_registry / test_architecture |
| 战斗事件账本（event_count） | `BattleSession._event_history`（只追加；纯内存，不入存档/快照） | `drain_events()` 把本次 drain 的事件入账；`setup()` 清空；`StoryWorldAdapter.reset_chapter()` 记本章起点（已入账 + 尚未 drain） | 只允许 drain_events 入账；`event_count` 只统计本章起点之后的事件；kind 采用 `BattleEvent.kind_name`（`SKILL`/`ACTION`/`DAMAGE`/`EVACUATED`/`TARGET_DESTROYED`…）；归属 tag：`TARGET_DESTROYED`=触发槽位（main/secondary/melee），新技能事件=skill_id；重置/换章不得把上一章未 drain 事件算进新章 | test_event_count_trigger / test_story_runner / test_story_digest / test_ui_battle_scene_flow |
| 初始 Hediff 挂载（军事演习等） | `BattleScenario._pending_start_hediffs`（装配期暂存，不是战斗状态；真正状态落在 `UnitState._hediffs`） | `BattleScenario._apply_units` 解析条目 `start_hediffs` → `make_session()`（初始单位）/ `spawn_unit()`（波次）调 `_apply_start_hediffs_for()` 通过 hediff_lookup 挂到 UnitState；缺 lookup / 未知 id → errors + push_error | 只认关卡/波次单位条目字段（不写进单位配置）；同一 Hediff max_stacks 按 Hediff 规则；守卫 ARCH_GUARD 检查 11（引用必须存在）+ test_t8_enemies | test_t8_enemies / test_architecture |
| 角色技能每场次数（uses_per_battle） | `UnitState._skill_uses`（既有所有者；装备授予与角色技能共用） | `BattleScenario.character_skills_of()` 首次解析后对 `uses_per_battle>0` 的 active 技能 `grant_skill`；动作成功时 `consume_skill_use`；随 UnitState.to_dict 存档 | 每场只减不恢复（新战斗重建 scenario 时重置）；AI/UI 统一读 `skill_uses_left`（-1=不限/未授予，0=已用完）；技能数据是唯一来源，动作不写死次数；守卫 test_t8_enemies / test_character_skills | test_t8_enemies / test_character_skills |
| 新敌人 AI（炮手/塔卫/异变者/幽灵） | `AiSkillPicker` / `AiSkillActions` / `AiDriver`（纯决策与提交，不持有战斗状态）；`AiWeights` + `data/ai/profiles/*.json` + `AiStyleRegistry` 模块 | 决策产出 `AiDecision.Kind.SKILL_AREA/BASH/ROCKET/SHIELD`（纯值）；执行统一提交 `AreaStrikeCastAction` / `ShieldBashAction` / `RocketBurstAction` / `SelfShieldAction` / `HediffSelfAction`；站位由 profile 权重+style 模块决定 | 不在 TacticalAi/AiDriver 写 if unit_id；新数据面与调参全部在 profile JSON + `AiWeights`；幽灵显形逃跑由 style `flee_when_revealed()` 通用扩展点触发；守卫 test_t8_enemies / test_ai_style / test_tactical_ai | test_t8_enemies / test_ai_brain / test_tactical_ai / test_enemy_skills |
| 训练假人 / 脚本待机单位（scripted_idle） | `UnitState._scripted_idle`（唯一标记；数据 = 关卡 `script.idle_units`，`BattleScenario._apply_units` 装配期一次性标记） | `BattleScenario._apply_units` 按 `script.idle_units` 调 `set_scripted_idle(true)`；`TurnManager` 过滤行动轴；`BattleSession.clear_context()` 的 `enemies_alive` 过滤 scripted_idle 敌方单位；T12 敌情简报须同源排除 | 标了 scripted_idle 的单位不占行动轴、不计入「敌方全灭」（annihilation）；假人仍是 UnitState，不是第二套单位/伤害系统；数据只放关卡 `script.idle_units` | test_vol3_map_level / test_level_clear_rule / test_battle_result / T12 简报守卫 |
| 开场红框（标题卡） | `StoryView._title_card` 节点 + `_title_card_active`（表现层唯一所有者） | 只经剧本动作 `title_card` / `title_card_hide` → BattleStoryHost → `StoryView.show_title_card/hide_title_card`；停留时长由剧本 `wait time` 驱动（数据在剧本） | 可见 ⇔ active；active 时 busy 拦截输入且 `advance()` 空操作；hide_all（章节中止）必收掉；文本只来自剧本数据 | test_vol3_training_mechanics / test_vol3_script / test_story_action_registry / test_story_skip_planner |
| 训练假人脚本射击（scripted_shot） | 无新增持久状态（表现/流程参数每次构造；完成标记走既有 StoryWorldAdapter._flags） | 剧本 `scripted_shot` → BattleStoryHost → StoryActionPort 信号 → BattleScene `_run_story_scripted_shots`；每个 shot 用 `AttackAction`（free_action）携带 `target_profile_override` | 必须走 AttackAction→CombatFireService.resolve_unit→AttackResolver→apply_damage（不另造命中链）；profile = guaranteed_hit + damage + shots=1；每个假人每次一步一射；完成后才 `set_flag`；失败 push_error+Reject+HUD 且不静默 | test_vol3_training_mechanics / test_vol3_script / test_story_action_registry |
| 回合内反击入栈（以牙还牙） | `BattleSession._events` + `_retaliate_cursor`（会话所有者；`RetaliateAction` 入 `director` 栈） | `BattleSession.advance()` 每轮开头，以及 director 返回 WAITING_INPUT 后，各调用一次 `_queue_retaliations()`；有新入栈则继续执行完再停等输入 | 攻击事件在被表现层 `drain_events()` 前必须完成反击入栈；不重复触发（cursor 单调、drain 后清空 `_events` 并归零 cursor）；失败/无被动不静默 | test_vol3_training_mechanics / test_remaining_skills |
| 近战开火靶标槽位（melee） | `BattleTargetIntents.armed_slot`（既有开火瞄准态） + `TargetShotIntent` 纯函数槽位解析 | `TargetShotIntent.weapon_of_slot` 唯切槽；`TargetShotIntent.plan(..., slot_override)`；`BattleTargetIntents.interact_target/try_target_shot` 透传 armed 槽位（BattleIntents 传入）；`TargetShotAction.slot` 记录 main/secondary/melee | armed melee 点靶子必须生成 slot=melee 的 TargetShotAction，TARGET_DESTROYED.tag=melee；没有近战武器时拒绝并给 HUD 文案；AP 规则与主武器一致 | test_vol3_training_mechanics / test_target_shot_los / test_fire_entry_guard |
| 技能特效节点与持续循环（T11） | `SkillEffectLayer` 的子节点 + `BattleFxDirector`（`loop_effects` / `status_effects` / `taunt_effects` / `travel_effects`）—— 纯表现层 | 一次性/区域/飞行物/连接：`BattleFxDirector.present_event`（数据：skill_effects.json 的 `_event_rules`）→ SkillEffectLayer `play/play_area/play_projectile/play_link`；飞行：`sync_flying_effects`；嘲讽/护盾/移动循环：`sync_status_effects`（data：`persistent_taunt` / `persistent_condition` / `travel_loop`）；`stop_travel_loop` 由 MOVED 动画结束触发；自动清理用 WeakRef 定时器 | 不写任何战斗状态；节点必须带 `fx_effect`/`fx_kind` 元数据；飞行落地/嘲讽解除/护盾护甲都 0/移动结束/TTL 到期必须清理；施放 `loop_only`/`skip_cast` 不得创建一次性节点；无映射/缺资源必须 push_warning | test_vol3_effects / test_flying_effects / test_spine_effects / test_ui_battle_scene_flow |
| 飘字事件语义（T11） | `FloatTextLayer`（节点/文本账本） + `FloatTextComponents.for_event`（纯词表） | `BattlePresenter.play_events` 把 DAMAGE_DEALT 交给 `hud.float_text.on_event`；组件目录对 `DAMAGE_DEALT`（amount>0 且 text 不在 `DAMAGE_EVENT_DEDUP_TEXTS`）出 `-N`；逐发开火仍由 `SHOT_RESOLVED` 出字 | 所有非逐发开火伤害（技能/近战/区域/反击/Hediff）必须出字且只走飘字模块；attack/rocket_burst/opportunist 的汇总 DAMAGE_DEALT 不得与逐发 SHOT_RESOLVED 双跳；0 伤害不出字 | test_float_text_layer / test_vol3_effects |
| 高难度关卡标记 / 剧本待机名单（T12） | `LevelContract.difficulty`（normal/hard，来自关卡 JSON 顶层 difficulty；缺省 normal）与 `LevelContract.idle_unit_ids`（来自 script.idle_units） | `LevelContract.load_from_dict` 解析 + `_validate` 拒绝非法难度；`is_high_difficulty()` 唯一判定；`is_high_difficulty_file(path)` 只读文件走同一套契约；`LevelContract` 读取 `script.idle_units` 与 BattleScenario 标记 scripted_idle 使用同一原始字段 | 合法性：difficulty 只允许 normal/hard；高难度 UI 行为（选关红卡/发光、选人警告、敌情简报按钮）只读 `difficulty == "hard"`，不读 campaign 文案；idle_unit_ids 与地图 script.idle_units 一致；敌情简报排除 idle_unit_ids（所有假人同源排除） | test_vol3_difficulty_ui / test_party_builder / test_level_select_page / test_party_select_page / test_vol3_map_level |
| 敌情简报（T12） | `EnemyBriefing`（纯数据：从 LevelContract 自动统计）+ `PartySelectPage._briefing_overlay/_briefing_label/_briefing_data`（仅高难度创建的表现控件） | `EnemyBriefing.build(contract)` 只读 units/waves：初始非待机 ENEMY + 全部波次 ENEMY 按首次出现顺序统计；量词由人数阈值唯一映射；Inscribed/BOSS 两个威胁布尔；`PartySelectPage._open_briefing/_close_briefing` 唯一开关（按钮 pressed 接入；生成失败 push_error+Reject.warn+status 双通道） | 仅高难度存在警告/简报按钮/弹层（普通关为 null）；弹层文本 == EnemyBriefing.text；关闭隐藏；空契约/无敌人 ok=false 且 error 非空不静默；统计不写死关卡/敌人名；假人不计入 | test_vol3_difficulty_ui |

## 改到某份状态时必须先跑的套件（10 秒级预警）

| 改到 | 先跑 |
|---|---|
| 位置 / 走位 / 演出 | test_ui_cinematic_runner, test_ui_battle_scene_flow |
| 技能栏 / 选中 / 点击 | test_ui_hud_layout, test_ui_battle_click_router, test_ui_battle_scene_flow |
| 开火瞄准态（绿框+绿三角） | test_skill_aim_toggle, test_weapon_range_hover, test_story_tutorial_flow |
| 音乐 | test_bgm |
| 存档 / 读档 | test_save_ui_restore, test_save_random_parity, test_pause_menu_save |
| 敌人意图 | test_enemy_intent_icon |
| 章节归属 / 内容族登记（volume） | test_volume_audit, test_content_pipeline |
| 章节指纹 / 资产与全局数据摘要 / 基线 | test_volume_fingerprints, test_volume_baselines |
| 共享层代码（依赖方向 / 章字面量） | test_architecture.mjs（`ARCH_GUARD`，已并入全量） |
| 资产归属 / 跨卷资产引用 | test_volume_audit |
| 内容族登记（新增一族） | test_volume_audit, test_layer_matrix |
| 剧本改动（台词/动作/等待/SKIP） | test_story_digest, test_story_skip_dialogue, test_story_actions |
| 运行期引用链（单位→技能/装备/反应/AI/Hediff） | test_volume_scope, test_ui_battle_scene_flow |
| 开火演出 / 弹道 / 开火门禁 | test_fire_presentation_gate, test_pacing_timing, test_ui_battle_scene_flow |
| 监视 / 反应源登记 | test_overwatch_single_trigger, test_overwatch_scene, test_reaction_modules |
| 敌方小人精灵 / 4 个部队单位外观 | test_enemy_pawns, test_unit_view_culling, test_ui_battle_pawn_sprite |
| Hediff 回合开始修正 / AP 上限 | test_hediff_ap_max, test_hediff_and_unit, test_turn_manager |
| 入场护盾 / 技能盾上限 | test_shield_init, test_hediff_and_unit, test_ui_passive_skills |
| 失衡移动（击退/牵引） | test_displacement, test_remaining_skills, test_terrain_direction_range |
| 不可被攻击 / 显形 / 无实体固定伤害 | test_ghost_veil, test_hediff_and_unit, test_ui_battle_scene_flow |
| 延迟区域轰炸 / 待落弹 / 预警层 | test_area_strike, test_ui_battle_scene_flow, test_save_random_parity |
| 剧本事件账本 / event_count 触发器 | test_event_count_trigger, test_story_runner, test_story_digest, test_target_shot, test_ui_battle_scene_flow |
| 新角色技能（安妮西娅 / 马克西姆） | test_anisya_skills, test_maxim_skills, test_anisya_maxim_ui_click, test_character_skills, test_content_pipeline, test_ui_battle_scene_flow |
| 新敌人 T8（炮手/塔卫/异变者/幽灵 + 军事演习/迷茫） | test_t8_enemies, test_ghost_veil, test_hediff_ap_max, test_shield_init, test_area_strike, test_displacement, test_content_pipeline, test_enemy_skills, test_ai_style, test_tactical_ai |
| 关卡清场判定 / 训练假人（scripted_idle 敌方不计胜负） | test_vol3_map_level, test_level_clear_rule, test_battle_result, test_content_pipeline, test_volume_audit |
| 剧本动作（title_card/scripted_shot）/ 开场红框 / 假人 2×2 射击 | test_vol3_script, test_vol3_training_mechanics, test_story_action_registry, test_story_skip_planner, test_ui_battle_scene_flow |
| 回合内以牙还牙 / 反击入栈时机 | test_vol3_training_mechanics, test_remaining_skills, test_ui_battle_scene_flow |
| 靶场开火槽位（melee） | test_vol3_training_mechanics, test_target_shot_los, test_target_shot, test_fire_entry_guard |
| 技能特效/持续循环（T11） | test_vol3_effects, test_flying_effects, test_spine_effects, test_ui_battle_scene_flow, test_anisya_maxim_ui_click |
| 飘字事件语义（DAMAGE_DEALT 收口） | test_float_text_layer, test_vol3_effects, test_ui_battle_scene_flow |
| 高难度关卡 UI（difficulty / 红卡 / 选人警告 / 敌情简报） | test_vol3_difficulty_ui, test_level_select_page, test_party_select_page, test_party_builder, test_campaign_progress |
| vol3 资源导入与资产归属（BGM ogg / settle 背景 / 敌人头像） | test_vol3_assets, test_volume_audit, test_content_pipeline, test_vol3_script, test_bgm |
| vol3 真实点击全流程 / 训练状态快照往返（T14） | test_vol3_click_flow, test_vol3_training_persistence, test_vol3_training_mechanics, test_vol3_difficulty_ui, test_vol3_script |

> 全量仍以 `game/tools/run_all_tests.ps1`（8 路并行 ≈90s）为准；这张表只决定**先跑哪一组**。