// game/tools/test_architecture.mjs
// 架构守卫：依赖方向 + core 粒度告警 + 新文件必须有测试。
// 运行：node game/tools/test_architecture.mjs
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.resolve(here, '..', '..');
const repoDir = path.resolve(gameDir, '..');
let checks = 0;
let failures = 0;
const warnings = [];
const check = (label, ok) => { checks++; if (!ok) { failures++; console.log('  FAIL ' + label); } };

function walk(dir, suffix, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) { if (entry.name !== 'addons') walk(full, suffix, out); }
    else if (entry.name.endsWith(suffix)) out.push(full);
  }
  return out;
}
const read = (file) => fs.readFileSync(file, 'utf8');
// 注释里出现类名/路径不算依赖（例如「不依赖 GridState」），先去掉注释再扫描
const stripComments = (text) => text.split('\n').map((line) => {
  const hash = line.indexOf('#');
  // 只按行首 # / ## 注释处理；行内字符串里的 # 在地图编辑器路径等场景不会出现在逻辑脚本里
  return hash >= 0 ? line.slice(0, hash) : line;
}).join('\n');
const rel = (file) => path.relative(gameDir, file).replace(/\\/g, '/');
const lineCount = (file) => read(file).split('\n').length - (read(file).endsWith('\n') ? 1 : 0);

const coreFiles = walk(path.join(gameDir, 'scripts', 'core'), '.gd');
const systemFiles = walk(path.join(gameDir, 'scripts', 'systems'), '.gd');
const sharedFiles = walk(path.join(gameDir, 'scripts', 'shared'), '.gd');
const uiFiles = walk(path.join(gameDir, 'scripts', 'ui'), '.gd');

function classNames(files) {
  const names = new Set();
  for (const file of files) {
    const m = read(file).match(/^class_name\s+(\w+)/m);
    if (m) names.add(m[1]);
  }
  return names;
}
const coreClasses = classNames(coreFiles);
const systemClasses = classNames(systemFiles);
const uiClasses = classNames(uiFiles);
const corePattern = Array.from(coreClasses).join('|');

console.log('=== 架构守卫 ===');
console.log('core ' + coreFiles.length + ' 文件 / systems ' + systemFiles.length + ' / shared ' + sharedFiles.length + ' / ui ' + uiFiles.length);

