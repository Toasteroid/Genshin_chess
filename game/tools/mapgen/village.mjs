// game/tools/mapgen/village.mjs
// 妖精村「结构层」生成：有机路网 → 中央空地 → 沿弯道成簇的房间 → 不规则村界/农田/池塘 → 植被 → 染色。
//
// 布局口径（用户 2026-11-28 反馈）：
//   · 房间本身横平竖直没问题，但**聚落整体不能是方格城**；道路要弯、房屋要围着路成簇；
//   · 左 1/3 进攻区零结构；右 2/3 村庄；
//   · 墙体贴图是白色的，导出时必须给 walls 层染色（主体木板色 + 少量强调色）。
//
// 迁移自 RimWorld 的部分：房间=最小生成单元（墙围合+门）；房间沿道路分布；房间内有用途家具；
// 空地/集市是聚落的公共中心；围栏是半掩体+可通行（只做视觉边界）。

const WALL_MASKS = { N: 1, E: 2, S: 4, W: 8 };

export function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6D2B79F5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const FREE = 0, WALL = 1, DOOR = 2, FENCE = 3, ROAD = 4, FLOOR = 5, WATER = 6, PLOT = 7;

const MATERIALS = {
  planks: {
    wall: (label) => 'res://assets/ui/wall/wall_atlas_planks/' + label + '.png',
    door: 'res://assets/ui/wall/door_wallplanks.png',
    floor: 'woodfloor',
  },
  bricks: {
    wall: (label) => 'res://assets/ui/wall/wall_atlas_bricks/' + label + '.png',
    door: 'res://assets/ui/wall/door_wallbricks.png',
    floor: 'tilestone',
  },
  smooth: {
    wall: (label) => 'res://assets/ui/wall/wall_atlas_smooth/' + label + '.png',
    door: 'res://assets/ui/wall/door_wallsmooth.png',
    floor: 'flagstone',
  },
};

// 染色（用户 2026-11-28）：主体木板色，辅以少量强调色
const TINTS = {
  planks: ['#b5793f', '#a76c38', '#c08a52', '#9c6234', '#b8863f'],
  bricks: ['#a3826b', '#8f7059', '#b08e74'],
  smooth: ['#7f8b99', '#8d99a6', '#6f7b88'],
  door: { planks: '#8a5a2e', bricks: '#7d6250', smooth: '#5d6874' },
  fence_picket: '#c49a5f',
  fence_solid: '#8a6238',
};

const FENCE_GROUPS = {
  picket: 'res://assets/ui/fence/Picket_Planks/',
  solid: 'res://assets/ui/fence/Solidfence/',
};
const labelOfMask = (mask) => 'r' + (3 - (mask >> 2)) + 'c' + (mask & 3);

