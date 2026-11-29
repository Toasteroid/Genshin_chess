# SCRIPT.md — 脚本档案

> **当前快照：2026-11-28 22:23 · 本文档位于 `doc/20281128_2223/`**（历史快照目录已合并）
>
> 本文档以**单个文件**为粒度，记录本次阶段性开发中产生的脚本。
> 每个条目给出：作用 / 内部实现原理 / 在项目中的位置 / 所属模块 / 对外接口 / 验证方式。
>
> 标记说明：
> - 🆕 本次对话新建
> - 🔀 本次对话移动过位置
> - ♻️ 既有文件，本次未改动（仅列出以便理解上下文）
>
> 统计（2026-11-26 收口）：业务脚本 **135 个 / 16,578 行**（`scripts/**`，不含 addons）+ **75 个测试文件 / 14,086 行** + 工具脚本 **46 个 / 23,393 行**（`tools/`，不进游戏包）；全量 **74 套件 / 4,733 断言**（并行约 16s）。
> 本轮（2026-11-24）新增/变更的文件见文末「九、2026-11-24 地基加固轮」。第五轮新增的表现层与行动类见文末「七、第五轮新增脚本」。

---

# 一、`scripts/shared/` — 数据层叶子（零依赖）

> **铁律：本目录下的脚本不允许有任何项目内引用。**
> 它们被 `systems/*` 与 `core/` 同时依赖，是依赖图的唯一汇点。

## `shared/config_loader.gd` 🔀 ♻️ · 17 行

- **作用**：把 `res://` 下的 JSON 读成 `Dictionary`。
- **原理**：`FileAccess.open` + `JSON.parse_string`，校验解析结果必须是 `Dictionary`，
  失败时 `push_error` 并返回空字典。**不缓存、不持有状态。**
- **位置**：数据层叶子。原本在 `core/`，本次移到 `shared/`，
  因为 `systems/combat/` 的三个注册表都要用它 —— 留在 `core/` 会造成 `combat → core` 反向边。
- **接口**：`static func read_json(res_path: String) -> Dictionary`
- **验证**：被全部 11 个测试套件间接使用。

## `shared/cell_kind.gd` 🆕 · 29 行

- **作用**：格子类型枚举 + 三种属性的判定（是否挡视线 / 是否挡移动 / 是否是掩体）。
- **原理**：纯常量与纯函数。四个类型：

  | 类型 | 挡视线 | 挡移动 | 是掩体 |
  |---|---|---|---|
  | `OPEN` 空地 | ✗ | ✗ | ✗ |
  | `PASSABLE_COVER` 可通过掩体 | ✗ | ✗ | ✓（+20%） |
  | `IMPASSABLE_COVER` 不可通过掩体 | ✓ | ✓ | ✓（探身 +40%） |
  | `BLOCKER` 纯障碍 | ✓ | ✓ | ✗ |

  所有函数接受/返回 `int`（enum 底层类型），**避免 `Callable` 返回值与 enum 强转**。
- **位置**：数据层叶子。曾被短暂放在 `systems/combat/`，因为 `core/grid_state` 也要用，
  最终归入 `shared/`。
- **接口**：`blocks_los(kind) / blocks_movement(kind) / is_cover(kind) / is_valid(kind)`
- **验证**：`tests/test_grid_and_targeting.gd::_test_cell_kind`（12 项）

## `shared/board_metrics.gd` 🆕 · 30 行

- **作用**：棋盘的两套距离度量。
- **原理**：

  | 函数 | 度量 | 用在哪 |
  |---|---|---|
  | `chebyshev` | 切比雪夫 | SPEED 计格、移动、AP |
  | `euclidean_tiles` | 欧氏 **floor** | 射程、命中衰减、LoS 距离 |
  | `is_adjacent8` / `neighbors8` | 切比雪夫 == 1 | 协助撤退、紧邻掩体 |

  斜向 3 格：`chebyshev = 3`，`euclidean_tiles = 4` —— 两种结果，这正是双轨制的意义。
- **位置**：数据层叶子。原本在 `core/`，因为 `core/attack_action` 与
  `core/overwatch_module` 都要用，且不希望这对 `combat` 造成反向依赖，移到 `shared/`。
- **接口**：`chebyshev(a, b) -> int`、`euclidean_tiles(a, b) -> int`、
  `is_adjacent8(a, b) -> bool`、`neighbors8(cell) -> Array[Vector2i]`
- **验证**：`tests/test_core_rules.gd::_test_metrics`（13 项）

---

# 二、`scripts/systems/rng/` — 可存档随机

## `systems/rng/deterministic_rng.gd` 🆕 · 61 行

- **作用**：单一全局确定性随机流，种子与游标可存档。
- **原理**：封装 Godot 的 `RandomNumberGenerator`（它的 `seed` 与 `state` 都是 `int`，可精确恢复）。

  **两个踩过的坑，代码里有注释保留：**
  1. `set_seed` 里**不能**再写 `state = 0` —— 那会把所有种子抹平成同一条序列。
  2. 序列化时 `seed` / `state` **必须存成字符串**。JSON 的数字是 double（53 位有效位），
     而 `state` 是 uint64，直接存数字会静默丢精度，读档后序列完全改变。

  「必中/必不中」的判定（`chance <= 0` 或 `>= 1`）**直接返回、不消耗随机数** ——
  否则「4 格内必中」这类判决会凭空空转序列，导致后续结果错位。
- **位置**：`systems/rng/`，零依赖叶子。
- **接口**：`set_seed(int)` / `roll_float()` / `roll_chance(p)` / `roll_int(min, max)` /
  `to_dict()` / `load_from_dict()`
- **验证**：`tests/test_attributes_and_rng.gd::_test_rng_determinism`、`_test_rng_save_restore`（19 项）

---

# 三、`scripts/systems/combat/` — 纯战斗公式与数据容器

> **铁律：本目录只放公式与数据容器，不持有单位/棋盘状态，不引用 `core/` 与 `ui/`。**
> 需要状态的函数一律用 `Callable` 注入查询（这是避免 `combat → core` 的关键手法）。

## `combat/evasion.gd` 🆕 · 45 行

- **作用**：闪避率。
- **原理**：
  ```
  D% = DEF / (DEF + 40)
  总闪避 = clamp(D% + 掩体加成 − DEF_PEN, min, max)
  ```
  `cover_bonus_for(kind, full, half)` 只做「类型 → 数值」映射，
  **掩体类型由棋盘层判定**，本文件不知道棋盘长什么样。
- **位置**：纯公式，命中链第 2 层。
- **接口**：`defense_evasion` / `total_evasion` / `evasion_multiplier` / `cover_bonus_for`
- **验证**：`tests/test_combat_formulas.gd::_test_evasion`（12 项）。
  `DEF 10/20/30/40 → 20%/33.3%/42.9%/50%` 直接用原文数字断言。

## `combat/hit_chance.gd` 🆕 · 49 行

- **作用**：命中率（命中侧系数 + 距离曲线）。
- **原理**：
  ```
  远程：d ≤ 4 → 1.0；d > 4 → SHOOT^(d−4)
  近战：STRIKE
  最终 = 命中侧系数 × (1 − 总闪避)
  ```
  `range_multiplier_with_profile` 支持武器自定义曲线（`[{max_distance, multiplier}]`），
  超出表覆盖范围时**回退**到标准公式 —— 于是狙击枪只需要覆写近距离那几格。
- **位置**：纯公式，命中链第 1 层。
- **接口**：`tiles_between` / `range_multiplier` / `range_multiplier_with_profile` /
  `ranged_hit_chance` / `melee_hit_chance`
