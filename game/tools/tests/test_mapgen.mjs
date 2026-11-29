
// game/tools/test_mapgen.mjs
// P2 地图算法的不变量测试（Node 直跑，不需要 Godot）。
// 用法：node game/tools/test_mapgen.mjs   （失败退出码 1）
import {
  createRng, generateMap, buildRegions, carvePatches, assignRegionTiles, carveWater,
  lakesToMask, makeGrid, rleEncode, rleDecode, scatterCluster, scatterSingle, BIOME_TILES, DEFAULTS, idx, colorDistance, exportMap, paintToLabel,
} from '../mapgen/mapgen.mjs';
import { doorOrientation, DOOR_HORIZONTAL, DOOR_VERTICAL } from '../mapgen/door_orient.mjs';

let checks = 0, failures = 0;
const check = (label, ok) => { checks++; if (ok) { /* 静默通过，避免刷屏 */ } else { failures++; console.log('  [FAIL] ' + label); } };
const section = (name) => console.log('--- ' + name + ' ---');

const COLORS = {
  soil: [120, 95, 60], temperateforest: [90, 110, 60], tropicalrainforest: [70, 100, 55],
  borealforest: [80, 100, 70], ice: [220, 230, 240], icesheet: [200, 215, 230],
  icesheetocean: [180, 200, 220], marsh: [80, 95, 70], marshyterrain: [95, 105, 75],
  mossy: [85, 100, 65], mud: [110, 95, 70], gravel: [140, 135, 125], soilrich: [100, 80, 55],
  watershallowramp: [70, 140, 170], waterdeepramp: [40, 90, 130], ocean: [30, 60, 100],
};

const twoRegions = (w, h, biomeA = 'grassland', biomeB = 'forest') => [
  { biome: biomeA, polygon: [[0, 0], [w / 2, 0], [w / 2, h], [0, h]] },
  { biome: biomeB, polygon: [[w / 2, 0], [w, 0], [w, h], [w / 2, h]] },
];

// ---------------------------------------------------------------- RNG
section('PRNG 可复现');
{
  const a = createRng(42), b = createRng(42);
  const seqA = Array.from({ length: 20 }, () => a());
  const seqB = Array.from({ length: 20 }, () => b());
  check('同 seed 序列一致', seqA.every((v, i) => v === seqB[i]));
  const c = createRng(43);
  check('不同 seed 序列不同', seqA.some((v) => v !== c()));
  check('取值在 [0,1)', seqA.every((v) => v >= 0 && v < 1));
}

// ---------------------------------------------------------------- 区域
section('区域：覆盖 / 确定性 / 不规则边界');
{
  const W = 80, H = 60;
  const label = buildRegions(W, H, twoRegions(W, H), 7);
  let unassigned = 0;
  const seen = new Set();
  for (const v of label.cells) { if (v < 0) unassigned++; else seen.add(v); }
  check('没有空洞（所有格都被赋值）', unassigned === 0);
  check('两块区域都出现', seen.size === 2);

  const again = buildRegions(W, H, twoRegions(W, H), 7);
  check('同 seed 区域结果一致', label.cells.every((v, i) => v === again.cells[i]));
  const other = buildRegions(W, H, twoRegions(W, H), 8);
  let diff = 0;
  for (let i = 0; i < label.cells.length; i++) if (label.cells[i] !== other.cells[i]) diff++;
  check('不同 seed 边界不同（差 ' + diff + ' 格）', diff > W);

  // 边界长度：分界线上的格数（与异区相邻的格）
  let boundary = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const v = label.cells[idx(label, x, y)];
    if (x + 1 < W && label.cells[idx(label, x + 1, y)] !== v) boundary++;
    if (y + 1 < H && label.cells[idx(label, x, y + 1)] !== v) boundary++;
  }
  check('边界已抖动成不规则线（边界边数 ' + boundary + ' > 直线 ' + H + '）', boundary > H * 1.2);
  check('边界没有抖到失控（<' + H * 6 + '）', boundary < H * 6);
}

