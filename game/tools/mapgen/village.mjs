// game/tools/mapgen/village.mjs
// 妖精村「结构层」生成（有机聚落 + 用途化房间）。
//
// 用户口径（2026-11-28）：
//   · 房间可以横平竖直，但聚落整体不能是方格城（环道 + 放射道 + 沿弯道成簇）；
//   · 路面=石板路，颜色偏暗；路旁要有装饰；
//   · 中心是**农场**，农场旁边树更密；
//   · 房间必须有具体用途，7 类并按比例分配：民居 / 宿舍 / 仓库 / 厨房 / 食堂 / 娱乐厅 / 神殿（+ 门房）；
//   · 村内不要太多树，要多花草；
//   · 左 1/3 进攻区零结构。

import { doorOrientation, DOOR_VERTICAL } from './door_orient.mjs';

const WALL_MASKS = { N: 1, E: 2, S: 4, W: 8 };

// ---------------- 地形斑块噪声（块状，不是斜条纹） ----------------
// 背景：以前用「线性下标 % N」判贴图，展开就是 (x + 3y) % 4 === 0 这种 45° 斜线（用户 2026-11-28 报障）。
// 现在改用二维值噪声：粗格点随机值 + 平滑插值 + 两个倍频，得到成块/成团的斑块。
function hash2(ix, iy, seed) {
  let h = Math.imul(ix, 374761393) + Math.imul(iy, 668265263) + Math.imul(seed, 2246822519);
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

function valueNoise(x, y, scale, seed) {
  const fx = x / scale, fy = y / scale;
  const ix = Math.floor(fx), iy = Math.floor(fy);
  const tx = fx - ix, ty = fy - iy;
  const sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty);
  const a = hash2(ix, iy, seed), b = hash2(ix + 1, iy, seed);
  const c = hash2(ix, iy + 1, seed), d = hash2(ix + 1, iy + 1, seed);
  const top = a + (b - a) * sx;
  const bottom = c + (d - c) * sx;
  return top + (bottom - top) * sy;
}

/** 0..1 的块状噪声：低频大斑块 + 高频细节。 */
export function tileNoise(x, y, seed) {
  return valueNoise(x, y, 9, seed) * 0.68 + valueNoise(x, y, 4, seed + 977) * 0.32;
}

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
    door: 'res://assets/ui/wall/door_doorsimple.png',   // 统一门型，靠染色区分
    floor: 'tilestone',        // 室内浅色地面：和「村内 woodfloor 路面」明确区分
  },
  bricks: {
    wall: (label) => 'res://assets/ui/wall/wall_atlas_bricks/' + label + '.png',
    door: 'res://assets/ui/wall/door_doorsimple.png',
    floor: 'tilestone',
  },
  smooth: {
    wall: (label) => 'res://assets/ui/wall/wall_atlas_smooth/' + label + '.png',
    door: 'res://assets/ui/wall/door_doorsimple.png',
    floor: 'flagstone',
  },
};

const TINTS = {
  planks: ['#b5793f', '#a76c38', '#c08a52', '#9c6234', '#b8863f'],
  bricks: ['#a3826b', '#8f7059', '#b08e74'],
  smooth: ['#7f8b99', '#8d99a6', '#6f7b88'],
  door: { planks: '#8a5a2e', bricks: '#7d6250', smooth: '#5d6874' },
  fence_picket: '#c49a5f',
  fence_solid: '#8a6238',
  // 室内地面：tilestone 本身偏冷白，染成温馨木色（用户 2026-11-28）
  floor: { planks: '#b5793f', bricks: '#a97b52', smooth: '#9a8f7a' },
};
const ROAD_TINT = '#4a443d';   // 石板路压暗（flagstone 152 → ~117）

const FENCE_GROUPS = {
  picket: 'res://assets/ui/fence/Picket_Planks/',
  solid: 'res://assets/ui/fence/Solidfence/',
};
const labelOfMask = (mask) => 'r' + (3 - (mask >> 2)) + 'c' + (mask & 3);