- **验证**：`tests/test_combat_formulas.gd::_test_hit_chance`（17 项），
  含 `SHOOT 0.98 距离 28 → 0.98²⁴ ≈ 0.6158` 的原文断言。

## `combat/damage.gd` 🆕 · 36 行

- **作用**：伤害链 + 碎甲 + 护盾/HP 分摊。
- **原理**：
  ```
  输出端 = ATTACK × (1 + DMGMUL) + DMGPLUS
  最终   = clamp(输出端 × (1 − DIM) − ARMOR, floor, +∞)
  ```
  这个式子是「固定项最后加、永不被乘」的全局规则在伤害上的特例。
- **位置**：纯公式，命中链第 3~5 层。
- **接口**：`output` / `final_damage` / `apply_armor_pierce` / `apply_to_shield_and_hp`
- **验证**：`tests/test_combat_formulas.gd::_test_damage`、`_test_armor_pierce`、`_test_shield_split`（10 项）。
  `8 伤害 / 25% 减伤 / 4 甲 → 2` 是原文例子。

## `combat/shield.gd` 🆕 · 28 行

- **作用**：护盾的合并与扣减。
- **原理**：
  ```
  cap_max    = 所有盾技能上限中的最高值
  shield_new = max(旧盾, min(旧盾 + 给予, cap_max))
  ```
  `max()` 那一层是「技能只能补高、永远不压低护具盾」的实现。
- **位置**：纯公式。
- **接口**：`cap_from(caps)` / `apply_skill_shield(old, grant, cap)` / `absorb(cur, amount)`
- **验证**：`tests/test_combat_rules.gd::_test_shield`（11 项），逐条对应用户给的 8 个用例。

## `combat/will_events.gd` 🆕 · 34 行

- **作用**：士气（WILL）相关公式。
- **原理**：
  ```
  撤退概率 = max(retreat_min, 1 − (retreat_base + WILL上限 × retreat_per_point))
  ```
  三段损失：受伤 / 倒地 / 死亡（倒地基础上追加）。
- **位置**：纯公式。**实际的目击者遍历不在本文件**（见 `core/will_broadcaster.gd`）。
- **接口**：`retreat_chance` / `is_broken` / `loss_on_damage` / `loss_on_downed` / `loss_on_death`
- **验证**：`tests/test_combat_rules.gd::_test_retreat_chance`、`_test_will_losses`（13 项）

## `combat/combat_line_of_sight.gd` 🆕 🔀 · 46 行

- **作用**：Bresenham 视线几何。
- **原理**：标准整数 Bresenham 求「起点到终点经过的所有格」；`has_clear_los` 只检查
  **中间段**（不含两端）是否有阻挡格 —— 射手与目标自己所在的格子不挡自己。
  **阻挡判定通过 `Callable` 注入**，本文件完全不认识 `GridState`。
- **位置**：纯几何。
- **重命名备注**：原名 `line_of_sight.gd` / `class_name LineOfSight` 与
  `addons/ai_perception/line_of_sight.gd` 的全局类名冲突，导致**整个项目解析失败**，
  已改名为 `CombatLineOfSight`。
- **接口**：`cells_on_ray` / `cells_between` / `has_clear_los(from, to, is_blocking: Callable)`
- **验证**：`tests/test_grid_and_targeting.gd::_test_los`（10 项）

## `combat/targeting.gd` 🆕 · 65 行

- **作用**：**可选中性**与**掩体加成**。
- **原理**：
  ```
  可选中 = LoS 畅通  或  目标探身（探身时无视 LoS 阻挡）
  加成   = 不可通过掩体 40%（仅探身时） / 可通过掩体 20% / 无 0%
  「在射线上」= 该格位于 Bresenham 中间段
  多掩体取最高，不叠加
  ```
  这是「绕侧翼能打」的实现：可选中性对**每个攻击者**单独计算，不是目标的静态属性。
- **位置**：纯逻辑，用 `Callable` 查格子类型。
- **接口**：`best_cover_kind(attacker_cell, target_cell, cell_kind_of)` /
  `can_be_targeted(..., target_is_exposed)` / `cover_bonus(..., full, half)`
- **验证**：`tests/test_grid_and_targeting.gd::_test_targeting`（17 项），
  含「全身掩体未探身不可选中」「侧翼可选中」「混合掩体取 40% 而非 60%」。

## `combat/hediff_definition.gd` 🆕 · 47 行

- **作用**：Hediff 的**静态定义**（数据层）。
- **原理**：从 JSON 解析出 `max_stacks / duration_turns / 每层的 flat·percent·multiply /
  tick_damage / cleared_by_crouch / grants_crouch / is_debuff`。
  `grants_crouch` 让「是否蹲伏」由 Hediff 存在性推导，**不另存一份布尔状态**（避免两份真相）。
- **位置**：数据层。
- **接口**：`static from_dict(data)`、字段访问
- **验证**：`tests/test_hediff_and_unit.gd::_test_burning_hediff` 的前 5 项

## `combat/hediff_instance.gd` 🆕 · 94 行

- **作用**：一个挂在单位身上的 Hediff 实例。
- **原理**：持有 `definition + stacks + remaining_turns + source_id`。
  - `reapply()`：没满层就 +1 层，**无论是否满层都刷新 duration**
  - `flat()/percent()`：每层值 × 层数
  - `multiply()`：每层因子 **取幂**（配置写 ×2、2 层就是 ×4）
  - `advance_turn()`：`remaining_turns − 1`，返回是否应移除
- **位置**：逻辑层数据容器，被 `core/unit_state` 持有。
- **接口**：`reapply` / `is_full` / `flat` / `percent` / `multiply` / `tick_damage` /
  `advance_turn` / `to_dict`
- **验证**：`tests/test_hediff_and_unit.gd::_test_burning_hediff`（17 项）
  > 这里修过一个真 bug：`_init` 里写成 `if remaining_turns < 0`（字段初值就是 0），
  > 导致 duration 从未被初始化，燃烧第 1 回合就消失。

## `combat/hediff_registry.gd` 🆕 · 49 行

- **作用**：Hediff 定义表。
- **原理**：读 `data/hediffs/_index.json` 的文件列表，逐个 `from_dict`，按 id 建索引。
- **位置**：数据层。
- **接口**：`load_all(index_path)` / `get_definition(id)` / `has_definition(id)` / `ids()`
- **验证**：`tests/test_hediff_and_unit.gd` 的 `_check("Hediff 定义表加载成功")`

## `combat/weapon_definition.gd` 🆕 · 69 行

- **作用**：武器静态定义（数据层）。
- **原理**：四件套 `attack / def_pen / armor_pierce_rate / armor_pierce_sum`
  ＋扩展字段 `kind / max_range / ammo_cap / burst / accuracy_profile / effects`。
  特效查询用 `has_effect(kind)` + `effect_value(kind, key, default)`，
  **新增特效种类不需要改本文件**。
- **位置**：数据层。
- **接口**：`static from_dict`、`is_melee` / `has_infinite_ammo` / `has_effect` / `effect_value`
- **验证**：`tests/test_attack_resolver.gd::_test_weapon_definitions`（15 项）

## `combat/weapon_state.gd` 🆕 · 76 行

- **作用**：一把武器在战斗中的**实例状态**（当前弹匣）。
- **原理**：按 A-08，弹药是**武器实例**的状态，不是单位属性 —— 换武器时整体替换，弹药自然复位。
  `available_shots() = min(burst, ammo)`，所以弹匣只剩 1 发时三连发只打 1 发。
  `ammo_cap == 0` 视为无限（近战），`spend()` 返回 0。
- **位置**：逻辑层，被 `core/attack_action`、`core/overwatch_module` 使用。
- **接口**：`can_fire` / `available_shots` / `needs_reload` / `spend` / `reload` / `to_dict`
- **验证**：`tests/test_attack_resolver.gd::_test_weapon_state`（16 项）

