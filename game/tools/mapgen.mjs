
// game/tools/mapgen.mjs
// 大地图生成算法（唯一实现，Godot 侧只做导入与校验 —— DECISIONS A-59 / 任务清单 C-4）。
// 设计原则：纯函数 + 显式 seed + 无 DOM/无 node 依赖，可直接被编辑器与 Node 测试复用。

// ---------------------------------------------------------------- PRNG（可复现）
export function createRng(seed) {
  let s = seed >>> 0;
  return function rng() {
    s |= 0; s = (s + 0x6D2B79F5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function randInt(rng, min, max) { return min + Math.floor(rng() * (max - min + 1)); }
function pick(rng, arr) { return arr[randInt(rng, 0, arr.length - 1)]; }

// ---------------------------------------------------------------- 预置（用户规格）
export const BIOME_TILES = {
  snow: ["ice", "icesheet", "icesheetocean", "roughhewnrock", "roughstone", "soil"],
  desert: ["aridshrubland", "desert", "extremedesert", "tundra", "soil", "brokenasphalt", "sand"],
  grassland: ["temperateforest", "tropicalrainforest", "borealforest", "soil"],
  jungle: ["marsh", "marshyterrain", "mossy", "mud", "gravel", "soilrich"],
  forest: ["marsh", "marshyterrain", "mossy", "mud", "soil", "temperateforest", "tropicalrainforest", "borealforest", "soilrich"],
  city: ["flagstone", "genericfloortile", "carpet", "concrete", "packeddirt", "pavedtile", "smoothstone", "tilestone"],
  indoor: ["genericfloortile", "carpet", "tilestone", "woodfloor"],
  water: ["watershallowramp", "waterdeepramp", "ocean"],
  ruins: ["woodfloor", "brokenasphalt", "burnedcarpet", "burnedwoodfloor", "gravel"],
};

// Q-5 默认密度（编辑器可覆盖）
export const DEFAULT_DENSITY = {
  grass: { forest: 0.35, jungle: 0.22, grassland: 0.20, snow: 0.04 },
  trees: { forest: 0.18, jungle: 0.10, grassland: 0.10, snow: 0.01 },
  debris: { forest: 0.02, jungle: 0.06, grassland: 0.05, snow: 0.03, desert: 0.15, ruins: 0.18 },
};
export const DEFAULTS = {
  patchCount: [4, 7],
  colorThreshold: 60,      // Q-4：平均 RGB 欧氏距离 ≤ 60 算「不明显」
  colorRatio: 0.5,         // 规格：至少 50% 的邻接满足
  waterWidth: [1, 3],      // 浅/深各 1~3 格
  clusterSize: [3, 7],
  boundaryJitter: 2.5,     // 区域边界抖动幅度（格）
  retries: 8,
  densities: DEFAULT_DENSITY,
};

// ---------------------------------------------------------------- 网格工具
export function makeGrid(width, height, fill = -1) {
  const cells = new Int32Array(width * height).fill(fill);
  return { width, height, cells };
}
const idx = (g, x, y) => y * g.width + x;
const inBounds = (g, x, y) => x >= 0 && y >= 0 && x < g.width && y < g.height;

// 8 邻域（对角需两侧正交都可走，和 AStar ONLY_IF_NO_OBSTACLES 一致）
const DIRS = [[1,0],[-1,0],[0,1],[0,-1],[1,1],[1,-1],[-1,1],[-1,-1]];

// 简易二叉堆（Dijkstra 用）
class Heap {
  constructor() { this.a = []; }
  push(item, prio) {
    this.a.push({ item, prio });
    let i = this.a.length - 1;
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (this.a[p].prio <= this.a[i].prio) break;
      [this.a[p], this.a[i]] = [this.a[i], this.a[p]];
      i = p;
    }
  }
  pop() {
    const a = this.a;
    const top = a[0];
    const last = a.pop();
    if (a.length > 0) {
      a[0] = last;
      let i = 0;
      for (;;) {
        const l = i * 2 + 1, r = l + 1;
        let m = i;
        if (l < a.length && a[l].prio < a[m].prio) m = l;
        if (r < a.length && a[r].prio < a[m].prio) m = r;
        if (m === i) break;
        [a[m], a[i]] = [a[i], a[m]];
        i = m;
      }
    }
    return top;
  }
  get size() { return this.a.length; }
}

// ---------------------------------------------------------------- 1. 区域（手画多边形 → 不规则边界）
function pointInPolygon(px, py, poly) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const xi = poly[i][0], yi = poly[i][1];
    const xj = poly[j][0], yj = poly[j][1];
    const intersect = ((yi > py) !== (yj > py)) && (px < ((xj - xi) * (py - yi)) / (yj - yi) + xi);
    if (intersect) inside = !inside;
  }
  return inside;
}

