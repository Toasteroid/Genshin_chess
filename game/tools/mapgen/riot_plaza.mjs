// game/tools/mapgen/riot_plaza.mjs
// vol6《天国与地狱》关卡生成器 → game/data/maps/winter_palace_plaza.json
// 源文档：doc/关卡说明/天国与地狱/天国与地狱剧本.md（第 16-35 行：作乱规则 / 地图 / UI / 计分；104-159 行：剧本）
//
// 技术目标（用户定）：
//   · 冬宫外广场 75×60：正中间是广场（7 名民兵出生点），周围规整分布大大小小的民宅与横纵街区；
//   · 民宅外墙风格统一（wall_atlas_bricks + door_wallbricks），内饰多样（每栋不同地板色/家具/房间分割）；
//   · 大部分高价值物品在民宅门内，需要开门进入；门 = 关闭的全身掩体，玩家/AI 用 DoorAction 开门；
//   · 高价值物品 A~E 分层摆放：A 最少且在房间最深处；E 最多、成群放在大街/房子门口/外面；
//   · 全部内容确定性生成（固定 seed），产出 JSON 提交进仓库；运行时不随机生成。
//
// 用法：
//   node game/tools/mapgen/riot_plaza.mjs            # 生成并写盘
//   node game/tools/mapgen/riot_plaza.mjs --verify   # 同 seed 必须逐字节复现现有文件
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { rleEncode } from './mapgen.mjs';
import { doorOrientation, DOOR_VERTICAL } from './door_orient.mjs';
import { buildScript } from './riot_story.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const args = process.argv.slice(2);
const argOf = (name, fallback) => {
  const i = args.indexOf(name);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};
const VERIFY = args.includes('--verify');
const OUT = argOf('--out', path.join(gameDir, 'data', 'maps', 'winter_palace_plaza.json'));

const W = 75;
const H = 60;
const SEED = 20270101;
const LEVEL_ID = 'winter_palace_plaza';
const I = (x, y) => y * W + x;
const inb = (x, y) => x >= 0 && y >= 0 && x < W && y < H;

// ---------------------------------------------------------------- 确定性 PRNG
function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6D2B79F5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const rng = mulberry32(SEED);
function shuffle(list) {
  const arr = list.slice();
  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [arr[i], arr[j]] = [arr[j], arr[i]];
  }
  return arr;
}
function pick(arr) { return arr[Math.floor(rng() * arr.length)]; }

// ---------------------------------------------------------------- 数据表
const editorAssets = JSON.parse(fs.readFileSync(path.join(gameDir, 'data', 'mapgen', 'editor_assets.json'), 'utf8'));
const furnTab = editorAssets.tabs.find((t) => t.id === 'furniture') || { items: [] };
const furnById = new Map(furnTab.items.map((it) => [it.id, it]));

const TIERS = {
  A: { hp: 10, score: 13 },
  B: { hp: 7, score: 9 },
  C: { hp: 4, score: 5 },
  D: { hp: 2, score: 3 },
  E: { hp: 1, score: 2 },
};
// 总价值 = 7*13 + 9*9 + 12*5 + 15*3 + 22*2 = 321（通关线 150 的 2.14 倍；A 最少、E 最多）
const QUOTA = { A: 7, B: 9, C: 12, D: 15, E: 22 };
const TOTAL_VALUE = Object.entries(QUOTA).reduce((sum, [tier, n]) => sum + TIERS[tier].score * n, 0);

const PLAYERS = [
  { unit_id: 1, config: 'yevgeniya' },
  { unit_id: 2, config: 'anisya' },
  { unit_id: 3, config: 'maxim' },
  { unit_id: 4, config: 'prasatige' },
  { unit_id: 5, config: 'jeremia' },
  { unit_id: 6, config: 'semion' },
  { unit_id: 7, config: 'visage' },
];
// 广场正中间 7 个出生格（围绕中心 (37,30)；互不重叠）
const SPAWN_CELLS = [[35, 29], [37, 29], [39, 29], [35, 31], [37, 31], [39, 31], [37, 30]];
// 少量敌军干扰（敌方简报：一些线列军/队长，极少指挥官/政委）：全部在广场四周街区街面上
const ENEMIES = [
  { unit_id: 101, config: 'fatui_line_infantry', cell: [22, 18] },
  { unit_id: 102, config: 'fatui_line_infantry', cell: [52, 18] },
  { unit_id: 103, config: 'fatui_line_infantry', cell: [20, 39] },
  { unit_id: 104, config: 'fatui_line_infantry', cell: [54, 39] },
  { unit_id: 105, config: 'fatui_7thguard_captain', cell: [30, 18] },
  { unit_id: 106, config: 'fatui_7thguard_captain', cell: [44, 18] },
  { unit_id: 107, config: 'fatui_7thguard_captain', cell: [30, 40] },
  { unit_id: 108, config: 'fatui_7thguard_captain', cell: [44, 40] },
  { unit_id: 109, config: 'fatui_commander', cell: [37, 18] },
  { unit_id: 110, config: 'fatui_commissar', cell: [37, 40] },
];
const RIOT_SKILLS = ['riot_wild_strike', 'riot_sweep', 'riot_sabotage'];