## `combat/weapon_registry.gd` 🆕 · 47 行

- **作用**：武器定义表 + 按 id 造满弹实例。
- **原理**：与 `hediff_registry` 同构。
- **位置**：数据层。
- **接口**：`load_all` / `get_definition` / `has_definition` / `create_state(id) -> WeaponState`
- **验证**：`tests/test_attack_resolver.gd` 的 `_check("武器定义表加载成功")`

## `combat/combat_balance.gd` 🆕 · 64 行

- **作用**：`data/combat/balance.json` 的**强类型视图**。
- **原理**：把嵌套字典解析成具名字段，避免下游写
  `data["evasion"]["defense_softness"]` 这种字符串链。
  公式本身仍然只接受参数，不读文件。
- **位置**：数据层，被 `core/*` 与 `core/overwatch_module` 使用。
- **接口**：`static from_dict` / `static load_from(path)`
- **验证**：全部涉及数值的测试都通过它取参数。

---

# 四、`scripts/core/` — 状态所有者与编排

> `core/` 是依赖图的最上层，可以依赖 `shared/` 与 `systems/*`；**禁止依赖 `ui/`**。

## 4.1 状态所有者

## `core/attribute_set.gd` 🆕 · 198 行

- **作用**：**属性的唯一持有者与聚合器**（三层属性 + 三种修饰）。
- **原理**：
  ```
  最终值 = 基础 × Π(连乘) × (1 + Σ百分比) + Σ固定
  ```
  - 修饰以「来源 ID」为单位登记（一个 Hediff / 一件装备 = 一个来源），
    过期时**整份移除并重算**，不做减法回滚
  - 三级属性：数值型参与聚合（支持技能加减乘除），非数值型原样存 `Variant`
  - `get_final_int` 取整前 **snap 到 1e-6**，消除 `100×1.15 = 114.9999…` 的表示误差
- **位置**：`core/`，被 `core/unit_state` 持有。
- **接口**：`set_base` / `get_base` / `set_resource` / `get_resource` /
  `set_modifier(id, flat, percent, multiply)` / `remove_modifier` / `get_final` / `get_final_int`
- **验证**：`tests/test_attributes_and_rng.gd::_test_third_level`、`_test_aggregation_order`、
  `_test_source_lifecycle`、`_test_attribute_serialization`（29 项）

## `core/grid_state.gd` 🆕 · 164 行

- **作用**：**棋盘状态的唯一所有者**（格子类型 + 单位占用）。
- **原理**：两份稀疏字典 + 一份反向索引：
  ```
  _cell_kinds : Vector2i -> int(CellKind)
  _occupants  : Vector2i -> unit_id
  _unit_cells : unit_id -> Vector2i
  ```
  未登记的格子视为 `OPEN`。`is_walkable_for(cell, mover, occupant_blocks: Callable)`
  让「倒地者可被队友穿过」这条规则由调用方注入，本类不写死。
  全字段可序列化（`Vector2i` 拆成 `[x, y]`），因为**战斗中可以存档**。
- **位置**：`core/`。**不拥有**单位 HP/AP/WILL/Hediff。
- **接口**：`set_cell_kind` / `get_cell_kind` / `is_terrain_walkable` / `is_los_blocking` /
  `cell_kind_at`、`place_unit` / `remove_unit` / `get_occupant` / `get_cell_of`、
  `is_walkable_for`、`to_dict` / `load_from_dict` / `duplicate_state`
- **验证**：`tests/test_grid_and_targeting.gd::_test_grid_state`、`_test_serialization`（26 项），
  含一次 **JSON 往返**后状态完全一致。

## `core/unit_state.gd` 🆕 · 456 行

- **作用**：**单个单位的可变状态唯一所有者** —— HP / AP / WILL / 护盾 / Hediff / 倒地 / 撤离 / 监视。
- **原理**：
  - `setup(unit_id, side, config)` 接收完整单位配置（`level1 / level2 / level3 / equipment`）
  - `apply_damage()` 走「护盾 → HP」，HP 归零时按阵营分流：
    **敌方立刻死；我方进入倒地并免疫后续伤害**
  - `apply_armor_pierce()` 维护累计值 `_armor_pierced`，最多削到护甲为 0
  - `advance_hediff_turns_by_one()` 实现「① 结算 → ② 递减 → ③ 移除」
  - `is_crouched()` **由 Hediff 存在性推导**，不另存布尔（避免两份真相）
  - 全字段可序列化，Hediff 通过 `definition_lookup: Callable` 在载入时重建
- **位置**：`core/`。**不拥有**棋盘位置（那是 `GridState`）。
- **接口**：大量 getter ＋ `setup` / `assign_equipment` / `apply_damage` / `apply_direct_hp_loss` /
  `heal` / `reconcile_hp_to_max` / `enter_downed` / `advance_downed_turn` / `evacuate` /
  `begin_retreat` / `begin_turn` / `set_ap` / `spend_ap` / `change_will` /
  `apply_skill_shield` / `apply_hediff` / `advance_hediff_turns_by_one` /
  `apply_armor_pierce` / `to_dict` / `load_from_dict`
- **验证**：`tests/test_hediff_and_unit.gd::_test_unit_from_config`、`_test_hp_cap_drop`、
  `_test_damage_and_shield`、`_test_downed`、`_test_enemy_death`、`_test_unit_serialization`（51 项）
  > 修过的 bug：`_handle_zero_hp` 原本只设置返回值、没立刻置 `_is_downed`，
  > 存在「HP=0 但 `is_active()` 仍为真」的窗口。

## 4.2 行动经济与回合

## `core/ap_economy.gd` 🆕 · 70 行

- **作用**：AP 代价模型。
- **原理**：`Cost` 内部类（`ap / consumes_all / ends_turn / impossible`），
  提供五个工厂：`all_remaining()` / `reload_cost()` / `minor_action_cost()` /
  `move_cost(distance, speed)` / `free_action()`。
  **先校验后扣减**由 `can_purchase()` + `ap_after()` 两个纯函数保证。
  `move_cost` 的四档：`0 → 免费`、`≤SPEED → 1 AP`、`≤2×SPEED → 全部+结束`、`超出 → impossible`。
- **位置**：`core/`，被 `core/unit_state`、`core/attack_action`、`core/overwatch_module` 使用。
- **接口**：`Cost` 类 + `can_purchase(ap, cost)` / `ap_after(ap, cost)`
- **验证**：`tests/test_core_rules.gd::_test_move_cost`、`_test_action_costs`（39 项）

## `core/turn_order.gd` 🆕 · 47 行

- **作用**：行动轴排序（纯函数）。
- **原理**：严格弱序比较器
  ```
  MOTIVE 降序 → 同值我方优先 → 同阵营同值按 ID 升序
  ```
  条目字段固定为 `unit_id / motive / is_player / ref`，用 `make_entry()` 集中构造，
  避免各调用点拼错字段名。
- **位置**：`core/`。
- **接口**：`make_entry` / `sort_entries` / `is_before`
- **验证**：`tests/test_combat_rules.gd::_test_turn_order`（6 项），
  含「打乱输入后顺序不变（确定性）」。

## `core/turn_manager.gd` 🆕 · 191 行