/**
 * 区域层：region 定义 [{ id, biome, polygon, kind? }]，返回每格所属 region 下标。
 * 1) 多边形光栅化；
 * 2) 未覆盖的格子按「最近区域」补齐（多源 BFS）；
 * 3) 边界抖动：从各区域的**内部种子**（离多边形边界 ≥ 2 格）出发做 Dijkstra，
 *    每步带随机代价 → 边界变成不规则折线，但不会出现空洞/重叠（每个格子只被赋一次）。
 */
export function buildRegions(width, height, regionDefs, seed, opts = {}) {
  const jitter = opts.boundaryJitter ?? DEFAULTS.boundaryJitter;
  const rng = createRng(seed);
  const label = makeGrid(width, height, -1);
  for (let r = 0; r < regionDefs.length; r++) {
    const poly = regionDefs[r].polygon;
    if (!poly || poly.length < 3) continue;
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        if (label.cells[idx(label, x, y)] === -1 && pointInPolygon(x + 0.5, y + 0.5, poly)) {
          label.cells[idx(label, x, y)] = r;
        }
      }
    }
  }
  // 没有多边形时：按区域数垂直均分（供测试/快速预览）
  if (label.cells.every((v) => v === -1)) {
    for (let r = 0; r < regionDefs.length; r++) {
      const x0 = Math.floor((r * width) / regionDefs.length);
      const x1 = Math.floor(((r + 1) * width) / regionDefs.length);
      for (let y = 0; y < height; y++) for (let x = x0; x < x1; x++) label.cells[idx(label, x, y)] = r;
    }
  }
  // 内部种子：离自己区域边界（或无主格）≥2 的格子，再**稀疏采样**成若干"波源"。
  // 为什么不把所有内部格都当种子：那样边界会贴着多边形走，抖不动（实测只差 10 格）。
  // 稀疏波源 + 随机代价 → 边界变成 Voronoi 式不规则折线，且各区域保持连通。
  const interiorByRegion = new Map();
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const r = label.cells[idx(label, x, y)];
      if (r < 0) continue;
      let interior = true;
      for (let dy = -2; dy <= 2 && interior; dy++) {
        for (let dx = -2; dx <= 2 && interior; dx++) {
          const nx = x + dx, ny = y + dy;
          if (!inBounds(label, nx, ny) || label.cells[idx(label, nx, ny)] !== r) interior = false;
        }
      }
      if (interior) {
        if (!interiorByRegion.has(r)) interiorByRegion.set(r, []);
        interiorByRegion.get(r).push([x, y]);
      }
    }
  }
  const seedCells = [];
  for (const [r, cells] of interiorByRegion) {
    if (cells.length === 0) continue;
    const count = Math.max(2, Math.min(cells.length, Math.round(Math.sqrt(cells.length) / 2)));
    for (let s = 0; s < count; s++) {
      const [x, y] = cells[randInt(rng, 0, cells.length - 1)];
      seedCells.push([x, y, r]);
    }
  }
  if (seedCells.length === 0) {
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const r = label.cells[idx(label, x, y)];
      if (r >= 0) seedCells.push([x, y, r]);
    }
  }
  // 多源 Dijkstra（带随机代价）→ 抖动边界
  const out = makeGrid(width, height, -1);
  const dist = new Float64Array(width * height).fill(Infinity);
  const heap = new Heap();
  for (const [x, y, r] of seedCells) {
    const i = idx(out, x, y);
    if (dist[i] === 0) continue;
    dist[i] = 0;
    out.cells[i] = r;
    heap.push([x, y, r], 0);
  }
  while (heap.size > 0) {
    const { item } = heap.pop();
    const [x, y, r] = item;
    const base = dist[idx(out, x, y)];
    for (const [dx, dy] of DIRS) {
      const nx = x + dx, ny = y + dy;
      if (!inBounds(out, nx, ny)) continue;
      const ni = idx(out, nx, ny);
      const cost = 1 + rng() * jitter;
      const nd = base + cost;
      if (nd < dist[ni] - 1e-9) {
        dist[ni] = nd;
        out.cells[ni] = r;
        heap.push([nx, ny, r], nd);
      }
    }
  }
  return out;
}

