# STATE_OWNERS — 可变状态的所有权与不变量

> 规则（AGENTS §8.3 的落地版）：**每份可变状态只有一个所有者；其它人只读。**
> 改动前先查这张表；表里没有的状态 = 先登记再改。
> 每条都要能回答：谁写、读到什么不变量、哪组套件守着它。

| 状态 | 唯一所有者 | 写入入口 | 不变量 | 守卫套件 |
|---|---|---|---|---|
| 单位逻辑格 | GridState | place_unit / remove_unit | 同一格只有一个占用；落格失败必须返回 false | test_grid_state / test_bigmap_combat_parity |
| 小人视觉位置 | BattleUnitViews | sync_positions / move_view | 静止时 position == 格心；**被抱者除外** | test_ui_cinematic_runner |
| 被抱关系 | UnitView（抱人者） | carry / release_carried | 被抱期间位置归抱人者；释放必须在同一原语里归位 | test_ui_cinematic_runner |
| 技能栏 / 角色技能面板 / 顶部信息栏的显示对象 | session.current_unit() | _refresh_skill_bar（唯一入口） | 永远显示当前单位，不接受陈旧 actor | test_ui_hud_layout |
| 当前音乐 | BgmPlayer（root 常驻） | play_spec / stop | 换场景必须有人显式重置；同一首不重播 | test_bgm |
| 开火交互（点两次才开火） | BattleTargetIntents.interact_target / on_click | 敌人(TARGET_ENEMY/CONFIRM) 与 靶子(INTERACT) **共用同一段两段式**；armed 只决定武器，不决定点几次 | test_skill_aim_toggle / test_skill_aim_target / test_story_tutorial_flow |
| 开火瞄准态（armed + locked） | BattleTargetIntents | arm_fire / lock / disarm（唯一入口） | armed 非空 ⇔ 绿框 + 绿三角；locked 决定「点敌人 = 锁定还是开火」；arm 重置 locked，disarm 同时清两者；换人/移动/开火/输入锁/战斗结束必须 disarm | test_skill_aim_toggle / test_weapon_range_hover / test_ui_battle_scene_flow |
| 章作用域（volume_scope） | BattleScene（持有）/ VolumeScope（判定） | 开战前 `_check_volume_scope` 建立；`scenario.volume_scope` 只读 | 一个战斗只允许「本卷 + shared」；越界 = 拒绝开战 + HUD + Reject，绝不跳过单位 | test_volume_scope / test_ui_battle_scene_flow |
| 开发者模式 | DevMode（静态） | set_enabled / reload / is_enabled | 路径用进程级 env（GENSHIN_DEV_CFG），写盘后读回校验；开/关都必须重开游戏后不变 | test_home_dev_mode |
| SKIP | StoryView.refresh_skip_visibility（显示）/ BattleStoryHost.skip（语义） | 显示=DevMode.is_enabled()；语义=StoryRunner.skip_chapter() | 未开开发者模式一律不显示、不许跳过；开了=跳下一章节节点（对话中也一样） | test_story_skip_dialogue / test_story_view |
| SKIP 语义 | BattleStoryHost.skip()（唯一分流） | StoryView 只发 skip_requested | 剧情中=跳连续对话段（不换章节）；非剧情=跳章节且需开发者模式；拒绝必须留痕 | test_story_skip_dialogue / test_story_view |
| 点击语义 | ClickRouter（纯函数，只读） | 无（只返回 Result） | 可达空格 = MOVE_TO（UNIT/ATTACK_TARGET 都算） | test_ui_battle_click_router |
| 演出落点 | CinematicRunner._target_cell_of | 只读 pathfinder/grid | 落点必须**可达**（含门感知）；找不到要放宽而不是放弃 | test_ui_cinematic_runner |
| 选择模式 | SelectionState | pick_unit / pick_enemy / clear | 一次只锁一个目标；清空由场景唯一入口 _clear_selection | test_ui_battle_selection_state |
| 暂停状态 | BattleSaveCoordinator | open_pause_menu / resume_from_pause | 任何跳场景前必须解除暂停 | test_pause_menu_save |
| 战斗快照 | BattleSnapshot（只生成，不可变） | capture | 同一局面同一 seed 必须一致 | test_save_random_parity / golden |

## 改到某份状态时必须先跑的套件（10 秒级预警）

| 改到 | 先跑 |
|---|---|
| 位置 / 走位 / 演出 | test_ui_cinematic_runner, test_ui_battle_scene_flow |
| 技能栏 / 选中 / 点击 | test_ui_hud_layout, test_ui_battle_click_router, test_ui_battle_scene_flow |
| 开火瞄准态（绿框+绿三角） | test_skill_aim_toggle, test_weapon_range_hover, test_story_tutorial_flow |
| 音乐 | test_bgm |
| 存档 / 读档 | test_save_ui_restore, test_save_random_parity, test_pause_menu_save |
| 敌人意图 | test_enemy_intent_icon, test_intent_lifecycle |

> 全量仍以 `game/tools/run_all_tests.ps1`（8 路并行 ≈90s）为准；这张表只决定**先跑哪一组**。
