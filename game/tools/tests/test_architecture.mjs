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

for (const warning of warnings) console.log('  WARN ' + warning);
console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项，告警 ' + warnings.length + ' 项');
process.exit(failures > 0 ? 1 : 0);