function unitData(config) {
  return JSON.parse(fs.readFileSync(path.join(gameDir, 'data', 'units', config + '.json'), 'utf8'));
}
function unitInfo(config) {
  const data = unitData(config);
  return { avatar: data.avatar || config, role: data.role || '', rank: data.rank || 'Normal',
    main_weapon: (data.equipment && data.equipment.main) || '' };
}

// ---------------------------------------------------------------- 地图几何骨架
const terrain = new Array(W * H).fill('flagstone');
const wallKind = new Map();     // idx -> 'brick' | 'door'
const doorRot = new Map();      // idx -> 1（竖门；0 缺省）
const props = [];
const propGrid = new Uint8Array(W * H);
const reserved = new Set();     // 出生点 / 敌人 / 高价值物品（家具不得占）
const houseFloor = new Set();   // 室内地板格（含分隔墙开口）
const houses = [];
const targetItems = [];
const occupiedItem = new Set();

// 外圈砖墙
for (let x = 0; x < W; x++) { wallKind.set(I(x, 0), 'brick'); wallKind.set(I(x, H - 1), 'brick'); }
for (let y = 0; y < H; y++) { wallKind.set(I(0, y), 'brick'); wallKind.set(I(W - 1, y), 'brick'); }
// 中央广场（含中央纵街）铺装
for (let y = 21; y <= 37; y++) for (let x = 23; x <= 51; x++) terrain[I(x, y)] = 'pavedtile';
for (const [x, y] of SPAWN_CELLS) reserved.add(I(x, y));
for (const e of ENEMIES) reserved.add(I(e.cell[0], e.cell[1]));

const OUTWARD = { N: [0, -1], S: [0, 1], W: [-1, 0], E: [1, 0] };
const FLOOR_STYLES = [
  ['woodfloor', 'carpet', 'woodfloor'],
  ['tilestone', 'woodfloor', 'carpet'],
  ['genericfloortile', 'carpet', 'woodfloor'],
  ['carpet', 'woodfloor', 'tilestone'],
  ['woodfloor', 'tilestone', 'genericfloortile'],
];
const FLOOR_PALETTE_ORDER = ['pavedtile', 'flagstone', 'woodfloor', 'carpet', 'tilestone', 'genericfloortile'];
const BRICK = (label) => 'res://assets/ui/wall/wall_atlas_bricks/' + label + '.png';
const DOOR_PATH = 'res://assets/ui/wall/door_wallbricks.png';
const labelOfMask = (mask) => 'r' + (3 - (mask >> 2)) + 'c' + (mask & 3);

