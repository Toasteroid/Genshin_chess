
// game/tools/make_fairy_village.mjs
// 妖精村底图：115 × 90（宽 × 高）
// 左 1/4 丛林（jungle），右 3/4 草原（grassland）。
// 用法：node game/tools/make_fairy_village.mjs
import { generateMap, exportMap } from './mapgen.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..');
const colors = JSON.parse(fs.readFileSync(path.join(gameDir, 'data', 'mapgen', 'tile_colors.json'), 'utf8')).colors;

const WIDTH = 115;   // 长
const HEIGHT = 90;   // 宽
const SEED = 20261126;
const JUNGLE_RATIO = 0.25;
const splitX = Math.floor(WIDTH * JUNGLE_RATIO);

const regions = [
  { biome: 'jungle', polygon: [[0, 0], [splitX, 0], [splitX, HEIGHT], [0, HEIGHT]] },
  { biome: 'grassland', polygon: [[splitX, 0], [WIDTH, 0], [WIDTH, HEIGHT], [splitX, HEIGHT]] },
];

const t0 = Date.now();
const map = generateMap({
  width: WIDTH, height: HEIGHT, seed: SEED,
  regions,
  lakes: [],                       // 用户没画湖 → 默认不出现
  colors,
  options: { colorThreshold: 60, patchCount: [4, 7], clusterSize: [3, 7] },
});
const ms = Date.now() - t0;
const exported = exportMap(map, { id: 'fairy_village' });
const outPath = path.join(gameDir, 'data', 'maps', 'fairy_village.json');
fs.mkdirSync(path.dirname(outPath), { recursive: true });
fs.writeFileSync(outPath, JSON.stringify(exported), 'utf8');

// 统计
let jungleCells = 0, grasslandCells = 0;
const counts = {};
for (let i = 0; i < map.label.cells.length; i++) {
  const biome = map.regionBiomes[map.label.cells[i]];
  if (biome === 'jungle') jungleCells++;
  else if (biome === 'grassland') grasslandCells++;
  const name = map.terrainNames[i];
  if (name) counts[name] = (counts[name] || 0) + 1;
}
let water = 0;
for (const v of map.water.ring.cells) if (v >= 0) water++;

console.log('妖精村底图 ' + WIDTH + '×' + HEIGHT + '（左 1/4 丛林 / 右 3/4 草原），耗时 ' + ms + 'ms');
console.log('丛林 ' + jungleCells + ' 格（' + (jungleCells / (WIDTH * HEIGHT) * 100).toFixed(1) + '%）· 草原 ' + grasslandCells + ' 格（' + (grasslandCells / (WIDTH * HEIGHT) * 100).toFixed(1) + '%）');
console.log('地形贴图：' + Object.entries(counts).map(([k, v]) => k + ' ' + v).join('，'));
console.log('草 ' + map.grass.cells.size + ' · 树 ' + map.trees.cells.size + ' · 碎石 ' + map.debris.cells.size + ' · 水域 ' + water);
console.log('区域色差：' + map.layerStats.map((s) => s.biome + ' ' + (s.ratio * 100).toFixed(1) + '%').join(' / '));
console.log('导出：' + outPath + '（' + (Buffer.byteLength(JSON.stringify(exported)) / 1024).toFixed(1) + 'KB）');