- **作用**：**大回合 / 行动轴 / AP 刷新 / 胜负** 的唯一所有者。
- **原理**：
  - `begin_round()`：按 MOTIVE 建行动轴，**全场 AP 刷新为 2**
  - `resolve_current()`：跳过已死亡/已撤离的单位，返回当前行动者 ID。
    **这是一个纯查询，不改任何单位状态** —— Hediff 结算、倒地倒计时、WILL 撤退判定
    已搬进 `TurnStartAction`（见 A-18）
  - `end_turn()`：出轴；若之前调用过 `wait()` 则改为**挪到轴末**（而不是弹掉）
  - `wait()`：只**预约**，挪动延迟到 `end_turn()` —— 一条出口，避免「挪过一次又弹一次」
  - `end_turn()` **不清 `on_overwatch`**：监视必须跨过自己的回合保持到敌人回合
- **位置**：`core/`。
- **接口**：`setup` / `begin_round` / `resolve_current` / `end_turn` / `wait` /
  `forfeit_turn` / `maybe_auto_end_turn` / `add_unit_late` / `remove_unit` /
  `is_victory` / `is_defeat` / `action_axis` / `round_number` / `get_unit`
- **验证**：`tests/test_turn_manager.gd`（44 项）

## 4.3 行动栈与插入点

## `core/battle_action.gd` 🆕 · 54 行

- **作用**：所有可被插队行动的基类。
- **原理**：`step()` 每次只做一个**原子步**，返回一个 `InterruptContext`（null = 不开放插队）。
  三个钩子：`interrupt_priority` / `interrupt_motive` / `interrupt_unit_id` 用于插队排序；
  `needs_external_input()` 返回 true 时 `BattleDirector` 会把控制权交回编排层。
- **位置**：`core/`。
- **接口**：`step` / `complete` / `abort` / `is_finished` / `needs_external_input` / `label`

## `core/interrupt_context.gd` 🆕 · 74 行

- **作用**：一个「插入点」的描述。
- **原理**：9 种 `Point` + 主体/对手/起点格/终点格/载荷。
  原子步越细，能插队的时机越多。
- **位置**：`core/`。
- **接口**：`static make(...)` / `static point_name(p)` / `describe()`

## `core/interrupt_source.gd` 🆕 · 15 行

- **作用**：中断源的**最小接口**。
- **原理**：`poll(context) -> Array`。`BattleDirector` 只认识这一个接口，
  **完全不知道任何具体反应类型**。
- **位置**：`core/`。
- **接口**：`priority` 字段、`poll`、`label`

## `core/battle_director.gd` 🆕 · 196 行

- **作用**：**行动栈调度器** —— 回合外插入行动的唯一调度点。
- **原理**：核心循环
  ```
  while 栈非空:
      若栈顶在等外部输入 -> 返回 WAITING_INPUT
      栈顶.step()  -> 得到一个插入点
      先开放插入点（收集所有中断源的行动、排序、压栈）
      再按身份移除已完成的行动
  ```
  **顺序不能颠倒**：先弹栈再开插入点会让「行动 → 插入」退化为 1:1 替换，
  嵌套深度永远不增长（这个 bug 实测撞到 10 万步预算才暴露）。
  三道保险：`DEFAULT_MAX_NESTING = 8`、`DEFAULT_MAX_STEPS = 100000`、
  同一中断源自管一次触发。
- **位置**：`core/`。
- **接口**：`push` / `register_source` / `run` / `run_until_blocked` / `step_once` /
  `is_idle` / `has_blocking_action` / `trace` / `RunState` 枚举
- **验证**：`tests/test_battle_director.gd`（19 项），含「被插队行动挂起后从下一原子步继续」
  「插队可中止被插队行动」「嵌套深度上限能截断失控递归」。

## `core/move_action.gd` 🆕 · 82 行

- **作用**：逐格移动行动。
- **原理**：每走 1 格返回一个 `MOVE_TILE` 插入点；开始前发 `MOVE_BEGIN`，完成时发 `MOVE_END`。
  「是否还活着」通过 `Callable` 注入 —— 于是「被监视打死 → 剩余移动取消」不需要任何特判，
  行动自己在下一步 `abort()`。落格也通过 `Callable` 注入，因此本类不依赖 `GridState`。
- **位置**：`core/`。
- **接口**：`_init(unit_id, path, on_enter, is_alive, motive)`、`tiles_done` / `tiles_total`
- **验证**：`tests/test_battle_director.gd`、`tests/test_battle_session.gd::_test_overwatch_interrupt`

## `core/reaction_module.gd` 🆕 · 82 行

- **作用**：回合外行动的**模块基类**。
- **原理**：子类只需回答五个问题：
  `module_id()` / `reaction_points()` / `ap_policy()` / `can_trigger()` / `build_actions()`。
  基类的 `poll()` 按「插入点过滤 → AP 政策校验 → 子类判定 → 产出行动」统一编排。
  三档 `ApPolicy`：`NONE` / `ALL_REMAINING` / `REQUIRE_FULL`。
  **倒地/死亡/已撤离的单位不能开任何反应，哪怕政策是 NONE**（这里修过一个缺陷）。
- **位置**：`core/`。
- **接口**：见上 + `ap_policy_allows` / `consume_ap` / `owner_unit`
- **验证**：`tests/test_reaction_modules.gd::_test_ap_policy`、`_test_point_filtering`（13 项）

## `core/overwatch_module.gd` 🆕 · 222 行

- **作用**：**监视** —— 第一个真正的反应模块实例，也是「模块化」是否成立的样板。
- **原理**：
  - `can_trigger` 只做状态判断：射手在监视中 / 有弹药 / 目标是敌人 / 在射程内 / LoS 通
  - `ap_policy = NONE`：**AP 在「开启监视」时已付清，触发开火不再扣**
    （如果放在触发时扣，开启后 AP 已为 0，监视永远打不出来）
  - 内部类 `OverwatchAttackAction` 真正调用 `AttackResolver.resolve_volley`，
    开火后清监视标记、记录结果、返回 `SHOT_RESOLVED` 插入点
  - 内部类 `OverwatchAction` 是「开启监视」这个玩家行动的实现：
    校验 AP → 扣光 → 置监视 → 把模块注册进 `BattleDirector`
- **位置**：`core/`。是「回合外行动模块化」的参考实现。
- **接口**：`OverwatchModule`（模块）+ `OverwatchAction` / `OverwatchAttackAction`（行动）
- **验证**：`tests/test_reaction_modules.gd::_test_overwatch_real_fire`、`_test_overwatch_gating`（11 项）、
  `tests/test_battle_session.gd::_test_overwatch_interrupt`（8 项）

## 4.4 回合动作（B 方案）

## `core/turn_start_action.gd` 🆕 · 116 行

- **作用**：单位回合的**开始**阶段。**从 `TurnManager` 搬过来的三条规则住在这里。**
- **原理**：拆两个原子步
  ```
  step 1：只发 TURN_START 插入点，不改任何状态（让反应技能先响应）
  step 2：① 清上一轮的监视标记
          ② Hediff 结算
          ③ 倒地倒计时递减（倒地那一回合不减）
          ④ WILL 崩溃 -> 概率强制撤退
  ```
  搬进行动栈的理由：这样它们自动获得 `TURN_START` 插入点，反应模块才能挂上去。
- **位置**：`core/`。
- **接口**：`_init(unit, balance, rng, turn_manager, events)`、`result: TurnManager.TurnResult`
- **验证**：`tests/test_battle_session.gd`（间接）、`tests/test_turn_manager.gd::_test_downed_slot`

## `core/unit_turn_action.gd` 🆕 · 50 行

- **作用**：单位回合的**主体**阶段 —— 阻塞点。
- **原理**：`needs_external_input()` 在满足以下全部条件时为 true，否则放行让导演步进：
  ```
  未完成 且 未被请求结束 且 单位可行动 且 AP > 0
  ```
  于是「AP 归零 → 自动结束回合」不需要外部轮询。