function addHouse(spec) {
  const { x0, y0, w, h, door, side, index, template } = spec;
  const dx = door.x - x0, dy = door.y - y0;
  const onRing = (dx === 0 || dx === w - 1 || dy === 0 || dy === h - 1) && dx >= 0 && dy >= 0 && dx < w && dy < h;
  if (!onRing) throw new Error('门不在房屋外墙上：house ' + index);
  // 外墙环
  for (let x = x0; x < x0 + w; x++) { wallKind.set(I(x, y0), 'brick'); wallKind.set(I(x, y0 + h - 1), 'brick'); }
  for (let y = y0; y < y0 + h; y++) { wallKind.set(I(x0, y), 'brick'); wallKind.set(I(x0 + w - 1, y), 'brick'); }
  wallKind.set(I(door.x, door.y), 'door');
  const ix0 = x0 + 1, ix1 = x0 + w - 2, iy0 = y0 + 1, iy1 = y0 + h - 2;
  const vertical = side === 'W' || side === 'E';   // 进深沿 x（左右墙开门）
  const D = vertical ? (ix1 - ix0 + 1) : (iy1 - iy0 + 1);
  const crossStart = vertical ? iy0 : ix0;
  const crossEnd = vertical ? iy1 : ix1;
  const roomCount = D >= 7 ? 3 : (D >= 5 ? 2 : 1);
  const roomLens = [];
  if (roomCount === 3) {
    const usable = D - 2;
    const d1 = Math.max(1, Math.floor(usable / 3));
    const d2 = Math.max(1, Math.floor((usable - d1) / 2));
    const d3 = usable - d1 - d2;
    if (d3 < 1) throw new Error('房间分割失败：D=' + D);
    roomLens.push(d1, d2, d3);
  } else if (roomCount === 2) {
    const usable = D - 1;
    const d1 = Math.max(1, Math.floor(usable / 2));
    roomLens.push(d1, usable - d1);
  } else {
    roomLens.push(D);
  }
  const coordAtDepth = (p) => {
    if (side === 'N') return { x: null, y: iy0 + p };
    if (side === 'S') return { x: null, y: iy1 - p };
    if (side === 'W') return { x: ix0 + p, y: null };
    return { x: ix1 - p, y: null };
  };
  const cellAt = (p, cross) => {
    if (vertical) return { x: coordAtDepth(p).x, y: cross };
    return { x: cross, y: coordAtDepth(p).y };
  };
  const rooms = [];
  const openingCells = new Set();
  let p = 0;
  let wallEdges = [];
  for (let r = 0; r < roomCount; r++) {
    const len = roomLens[r];
    const cells = [];
    let minX = W, maxX = -1, minY = H, maxY = -1;
    for (let k = 0; k < len; k++) {
      for (let c = crossStart; c <= crossEnd; c++) {
        const pco = cellAt(p + k, c);
        const idx = I(pco.x, pco.y);
        const n = { x: pco.x, y: pco.y, idx };
        cells.push(n);
        minX = Math.min(minX, pco.x); maxX = Math.max(maxX, pco.x);
        minY = Math.min(minY, pco.y); maxY = Math.max(maxY, pco.y);
      }
    }
    rooms.push({ index: r, cells, bounds: { x0: minX, y0: minY, x1: maxX, y1: maxY } });
    p += len;
    if (r < roomCount - 1) {
      const wallP = p;
      const openingCross = Math.floor((crossStart + crossEnd) / 2);
      for (let c = crossStart; c <= crossEnd; c++) {
        const pco = cellAt(wallP, c);
        const idx = I(pco.x, pco.y);
        if (c === openingCross) openingCells.add(idx);
        else wallKind.set(idx, 'brick');
      }
      wallEdges.push(wallP);
      p += 1;
    }
  }
  if (p !== D) throw new Error('房间深度总和不等于进深：' + p + ' vs ' + D);
  const house = { index, x0, y0, w, h, door, side, template, ix0, ix1, iy0, iy1,
    vertical, D, rooms, openingCells, houseFloor: new Set() };
  for (const room of rooms) for (const n of room.cells) house.houseFloor.add(n.idx);
  for (const idx of openingCells) house.houseFloor.add(idx);
  for (const idx of house.houseFloor) houseFloor.add(idx);
  houses.push(house);
  return house;
}

// 街区：4 列 × 3 行，中间两格合并成广场；块间/四周留 3~6 格街道
const BLOCK_COLS = [[7, 19], [23, 35], [39, 51], [55, 67]];
const BLOCK_ROWS = [[5, 17], [21, 37], [41, 53]];
const TEMPLATES = ['two_vertical', 'two_horizontal', 'four', 'two_vertical', 'two_vertical',
  'two_horizontal', 'four', 'two_vertical', 'two_horizontal', 'four'];
let blockOrder = 0;
for (let r = 0; r < 3; r++) {
  for (let c = 0; c < 4; c++) {
    if (r === 1 && (c === 1 || c === 2)) continue;   // 广场
    const [x0, x1] = BLOCK_COLS[c];
    const [y0, y1] = BLOCK_ROWS[r];
    const bw = x1 - x0 + 1, bh = y1 - y0 + 1;
    const template = TEMPLATES[blockOrder];
    const baseIndex = houses.length;
    if (template === 'two_vertical') {
      const lw = Math.floor((bw - 1) / 2);
      const rw = bw - lw - 1;
      addHouse({ x0, y0, w: lw, h: bh, index: baseIndex, template,
        door: { x: x0 + Math.floor(lw / 2), y: y0 }, side: 'N' });
      addHouse({ x0: x0 + lw + 1, y0, w: rw, h: bh, index: baseIndex + 1, template,
        door: { x: x0 + lw + 1 + Math.floor(rw / 2), y: y0 + bh - 1 }, side: 'S' });
    } else if (template === 'two_horizontal') {
      const th = Math.floor((bh - 1) / 2);
      const btm = bh - th - 1;
      addHouse({ x0, y0, w: bw, h: th, index: baseIndex, template,
        door: { x: x0, y: y0 + Math.floor(th / 2) }, side: 'W' });
      addHouse({ x0, y0: y0 + th + 1, w: bw, h: btm, index: baseIndex + 1, template,
        door: { x: x0 + bw - 1, y: y0 + th + 1 + Math.floor(btm / 2) }, side: 'E' });
    } else {
      const lw = Math.floor((bw - 1) / 2);
      const rw = bw - lw - 1;
      const th = Math.floor((bh - 1) / 2);
      const btm = bh - th - 1;
      const rx = x0 + lw + 1, by = y0 + th + 1;
      addHouse({ x0, y0, w: lw, h: th, index: baseIndex, template,
        door: { x: x0 + Math.floor(lw / 2), y: y0 }, side: 'N' });
      addHouse({ x0: rx, y0, w: rw, h: th, index: baseIndex + 1, template,
        door: { x: rx + rw - 1, y: y0 + Math.floor(th / 2) }, side: 'E' });
      addHouse({ x0, y0: by, w: lw, h: btm, index: baseIndex + 2, template,
        door: { x: x0, y: by + Math.floor(btm / 2) }, side: 'W' });
      addHouse({ x0: rx, y0: by, w: rw, h: btm, index: baseIndex + 3, template,
        door: { x: rx + Math.floor(rw / 2), y: by + btm - 1 }, side: 'S' });
    }
    blockOrder += 1;
  }
}