// ---------------------------------------------------------------- 2. 区域内的 patch（4~7 大块）
export function carvePatches(width, height, label, regionIndex, area, seed, opts = {}) {
  const [minP, maxP] = opts.patchCount ?? DEFAULTS.patchCount;
  const rng = createRng(seed);
  const patch = makeGrid(width, height, -1);
  const cells = [];
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    if (label.cells[idx(label, x, y)] === regionIndex) cells.push([x, y]);
  }
  if (cells.length === 0) return patch;
  let k = randInt(rng, minP, maxP);
  if (area && cells.length < 40) k = 1;
  else if (area && cells.length < 160) k = Math.min(k, 2);
  else if (area && cells.length < 400) k = Math.min(k, 3);
  k = Math.max(1, Math.min(k, cells.length));
  const heap = new Heap();
  const dist = new Float64Array(width * height).fill(Infinity);
  for (let p = 0; p < k; p++) {
    const [x, y] = cells[randInt(rng, 0, cells.length - 1)];
    const i = idx(patch, x, y);
    if (dist[i] === 0) { p--; continue; }
    dist[i] = 0;
    patch.cells[i] = p;
    heap.push([x, y, p], 0);
  }
  while (heap.size > 0) {
    const { item } = heap.pop();
    const [x, y, p] = item;
    const base = dist[idx(patch, x, y)];
    for (const [dx, dy] of DIRS) {
      const nx = x + dx, ny = y + dy;
      if (!inBounds(patch, nx, ny)) continue;
      if (label.cells[idx(label, nx, ny)] !== regionIndex) continue;
      const ni = idx(patch, nx, ny);
      const cost = 1 + rng() * 1.5;
      const nd = base + cost;
      if (nd < dist[ni] - 1e-9) {
        dist[ni] = nd;
        patch.cells[ni] = p;
        heap.push([nx, ny, p], nd);
      }
    }
  }
  return patch;
}

// ---------------------------------------------------------------- 3. 颜色距离与地块分配
export function colorDistance(a, b) {
  const dr = a[0] - b[0], dg = a[1] - b[1], db = a[2] - b[2];
  return Math.sqrt(dr * dr + dg * dg + db * db);
}

function patchStats(width, height, label, regionIndex, patch) {
  const patchOf = new Map();      // cellIndex -> patchId
  const patches = new Map();      // patchId -> { cells: [], tiles: Set }
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = idx(patch, x, y);
    const r = label.cells[i];
    if (r !== regionIndex) continue;
    const p = patch.cells[i];
    if (p < 0) continue;
    patchOf.set(i, p);
    if (!patches.has(p)) patches.set(p, { cells: [], neighbors: new Set() });
    patches.get(p).cells.push(i);
  }
  for (const [i, p] of patchOf) {
    const x = i % width, y = Math.floor(i / width);
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      if (!inBounds(patch, nx, ny)) continue;
      const ni = idx(patch, nx, ny);
      const q = patchOf.get(ni);
      if (q !== undefined && q !== p) patches.get(p).neighbors.add(q);
    }
  }
  return { patchOf, patches };
}

/**
 * 给一个区域的每个 patch 指定一种地块，尽量满足「≥50% 邻接色差 ≤ 阈值」。
 * 贪心：按 patch 规模从大到小，选让“与已分配邻居的总色差”最小的地块。
 */