- **位置**：`core/`。**这是整个 B 方案唯一的阻塞点。**
- **接口**：`_init(unit)`、`request_end_turn()`
- **验证**：`tests/test_battle_session.gd::_test_basic_flow`、`_test_attack_and_turn_advance`

## `core/turn_end_action.gd` 🆕 · 43 行

- **作用**：单位回合的**结束**阶段。
- **原理**：拆两步 —— 先发 `TURN_END` 插入点，再调 `TurnManager.end_turn()` 出轴。
- **位置**：`core/`。
- **接口**：`_init(unit, turn_manager, events)`

## 4.5 开火与士气

## `core/attack_resolver.gd` 🆕 · 212 行

- **作用**：一次开火的**完整结算编排**。
- **原理**：**只编排、不含公式**（公式全在 `systems/combat/`）。流程见 `RULE.md` §0：
  合法性 → 闪避 → 命中侧 → 护甲快照 → 逐发结算 → 碎甲延迟施加 → 受伤事件。
  - 近战走 `is_melee()` 分支：跳过 LoS 检查、掩体加成恒为 0
  - 武器特效通过 `_effect_damage_bonus()` 折进 `DMGMUL`/`DMGPLUS`
  - 整次开火共用一份 `armor_snapshot`
- **位置**：`core/`（**不是** `combat/`）。理由：它需要 `UnitState`（同属 core），
  放 `combat/` 会造成 `combat → core` 反向边。公式仍 100% 在 `combat/`。
- **接口**：`static resolve_volley(...) -> VolleyResult`；
  `VolleyResult`（`shots / ammo_spent / any_hit / total_hp_damage / armor_snapshot /
  armor_after / armor_pierced / defender_damaged / defender_downed / defender_died /
  combo_available / rejected_reason`）
- **验证**：`tests/test_attack_resolver.gd`（71 项），含三连发、护甲快照、碎甲延迟、
  掩体、连击、四种拒绝条件、端到端互射、RNG 重放一致

## `core/attack_action.gd` 🆕 · 127 行

- **作用**：把 `AttackResolver` 接到行动栈上的「开火」行动。
- **原理**：**先校验 AP 再扣**（`AGENTS.md §3.4`）。结算完把
  `ACTION / DAMAGE / ARMOR_PIERCED / DOWNED / DIED` 事件写进事件队列，
  并通过 `on_damage: Callable` 通知编排层广播士气。
  **整次开火是一个原子步**（R-09 已确认：多发之间不插队）。
- **位置**：`core/`。
- **接口**：`_init(attacker, defender, weapon, cells, exposed, cell_kind_of, balance, rng,
  events, cost, allow_combo)`、`on_damage` 字段
- **验证**：`tests/test_battle_session.gd::_test_attack_and_turn_advance`、`_test_victory`

## `core/will_broadcaster.gd` 🆕 · 60 行

- **作用**：士气（WILL）的**目击广播**。
- **原理**：
  ```
  目击者 = 同阵营、不是自己、未死未撤离、
           欧氏距离 ≤ witness_range、且对该目标的 LoS 畅通
  ```
  `broadcast()` 对每个目击者施加同一个 delta，返回变更清单供上层记事件。
  目击者**不包括自己**。
- **位置**：`core/`。
- **接口**：`static witnesses_of(target, allies, grid, range)` /
  `static broadcast(target, allies, grid, delta, range) -> Array`
- **验证**：`tests/test_battle_session.gd::_test_will_broadcast`（5 项），
  含「自己不是自己的目击者」「视线被墙挡住不是目击者」「超出 15 格不是目击者」

## 4.6 事件与编排

## `core/battle_event.gd` 🆕 · 88 行

- **作用**：**逻辑层 → 表现层的唯一出口**。
- **原理**：18 种 `Kind`（`ROUND_START / TURN_START / DAMAGE_DEALT / UNIT_DOWNED /
  UNIT_DIED / FORCED_RETREAT / OVERWATCH_SET / LINE_TRIGGER / BATTLE_OVER` …）
  ＋具名字段 `unit_id / other_id / amount / text`。
  台词气泡也走这条通道（`LINE_TRIGGER`），逻辑层只发事件、不知道谁在消费。
- **位置**：`core/`。
- **接口**：`static make(kind, unit_id, other_id, amount, text)`、`kind_name`、`describe`
- **验证**：`tests/test_battle_session.gd` 的事件流断言

## `core/battle_session.gd` 🆕 · 270 行

- **作用**：**编排层**（B 方案的驱动器）。唯一职责是「按顺序把该压的栈压上去」。
- **原理**：
  ```
  advance() 主循环：
    ① 胜负判定
    ② director 非空闲 -> run_until_blocked()；WAITING_INPUT 就直接返回
    ③ 栈空 -> 按 _phase 压下一个阶段动作
         NEED_TURN_START -> TurnStartAction
         NEED_UNIT_TURN  -> UnitTurnAction
         NEED_TURN_END   -> TurnEndAction
    ④ 行动轴空 -> _start_new_round()
  ```
  `submit(action)` 把玩家/AI 的行动压到 `UnitTurnAction` 之上。
  `drain_events()` 供表现层消费；`event_sink()` 给行动直接追加（不是副本）。
  **不含任何战斗规则**，也**没有 `await`**。
- **位置**：`core/`。方法刻意很少，避免变成「万能管理器」（A-16）。
- **接口**：`setup` / `begin` / `advance` / `submit` / `end_turn` / `wait_current` /
  `register_reaction` / `current_unit` / `state` / `is_over` / `over_text` /
  `round_number` / `drain_events` / `peek_events` / `event_sink` / `trace` /
  `broadcast_damage_will` / `broadcast_downed_will`；`State` 枚举
- **验证**：`tests/test_battle_session.gd`（42 项）—— 基本流程、开火、等待、
  **监视在敌方回合内触发开火**、胜负、士气广播

---

# 五、测试套件（`game/tests/`）

| 文件 | 行数 | 断言 | 覆盖 |
|---|---|---|---|
| `test_combat_formulas.gd` | 177 | **39** | 闪避率、命中率、伤害链、碎甲、护盾分摊 |
| `test_combat_rules.gd` | 166 | **30** | WILL 撤退概率与三段损失、护盾 8 个用例、行动轴排序 |
| `test_core_rules.gd` | 140 | **52** | 两套距离度量、移动 AP 四档、各类行动的 AP 代价 |
| `test_grid_and_targeting.gd` | 264 | **71** | 格子类型、棋盘状态、序列化往返、视线、可选中性、掩体 |
| `test_attributes_and_rng.gd` | 257 | **48** | 三层属性、聚合顺序、修饰源生命周期、RNG 确定性与存档 |
| `test_hediff_and_unit.gd` | 334 | **96** | 乘除修饰、三级属性、单位初始化、HP 上限下降、伤害与护盾、倒地、敌人死亡、燃烧、蹲伏、序列化 |
| `test_attack_resolver.gd` | 484 | **71** | 武器定义/弹药、必中区间、伤害链、三连发、护甲快照与碎甲延迟、掩体、连击、拒绝条件、端到端互射、RNG 重放 |
| `test_battle_director.gd` | 275 | **19** | 行动栈挂起/恢复、多源排序、打断中止、嵌套、深度上限、监视只触发一次 |
| `test_reaction_modules.gd` | 291 | **30** | AP 政策三档、插入点过滤、监视真开火、监视门控、MOVE_BEGIN/TILE/END |
| `test_turn_manager.gd` | 249 | **44** | 行动轴排序、AP 刷新、等待、放弃、自动结束、中途入场、倒地占位、胜负 |
| `test_battle_session.gd` | 330 | **42** | 端到端：三阶段动作、阻塞、开火、等待、监视插队、胜负、士气广播 |
| **合计** | **2967** | **542** | |