// 室内地板样式（每栋一种风格；房间不同地板）+ 进深 BFS
for (const house of houses) {
  const style = FLOOR_STYLES[house.index % FLOOR_STYLES.length];
  house.style = style;
  for (const room of house.rooms) {
    const tile = style[Math.min(room.index, style.length - 1)];
    for (const n of room.cells) terrain[n.idx] = tile;
  }
  for (const idx of house.openingCells) terrain[idx] = style[0];
  // BFS from door cell（门当可通行；墙/分隔墙不可通行）
  const depth = new Map();
  const doorIdx = I(house.door.x, house.door.y);
  depth.set(doorIdx, 0);
  const q = [doorIdx];
  let head = 0;
  const interior = house.houseFloor;
  while (head < q.length) {
    const cur = q[head++];
    const cx = cur % W, cy = Math.floor(cur / W);
    const d = depth.get(cur);
    for (const [ddx, ddy] of [[0, -1], [1, 0], [0, 1], [-1, 0]]) {
      const nx = cx + ddx, ny = cy + ddy;
      if (!inb(nx, ny)) continue;
      const ni = I(nx, ny);
      if (!interior.has(ni) || depth.has(ni)) continue;
      depth.set(ni, d + 1);
      q.push(ni);
    }
  }
  house.depthByIdx = depth;
  let maxDepth = 0;
  for (const room of house.rooms) for (const n of room.cells) {
    if (!depth.has(n.idx)) throw new Error('室内格不可从门到达：house ' + house.index + ' ' + n.x + ',' + n.y);
    maxDepth = Math.max(maxDepth, depth.get(n.idx));
  }
  house.maxDepth = maxDepth;
}

// ---------------------------------------------------------------- 高价值物品摆放算法
function placeItem(tier, cell, houseInfo, roomIdx) {
  const [x, y] = Array.isArray(cell) ? cell : [cell.x, cell.y];
  const idx = I(x, y);
  if (occupiedItem.has(idx)) throw new Error('物品格重复：' + x + ',' + y);
  if (wallKind.has(idx)) throw new Error('物品压在墙上：' + x + ',' + y);
  if (reserved.has(idx)) throw new Error('物品压在出生点/敌人上：' + x + ',' + y);
  occupiedItem.add(idx);
  reserved.add(idx);
  const t = TIERS[tier];
  targetItems.push({ cell: [x, y], hp: t.hp, tier, score: t.score });
  props.push({
    item: 'valuable:gift_' + tier, layer: 'furniture', x, y, w: 1, h: 1,
    rotated: 0, kind: 'OPEN', tint: null,
    pieces: [{ file: 'assets/ui/valuables/gift_' + tier + '.png', col: 0, row: 0 }],
  });
  propGrid[idx] = 1;
  return { tier, x, y, house: houseInfo ? houseInfo.index : -1, room: roomIdx };
}

function candidatesFromRooms(house, roomIndexes, filterFn) {
  const out = [];
  for (const room of house.rooms) {
    if (roomIndexes && !roomIndexes.includes(room.index)) continue;
    for (const n of room.cells) {
      if (occupiedItem.has(n.idx)) continue;
      const d = house.depthByIdx.get(n.idx) || 0;
      if (filterFn && !filterFn(n, room, d)) continue;
      out.push({ x: n.x, y: n.y, idx: n.idx, depth: d, room: room.index });
    }
  }
  return out;
}
function deepestFirst(a, b) {
  return (b.depth - a.depth) || (a.y - b.y) || (a.x - b.x);
}
function seededPickTop(list, count) {
  // 按深度降序，取前 count 个中的随机一个（深度优先兼顾确定性变化）
  const sorted = list.slice().sort(deepestFirst);
  const pool = sorted.slice(0, Math.min(count, sorted.length));
  return pick(pool);
}