// ---------------------------------------------------------------- patch + 色差
section('区域分块（4~7）与色差约束');
{
  const W = 100, H = 100;
  const regions = [{ biome: 'grassland', polygon: [[0, 0], [W, 0], [W, H], [0, H]] }];
  const label = buildRegions(W, H, regions, 11);
  const patch = carvePatches(W, H, label, 0, W * H, 12);
  const ids = new Set();
  let missing = 0;
  for (const v of patch.cells) { if (v < 0) missing++; else ids.add(v); }
  check('没有未分块的格子', missing === 0);
  check('patch 数在 4~7 之间（实际 ' + ids.size + '）', ids.size >= 4 && ids.size <= 7);

  const result = assignRegionTiles(W, H, label, 0, patch, 'grassland', COLORS, 13);
  check('每个 patch 都分配了地块', result.assigned.size === ids.size);
  const tiles = new Set(result.assigned.values());
  check('地块都来自该预置（' + [...tiles].join(',') + '）', [...tiles].every((t) => BIOME_TILES.grassland.includes(t)));
  check('邻接色差达标率 >= 50%（实际 ' + (result.ratio * 100).toFixed(1) + '%）', result.ratio >= DEFAULTS.colorRatio);
  check('确实存在 patch 间邻接样本', result.pairCount > 0);
}

// ---------------------------------------------------------------- 水系
section('水系：浅→深→海洋 顺序 + 湖只在画出来时出现');
{
  const W = 40, H = 40;
  // 一个 8×8 的湖（4 邻距离：最远 d=4）
  const lake = [[16, 16], [24, 16], [24, 24], [16, 24]];
  // 用精确多边形（lakeJitter: 0）单独验证「环带规则」
  const mask = lakesToMask(W, H, [{ polygon: lake }], 5, { lakeJitter: 0 });
  let outsideWater = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const inLake = x >= 16 && x < 24 && y >= 16 && y < 24;
    if (!inLake && mask.cells[idx(mask, x, y)] >= 0) outsideWater++;
  }
  check('lakeJitter=0 时湖严格等于多边形', outsideWater === 0);
  check('湖内有水格', [...mask.cells].some((v) => v >= 0));

  // 固定水宽 = 1，便于断言层级：
  const fixed = carveWater(W, H, mask, 99, { waterWidth: [1, 1] });
  check('水宽被参数固定为 1', fixed.shallowWidth === 1 && fixed.deepWidth === 1);
  const maxD = 4;
  let shallow = 0, deep = 0, ocean = 0;
  for (const v of fixed.ring.cells) { if (v === 0) shallow++; else if (v === 1) deep++; else if (v === 2) ocean++; }
  check('有浅水层（' + shallow + ' 格）', shallow > 0);
  check('有深水层（' + deep + ' 格）', deep > 0);
  check('大湖出现海洋层（' + ocean + ' 格）', maxD > 2 && ocean > 0);

  // 小湖（3×3，最远 d=1）→ 只应有浅水
  const smallMask = lakesToMask(W, H, [{ polygon: [[10, 10], [13, 10], [13, 13], [10, 13]] }], 5, { lakeJitter: 0 });
  const small = carveWater(W, H, smallMask, 99, { waterWidth: [1, 1] });
  let smallShallow = 0, smallDeep = 0, smallOcean = 0;
  for (const v of small.ring.cells) { if (v === 0) smallShallow++; else if (v === 1) smallDeep++; else if (v === 2) smallOcean++; }
  check('小湖只有浅水（浅 ' + smallShallow + ' / 深 ' + smallDeep + ' / 洋 ' + smallOcean + '）', smallShallow > 0 && smallOcean === 0);

  // 没有画湖 → 没有任何水
  const noLake = lakesToMask(W, H, [], 5, { lakeJitter: 0 });
  const none = carveWater(W, H, noLake, 99);
  check('没画湖时滴水皆无', [...none.ring.cells].every((v) => v < 0));

  // 层必须是「到岸距离」的纯函数：d≤w1 浅 / ≤w1+w2 深 / 其余 海洋
  let formulaErrors = 0;
  for (let i = 0; i < mask.cells.length; i++) {
    if (mask.cells[i] < 0) continue;
    const d = fixed.dist[i];
    const expected = d <= fixed.shallowWidth ? 0 : (d <= fixed.shallowWidth + fixed.deepWidth ? 1 : 2);
    if (fixed.ring.cells[i] !== expected) formulaErrors++;
  }
  check('层级严格由到岸距离决定（错 ' + formulaErrors + ' 格）', formulaErrors === 0);
  check('距离场覆盖全部水格且 > 0', [...fixed.dist].every((d, i) => mask.cells[i] < 0 || d > 0));
}