export function buildVillage(spec) {
  const W = spec.width, H = spec.height;
  const villageX0 = spec.villageX0 ?? 38;
  const assets = spec.assets;
  const rng = spec.rng ?? mulberry32(spec.seed ?? 1);
  const terrain = spec.terrainNames.slice();
  const struct = new Uint8Array(W * H);
  const family = new Array(W * H).fill(null);
  const propGrid = new Uint8Array(W * H);
  const walls = new Map();
  const tints = new Map();
  const terrainTints = new Map();
  const props = [];
  const doorRot = new Map();
  const errors = [];
  const buildings = [];
  const plots = [];
  const paths = [];
  let skipped = 0;

  const I = (x, y) => y * W + x;
  const inb = (x, y) => x >= 0 && y >= 0 && x < W && y < H;

  // 聚落中心与村界包络（有机椭圆，不是矩形）
  const CX = 77, CY = 45;
  const RX = 33, RY = 35;
  const VX0 = villageX0 + 2, VX1 = 112, VY0 = 10, VY1 = 80;
  const reserve = new Set();   // 出生点等必须保持可站的格子

  function envelopeRadius(angle) {
    return 1 + 0.10 * Math.sin(3 * angle + 0.7) + 0.06 * Math.sin(7 * angle + 2.1) + 0.04 * Math.cos(11 * angle);
  }
  function inEnvelope(x, y) {
    const dx = (x - CX) / RX, dy = (y - CY) / RY;
    const r = Math.sqrt(dx * dx + dy * dy);
    const ang = Math.atan2(dy, dx);
    return r <= envelopeRadius(ang);
  }

  // ---------------- 基础写入 ----------------
  function setTerrain(x, y, name) {
    if (!inb(x, y)) return;
    terrain[I(x, y)] = name;
  }
  function stamp(x, y, tile, width, code) {
    const r = Math.floor(width / 2);
    for (let dy = -r; dy <= r; dy += 1) {
      for (let dx = -r; dx <= r; dx += 1) {
        const cx = x + dx, cy = y + dy;
        if (!inb(cx, cy)) continue;
        const i = I(cx, cy);
        if (struct[i] === WALL || struct[i] === DOOR || struct[i] === FENCE || struct[i] === WATER) continue;
        if (reserve.has(i)) continue;
        struct[i] = code;
        terrain[i] = tile;
      }
    }
  }
  function rectFree(x0, y0, x1, y1) {
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        if (!inb(x, y)) return false;
        if (struct[I(x, y)] !== FREE) return false;
        if (reserve.has(I(x, y))) return false;
      }
    }
    return true;
  }

  // 村内地面：soil 为主 + mossy 斑块（村外保留 mapgen 荒野色）
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (!inEnvelope(x, y)) continue;
      terrain[I(x, y)] = ((x * 7 + y * 13) % 5 === 0) ? 'mossy' : 'soil';
    }
  }

  // ---------------- 1. 有机路网 ----------------
  function carvePath(points, width, tile) {
    for (const [px, py] of points) stamp(px, py, tile, width, ROAD);
    paths.push({ points, width, tile });
  }
  /** 缓弯游走：每步转角很小，越界/靠边时往回拐，保证不跑出村庄。 */
  function wander(x0, y0, angle0, steps, turn, width, tile, pull) {
    const pts = [];
    let x = x0, y = y0, a = angle0, step = 1.0;
    for (let s = 0; s < steps; s += 1) {
      a += (rng() - 0.5) * turn;
      // 靠近包络边缘时向中心拉回（软约束，避免路穿出村界）
      const dx = (x - CX) / RX, dy = (y - CY) / RY;
      const r = Math.sqrt(dx * dx + dy * dy);
      if (r > 0.86) {
        const want = Math.atan2(CY - y, CX - x);
        let diff = want - a;
        while (diff > Math.PI) diff -= Math.PI * 2;
        while (diff < -Math.PI) diff += Math.PI * 2;
        a += diff * (pull ?? 0.22);
      }
      x += Math.cos(a) * step;
      y += Math.sin(a) * step;
      if (x < 1 || y < 1 || x > W - 2 || y > H - 2) break;
      pts.push([Math.round(x), Math.round(y)]);
    }
    carvePath(pts, width, tile);
    return pts;
  }

  // 西侧进村主路：从地图边缘缓弯到中心（左 1/3 只有这条路，没有任何结构）
  const gate = [];
  for (let x = -1; x <= CX; x += 1) {
    const t = Math.max(0, (x + 1) / (CX + 1));
    // 两段正弦，避免一眼看出的直线
    const y = 44 + Math.sin(t * Math.PI * 1.15) * 3.2 + Math.sin(t * Math.PI * 3.1) * 0.9;
    gate.push([x, Math.round(y)]);
  }
  carvePath(gate, 3, 'packeddirt');
  // 村内段换成石板（西侧门外仍是土路）
  for (const [px, py] of gate) {
    if (px < villageX0) continue;
    for (let dy = -1; dy <= 1; dy += 1) for (let dx = -1; dx <= 1; dx += 1) {
      const cx = px + dx, cy = py + dy;
      if (!inb(cx, cy)) continue;
      if (struct[I(cx, cy)] === ROAD) terrain[I(cx, cy)] = 'flagstone';
    }
  }
  // 出生点：西门内侧的主路上（留给关卡数据用）
  for (const [sx, sy] of [[CX - 30, 44], [CX - 27, 44], [CX - 24, 44]]) {
    for (let dy = 0; dy <= 1; dy += 1) for (let dx = -1; dx <= 1; dx += 1) {
      if (!inb(sx + dx, sy + dy)) continue;
      reserve.add(I(sx + dx, sy + dy));
      struct[I(sx + dx, sy + dy)] = ROAD;
      terrain[I(sx + dx, sy + dy)] = 'flagstone';
    }
  }

  // 中心林地空地：不铺装（草地/苔地），只有中间一小圈石板当集市
  for (let y = CY - 8; y <= CY + 8; y += 1) {
    for (let x = CX - 9; x <= CX + 9; x += 1) {
      if (!inb(x, y)) continue;
      const dx = (x - CX) / 8.5, dy = (y - CY) / 7.5;
      const r = Math.sqrt(dx * dx + dy * dy);
      const ang = Math.atan2(dy, dx);
      if (r <= 1 + 0.14 * Math.sin(5 * ang + 1.3)) {
        const i = I(x, y);
        if (struct[i] === FREE) {
          struct[i] = ROAD;                 // 结构占位：房屋/植被不许长进空地
          terrain[i] = ((x + y) % 3 === 0) ? 'mossy' : 'soil';
        }
      }
    }
  }
  for (let y = CY - 3; y <= CY + 3; y += 1) {
    for (let x = CX - 4; x <= CX + 4; x += 1) {
      if (!inb(x, y)) continue;
      const dx = (x - CX) / 4, dy = (y - CY) / 3;
      if (dx * dx + dy * dy <= 1) {
        const i = I(x, y);
        struct[i] = ROAD;
        terrain[i] = 'flagstone';
      }
    }
  }

  placeLandmarkNear(10, 8, 'smooth', ['shrine', 'shrine'], '神殿', 10, 18);
  placeLandmarkNear(11, 8, 'planks', ['tavern', 'tavern', 'storehouse'], '酒馆', 12, 20);
  placeLandmarkNear(9, 7, 'planks', ['storehouse', 'storehouse'], '货栈', 13, 22);
  // 门房：贴西门内侧，在几个候选位里找第一个放得下的（门朝路）
  let gateHouse = null;
  for (const [gx, gy, side] of [[villageX0 + 2, 47, 'E'], [villageX0 + 2, 51, 'N'], [villageX0 + 8, 49, 'W'], [villageX0 + 2, 39, 'S'], [villageX0 + 7, 38, 'S']]) {
    gateHouse = buildBlock(gx, gy, 5, 4, 'planks', side, ['guard']);
    if (gateHouse) break;
  }
  if (!gateHouse) errors.push('地标放不下：门房');

  // 环形路（两圈，半径带噪声）——精灵聚落是「中心空地 + 环 + 放射道」
  function ringPath(radiusBase, width, tile, phase) {
    const pts = [];
    for (let deg = 0; deg < 360; deg += 3) {
      const ang = (deg * Math.PI) / 180;
      const r = radiusBase + Math.sin(ang * 3 + phase) * 2.0 + Math.sin(ang * 7 + phase * 2) * 0.8;
      pts.push([Math.round(CX + Math.cos(ang) * r * 1.05), Math.round(CY + Math.sin(ang) * r * 0.98)]);
    }
    carvePath(pts, width, tile);
  }
  const angleBase = rng() * Math.PI * 2;
  ringPath(16, 3, 'packeddirt', angleBase);
  ringPath(26, 2, 'packeddirt', angleBase + 2.1);
  // 放射主路：从广场穿两圈环
  const radialCount = 4;
  for (let k = 0; k < radialCount; k += 1) {
    const a = angleBase + (k / radialCount) * Math.PI * 2 + (rng() - 0.5) * 0.3;
    const len = 20 + Math.floor(rng() * 10);
    const pts = [];
    for (let t = 9; t <= len; t += 1) {
      const bend = Math.sin(t * 0.18 + k) * 0.9;
      pts.push([Math.round(CX + Math.cos(a) * t + Math.cos(a + Math.PI / 2) * bend),
                Math.round(CY + Math.sin(a) * t * 0.97 + Math.sin(a + Math.PI / 2) * bend)]);
    }
    carvePath(pts, 2, 'flagstone');
  }
  // 环间短巷：把两圈连起来（随机 4 条）
  for (let k = 0; k < 5; k += 1) {
    const a = angleBase + (k / 5) * Math.PI * 2 + 0.55 + (rng() - 0.5) * 0.4;
    const pts = [];
    for (let t = 9; t <= 31; t += 1) {
      const bend = Math.sin(t * 0.22 + k * 1.7) * 1.1;
      pts.push([Math.round(CX + Math.cos(a) * t + Math.cos(a + Math.PI / 2) * bend),
                Math.round(CY + Math.sin(a) * t * 0.97 + Math.sin(a + Math.PI / 2) * bend * 0.5)]);
    }
    carvePath(pts, 2, 'packeddirt');
  }

  // ---------------- 2. 池塘（东北）/ 农田（东南），先占住 ----------------
  function blob(cx, cy, rx, ry, code, tileInner, tileEdge) {
    const angNoise = new Map();
    for (let y = Math.floor(cy - ry - 1); y <= Math.ceil(cy + ry + 1); y += 1) {
      for (let x = Math.floor(cx - rx - 1); x <= Math.ceil(cx + rx + 1); x += 1) {
        if (!inb(x, y)) continue;
        const dx = (x - cx) / rx, dy = (y - cy) / ry;
        const r = Math.sqrt(dx * dx + dy * dy);
        const ang = Math.atan2(dy, dx);
        const key = Math.round(ang * 100);
        if (!angNoise.has(key)) angNoise.set(key, 0.12 * Math.sin(ang * 5 + 0.4) + 0.07 * Math.sin(ang * 9));
        const limit = 1 + angNoise.get(key);
        if (r > limit) continue;
        const i = I(x, y);
        if (struct[i] !== FREE || reserve.has(i)) continue;
        struct[i] = code;
        terrain[i] = r > limit * 0.66 ? tileEdge : tileInner;
      }
    }
  }
  blob(102, 20, 8, 7, WATER, 'waterdeepramp', 'watershallowramp');

  // 农田：两片不规则地块（外圈栅栏稍后加）
  const farmA = { cx: 96, cy: 70, rx: 11, ry: 8 };
  const farmB = { cx: 84, cy: 62, rx: 6, ry: 5 };
  for (const f of [farmA, farmB]) {
    blob(f.cx, f.cy, f.rx, f.ry, PLOT, 'soilrich', 'soil');
    plots.push({ x: Math.floor(f.cx - f.rx), y: Math.floor(f.cy - f.ry), w: f.rx * 2, h: f.ry * 2 });
  }

  // ---------------- 2.5 地标：环绕中央空地找空位（门朝广场） ----------------
  /** 在中心周围由近到远找第一个放得下的矩形；door 朝广场。放不下必须报错。 */
  function placeLandmarkNear(w, h, material, roles, label, minR, maxR) {
    for (let r = minR; r <= maxR; r += 1) {
      for (let k = 0; k < 24; k += 1) {
        const ang = (k / 24) * Math.PI * 2 + r * 0.21;
        const x = Math.round(CX + Math.cos(ang) * r - w / 2);
        const y = Math.round(CY + Math.sin(ang) * r - h / 2);
        if (!inEnvelope(x + w - 1, y + h - 1) || !inEnvelope(x, y)) continue;
        if (!rectFree(x, y, x + w - 1, y + h - 1)) continue;
        const dx = CX - (x + w / 2), dy = CY - (y + h / 2);
        const doorSide = Math.abs(dx) >= Math.abs(dy) ? (dx > 0 ? 'E' : 'W') : (dy > 0 ? 'S' : 'N');
        const b = buildBlock(x, y, w, h, material, doorSide, roles);
        if (b) return b;
      }
    }
    errors.push('地标放不下：' + label);
    return null;
  }

  // ---------------- 3. 房间 / 排屋 ----------------
  function addProp(id, x, y, note) {
    const item = assets.byId.get(id);
    if (!item) { errors.push('家具未登记：' + id); return null; }
    const w = item.w || 1, h = item.h || 1;
    for (let dy = 0; dy < h; dy += 1) {
      for (let dx = 0; dx < w; dx += 1) {
        const cx = x + dx, cy = y + dy;
        if (!inb(cx, cy)) { errors.push('家具越界：' + id); return null; }
        const i = I(cx, cy);
        if (struct[i] === WALL || struct[i] === DOOR || struct[i] === FENCE || struct[i] === WATER) {
          errors.push('家具压在结构上：' + id + ' @(' + cx + ',' + cy + ')'); return null;
        }
        if (propGrid[i]) { errors.push('家具重叠：' + id + ' @(' + cx + ',' + cy + ')'); return null; }
      }
    }
    const variant = Array.isArray(item.variants) && item.variants.length > 0 ? item.variants[0] : null;
    const pieces = (variant ? variant.pieces : item.pieces).map((p) => ({ file: p.file, col: p.col || 0, row: p.row || 0 }));
    const record = {
      item: item.id, layer: 'furniture', x, y,
      w: variant && variant.w ? variant.w : w,
      h: variant && variant.h ? variant.h : h,
      rotated: 0, kind: item.kind || 'PASSABLE_COVER', tint: null, pieces,
    };
    for (let dy = 0; dy < h; dy += 1) for (let dx = 0; dx < w; dx += 1) propGrid[I(x + dx, y + dy)] = 1;
    props.push(record);
    if (note) record.note = note;
    return record;
  }

  function furnishRoom(x0, y0, x1, y1, door, role) {
    if (x1 < x0 || y1 < y0) return;
    const avail = (cx, cy, w, h) => {
      for (let dy = 0; dy < h; dy += 1) for (let dx = 0; dx < w; dx += 1) {
        const px = cx + dx, py = cy + dy;
        if (px < x0 || py < y0 || px > x1 || py > y1) return false;
        if (propGrid[I(px, py)]) return false;
        if (px === door[0] && py === door[1]) return false;
      }
      return true;
    };
    const put = (id, cx, cy) => {
      const item = assets.byId.get(id);
      if (!item) { errors.push('家具未登记：' + id); return false; }
      if (!avail(cx, cy, item.w || 1, item.h || 1)) return false;
      return addProp(id, cx, cy) != null;
    };
    const pick = (list) => list[Math.floor(rng() * list.length)];
    const deco = () => pick(['furniture:atwood_candles', 'furniture:african_violet', 'furniture:water_plant']);

    if (role === 'cottage' || role === 'house') {
      put(role === 'house' ? 'furniture:doublebed_back' : 'furniture:bed_back', x0, y0);
      put('furniture:shelf_side', x1 - 1, y0);
      put('furniture:tableshort_back', x0, y1);
      put('furniture:diningchair_front', Math.min(x0 + 1, x1), y1);
      put(deco(), x1, y0);
    } else if (role === 'kitchen') {
      put('furniture:tablestovefueled_side', x0, y0);
      put('furniture:tablelong_back', Math.max(x0, x1 - 1), y0);
      put('furniture:barrel_b', x0, Math.max(y0, y1 - 1));
      put('furniture:crate_a', Math.min(x0 + 1, x1), y1);
    } else if (role === 'storehouse') {
      put('furniture:shelf_back', x0, y0);
      put('furniture:barrel_a', x1, y0);
      put('furniture:bundle_a', Math.max(x0, x1 - 1), Math.max(y0, y1 - 1));
      put('furniture:crate_c', Math.min(x0 + 1, x1), y1);
    } else if (role === 'tavern') {
      put('furniture:tablelong_side', x0, y0);
      put('furniture:diningchair_back', Math.min(x0 + 1, x1), y1);
      put('furniture:diningchair_side', Math.min(x0 + 3, x1), Math.min(y0 + 1, y1));
      put('furniture:armchair_back', Math.max(x0, x1 - 1), y0);
      put('furniture:barrel_a', x1, y1);
    } else if (role === 'shrine') {
      put('furniture:tablelong_back', (x0 + x1) >> 1, y0);
      put('furniture:atwood_candles', x0, y0);
      put('furniture:atwood_candles', x1, y0);
      put('furniture:house_plant', x0, y1);
      put('furniture:house_plant', x1, y1);
    } else if (role === 'guard') {
      put('furniture:crate_a', x0, y0);
      put('furniture:barrel_a', x1, y0);
      put('furniture:tableshort_back', x0, y1);
    }
  }

  /** 一栋房：外框 + 内部隔墙 + 每间临街门。material 决定墙/门/地板/染色。 */
  function buildBlock(x, y, w, h, material, doorSide, roles) {
    if (!rectFree(x, y, x + w - 1, y + h - 1)) { skipped += 1; return null; }
    if (w < 4 || h < 4) return null;
    const n = Math.max(1, Math.min(roles.length, Math.floor((doorSide === 'N' || doorSide === 'S' ? w : h) / 4)));
    const mat = MATERIALS[material];
    const horizontalDoors = doorSide === 'N' || doorSide === 'S';
    const span = horizontalDoors ? Math.floor(w / n) : Math.floor(h / n);
    const doors = [];
    for (let r = 0; r < n; r += 1) {
      if (horizontalDoors) {
        const roomX = x + r * span;
        doors.push([roomX + (span >> 1), doorSide === 'S' ? y + h - 1 : y]);
      } else {
        const roomY = y + r * span;
        doors.push([doorSide === 'E' ? x + w - 1 : x, roomY + (span >> 1)]);
      }
    }
    const shade = TINTS[material][Math.floor(rng() * TINTS[material].length)];
    for (let dy = 0; dy < h; dy += 1) {
      for (let dx = 0; dx < w; dx += 1) {
        const cx = x + dx, cy = y + dy;
        const i = I(cx, cy);
        const onEdge = dx === 0 || dy === 0 || dx === w - 1 || dy === h - 1;
        if (!onEdge) { struct[i] = FLOOR; terrain[i] = mat.floor; continue; }
        const isDoor = doors.some(([ddx, ddy]) => ddx === cx && ddy === cy);
        if (isDoor) {
          struct[i] = DOOR; family[i] = 'door';
          walls.set(i, mat.door);
          tints.set(i, TINTS.door[material]);
        } else {
          struct[i] = WALL; family[i] = material;
          tints.set(i, shade);
        }
      }
    }
    for (let r = 1; r < n; r += 1) {
      for (let dy = 1; dy < h - 1; dy += 1) {
        for (let dx = 1; dx < w - 1; dx += 1) {
          if (!(horizontalDoors ? dx === r * span : dy === r * span)) continue;
          const i = I(x + dx, y + dy);
          struct[i] = WALL; family[i] = material;
          tints.set(i, shade);
        }
      }
    }
    for (let r = 0; r < n; r += 1) {
      const [dx, dy] = doors[r];
      const has = (nx, ny) => inb(nx, ny) && (struct[I(nx, ny)] === WALL || struct[I(nx, ny)] === DOOR);
      const vertical = (has(dx, dy - 1) || has(dx, dy + 1)) && !(has(dx - 1, dy) || has(dx + 1, dy));
      if (vertical) doorRot.set(I(dx, dy), 1);
      let rx0, rx1, ry0, ry1;
      if (horizontalDoors) {
        rx0 = x + r * span + 1; rx1 = x + r * span + span - 2;
        ry0 = y + 1; ry1 = y + h - 2;
        if (r === 0) rx0 = x + 1;
        if (r === n - 1) rx1 = x + w - 2;
      } else {
        rx0 = x + 1; rx1 = x + w - 2;
        ry0 = y + r * span + 1; ry1 = y + r * span + span - 2;
        if (r === 0) ry0 = y + 1;
        if (r === n - 1) ry1 = y + h - 2;
      }
      furnishRoom(rx0, ry0, rx1, ry1, doors[r], roles[r]);
    }
    const b = { x, y, w, h, material, doorSide, doors, rooms: roles.slice(0, n), tint: shade };
    buildings.push(b);
    return b;
  }

  /** 沿路成簇：在路上取站点，往法线两侧摆房，门朝路。 */
  function buildAlongPath(path, interval, sides, roles, maxRooms) {
    const pts = path.points;
    if (pts.length < 6) return;
    for (let s = 4; s < pts.length - 2; s += interval) {
      const [px, py] = pts[s];
      // 只在村界包络内建房：左 1/3 进攻区、村外野地一律不放结构（守卫会抓）
      if (!inEnvelope(px, py)) continue;
      const [qx, qy] = pts[Math.min(pts.length - 1, s + 2)];
      const a = Math.atan2(qy - py, qx - px);
      for (const side of sides) {
        if (rng() < 0.1) continue;
        const nx = Math.cos(a + Math.PI / 2) * side, ny = Math.sin(a + Math.PI / 2) * side;
        const gap = 2 + Math.floor(rng() * 2);
        const rooms = 1 + Math.floor(rng() * maxRooms);
        const w = Math.max(4 * rooms, 5 + rooms * 3 + Math.floor(rng() * 3));
        const h = 5 + Math.floor(rng() * 4);
        const roleSet = [];
        for (let r = 0; r < rooms; r += 1) roleSet.push(roles[Math.floor(rng() * roles.length)]);
        const material = roleSet.includes('shrine') ? 'smooth' : (roleSet.includes('house') && rng() < 0.35 ? 'bricks' : 'planks');
        // 门朝路：取法线的主轴方向
        let doorSide, bx, by;
        if (Math.abs(nx) >= Math.abs(ny)) {
          doorSide = nx > 0 ? 'W' : 'E';          // 房子在路东 → 门朝西
          bx = doorSide === 'W' ? Math.round(px + gap) : Math.round(px - gap - w + 1);
          by = Math.round(py - h / 2);
        } else {
          doorSide = ny > 0 ? 'N' : 'S';          // 房子在路南 → 门朝北
          by = doorSide === 'N' ? Math.round(py + gap) : Math.round(py - gap - h + 1);
          bx = Math.round(px - w / 2);
        }
        buildBlock(bx, by, w, h, material, doorSide, roleSet);
      }
    }
  }
  const residential = ['cottage', 'house', 'cottage', 'house', 'kitchen', 'storehouse'];
  for (const path of paths) buildAlongPath(path, 4 + Math.floor(rng() * 3), [1, -1], residential, 2);

  // 补空：在包络内的空地再塞小院房（门朝最近的路 ≤3 格）
  function nearestRoadSide(x, y, w, h) {
    for (let d = 1; d <= 3; d += 1) {
      for (const side of ['N', 'S', 'W', 'E']) {
        let ok = false;
        if (side === 'N' || side === 'S') {
          const ry = side === 'N' ? y - d : y + h - 1 + d;
          ok = inb(x, ry) && struct[I(x + (w >> 1), ry)] === ROAD;
        } else {
          const rx = side === 'W' ? x - d : x + w - 1 + d;
          ok = inb(rx, y) && struct[I(rx, y + (h >> 1))] === ROAD;
        }
        if (ok) return side;
      }
    }
    return null;
  }
  let infill = 0;
  for (let y = VY0 + 1; y < VY1 - 4; y += 1) {
    for (let x = VX0; x < VX1 - 4; x += 1) {
      if (infill >= 16) break;
      if (!inEnvelope(x, y) || !inEnvelope(x + 4, y + 4)) continue;
      const w = 5 + Math.floor(rng() * 3);
      const h = 5 + Math.floor(rng() * 2);
      if (!rectFree(x, y, x + w - 1, y + h - 1)) continue;
      const side = nearestRoadSide(x, y, w, h);
      if (!side) continue;
      const b = buildBlock(x, y, w, h, rng() < 0.3 ? 'bricks' : 'planks', side, [rng() < 0.6 ? 'cottage' : 'house']);
      if (b) { infill += 1; x += w + 1; }
    }
  }

  // ---------------- 4. 村界围栏（有机包络）+ 农田栅栏 ----------------
  function fenceCell(x, y, group) {
    if (!inb(x, y)) return;
    const i = I(x, y);
    if (struct[i] !== FREE || reserve.has(i)) return;
    struct[i] = FENCE;
    family[i] = 'fence:' + group;
    tints.set(i, TINTS['fence_' + group]);
  }
  // 沿包络采样一圈，遇到道路就留门洞
  const samples = 520;
  for (let s = 0; s < samples; s += 1) {
    const ang = (s / samples) * Math.PI * 2;
    const r = envelopeRadius(ang);
    const x = Math.round(CX + Math.cos(ang) * RX * r);
    const y = Math.round(CY + Math.sin(ang) * RY * r);
    const i = I(x, y);
    if (struct[i] === ROAD) continue;          // 门洞
    fenceCell(x, y, 'solid');
  }
  // 农田外圈
  for (const f of [farmA, farmB]) {
    for (let y = f.cy - f.ry - 1; y <= f.cy + f.ry + 1; y += 1) {
      for (let x = f.cx - f.rx - 1; x <= f.cx + f.rx + 1; x += 1) {
        if (!inb(x, y)) continue;
        const dx = (x - f.cx) / (f.rx + 1), dy = (y - f.cy) / (f.ry + 1);
        if (Math.abs(Math.sqrt(dx * dx + dy * dy) - 1) > 0.16) continue;
        fenceCell(x, y, 'picket');
      }
    }
  }

  // ---------------- 5. 广场集市 + 地块作物 ----------------
  const market = [
    ['furniture:barrel_a', CX - 5, CY - 2], ['furniture:barrel_b', CX - 4, CY - 2],
    ['furniture:crate_a', CX - 2, CY + 2], ['furniture:crate_b', CX - 1, CY + 2],
    ['furniture:tablelong_side', CX + 1, CY - 1], ['furniture:diningchair_front', CX + 1, CY - 2],
    ['furniture:atwood_candles', CX - 6, CY], ['furniture:african_violet', CX + 4, CY - 3],
    ['furniture:water_plant', CX + 4, CY + 3], ['furniture:canister_a', CX + 6, CY + 1],
  ];
  for (const [id, x, y] of market) addProp(id, x, y, 'market');
  for (const plot of plots) {
    for (let y = plot.y + 1; y < plot.y + plot.h - 1; y += 1) {
      for (let x = plot.x + 1; x < plot.x + plot.w - 1; x += 2) {
        if (struct[I(x, y)] !== PLOT) continue;
        if (rng() < 0.4) addProp(rng() < 0.5 ? 'furniture:water_plant' : 'furniture:african_violet', x, y, 'crop');
      }
    }
  }

  // ---------------- 6. 植被 ----------------
  const toRes = (it) => 'res://' + it.pieces[0].file;
  const grassFiles = assets.grass.map(toRes);
  const treeFiles = assets.trees.map(toRes);
  const debrisFiles = assets.debris.map(toRes);
  const grass = new Map(), trees = new Map(), debris = new Map();
  const pickFile = (arr) => arr[Math.floor(rng() * arr.length)];
  const BLOCKING = [WALL, DOOR, FENCE, ROAD, FLOOR, PLOT];
  function nearBlocking(x, y, radius) {
    for (let dy = -radius; dy <= radius; dy += 1) {
      for (let dx = -radius; dx <= radius; dx += 1) {
        const cx = x + dx, cy = y + dy;
        if (!inb(cx, cy)) continue;
        if (BLOCKING.includes(struct[I(cx, cy)])) return true;
      }
    }
    return false;
  }
  for (let y = 0; y < H; y += 1) {
    for (let x = 0; x < W; x += 1) {
      const i = I(x, y);
      if (struct[i] !== FREE || propGrid[i] || reserve.has(i)) continue;
      const inVillage = inEnvelope(x, y);
      if (rng() < (inVillage ? 0.05 : 0.055) && !nearBlocking(x, y, inVillage ? 1 : 2)) {
        trees.set(i, pickFile(treeFiles));
        continue;
      }
      if (rng() < (inVillage ? 0.55 : 0.3)) { grass.set(i, pickFile(grassFiles)); continue; }
      if (rng() < 0.012) debris.set(i, pickFile(debrisFiles));
    }
  }

  // 土路染色：packeddirt 和 ground 太接近，给路面一点暖色，路要看得出来
  for (let i = 0; i < struct.length; i += 1) {
    if (struct[i] === ROAD && terrain[i] === 'packeddirt') terrainTints.set(i, '#e0bd93');
  }

  // ---------------- 7. 四邻变体 ----------------
  function maskAt(x, y, fam) {
    let mask = 0;
    const con = (nx, ny, bit) => {
      if (!inb(nx, ny)) return;
      const f = family[I(nx, ny)];
      if (f === fam || f === 'door') mask |= bit;
    };
    con(x, y - 1, WALL_MASKS.N);
    con(x + 1, y, WALL_MASKS.E);
    con(x, y + 1, WALL_MASKS.S);
    con(x - 1, y, WALL_MASKS.W);
    return mask;
  }
  for (let y = 0; y < H; y += 1) {
    for (let x = 0; x < W; x += 1) {
      const i = I(x, y);
      const s = struct[i];
      if (s === WALL) {
        const fam = family[i];
        walls.set(i, MATERIALS[fam].wall(labelOfMask(maskAt(x, y, fam))));
      } else if (s === FENCE) {
        const fam = family[i];
        const group = fam.split(':')[1];
        walls.set(i, FENCE_GROUPS[group] + labelOfMask(maskAt(x, y, fam)) + '.png');
      }
    }
  }

  // ---------------- 8. 报告 ----------------
  const roleCount = {};
  for (const b of buildings) for (const role of b.rooms) roleCount[role] = (roleCount[role] || 0) + 1;
  const solidCount = (code) => {
    let n = 0;
    for (let i = 0; i < struct.length; i += 1) if (struct[i] === code) n += 1;
    return n;
  };
  const roomTotal = buildings.reduce((n, b) => n + b.rooms.length, 0);

  return {
    terrain, walls, props, doorRotations: doorRot, grass, trees, debris, tints, terrainTints,
    reports: {
      errors, buildings, roleCount, plots, skipped, roomTotal, infill,
      bounds: { x0: VX0, x1: VX1, y0: VY0, y1: VY1 },
      center: [CX, CY],
      counts: {
        walls: solidCount(WALL), doors: solidCount(DOOR), fences: solidCount(FENCE),
        roads: solidCount(ROAD), floors: solidCount(FLOOR), water: solidCount(WATER),
        plots: solidCount(PLOT), props: props.length,
        grass: grass.size, trees: trees.size, debris: debris.size, tints: tints.size,
        paths: paths.length,
      },
      villageX0,
    },
  };
}
