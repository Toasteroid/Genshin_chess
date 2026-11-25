
// game/tools/mapgen_cli.mjs
// 用法：node game/tools/mapgen_cli.mjs [--width 220] [--height 180] [--seed 20261201]
//          [--out ../data/mapgen/sample_map.json] [--lake]
// 产出一张示例地图 JSON（palette + RLE），并打印体积与各层统计。
import { generateMap, exportMap } from './mapgen.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const args = process.argv.slice(2);
const argOf = (name, fallback) => {
  const i = args.indexOf('--' + name);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};
const width = Number(argOf('width', 220));
const height = Number(argOf('height', 180));
const seed = Number(argOf('seed', 20261201));
const withLake = args.includes('--lake');
const out = argOf('out', path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'data', 'mapgen', 'sample_map.json'));

// 色表：与 data/mapgen/tile_colors.json 同格式（简化取用其中的几项）
const COLORS = JSON.parse(fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'data', 'mapgen', 'tile_colors.json'), 'utf8')).colors;

const regions = [
  { biome: 'forest', polygon: [[0, 0], [Math.floor(width * 0.4), 0], [Math.floor(width * 0.4), height], [0, height]] },
  { biome: 'grassland', polygon: [[Math.floor(width * 0.4), 0], [Math.floor(width * 0.72), 0], [Math.floor(width * 0.72), height], [Math.floor(width * 0.4), height]] },
  { biome: 'water', polygon: [[Math.floor(width * 0.72), 0], [width, 0], [width, height], [Math.floor(width * 0.72), height]] },
];
const lakes = withLake ? [{ polygon: [[Math.floor(width * 0.1), Math.floor(height * 0.2)], [Math.floor(width * 0.1) + 26, Math.floor(height * 0.2)], [Math.floor(width * 0.1) + 26, Math.floor(height * 0.2) + 20], [Math.floor(width * 0.1), Math.floor(height * 0.2) + 20]] }] : [];

const t0 = Date.now();
const map = generateMap({ width, height, seed, regions, lakes, colors: COLORS });
const t1 = Date.now();
const exported = exportMap(map, { id: 'sample_' + seed });
const t2 = Date.now();
const text = JSON.stringify(exported);
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, text, 'utf8');

console.log('地图 ' + width + '×' + height + ' seed=' + seed + (withLake ? '（含湖）' : ''));
console.log('生成耗时 ' + (t1 - t0) + 'ms，导出耗时 ' + (t2 - t1) + 'ms');
console.log('体积 ' + (Buffer.byteLength(text) / 1024).toFixed(1) + 'KB -> ' + out);
console.log('地形贴图种类 ' + exported.palette.terrain.length + '：' + exported.palette.terrain.join(', '));
console.log('草 ' + map.grass.cells.size + ' 格 / 树 ' + map.trees.cells.size + ' 格 / 碎石 ' + map.debris.cells.size + ' 格');
console.log('区域色差达标率 ' + map.layerStats.map((s) => s.biome + ' ' + (s.ratio * 100).toFixed(1) + '%').join(' | '));
console.log('水层宽度 浅' + map.water.shallowWidth + ' 深' + map.water.deepWidth);