**运行方式**

```powershell
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
& $godot --headless --path D:\Genshin_chess\game --import      # 首次或新增 class_name 后必须执行
& $godot --headless --path D:\Genshin_chess\game -s res://tests/test_xxx.gd
```

> 每个测试都是 `extends SceneTree`，用 `_initialize()` 跑完断言后 `quit(0/1)`。
> 断言失败会打印 `FAIL`，退出码非 0。

---

# 六、数据文件

| 文件 | 作用 |
|---|---|
| `data/combat/balance.json` | **全部可调战斗参数**（闪避软化 40、必中距离 4、掩体 40%/20%、WILL 概率与损失、AP=2、HP 取整） |
| `data/hediffs/_index.json` | Hediff 文件索引 |
| `data/hediffs/burning.json` | 燃烧：每回合 2 点真实伤害、duration 2、不可叠、蹲伏可清 |
| `data/hediffs/crouch_shield.json` | 蹲伏（持盾）：DEF +40、duration 1 |
| `data/hediffs/crouch_other.json` | 蹲伏（其他）：DEF +10、duration 1 |
| `data/units/layla.json` | 单位配置示例，**三层属性 + 装备全部显式写出**（不依赖隐式默认值） |
| `data/weapons/_index.json` | 武器文件索引 |
| `data/weapons/bow_01.json` | 弓：ATK 12、burst 1、弹匣 6、带 `combo` 特效 |
| `data/weapons/sniper_01.json` | 狙击枪：ATK 30、近距离惩罚曲线（`accuracy_profile`） |
| `data/weapons/burst_rifle.json` | 三连发步枪：ATK 8、burst 3、弹匣 30 |
| `data/weapons/sword_01.json` | 单手剑：近战、ATK 18、无限弹药 |

---

# 七、既有文件（本次未改动，列出以便定位）

| 文件 | 说明 |
|---|---|
| `scripts/ui/welcome_page.gd`（278） | 欢迎页：滚动背景、四行开场白、雪花特效、黑边字幕 |
| `scripts/ui/home_page.gd`（93） | 首页：标题、菜单、雪花 |
| `scripts/ui/saves_page.gd` / `settings_page.gd` | 存档页（50 槽）/ 设置页（含两档分辨率） |
| `scripts/ui/text_style.gd` / `text_snow_burst.gd` | 文字渐变与冰雪消融特效 |
| `scripts/core/display_settings.gd` / `timeline_runner.gd` | 显示设置、时间轴驱动 |
| `scripts/inventory/` `itemization/` `tooltip/` `equipment/` `vendor/` | 美术资源包自带的背包/装备/词条/商店系统，**与战斗无关，尚未接入** |
| `addons/grid_tactics_lite/` | 第三方方格移动核心（A*、范围高亮、点选移动），**尚未接入** |
| `addons/ai_*/`（十余个） | 敌人 AI 插件包，**全部未启用**（本项目自研 AI 在 `core/ai/`） |

---

# 八、本轮新增脚本（2026-11-21 14:52 快照，共 13 个）

> 标记：🆕 新建；✏️ 修改；🧪 测试

## 8.1 逻辑层 · core/

| 文件 | 行数级别 | 作用 / 关键接口 |
|---|---|---|
| `core/battle_pathfinder.gd` 🆕 | ~200 | 包 `AStarGrid2D`：`setup(grid, occupant_blocks, diagonal_mode)` / `rebuild()` / `sync_cell(s)` / `find_path(from,to) -> Array[Vector2i]`（不含起点）/ `is_reachable` / `steps_between`。**先 update() 再 set_point_solid**（顺序反了固体会被清空） |
| `core/battle_scenario.gd` 🆕 | ~260 | `data/battles/*.json` → 棋盘 + 单位 + 武器实例 + seed；`make_session()` / `make_pathfinder()` / `occupant_blocks()` / `lookup()`；✏️本轮新增 `adopt_grid(GridState)`（换棋盘并重新落格） |
| `core/downed_timer.gd` 🆕 | ~60 | 倒地时限唯一 roll 入口：`roll_turns(rng, balance)` / `enter_downed_with_roll(unit, rng, balance)`；边界来自 `balance.json` 的 `downed` |
| `core/reload_action.gd` 🆕 | ~80 | 通用技能「换弹」：1 AP、不结束回合；拒绝原因 `no_weapon/no_ap/no_reload_needed` |
| `core/move_action.gd` ✏️ | +30 | 新增可选 `p_ap_cost` / `p_spend_ap`；第一步付清，付不出就 abort（`rejected_reason="no_ap"`） |
| `core/attack_resolver.gd` ✏️ | ~300 | 抽出 `_prepare()`（合法性与命中/伤害链唯一真相）+ 新增纯函数 `preview_volley()`；摔倒时调 `DownedTimer` |
| `core/turn_start_action.gd` ✏️ | +12 | Hediff 打倒时补 roll 倒地时限；修正「倒地那回合不递减」 |
| `core/turn_manager.gd` ✏️ | -12 | 删除死代码 `maybe_auto_end_turn()` |

## 8.2 逻辑层 · core/ai/（本轮新增 6 个）

| 文件 | 作用 / 关键接口 |
|---|---|
| `ai_weights.gd` | `data/ai/weights.json` 的强类型视图（`from_dict` / `load_from` / `to_dict`） |
| `ai_decision.gd` | 决策值对象：`Kind{END_TURN,ATTACK,MOVE,OVERWATCH,RELOAD}` + `target_unit_id` / `dest_cell` / `path` / `score` / `label()` |
| `ai_target_scorer.gd` | `rank()` / `best()` / `score_of()`；调用 `AttackResolver.preview_volley()`，不复制公式 |
| `ai_move_planner.gd` | `best_option()` / `score_cell()`；用 `BattlePathfinder` + `CombatTargeting` 评分，只给出优于原地的方案 |
| `ai_brain.gd` | `decide(...) -> AiDecision`：打 → 换弹 → 移动 → 监视 → 结束回合 |
| `ai_driver.gd` | `submit_one(session, scenario, pathfinder)` 一次提交一个 `BattleAction`；`last_submitted` 记账 |

## 8.3 表现层 · ui/battle/（本轮新增 4 个）

| 文件 | 作用 / 关键接口 |
|---|---|
| `tilemap_board_builder.gd` | `source_kinds_of(layer)` / `build(layer) -> GridState`；按**贴图文件名**映射地形，负坐标整体平移 |
| `unit_view.gd` | `configure(unit, color)` / `refresh()` / `move_to(pos, secs)`（自己 await 补间）；有 `pawn` 素材时画分层小人，否则退回自绘圆点 |
| `pawn_sprite.gd` 🆕 | **棋盘小人的 5 层拼装**（body/head/hair/apparel/headgear）：`setup(layers)` / `set_facing` / `advance_facing` / `canvas_rect` / `content_rect` / `_layer_fit_of` / `draw_into`；支持 `show_body`、`head_scale`、`layer_order`、按朝向的 `layer_fit` | `test_ui_battle_pawn_sprite` |
| `battle_flow.gd` | `setup(session, scenario, pathfinder, ai)` / `run()`；信号 `event_played` / `finished` / `failed` |
| `battle_3v3_scene.gd` | 装配 + 事件播放 + HUD；`@export` 三个 NodePath（`terrain_path` / `unit_layer_path` / `hud_path`）与 `scenario_path` |

## 8.4 场景 / 数据

