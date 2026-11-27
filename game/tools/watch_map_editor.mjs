
// game/tools/watch_map_editor.mjs
// 开发时开着它：改 data/units/*.json、名册、模板、核心、算法后自动重新同步 + 重新打包编辑器。
// 用法：node game/tools/watch_map_editor.mjs
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..');
const watchPaths = [
  path.join(gameDir, 'data', 'units'),
  path.join(gameDir, 'data', 'mapgen', 'unit_roster.json'),
  path.join(gameDir, 'data', 'mapgen', 'editor_assets.json'),
  path.join(here, 'map_editor_template.html'),
  path.join(here, 'editor_src', 'editor_core.mjs'),
  path.join(here, 'mapgen', 'mapgen.mjs'),
  path.join(here, 'mapgen', 'furniture_catalog.mjs'),
];

function rebuild() {
  try {
    execFileSync(process.execPath, [path.join(here, 'sync_editor_roster.mjs')], { stdio: 'inherit' });
    execFileSync(process.execPath, [path.join(here, 'build_map_editor.mjs')], { stdio: 'inherit' });
    console.log('[watch] ' + new Date().toLocaleTimeString() + ' 已重新打包 map_editor.html');
  } catch (error) {
    console.error('[watch] 打包失败：' + error.message);
  }
}

let timer = null;
function schedule() {
  if (timer) clearTimeout(timer);
  timer = setTimeout(rebuild, 300);
}

for (const target of watchPaths) {
  if (!fs.existsSync(target)) { console.warn('[watch] 跳过不存在的路径：' + target); continue; }
  fs.watch(target, { recursive: fs.statSync(target).isDirectory() }, schedule);
}
console.log('[watch] 监听中：改 data/units 或编辑器源码会自动重打包；Ctrl+C 退出');
rebuild();