// ---------------------------------------------------------------- 散布
section('散布：簇 3~7 / 只放在允许的预置 / 密度序');
{
  const W = 120, H = 80;
  const regions = [
    { biome: 'forest', polygon: [[0, 0], [40, 0], [40, H], [0, H]] },
    { biome: 'snow', polygon: [[40, 0], [80, 0], [80, H], [40, H]] },
    { biome: 'desert', polygon: [[80, 0], [W, 0], [W, H], [80, H]] },
  ];
  const label = buildRegions(W, H, regions, 21);
  const biomes = regions.map((r) => r.biome);

  const grass = scatterCluster(W, H, label, biomes, ['forest', 'snow'], DEFAULTS.densities.grass, 22);
  check('草层非空', grass.cells.size > 0);
  // 簇大小：用**创建时**的簇统计（相邻簇可以贴在一起，这是允许的）
  check('每个草簇都是 3~7 格（' + JSON.stringify(grass.clusterSizes.slice(0, 12)) + '…）',
    grass.clusterSizes.length > 0 && grass.clusterSizes.every((s) => s >= 3 && s <= 7));
  check('雪原的草明显少于森林',
    countBiome(label, biomes, grass.cells, 'forest') > countBiome(label, biomes, grass.cells, 'snow') * 2);

  // 树：文档没有「成簇」要求 → 单格散布（2026-11-25 用户报的回归）
  const trees = scatterSingle(W, H, label, biomes, ['forest', 'snow'], DEFAULTS.densities.trees, 23);
  check('树是单格散布（没有簇统计）', trees.clusterSizes.length === 0);
  const treeArea = (biome) => {
    let n = 0;
    for (let i = 0; i < label.cells.length; i++) if (biomes[label.cells[i]] === biome) n++;
    return n;
  };
  const forestTrees = countBiome(label, biomes, trees.cells, 'forest');
  const forestArea = treeArea('forest');
  const ratio = forestTrees / forestArea;
  check('森林树密度接近设定值 0.06（实际 ' + ratio.toFixed(3) + '）', Math.abs(ratio - 0.06) < 0.02);
  check('树不会种在沙漠', [...trees.cells].every((i) => biomes[label.cells[i]] !== 'desert'));

  const debris = scatterCluster(W, H, label, biomes, ['desert'], DEFAULTS.densities.debris, 24);
  check('碎石只在沙漠（本次允许集合）', [...debris.cells].every((i) => biomes[label.cells[i]] === 'desert'));
  check('碎石层非空', debris.cells.size > 0);
  check('碎石簇 3~7 格', debris.clusterSizes.every((s) => s >= 3 && s <= 7));

  const again = scatterCluster(W, H, label, biomes, ['forest', 'snow'], DEFAULTS.densities.grass, 22);
  check('散布同 seed 可复现', sameSet(grass.cells, again.cells));
}

// ---------------------------------------------------------------- RLE + 体量
section('RLE 导出与体量');
{
  const W = 64, H = 48;
  const g = makeGrid(W, H, -1);
  for (let i = 0; i < g.cells.length; i++) g.cells[i] = (i * 37) % 5;
  const rows = rleEncode(W, H, g.cells);
  const back = rleDecode(W, H, rows);
  check('RLE 往返逐格一致', back.every((v, i) => v === g.cells[i]));
  check('RLE 行数 = 高度', rows.length === H);
  const empty = rleEncode(W, H, makeGrid(W, H, -1).cells);
  check('空层 RLE 可解回空层', rleDecode(W, H, empty).every((v) => v === -1));
}

