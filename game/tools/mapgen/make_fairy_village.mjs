// game/tools/mapgen/make_fairy_village.mjs
// 妖精村底图 + 村庄结构：115 × 90（宽 × 高）。
//
//   x ∈ [0, 38)   敌人进攻方向：只有地形/植被，**不放任何建筑**（用户 2026-11-28 口径）
//   x ∈ [38, 115) 妖精村：道路骨架 → 沿街房屋 → 围栏/农田/池塘 → 植被
//
// 用法：node game/tools/mapgen/make_fairy_village.mjs [--seed N] [--out path]
// 产物与编辑器导出同格式（schema_version=2，带 props / door_rotations），
// 可以直接被编辑器「导入」后手工微调。

import { generateMap, rleEncode } from './mapgen.mjs';
import { buildVillage, tileNoise } from './village.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');

const args = process.argv.slice(2);
const argOf = (name, fallback) => {
  const i = args.indexOf(name);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};
const WIDTH = 115;
const HEIGHT = 90;
const SEED = Number(argOf('--seed', 20261128));
// 生成器只产「草稿底图」：正式关卡 = 编辑器导出（带单位/波次/剧本），别覆盖它
const OUT = argOf('--out', path.join(gameDir, 'data', 'maps', '_fairy_village_draft.json'));
const VILLAGE_X0 = 38;

const colors = JSON.parse(fs.readFileSync(path.join(gameDir, 'data', 'mapgen', 'tile_colors.json'), 'utf8')).colors;
const editorAssets = JSON.parse(fs.readFileSync(path.join(gameDir, 'data', 'mapgen', 'editor_assets.json'), 'utf8'));
const tabs = editorAssets.tabs;
const tabOf = (id) => tabs.find((t) => t.id === id) || { items: [] };
const byId = new Map();
for (const tab of tabs) for (const item of tab.items) byId.set(item.id, item);

// ---------------------------------------------------------------- 1. 地形底图
const regions = [
  { biome: 'grassland', polygon: [[0, 0], [WIDTH, 0], [WIDTH, HEIGHT], [0, HEIGHT]] },
];
const t0 = Date.now();
const base = generateMap({
  width: WIDTH, height: HEIGHT, seed: SEED,
  regions,
  lakes: [],
  colors,
  options: { colorThreshold: 60, patchCount: [5, 8], clusterSize: [3, 7] },
});

// 地形归一：mapgen 的颜色相似度会给草原铺出「森林地表」贴图；村庄要草地/土，
// 所以按类别折到 {mossy, soil, soilrich, gravel, mud} 这一族（保留 patch 形状，不重画）。
// 荒野地面：森林 → 成块 marsh（噪声斑块，不是斜线）；石质 → gravel；其余保留 soil/mud
const groundMap = (name, x, y) => {
  if (/forest|rainforest|jungle/.test(name)) return tileNoise(x, y, 11) > 0.55 ? 'marsh' : 'mud';
  if (/rock|stone|asphalt|concrete|tile/.test(name)) return 'gravel';
  if (/desert|sand|ice|snow|tundra/.test(name)) return 'mud';
  return name;
};
for (let i = 0; i < base.terrainNames.length; i++) {
  if (!base.terrainNames[i]) continue;
  base.terrainNames[i] = groundMap(base.terrainNames[i], i % WIDTH, Math.floor(i / WIDTH));
}

// ---------------------------------------------------------------- 2. 村庄结构
const village = buildVillage({
  width: WIDTH, height: HEIGHT, seed: SEED + 7, villageX0: VILLAGE_X0,
  terrainNames: base.terrainNames.slice(),
  assets: { byId, grass: tabOf('grass').items, trees: tabOf('tree').items, debris: tabOf('debris').items },
});