const bigHouses = houses.filter((h) => h.rooms.length >= 3).sort((a, b) => (b.maxDepth - a.maxDepth) || (a.index - b.index));
if (bigHouses.length < QUOTA.A) throw new Error('三房间大宅数量不足：' + bigHouses.length);

// A：7 个不同大宅的最后一间（最深处房间）里最深格
const aHouses = bigHouses.slice(0, QUOTA.A);
const aHouseSet = new Set(aHouses.map((h) => h.index));
for (const house of aHouses) {
  const lastRoom = house.rooms[house.rooms.length - 1].index;
  const cands = candidatesFromRooms(house, [lastRoom]);
  if (cands.length === 0) throw new Error('A 级无候选格：house ' + house.index);
  const chosen = seededPickTop(cands, 3);
  placeItem('A', chosen, house, lastRoom);
}

// B：其余大宅（优先）的中间/深处房间，每宅 1 件
let bCount = 0;
const bOrder = bigHouses.filter((h) => !aHouseSet.has(h.index)).concat(bigHouses.filter((h) => aHouseSet.has(h.index)));
for (const house of bOrder) {
  if (bCount >= QUOTA.B) break;
  // B 级放在大宅的中间房间（深度低于 A 的里间）；中间房间被占满才回落里间
  let cands = candidatesFromRooms(house, [1]);
  if (cands.length === 0) cands = candidatesFromRooms(house, [2]);
  if (cands.length === 0) continue;
  placeItem('B', seededPickTop(cands, 3), house, cands[0].room);
  bCount++;
}
if (bCount < QUOTA.B) throw new Error('B 级放置不足：' + bCount);

// C：12 栋不同民宅（优先中/后房间），每宅 1 件
let cCount = 0;
const cUsedHouses = new Set();
for (const house of shuffle(houses)) {
  if (cCount >= QUOTA.C) break;
  // C 级在入口/中间房间（比 B 更靠外）；单间小屋取室内较深处
  const roomIdx = house.rooms.length >= 3 ? [0, 1] : [0];
  const cands = candidatesFromRooms(house, roomIdx, (_n, _room, d) => d >= 2);
  if (cands.length === 0) continue;
  placeItem('C', seededPickTop(cands, 2), house, cands[0].room);
  cUsedHouses.add(house.index);
  cCount++;
}
if (cCount < QUOTA.C) throw new Error('C 级放置不足：' + cCount);

// D：15 栋不同民宅的入口房间（离门近：depth 1~4）
let dCount = 0;
const dOrder = shuffle(houses).sort((a, b) => (Number(cUsedHouses.has(a.index)) - Number(cUsedHouses.has(b.index))));
const dUsedHouses = new Set();
for (const house of dOrder) {
  if (dCount >= QUOTA.D) break;
  if (dUsedHouses.has(house.index)) continue;
  const roomIdx = house.rooms.length >= 3 ? [0] : [0];
  const cands = candidatesFromRooms(house, roomIdx, (_n, _room, d) => d >= 1 && d <= 4);
  if (cands.length === 0) continue;
  const sorted = cands.slice().sort((a, b) => (a.depth - b.depth) || (a.y - b.y) || (a.x - b.x));
  const pool = sorted.slice(0, Math.min(2, sorted.length));
  placeItem('D', pick(pool), house, 0);
  dUsedHouses.add(house.index);
  dCount++;
}
if (dCount < QUOTA.D) throw new Error('D 级放置不足：' + dCount);