// 房间用途配额（7 类；民居占大头，其余各司其职）
const ROLE_DECK = [
  ['cottage', 9], ['house', 4],          // 民居 13
  ['storage', 5], ['dorm', 3],           // 仓库/宿舍
  ['kitchen', 3], ['canteen', 3],        // 厨房/食堂
  ['recreation', 2], ['shrine', 1],      // 娱乐/神殿
];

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
  const farmCells = [];
  const reserve = new Set();
  let skipped = 0;
  let sideDecor = 0;

  const I = (x, y) => y * W + x;
  const inb = (x, y) => x >= 0 && y >= 0 && x < W && y >= 0 && y < H;

  const CX = 77, CY = 45;
  const RX = 33, RY = 35;
  const VX0 = villageX0 + 2, VX1 = 112, VY0 = 10, VY1 = 80;

  function envelopeRadius(angle) {
    return 1 + 0.10 * Math.sin(3 * angle + 0.7) + 0.06 * Math.sin(7 * angle + 2.1) + 0.04 * Math.cos(11 * angle);
  }
  function inEnvelope(x, y) {
    const dx = (x - CX) / RX, dy = (y - CY) / RY;
    const r = Math.sqrt(dx * dx + dy * dy);
    return r <= envelopeRadius(Math.atan2(dy, dx));
  }

  function setTerrain(x, y, name) {
    if (!inb(x, y)) return;
    terrain[I(x, y)] = name;
  }
  function stamp(x, y, tiles, width, code) {
    const r = Math.floor(width / 2);
    for (let dy = -r; dy <= r; dy += 1) {
      for (let dx = -r; dx <= r; dx += 1) {
        const cx = x + dx, cy = y + dy;
        if (!inb(cx, cy)) continue;
        const i = I(cx, cy);
        if (struct[i] === WALL || struct[i] === DOOR || struct[i] === FENCE || struct[i] === WATER) continue;
        if (reserve.has(i)) continue;
        struct[i] = code;
        terrain[i] = inEnvelope(cx, cy) ? tiles.inside : tiles.outside;
      }
    }
  }
  function rectFree(x0, y0, x1, y1) {
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        if (!inb(x, y)) return false;
        if (struct[I(x, y)] !== FREE || reserve.has(I(x, y))) return false;
      }
    }
    return true;
  }

  // 村内地面：soil 为主 + mossy 斑块
  for (let y = 0; y < H; y += 1) {
    for (let x = 0; x < W; x += 1) {
      if (!inEnvelope(x, y)) continue;
      terrain[I(x, y)] = tileNoise(x, y, 23) > 0.58 ? 'mossy' : 'soil';
    }
  }

  // ---------------- 1. 石板路网 ----------------
  function carvePath(points, width, tiles) {
    for (const [px, py] of points) stamp(px, py, tiles, width, ROAD);
    paths.push({ points, width, tiles });
  }
  // 进场主路（西缘 → 中心，缓弯）
  const gate = [];
  for (let x = -1; x <= CX; x += 1) {
    const t = Math.max(0, (x + 1) / (CX + 1));
    const y = 44 + Math.sin(t * Math.PI * 1.15) * 3.2 + Math.sin(t * Math.PI * 3.1) * 0.9;
    gate.push([x, Math.round(y)]);
  }
  carvePath(gate, 2, { inside: 'woodfloor', outside: 'soil' });
  // 出生点（西门内侧主路）先占住
  for (const [sx, sy] of [[CX - 30, 45], [CX - 27, 45], [CX - 24, 45]]) {
    for (let dy = 0; dy <= 1; dy += 1) for (let dx = -1; dx <= 1; dx += 1) {
      if (!inb(sx + dx, sy + dy)) continue;
      reserve.add(I(sx + dx, sy + dy));
      struct[I(sx + dx, sy + dy)] = ROAD;
      terrain[I(sx + dx, sy + dy)] = 'woodfloor';
    }
  }
  // 中央农场（占位；种作物在后面统一撒）
  for (let y = CY - 8; y <= CY + 8; y += 1) {
    for (let x = CX - 10; x <= CX + 10; x += 1) {
      if (!inb(x, y)) continue;
      const dx = (x - CX) / 9.5, dy = (y - CY) / 7.5;
      const r = Math.sqrt(dx * dx + dy * dy);
      const ang = Math.atan2(dy, dx);
      if (r <= 1 + 0.10 * Math.sin(4 * ang + 1.1)) {
        const i = I(x, y);
        if (struct[i] !== FREE || reserve.has(i)) continue;
        struct[i] = PLOT;
        terrain[i] = tileNoise(x, y, 31) > 0.72 ? 'soil' : 'soilrich';
        farmCells.push(i);
      }
    }
  }
  // 主路穿过农场时要断开（从农场两侧绕过）：把路重新画一遍在农场之后 → 允许穿过一圈边缘
  // 环道 + 放射道（都在农场之外）
  function ringPath(radiusBase, width, tiles, phase) {
    const pts = [];
    for (let deg = 0; deg < 360; deg += 3) {
      const ang = (deg * Math.PI) / 180;
      const r = radiusBase + Math.sin(ang * 3 + phase) * 2.0 + Math.sin(ang * 7 + phase * 2) * 0.8;
      pts.push([Math.round(CX + Math.cos(ang) * r * 1.05), Math.round(CY + Math.sin(ang) * r * 0.98)]);
    }
    carvePath(pts, width, tiles);
  }
  const angleBase = rng() * Math.PI * 2;
  ringPath(16, 2, { inside: 'woodfloor', outside: 'soil' }, angleBase);
  const radialCount = 4;
  for (let k = 0; k < radialCount; k += 1) {
    const a = angleBase + (k / radialCount) * Math.PI * 2 + (rng() - 0.5) * 0.3;
    const pts = [];
    for (let t = 11; t <= 24 + Math.floor(rng() * 6); t += 1) {
      const bend = Math.sin(t * 0.18 + k) * 0.9;
      pts.push([Math.round(CX + Math.cos(a) * t + Math.cos(a + Math.PI / 2) * bend),
                Math.round(CY + Math.sin(a) * t * 0.97)]);
    }
    carvePath(pts, 2, { inside: 'woodfloor', outside: 'soil' });
  }
  for (let k = 0; k < 5; k += 1) {
    const a = angleBase + (k / 5) * Math.PI * 2 + 0.55 + (rng() - 0.5) * 0.4;
    const pts = [];
    for (let t = 9; t <= 31; t += 1) {
      const bend = Math.sin(t * 0.22 + k * 1.7) * 1.1;
      pts.push([Math.round(CX + Math.cos(a) * t + Math.cos(a + Math.PI / 2) * bend),
                Math.round(CY + Math.sin(a) * t * 0.97 + Math.sin(a + Math.PI / 2) * bend * 0.5)]);
    }
    carvePath(pts, 2, { inside: 'woodfloor', outside: 'soil' });
  }

  // ---------------- 2. 池塘（东北） ----------------
  function blob(cx, cy, rx, ry, code, tileInner, tileEdge) {
    for (let y = Math.floor(cy - ry - 1); y <= Math.ceil(cy + ry + 1); y += 1) {
      for (let x = Math.floor(cx - rx - 1); x <= Math.ceil(cx + rx + 1); x += 1) {
        if (!inb(x, y)) continue;
        const dx = (x - cx) / rx, dy = (y - cy) / ry;
        const r = Math.sqrt(dx * dx + dy * dy);
        const ang = Math.atan2(dy, dx);
        const limit = 1 + 0.12 * Math.sin(ang * 5 + 0.4) + 0.07 * Math.sin(ang * 9);
        if (r > limit) continue;
        const i = I(x, y);
        if (struct[i] !== FREE || reserve.has(i)) continue;
        struct[i] = code;
        terrain[i] = r > limit * 0.66 ? tileEdge : tileInner;
      }
    }
  }
  blob(103, 19, 8, 7, WATER, 'waterdeepramp', 'watershallowramp');

  // ---------------- 3. 家具 / 房间用途 ----------------
  const propIdAt = new Map();   // idx -> 家具 id（桌面摆装饰要用）

  function addProp(id, x, y, note, opts) {
    const options = opts || {};
    const item = assets.byId.get(id);
    if (!item) { errors.push('家具未登记：' + id); return null; }
    const w = item.w || 1, h = item.h || 1;
    const onTop = !!options.onTop;
    for (let dy = 0; dy < h; dy += 1) {
      for (let dx = 0; dx < w; dx += 1) {
        const cx = x + dx, cy = y + dy;
        if (!inb(cx, cy)) { if (!options.quiet) errors.push('家具越界：' + id); return null; }
        const i = I(cx, cy);
        if (struct[i] === WALL || struct[i] === DOOR || struct[i] === FENCE || struct[i] === WATER) {
          if (!options.quiet) errors.push('家具压在结构上：' + id + ' @(' + cx + ',' + cy + ')');
          return null;
        }
        if (onTop) {
          // 台面装饰只能摆在桌子类家具上（否则就是悬空）
          if (!/table/i.test(String(propIdAt.get(i) || ''))) return null;
        } else if (propGrid[i]) {
          if (!options.quiet) errors.push('家具重叠：' + id + ' @(' + cx + ',' + cy + ')');
          return null;
        }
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
    for (let dy = 0; dy < h; dy += 1) {
      for (let dx = 0; dx < w; dx += 1) {
        const i = I(x + dx, y + dy);
        propGrid[i] = 1;
        if (!onTop) propIdAt.set(i, item.id);
      }
    }
    props.push(record);
    if (note) record.note = note;
    return record;
  }

  /** 按用途铺家具：放不下的合理跳过（quiet），不制造噪音错误。 */
  function furnishRoom(x0, y0, x1, y1, door, role) {
    if (x1 < x0 || y1 < y0) return;
    const rw = x1 - x0 + 1, rh = y1 - y0 + 1;
    const fits = (cx, cy, w, h) => {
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
      if (!fits(cx, cy, item.w || 1, item.h || 1)) return false;
      return addProp(id, cx, cy, null, true) != null;
    };
    const pick = (list) => list[Math.floor(rng() * list.length)];

    const dense = rw * rh >= 20;
    const decor = () => pick(['furniture:african_violet', 'furniture:atwood_candles', 'furniture:water_plant']);
    const onTable = (id, cx, cy) => addProp(id, cx, cy, 'onTable', { onTop: true, quiet: true }) != null;
    const chairSuffix = (cx, cy, tx, ty) => (ty < cy ? 'back' : ty > cy ? 'front' : 'side');
    /** 椅子朝向桌子：back=朝北 / front=朝南 / side=朝东西（坐人的方向对桌）。 */
    const chairTowards = (cx, cy, tx, ty, kind) => {
      const fam = kind || 'diningchair';
      return put('furniture:' + fam + '_' + chairSuffix(cx, cy, tx, ty), cx, cy);
    };
    /** 桌子周围找一个空位放椅子，椅子朝向桌子（桌背靠床时也能找到位置）。 */
    const chairNearTable = (tx, ty) => {
      // 只考虑桌子北/南/西三侧：贴图没有「朝西」的椅子，东侧椅子一定背对桌子
      for (const [cx, cy] of [[tx, ty - 1], [tx, ty + 1], [tx - 1, ty]]) {
        if (chairTowards(cx, cy, tx, ty)) return true;
      }
      return false;
    };
    /** 桌子 + 椅子成对放置：找到「桌子格 + 北/南/西任一侧空椅位」才落子，避免出现光板桌。 */
    const tableWithChair = (tableId, chairFam) => {
      for (let ty = y1; ty >= y0; ty -= 1) {
        for (let tx = x0; tx <= x1; tx += 1) {
          if (!fits(tx, ty, 1, 1)) continue;
          for (const [cx, cy] of [[tx, ty + 1], [tx, ty - 1], [tx - 1, ty]]) {
            if (cx < x0 || cy < y0 || cx > x1 || cy > y1) continue;
            if (!fits(cx, cy, 1, 1)) continue;
            if (!put(tableId, tx, ty)) continue;
            put('furniture:' + (chairFam || 'diningchair') + '_' + chairSuffix(cx, cy, tx, ty), cx, cy);
            return true;
          }
        }
      }
      return false;
    };
    /** 长桌 + 沿桌配椅（椅子朝向桌）。 */
    const longTable = (tx, ty, horizontal, bothSides) => {
      const id = horizontal ? 'furniture:tablelong_side' : 'furniture:tablelong_back';
      if (!put(id, tx, ty)) return false;
      const cells = horizontal
        ? [[tx, ty], [Math.min(tx + 1, x1), ty], [Math.min(tx + 2, x1), ty]]
        : [[tx, ty], [tx, Math.min(ty + 1, y1)], [tx, Math.min(ty + 2, y1)]];
      for (const [cx, cy] of cells) {
        if (horizontal) {
          chairTowards(cx, ty - 1, cx, ty);
          if (bothSides) chairTowards(cx, ty + 1, cx, ty);
        } else {
          chairTowards(tx - 1, cy, tx, cy);   // 竖桌只在西侧配椅（唯一能正对桌子的朝向）
        }
      }
      return true;
    };
    /** 床 + 床头柜（小茶几）+ 台面装饰（花/蜡烛）。 */
    const bedWithNightstand = (bx, by, wide) => {
      const bedId = wide ? 'furniture:doublebed_back' : 'furniture:bed_back';
      if (!put(bedId, bx, by)) return false;
      const bw = wide ? 2 : 1;
      const bh = 2;
      // 床头柜候选：床右侧 → 左侧 → 床脚（和床同列）→ 右下角
      const spots = [[bx + bw, by], [bx - 1, by], [bx, by + bh], [bx + bw - 1, by + bh]];
      for (const [nx, ny] of spots) {
        if (put('furniture:tableshort_back', nx, ny)) { onTable(decor(), nx, ny); break; }
      }
      return true;
    };

    switch (role) {
      case 'cottage':
      case 'house': {
        bedWithNightstand(x0, y0, role === 'house');
        put('furniture:shelf_side', x1 - 1, y0);
        tableWithChair('furniture:tableshort_back');
        if (dense) {
          tableWithChair('furniture:tableshort_back');
          put(pick(['furniture:african_violet', 'furniture:atwood_candles']), x1, Math.min(y0 + 1, y1));
        }
        onTable(decor(), x1 - 1, y0);
        break;
      }
      case 'dorm': {
        let beds = 0;
        for (let x = x0; x <= x1 && beds < 6; x += 2) {
          if (bedWithNightstand(x, y0, false)) beds += 1;
          if (rh >= 6 && bedWithNightstand(x, y1 - 1, false)) beds += 1;
        }
        put('furniture:shelf_side', x1, y0);
        if (dense) put('furniture:shelf_back', x1, Math.min(y0 + 2, y1));
        break;
      }
      case 'storage': {
        // 整整齐齐的货堆：同排同种、紧贴排列，再按行列对齐
        const cols = Math.max(1, Math.min(rw - 1, dense ? 6 : 3));
        const rows = Math.max(1, Math.min(rh - 1, dense ? 3 : 2));
        for (let ry = 0; ry < rows; ry += 1) {
          const crateId = ry % 2 === 0 ? 'furniture:crate_a' : 'furniture:crate_b';
          for (let cx = 0; cx < cols; cx += 1) put(crateId, x0 + cx, y0 + ry);
        }
        let bx2 = x0;
        while (bx2 <= x1 && put('furniture:barrel_a', bx2, y0 + rows)) bx2 += 1;
        put('furniture:shelf_back', x0, y1);
        if (dense) {
          put('furniture:shelf_back', Math.min(x0 + 2, x1), y1);
          put('furniture:canister_a', x1, y0 + rows);
        }
        break;
      }
      case 'kitchen': {
        put('furniture:tablestovefueled_side', x0, y0);
        put('furniture:tablelong_back', Math.min(x0 + 2, x1), y0);
        let kx = x0;
        while (kx <= x1 && put('furniture:barrel_a', kx, y1)) kx += 1;
        put('furniture:canister_a', x1, y0);
        if (dense) put('furniture:crate_a', x1, Math.min(y0 + 2, y1));
        break;
      }
      case 'canteen': {
        longTable(x0, y0, true, rh >= 5);
        onTable('furniture:atwood_candles', Math.min(x0 + 1, x1), y0);
        if (dense) {
          longTable(x0, Math.min(y0 + 3, y1), true, true);
          onTable('furniture:atwood_candles', Math.min(x0 + 1, x1), Math.min(y0 + 3, y1));
        }
        break;
      }
      case 'recreation': {
        // 电视贴北墙：屏幕朝南（朝扶手椅）→ 用 _front（_back 是背面机壳，会对着墙）
        put('furniture:flatscreentelevision_front', x0, y0);
        chairTowards(x0, Math.min(y0 + 2, y1), x0, y0, 'armchair');
        chairTowards(Math.min(x0 + 1, x1), Math.min(y0 + 2, y1), Math.min(x0 + 1, x1), y0, 'armchair');
        put('furniture:billiardstable', Math.min(x0 + 1, x1), Math.max(y0 + 3, y1 - 2));
        if (dense) {
          chairTowards(x1, Math.min(y1, y0 + 4), Math.min(x0 + 1, x1), y0, 'armchair');
          onTable(decor(), x0, y0);
        }
        break;
      }
      case 'shrine': {
        const altarX = Math.max(x0, Math.min(x1 - 2, (x0 + x1) >> 1));
        if (put('furniture:tablelong_side', altarX, y0)) {
          onTable('furniture:atwood_candles', altarX, y0);
          onTable('furniture:atwood_candles', Math.min(altarX + 2, x1), y0);
          // 椅子必须紧挨供桌（隔一格会看起来是「孤立的椅子」）
          chairTowards(altarX, Math.min(y0 + 1, y1), altarX, y0, 'diningchair');       // 南侧 → 朝北
          chairTowards(Math.min(altarX + 2, x1), Math.min(y0 + 1, y1), Math.min(altarX + 2, x1), y0, 'diningchair');
        }
        put('furniture:house_plant', x0, y1);
        put('furniture:house_plant', x1, y1);
        if (dense) put('furniture:african_violet', altarX, y1);
        break;
      }
      case 'guard': {
        put('furniture:crate_a', x0, y0);
        put('furniture:barrel_a', x1, y0);
        tableWithChair('furniture:tableshort_back');
        break;
      }
      default: break;
    }

    // 通用室内装饰（用户 2026-11-28：非洲紫罗兰/水族箱/蜡烛/室内盆栽都很好用，多放一些）
    const decoCount = dense ? 3 : 2;
    for (let i = 0; i < decoCount; i += 1) {
      const id = pick(['furniture:african_violet', 'furniture:atwood_candles', 'furniture:water_plant']);
      put(id, x0 + Math.floor(rng() * rw), y0 + Math.floor(rng() * rh));
    }
    if (dense) {
      for (const id of ['furniture:house_plant', 'furniture:aquarium', 'furniture:aquarium_basic']) {
        for (const [cx, cy] of [[x1, y1], [x0, y1], [x1, y0], [x0, y0]]) {
          if (put(id, cx, cy)) break;
        }
      }
    }
  }

  function buildBlock(x, y, w, h, material, doorSide, roles) {
    if (!rectFree(x, y, x + w - 1, y + h - 1)) { skipped += 1; return null; }
    if (w < 4 || h < 4) return null;
    const n = Math.max(1, Math.min(roles.length, Math.floor((doorSide === 'N' || doorSide === 'S' ? w : h) / 4)));
    const mat = MATERIALS[material];
    const horizontalDoors = doorSide === 'N' || doorSide === 'S';
    const span = horizontalDoors ? Math.floor(w / n) : Math.floor(h / n);
    const doors = [];
    for (let r = 0; r < n; r += 1) {
      if (horizontalDoors) doors.push([x + r * span + (span >> 1), doorSide === 'S' ? y + h - 1 : y]);
      else doors.push([doorSide === 'E' ? x + w - 1 : x, y + r * span + (span >> 1)]);
    }
    const shade = TINTS[material][Math.floor(rng() * TINTS[material].length)];
    for (let dy = 0; dy < h; dy += 1) {
      for (let dx = 0; dx < w; dx += 1) {
        const cx = x + dx, cy = y + dy;
        const i = I(cx, cy);
        const onEdge = dx === 0 || dy === 0 || dx === w - 1 || dy === h - 1;
        if (!onEdge) {
          struct[i] = FLOOR;
          terrain[i] = mat.floor;
          terrainTints.set(i, TINTS.floor[material]);   // 室内地面染色（与 MapView 45% 覆盖同口径）
          continue;
        }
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
    const roomRects = [];
    for (let r = 0; r < n; r += 1) {
      const [dx, dy] = doors[r];
      // 朝向交给唯一规则（door_orient.mjs）：沿墙段更长的那条轴走，墙角附近不会误判
      const isWallCell = (nx, ny) => inb(nx, ny)
        && (struct[I(nx, ny)] === WALL || struct[I(nx, ny)] === DOOR);
      if (doorOrientation(isWallCell, dx, dy) === DOOR_VERTICAL) doorRot.set(I(dx, dy), 1);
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
      roomRects.push({ x0: rx0, y0: ry0, x1: rx1, y1: ry1, door: doors[r], role: roles[r] || 'auto' });
    }
    const b = { x, y, w, h, material, doorSide, doors, roomRects, rooms: [] };
    buildings.push(b);
    return b;
  }

  // 用途牌堆：按配额发牌，保证比例
  // 用途比例（用户口径：7 类 + 门房；民居占大头）—— 房间建完后按此比例精确分配
  const ROLE_SHARES = [
    ['cottage', 0.22], ['house', 0.11], ['storage', 0.16], ['dorm', 0.10],
    ['kitchen', 0.09], ['canteen', 0.09], ['recreation', 0.09], ['shrine', 0.05],
  ];
  /** 把 auto 房间按比例分配用途，然后统一摆家具。地标/门房的固定用途不参与分配。 */
  function finalizeRooms() {
    const autoRooms = [];
    for (const b of buildings) {
      for (const slot of b.roomRects) if (slot.role === 'auto') autoRooms.push(slot);
    }
    const shares = ROLE_SHARES.map(([role, s]) => [role, s / ROLE_SHARES.reduce((n, [, v]) => n + v, 0)]);
    const counts = [];
    let used = 0;
    for (const [role, share] of shares) {
      const exact = share * autoRooms.length;
      const base = Math.floor(exact);
      counts.push({ role, count: base, rest: exact - base });
      used += base;
    }
    let left = autoRooms.length - used;
    counts.sort((a, b) => b.rest - a.rest);
    for (let i = 0; i < left; i += 1) counts[i % counts.length].count += 1;
    const pool = [];
    for (const { role, count } of counts) for (let i = 0; i < count; i += 1) pool.push(role);
    for (let i = pool.length - 1; i > 0; i -= 1) {
      const j = Math.floor(rng() * (i + 1));
      const tmp = pool[i]; pool[i] = pool[j]; pool[j] = tmp;
    }
    let p = 0;
    for (const b of buildings) {
      for (const slot of b.roomRects) {
        if (slot.role === 'auto') slot.role = pool[p++] || 'cottage';
        b.rooms.push(slot.role);
        furnishRoom(slot.x0, slot.y0, slot.x1, slot.y1, slot.door, slot.role);
      }
    }
  }
  const materialFor = (roles) => {
    if (roles.includes('shrine')) return 'smooth';
    if (roles.includes('storage') || roles.includes('recreation')) return rng() < 0.5 ? 'bricks' : 'planks';
    return rng() < 0.3 ? 'bricks' : 'planks';
  };

  function buildAlongPath(path, interval, maxRooms) {
    const pts = path.points;
    if (pts.length < 6) return;
    for (let s = 4; s < pts.length - 2; s += interval) {
      const [px, py] = pts[s];
      if (!inEnvelope(px, py)) continue;
      const [qx, qy] = pts[Math.min(pts.length - 1, s + 2)];
      const a = Math.atan2(qy - py, qx - px);
      for (const side of [1, -1]) {
        if (rng() < 0.08) continue;
        const nx = Math.cos(a + Math.PI / 2) * side, ny = Math.sin(a + Math.PI / 2) * side;
        const rooms = 1 + (rng() < 0.35 ? 1 : 0);
        const spanRoom = 5 + Math.floor(rng() * 2);      // 每间 5~6 格 → 内宽 3~4
        const w = rooms * spanRoom;
        const h = 5 + Math.floor(rng() * 3);
        let placed = false;
        for (const gap of [2, 3, 4]) {
          let doorSide, bx, by;
          if (Math.abs(nx) >= Math.abs(ny)) {
            doorSide = nx > 0 ? 'W' : 'E';
            bx = doorSide === 'W' ? Math.round(px + gap) : Math.round(px - gap - w + 1);
            by = Math.round(py - h / 2);
          } else {
            doorSide = ny > 0 ? 'N' : 'S';
            by = doorSide === 'N' ? Math.round(py + gap) : Math.round(py - gap - h + 1);
            bx = Math.round(px - w / 2);
          }
          if (!rectFree(bx, by, bx + w - 1, by + h - 1)) { skipped += 1; continue; }
          const roleSet = new Array(rooms).fill('auto');   // 用途统一在 finalizeRooms 里按比例分配
          if (buildBlock(bx, by, w, h, materialFor(roleSet), doorSide, roleSet) != null) { placed = true; break; }
        }
        if (placed) continue;
      }
    }
  }
  // 地标：绕农场找空位（门朝农场）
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
  // 地标放在环道外侧（内圈是农场、环道占位，只有外圈放得下大房子）
  placeLandmarkNear(11, 8, 'bricks', ['recreation'], '娱乐厅', 19, 31);
  placeLandmarkNear(10, 8, 'bricks', ['storage'], '大仓', 19, 31);
  placeLandmarkNear(9, 8, 'smooth', ['shrine'], '神殿', 19, 31);
  let gateHouse = null;
  for (const [gx, gy, side] of [[villageX0 + 2, 47, 'E'], [villageX0 + 2, 51, 'N'], [villageX0 + 8, 49, 'W'], [villageX0 + 2, 39, 'S']]) {
    gateHouse = buildBlock(gx, gy, 5, 4, 'planks', side, ['guard']);
    if (gateHouse) break;
  }
  if (!gateHouse) errors.push('地标放不下：门房');


  for (const path of paths) buildAlongPath(path, 4 + Math.floor(rng() * 3), 2);
  // 第二遍：错开半步补房（提高密度，但仍受空地约束）
  for (const path of paths) {
    const shifted = { points: path.points.slice(2), width: path.width, tile: path.tile };
    buildAlongPath(shifted, 3 + Math.floor(rng() * 2), 2);
  }


  // 补空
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
      if (infill >= 18) break;
      if (!inEnvelope(x, y) || !inEnvelope(x + 4, y + 4)) continue;
      const w = 6 + Math.floor(rng() * 2);            // 补空院房：内宽 4~5
      const h = 5 + Math.floor(rng() * 2);
      if (!rectFree(x, y, x + w - 1, y + h - 1)) continue;
      const side = nearestRoadSide(x, y, w, h);
      if (!side) continue;
      const roleSet = ['auto'];
      const b = buildBlock(x, y, w, h, materialFor(roleSet), side, roleSet);
      if (b) { infill += 1; x += w + 1; }
    }
  }

  // ---------------- 4. 围栏 ----------------
  function fenceCell(x, y, group) {
    if (!inb(x, y)) return;
    const i = I(x, y);
    if (struct[i] !== FREE || reserve.has(i)) return;
    struct[i] = FENCE;
    family[i] = 'fence:' + group;
    tints.set(i, TINTS['fence_' + group]);
  }
  const samples = 520;
  for (let s = 0; s < samples; s += 1) {
    const ang = (s / samples) * Math.PI * 2;
    const r = envelopeRadius(ang);
    const x = Math.round(CX + Math.cos(ang) * RX * r);
    const y = Math.round(CY + Math.sin(ang) * RY * r);
    if (struct[I(x, y)] === ROAD) continue;
    fenceCell(x, y, 'solid');
  }
  // 农场围栏（尖桩）：围着农场外缘，留一个门
  for (let y = CY - 9; y <= CY + 9; y += 1) {
    for (let x = CX - 11; x <= CX + 11; x += 1) {
      if (!inb(x, y)) continue;
      const dx = (x - CX) / 10.4, dy = (y - CY) / 8.4;
      const r = Math.sqrt(dx * dx + dy * dy);
      if (Math.abs(r - 1) > 0.1) continue;
      if (struct[I(x, y)] === ROAD) continue;
      fenceCell(x, y, 'picket');
    }
  }

  // ---------------- 5. 路旁装饰 ----------------
  const sideGoods = ['furniture:african_violet', 'furniture:water_plant', 'furniture:barrel_a',
    'furniture:crate_a', 'furniture:canister_a', 'furniture:atwood_candles'];
  for (let y = 1; y < H - 1; y += 1) {
    for (let x = 1; x < W - 1; x += 1) {
      const i = I(x, y);
      if (struct[i] !== ROAD) continue;
      if (rng() > 0.09) continue;
      const dirs = [[0, -1], [0, 1], [-1, 0], [1, 0]];
      const [dx, dy] = dirs[Math.floor(rng() * 4)];
      const nx = x + dx, ny = y + dy;
      if (!inb(nx, ny)) continue;
      const ni = I(nx, ny);
      if (struct[ni] !== FREE || propGrid[ni] || reserve.has(ni)) continue;
      if (!inEnvelope(nx, ny)) continue;      // 进攻区/村外不放任何家具
      // 别堵门：门旁边不放
      let nearDoor = false;
      for (let oy = -1; oy <= 1 && !nearDoor; oy += 1) {
        for (let ox = -1; ox <= 1; ox += 1) {
          if (inb(nx + ox, ny + oy) && struct[I(nx + ox, ny + oy)] === DOOR) { nearDoor = true; break; }
        }
      }
      if (nearDoor) continue;
      if (addProp(sideGoods[Math.floor(rng() * sideGoods.length)], nx, ny, 'roadside', true)) sideDecor += 1;
    }
  }

  // ---------------- 6. 植被（花草为主；农场旁树更密） ----------------
  const toRes = (it) => 'res://' + it.pieces[0].file;
  const allGrass = assets.grass.map((it) => ({ file: toRes(it), name: it.pieces[0].file.split('/').pop() }));
  const flowerRe = /rosea|dandelion|daylily|astragalus|agave|healroot|mossa|grassa|ambrosia|bush/;
  const cropRe = /corn|potato|rice|strawberry|hops|cotton|devilstrand|psychoid|smokeleaf/;
  const flowerFiles = allGrass.filter((g) => flowerRe.test(g.name)).map((g) => g.file);
  const cropFiles = allGrass.filter((g) => cropRe.test(g.name)).map((g) => g.file);
  const grassFiles = allGrass.map((g) => g.file);
  const treeFiles = assets.trees.map(toRes);
  const debrisFiles = assets.debris.map(toRes);
  const grass = new Map(), trees = new Map(), debris = new Map();
  const pickFile = (arr) => arr[Math.floor(rng() * arr.length)];
  // 农场作物：直接铺在草层（视觉），密度高
  for (const i of farmCells) {
    if (rng() < 0.75) grass.set(i, pickFile(cropFiles.length > 0 ? cropFiles : grassFiles));
  }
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
      const distFromCenter = Math.hypot((x - CX) / 1.05, (y - CY) / 0.98);
      const nearFarm = distFromCenter >= 10 && distFromCenter <= 18;
      // 树：村内很少，农场旁一圈加密
      let treeChance = inVillage ? 0.012 : 0.06;
      if (nearFarm) treeChance = 0.16;
      if (rng() < treeChance && !nearBlocking(x, y, inVillage ? 1 : 2)) {
        trees.set(i, pickFile(treeFiles));
        continue;
      }
      // 花草：村内多，村外少
      const flowerChance = inVillage ? 0.62 : 0.3;
      if (rng() < flowerChance) { grass.set(i, pickFile(flowerFiles.length > 0 ? flowerFiles : grassFiles)); continue; }
      if (rng() < 0.012) debris.set(i, pickFile(debrisFiles));
    }
  }

  // 用途分配 + 摆家具（顺序：所有房间建完 → 按比例分配 → 各房按用途铺家具）
  finalizeRooms();

  // 敌军集结空地（地图左上角）：清掉树，保证关卡里的敌人出生锚点始终站得下人
  // 约定：单文件关卡（data/maps/*.json）里 wave 1/2/3 的敌人 cell 落在这块空地里（守卫会检查可站人）
  for (let y = 3; y <= 14; y += 1) {
    for (let x = 3; x <= 20; x += 1) {
      if (!inb(x, y)) continue;
      trees.delete(I(x, y));
    }
  }

  // 路面用 woodfloor（村内）/ soil（村外）自带材质，不再额外染色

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

  // ---------------- 7.5 门朝向自检（把历史遗留的横门纠正过来） ----------------
  // 门必须顺着它所在的那段墙：竖墙 → 竖门。生成过程里后加的开凿/填墙可能让门朝向过期，
  // 所以这里统一按 door_orient.mjs 的规则重算一遍，并把纠正数量写进报告。
  let doorFixed = 0;
  for (let i = 0; i < struct.length; i += 1) {
    if (struct[i] !== DOOR) continue;
    const x = i % W, y = Math.floor(i / W);
    const isWallCell = (nx, ny) => inb(nx, ny)
      && (struct[I(nx, ny)] === WALL || struct[I(nx, ny)] === DOOR);
    const want = doorOrientation(isWallCell, x, y);
    const have = doorRot.get(i) || 0;
    if (want !== have) {
      if (want === DOOR_VERTICAL) doorRot.set(i, 1); else doorRot.delete(i);
      doorFixed += 1;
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
      errors, buildings, roleCount, plots, skipped, roomTotal, infill, sideDecor, doorFixed,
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
