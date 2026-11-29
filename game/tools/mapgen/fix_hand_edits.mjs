// game/tools/mapgen/fix_hand_edits.mjs
// 手工微调后的自动体检/纠正（只动明确可判定的两类问题）：
//   ① 地表缺格：某格没有地基 → 用四邻里最常见的地基补上（否则游戏里是个空洞）
//   ② 餐椅朝西：素材没有朝西的椅子，「桌子在椅子西边」永远背对桌子 → 把椅子挪到桌子另一侧（镜像位），
//      镜像位被占用时不动，只在报告里列出（不擅自删除用户摆的东西）
//
// 用法：
//   node game/tools/mapgen/fix_hand_edits.mjs [--map game/data/maps/fairy_village_01.json] [--dry]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { rleDecode, rleEncode } from './mapgen.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const args = process.argv.slice(2);
const argOf = (name, fallback) => {
  const i = args.indexOf(name);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};
const MAP = argOf('--map', path.join(gameDir, 'data', 'maps', 'fairy_village_01.json'));
const DRY = args.includes('--dry');

const raw = JSON.parse(fs.readFileSync(MAP, 'utf8'));
const W = Number(raw.size[0]);
const H = Number(raw.size[1]);
const terrain = rleDecode(W, H, raw.layers.terrain);
const terrainPalette = (raw.palette && raw.palette.terrain) || [];
const fixes = { terrainFilled: [], chairsMoved: [], chairsSkipped: [] };

// ---------------- ① 地表缺格 ----------------
const terrainAt = (x, y) => (x < 0 || y < 0 || x >= W || y >= H) ? -1 : terrain[y * W + x];
for (let y = 0; y < H; y += 1) {
  for (let x = 0; x < W; x += 1) {
    const i = y * W + x;
    if (terrain[i] >= 0) continue;
    const counts = new Map();
    for (const [dx, dy] of [[0, -1], [0, 1], [-1, 0], [1, 0]]) {
      const value = terrainAt(x + dx, y + dy);
      if (value < 0) continue;
      counts.set(value, (counts.get(value) || 0) + 1);
    }
    if (counts.size === 0) continue;
    const best = [...counts.entries()].sort((a, b) => b[1] - a[1])[0][0];
    terrain[i] = best;
    fixes.terrainFilled.push({ x, y, name: terrainPalette[best] || String(best) });
  }
}

// ---------------- ② 餐椅朝西 ----------------
const props = raw.props || [];
const occupancy = new Map();
for (const p of props) {
  for (let dy = 0; dy < (p.h || 1); dy += 1) {
    for (let dx = 0; dx < (p.w || 1); dx += 1) occupancy.set((p.x + dx) + ',' + (p.y + dy), p);
  }
}
const tableCells = new Set();
for (const p of props) {
  if (!String(p.item).includes('table')) continue;
  for (let dy = 0; dy < (p.h || 1); dy += 1) {
    for (let dx = 0; dx < (p.w || 1); dx += 1) tableCells.add((p.x + dx) + ',' + (p.y + dy));
  }
}
// 落点必须：没有别的家具/桌子、**没有墙**、且是室内地板（tilestone / flagstone / woodfloor）。
// 上一版只查了家具占用，结果把椅子挪进了墙里、挪到了室外（用户地图上实测到）。
const wallLayer = rleDecode(W, H, raw.layers.walls);
const terrainLayer = rleDecode(W, H, raw.layers.terrain);
const groundName = (x, y) => (x < 0 || y < 0 || x >= W || y >= H) ? '' : String((raw.palette.terrain || [])[terrainLayer[y * W + x]] || '');
const hasWall = (x, y) => (x < 0 || y < 0 || x >= W || y >= H) ? true : wallLayer[y * W + x] >= 0;
const INDOOR_FLOORS = ['tilestone', 'flagstone', 'woodfloor'];
const free = (x, y) => !occupancy.has(x + ',' + y) && !tableCells.has(x + ',' + y)
  && !hasWall(x, y) && INDOOR_FLOORS.includes(groundName(x, y));
