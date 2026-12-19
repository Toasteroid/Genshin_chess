// game/tools/sync_tuner_presets.mjs
// 把 data/units/*.json 的 pawn.layer_fit / head_scale / weapon_fit 烘进调参器，
// 保证「调参器打开时看到的就是游戏里跑的」——不再手抄、不再漂移。
// 用法：node game/tools/sync_tuner_presets.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const unitsDir = path.join(here, '..', '..', 'data', 'units');
const htmlPath = path.join(here, '..', 'pawn_tuner.html');
const units = fs.readdirSync(unitsDir).filter((f) => f.endsWith('.json')).sort();

const fit = {}, headScale = {}, weaponFit = {}, weaponBelow = {}, layerOrder = {};
for (const file of units) {
  const id = file.replace(/\.json$/, '');
  const cfg = JSON.parse(fs.readFileSync(path.join(unitsDir, file), 'utf8'));
  const pawn = cfg.pawn || {};
  if (pawn.layer_fit && Object.keys(pawn.layer_fit).length > 0) fit[id] = pawn.layer_fit;
  if (pawn.head_scale !== undefined && pawn.head_scale !== 1) headScale[id] = pawn.head_scale;
  if (pawn.weapon_fit && Object.keys(pawn.weapon_fit).length > 0) weaponFit[id] = pawn.weapon_fit;
  if (Array.isArray(pawn.weapon_below_dirs) && pawn.weapon_below_dirs.length > 0) weaponBelow[id] = pawn.weapon_below_dirs;
  if (Array.isArray(pawn.layer_order) && pawn.layer_order.length > 0) layerOrder[id] = pawn.layer_order;
}

const html = fs.readFileSync(htmlPath, 'utf8');
const begin = '// ===== FIT_FROM_GAME BEGIN';
const endMark = '// ===== FIT_FROM_GAME END ===';
const i = html.indexOf(begin);
const j = html.indexOf(endMark);
if (i < 0 || j < 0) { console.error('找不到 FIT_FROM_GAME 标记'); process.exit(1); }
const payload = [
  '// ===== FIT_FROM_GAME BEGIN（由 game/tools/sync_tuner_presets.mjs 从 data/units/*.json 生成，勿手改）=====',
  '// 为什么要有这一块：调参器 v3 起把每层参数**手抄**在 PRESETS 里，只抄了 south，',
  '// east/north 一直是默认值 —— 于是打开网页看到的和游戏里跑的不是同一套（用户 2026-11-24 报「图层被弄乱」）。',
  '// 现在以游戏 JSON 为唯一真相：生成脚本写入这里，调参器启动时覆盖 PRESETS。',
  'const FIT_FROM_GAME = ' + JSON.stringify(fit, null, 2) + ';',
  'const HEAD_SCALE_FROM_GAME = ' + JSON.stringify(headScale, null, 2) + ';',
  'const WEAPON_FIT_FROM_GAME = ' + JSON.stringify(weaponFit, null, 2) + ';',
  'const WEAPON_BELOW_FROM_GAME = ' + JSON.stringify(weaponBelow, null, 2) + ';',
  'const ORDER_FROM_GAME = ' + JSON.stringify(layerOrder, null, 2) + ';',
  endMark,
].join('\n');
const next = html.slice(0, i) + payload + html.slice(j + endMark.length);
fs.writeFileSync(htmlPath, next, 'utf8');
console.log('已同步：' + Object.keys(fit).length + ' 个角色有 layer_fit，' + Object.keys(weaponFit).length + ' 个有 weapon_fit');
for (const id of Object.keys(fit)) console.log('  ' + id + ': ' + Object.keys(fit[id]).join('/'));