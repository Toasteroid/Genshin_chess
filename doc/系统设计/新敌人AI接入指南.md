# 新敌人 AI 接入指南（P5 固化）

> 适用范围：方案一「分层效用 + 承诺与角色协同」完成后的全部新敌方单位。
> 核心原则：**规则公用，内容私用**。一个新敌人如果只用既有武器/技能/AI 行为，就只改数据 JSON，不新增任何生产 GDScript；行为差异只能来自数据（tactical / ai_profile）、角色与既有原语，禁止在 scripts/core/ai 写单位特例。
> 参考实现与机械守卫：tests/fixtures/ai_new_enemy_probe.json、tests/test_ai_new_enemy_onboarding.gd、game/tools/tests/test_architecture.mjs。

## 1. 三步接入

1. **复制单位 JSON**：在 data/units/ 下新建 <config_id>.json（可复制同定位既有敌人，例如 fatui_7thguard_captain.json），修改 id（必须与文件名一致）、name / name_en、pressure（≤16 字，一句话写清唯一主导压力）、volume（shared 或本章 volN）。
2. **只复用既有装备/技能/美术**：equipment.main / side 引用 data/weapons/ 既有武器；skills 引用 data/skills/ 既有技能（字符串 ID）；avatar / pawn 复用既有资源；ai_profile 填既有 profile（默认 default）。若确实需要全新机制，按“新机制接入”另立公用模块，不写单位专属代码。
3. **填写 tactical 块（敌方必须）**：决定它在小队里的角色倾向与站位/保护/侧翼偏好；随后在关卡 units/waves 里引用 config，跑校验与测试。

## 2. 单位 JSON 模板（敌方）

{
  "volume": "shared",
  "id": "my_new_enemy",
  "name": "新敌人名称",
  "name_en": "New Enemy",
  "side_hint": "enemy",
  "role": "shield",
  "avatar": "fatui_7thguard_captain",
  "rank": "Elite",
  "weapon_hint": "fatui_rifle",
  "level1": { "HP": 9, "SPEED": 4, "SHOOT": 0.65, "STRIKE": 0.65, "WILL": 0, "MOTIVE": 85 },
  "level2": { "DEF": 7, "SHOOT_DIM": 0, "STRIKE_DIM": 0, "ARMOR": 0, "SHIELD": 0, "DMGMUL": 0, "DMGPLUS": 0 },
  "level3": { "shield_skill_cap": 0, "shield_charges": 0, "is_cryo_awake": false },
  "equipment": { "main": "fatui_rifle", "side": "fatui_pistol", "armor": null, "gear": null },
  "skills": ["fatui_7thguard_defense"],
  "pawn": { "body": "res://assets/ui/pawns/enemy/done/fatui_7thguard_captain_body", "head": "...", "apparel": "...", "tints": { "body": "#F1D9C6" } },
  "schema_version": 1,
  "pressure": "保护高价值目标",
  "ai_profile": "default",
  "tactical": {
    "tags": ["ranged", "leader"],
    "role_fit": { "protector": 1.0, "anchor": 0.3 },
    "behaviors": { "prefer_band": [0.35, 0.95], "charge_pull": 0.2, "flank_affinity": 0.15, "anchor_affinity": 0.45, "self_preservation": 0.35, "protect_priority": 0.9 },
    "threat_priority": 0.65
  }
}

说明：上面是模板示意，真实接入时 pawn 路径等从被复制的既有单位 JSON 沿用；玩家角色不强制 tactical（当前 15 个玩家角色没有 tactical），敌方单位缺 tactical 或为空会被 ContentValidator 与 ARCH_GUARD 直接拒绝。

## 3. tactical 字段速查（真实数据口径）

- **tags**（合法值来自 data/ai/roles.json，不得自创）：ranged、melee、artillery、fragile_high_value、leader、support、control、ghost、beast、scripted_idle。
  - fragile_high_value：高价值目标（例如炮兵），会触发小队自动补 protector 槽位与护卫行为；short_label 显示「<角色> 被护卫」。
- **role_fit**（角色 ID 必须在 data/ai/roles.json 登记，值域 0.0~1.0）：vanguard（先锋）、fire_support（火力支援）、flanker（侧翼）、anchor（锚点）、protector（护卫）、artillery（炮兵）。没有写到的角色按 0 处理。
- **behaviors**（键固定，值域 0.0~1.0；prefer_band 为空数组或 [low,high] 且 0≤low<high≤1）：
  - prefer_band：偏好射程带（与目标距离/射程的归一化区间）；
  - charge_pull：先锋亲和（冲脸倾向）；
  - flank_affinity：侧翼亲和；
  - anchor_affinity：锚点亲和（固守/掩体）；
  - self_preservation：自保/拉远倾向；
  - protect_priority：护卫亲和（HVT 存在时更愿意担任 protector）；
  - melee_bias：近战副武器偏好（主武器远程时是否倾向近战评估，如政委）。
