
// game/tools/mapgen_demo10.mjs
// 生成 10 张不同主题的示例地图（导出 JSON + 供预览用）。
// 用法：node game/tools/mapgen_demo10.mjs
import { generateMap, exportMap } from './mapgen.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..');
const colors = JSON.parse(fs.readFileSync(path.join(gameDir, 'data', 'mapgen', 'tile_colors.json'), 'utf8')).colors;
const outDir = path.join(gameDir, 'data', 'mapgen', 'demo10');
fs.mkdirSync(outDir, { recursive: true });

// 把 [0,1] 切成 n 段（竖切）
function vSplit(w, h, fractions) {
  const out = [];
  let x = 0;
  for (const f of fractions) {
    const x2 = Math.round(x + f * w);
    out.push([[x, 0], [x2, 0], [x2, h], [x, h]]);
    x = x2;
  }
  return out;
}
function hSplit(w, h, fractions) {
  const out = [];
  let y = 0;
  for (const f of fractions) {
    const y2 = Math.round(y + f * h);
    out.push([[0, y], [w, y], [w, y2], [0, y2]]);
    y = y2;
  }
  return out;
}
function rect(x0, y0, x1, y1) { return [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]; }

const THEMES = [
  { id: '01_snowfield',    title: '雪原与冰湖',      w: 170, h: 140, seed: 3101, biomes: ['snow', 'snow', 'water'], frac: [0.55, 0.2, 0.25], dir: 'v', lakes: [[0.12, 0.18, 0.30, 0.42]] },
  { id: '02_desert_ruins', title: '沙漠与废墟',      w: 180, h: 150, seed: 3102, biomes: ['desert', 'ruins'], frac: [0.6, 0.4], dir: 'v', lakes: [] },
  { id: '03_grass_forest', title: '草原接森林',      w: 160, h: 160, seed: 3103, biomes: ['grassland', 'forest', 'water'], frac: [0.4, 0.42, 0.18], dir: 'v', lakes: [[0.05, 0.55, 0.22, 0.75]] },
  { id: '04_jungle_water', title: '丛林与河湾',      w: 200, h: 160, seed: 3104, biomes: ['jungle', 'water', 'jungle'], frac: [0.4, 0.28, 0.32], dir: 'v', lakes: [] },
  { id: '05_forest_city',  title: '森林边上的城',    w: 190, h: 150, seed: 3105, biomes: ['forest', 'city'], frac: [0.55, 0.45], dir: 'v', lakes: [] },
  { id: '06_city_indoor',  title: '城内街区',        w: 150, h: 150, seed: 3106, biomes: ['city', 'indoor', 'city'], frac: [0.34, 0.33, 0.33], dir: 'v', lakes: [] },
  { id: '07_ruins_desert', title: '废墟边缘的沙',    w: 180, h: 140, seed: 3107, biomes: ['ruins', 'desert', 'ruins'], frac: [0.3, 0.4, 0.3], dir: 'v', lakes: [] },
  { id: '08_snow_forest',  title: '雪线以下的林',    w: 200, h: 140, seed: 3108, biomes: ['snow', 'forest'], frac: [0.45, 0.55], dir: 'h', lakes: [[0.55, 0.15, 0.85, 0.35]] },
  { id: '09_coast_grass',  title: '草原海岸线',      w: 220, h: 150, seed: 3109, biomes: ['grassland', 'desert', 'water'], frac: [0.5, 0.22, 0.28], dir: 'v', lakes: [] },
  { id: '10_big_lake',     title: '森林大湖',        w: 240, h: 180, seed: 3110, biomes: ['forest', 'jungle', 'water'], frac: [0.45, 0.25, 0.3], dir: 'v', lakes: [[0.10, 0.30, 0.40, 0.72]] },
];

const manifest = [];
for (const theme of THEMES) {
  const { w, h } = theme;
  const polys = theme.dir === 'h' ? hSplit(w, h, theme.frac) : vSplit(w, h, theme.frac);
  const regions = theme.biomes.map((biome, i) => ({ biome, polygon: polys[i] }));
  const lakes = theme.lakes.map(([x0, y0, x1, y1]) => ({
    polygon: rect(Math.round(x0 * w), Math.round(y0 * h), Math.round(x1 * w), Math.round(y1 * h)),
  }));
  const t0 = Date.now();
  const map = generateMap({ width: w, height: h, seed: theme.seed, regions, lakes, colors });
  const exported = exportMap(map, { id: theme.id });
  const text = JSON.stringify(exported);
  fs.writeFileSync(path.join(outDir, theme.id + '.json'), text, 'utf8');
  const ms = Date.now() - t0;
  const palette = exported.palette.terrain;
  const stats = map.layerStats.map((s) => s.biome + ':' + (s.ratio * 100).toFixed(0) + '%').join(' ');
  console.log(theme.id.padEnd(18) + ' ' + (w + '×' + h).padEnd(9) + ' ' + (text.length / 1024).toFixed(1).padStart(6) + 'KB  ' +
    palette.length + ' 种地形  ' + ms + 'ms  ' + stats);
  manifest.push({ id: theme.id, title: theme.title, size: [w, h], seed: theme.seed, biomes: theme.biomes, lakes: theme.lakes.length, palette: palette.length });
}
fs.writeFileSync(path.join(outDir, 'manifest.json'), JSON.stringify(manifest, null, 2), 'utf8');
console.log('');
console.log('共 ' + manifest.length + ' 张 -> ' + outDir);