// ---------------------------------------------------------------- 3. 组装单文件
const palette = { terrain: [], grass: [], trees: [], debris: [], walls: [] };
const indexOf = (layer, name) => {
  let i = palette[layer].indexOf(name);
  if (i < 0) { i = palette[layer].length; palette[layer].push(name); }
  return i;
};
const terrainCells = new Int32Array(WIDTH * HEIGHT).fill(-1);
for (let i = 0; i < terrainCells.length; i++) {
  const name = village.terrain[i];
  if (name) terrainCells[i] = indexOf('terrain', name);
}
function layerGrid(map, layerName) {
  const cells = new Int32Array(WIDTH * HEIGHT).fill(-1);
  for (const [i, file] of map.entries()) cells[i] = indexOf(layerName, file);
  return cells;
}
const grassGrid = layerGrid(village.grass, 'grass');
const treesGrid = layerGrid(village.trees, 'trees');
const debrisGrid = layerGrid(village.debris, 'debris');
const wallsGrid = layerGrid(village.walls, 'walls');

const exported = {
  id: 'fairy_village',
  version: 1,
  schema_version: 2,
  size: [WIDTH, HEIGHT],
  seed: SEED,
  palette,
  layers: {
    terrain: rleEncode(WIDTH, HEIGHT, terrainCells),
    grass: rleEncode(WIDTH, HEIGHT, grassGrid),
    trees: rleEncode(WIDTH, HEIGHT, treesGrid),
    debris: rleEncode(WIDTH, HEIGHT, debrisGrid),
    walls: rleEncode(WIDTH, HEIGHT, wallsGrid),
  },
  regions: [],
  options: {},
  props: village.props.map((p) => ({
    item: p.item, layer: p.layer, x: p.x, y: p.y, w: p.w, h: p.h,
    rotated: p.rotated, kind: p.kind, tint: p.tint, pieces: p.pieces,
  })),
  tints: {
    walls: Object.fromEntries([...village.tints.entries()].map(([i, c]) => [String(i), c])),
    terrain: Object.fromEntries([...village.terrainTints.entries()].map(([i, c]) => [String(i), c])),
  },
  door_rotations: Object.fromEntries([...village.doorRotations.entries()]),
};

fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, JSON.stringify(exported), 'utf8');

// ---------------------------------------------------------------- 4. 报告
const r = village.reports;
const ms = Date.now() - t0;
const kb = (Buffer.byteLength(JSON.stringify(exported)) / 1024).toFixed(1);
console.log('妖精村 ' + WIDTH + '×' + HEIGHT + ' seed=' + SEED + '（左 1/3 进攻区 / 右 2/3 村庄）' + ms + 'ms');
console.log('房屋 ' + r.buildings.length + ' 栋 / 房间 ' + r.roomTotal + ' 间：' + Object.entries(r.roleCount).map(([k, v]) => k + ' ' + v).join(' / '));
console.log('补空院房 ' + r.infill + ' 栋 · 路旁装饰 ' + r.sideDecor + ' 件');
const totalRooms = Object.values(r.roleCount).reduce((a, b) => a + b, 0) || 1;
console.log('房间用途：' + Object.entries(r.roleCount)
  .map(([k, v]) => k + ' ' + v + '(' + (v / totalRooms * 100).toFixed(0) + '%)').join(' / '));
console.log('门朝向自检：纠正 ' + (r.doorFixed || 0) + ' 扇（竖墙必须是竖门）');
console.log('墙 ' + r.counts.walls + ' · 门 ' + r.counts.doors + ' · 栅栏 ' + r.counts.fences +
  ' · 道路 ' + r.counts.roads + ' · 室内地板 ' + r.counts.floors + ' · 水 ' + r.counts.water + ' · 农田 ' + r.counts.plots);
console.log('家具 ' + r.counts.props + ' 件 · 草 ' + r.counts.grass + ' · 树 ' + r.counts.trees + ' · 碎石 ' + r.counts.debris + ' · 位置试探跳过 ' + r.skipped);
console.log('地形贴图种类 ' + palette.terrain.length + '：' + palette.terrain.join(', '));
if (r.errors.length) {
  console.log('⚠ 结构错误 ' + r.errors.length + ' 条：');
  for (const e of r.errors.slice(0, 20)) console.log('  - ' + e);
} else {
  console.log('结构错误 0 条');
}
// 抽样坐标（人工核对家具用）
const sample = r.buildings.map((b) => b.rooms.join('+') + '@' + b.x + ',' + b.y + ' ' + b.w + 'x' + b.h);
console.log('建筑清单：\n  ' + sample.join('\n  '));
console.log('导出：' + OUT + '（' + kb + 'KB）');