// E：22 件，成簇放在大街 / 房门口 / 外面（不进民宅）
function isOutsideOpen(x, y) {
  if (!inb(x, y)) return false;
  const idx = I(x, y);
  if (wallKind.has(idx)) return false;      // 墙 / 门
  if (houseFloor.has(idx)) return false;    // 民宅室内
  if (propGrid[idx] || reserved.has(idx)) return false;
  return true;
}
const eCells = [];
function addE(cell) {
  const [x, y] = cell;
  if (!isOutsideOpen(x, y)) return false;
  placeItem('E', { x, y }, null, -1);
  eCells.push([x, y]);
  return true;
}
function clusterAt(seed, size) {
  if (!isOutsideOpen(seed[0], seed[1])) return 0;
  let added = 0;
  if (addE(seed)) added++;
  const frontier = [];
  const pushNeighbors = (cell) => {
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
      if (dx === 0 && dy === 0) continue;
      const nx = cell[0] + dx, ny = cell[1] + dy;
      if (isOutsideOpen(nx, ny)) frontier.push([nx, ny]);
    }
  };
  pushNeighbors(seed);
  while (added < size && frontier.length > 0) {
    const k = Math.floor(rng() * frontier.length);
    const cell = frontier.splice(k, 1)[0];
    if (!isOutsideOpen(cell[0], cell[1])) continue;
    if (addE(cell)) added++;
    pushNeighbors(cell);
  }
  return added;
}
const doorFronts = [];
for (const house of houses) {
  const [ox, oy] = OUTWARD[house.side];
  const fx = house.door.x + ox, fy = house.door.y + oy;
  if (isOutsideOpen(fx, fy)) doorFronts.push([fx, fy]);
}
const eSeeds = shuffle(doorFronts);
let eTargetSizes = [3, 3, 3, 3, 3, 3, 2, 2];   // 合计 22
for (let i = 0; i < eSeeds.length && eCells.length < QUOTA.E && i < eTargetSizes.length; i++) {
  clusterAt(eSeeds[i], eTargetSizes[i]);
}
// 若某个门口簇被敌人/其它占掉导致不足，沿街面（广场四周）补齐
if (eCells.length < QUOTA.E) {
  const ring = [];
  for (let x = 23; x <= 51; x++) { ring.push([x, 20]); ring.push([x, 38]); }
  for (let y = 21; y <= 37; y++) { ring.push([22, y]); ring.push([52, y]); }
  for (const cell of shuffle(ring)) {
    if (eCells.length >= QUOTA.E) break;
    const nearE = eCells.some(([ex, ey]) => Math.max(Math.abs(ex - cell[0]), Math.abs(ey - cell[1])) <= 1);
    if (!nearE) continue;
    if (isOutsideOpen(cell[0], cell[1])) addE(cell);
  }
}
if (eCells.length < QUOTA.E) {
  const all = [];
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) if (isOutsideOpen(x, y)) all.push([x, y]);
  for (const cell of shuffle(all)) {
    if (eCells.length >= QUOTA.E) break;
    addE(cell);
  }
}
if (eCells.length < QUOTA.E) throw new Error('E 级放置不足：' + eCells.length);

// ---------------------------------------------------------------- 民宅家具（避开高价值物品 / 门 / 墙 / 预留格）
const FURN_SETS = {
  front: ['furniture:armchair_back', 'furniture:armchair_side', 'furniture:tableshort_back',
    'furniture:african_violet', 'furniture:atwood_candles', 'furniture:shelf_back', 'furniture:barrel_a'],
  mid: ['furniture:tableshort_back', 'furniture:diningchair_front', 'furniture:shelf_side',
    'furniture:shelf_back', 'furniture:canister_a', 'furniture:crate_a', 'furniture:aquarium'],
  back: ['furniture:bed_back', 'furniture:bed_side', 'furniture:crate_b', 'furniture:crate_c',
    'furniture:barrel_b', 'furniture:aquarium_basic', 'furniture:flatscreentelevision_front', 'furniture:crate_e'],
};
function addFurniture(itemId, x, y, item) {
  const w = item.w || 1, h = item.h || 1;
  for (let dy = 0; dy < h; dy++) for (let dx = 0; dx < w; dx++) {
    const cx = x + dx, cy = y + dy;
    if (!inb(cx, cy)) return false;
    const idx = I(cx, cy);
    if (wallKind.has(idx) || propGrid[idx] || reserved.has(idx)) return false;
  }
  // 只选与 item 默认 footprint 一致的变体：BattleStyle 的家具 HD 映射按 item 固定方向（如 barrel_b→barrel_b_S 1×2），
  // 旋转成 2×1 会触发 MapView「家具 HD 尺寸不符」。
  const allVariants = Array.isArray(item.variants) ? item.variants : [];
  const sameFp = allVariants.filter((v) => (v.w || item.w || 1) === w && (v.h || item.h || 1) === h);
  const variantPool = sameFp.length > 0 ? sameFp : allVariants;
  const variant = variantPool.length > 0 ? variantPool[Math.floor(rng() * variantPool.length)] : null;
  const pieces = (variant ? variant.pieces : item.pieces).map((p) => ({ file: p.file, col: p.col || 0, row: p.row || 0 }));
  const ww = w;
  const hh = h;
  for (let dy = 0; dy < hh; dy++) for (let dx = 0; dx < ww; dx++) {
    const cx = x + dx, cy = y + dy;
    const idx = I(cx, cy);
    if (!inb(cx, cy) || wallKind.has(idx) || propGrid[idx] || reserved.has(idx)) return false;
  }
  props.push({
    item: itemId, layer: 'furniture', x, y, w: ww, h: hh, rotated: 0,
    kind: item.kind || 'PASSABLE_COVER', tint: null, pieces,
  });
  for (let dy = 0; dy < hh; dy++) for (let dx = 0; dx < ww; dx++) propGrid[I(x + dx, y + dy)] = 1;
  return true;
}
let furnitureCount = 0;
for (const house of houses) {
  const roleByRoom = house.rooms.length >= 3 ? ['front', 'mid', 'back'] : ['front'];
  for (const room of house.rooms) {
    const role = roleByRoom[Math.min(room.index, roleByRoom.length - 1)];
    const set = FURN_SETS[role];
    const b = room.bounds;
    const want = Math.max(1, Math.floor(room.cells.length / 15));
    let placed = 0;
    for (let attempt = 0; attempt < 40 && placed < want; attempt++) {
      const itemId = pick(set);
      const item = furnById.get(itemId);
      if (!item) continue;
      const w = item.w || 1, h = item.h || 1;
      if (w > (b.x1 - b.x0 + 1) || h > (b.y1 - b.y0 + 1)) continue;
      const x = b.x0 + Math.floor(rng() * (b.x1 - b.x0 - w + 2));
      const y = b.y0 + Math.floor(rng() * (b.y1 - b.y0 - h + 2));
      if (addFurniture(itemId, x, y, item)) { placed++; furnitureCount++; }
    }
  }
}