for (const p of props) {
  const item = String(p.item);
  if (!item.includes('diningchair')) continue;
  const variant = item.split('_').pop();
  const tableNorth = tableCells.has(p.x + ',' + (p.y - 1));
  const tableSouth = tableCells.has(p.x + ',' + (p.y + 1));
  const tableEast = tableCells.has((p.x + 1) + ',' + p.y);
  const tableWest = tableCells.has((p.x - 1) + ',' + p.y);
  const expected = [];
  if (tableNorth) expected.push('back');
  if (tableSouth) expected.push('front');
  if (tableEast) expected.push('side');
  if (tableWest) expected.push('none');
  if (expected.length === 0 || expected.includes(variant)) continue;
  // 只有「桌子在西边」是可自动纠正的：把椅子挪到桌子另一侧（x-2），朝向表—椅关系随之正确
  if (!tableWest) { fixes.chairsSkipped.push({ x: p.x, y: p.y, item: item.split('/').pop(), why: '朝向不对但桌子不在西侧，需人工看' }); continue; }
  // 首选：镜像位（桌子另一侧，同排）——保持原来的「一排桌椅」构图
  const mirrorX = p.x - 2;
  if (free(mirrorX, p.y)) {
    occupancy.delete(p.x + ',' + p.y);
    occupancy.set(mirrorX + ',' + p.y, p);
    fixes.chairsMoved.push({ from: [p.x, p.y], to: [mirrorX, p.y], item: item.split('/').pop(), how: '镜像位' });
    p.x = mirrorX;
    continue;
  }
  // 次选：围着这张桌子找一个空位 + 合法朝向（桌子在南→front / 在北→back / 在东→side）
  const chairId = String(p.item);
  const candidates = [];
  for (const [key, tableProp] of occupancy) {
    if (!String(tableProp.item).includes('table')) continue;
    const [tx, ty] = key.split(',').map(Number);
    const w = tableProp.w || 1;
    const h = tableProp.h || 1;
    for (let dy = 0; dy < h; dy += 1) {
      for (let dx = 0; dx < w; dx += 1) {
        const cx = tx + dx;
        const cy = ty + dy;
        candidates.push({ x: cx, y: cy - 1, variant: 'front' });   // 桌子在南
        candidates.push({ x: cx, y: cy + 1, variant: 'back' });    // 桌子在北
        candidates.push({ x: cx + 1, y: cy, variant: 'side' });    // 桌子在东
      }
    }
  }
  const ranked = candidates
    .filter((c) => free(c.x, c.y) && !tableCells.has(c.x + ',' + c.y))
    .map((c) => ({ ...c, dist: Math.abs(c.x - p.x) + Math.abs(c.y - p.y) }))
    .sort((a, b) => a.dist - b.dist);
  const pick = ranked[0];
  if (!pick) { fixes.chairsSkipped.push({ x: p.x, y: p.y, item: item.split('/').pop(), why: '桌子周围没有空位' }); continue; }
  const fromCell = [p.x, p.y];
  occupancy.delete(p.x + ',' + p.y);
  p.x = pick.x;
  p.y = pick.y;
  p.item = chairId.replace(/_(back|front|side)$/, '_' + pick.variant);
  occupancy.set(pick.x + ',' + pick.y, p);
  fixes.chairsMoved.push({ from: fromCell, to: [pick.x, pick.y], item: item.split('/').pop(), how: pick.variant });
}

raw.layers.terrain = rleEncode(W, H, terrain);
if (!DRY) fs.writeFileSync(MAP, JSON.stringify(raw), 'utf8');

console.log('地图：' + path.relative(gameDir, MAP) + (DRY ? '（dry-run，不写盘）' : '（已写回）'));
console.log('① 补地表 ' + fixes.terrainFilled.length + ' 格：' + JSON.stringify(fixes.terrainFilled.slice(0, 5)));
console.log('② 挪椅子 ' + fixes.chairsMoved.length + ' 把：' + JSON.stringify(fixes.chairsMoved));
if (fixes.chairsSkipped.length > 0) {
  console.log('③ 需要人工看的椅子 ' + fixes.chairsSkipped.length + ' 把：' + JSON.stringify(fixes.chairsSkipped));
}
