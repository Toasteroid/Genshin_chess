// game/tools/sync/sync_enemy_tuner.mjs
// 把敌人单位（愚人众 / 冬契军）的图层定义 + 包围盒烘进 pawn_tuner.html 的 ENEMY_TUNER 块，
// 数据来自 game/tools/asset_tools/enemy_tuner_manifest.json（由 enemy_pawns.py --write 生成）。
// 用法：node game/tools/sync/sync_enemy_tuner.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const manifestPath = path.join(here, '..', 'asset_tools', 'enemy_tuner_manifest.json');
const htmlPath = path.join(here, '..', 'pawn_tuner.html');
if (!fs.existsSync(manifestPath)) {
  console.error('找不到 ' + manifestPath + '（先跑 python game/tools/asset_tools/enemy_pawns.py --write）');
  process.exit(1);
}
const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
const html = fs.readFileSync(htmlPath, 'utf8');
const begin = '// ===== ENEMY_TUNER BEGIN';
const endMark = '// ===== ENEMY_TUNER END =====';
const i = html.indexOf(begin);
const j = html.indexOf(endMark);
if (i < 0 || j < 0) { console.error('找不到 ENEMY_TUNER 标记'); process.exit(1); }
const payload = [
  '// ===== ENEMY_TUNER BEGIN（由 game/tools/sync/sync_enemy_tuner.mjs 从 tools/asset_tools/enemy_tuner_manifest.json 生成，勿手改）=====',
  'const ENEMY_PRESETS = ' + JSON.stringify(manifest.presets, null, 2) + ';',
  'const ENEMY_BBOX_INLINE = ' + JSON.stringify(manifest.bboxes, null, 2) + ';',
  'for (const [id, p] of Object.entries(ENEMY_PRESETS)) { PRESETS[id] = p; }',
  'for (const [name, bb] of Object.entries(ENEMY_BBOX_INLINE)) { BBOX_TABLE[name] = bb; }',
  '// 调参器里敌人也不显示武器层（weapon:""，不带武器调参）',
  endMark,
].join('\n');
const next = html.slice(0, i) + payload + html.slice(j + endMark.length);
fs.writeFileSync(htmlPath, next, 'utf8');
const ids = Object.keys(manifest.presets || {});
console.log('敌人调参器预设已同步：' + ids.length + ' 个单位（' + Object.keys(manifest.bboxes || {}).length + ' 个包围盒）');
console.log('  愚人众：' + ids.filter((id) => manifest.presets[id].type === 'fatui').length +
  '  冬契军：' + ids.filter((id) => manifest.presets[id].type === 'windfae').length);