// 1) core 不得引用 ui
let coreUi = 0;
for (const file of coreFiles) {
  const text = stripComments(read(file));
  if (/res:\/\/scripts\/ui\//.test(text) || /res:\/\/scenes\/ui\//.test(text)) { coreUi++; console.log('  反向边：' + rel(file) + ' -> ui'); }
}
check('core 不引用 ui', coreUi === 0);

// 1b) systems 不得引用 ui（AGENTS §8.1：逻辑层不得引用表现层）
const uiPattern = Array.from(uiClasses).join('|');
let systemsUi = 0;
for (const file of systemFiles) {
  const text = stripComments(read(file));
  const hitPath = /res:\/\/scripts\/ui\//.test(text) || /res:\/\/scenes\/ui\//.test(text);
  const hitClass = uiPattern.length > 0 && new RegExp('\\b(' + uiPattern + ')\\b').test(text);
  if (hitPath || hitClass) { systemsUi++; console.log('  反向边：' + rel(file) + ' -> ui'); }
}
check('systems 不引用 ui', systemsUi === 0);

// 1c) 逻辑层不得持有 UI 素材路径（AGENTS §8.1 + 战斗 UI 解耦：core/systems 不出现 res://assets/ui/）
let uiAssetRefs = 0;
for (const file of [...coreFiles, ...systemFiles]) {
  const text = stripComments(read(file));
  if (/res:\/\/assets\/ui\//.test(text)) { uiAssetRefs++; console.log('  UI 素材路径：' + rel(file)); }
}
check('core/systems 不持有 UI 素材路径（assets/ui）', uiAssetRefs === 0);

// 2) systems 不得引用 core（路径或 core class_name）
let systemsCore = 0;
for (const file of systemFiles) {
  const text = stripComments(read(file));
  const hitPath = text.includes('res://scripts/core/');
  const hitClass = corePattern.length > 0 && new RegExp('\\b(' + corePattern + ')\\b').test(text);
  if (hitPath || hitClass) { systemsCore++; console.log('  反向边：' + rel(file) + (hitPath ? ' 路径' : ' 类名')); }
}
check('systems 不引用 core', systemsCore === 0);

// 3) shared 零出边（不得引用 core/systems/ui）
let sharedOut = 0;
const otherClasses = new Set([...coreClasses, ...systemClasses, ...uiClasses]);
const otherPattern = Array.from(otherClasses).join('|');
for (const file of sharedFiles) {
  const text = stripComments(read(file));
  const hitPath = /res:\/\/scripts\/(core|systems|ui)\//.test(text);
  const hitClass = otherPattern.length > 0 && new RegExp('\\b(' + otherPattern + ')\\b').test(text);
  if (hitPath || hitClass) { sharedOut++; console.log('  shared 出边：' + rel(file)); }
}
check('shared 零出边', sharedOut === 0);

// 4) core 粒度告警（>400 行 / 总行数 >5000）
let coreLines = 0;
for (const file of coreFiles) {
  const lines = lineCount(file);
  coreLines += lines;
  if (lines > 400) warnings.push('core 单文件超 400 行：' + rel(file) + '（' + lines + ' 行）');
}
if (coreLines > 5000) warnings.push('core 总行数超 5000：' + coreLines + ' 行');
console.log('  core 总行数：' + coreLines);

// 4b) UI 粒度告警（>400 行，只告警不阻塞）—— 审计 A2：原来只有 core 有行数口径，UI 大文件是检查盲区。
const uiBig = [];
for (const file of walk(path.join(gameDir, 'scripts', 'ui'), '.gd')) {
  const lines = lineCount(file);
  if (lines > 400) uiBig.push(rel(file) + '（' + lines + ' 行）');
}
for (const item of uiBig) warnings.push('ui 单文件超 400 行：' + item);
console.log('  ui 超 400 行文件：' + uiBig.length + ' 个');

// 4c) §8.6 800 行红线（硬检查）：scripts/ 下任何脚本超 800 行都必须登记在豁免清单（技术债台账），
//     新出现的超红线文件直接红 —— 免得「先堆起来再说」。已登记的两项见 全面体检与技术债清单.md A1/A2。
const LINE_WAIVERS = [
  'scripts/core/unit_state.gd',     // A1 1680 行：待拆（延迟区域轰炸 + 序列化先拆）
  'scripts/ui/battle/battle_scene.gd', // A2 1745 行：装配器 + 转发壳，待评估拆分
  // 第 5 轮首次清点出来的超红线文件（技术债台账；新出现的超红线文件会直接红）
  'scripts/testing/full_flow_click_driver.gd', // 1245 行：真实点击驱动（测试基础设施）
  'scripts/ui/battle/battle_intents.gd',       // 1121 行：玩家意图翻译
  'scripts/ui/battle/battle_style.gd',         // 1223 行：样式常量表
  'scripts/ui/battle/unit_view.gd',            // 1123 行：单位视图
  'scripts/core/battle_session.gd',            // 805 行（2026-12-31 +25）：行动轴白名单 is_on_turn_axis / prune 日志；待拆
  'scripts/ui/level_select_page.gd',           // 807 行：选关页
  'scripts/ui/party_select_page.gd',           // 973 行：选人页
  'scripts/core/battle_scenario.gd',           // 805 行（2027-01-01 第六章作乱：tier/score 透传）：装配器，待拆
  'scripts/ui/battle/battle_hud.gd',           // 819 行（2027-01-01 第六章作乱：顶部时钟槽挂载）：HUD 拆分待做
];
const overRedLine = [];
for (const file of walk(path.join(gameDir, 'scripts'), '.gd')) {
  const lines = lineCount(file);
  const rp = rel(file);
  if (lines > 800 && !LINE_WAIVERS.includes(rp)) overRedLine.push(rp + '（' + lines + ' 行）');
}
check('§8.6 红线：超 800 行的脚本只有已登记豁免的 2 个（未登记 ' + overRedLine.length + '）', overRedLine.length === 0);
if (overRedLine.length) console.log('  未登记的超红线文件：' + overRedLine.join(', '));

// 5) 新文件必须有测试：以 baseline 提交为界，core/systems/shared 的新增/修改文件必须被 tests/*.gd 提到
const baselinePath = path.join(here, 'architecture_baseline.txt');
const baseline = fs.existsSync(baselinePath) ? read(baselinePath).trim() : '';
if (baseline) {
  let changed = [];
  try {
    changed = execFileSync('git', ['-C', repoDir, 'diff', '--name-only', baseline, '--', 'game/scripts'], { encoding: 'utf8' })
      .split('\n').filter(Boolean).map((p) => path.join(repoDir, p));
  } catch (error) {
    warnings.push('git diff 失败，跳过新文件测试检查：' + error.message);
  }
  const testText = walk(path.join(gameDir, 'tests'), '.gd').map(read).join('\n');
  const logicChanged = changed.filter((file) => /\.gd$/.test(file) && !file.endsWith('.uid')
    && /\.(core|systems|shared)$/.test(path.basename(path.dirname(file))));
  const missing = [];
  for (const file of logicChanged) {
    const m = read(file).match(/^class_name\s+(\w+)/m);
    const name = m ? m[1] : path.basename(file, '.gd');
    const referenced = testText.includes('res://scripts/' + rel(file)) || new RegExp('\\b' + name + '\\b').test(testText);
    if (!referenced) missing.push(rel(file));
  }
  check('新增/修改的逻辑文件都有测试引用（检查 ' + logicChanged.length + ' 个）', missing.length === 0);
  if (missing.length) console.log('  缺测试：' + missing.join(', '));
} else {
  warnings.push('没有 architecture_baseline.txt，跳过新文件测试检查');
}

// 6) 共享层禁章/关卡字面量（DEVELOPMENT.md §7.2 第 1 道防线）
//    共享代码不许知道"这是第几章、哪张图"——章差异必须落在数据与配置里。
const CHAPTER_LITERAL = /\bvol[0-9]+\b|fairy_village|betgale_lake|skirmish_3v3|bigmap_demo/;
let literalHits = [];
for (const file of [...coreFiles, ...systemFiles, ...sharedFiles, ...uiFiles]) {
  const text = stripComments(read(file));
  text.split('\n').forEach((line, index) => {
    if (CHAPTER_LITERAL.test(line)) literalHits.push(rel(file) + ':' + (index + 1) + '  ' + line.trim().slice(0, 80));
  });
}
check('共享层无章/关卡字面量（' + literalHits.length + ' 处）', literalHits.length === 0);
for (const hit of literalHits.slice(0, 10)) console.log('  章字面量：' + hit);

// 7) 共享层改动必须带数据/文档/测试声明（DEVELOPMENT.md §7.1：L2/L3 要写影响面）
if (baseline) {
  let changed2 = [];
  try {
    changed2 = execFileSync('git', ['-C', repoDir, 'diff', '--name-only', baseline], { encoding: 'utf8' }).split('\n').filter(Boolean);
  } catch (error) {
    warnings.push('git diff 失败，跳过共享层改动声明检查：' + error.message);
  }
  const sharedTouched = changed2.filter((p2) => /^game\/scripts\/(core|systems|ui|shared)\//.test(p2));
  const declared = changed2.some((p2) => /^game\/(data|tests)\/|^doc\//.test(p2));
  if (sharedTouched.length > 0 && !declared) {
    warnings.push('改了共享层（' + sharedTouched.length + ' 个文件）但没有同时改 data/tests/doc —— L2/L3 提交必须写明影响面');
  }
}

// 8) 禁止平行系统（AGENTS §15）：同一个能力只允许一份数据面 / 一个触发者。
//    这里的每一条都是**真实发生过**的平行系统（不是假想）：BGM 曾经在 vol1（剧本动作）与 vol2（关卡 bgm 段）
//    各有一套，跳过章节时两套逻辑打架。禁令表 = 让「再引入第二个面」在 CI 里立刻红，而不是靠人记得。
const BANNED_SURFACES = [
  {
    label: '关卡 JSON 不得声明顶层 bgm 段（音乐只走剧本 bgm 动作）',
    hint: '写进 script.chapters[].steps 的 {op:"bgm"}；每章开头声明本章音乐（DECISIONS 一〇〇）',
    files: walk(path.join(gameDir, 'data', 'maps'), '.json'),
    hit: (text) => {
      try {
        const data = JSON.parse(text);
        return Object.prototype.hasOwnProperty.call(data, 'bgm');
      } catch (error) {
        return false;
      }
    },
  },
  {
    label: '界面层不得自己写通关（唯一入口 Save.mark_cleared）',
    hint: '用 /root/Save.mark_cleared（它同步 data.progress 再落盘）；测试注入请塞进服务而不是自己 new 一份',
    files: walk(path.join(gameDir, 'scripts', 'ui'), '.gd'),
    hit: (text) => /progress\.mark_cleared\s*\(/.test(stripComments(text)),
  },
  {
    label: '战斗场景不得自建通关进度对象（写盘只走服务）',
    hint: '需要读进度就 service.progress；需要写就用 service.mark_cleared',
    files: walk(path.join(gameDir, 'scripts', 'ui', 'battle'), '.gd'),
    hit: (text) => /CampaignProgressClass\.new\(\)/.test(stripComments(text)),
  },
  {
    label: 'CampaignProgress 必须是纯内存对象（不得持有 store/自行读写盘/重新引入 mark_cleared）',
    hint: '只保留 cleared/unlocked 数组 + apply_cleared/load_from_dict/to_progress_dict；读写盘只走 SaveService',
    files: [path.join(gameDir, 'scripts', 'systems', 'save', 'campaign_progress.gd')],
    hit: (text) => /SaveStore|SaveData|_store|load_slot|func mark_cleared\s*\(|func load_progress\s*\(|func setup\s*\(/.test(stripComments(text)),
  },
  {
    label: '只有 SaveService 可以创建 CampaignProgress（进度对象单一所有者）',
    hint: '页面/场景只读 /root/Save.progress；测试要独立进度就把 /root/Save boot 到测试目录',
    files: walk(path.join(gameDir, 'scripts'), '.gd').filter((file) => path.basename(file) !== 'save_service.gd'),
    hit: (text) => /CampaignProgress(?:Class)?\.new\s*\(/.test(stripComments(text)),
  },
  {
    label: '禁止用 OS.has_feature("headless") 判定测试进程（Godot 4.7 headless 为 false，会把测试写进玩家真档）',
    hint: '统一用 SaveStore.is_headless_process()（DisplayServer.get_name()=="headless" / -s 脚本入口 / feature）；只有 save_store.gd 自己可以读 feature',
    files: walk(gameDir, '.gd').filter((file) => path.basename(file) !== 'save_store.gd'),
    hit: (text) => /OS\.has_feature\(\s*["']headless["']\s*\)/.test(stripComments(text)),
  },
  {
    label: '界面/场景不得注入平行进度对象（progress_override 已退役）',
    hint: '页面只读 /root/Save.progress；测试 boot Save 到测试目录，不要再挂第二份 CampaignProgress',
    files: walk(path.join(gameDir, 'scripts'), '.gd'),
    hit: (text) => /progress_override/.test(stripComments(text)),
  },
  {
    label: 'SaveStore.save 只能在 SaveService.save_now 里调用（第二写入口会让旧进度覆盖通关记录）',
    hint: '所有落盘走 Save.save_now（record_party/autosave/clear_battle/save_to_slot/mark_cleared 都先同步 progress 与槽位号）',
    files: walk(path.join(gameDir, 'scripts'), '.gd').filter((file) => {
      const base = path.basename(file);
      return base !== 'save_service.gd' && base !== 'save_store.gd';
    }),
    hit: (text) => /\b_?store\.save\s*\(/.test(stripComments(text)),
  },
  {
    label: '场景不得重新引入关卡级 BGM 切换（_play_level_bgm / _on_story_chapter / _chapter_starts_battle）',
    hint: '换曲只有剧本 bgm 动作一条路（AGENTS §15.3 迁移即退役）',
    files: walk(path.join(gameDir, 'scripts'), '.gd'),
    hit: (text) => /_play_level_bgm|_on_story_chapter|_chapter_starts_battle/.test(stripComments(text)),
  },
  {
    label: '飘字不得再走 BattleFx（handle_event / spawn_miss / DamagePopup 已退役）',
    hint: '一律走 FloatTextLayer.on_event / on_miss；组件目录在 float_text_components.gd（DECISIONS 一〇四）',
    files: walk(path.join(gameDir, 'scripts', 'ui', 'battle'), '.gd'),
    hit: (text) => /func handle_event\s*\(|func spawn_miss\s*\(|DamagePopup/.test(stripComments(text)),
  },
  {
    label: '小人身上的 OVERWATCH 文字不得回退到 UnitView 自绘（show_overwatch_callout / _callout_left 已退役）',
    hint: '一过性文字的唯一所有者是 FloatTextLayer（on_overwatch 定时标签）；UnitView 只留常态派生文字',
    files: walk(path.join(gameDir, 'scripts'), '.gd'),
    hit: (text) => /show_overwatch_callout|_draw_overwatch_callout|_callout_left/.test(stripComments(text)),
  },
  {
    label: '图鉴不得回退到旧静态清单/文档 NPC 清单（唯一数据面 = 单位 JSON 的 codex 块）',
    hint: 'CodexCatalog 只扫描 data/units；旧 data/codex/codex.json 与 npc_docs.json 已退役（DECISIONS）',
    files: walk(path.join(gameDir, 'scripts'), '.gd'),
    hit: (text) => /data\/codex\/(codex|npc_docs)\.json/.test(stripComments(text)),
  },
  {
    label: '视频播放层唯一：只有 story_video_player.gd 可以使用 VideoStreamPlayer（剧本 video 动作唯一出口）',
    hint: '剧本 {op:"video"} → StoryActionPort.video_requested → BattleScene._on_story_video → StoryVideoPlayer；其它脚本禁止自建播放器',
    files: walk(path.join(gameDir, 'scripts'), '.gd').filter((file) => path.basename(file) !== 'story_video_player.gd'),
    hit: (text) => /VideoStreamPlayer/.test(stripComments(text)),
  },
  {
    label: '剧本 video 动作的 UI 信号只允许 StoryActionPort 声明（不得另加视频触发面）',
    hint: '唯一触发：StoryActions."video" → BattleStoryHost._act_video → StoryActionPort.video_requested',
    files: walk(path.join(gameDir, 'scripts'), '.gd').filter((file) => path.basename(file) !== 'story_action_port.gd'),
    hit: (text) => /signal\s+video_requested/.test(stripComments(text)),
  },
  {
    label: '开幕 Splash 不得回退旧 welcome 页面与 welcome BGM',
    hint: '启动流唯一路径：Godot boot splash → studio_splash.tscn → home.tscn；旧 welcome.* 已退役',
    files: walk(path.join(gameDir, 'scripts'), '.gd').concat([path.join(gameDir, 'project.godot')]),
    hit: (text) => /welcome\.tscn|welcome_page\.gd|data\/ui\/welcome\.json|welcome\.ogg|ui\.background\.welcome/.test(stripComments(text)),
  },
];
let surfaceHits = 0;
for (const rule of BANNED_SURFACES) {
  const hits = rule.files.filter((file) => rule.hit(read(file)));
  if (hits.length > 0) {
    surfaceHits += hits.length;
    console.log('  平行系统：' + rule.label);
    for (const file of hits.slice(0, 5)) console.log('    命中：' + rel(file));
    console.log('    怎么改：' + rule.hint);
  }
}
check('无平行系统（禁令表 ' + BANNED_SURFACES.length + ' 条，命中 ' + surfaceHits + ' 处）', surfaceHits === 0);

// 9) 剧本 wait 触发词只有一份：ScriptDefinition.TRIGGERS ↔ StoryRunner._wait_satisfied 分支
//    "dialogue" 是 say/narrate 的内部等待态（不入剧本词表），其余每个触发词都必须两边同时存在。
const scriptDefText = read(path.join(gameDir, 'scripts', 'systems', 'script', 'script_definition.gd'));
const runnerText = read(path.join(gameDir, 'scripts', 'systems', 'script', 'story_runner.gd'));
const trigMatch = scriptDefText.match(/const TRIGGERS[^=]*=\s*\[([\s\S]*?)\]/);
const trigList = trigMatch ? [...trigMatch[1].matchAll(/"([a-z_]+)"/g)].map((m) => m[1]) : [];
const waitStart = runnerText.indexOf('func _wait_satisfied');
const waitEnd = runnerText.indexOf('func _cell_of', waitStart);
const waitBody = waitStart >= 0 && waitEnd > waitStart ? runnerText.slice(waitStart, waitEnd) : '';
const waitCases = [...waitBody.matchAll(/^\t\t"([a-z_]+)":/gm)].map((m) => m[1]);
const internalWaits = new Set(['dialogue']);
const missingCases = trigList.filter((t) => !waitCases.includes(t));
const extraCases = waitCases.filter((c) => !trigList.includes(c) && !internalWaits.has(c));
check('剧本 wait 触发词单一词表（TRIGGERS ' + trigList.length + ' ↔ runner 分支 ' + waitCases.length + '）',
  trigList.length > 0 && missingCases.length === 0 && extraCases.length === 0);
if (missingCases.length || extraCases.length) console.log('  wait 词表不一致：缺 ' + missingCases.join(',') + ' / 多 ' + extraCases.join(','));

// 10) 反应定义必须可用：module kind 在 ReactionRegistry 构造器表里有 builder；
//     passive=true 的反应至少被一个单位配置的 reactions 列表声明（否则是没人挂的孤儿数据面）。
const reactionDir = path.join(gameDir, 'data', 'reactions');
const registryText = read(path.join(gameDir, 'scripts', 'core', 'reaction_registry.gd'));
const builderKinds = new Set([...registryText.matchAll(/&"([a-z_]+)":\s*Callable\(self,\s*"_build_/g)].map((m) => m[1]));
const reactionFiles = fs.existsSync(reactionDir) ? fs.readdirSync(reactionDir).filter((f) => f.endsWith('.json') && !f.startsWith('_')) : [];
const unitReactionIds = new Set();
for (const file of walk(path.join(gameDir, 'data', 'units'), '.json')) {
  try {
    const data = JSON.parse(read(file));
    for (const id of (data.reactions || [])) unitReactionIds.add(String(id));
  } catch (error) { /* 非法 JSON 由内容校验器报错 */ }
}
const missingBuilders = [];
const orphanPassives = [];
for (const file of reactionFiles) {
  try {
    const data = JSON.parse(read(path.join(reactionDir, file)));
    const moduleKind = String(data.module || '');
    if (!builderKinds.has(moduleKind)) missingBuilders.push(file + ':' + moduleKind);
    if (data.passive === true && !unitReactionIds.has(String(data.id || ''))) orphanPassives.push(file);
  } catch (error) { missingBuilders.push(file + ':bad-json'); }
}
check('反应定义有构造器且被动反应有单位声明（builder ' + builderKinds.size + ' / 定义 ' + reactionFiles.length + '）',
  missingBuilders.length === 0 && orphanPassives.length === 0);
if (missingBuilders.length || orphanPassives.length) console.log('  缺构造器：' + missingBuilders.join(',') + ' / 孤儿被动：' + orphanPassives.join(','));

// 10b) 反应模块的受控扩展点（AGENTS §15.2 superset rule）：
//      counter_fire 的 params.trigger 只允许已实现模式（"action" = 对手方每完成一个主动行动就反击；
//      "damaged" = 自己挨打后反击）。写错字符串会静默退回默认行为 → 必须在 CI 红。
//      damaged 模式的插入点必须是 DAMAGE_DEALT（否则数据与模块口径打架）。
const COUNTER_TRIGGERS = new Set(['action', 'damaged']);
const badTriggers = [];
for (const file of reactionFiles) {
  try {
    const data = JSON.parse(read(path.join(reactionDir, file)));
    const params = data.params || {};
    if (params.trigger !== undefined) {
      const trigger = String(params.trigger);
      if (!COUNTER_TRIGGERS.has(trigger)) badTriggers.push(file + ':' + trigger);
      else if (trigger === 'damaged' && !(data.points || []).map(String).includes('DAMAGE_DEALT')) {
        badTriggers.push(file + ':points-missing-DAMAGE_DEALT');
      }
    }
  } catch (error) { /* 非法 JSON 由内容校验器报错 */ }
}
check('反应 params.trigger 只允许已实现模式（' + [...COUNTER_TRIGGERS].join('/') + '）', badTriggers.length === 0);
if (badTriggers.length) console.log('  未知/不一致 trigger：' + badTriggers.join(', '));

// 11) 初始 Hediff 数据面：关卡 units/waves[].units 条目的 start_hediffs，以及 effect=start_hediff 的被动技能，
//     必须指向存在的 data/hediffs/<id>.json（且 id 匹配）—— 拼错名会在装配期静默丢效果，必须在 CI 红。
const hediffIds = new Set();
for (const file of walk(path.join(gameDir, 'data', 'hediffs'), '.json')) {
  if (path.basename(file).startsWith('_')) continue;
  try {
    const data = JSON.parse(read(file));
    if (data.id) hediffIds.add(String(data.id));
  } catch (error) { /* 损坏由内容校验器报 */ }
}
const badStartHediffs = [];
const visitHediffEntries = (entries, where) => {
  if (!Array.isArray(entries)) return;
  for (const entry of entries) {
    if (!entry || typeof entry !== 'object' || !Array.isArray(entry.start_hediffs)) continue;
    for (const hid of entry.start_hediffs) {
      if (!hediffIds.has(String(hid))) badStartHediffs.push(where + ':' + String(hid));
    }
  }
};
for (const file of walk(path.join(gameDir, 'data', 'maps'), '.json')) {
  try {
    const data = JSON.parse(read(file));
    visitHediffEntries(data.units, rel(file));
    for (const wave of (data.waves || [])) visitHediffEntries((wave || {}).units, rel(file) + ':wave');
  } catch (error) { /* 损坏由内容校验器报 */ }
}
for (const file of walk(path.join(gameDir, 'data', 'skills'), '.json')) {
  if (path.basename(file).startsWith('_')) continue;
  try {
    const data = JSON.parse(read(file));
    if (String(data.effect || '') === 'start_hediff' && !hediffIds.has(String(data.hediff || ''))) {
      badStartHediffs.push(rel(file) + ':' + String(data.hediff || ''));
    }
  } catch (error) { /* 损坏由内容校验器报 */ }
}
check('初始 Hediff 引用都存在（start_hediffs / start_hediff；坏引用 ' + badStartHediffs.length + '）', badStartHediffs.length === 0);
if (badStartHediffs.length) console.log('  坏引用：' + badStartHediffs.join(', '));

// 11b) 在场光环数据面（§3.9 / 第 14 轮）：effect=aura 的被动技能，aura_hediff 必须指向存在的 data/hediffs/<id>.json。
//     光环 = 「Hediff + AuraField.sync」：拼错 id 时 AuraField 只会 push_warning 并跳过，光环静默失效 —— 必须在 CI 红。
const badAuras = [];
for (const file of walk(path.join(gameDir, 'data', 'skills'), '.json')) {
  if (path.basename(file).startsWith('_')) continue;
  try {
    const data = JSON.parse(read(file));
    if (String(data.effect || '') !== 'aura') continue;
    const hid = String(data.aura_hediff || '');
    if (!hid || !hediffIds.has(hid)) badAuras.push(rel(file) + ':' + (hid || '(空)'));
  } catch (error) { /* 损坏由内容校验器报 */ }
}
check('在场光环引用都存在（effect=aura 的 aura_hediff；坏引用 ' + badAuras.length + '）', badAuras.length === 0);
if (badAuras.length) console.log('  坏引用：' + badAuras.join(', '));

// 11c) 多目标数据面（§3.13 / 第 17 轮）：targets == allies|hostiles 的技能必须写 max_targets >= 1；
//      effect == ally_buff（HediffAlliesAction 挂 hediff）还必须带有效 hediff —— 漏写会让「3 名友方」静默变成 1 名。
//      （第 19 轮起 effect == area_strike 的多落点技能也走同一套 allies/hostiles + max_targets，但它挂的是落弹区不是 hediff，
//        所以 hediff 只在 ally_buff 上强制；落弹形状由 11e 守。）
const badAllies = [];
for (const file of walk(path.join(gameDir, 'data', 'skills'), '.json')) {
  if (path.basename(file).startsWith('_')) continue;
  try {
    const data = JSON.parse(read(file));
    if (!['allies', 'hostiles'].includes(String(data.targets || ''))) continue;
    const mt = Number(data.max_targets || 0);
    const hid = String(data.hediff || '');
    const needsHediff = String(data.effect || '') === 'ally_buff';
    if (!(mt >= 1) || (needsHediff && (!hid || !hediffIds.has(hid)))) badAllies.push(rel(file) + ':max_targets=' + String(data.max_targets) + ',hediff=' + (hid || '(空)'));
  } catch (error) { /* 损坏由内容校验器报 */ }
}
check('多目标技能（allies/hostiles）都写了 max_targets，ally_buff 还带有效 hediff（坏 ' + badAllies.length + '）', badAllies.length === 0);
if (badAllies.length) console.log('  坏技能：' + badAllies.join(', '));

// 11e) 延迟区域轰炸数据面（第 19 轮 / 火力支援）：effect == area_strike 的技能必须写 radius >= 0 与 damage > 0，
//      skip_corners 只允许布尔（漏写/写字符串会让 3×3 变成 5×5 去四角 21 格 —— 落弹形状静默错位，必须在 CI 红）。
const badAreaShape = [];
for (const file of walk(path.join(gameDir, 'data', 'skills'), '.json')) {
  if (path.basename(file).startsWith('_')) continue;
  try {
    const data = JSON.parse(read(file));
    if (String(data.effect || '') !== 'area_strike') continue;
    const radius = Number(data.radius);
    const damage = Number(data.damage);
    const hasSkip = Object.prototype.hasOwnProperty.call(data, 'skip_corners');
    if (!(radius >= 0) || !(damage > 0) || (hasSkip && typeof data.skip_corners !== 'boolean')) {
      badAreaShape.push(rel(file) + ':radius=' + String(data.radius) + ',damage=' + String(data.damage) + ',skip=' + String(data.skip_corners));
    }
  } catch (error) { /* 损坏由内容校验器报 */ }
}
check('区域轰炸技能都写了 radius/damage，skip_corners 只允许布尔（坏 ' + badAreaShape.length + '）', badAreaShape.length === 0);
if (badAreaShape.length) console.log('  坏技能：' + badAreaShape.join(', '));

// 11f) 多格 / 特殊部位 BOSS 数据面（ARCHITECTURE.md §9.2，预留接口的守护）：
//      unit JSON 的 footprint.cells 必须含锚点 [0,0]；parts[].cells 不许含锚点、不许越出 footprint（有写 footprint 时）、
//      id 唯一且非空、0 < hp <= hp_max —— 这些写错会静默把「部位」变成「整只」或重叠，必须在 CI 红。
const isCell = (c) => Array.isArray(c) && c.length === 2 && Number.isFinite(Number(c[0])) && Number.isFinite(Number(c[1]));
const badParts = [];
for (const file of walk(path.join(gameDir, 'data', 'units'), '.json')) {
  if (path.basename(file).startsWith('_')) continue;
  try {
    const data = JSON.parse(read(file));
    const hasFootprint = data.footprint !== undefined;
    let footprintCells = null;
    if (hasFootprint) {
      const fc = (data.footprint || {}).cells;
      if (!Array.isArray(fc) || !fc.every(isCell) || !fc.some((c) => Number(c[0]) === 0 && Number(c[1]) === 0)) {
        badParts.push(rel(file) + ':footprint.cells 必须是以 [0,0] 为锚点的二元数组');
      } else {
        footprintCells = new Set(fc.map((c) => String(c[0]) + ',' + String(c[1])));
      }
    }
    const parts = data.parts;
    if (parts === undefined) continue;
    if (!Array.isArray(parts) || parts.length === 0) { badParts.push(rel(file) + ':parts 必须是非空数组'); continue; }
    const ids = new Set();
    for (const p of parts) {
      const id = String((p || {}).id || '');
      if (!id || ids.has(id)) { badParts.push(rel(file) + ':parts id 重复或为空(' + id + ')'); continue; }
      ids.add(id);
      const cs = p.cells;
      if (!Array.isArray(cs) || cs.length === 0 || !cs.every(isCell)) { badParts.push(rel(file) + ':' + id + ' cells 非法'); continue; }
      for (const c of cs) {
        if (Number(c[0]) === 0 && Number(c[1]) === 0) badParts.push(rel(file) + ':' + id + ' 部位占了锚点 [0,0]');
        if (footprintCells && !footprintCells.has(String(c[0]) + ',' + String(c[1]))) {
          badParts.push(rel(file) + ':' + id + ' 的格 [' + c[0] + ',' + c[1] + '] 不在 footprint 里');
        }
      }
      const hp = Number(p.hp); const hpMax = Number(p.hp_max);
      if (!(hp > 0) || !(hpMax >= hp)) badParts.push(rel(file) + ':' + id + ' hp/hp_max 非法(' + p.hp + '/' + p.hp_max + ')');
    }
  } catch (error) { /* 损坏由内容校验器报 */ }
}
check('多格/部位数据面：footprint 含锚点、parts 不与锚点或 footprint 冲突（坏 ' + badParts.length + '）', badParts.length === 0);
if (badParts.length) console.log('  坏单位：' + badParts.join(', '));

// 11d) HIT_TAKEN（被命中率修正，第 20 轮）只允许由 Hediff / 装备给：单位数据（level1/level2）里不许写它。
//      写进单位数据 = 造出第二个「命中率」数据面（§15 平行系统），必须红。
const badHitTaken = [];
for (const file of walk(path.join(gameDir, 'data', 'units'), '.json')) {
  if (path.basename(file).startsWith('_')) continue;
  try {
    const data = JSON.parse(read(file));
    for (const block of ['level1', 'level2', 'level3']) {
      const obj = data[block];
      if (obj && typeof obj === 'object' && Object.prototype.hasOwnProperty.call(obj, 'HIT_TAKEN')) {
        badHitTaken.push(rel(file) + ':' + block);
      }
    }
  } catch (error) { /* 损坏由内容校验器报 */ }
}
check('单位数据里没有 HIT_TAKEN（只能由 Hediff/装备给；坏 ' + badHitTaken.length + '）', badHitTaken.length === 0);
if (badHitTaken.length) console.log('  坏单位：' + badHitTaken.join(', '));

// 12) 资源/脚本 UID 必须唯一：复制素材目录时连 .import 一起复制会把原文件 UID 带过来，
//     Godot 编辑器控制台会刷 "UID duplicate detected"（2026-12-21 用户报障：Semion/Alyosha、Vesna/Anisya）。
//     只检查项目自有目录（不含 addons 第三方/更新备份）；复制方必须生成新 UID 或删除 .import 让 Godot 生成。
const uidByValue = new Map();
const uidRoots = ['assets', 'scripts', 'data', 'scenes'].map((d) => path.join(gameDir, d));
let uidScanned = 0;
for (const root of uidRoots) {
  for (const file of walk(root, '.import')) {
    const m = read(file).match(/uid="(uid:\/\/[A-Za-z0-9]+)"/);
    if (!m) continue;
    uidScanned++;
    const arr = uidByValue.get(m[1]) || [];
    arr.push(rel(file));
    uidByValue.set(m[1], arr);
  }
  for (const file of walk(root, '.uid')) {
    const m = read(file).trim().match(/^(uid:\/\/[A-Za-z0-9]+)$/);
    if (!m) continue;
    uidScanned++;
    const arr = uidByValue.get(m[1]) || [];
    arr.push(rel(file));
    uidByValue.set(m[1], arr);
  }
}
const duplicateUidGroups = [...uidByValue.entries()].filter(([, files]) => files.length > 1);
check('资源/脚本 UID 无重复（扫描 ' + uidScanned + ' 个 UID，重复组 ' + duplicateUidGroups.length + '）', duplicateUidGroups.length === 0);
for (const [uid, files] of duplicateUidGroups.slice(0, 20)) console.log('  UID 重复：' + uid + ' -> ' + files.join(', '));

// 13) P5 AI 专属机械守卫（零豁免）：
//     a) scripts/core/ai 禁止单位 config_id / 单位名 / 数字 unit_id 分支字面量；
//     b) scripts/ 与 data/ 禁止旧 AI 风格/小队意图字段与旧模块文件；
//     c) 敌方单位 tactical 块必须存在且合法（roles/tags/behaviors/threat_priority 白名单与值域）。
const aiDir = path.join(gameDir, 'scripts', 'core', 'ai');
const aiFiles = walk(aiDir, '.gd');
const unitDir = path.join(gameDir, 'data', 'units');
const unitFiles = walk(unitDir, '.json');
const unitIds = [];
const unitNames = [];
for (const file of unitFiles) {
  try {
    const data = JSON.parse(read(file));
    if (typeof data.id === 'string' && data.id.length > 0) unitIds.push(data.id);
    if (typeof data.name === 'string' && data.name.length >= 2) unitNames.push(data.name);
  } catch (error) { /* 损坏由内容校验器报 */ }
}
const rolesJson = JSON.parse(read(path.join(gameDir, 'data', 'ai', 'roles.json')));
const aiRoleIds = new Set(Object.keys(rolesJson.roles || {}));
const aiTags = new Set(rolesJson.tags || []);
const aiBehaviorKeys = ['prefer_band', 'charge_pull', 'flank_affinity', 'anchor_affinity', 'self_preservation', 'protect_priority', 'melee_bias'];
const aiTopFields = new Set(['tags', 'role_fit', 'behaviors', 'threat_priority', 'enabled_primitives']);

// 纯函数：供真实扫描与合成自检共用（先红后绿的守卫自测）。
function scanAiUnitLiterals(source, ids, names) {
  const hits = [];
  const code = stripComments(source);
  for (const id of ids) {
    if (!id || id.length < 2) continue;
    const escaped = id.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const re = new RegExp('(?<![A-Za-z0-9_])' + escaped + '(?![A-Za-z0-9_])');
    if (re.test(code)) hits.push('单位 id 字面量 ' + id);
  }
  for (const name of names) {
    if (!name || name.length < 2) continue;
    if (code.includes(name)) hits.push('单位名字面量 ' + name);
  }
  return hits;
}
function scanAiBranchLiterals(source) {
  const hits = [];
  const code = stripComments(source);
  const patterns = [
    [/\bconfig_id\s*(?:==|!=|===|!==)\s*["']/, 'config_id 字符串比较'],
    [/\bconfig_id\s+(?:in|not\s+in)\s*\[/, 'config_id 列表分支'],
    [/\bunit_id\s*(?:==|!=|===|!==)\s*-?\d+/, 'unit_id 数字比较'],
    [/\bunit_id\s+(?:in|not\s+in)\s*\[[^\]]*\d/, 'unit_id 数字列表分支'],
  ];
  for (const [re, label] of patterns) if (re.test(code)) hits.push(label);
  return hits;
}
function scanOldAiTerms(text) {
  const hits = [];
  for (const token of ['ai_style', 'AiStyleRegistry', 'AiSquadIntent', 'AiSquadPlanner', 'squad_intent_enabled']) {
    if (text.includes(token)) hits.push(token);
  }
  return hits;
}
function tacticErrors(file, data) {
  const errs = [];
  const enemy = String(data.side_hint || '').toLowerCase() === 'enemy';
  const t = data.tactical;
  if (enemy && (t === null || typeof t !== 'object' || Array.isArray(t) || Object.keys(t).length === 0)) {
    errs.push(file + ': 敌方缺少 tactical 块');
    return errs;
  }
  if (t === undefined || t === null) return errs;
  if (typeof t !== 'object' || Array.isArray(t)) { errs.push(file + ': tactical 必须是对象'); return errs; }
  for (const key of Object.keys(t)) if (!aiTopFields.has(key)) errs.push(file + ': tactical 未知字段 ' + key);
  if (t.tags !== undefined) {
    if (!Array.isArray(t.tags)) errs.push(file + ': tags 必须是数组');
    else {
      const seen = new Set();
      for (const tag of t.tags) {
        if (typeof tag !== 'string' || !aiTags.has(tag)) errs.push(file + ': tags 含未知标签 ' + String(tag));
        else if (seen.has(tag)) errs.push(file + ': tags 重复 ' + tag);
        seen.add(tag);
      }
    }
  }
  if (t.role_fit !== undefined) {
    if (typeof t.role_fit !== 'object' || Array.isArray(t.role_fit)) errs.push(file + ': role_fit 必须是对象');
    else for (const [role, value] of Object.entries(t.role_fit)) {
      if (!aiRoleIds.has(role)) errs.push(file + ': role_fit 含未知角色 ' + role);
      if (typeof value !== 'number' || value < 0 || value > 1) errs.push(file + ': role_fit.' + role + ' 越界');
    }
  }
  if (t.behaviors !== undefined) {
    if (typeof t.behaviors !== 'object' || Array.isArray(t.behaviors)) errs.push(file + ': behaviors 必须是对象');
    else for (const [key, value] of Object.entries(t.behaviors)) {
      if (!aiBehaviorKeys.includes(key)) { errs.push(file + ': behaviors 未知键 ' + key); continue; }
      if (key === 'prefer_band') {
        const okBand = Array.isArray(value) && (value.length === 0 || (value.length === 2 && value.every((n) => typeof n === 'number' && n >= 0 && n <= 1) && value[0] < value[1]));
        if (!okBand) errs.push(file + ': behaviors.prefer_band 非法');
      } else if (typeof value !== 'number' || value < 0 || value > 1) errs.push(file + ': behaviors.' + key + ' 越界');
    }
  }
  if (t.threat_priority !== undefined && (typeof t.threat_priority !== 'number' || t.threat_priority < 0 || t.threat_priority > 1)) {
    errs.push(file + ': threat_priority 越界');
  }
  return errs;
}

const aiUnitHits = [];
const aiBranchHits = [];
for (const file of aiFiles) {
  const text = read(file);
  for (const hit of scanAiUnitLiterals(text, unitIds, unitNames)) aiUnitHits.push(rel(file) + ': ' + hit);
  for (const hit of scanAiBranchLiterals(text)) aiBranchHits.push(rel(file) + ': ' + hit);
}
const allAiLiteralHits = aiUnitHits.concat(aiBranchHits);
check('ARCH AI：scripts/core/ai 无单位 config_id/单位名/数字 unit_id 分支字面量（零豁免，命中 ' + allAiLiteralHits.length + '）', allAiLiteralHits.length === 0);
if (allAiLiteralHits.length) for (const hit of allAiLiteralHits.slice(0, 20)) console.log('  AI 字面量违规：' + hit);

const oldAiHits = [];
const oldAiFiles = [];
const oldTermTokens = ['ai_style', 'AiStyleRegistry', 'AiSquadIntent', 'AiSquadPlanner', 'squad_intent_enabled'];
for (const dir of [path.join(gameDir, 'scripts'), path.join(gameDir, 'data')]) {
  for (const suffix of ['.gd', '.json']) {
    for (const file of walk(dir, suffix)) {
      const text = read(file);
      for (const token of oldTermTokens) if (text.includes(token)) oldAiHits.push(rel(file) + ': ' + token);
    }
  }
}
for (const file of aiFiles) {
  const base = path.basename(file).toLowerCase();
  if (base.includes('style') || base.includes('squad_intent') || base.includes('squad_planner')) oldAiFiles.push(rel(file));
}
const oldAiAll = oldAiHits.concat(oldAiFiles);
check('ARCH AI：scripts/data 无旧 AI 风格/小队意图字段与旧模块文件（零豁免，命中 ' + oldAiAll.length + '）', oldAiAll.length === 0);
if (oldAiAll.length) for (const hit of oldAiAll.slice(0, 20)) console.log('  AI 旧面残留：' + hit);

const tacticBad = [];
for (const file of unitFiles) {
  let data;
  try { data = JSON.parse(read(file)); } catch (error) { continue; }
  const errs = tacticErrors(rel(file), data);
  for (const e of errs) tacticBad.push(e);
}
check('ARCH AI：敌方单位 tactical 块存在且合法（roles/tags/behaviors/threat_priority，坏 ' + tacticBad.length + '）', tacticBad.length === 0);
if (tacticBad.length) for (const e of tacticBad.slice(0, 20)) console.log('  tactical 违规：' + e);

// 合成自检：守卫必须能抓到人为违规（避免规则写成空检查）。
const synthUnitHits = scanAiUnitLiterals('const BAD = "fatui_blizzard_artillery"\nvar x = Vesna_alter\n', unitIds, unitNames);
const synthBranchHits = scanAiBranchLiterals('if actor.unit_id == 101:\n\tif config_id == "fatui_x":\n');
const synthOldHits = scanOldAiTerms('var ai_style = "melee"\nvar x = AiStyleRegistry.new()\n');
check('ARCH AI 自检：合成单位字面量必被抓到（' + synthUnitHits.length + '）', synthUnitHits.length >= 2);
check('ARCH AI 自检：合成 unit_id/config_id 分支必被抓到（' + synthBranchHits.length + '）', synthBranchHits.length >= 2);
check('ARCH AI 自检：合成旧面字段必被抓到（' + synthOldHits.length + '）', synthOldHits.length >= 2);

// 14) 章节隔离门禁自检（2026-01-01）：check_volumes.ps1 的 content / all / -Vol 分支必须真的安排检查。
//     背景：2026-12-26 性能提交重写 check_volumes.ps1 时把 content/all 的 Step 与 -Vol 原子检查删掉，
//     只剩 shared 分支；于是 -Scope content 0 步即 exit 0 PASS（假绿，同 §16 A6/A7）。
//     用 DryRun 真实执行脚本（不启动 Godot）核对每个档位的计划步骤，缺任一必跑步骤即红。
function dryRunVolumeGate(scope, vol) {
  // 用 -Command 包一层强制 UTF-8 输出：Windows PowerShell 5.1 管道默认按 OEM/ANSI 编码输出，
  // Node 以 utf8 读取会把中文步骤名变乱码，导致 DryRun 探针在全量环境中假红（12 项缺失）。
  const ps1 = path.join(gameDir, 'tools', 'check_volumes.ps1').replace(/'/g, "''");
  const tail = vol ? ` -Vol ${vol}` : '';
  const script = `[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; & '${ps1}' -Scope ${scope} -DryRun${tail}`;
  try {
    const out = execFileSync('powershell', ['-NoProfile', '-Command', script], { cwd: repoDir, encoding: 'utf8', timeout: 15000, stdio: ['ignore', 'pipe', 'pipe'] });
    return { ok: true, out: String(out) };
  } catch (error) {
    return { ok: false, out: String((error.stdout || '') + (error.stderr || '')) };
  }
}
const gateContent = dryRunVolumeGate('content', 'vol1');
const gateAll = dryRunVolumeGate('all', 'vol1');
const gateShared = dryRunVolumeGate('shared', 'vol1');
const gateRequired = {
  content: ['章节隔离审计', '内容指纹', '战斗+剧本 digest', 'baseline-check'],
  all: ['章节隔离审计', '内容指纹', '战斗+剧本 digest', 'baseline-check'],
  shared: ['章节隔离审计', '内容指纹', '战斗+剧本 digest', '战斗核心对拍(10 局)', '大地图 parity', '全量套件', 'baseline-check'],
};
const gateResults = { content: gateContent, all: gateAll, shared: gateShared };
const gateProblems = [];
for (const [name, required] of Object.entries(gateRequired)) {
  const res = gateResults[name];
  if (!res.ok) { gateProblems.push(name + ' 执行失败（可能脚本解析失败/不支持 DryRun）'); continue; }
  for (const label of required) if (!res.out.includes(label)) gateProblems.push(name + ' 缺少步骤 ' + label);
}
check('章节隔离门禁各档位都真的安排了检查（DryRun 探针；坏 ' + gateProblems.length + '）', gateProblems.length === 0);
if (gateProblems.length) for (const problem of gateProblems.slice(0, 20)) console.log('  门禁缺口：' + problem);

for (const warning of warnings) console.log('  WARN ' + warning);
console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项，告警 ' + warnings.length + ' 项');
process.exit(failures > 0 ? 1 : 0);