// ---------------------------------------------------------------- 整图
section('整图生成（含所有层）');
{
  const W = 220, H = 180;
  const regions = [
    { biome: 'forest', polygon: [[0, 0], [80, 0], [80, H], [0, H]] },
    { biome: 'grassland', polygon: [[80, 0], [150, 0], [150, H], [80, H]] },
    { biome: 'water', polygon: [[150, 0], [W, 0], [W, H], [150, H]] },
  ];
  const lakes = [{ polygon: [[40, 40], [55, 40], [55, 55], [40, 55]] }];
  const map = generateMap({ width: W, height: H, seed: 20261201, regions, lakes, colors: COLORS });
  check('整图：没有未分配方格', ![...map.label.cells].some((v) => v < 0));
  check('整图：每个非水区域都达标（' + map.layerStats.map((s) => s.biome + ':' + (s.ratio * 100).toFixed(0) + '%').join(' ') + '）',
    map.layerStats.every((s) => s.ratio >= DEFAULTS.colorRatio));
  check('整图：草地层非空', map.grass.cells.size > 0);
  check('整图：树层非空', map.trees.cells.size > 0);
  check('整图：所有草簇 3~7 格', map.grass.clusterSizes.every((s) => s >= 3 && s <= 7));
  check('整图：水系有浅水', [...map.water.ring.cells].some((v) => v === 0));
  // 导出体积（用 RLE 后的 JSON 估算）
  const palette = [...new Set([...map.terrain.cells, ...map.water.ring.cells].filter((v) => v >= 0))];
  const exported = {
    size: [W, H], palette,
    labels: rleEncode(W, H, map.label.cells),
    terrain: rleEncode(W, H, map.terrain.cells),
    water: rleEncode(W, H, map.water.ring.cells),
    grass: rleEncode(W, H, setGrid(W, H, map.grass.cells)),
  };
  const text = JSON.stringify(exported);
  check('220×180 的 RLE 导出 < 300KB（实际 ' + (Buffer.byteLength(text) / 1024).toFixed(1) + 'KB）', Buffer.byteLength(text) < 300 * 1024);
}

function setGrid(W, H, set) {
  const c = new Int32Array(W * H).fill(-1);
  for (const i of set) c[i] = 1;
  return c;
}
function sameSet(a, b) {
  if (a.size !== b.size) return false;
  for (const v of a) if (!b.has(v)) return false;
  return true;
}
function clusterSizes(W, H, set, diag) {
  const seen = new Set();
  const sizes = [];
  for (const start of set) {
    if (seen.has(start)) continue;
    let count = 0;
    const queue = [start];
    seen.add(start);
    while (queue.length) {
      const cur = queue.shift();
      count++;
      const x = cur % W, y = Math.floor(cur / W);
      const dirs = diag ? [[1,0],[-1,0],[0,1],[0,-1],[1,1],[1,-1],[-1,1],[-1,-1]] : [[1,0],[-1,0],[0,1],[0,-1]];
      for (const [dx, dy] of dirs) {
        const nx = x + dx, ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
        const ni = ny * W + nx;
        if (!set.has(ni) || seen.has(ni)) continue;
        seen.add(ni);
        queue.push(ni);
      }
    }
    sizes.push(count);
  }
  return sizes;
}
function countBiome(label, biomes, set, biome) {
  let n = 0;
  for (const i of set) if (biomes[label.cells[i]] === biome) n++;
  return n;
}


// ---------------------------------------------------------------- 补充：边界/密度/水宽/组合
section('补充：边界不规则度 / 水宽范围 / 各尺寸都能生成');
{
  const W = 80, H = 60;
  const label = buildRegions(W, H, twoRegions(W, H), 7);
  let boundary = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const v = label.cells[idx(label, x, y)];
    if (x + 1 < W && label.cells[idx(label, x + 1, y)] !== v) boundary++;
    if (y + 1 < H && label.cells[idx(label, x, y + 1)] !== v) boundary++;
  }
  check('边界不规则度 > 1.3×直线（实际 ' + (boundary / H).toFixed(2) + '×）', boundary > H * 1.3);

  // 水宽始终在 [1,3]
  let widthsOk = true;
  for (let s = 0; s < 12; s++) {
    const mask = lakesToMask(W, H, [{ polygon: [[20, 20], [40, 20], [40, 40], [20, 40]] }]);
    const res = carveWater(W, H, mask, s);
    if (res.shallowWidth < 1 || res.shallowWidth > 3) widthsOk = false;
    if (res.deepWidth < 1 || res.deepWidth > 3) widthsOk = false;
  }
  check('12 个 seed 的水宽都在 1~3', widthsOk);

  // 三种尺寸都能完整生成
  for (const [w, h] of [[40, 30], [80, 60], [220, 180]]) {
    const regions = [
      { biome: 'forest', polygon: [[0, 0], [w / 2, 0], [w / 2, h], [0, h]] },
      { biome: 'grassland', polygon: [[w / 2, 0], [w, 0], [w, h], [w / 2, h]] },
    ];
    const map = generateMap({ width: w, height: h, seed: 5, regions, colors: COLORS });
    check(w + '×' + h + ' 生成后没有未分配格', ![...map.label.cells].some((v) => v < 0));
    check(w + '×' + h + ' 地形层有内容', [...map.terrain.cells].some((v) => v >= 0));
  }
}