export function assignRegionTiles(width, height, label, regionIndex, patch, biome, colors, seed, opts = {}) {
  const threshold = opts.colorThreshold ?? DEFAULTS.colorThreshold;
  const needRatio = opts.colorRatio ?? DEFAULTS.colorRatio;
  const rng = createRng(seed);
  const tiles = BIOME_TILES[biome] || ["soil"];
  const { cells: cellOf, patches } = patchStats(width, height, label, regionIndex, patch);
  const order = [...patches.keys()].sort((a, b) => patches.get(b).cells.length - patches.get(a).cells.length);
  const assigned = new Map();
  // 多样性惩罚：只按色差贪心会让所有 patch 选同一个地块（实测森林整张全是 soil）。
  // 加"已用次数"惩罚，让预置里的多种地块都上场；惩罚从大到小回退，直到色差比例达标。
  const penalties = [26, 16, 8, 0];
  let best = null;
  for (const penalty of penalties) {
    assigned.clear();
    const used = new Map();
    for (const p of order) {
      const info = patches.get(p);
      let bestTile = tiles[0], bestScore = Infinity;
      for (const t of tiles) {
        let score = 0;
        for (const q of info.neighbors) {
          if (!assigned.has(q)) continue;
          const other = assigned.get(q);
          score += colorDistance(colors[t] || [128, 128, 128], colors[other] || [128, 128, 128]);
        }
        score += (used.get(t) ?? 0) * penalty;
        score += rng() * 1e-3; // 打散平局
        if (score < bestScore) { bestScore = score; bestTile = t; }
      }
      assigned.set(p, bestTile);
      used.set(bestTile, (used.get(bestTile) ?? 0) + 1);
    }
    const stats = measureAdjacency(width, height, label, regionIndex, patch, assigned, colors, threshold);
    if (best === null || stats.ratio > best.ratio) best = { ...stats, assigned: new Map(assigned) };
    if (stats.ratio >= needRatio) break;
  }
  const finalAssigned = best.assigned;
  const pairCount = best.pairCount, goodPairCount = best.goodPairCount, ratio = best.ratio;
  return { assigned: finalAssigned, tileOfPatch: finalAssigned, pairCount, goodPairCount, ratio };
}

// 统计邻接色差比例（按格对）
function measureAdjacency(width, height, label, regionIndex, patch, assigned, colors, threshold) {
  let pairs = 0, good = 0;
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = idx(patch, x, y);
    if (label.cells[i] !== regionIndex) continue;
    const p = patch.cells[i];
    if (p < 0) continue;
    const tileP = assigned.get(p);
    for (const [dx, dy] of [[1, 0], [0, 1]]) {
      const nx = x + dx, ny = y + dy;
      if (!inBounds(patch, nx, ny)) continue;
      const ni = idx(patch, nx, ny);
      if (label.cells[ni] !== regionIndex) continue;
      const q = patch.cells[ni];
      if (q < 0 || q === p) continue;
      const tileQ = assigned.get(q);
      if (!tileP || !tileQ) continue;
      pairs++;
      if (colorDistance(colors[tileP] || [128, 128, 128], colors[tileQ] || [128, 128, 128]) <= threshold) good++;
    }
  }
  return { pairCount: pairs, goodPairCount: good, ratio: pairs === 0 ? 1 : good / pairs };
}

// ---------------------------------------------------------------- 4. 水系（浅→深→海洋）+ 湖
/**
 * 只处理 water 区域/湖泊：从陆地边界向内按距离分层。
 * 顺序：陆地 → 浅水(w1) → 深水(w2) → 海洋；放不下就停在当前层（Q-6b）。
 */
export function carveWater(width, height, waterMask, seed, opts = {}) {
  const [minW, maxW] = opts.waterWidth ?? DEFAULTS.waterWidth;
  const rng = createRng(seed);
  const w1 = randInt(rng, minW, maxW);
  const w2 = randInt(rng, minW, maxW);
  const out = makeGrid(width, height, -1); // 0 浅 1 深 2 海洋
  // 距离：从「非水格」出发 BFS（4 邻域，水域环带按四邻更稳）
  const dist = new Int32Array(width * height).fill(0);
  const queue = [];
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    if (waterMask.cells[idx(waterMask, x, y)] < 0) { dist[idx(waterMask, x, y)] = 0; queue.push([x, y]); }
  }
  let head = 0;
  while (head < queue.length) {
    const [x, y] = queue[head++];
    const d = dist[idx(waterMask, x, y)];
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      if (!inBounds(waterMask, nx, ny)) continue;
      const ni = idx(waterMask, nx, ny);
      if (waterMask.cells[ni] < 0) continue;
      if (dist[ni] !== 0) continue;
      dist[ni] = d + 1;
      queue.push([nx, ny]);
    }
  }
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = idx(waterMask, x, y);
    if (waterMask.cells[i] < 0) continue;
    const d = dist[i];
    if (d <= w1) out.cells[i] = 0;
    else if (d <= w1 + w2) out.cells[i] = 1;
    else out.cells[i] = 2;
  }
  return { ring: out, dist, shallowWidth: w1, deepWidth: w2 };
}