- **threat_priority**：0.0~1.0，敌方集火/威胁排序权重（默认 0.5）。
- **enabled_primitives**（可选）：只允许 data/ai/roles.json 已登记原语，且不能越权启用；具体 schema 校验见 scripts/systems/ai/ai_tactical_schema.gd 与 ai_tactical_resolver.gd。
- **ai_profile**：从 data/ai/profiles/ 选既有权重 profile（default / fatui_blizzard_artillery / fatui_ghost / fatui_mutant / fatui_towerguard 等）；按需新建 profile 也只是数据文件，仍不得写单位 ID 分支。

## 4. 组合示例：新敌人如何自动获得角色与协同

tests/fixtures/ai_new_enemy_probe.json 演示了零生产脚本接入：
- probe_unit（id=ai_probe_warden）只改数据：复用 fatui_rifle/fatui_pistol 与 fatui_7thguard_defense；tactical 写 role_fit.protector=1.0、tags=[ranged,leader]、behaviors.protect_priority=0.9。
- 场景中同时放入既有 fatui_blizzard_artillery（fragile_high_value HVT）与既有锚点/火力支援/先锋；真实协调器在 HVT 存在时自动选择护送指令、自动补 protector 槽位：新敌人被分配为 protector（短标签「护卫」），既有炮兵为 artillery（短标签「炮兵 被护卫」），护卫对象包含炮兵；新敌人真实回合能通过统一 AiDriver 提交合法决策。
- 同单位在不同编队会自动换角色：新敌人的 role_fit 只偏向 protector；若无 HVT 或护卫槽位不需要，它会按剩余槽位/其他 role_fit 回退到合法角色，不需要改脚本。

## 5. BOSS / 固定循环 / 特殊机制怎么接

- **固定行动循环**：在单位 JSON 顶层声明 action_cycle（技能 ID 数组，例如既有 BOSS 用法）；AiDriver 按单位 action_cycle_cursor 数据驱动，不在 scripts/core/ai 写单位名/ID/数字 unit_id 分支。新增循环形态只允许扩展公用技能执行模块。
- **特殊被动/反应**：走 data/hediffs、data/reactions 与公用模块，不在 core/ai 写 if config_id == ...。
- **通用新机制**：在 scripts/core/ai 或 scripts/systems/combat 新增公用模块 + 注册表条目 + 单元/真实场景守卫；新机制须数据声明启用，不写单位特例。
- **禁止**：scripts/core/ai 出现单位 config_id、单位名、数字 unit_id 分支字面量；重新引入 ai_style / AiStyleRegistry / AiSquadIntent / AiSquadPlanner / squad_intent_enabled（ARCH_GUARD 零豁免直接红）。

## 6. 校验与测试命令（Windows 示例）

在 game/ 目录下：

1. 内容校验（含敌方 tactical 强制与全量单位/技能/武器/profile/地图校验）：
   godot --headless --path game -s res://tests/test_content_pipeline.gd
   - 失败时按报错修 JSON：常见报错见 §7。
2. 机械守卫（禁止单位特例/旧面、要求敌方 tactical 存在与角色引用合法）：
   node tools/tests/test_architecture.mjs
3. 新敌人零特例探针（仅数据夹具，不写生产单位也可验证流程）：
   godot --headless --path game -s res://tests/test_ai_new_enemy_onboarding.gd
4. AI/内容相关回归（建议全跑）：
   godot --headless --path game -s res://tests/test_ai_tactics_data.gd
   godot --headless --path game -s res://tests/test_ai_role_assignment.gd
   godot --headless --path game -s res://tests/test_ai_coordination.gd
   godot --headless --path game -s res://tests/test_ai_p4_evidence.gd
   godot --headless --path game -s res://tests/test_ai_readability.gd
5. 进入真实关卡/编队后（若有新单位进入正式内容），按计划跑：
   - 关卡归属/内容审计：tools/check_volumes.ps1 -Scope content（如新增/修改内容归属）；
   - 基线：若新增正式单位进入内容，按项目流程重签受影响的 volume_fingerprints / volume_digest / battle_flow_10 并记录；纯测试夹具不重签；
   - 全量：tools/run_all_tests.ps1；另跑 flow_snapshot compare、run_digest.ps1 与 test_doc_integrity。

## 7. 常见校验报错与修法