// ---------------------------------------------------------------- 自检：连通 / 数量 / 分层
function passableCell(x, y) {
  if (!inb(x, y)) return false;
  const idx = I(x, y);
  if (!wallKind.has(idx)) return true;
  return wallKind.get(idx) === 'door';   // 关门也算可通行（玩家/AI 用 DoorAction 开门）
}
function flood(start) {
  const seen = new Set([I(start[0], start[1])]);
  const q = [[start[0], start[1]]];
  for (let head = 0; head < q.length; head++) {
    const [cx, cy] = q[head];
    for (const [dx, dy] of [[0, -1], [1, 0], [0, 1], [-1, 0], [1, -1], [1, 1], [-1, 1], [-1, -1]]) {
      const nx = cx + dx, ny = cy + dy;
      if (!passableCell(nx, ny)) continue;
      const ni = I(nx, ny);
      if (seen.has(ni)) continue;
      seen.add(ni);
      q.push([nx, ny]);
    }
  }
  return seen;
}
const reach = flood(SPAWN_CELLS[0]);
const unreachable = [];
for (const [x, y] of SPAWN_CELLS) if (!reach.has(I(x, y))) unreachable.push('spawn@' + x + ',' + y);
for (const e of ENEMIES) if (!reach.has(I(e.cell[0], e.cell[1]))) unreachable.push('enemy@' + e.cell.join(','));
for (const t of targetItems) if (!reach.has(I(t.cell[0], t.cell[1]))) unreachable.push(t.tier + '@' + t.cell.join(','));
for (const house of houses) for (const n of house.houseFloor) if (!reach.has(n)) unreachable.push('floor@' + house.index + ':' + (n % W) + ',' + Math.floor(n / W));
if (unreachable.length) {
  console.error('自检失败（不可达）：', JSON.stringify(unreachable.slice(0, 20)));
  process.exit(1);
}
for (const house of houses) {
  const [ox, oy] = OUTWARD[house.side];
  const fx = house.door.x + ox, fy = house.door.y + oy;
  if (!inb(fx, fy) || wallKind.has(I(fx, fy)) || !passableCell(fx, fy)) {
    console.error('自检失败：房门外不是可走格 house=' + house.index + ' door=' + JSON.stringify(house.door) + ' side=' + house.side);
    process.exit(1);
  }
}
const tierCounts = { A: 0, B: 0, C: 0, D: 0, E: 0 };
for (const t of targetItems) tierCounts[t.tier]++;
for (const [tier, n] of Object.entries(QUOTA)) {
  if (tierCounts[tier] !== n) { console.error('自检失败：' + tier + ' 数量 ' + tierCounts[tier] + ' != ' + n); process.exit(1); }
}

