// game/tools/tests/test_generated_data_fresh.mjs
// 「生成物新鲜度」守卫（node 侧；2026-12-31，REGRESSIONS 四十三）。
//
// 为什么要有它：editor_assets.json / unit_roster.json / map_editor.html 都是「生成物」，
// 以前它们的生成器只会在有人记得手跑时重生成 —— 声明表/单位数据/编辑器源码改了以后产物过期，
// 没有任何自动化门禁会红（asset_index 漂移就是这么发生的）。
// 做法：和 GDScript 侧的 test_asset_index_fresh.gd 同一个套路 ——
//   生成器与守卫**共用同一份构造实现**（sync_editor_assets.mjs::buildEditorAssets /
//   sync_editor_roster.mjs::buildRoster / build_map_editor.mjs::buildEditorHtml），
//   守卫重新算一遍并与仓库里的文件逐字节比对 → 过期/手改立刻 FAIL。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { serializeEditorAssets } from '../sync/sync_editor_assets.mjs';
import { serializeRoster } from '../sync/sync_editor_roster.mjs';
import { buildEditorHtml } from '../build_map_editor.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');

let checks = 0;
let failures = 0;

function firstDiff(a, b) {
  const limit = Math.min(a.length, b.length);
  for (let i = 0; i < limit; i++) {
    if (a[i] !== b[i]) {
      const from = Math.max(0, i - 60);
      return '第 ' + i + ' 字符：实际…' + a.slice(from, i + 60) + '… / 期望…' + b.slice(from, i + 60) + '…';
    }
  }
  return '前缀相同，长度不同（实际 ' + a.length + ' / 期望 ' + b.length + '）';
}

function checkText(label, actual, expected) {
  checks += 1;
  if (actual === expected) {
    console.log('  OK   ' + label);
  } else {
    failures += 1;
    console.log('  [FAIL] ' + label);
    console.log('     ' + firstDiff(actual, expected));
  }
}

console.log('=== 生成物新鲜度守卫（editor_assets / unit_roster / map_editor.html）===');
checkText('data/mapgen/editor_assets.json == sync_editor_assets 当前重算结果',
  fs.readFileSync(path.join(gameDir, 'data', 'mapgen', 'editor_assets.json'), 'utf8'),
  serializeEditorAssets());
checkText('data/mapgen/unit_roster.json == sync_editor_roster 当前重算结果',
  fs.readFileSync(path.join(gameDir, 'data', 'mapgen', 'unit_roster.json'), 'utf8'),
  serializeRoster());
checkText('tools/map_editor.html == build_map_editor 当前重算结果',
  fs.readFileSync(path.join(gameDir, 'tools', 'map_editor.html'), 'utf8'),
  buildEditorHtml());
console.log('（data/mapgen/asset_index.json 与 tile_colors.json 由 GDScript 侧 tests/test_asset_index_fresh.gd 守）');
console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