| 报错 | 原因 | 修法 |
|---|---|---|
| 敌方单位缺少 tactical 块（P5 强制…） | side_hint=enemy 但无 tactical / 空对象 | 补 tactical（至少合法 tags/role_fit/behaviors 组合） |
| role_fit 含未知角色 X | 角色 ID 不在 data/ai/roles.json | 改成登记角色之一：vanguard/fire_support/flanker/anchor/protector/artillery |
| tags 含未知标签 X | 标签不在 roles.json tags 列表 | 用合法标签；不要自创标签 |
| behaviors 未知键 X | 拼错或未登记 behavior | 用 §3 的键；新 behavior 需先登记 schema/解析/评分并加测试 |
| behaviors.protect_priority 必须在 [0.0,1.0] | 权重越界 | 调整到 0~1；prefer_band 同样按区间规则 |
| 单位缺 pressure | 没有一句话压力描述 | 补 pressure（≤16 字，唯一主导压力） |
| 单位 id 与文件名不一致 | 文件名与 id 不同 | 改文件名或 id 保持一致 |
| 内容缺 volume 归属 | 未写 volume 或写错 key | 顶层加 "volume": "shared" 或本章 volN |
| 内容 volume 未在 manifest 登记 | volume 写了未登记卷名 | 用 manifest 已登记卷名（shared/vol1…vol5） |
| 单位武器/技能/profile 不存在 | 引用不存在的 ID | 改用既有 ID 或补齐对应内容文件（技能需独立 data/skills/<id>.json） |

## 8. 接入完成检查清单

- [ ] 只改数据/内容（无需新增生产 GDScript）；若新增了机制，已按公用模块+注册表+守卫流程落地并在 PR/提交说明列出。
- [ ] 敌方单位有合法 tactical 块；tags/role_fit/behaviors/threat_priority 均通过 ContentValidator。
- [ ] test_content_pipeline、test_ai_new_enemy_onboarding、test_ai_tactics_data、test_ai_role_assignment、test_ai_coordination、test_ai_p4_evidence 全绿；ARCH_GUARD 通过。
- [ ] 真实场景能看到角色短标签与定位行为（如炮兵被护卫/护卫/侧翼/锚点），与既有单位协同（保护/集火/侧翼）正常。
- [ ] 若有正式内容进入 data/units 或地图：volume/归属与内容审计通过；按需重签基线；全量门禁与手测清单通过。
- [ ] 旧面（ai_style/AiStyleRegistry/AiSquadIntent/AiSquadPlanner/squad_intent_enabled）没有重新出现；core/ai 没有单位特例字面量。

## 9. 相关文档

- 方案一落地步骤：[敌人AI系统重构落地步骤_方案一.md](敌人AI系统重构落地步骤_方案一.md)
- P5 修改思路与结果：[P5_新敌人零特例接入与收尾_修改思路.md](../../AI升级执行文档/P5_新敌人零特例接入与收尾_修改思路.md)
- P1 数据层与 P3 协同原语：[P1_数据层与持久状态骨架_修改思路.md](../AI升级执行文档/P1_数据层与持久状态骨架_修改思路.md)、[P3_小队协调器与协同原语_修改思路.md](../AI升级执行文档/P3_小队协调器与协同原语_修改思路.md)
- 手测清单：[手测清单.md](../关卡说明/复仇者们/手测清单.md)


## 10. P5 落地验证记录（2026-12-31）

- 探针测试 tests/test_ai_new_enemy_onboarding.gd：29/0（合法 fixture 校验 0 错、真实场景自动 protector/炮兵被护卫/护卫对象与详情、真实回合提交合法决策、非法角色/behavior/缺 tactical/缺 volume 反向报错、玩家不强制 tactical、注入可清理）。
- ContentValidator：test_content_pipeline 19/0，validate_all() 仍全绿；敌方缺 tactical 强制报错文案已生效。
- ARCH_GUARD：node tools/tests/test_architecture.mjs 25/0（AI 规则零豁免；合成违规自检 + 临时违规文件先红后绿）；scripts/data 旧 AI 术语命中 0。
- 真实场景样例截图：[P5_新敌人接入样例.png](../AI升级执行文档/P5_新敌人接入样例.png)（--mode=probe；新敌人「护卫」保护既有炮兵「炮兵 被护卫」，详情/评分展开；已视觉复核）。
- 完整终验：SUITES=351 / TOTAL=11936 / FAILSUITES=0（WALL 149.1s）；ARCH/FRESH/COMMIT=PASS；SMOKE_EXIT=0；调度器 122/0；文档完整性 39/0；P0 复跑与基线逐项一致（fairy/winter/vol4）；battle_flow_10 71/0；volume_digest 15/15 PASS；基线不重签。详见 [P5 修改思路与结果](../AI升级执行文档/P5_新敌人零特例接入与收尾_修改思路.md)。