// 点到线段距离（用于"离湖岸多远"）
function distToPolygonEdge(px, py, poly) {
  let best = Infinity;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const ax = poly[j][0], ay = poly[j][1];
    const bx = poly[i][0], by = poly[i][1];
    const dx = bx - ax, dy = by - ay;
    const len2 = dx * dx + dy * dy;
    let t = len2 === 0 ? 0 : ((px - ax) * dx + (py - ay) * dy) / len2;
    t = Math.max(0, Math.min(1, t));
    const cx = ax + t * dx, cy = ay + t * dy;
    best = Math.min(best, Math.hypot(px - cx, py - cy));
  }
  return best;
}

/**
 * 湖泊列表 → 水 mask。**边界必须抖动**（用户 2026-11-24：现实里的湖不可能是多边形）。
 * 做法：
 *   1) 多边形光栅化（意向形状）；
 *   2) 在边界两侧 jitter 格内按「离岸越近越容易翻转」的种子随机决定归属；
 *   3) 填内部空洞（湖里不能有孤岛坑）；
 *   4) 只保留最大连通水体（去掉抖出来的孤立水洼）。
 * opts.lakeJitter === 0 时退回精确多边形（只给"环带规则"这类单元测试用）。
 */
export function lakesToMask(width, height, lakeDefs, seed = 1, opts = {}) {
  const jitter = opts.lakeJitter ?? 1.6;
  const mask = makeGrid(width, height, -1);
  let lakeIndex = 0;
  for (const lake of lakeDefs || []) {
    const poly = lake.polygon;
    if (!poly || poly.length < 3) continue;
    const rng = createRng(seed + 7000 + lakeIndex * 131);
    lakeIndex++;
    const inside = new Uint8Array(width * height);
    const outsideDist = new Float32Array(width * height).fill(Infinity);
    const insideDist = new Float32Array(width * height).fill(Infinity);
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const cx = x + 0.5, cy = y + 0.5;
      const isIn = pointInPolygon(cx, cy, poly);
      const d = distToPolygonEdge(cx, cy, poly);
      const i = y * width + x;
      if (isIn) { inside[i] = 1; insideDist[i] = d; } else { outsideDist[i] = d; }
    }
    const body = new Uint8Array(width * height);
    // 抖幅随湖的大小自适应：大湖只抖 1.6 格会看起来还是方框（实测 76 格湖仍是方形）。
    let area0 = 0;
    for (let i = 0; i < inside.length; i++) area0 += inside[i];
    const radius = Math.sqrt(area0 / Math.PI);
    const amp = jitter <= 0 ? 0 : jitter + Math.min(3.5, radius / 8);
    // 低频噪声场（4 个随机正弦叠加）：平滑位移岸线，不会产生空洞，也不会抖到离谱
    // 波长与湖的尺寸挂钩：小湖要在湖宽内跑 1~2 个周期，大湖才有大尺度的湾
    const baseFreq = (Math.PI * 2) / Math.max(14, radius * 2.4);
    const waves = [];
    for (let k = 0; k < 4; k++) {
      const f1 = baseFreq * (0.55 + rng() * 0.9);
      const f2 = baseFreq * (0.55 + rng() * 0.9);
      waves.push({
        ax: f1 * (rng() < 0.5 ? -1 : 1),
        by: f2 * (rng() < 0.5 ? -1 : 1),
        phase: rng() * Math.PI * 2,
      });
    }
    const fieldAt = (x, y) => {
      let s = 0;
      for (const wv of waves) s += Math.sin(x * wv.ax + y * wv.by + wv.phase);
      return Math.max(-1, Math.min(1, s / 2.0));
    };
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const i = y * width + x;
      if (!inside[i] && outsideDist[i] > jitter + 4) continue;   // 远处不受影响
      if (inside[i] && insideDist[i] > amp + 2) { body[i] = 1; continue; }  // 湖心一定保留
      // 有符号距离 + 平滑噪声位移
      const sd = (inside[i] ? insideDist[i] : -outsideDist[i]) + amp * fieldAt(x + 0.5, y + 0.5);
      body[i] = sd > 0 ? 1 : 0;
    }
    if (jitter > 0) {
      _fillHoles(body, width, height);
      _keepLargestComponent(body, width, height);
    }
    // 抖没了就退回多边形（小湖不至于消失）
    let count = 0;
    for (let i = 0; i < body.length; i++) count += body[i];
    if (count === 0) {
      for (let i = 0; i < body.length; i++) body[i] = inside[i];
    }
    for (let i = 0; i < body.length; i++) if (body[i]) mask.cells[i] = 1;
  }
  return mask;
}