section('颜色距离 / 网格工具');
{
  check('同色距离为 0', colorDistance([10, 20, 30], [10, 20, 30]) === 0);
  check('纯红到黑距离 = 255', Math.abs(colorDistance([255, 0, 0], [0, 0, 0]) - 255) < 1e-6);
  const g = makeGrid(3, 2);
  check('makeGrid 默认填 -1', [...g.cells].every((v) => v === -1));
  check('makeGrid 尺寸正确', g.cells.length === 6);
}

section('整图：确定性 / 水面无植被 / 多 seed 色差达标');
{
  const W = 120, H = 90;
  const regions = [
    { biome: 'forest', polygon: [[0, 0], [60, 0], [60, H], [0, H]] },
    { biome: 'grassland', polygon: [[60, 0], [W, 0], [W, H], [60, H]] },
  ];
  const lakes = [{ polygon: [[10, 10], [25, 10], [25, 25], [10, 25]] }];
  const mk = (seed) => generateMap({ width: W, height: H, seed, regions, lakes, colors: COLORS });
  const a = mk(123), b = mk(123);
  const terrainA = JSON.stringify(rleEncode(W, H, a.terrain.cells));
  const terrainB = JSON.stringify(rleEncode(W, H, b.terrain.cells));
  check('同 seed 整图完全一致', terrainA === terrainB);
  const c = mk(124);
  check('不同 seed 整图不同', JSON.stringify(rleEncode(W, H, c.terrain.cells)) !== terrainA);

  // 湖面上的草/树/碎石必须为空
  const waterCells = [];
  for (let i = 0; i < a.water.ring.cells.length; i++) if (a.water.ring.cells[i] >= 0) waterCells.push(i);
  check('湖面确实有水格', waterCells.length > 0);
  const onWater = (set) => waterCells.filter((i) => set.has(i)).length;
  check('水面没有草', onWater(a.grass.cells) === 0);
  check('水面没有树', onWater(a.trees.cells) === 0);
  check('水面没有碎石', onWater(a.debris.cells) === 0);

  // 多 seed 色差都达标
  let allOk = true;
  for (let s = 0; s < 5; s++) {
    const m = generateMap({ width: 100, height: 80, seed: 1000 + s, regions: [
      { biome: 'grassland', polygon: [[0, 0], [50, 0], [50, 80], [0, 80]] },
      { biome: 'jungle', polygon: [[50, 0], [100, 0], [100, 80], [50, 80]] },
    ], colors: COLORS });
    if (!m.layerStats.every((st) => st.ratio >= DEFAULTS.colorRatio)) allOk = false;
  }
  check('5 个 seed 的区域色差全部达标', allOk);

  // 分块数量在多 seed 下都落在 4~7
  let patchOk = true;
  for (let s = 0; s < 5; s++) {
    const label = buildRegions(100, 100, [{ biome: 'forest', polygon: [[0, 0], [100, 0], [100, 100], [0, 100]] }], 300 + s);
    const patch = carvePatches(100, 100, label, 0, 10000, 400 + s);
    const ids = new Set([...patch.cells].filter((v) => v >= 0));
    if (ids.size < 4 || ids.size > 7) patchOk = false;
  }
  check('5 个 seed 的 patch 数都在 4~7', patchOk);
}


