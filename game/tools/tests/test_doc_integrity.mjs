
// game/tools/test_doc_integrity.mjs
// 文档完整性守卫：防止「文档被误删」再次发生（2026-11-24 曾删掉 doc/战棋战斗机制.md）。
// 检查：① 关键文档存在；② README 里引用的 doc/*.md 都存在；③ 每个阶段快照目录都有完整的 11 份。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.join(here, '..', '..', '..');

let checks = 0, failures = 0;
const check = (label, ok) => { checks++; if (!ok) { failures++; console.log('  [FAIL] ' + label); } };

const REQUIRED = [
  'README.md',
  'AGENTS.md',
  'doc/战棋战斗机制.md',
  'doc/教程_TileMap入门.md',
  'doc/欢迎页与首页.md',
  'doc/玩家操控UI.md',
  'doc/战斗部分专题/TASKS_BATTLE.md',
  'doc/大地图部分专题/地图非建筑部分生成机制.md',
  'doc/大地图部分专题/大地图开发任务清单.md',
  'doc/大地图部分专题/素材盘点.md',
  'doc/大地图部分专题/妖精村.md',
  'doc/人物技能/薇斯纳.md',
  'doc/人物技能/沃雅妮莎.md',
  'doc/关卡说明/妖精村/妖精村关卡.md',
  'doc/关卡说明/妖精村/妖精村剧本.md',
  'doc/人物技能/精英NPC/阿廖莎·林德贝克五世.md',
];
for (const rel of REQUIRED) {
  check('存在：' + rel, fs.existsSync(path.join(repo, rel)));
}

// README 里引用的 doc/*.md（只用字母/数字/下划线/中文/斜杠/点，避免吃到标点）
const readme = fs.readFileSync(path.join(repo, 'README.md'), 'utf8');
const referenced = new Set();
for (const match of readme.matchAll(/doc\/[A-Za-z0-9_\u4e00-\u9fff\/.-]+?\.md/g)) {
  referenced.add(match[0]);
}
for (const rel of [...referenced].sort()) {
  check('README 引用存在：' + rel, fs.existsSync(path.join(repo, rel)));
}

// 阶段快照：每个 doc/YYYYMMDD_HHMM 目录必须有 11 份
// 旧快照天然少几份（那时还没有 BIGMAP_REPORT 等）；只要求：最新快照 11 份齐全，旧快照至少有核心 8 份
const EXPECTED_SNAPSHOT = ['ARCHITECTURE.md', 'BIGMAP_REPORT.md', 'CHANGELOG.md', 'CONVENTIONS.md', 'DECISIONS.md',
  'PROJECT_STATE.md', 'REGRESSIONS.md', 'RULE.md', 'SCENE_MODEL.md', 'SCRIPT.md', 'TASKS.md'];
const CORE_SNAPSHOT = ['ARCHITECTURE.md', 'CHANGELOG.md', 'CONVENTIONS.md', 'DECISIONS.md', 'PROJECT_STATE.md',
  'RULE.md', 'SCRIPT.md', 'TASKS.md'];
const docDir = path.join(repo, 'doc');
const snapshots = fs.readdirSync(docDir, { withFileTypes: true })
  .filter((entry) => entry.isDirectory() && /^[0-9]{8}_[0-9]{4}$/.test(entry.name))
  .map((entry) => entry.name)
  .sort();
check('至少有一个阶段快照目录', snapshots.length > 0);
const latest = snapshots[snapshots.length - 1];
for (const snap of snapshots) {
  const files = new Set(fs.readdirSync(path.join(docDir, snap)));
  if (snap === latest) {
    const missing = EXPECTED_SNAPSHOT.filter((name) => !files.has(name));
    check('最新快照 ' + snap + ' 有 11 份（缺：' + (missing.join('、') || '无') + '）', missing.length === 0);
  } else {
    const missing = CORE_SNAPSHOT.filter((name) => !files.has(name));
    check('历史快照 ' + snap + ' 有核心 8 份（缺：' + (missing.join('、') || '无') + '）', missing.length === 0);
  }
}

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