| 文件 | 说明 |
|---|---|
| `scenes/battle/tilemap_lab.tscn` 🆕 | 用户手绘的 16×10 实验地图（160 格，4 种地形） |
| `scenes/battle/battle_3v3.tscn` 🆕 | 正式演示场景：Terrain / UnitLayer / BattleHUD / Camera2D(+运行时 BattleFlow) |
| `assets/tiles/battle_tileset.tres` 🆕 | 4 个源 × 各 1 块瓦片；`tile_size=32`、`region=32`；**只写路径不写 uid** |
| `assets/tiles/*.png` 🆕 | 4 张地表材质压到 **32×32**（源素材仍在 `textures/` 未改动） |
| `data/battles/skirmish_3v3.json` 🆕 | 无画面用的 3v3 冒烟场景（自带宽 16×10 + cells） |
| `data/battles/skirmish_3v3_arena.json` 🆕 | 给手绘地图用的 3v3 部队配置（只有 units + 出生格） |
| `data/ai/weights.json` 🆕 | AI 权重 |
| `data/combat/balance.json` ✏️ | 新增 `downed` 段（4~8） |

## 8.5 测试（本轮新增 6 个套件 / 225 项）

| 文件 | 断言 | 覆盖 |
|---|---|---|
| `tests/test_battle_pathfinder.gd` 🧪 | 45 | 直线/斜向（切比雪夫）/有障碍绕行/被围死无路径/占用阻挡/倒地可穿过/动态 sync/越界 |
| `tests/test_battle_scenario.gd` 🧪 | 55 | 装配成功与 7 类装配错误、seed 可复现、occupant_blocks、寻路接线 |
| `tests/test_action_costs.gd` 🧪 | 41 | 移动三档计价 / 不收费移动向后兼容 / AP 不足整体作废 / 换弹四类拒绝 / AP 归零归属 |
| `tests/test_ai_brain.gd` 🧪 | 40 | 权重读取 / 目标排序与拒绝 / 落点选择 / 五级优先级 / 决策标签 |
| `tests/test_battle_ai_3v3.gd` 🧪 | 13 | 双方全 AI 的 headless 3v3 + 终止性 + 战报 |
| `tests/test_downed_timer.gd` 🧪 | 28 | roll 范围与可复现 / 配置驱动 / 敌方不倒地 / 开火与 Hediff 两种倒地 / 倒计时死亡 |
| `tests/test_battle_board_builder.gd` 🧪 | 18 | 手绘地图→GridState：尺寸/四地形映射/负坐标/未画格子/空图 |
---

# 七、第五轮新增脚本（2026-11-22：战斗界面收口）

> 这一轮新增的是**表现层为主** + 三个行动类。详细原理已写在各文件头部注释与 TASKS_BATTLE，
> 这里给「作用 / 接口 / 验证」的速查表。

## `ui/battle/` — 棋盘与反馈

| 文件 | 作用 | 关键接口 | 验证 |
|---|---|---|---|
| `range_outline.gd` | 把同一档位的连通地块画成**圆角荧光描边**（XCOM 式） | `components` / `boundary_loops` / `simplify` / `inset_loop` / `draw_region` | `test_ui_battle_geometry` |
| `aim_line.gd` | 瞄准虚线 + 「与阻挡格重合段变红」；格子集合复用 `CombatLineOfSight.cells_between()` | `blocked_ranges` / `draw` / `is_blocked` | `test_ui_battle_geometry` |
| `board_view.gd` | 棋盘高亮层：行棋范围描边 / 悬停 / 选中 / 目标框 / 探身箭头 / 瞄准虚线 | `set_move_range`（含本单位格）/ `set_aim_line` / `aim_line_start` / `has_range_cell` | `test_ui_battle_board_interaction`、场景测试 |
| `battle_fx.gd` | 消费 `BattleEvent` 播飘字；敌我准星（`enemy_aim.png` 红 / `overwatch.png`） | `handle_event` / `show_enemy_aim` / `show_player_aim` / `last_aim_path` / `tick` | `test_ui_battle_fx` |
| `damage_popup.gd` | 单条伤害飘字（上浮 + 淡出 + 描边），`tick` 自驱动不 await | `setup` / `tick` | `test_ui_battle_fx` |
| `turn_order_bar.gd` | 左方行动轴（星铁式）：头部裁切头像 + 阵营边框 + 局内 UID + 当前者高亮 | `configure` / `entries` / `border_color_for` / `head_crop` | `test_ui_battle_turn_order_bar` |
| `turn_banner.gd` | 回合/阶段横幅（淡入→停留→淡出） | `show_round` / `show_turn` / `tick` | `test_ui_battle_turn_banner` |
| `undo_button.gd` | 悔棋按钮（36×36，A-27 置灰仍可点并说明原因） | `set_availability` / `undo_pressed` | `test_ui_battle_undo` |
| `retreat_marker.gd` | 撤退单位离场后留在原格的 `>>` 标记（纯表现） | `text` / `color` | 场景测试（`has_retreat_marker_at`） |

## `ui/battle/` — 面板与信息

| 文件 | 作用 | 关键接口 | 验证 |
|---|---|---|---|
| `hero_portrait.gd` | 上方头像：按定位选裁剪形状（菱形/方框/圆环）+ 真遮罩 | `configure` / `window_shape` / `is_portrait_masked` | `test_ui_battle_hero_portrait` |
| `vitals_bars.gd` | HP/WILL 双条，数值写在条外 | `configure` / `hp_text` / `will_text` | `test_ui_battle_hero_portrait` |
| `info_panel.gd` | 右方信息面板：当前角色/选中目标 + 折叠分段 + 开火预判 + 数值来源 | `set_current` / `set_target` / `set_preview` / `lines` / `toggle_section` | `test_ui_battle_info_panel` |

## `core/` — 新增行动

| 文件 | 作用 | 关键接口 | 验证 |
|---|---|---|---|
| `undo_move_action.gd` | 悔棋：一步完成「放回原格 + 还原 AP」，不开放插队点 | `_init(unit, from, to, ap_before, on_restore, restore_ap)` / `step` | `test_ui_battle_undo` |
| `crouch_action.gd` | 蹲伏：全 AP + 结束回合，按 `shield` 特效选 Hediff，清燃烧 | `hediff_id_for` / `_init(unit, definition, events, cost)` | `test_battle_skills` |
| `assist_retreat_action.gd` | 协助撤退：相邻倒地队友 → `evacuate()` | `_init(helper, target, helper_cell, target_cell, events, cost)` | `test_battle_skills` |

## `tests/support/`

| 文件 | 作用 |
|---|---|
| `grid_place.gd` | 测试摆局面：`move_unit`（落格 + 同步寻路缓存）、`stale_cells`（缓存一致性检查） |

---

# 八、第七轮新增（2026-11-23：UI-17 棋盘小人分层拼装）

## 8.1 `scripts/ui/battle/pawn_sprite.gd`（新）

棋盘小人的**纯绘制器**，不持有任何游戏状态，只吃「层路径字典」。

| 关注点 | 实现 |
|---|---|
| 5 层顺序 | `LAYER_ORDER = [body, head, hair, apparel, headgear]`；单位可用 `layer_order` 覆盖（有的角色头发要压衣物外） |
| 取图 | `layer_path(layer)`：通用层（body/head）用 `_front/_side/_back`，角色层用 `_south/_east/_north`；**西向复用东向 + 水平翻转** |
| 对齐 | 每层都把**整张画布**铺进同一个正方形（不是铺进各自的内容框 —— 那样会错位） |
| 层几何 | `_layer_fit_of(layer) -> Vector4(dx, dy, sx, sy)`：优先取按朝向的 `layer_fit`，否则用 `HEAD_SCALE × head_scale` + `LAYER_DY_RATIO` |
| 缩放口径 | `canvas_rect()` = min(宽度上限, 高度上限)：正/背 **≤1 格宽**、侧视**不限宽**、**≤1.6 格高**；脚底 = 格中心 +6px（由通用身体的内容底边反推） |
| 缺失兜底 | `has_sprite()` 只要有头部就成立；完全没有素材时 `UnitView` 退回自绘圆点 |