// 填内部空洞：从边界洪水填充非水域，没被填到的就是洞 → 变成水
function _fillHoles(body, width, height) {
  const reach = new Uint8Array(body.length);
  const queue = [];
  for (let x = 0; x < width; x++) { queue.push([x, 0], [x, height - 1]); }
  for (let y = 0; y < height; y++) { queue.push([0, y], [width - 1, y]); }
  while (queue.length) {
    const [x, y] = queue.pop();
    if (x < 0 || y < 0 || x >= width || y >= height) continue;
    const i = y * width + x;
    if (reach[i] || body[i]) continue;
    reach[i] = 1;
    queue.push([x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]);
  }
  for (let i = 0; i < body.length; i++) if (!body[i] && !reach[i]) body[i] = 1;
}

// 只保留最大连通水体
function _keepLargestComponent(body, width, height) {
  const seen = new Uint8Array(body.length);
  let best = -1, bestSize = 0;
  const comps = [];
  for (let start = 0; start < body.length; start++) {
    if (!body[start] || seen[start]) continue;
    const queue = [start];
    seen[start] = 1;
    const cells = [];
    while (queue.length) {
      const cur = queue.pop();
      cells.push(cur);
      const x = cur % width, y = Math.floor(cur / width);
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const nx = x + dx, ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue;
        const ni = ny * width + nx;
        if (body[ni] && !seen[ni]) { seen[ni] = 1; queue.push(ni); }
      }
    }
    comps.push(cells);
    if (cells.length > bestSize) { bestSize = cells.length; best = comps.length - 1; }
  }
  if (best < 0) return;
  for (let c = 0; c < comps.length; c++) {
    if (c === best) continue;
    for (const i of comps[c]) body[i] = 0;
  }
}

// ---------------------------------------------------------------- 5. 散布（草/树/碎石）
/**
 * 簇状散布：只在 allowedBiomes 的地块上、密度 = density[biome]、簇大小 ∈ clusterSize。
 * 返回 Set<cellIndex>。
 */