// ---------------------------------------------------------------- 墙层：统一砖墙 + 砖门
const wallPathMap = new Map();
for (const [idx, kind] of wallKind.entries()) {
  const x = idx % W, y = Math.floor(idx / W);
  if (kind === 'door') {
    wallPathMap.set(idx, DOOR_PATH);
    const isWall = (nx, ny) => inb(nx, ny) && wallKind.has(I(nx, ny));
    const rot = doorOrientation(isWall, x, y);
    if (rot === DOOR_VERTICAL) doorRot.set(idx, 1);
  } else {
    let mask = 0;
    const con = (nx, ny, bit) => { if (inb(nx, ny) && wallKind.has(I(nx, ny))) mask |= bit; };
    con(x, y - 1, 1); con(x + 1, y, 2); con(x, y + 1, 4); con(x - 1, y, 8);
    wallPathMap.set(idx, BRICK(labelOfMask(mask)));
  }
}

// ---------------------------------------------------------------- 组装单文件关卡
const usedTerrain = FLOOR_PALETTE_ORDER.filter((name) => terrain.includes(name));
const terrainIndex = new Map(usedTerrain.map((name, i) => [name, i]));
const terrainCells = new Int32Array(W * H);
for (let i = 0; i < terrainCells.length; i++) terrainCells[i] = terrainIndex.get(terrain[i]);
const usedWalls = Array.from(new Set(wallPathMap.values())).sort();
const wallIndex = new Map(usedWalls.map((p, i) => [p, i]));
const wallCells = new Int32Array(W * H).fill(-1);
for (const [idx, p] of wallPathMap.entries()) wallCells[idx] = wallIndex.get(p);

const playerEntries = PLAYERS.map((p, i) => ({
  unit_id: p.unit_id, ...unitInfo(p.config), side: 'PLAYER', faction: 'ally',
  config: p.config, cell: SPAWN_CELLS[i],
}));
const enemyEntries = ENEMIES.map((e) => ({
  unit_id: e.unit_id, ...unitInfo(e.config), side: 'ENEMY', faction: 'enemy',
  config: e.config, cell: e.cell,
}));
const restrictions = {};
for (const p of PLAYERS) restrictions[p.config] = { skills: { only: RIOT_SKILLS.slice() } };

const out = {
  volume: 'vol6',
  id: LEVEL_ID,
  version: 1,
  schema_version: 2,
  level_id: LEVEL_ID,
  title: '天国与地狱',
  size: [W, H],
  grid_size: [W, H],
  seed: SEED,
  palette: { terrain: usedTerrain, walls: usedWalls },
  layers: {
    terrain: rleEncode(W, H, terrainCells),
    walls: rleEncode(W, H, wallCells),
  },
  props,
  tints: { walls: {}, terrain: {} },
  door_rotations: Object.fromEntries([...doorRot.entries()].map(([idx, rot]) => [String(idx), rot])),
  clear: { type: 'riot', gate: 'battle_start', rounds: 12, target_score: 150 },
  units: playerEntries.concat(enemyEntries),
  waves: [],
  targets: targetItems,
  difficulty: 'normal',
  player_units_source: 'party',
  required_units: PLAYERS.map((p) => p.config),
  auto_units: [],
  regions: [],
  options: { battle_type: 'riot', unique: true },
  restrictions,
  script: buildScript(),
  _comment: 'vol6 单文件关卡：冬宫外广场 75×60（作乱）。几何/民宅/街区/门/家具/高价值物品/敌人由 tools/mapgen/riot_plaza.mjs 确定性生成（seed=' + SEED + '）；剧本文本来自 doc/关卡说明/天国与地狱/天国与地狱剧本.md；不要手改。',
};
const stats = {
  houses: houses.length,
  big_houses: bigHouses.length,
  rooms: houses.reduce((n, h) => n + h.rooms.length, 0),
  doors: houses.length,
  props: props.length,
  furniture: furnitureCount,
  targets: targetItems.length,
  tier_counts: tierCounts,
  total_value: TOTAL_VALUE,
  walls: [...wallKind.values()].filter((k) => k === 'brick').length,
};
out._stats = stats;

const text = JSON.stringify(out, null, 2) + '\n';
if (VERIFY) {
  if (!fs.existsSync(OUT)) { console.error('verify 失败：文件不存在 ' + OUT); process.exit(1); }
  const existing = fs.readFileSync(OUT, 'utf8');
  if (existing !== text) { console.error('verify 失败：同 seed 生成结果与落盘文件不一致'); process.exit(1); }
  console.log('[riot_plaza] verify 通过（同 seed 逐字节复现）：' + path.relative(gameDir, OUT));
  process.exit(0);
}
fs.writeFileSync(OUT, text, 'utf8');
console.log('[riot_plaza] 写出 ' + path.relative(gameDir, OUT) + '：' + JSON.stringify(stats));
function _unused() { return pick; }