## 8.2 `tools/pawn_tuner.html`（新，非运行时）

**离线调参页**（单文件、无依赖、file:// 直接打开）：选角色 → 选方向（正面/侧面/背面）→ 点右侧列表选层 →
拖框平移 / 拖框外 8 个把手拉伸（X/Y 独立）→ 导出三段 JSON，直接贴进单位配置的 `layer_fit`。
几何与游戏**同源**（同一套锚点、同一套画布口径），所以页面上摆出来的就是游戏里长出来的。

## 8.3 素材烘焙口径（脚本已入库前执行，此处记录）

| 情况 | 口径 |
|---|---|
| 官方素材（512 画布） | **整张画布等比缩到 256、位置不动** —— 512 与 256 是同一美术空间，逐层归一化会破坏角色比例 |
| AI 素材（Vodyanitsa） | 去白底（四角泛洪填充）→ 去水印（1/8 尺度连通块只留主体）→ **逐层归一化**（衣物高 137/底 238、头发高 139/底 209） |
| 头冠 | 装进 Layla 头冠的 135×110 框等比缩放（Nicole 的宽檐帽原生 195 宽，按高度烘会巨大化） |

---

## 九、2026-11-24 地基加固轮（新增 / 变更）

| 文件 | 作用 | 关键点 |
|---|---|---|
| `scripts/ui/battle/battle_driver.gd`（新） | **唯一推进入口** | `kick()` 单飞 + `_again` 补跑；`force_busy_for_test()` 让「过渡期输入」可测 |
| `scripts/ui/battle/shot_presentation.gd`（新） | 开火时间轴 | 我方/敌方/监视三条；监视严格六步；不看 pacing 只看停留时长 |
| `scripts/ui/battle/reject.gd`（新） | 拒绝的统一出口 | `Reject.warn()` = push_warning + print + 环形缓冲；测试断言 `Reject.recent()` |
| `scripts/ui/battle/battle_intents.gd`（改） | 玩家意图的唯一入口 | 技能可用性**实时判定**（A-45）；连击那一枪按 `free_action()` 算代价（A-49）；所有拒绝留痕 |
| `scripts/ui/battle/info_panel.gd`（改） | 右侧面板 | 「可额外追击敌人 N 次」欠账行 + 「武器特效：连击」来源行（A-48） |
| `scripts/core/unit_state.gd`（改） | 单位状态 | `has_gear()` / `pending_combo_shots()` 只读查询 |
| `scripts/core/combo_shot_action.gd`（改） | 连击行动 | 拒绝时 `push_warning`（不再静默） |
| `game/tools/run_all_tests.ps1`（新） | **并行跑全部套件** | 8 路并行，74 套件 / 4,733 断言 ≈ 16s（串行 ~95s）；为 AGENTS §0.1 的唯一入口 |

---

## 2026-11-25 新增脚本

| 文件 | 层 | 职责 |
|---|---|---|
| `scripts/core/map_data.gd` | core | 地图 JSON 解析 + RLE + 校验（错误收集，不静默） |
| `scripts/core/map_loader.gd` | core | MapData → GridState；walls 按声明表判 kind |
| `scripts/ui/battle/map_view.gd` | ui | 7 图层铺图（水体底色/地表/污渍/草/碎石/墙/树） |
| `scripts/ui/battle/camera_controller.gd` | ui | 缩放/平移/边界/跟随 |
| `game/tools/mapgen.mjs` | 工具 | 生成算法唯一实现（区域/分块/水系/散布/导出/去碎点） |
| `game/tools/map_editor_template.html` + `build_map_editor.mjs` | 工具 | 编辑器 UI 与打包 |
| `game/tools/editor_core.mjs` | 工具 | 编辑器文档模型（放置/移动/删除/旋转/撤销/导出） |
| `game/tools/furniture_catalog.mjs` + `sync_furniture_catalog.mjs` | 工具 | 多格家具还原 |
| `game/tools/sync_editor_assets.mjs` | 工具 | 8 类页签素材清单 |
| `game/tools/bake_doors.gd` / `split_debris.gd` | 工具 | 门图标 32×32 / 碎石切 3 块 |
| `game/tools/preview_map.gd` / `preview_maps_batch.gd` | 工具 | 地图 JSON → 预览 PNG |

---

## 2026-11-26 新增脚本

| 文件 | 层 | 职责 |
|---|---|---|
| core/save_data.gd | core | 存档数据契约（party/progress/battle，校验 errors） |
| core/save_store.gd | core | 槽位读写（tmp+rename、坏档拒绝） |
| core/party_builder.gd | core | 关卡 → 出战名单（自动/必选/可选） |
| core/level_contract.gd | core | 关卡 v2 解析与校验（map/编队/waves/rank） |
| core/wave_director.gd | core | 波次状态机（start/wave_cleared/turn、幂等、防环） |
| core/battle_request.gd | core | 选人 → 战斗的一次性请求 |
| core/level_pick.gd | core | 选关 → 选人的一次性选择 |
| core/campaign_graph.gd | core | 主线流程图（lines/nodes/next/requires） |
| ui/party_select_page.gd | ui | 选人界面（网格/详情/立绘/出击） |
| ui/party_select_widgets.gd | ui | 小人卡与详情构件 |
| ui/pawn_preview.gd | ui | 复用 PawnSprite 的预览 + 逻辑朝向 |
| ui/ui_style.gd | ui | 圆角卡片样式工具 |
| ui/level_select_page.gd | ui | 选关界面（按 pos 摆节点、主线色描边） |
| ui/dashed_frame.gd | ui | 虚线空槽框 |
| ui/battle/info_panel.gd（重写） | ui | 卡片式信息栏 + 分色公式 + 折叠推导 |
| tools/make_fairy_village.mjs | 工具 | 生成 115×90 妖精村底图 |
| tools/render_map_textured.gd | 工具 | 地图 JSON → 真实贴图预览 |
| tools/watch_map_editor.mjs | 工具 | 监听编辑器数据/源码并自动重打包 |
| tools/sync_editor_roster.mjs | 工具 | data/units → 编辑器名册（含完整单位数据） |
| tools/test_unit_skills.mjs | 工具 | 单位/技能契约守卫 |
| tools/test_doc_integrity.mjs | 工具 | 文档完整性守卫 |

---

## 2026-11-26 深夜新增/搬迁

| 文件 | 层 | 说明 |
|---|---|---|
| systems/assembly/scenario_reader.gd | systems | 战斗配置纯解释（grid_size/seed/cells/level1_override/as_id） |
| systems/assembly/unit_config_reader.gd | systems | 单位配置纯解释（level1/2/3、装备、反应、小人段） |
| systems/save/save_data.gd、save_store.gd | systems | 存档契约（原 core） |
| systems/campaign/level_contract.gd、party_builder.gd、campaign_graph.gd、wave_director.gd | systems | 关卡/编队/流程图/波次（原 core） |
| systems/map/map_data.gd | systems | 地图数据（原 core） |
| systems/session/battle_request.gd、level_pick.gd | systems | 选关/战斗交接（原 core） |
| systems/combat/attribute_set.gd | systems | 属性聚合（原 core） |
| core/volley_report.gd | core | 开火日志格式化（原 systems/combat，依赖 core 类型） |
| tools/flow_snapshot.gd | 工具 | 10 局 3v3 流程记录/对拍 |
| tools/test_architecture.mjs | 工具 | 架构守卫 |