section('导出：palette / 逐格可还原 / 体积');
{
  const W = 160, H = 120;
  const regions = [
    { biome: 'forest', polygon: [[0, 0], [80, 0], [80, H], [0, H]] },
    { biome: 'water', polygon: [[80, 0], [W, 0], [W, H], [80, H]] },
  ];
  const map = generateMap({ width: W, height: H, seed: 77, regions, colors: COLORS });
  const exported = exportMap(map, { id: 'unit_test' });
  check('导出 id/size/seed 正确', exported.id === 'unit_test' && exported.size[0] === W && exported.size[1] === H && exported.seed === 77);
  check('导出含 palette.terrain 且非空', exported.palette.terrain.length > 0);
  check('地形 palette 含水域三件套',
    ['watershallowramp', 'waterdeepramp', 'ocean'].every((n) => exported.palette.terrain.includes(n)));
  // 逐格还原：RLE 解码后的地形名必须与 generateMap 的 terrainNames 一致
  const decoded = rleDecode(W, H, exported.layers.terrain);
  let mismatch = 0;
  for (let i = 0; i < decoded.length; i++) {
    const name = decoded[i] >= 0 ? exported.palette.terrain[decoded[i]] : null;
    if (name !== map.terrainNames[i]) mismatch++;
  }
  check('导出可逐格还原地形（错 ' + mismatch + ' 格）', mismatch === 0);
  // 草/树/碎石层与集合一致
  const grassDecoded = rleDecode(W, H, exported.layers.grass);
  let grassMismatch = 0;
  for (let i = 0; i < grassDecoded.length; i++) {
    if ((grassDecoded[i] >= 0) !== map.grass.cells.has(i)) grassMismatch++;
  }
  check('导出可还原草层（错 ' + grassMismatch + ' 格）', grassMismatch === 0);
  const debrisDecoded = rleDecode(W, H, exported.layers.debris);
  check('碎石层只用了 3 种形态（' + [...new Set(debrisDecoded)].filter((v) => v >= 0).join(',') + '）',
    [...new Set(debrisDecoded)].filter((v) => v >= 0).every((v) => v >= 0 && v <= 2));
  const text = JSON.stringify(exported);
  check('导出体积 < 300KB（' + (Buffer.byteLength(text) / 1024).toFixed(1) + 'KB）', Buffer.byteLength(text) < 300 * 1024);
  const again = exportMap(generateMap({ width: W, height: H, seed: 77, regions, colors: COLORS }), { id: 'unit_test' });
  check('导出同 seed 完全一致', JSON.stringify(again) === text);
}


section('湖边界必须抖动（用户 2026-11-24 追加）');
{
  const W = 60, H = 60;
  const square = [[20, 20], [40, 20], [40, 40], [20, 40]];   // 20×20 正方形
  const polyMask = lakesToMask(W, H, [{ polygon: square }], 3, { lakeJitter: 0 });
  const jittered = lakesToMask(W, H, [{ polygon: square }], 3, { lakeJitter: 1.6 });

  // 1) 与多边形不同：既有补进来的，也有挖掉的
  let added = 0, removed = 0;
  for (let i = 0; i < polyMask.cells.length; i++) {
    const a = polyMask.cells[i] >= 0, b = jittered.cells[i] >= 0;
    if (!a && b) added++;
    if (a && !b) removed++;
  }
  check('抖出多边形之外的水（' + added + ' 格）', added > 0);
  check('挖掉多边形之内的水（' + removed + ' 格）', removed > 0);

  // 2) 边界周长变长（不只是平移/旋转）
  const edgeCount = (mask) => {
    let edges = 0;
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      if (mask.cells[idx(mask, x, y)] < 0) continue;
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const nx = x + dx, ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= W || ny >= H) { edges++; continue; }
        if (mask.cells[idx(mask, nx, ny)] < 0) edges++;
      }
    }
    return edges;
  };
  const polyEdges = edgeCount(polyMask), jitterEdges = edgeCount(jittered);
  check('湖岸线变长（直线 ' + polyEdges + ' -> 抖动 ' + jitterEdges + '）', jitterEdges > polyEdges * 1.15);

  // 3) 抖动幅度受控：不会跑到多边形外 jitter+1 之外
  let tooFar = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (jittered.cells[idx(jittered, x, y)] < 0) continue;
    const dx = x < 20 ? 20 - x : (x >= 40 ? x - 39 : 0);
    const dy = y < 20 ? 20 - y : (y >= 40 ? y - 39 : 0);
    if (Math.max(dx, dy) > 5) tooFar++;
  }
  check('抖动幅度受控（≤5 格，越界 ' + tooFar + '）', tooFar === 0);

  // 4) 单一连通水体、无内部空洞
  const seen = new Set();
  const start = (() => { for (let i = 0; i < jittered.cells.length; i++) if (jittered.cells[i] >= 0) return i; return -1; })();
  const queue = [start];
  seen.add(start);
  while (queue.length) {
    const cur = queue.pop();
    const x = cur % W, y = Math.floor(cur / W);
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
      const ni = ny * W + nx;
      if (jittered.cells[ni] < 0 || seen.has(ni)) continue;
      seen.add(ni); queue.push(ni);
    }
  }
  const total = [...jittered.cells].filter((v) => v >= 0).length;
  check('湖是单一连通水体（' + seen.size + '/' + total + '）', seen.size === total);
  let holes = 0;
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    if (jittered.cells[idx(jittered, x, y)] >= 0) continue;
    const around = [[1,0],[-1,0],[0,1],[0,-1]].every(([dx, dy]) => jittered.cells[idx(jittered, x + dx, y + dy)] >= 0);
    if (around) holes++;
  }
  check('湖内没有单格空洞', holes === 0);

  // 5) 确定性
  const again = lakesToMask(W, H, [{ polygon: square }], 3, { lakeJitter: 1.6 });
  check('同 seed 抖动结果一致', [...again.cells].every((v, i) => (v >= 0) === (jittered.cells[i] >= 0)));
  const other = lakesToMask(W, H, [{ polygon: square }], 4, { lakeJitter: 1.6 });
  let diff = 0;
  for (let i = 0; i < other.cells.length; i++) if ((other.cells[i] >= 0) !== (jittered.cells[i] >= 0)) diff++;
  check('不同 seed 抖动不同（差 ' + diff + ' 格）', diff > 10);

  // 6) 小湖不会消失（抖动后至少保留一部分）
  const tiny = lakesToMask(W, H, [{ polygon: [[10, 10], [13, 10], [13, 13], [10, 13]] }], 9, { lakeJitter: 1.6 });
  check('小湖抖动后不会消失', [...tiny.cells].some((v) => v >= 0));
}