export function scatterCluster(width, height, label, regionBiomes, allowedBiomes, density, seed, opts = {}) {
  const [minC, maxC] = opts.clusterSize ?? DEFAULTS.clusterSize;
  const rng = createRng(seed);
  const out = new Set();
  const clusterSizes = [];   // 每个**创建出来的**簇的格数（测试用它断言 3~7）
  const allowed = new Set(allowedBiomes);
  const candidates = new Map(); // biome -> cells
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = idx(label, x, y);
    const r = label.cells[i];
    if (r < 0) continue;
    const biome = regionBiomes[r];
    if (!allowed.has(biome)) continue;
    if (!candidates.has(biome)) candidates.set(biome, []);
    candidates.get(biome).push(i);
  }
  for (const [biome, cells] of candidates) {
    const d = density[biome] ?? 0;
    if (d <= 0) continue;
    const targetClusters = Math.max(1, Math.round((cells.length * d) / 5));
    const shuffled = cells.slice();
    for (let i = shuffled.length - 1; i > 0; i--) {
      const j = randInt(rng, 0, i);
      [shuffled[i], shuffled[j]] = [shuffled[j], shuffled[i]];
    }
    let made = 0;
    for (const start of shuffled) {
      if (made >= targetClusters) break;
      if (out.has(start)) continue;
      const size = randInt(rng, minC, maxC);
      const cluster = [];
      const queue = [start];
      out.add(start);
      cluster.push(start);
      while (queue.length > 0 && cluster.length < size) {
        const cur = queue.shift();
        const cx = cur % width, cy = Math.floor(cur / width);
        const dirs = DIRS.slice();
        for (let i = dirs.length - 1; i > 0; i--) {
          const j = randInt(rng, 0, i);
          [dirs[i], dirs[j]] = [dirs[j], dirs[i]];
        }
        for (const [dx, dy] of dirs) {
          const nx = cx + dx, ny = cy + dy;
          if (!inBounds(label, nx, ny)) continue;
          const ni = idx(label, nx, ny);
          if (out.has(ni)) continue;
          const biomeAt = regionBiomes[label.cells[ni]];
          if (!allowed.has(biomeAt)) continue;
          out.add(ni);
          cluster.push(ni);
          queue.push(ni);
          if (cluster.length >= size) break;
        }
      }
      // 规格要求簇大小 3~7：凑不满 minC 的簇直接丢弃（孤立单格不落）
      if (cluster.length < minC) {
        for (const ci of cluster) out.delete(ci);
      } else {
        made++;
        clusterSizes.push(cluster.length);
      }
    }
  }
  return { cells: out, clusterSizes };
}

// ---------------------------------------------------------------- 6. RLE 导出
/** 二维层（每格一个 palette 下标，-1 空）→ RLE。每行 [count, value] 对。 */
export function rleEncode(width, height, cells) {
  const rows = [];
  for (let y = 0; y < height; y++) {
    const row = [];
    let last = null, count = 0;
    for (let x = 0; x < width; x++) {
      const v = cells[y * width + x];
      if (last === null) { last = v; count = 1; continue; }
      if (v === last) { count++; continue; }
      row.push([count, last]);
      last = v; count = 1;
    }
    if (last !== null) row.push([count, last]);
    rows.push(row);
  }
  return rows;
}

export function rleDecode(width, height, rows) {
  const cells = new Int32Array(width * height);
  let i = 0;
  for (let y = 0; y < height; y++) {
    for (const [count, value] of rows[y]) {
      for (let k = 0; k < count; k++) cells[i++] = value;
    }
  }
  return cells;
}

// ---------------------------------------------------------------- 7. 组装一张地图
export function generateMap(spec) {
  const width = spec.width;
  const height = spec.height;
  const seed = spec.seed ?? 1;
  const opts = { ...DEFAULTS, ...(spec.options || {}) };
  const colorTable = spec.colors || {};
  const label = buildRegions(width, height, spec.regions || [], seed + 1, opts);
  const regionBiomes = (spec.regions || []).map((r) => r.biome || "grassland");
  const terrain = makeGrid(width, height, -1);
  const terrainNames = new Array(width * height).fill(null);
  const layerStats = [];
  for (let r = 0; r < regionBiomes.length; r++) {
    const biome = regionBiomes[r];
    if (biome === "water") continue; // 水系单独处理
    let area = 0;
    for (let i = 0; i < label.cells.length; i++) if (label.cells[i] === r) area++;
    if (area === 0) continue;
    const patch = carvePatches(width, height, label, r, area, seed + 100 + r, opts);
    const result = assignRegionTiles(width, height, label, r, patch, biome, colorTable, seed + 200 + r, opts);
    for (let i = 0; i < label.cells.length; i++) {
      if (label.cells[i] !== r) continue;
      const p = patch.cells[i];
      if (p < 0) continue;
      terrain.cells[i] = p;
      terrainNames[i] = result.assigned.get(p) ?? null;
    }
    layerStats.push({ region: r, biome, area, ratio: result.ratio, pairs: result.pairCount, good: result.goodPairCount });
  }
  // 水系：水域预置区域 + 用户画的湖
  const waterRegions = (spec.regions || []).map((r, i) => [r, i]).filter(([r]) => r.biome === "water");
  let waterMask = makeGrid(width, height, -1);
  for (const [r, i] of waterRegions) {
    for (let c = 0; c < label.cells.length; c++) if (label.cells[c] === i) waterMask.cells[c] = 1;
  }
  const lakeMask = lakesToMask(width, height, spec.lakes || [], seed, opts);
  for (let c = 0; c < waterMask.cells.length; c++) if (lakeMask.cells[c] >= 0) waterMask.cells[c] = 1;
  const water = carveWater(width, height, waterMask, seed + 300, opts);
  const waterNames = ["watershallowramp", "waterdeepramp", "ocean"];
  for (let i = 0; i < water.ring.cells.length; i++) {
    if (water.ring.cells[i] >= 0) terrainNames[i] = waterNames[water.ring.cells[i]];
  }
  // 草/树/碎石
  const grass = scatterCluster(width, height, label, regionBiomes, ["jungle", "forest", "grassland", "snow"], opts.densities.grass, seed + 400, opts);
  const trees = scatterCluster(width, height, label, regionBiomes, ["jungle", "forest", "grassland", "snow"], opts.densities.trees, seed + 500, opts);
  const debris = scatterCluster(width, height, label, regionBiomes, ["jungle", "forest", "grassland", "snow", "desert", "ruins"], opts.densities.debris, seed + 600, opts);
  // 草/树/碎石不能长在水里（湖画在哪，哪就没有植被）
  for (const layer of [grass, trees, debris]) {
    for (const i of [...layer.cells]) if (waterMask.cells[i] >= 0) layer.cells.delete(i);
  }
  // 注意：grass/trees/debris 现在是 { cells, clusterSizes }
  return { width, height, seed, label, regionBiomes, terrain, terrainNames, water, grass, trees, debris, layerStats,
    options: { colorThreshold: opts.colorThreshold, colorRatio: opts.colorRatio, waterWidth: opts.waterWidth, clusterSize: opts.clusterSize } };
}