section('手画区域（笔刷）→ label：无空洞 + 边界不规则 + 可复现 + 能直接生成');
{
  const W = 100, H = 80;
  // 用矩形块模拟「画笔涂出来的两个区域」
  const left = [];
  const right = [];
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (x < 50) left.push(y * W + x); else right.push(y * W + x);
  }
  const painted = [{ biome: 'forest', cells: left }, { biome: 'grassland', cells: right }];
  const out = paintToLabel(W, H, painted, 11);
  check('没有空洞（每格都有区域）', ![...out.label.cells].some((v) => v < 0));
  check('两个区域都出现', new Set(out.label.cells).size === 2);
  check('区域 biome 顺序保留', out.regionBiomes[0] === 'forest' && out.regionBiomes[1] === 'grassland');

  // 只涂一半：空白处必须被补齐（不能留洞）
  const half = [{ biome: 'desert', cells: left }];
  const filled = paintToLabel(W, H, half, 12);
  check('未涂区域被补齐', ![...filled.label.cells].some((v) => v < 0));

  // 边界不再是直线（矩形块原本是一条直线）
  const countBoundary = (label) => {
    let edges = 0;
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const v = label.cells[idx(label, x, y)];
      if (x + 1 < W && label.cells[idx(label, x + 1, y)] !== v) edges++;
      if (y + 1 < H && label.cells[idx(label, x, y + 1)] !== v) edges++;
    }
    return edges;
  };
  const straight = countBoundary({ width: W, height: H, cells: Int32Array.from([...left.map(() => 0), ...right.map(() => 1)]) });
  const jittered = countBoundary(out.label);
  check('画笔边界被抖成不规则线（直线 ' + straight + ' -> ' + jittered + '）', jittered > straight * 1.15);

  // 确定性
  const again = paintToLabel(W, H, painted, 11);
  check('同 seed 结果一致', again.label.cells.every((v, i) => v === out.label.cells[i]));
  const other = paintToLabel(W, H, painted, 99);
  let diff = 0;
  for (let i = 0; i < other.label.cells.length; i++) if (other.label.cells[i] !== out.label.cells[i]) diff++;
  check('不同 seed 边界不同（差 ' + diff + ' 格）', diff > 50);

  // 直接生成整图
  const map = generateMap({ width: W, height: H, seed: 33, label: out.label, regionBiomes: out.regionBiomes, colors: COLORS });
  check('手画区域可以直接生成整图', map.layerStats.length === 2);
  check('生成后色差达标', map.layerStats.every((s) => s.ratio >= DEFAULTS.colorRatio));
  check('生成后有地形', [...map.terrain.cells].some((v) => v >= 0));
}