// ---------------------------------------------------------------- 8. 导出为地图 JSON（palette + RLE）
/**
 * 把 generateMap 的结果导出成可被 Godot 导入的地图 JSON（任务清单 §6 的 v1 草案）。
 * 每层独立 palette；每格存 palette 下标（-1 = 空）。RLE 后体积可控。
 */
export function exportMap(map, meta = {}) {
  const { width, height } = map;
  // 非地形层直接存 res:// 路径：渲染端 load() 即可，避免「名字 → 文件」的二次猜测
  const palettes = {
    terrain: [],
    grass: ["res://assets/ui/plant/grass/grassa.png"],
    trees: ["res://assets/ui/plant/treeoak/treeoaka.png"],
    debris: [
      "res://assets/ui/debris/debrisstone_a.png",
      "res://assets/ui/debris/debrisstone_b.png",
      "res://assets/ui/debris/debrisstone_c.png",
    ],
  };
  const terrainIndex = new Map();
  const terrainCells = new Int32Array(width * height).fill(-1);
  for (let i = 0; i < terrainCells.length; i++) {
    const name = map.terrainNames[i];
    if (!name) continue;
    if (!terrainIndex.has(name)) {
      terrainIndex.set(name, palettes.terrain.length);
      palettes.terrain.push(name);
    }
    terrainCells[i] = terrainIndex.get(name);
  }
  const rng = createRng((map.seed ?? 1) + 900);
  const flagGrid = (set) => {
    const g = new Int32Array(width * height).fill(-1);
    for (const i of set) g[i] = 0;
    return g;
  };
  const debrisGrid = new Int32Array(width * height).fill(-1);
  for (const i of map.debris.cells) debrisGrid[i] = randInt(rng, 0, 2);
  const layers = {
    terrain: rleEncode(width, height, terrainCells),
    grass: rleEncode(width, height, flagGrid(map.grass.cells)),
    trees: rleEncode(width, height, flagGrid(map.trees.cells)),
    debris: rleEncode(width, height, debrisGrid),
  };
  return {
    id: meta.id ?? "generated",
    version: 1,
    size: [width, height],
    seed: map.seed,
    palette: palettes,
    layers,
    regions: (map.regionBiomes || []).map((biome, i) => ({ index: i, biome })),
    options: map.options,
  };
}

// 给渲染/导出用的三层索引：把 Set 转成网格
export function setToGrid(width, height, set) {
  const g = makeGrid(width, height, -1);
  for (const i of set) g.cells[i] = 1;
  return g;
}
export { idx, inBounds, DIRS };