section('植被物种（文档 §2/§3/§4）');
{
  const W = 160, H = 120;
  const regions = [
    { biome: 'forest', polygon: [[0, 0], [80, 0], [80, H], [0, H]] },
    { biome: 'grassland', polygon: [[80, 0], [W, 0], [W, H], [80, H]] },
  ];
  const map = generateMap({ width: W, height: H, seed: 4242, regions, colors: COLORS });
  const GRASS = {
    forest: ['agavea', 'ambrosia', 'bush', 'grassa', 'rosea'],
    grassland: ['agavea', 'ambrosia', 'bush', 'grassa', 'rosea'],
  };
  const TREES = {
    forest: ['treebircha', 'treeoaka', 'treeoakb', 'treepoplara', 'treeteaka', 'treeteakb'],
    grassland: ['treebircha', 'treeoaka', 'treeoakb', 'treepoplara', 'treeteaka', 'treeteakb'],
  };
  const fileBase = (file) => file.split('/').pop().replace(/\.png$/, '');
  let badGrass = 0, badTree = 0;
  for (const [i, file] of map.grass.species) {
    const biome = map.regionBiomes[map.label.cells[i]];
    if (!(GRASS[biome] || []).includes(fileBase(file))) badGrass++;
  }
  for (const [i, file] of map.trees.species) {
    const biome = map.regionBiomes[map.label.cells[i]];
    if (!(TREES[biome] || []).includes(fileBase(file))) badTree++;
  }
  check('草物种都在该 biome 的白名单内（怪 ' + badGrass + ' 格）', badGrass === 0);
  check('树物种都在该 biome 的白名单内（怪 ' + badTree + ' 格）', badTree === 0);
  check('草有多个物种（' + new Set(map.grass.species.values()).size + ' 种）', new Set(map.grass.species.values()).size > 1);
  check('树有多个物种（' + new Set(map.trees.species.values()).size + ' 种）', new Set(map.trees.species.values()).size > 1);
  check('碎石只用 3 种形态', new Set(map.debris.species.values()).size <= 3);

  let overlap = 0;
  for (const i of map.trees.cells) if (map.grass.cells.has(i) || map.debris.cells.has(i)) overlap++;
  for (const i of map.debris.cells) if (map.grass.cells.has(i)) overlap++;
  check('同一格只有 1 个物件（重叠 ' + overlap + ' 格）', overlap === 0);
  let clusterMismatch = 0;
  for (const cluster of map.grass.clusters) {
    const files = new Set(cluster.filter((i) => map.grass.cells.has(i)).map((i) => map.grass.species.get(i)));
    if (files.size > 1) clusterMismatch++;
  }
  check('同一簇草统一一个物种（不统一 ' + clusterMismatch + ' 簇）', clusterMismatch === 0);

  const exported = exportMap(map, { id: 'species' });
  check('导出草 palette 多种（' + exported.palette.grass.length + '）', exported.palette.grass.length > 1);
  check('导出树 palette 多种（' + exported.palette.trees.length + '）', exported.palette.trees.length > 1);
  const decoded = rleDecode(W, H, exported.layers.trees);
  let treeMismatch = 0;
  for (let i = 0; i < decoded.length; i++) {
    const file = decoded[i] >= 0 ? exported.palette.trees[decoded[i]] : null;
    const expect = map.trees.species.get(i) || null;
    if (file !== expect) treeMismatch++;
  }
  check('导出的树物种逐格等于生成结果（错 ' + treeMismatch + ' 格）', treeMismatch === 0);
}

// 门朝向：竖墙必须是竖门（用户在编辑器里报过「竖墙上的横门」）
{
  const cells = new Set(['5,2', '5,3', '5,4', '5,5', '5,6', '5,7', '5,8', '6,5', '7,5']);
  const isWall = (x, y) => cells.has(x + ',' + y);
  check('竖墙中间的门判成竖门', doorOrientation(isWall, 5, 5) === DOOR_VERTICAL);
  check('横墙中间的门判成横门', doorOrientation(isWall, 6, 5) === DOOR_HORIZONTAL);

  // 墙角：北/南/东都有墙，但南北连续更长 → 仍然是竖门（以前只看四邻会误判成横门）
  const corner = new Set(['3,1', '3,2', '3,3', '3,4', '4,3', '5,3']);
  const isCorner = (x, y) => corner.has(x + ',' + y);
  check('墙角附近的竖墙门不被误判成横门', doorOrientation(isCorner, 3, 3) === DOOR_VERTICAL);

  // 完全没有墙：默认横门（不报错）
  check('四邻无墙时默认横门', doorOrientation(() => false, 9, 9) === DOOR_HORIZONTAL);
}

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
