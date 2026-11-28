// game/tools/mapgen/village.mjs
// 妖精村「结构层」生成：街道 → 地标 → 沿街排屋（房间=最小生成单元）→ 围栏/农田/池塘 → 植被。
//
// 口径迁移自 RimWorld（见 doc/大地图部分专题/妖精村地图生成方案.md）：
//   1. 最小生成单元 = 房间（四面墙围合 + 门），不是「一栋楼的贴图」；
//   2. 房间沿走廊成排：排屋 = 一个外框 + 内部隔墙 + 每间自己的临街门（RimWorld 街区口径）；
//   3. 房间按用途摆家具（卧室/厨房/仓库/酒馆/神殿），不是随机撒；
//   4. 围栏 = 半掩体 + 可通行，只做视觉边界；村界用实心栅栏、院内用尖桩栅栏；
//   5. 先建街道 → 再占地标 → 再排屋：后一阶段只往空格里填，冲突计入 skipped，绝不静默覆盖。
//
// 只产出「覆盖」：地形名 + walls 层 + props + door_rotations；RLE/palette 由入口脚本组装。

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

const FENCE_GROUPS = {
  picket: 'res://assets/ui/fence/Picket_Planks/',
  solid: 'res://assets/ui/fence/Solidfence/',
};
const labelOfMask = (mask) => 'r' + (3 - (mask >> 2)) + 'c' + (mask & 3);

export function buildVillage(spec) {
  const W = spec.width, H = spec.height;
  const villageX0 = spec.villageX0 ?? 40;
  const assets = spec.assets;
  const rng = spec.rng ?? mulberry32(spec.seed ?? 1);
  const terrain = spec.terrainNames.slice();
  const struct = new Uint8Array(W * H);
  const family = new Array(W * H).fill(null);   // 'planks' / 'bricks' / 'smooth' / 'fence:picket' / 'fence:solid' / 'door'
  const propGrid = new Uint8Array(W * H);
  const walls = new Map();
  const props = [];
  const doorRot = new Map();
  const errors = [];
  const buildings = [];
  const plots = [];
  let skipped = 0;

  const I = (x, y) => y * W + x;
  const inb = (x, y) => x >= 0 && y >= 0 && x < W && y < H;

  const VX0 = villageX0, VX1 = 112, VY0 = 10, VY1 = 80;
  const H1 = [24, 25], H2 = [43, 45], H3 = [62, 63];
  const V1 = [73, 75], V2 = [52, 53], V3 = [95, 96];

  // ---------------- 基础写入 ----------------
  function setTerrain(x, y, name) {
    if (!inb(x, y)) return;
    terrain[I(x, y)] = name;
  }
  function roadRect(x0, y0, x1, y1, tile) {
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        if (!inb(x, y)) continue;
        const i = I(x, y);
        if (struct[i] === WALL || struct[i] === DOOR || struct[i] === FENCE) continue;
        struct[i] = ROAD;
        terrain[i] = tile;
      }
    }
  }
  function rectFree(x0, y0, x1, y1) {
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        if (!inb(x, y)) return false;
        if (struct[I(x, y)] !== FREE) return false;
      }
    }
    return true;
  }

  // 村内地面：soil 为主 + mossy 斑块（村外保留荒野色，形成「村 vs 野」对比）
  for (let y = VY0; y <= VY1; y++) {
    for (let x = VX0; x <= VX1; x++) {
      terrain[I(x, y)] = ((x * 7 + y * 13) % 5 === 0) ? 'mossy' : 'soil';
    }
  }

  // ---------------- 1. 街道骨架（村内全部铺装，读得出来是街） ----------------
  roadRect(0, H2[0], W - 1, H2[1], 'packeddirt');                  // 西侧进场土路
  for (let x = VX0; x < W; x++) for (let y = H2[0]; y <= H2[1]; y++) setTerrain(x, y, 'flagstone');
  roadRect(VX0, H1[0], VX1, H1[1], 'pavedtile');
  roadRect(VX0, H3[0], VX1, H3[1], 'pavedtile');
  roadRect(V1[0], VY0, V1[1], VY1, 'pavedtile');
  roadRect(V2[0], VY0, V2[1], VY1, 'pavedtile');
  roadRect(V3[0], VY0, V3[1], 61, 'pavedtile');
  // 广场：铺装 + 结构占位（房屋不许压）
  for (let y = 36; y <= 52; y++) {
    for (let x = 66; x <= 80; x++) {
      if (!inb(x, y)) continue;
      const i = I(x, y);
      if (struct[i] === FREE) { struct[i] = ROAD; terrain[i] = 'flagstone'; }
    }
  }

  // ---------------- 1.5 先占住池塘/农田 ----------------
  function fenceCell(x, y, group) {
    if (!inb(x, y)) return;
    const i = I(x, y);
    if (struct[i] !== FREE) return;
    struct[i] = FENCE;
    family[i] = 'fence:' + group;
  }
  function farmPlot(x0, y0, w, h) {
    for (let dy = 0; dy < h; dy++) {
      for (let dx = 0; dx < w; dx++) {
        const cx = x0 + dx, cy = y0 + dy;
        if (!inb(cx, cy)) continue;
        const i = I(cx, cy);
        if (struct[i] === FREE) { struct[i] = PLOT; terrain[i] = 'soil'; }
      }
    }
    for (let dx = 0; dx < w; dx++) { fenceCell(x0 + dx, y0, 'picket'); fenceCell(x0 + dx, y0 + h - 1, 'picket'); }
    for (let dy = 0; dy < h; dy++) { fenceCell(x0, y0 + dy, 'picket'); fenceCell(x0 + w - 1, y0 + dy, 'picket'); }
    plots.push({ x: x0, y: y0, w, h });
  }
  farmPlot(84, 66, 24, 12);
  farmPlot(84, 78, 14, 2);

  const pond = { x0: 98, y0: 12, x1: 110, y1: 24 };
  const pondCx = (pond.x0 + pond.x1) / 2, pondCy = (pond.y0 + pond.y1) / 2;
  for (let y = pond.y0; y <= pond.y1; y++) {
    for (let x = pond.x0; x <= pond.x1; x++) {
      const i = I(x, y);
      if (struct[i] !== FREE) continue;
      const dx = (x - pondCx) / ((pond.x1 - pond.x0) / 2), dy = (y - pondCy) / ((pond.y1 - pond.y0) / 2);
      const d = dx * dx + dy * dy;
      if (d < 0.5) { struct[i] = WATER; terrain[i] = 'waterdeepramp'; }
      else if (d < 1.0) { struct[i] = WATER; terrain[i] = 'watershallowramp'; }
    }
  }

  // ---------------- 2. 房间与排屋 ----------------
  function addProp(id, x, y, note) {
    const item = assets.byId.get(id);
    if (!item) { errors.push('家具未登记：' + id); return null; }
    const w = item.w || 1, h = item.h || 1;
    for (let dy = 0; dy < h; dy++) {
      for (let dx = 0; dx < w; dx++) {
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
    for (let dy = 0; dy < h; dy++) for (let dx = 0; dx < w; dx++) propGrid[I(x + dx, y + dy)] = 1;
    props.push(record);
    if (note) record.note = note;
    return record;
  }

  function furnishRoom(x0, y0, x1, y1, door, role) {
    if (x1 < x0 || y1 < y0) return;
    const avail = (cx, cy, w, h) => {
      for (let dy = 0; dy < h; dy++) for (let dx = 0; dx < w; dx++) {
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
      put('furniture:crate_b', x1, y1);
    } else if (role === 'storehouse') {
      put('furniture:shelf_back', x0, y0);
      put('furniture:barrel_a', x1, y0);
      put('furniture:barrel_b', x1, Math.min(y0 + 2, y1));
      put('furniture:crate_c', Math.min(x0 + 1, x1), Math.max(y0, y1 - 1));
      put('furniture:canister_a', x1, y1);
    } else if (role === 'tavern') {
      put('furniture:tablelong_side', x0, y0);
      put('furniture:diningchair_back', Math.min(x0 + 1, x1), y1);
      put('furniture:diningchair_side', Math.min(x0 + 3, x1), Math.min(y0 + 1, y1));
      put('furniture:armchair_back', Math.max(x0, x1 - 1), y0);
      put('furniture:barrel_a', x1, y1);
      put('furniture:atwood_candles', Math.min(x0 + 2, x1), y1);
    } else if (role === 'shrine') {
      put('furniture:tablelong_back', (x0 + x1) >> 1, y0);
      put('furniture:atwood_candles', x0, y0);
      put('furniture:atwood_candles', x1, y0);
      put('furniture:house_plant', x0, y1);
      put('furniture:house_plant', x1, y1);
      put('furniture:african_violet', (x0 + x1) >> 1, y1);
    } else if (role === 'guard') {
      put('furniture:crate_a', x0, y0);
      put('furniture:barrel_a', x1, y0);
      put('furniture:tableshort_back', x0, y1);
      put('furniture:diningchair_front', x1, y1);
    }
  }

  /** 一排房间：外框 + 内部隔墙 + 每间一个临街门（RimWorld 街区口径）。 */
  function buildBlock(x, y, w, h, material, doorSide, roles) {
    const quiet_ok = rectFree(x, y, x + w - 1, y + h - 1);
    if (!quiet_ok) { skipped += 1; return null; }
    if (w < 4 || h < 4) { errors.push('房屋太小：' + w + 'x' + h); return null; }
    const n = Math.max(1, Math.min(roles.length, Math.floor((doorSide === 'N' || doorSide === 'S' ? w : h) / 4)));
    const mat = MATERIALS[material];
    const horizontalDoors = doorSide === 'N' || doorSide === 'S';
    // 每间房的跨度
    const span = horizontalDoors ? Math.floor(w / n) : Math.floor(h / n);
    const doors = [];
    for (let r = 0; r < n; r += 1) {
      if (horizontalDoors) {
        const roomX = x + r * span;
        const doorX = roomX + (span >> 1);
        doors.push([doorX, doorSide === 'S' ? y + h - 1 : y]);
      } else {
        const roomY = y + r * span;
        const doorY = roomY + (span >> 1);
        doors.push([doorSide === 'E' ? x + w - 1 : x, doorY]);
      }
    }
    // 外框
    for (let dy = 0; dy < h; dy++) {
      for (let dx = 0; dx < w; dx++) {
        const cx = x + dx, cy = y + dy;
        const i = I(cx, cy);
        const onEdge = dx === 0 || dy === 0 || dx === w - 1 || dy === h - 1;
        if (!onEdge) { struct[i] = FLOOR; terrain[i] = mat.floor; continue; }
        const isDoor = doors.some(([ddx, ddy]) => ddx === cx && ddy === cy);
        if (isDoor) { struct[i] = DOOR; family[i] = 'door'; walls.set(i, mat.door); }
        else { struct[i] = WALL; family[i] = material; }
      }
    }
    // 内部隔墙（房间之间，1 格厚，不设内门 —— 每间自己临街）
    for (let r = 1; r < n; r += 1) {
      for (let dy = 1; dy < h - 1; dy++) {
        for (let dx = 1; dx < w - 1; dx++) {
          const atPartition = horizontalDoors ? dx === r * span : dy === r * span;
          if (!atPartition) continue;
          const i = I(x + dx, y + dy);
          struct[i] = WALL;
          family[i] = material;
        }
      }
    }
    // 每间房的门旋转 + 家具
    for (let r = 0; r < n; r += 1) {
      const [dx, dy] = doors[r];
      const has = (nx, ny) => inb(nx, ny) && (struct[I(nx, ny)] === WALL || struct[I(nx, ny)] === DOOR);
      const vertical = (has(dx, dy - 1) || has(dx, dy + 1)) && !(has(dx - 1, dy) || has(dx + 1, dy));
      if (vertical) doorRot.set(I(dx, dy), 1);
      else doorRot.delete(I(dx, dy));
      let rx0, rx1, ry0, ry1;
      if (horizontalDoors) {
        rx0 = x + r * span + (r === 0 ? 1 : 1);
        rx1 = x + r * span + span - 2;
        ry0 = y + 1; ry1 = y + h - 2;
        if (r === 0) rx0 = x + 1;
        if (r === n - 1) rx1 = x + w - 2;
      } else {
        rx0 = x + 1; rx1 = x + w - 2;
        ry0 = y + r * span + 1;
        ry1 = y + r * span + span - 2;
        if (r === 0) ry0 = y + 1;
        if (r === n - 1) ry1 = y + h - 2;
      }
      furnishRoom(rx0, ry0, rx1, ry1, doors[r], roles[r]);
    }
    const b = { x, y, w, h, material, doorSide, doors, rooms: roles.slice(0, n), roles: roles.slice(0, n) };
    buildings.push(b);
    return b;
  }

  function rowAlongStreet(yWall, side, xFrom, xTo, roles, maxRooms = 3) {
    let x = xFrom, n = 0, tries = 0;
    while (x < xTo && tries < 300) {
      tries += 1;
      const rooms = 1 + Math.floor(rng() * maxRooms);
      const w = Math.max(4 * rooms, 5 + rooms * 3 + Math.floor(rng() * 3));
      const h = 6 + Math.floor(rng() * 4);
      const by = side === 'N' ? yWall - h + 1 : yWall;
      const roleSet = [];
      for (let r = 0; r < rooms; r += 1) roleSet.push(roles[(n + r) % roles.length]);
      const material = roleSet.includes('shrine') ? 'smooth' : (roleSet.includes('house') && rng() < 0.4 ? 'bricks' : 'planks');
      const okBounds = x + w - 1 <= xTo && (side === 'N' ? by >= VY0 + 1 : by + h - 1 <= VY1 - 1);
      if (okBounds) {
        const b = buildBlock(x, by, w, h, material, side === 'N' ? 'S' : 'N', roleSet);
        if (b) { n += rooms; x += w + 1; continue; }
      }
      x += 2;
    }
  }

  function columnAlongStreet(xWall, side, yFrom, yTo, roles, maxRooms = 2) {
    let y = yFrom, n = 0, tries = 0;
    while (y < yTo && tries < 200) {
      tries += 1;
      const rooms = 1 + Math.floor(rng() * maxRooms);
      const w = 6 + Math.floor(rng() * 3);
      const h = Math.max(4 * rooms, 5 + rooms * 3 + Math.floor(rng() * 3));
      const bx = side === 'W' ? xWall - w + 1 : xWall;
      const roleSet = [];
      for (let r = 0; r < rooms; r += 1) roleSet.push(roles[(n + r) % roles.length]);
      const okBounds = bx >= VX0 + 1 && bx + w - 1 <= VX1 - 1 && y + h - 1 <= yTo;
      if (okBounds) {
        const b = buildBlock(bx, y, w, h, 'planks', side === 'W' ? 'E' : 'W', roleSet);
        if (b) { n += rooms; y += h + 1; continue; }
      }
      y += 2;
    }
  }

  // 地标先占位（保证村子有重心）；地标放不下必须报错，不许静默消失
  function landmark(x, y, w, h, material, doorSide, roles, label) {
    const b = buildBlock(x, y, w, h, material, doorSide, roles);
    if (!b) errors.push('地标放不下：' + label + ' @(' + x + ',' + y + ') ' + w + 'x' + h);
    return b;
  }
  landmark(42, 46, 5, 4, 'planks', 'N', ['guard'], '门房');
  landmark(55, 35, 10, 8, 'smooth', 'S', ['shrine', 'shrine'], '神殿');
  landmark(82, 46, 11, 8, 'planks', 'N', ['tavern', 'tavern', 'storehouse'], '酒馆');
  landmark(76, 55, 10, 7, 'planks', 'N', ['storehouse', 'storehouse'], '货栈');

  // 沿街排屋：六个街区，每个街区沿两侧各排一列（yWall = 贴街的那道墙）
  rowAlongStreet(23, 'N', VX0 + 1, VX1 - 1, ['cottage', 'house', 'cottage']);   // H1 北
  rowAlongStreet(26, 'S', VX0 + 1, VX1 - 1, ['house', 'cottage', 'kitchen']);   // H1 南
  rowAlongStreet(42, 'N', VX0 + 1, VX1 - 1, ['house', 'cottage', 'kitchen']);   // H2 北
  rowAlongStreet(46, 'S', VX0 + 1, VX1 - 1, ['tavern', 'house', 'cottage']);    // H2 南
  rowAlongStreet(61, 'N', VX0 + 1, VX1 - 1, ['cottage', 'storehouse', 'house']);// H3 北
  rowAlongStreet(64, 'S', VX0 + 1, 84, ['cottage', 'house']);                   // H3 南（东侧让给农田）
  columnAlongStreet(73, 'W', VY0 + 1, 33, ['cottage', 'house']);
  columnAlongStreet(76, 'E', VY0 + 1, 33, ['house', 'cottage']);
  columnAlongStreet(52, 'W', VY0 + 1, 22, ['cottage']);
  columnAlongStreet(54, 'E', VY0 + 1, 22, ['house']);
  columnAlongStreet(95, 'W', VY0 + 1, 40, ['cottage', 'house']);
  columnAlongStreet(97, 'E', VY0 + 1, 34, ['cottage']);

  // 补空：街区后方的空地再塞小院房（门朝最近的街，最多 3 格外的路）
  function nearestRoadSide(x, y, w, h) {
    const sides = ['N', 'S', 'W', 'E'];
    for (let d = 1; d <= 3; d += 1) {
      for (const side of sides) {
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
  for (let y = VY0 + 2; y < VY1 - 5; y += 1) {
    for (let x = VX0 + 2; x < VX1 - 5; x += 1) {
      if (infill >= 12) break;
      const w = 5 + Math.floor(rng() * 3);
      const h = 5 + Math.floor(rng() * 2);
      if (!rectFree(x, y, x + w - 1, y + h - 1)) continue;
      const side = nearestRoadSide(x, y, w, h);
      if (!side) continue;
      const target = side === 'N' ? [x + (w >> 1), y] : side === 'S' ? [x + (w >> 1), y + h - 1] :
        side === 'W' ? [x, y + (h >> 1)] : [x + w - 1, y + (h >> 1)];
      if (struct[I(target[0], target[1])] !== FREE) continue;
      const role = rng() < 0.6 ? 'cottage' : 'house';
      const b = buildBlock(x, y, w, h, rng() < 0.3 ? 'bricks' : 'planks', side, [role]);
      if (b) { infill += 1; x += w + 1; }
    }
  }

  // ---------------- 3. 村界围栏（实心）+ 院墙（尖桩） ----------------
  for (let x = VX0; x <= VX1; x++) { fenceCell(x, VY0, 'solid'); fenceCell(x, VY1, 'solid'); }
  for (let y = VY0; y <= VY1; y++) { fenceCell(VX0, y, 'solid'); fenceCell(VX1, y, 'solid'); }
  for (let y = H2[0]; y <= H2[1]; y++) {                       // 西门
    const i = I(VX0, y);
    if (struct[i] === FENCE) { struct[i] = FREE; family[i] = null; }
  }
  for (let x = V1[0]; x <= V1[1]; x++) {                       // 南门
    const i = I(x, VY1);
    if (struct[i] === FENCE) { struct[i] = FREE; family[i] = null; }
  }
  // 三块院子：菜园 + 木栅
  function yard(x0, y0, w, h) {
    for (let dy = 0; dy < h; dy++) {
      for (let dx = 0; dx < w; dx++) {
        const cx = x0 + dx, cy = y0 + dy;
        const i = I(cx, cy);
        if (struct[i] === FREE) { struct[i] = PLOT; terrain[i] = 'mossy'; }
      }
    }
    for (let dx = 0; dx < w; dx++) { fenceCell(x0 + dx, y0, 'picket'); fenceCell(x0 + dx, y0 + h - 1, 'picket'); }
    for (let dy = 0; dy < h; dy++) { fenceCell(x0, y0 + dy, 'picket'); fenceCell(x0 + w - 1, y0 + dy, 'picket'); }
    plots.push({ x: x0, y: y0, w, h });
  }
  yard(41, 14, 8, 8);
  yard(86, 15, 8, 8);

  // ---------------- 4. 广场集市 + 地块作物 ----------------
  const marketProps = [
    ['furniture:barrel_a', 68, 40], ['furniture:barrel_b', 69, 40],
    ['furniture:crate_a', 71, 40], ['furniture:crate_b', 72, 40],
    ['furniture:tablelong_side', 67, 47], ['furniture:diningchair_front', 67, 46],
    ['furniture:diningchair_back', 69, 50],
    ['furniture:atwood_candles', 66, 44], ['furniture:african_violet', 67, 39],
    ['furniture:water_plant', 76, 39], ['furniture:canister_a', 76, 51],
    ['furniture:barrel_a', 66, 51], ['furniture:crate_c', 77, 48],
    ['furniture:tablelong_side', 78, 44], ['furniture:diningchair_front', 78, 43],
    ['furniture:crate_d', 70, 42],
  ];
  for (const [id, x, y] of marketProps) addProp(id, x, y, 'market');
  for (const plot of plots) {
    for (let y = plot.y + 1; y < plot.y + plot.h - 1; y++) {
      for (let x = plot.x + 1; x < plot.x + plot.w - 1; x += 2) {
        if (struct[I(x, y)] !== PLOT) continue;      // 地块被房屋/道路占掉的部分不种
        if (rng() < 0.45) addProp(rng() < 0.5 ? 'furniture:water_plant' : 'furniture:african_violet', x, y, 'crop');
      }
    }
  }

  // ---------------- 5. 植被 ----------------
  const toRes = (it) => 'res://' + it.pieces[0].file;
  const grassFiles = assets.grass.map(toRes);
  const treeFiles = assets.trees.map(toRes);
  const debrisFiles = assets.debris.map(toRes);
  const grass = new Map(), trees = new Map(), debris = new Map();
  const pickFile = (arr) => arr[Math.floor(rng() * arr.length)];
  const BLOCKING = [WALL, DOOR, FENCE, ROAD, FLOOR, PLOT];
  function nearBlocking(x, y, radius) {
    for (let dy = -radius; dy <= radius; dy++) {
      for (let dx = -radius; dx <= radius; dx++) {
        const cx = x + dx, cy = y + dy;
        if (!inb(cx, cy)) continue;
        if (BLOCKING.includes(struct[I(cx, cy)])) return true;
      }
    }
    return false;
  }
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const i = I(x, y);
      if (struct[i] !== FREE || propGrid[i]) continue;
      const inVillage = x >= VX0 && x <= VX1 && y >= VY0 && y <= VY1;
      const treeRadius = inVillage ? 1 : 2;
      if (rng() < (inVillage ? 0.05 : 0.055) && !nearBlocking(x, y, treeRadius)) {
        trees.set(i, pickFile(treeFiles));
        continue;
      }
      if (rng() < (inVillage ? 0.55 : 0.3)) { grass.set(i, pickFile(grassFiles)); continue; }
      if (rng() < 0.012) debris.set(i, pickFile(debrisFiles));
    }
  }

  // ---------------- 6. 四邻变体 ----------------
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
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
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

  // ---------------- 7. 报告 ----------------
  const roleCount = {};
  for (const b of buildings) for (const role of b.rooms) roleCount[role] = (roleCount[role] || 0) + 1;
  const solidCount = (code) => {
    let n = 0;
    for (let i = 0; i < struct.length; i++) if (struct[i] === code) n += 1;
    return n;
  };
  const roomTotal = buildings.reduce((n, b) => n + b.rooms.length, 0);

  return {
    terrain, walls, props, doorRotations: doorRot, grass, trees, debris,
    reports: {
      errors, buildings, roleCount, plots, skipped, roomTotal, infill,
      bounds: { x0: VX0, x1: VX1, y0: VY0, y1: VY1 },
      counts: {
        walls: solidCount(WALL), doors: solidCount(DOOR), fences: solidCount(FENCE),
        roads: solidCount(ROAD), floors: solidCount(FLOOR), water: solidCount(WATER),
        plots: solidCount(PLOT), props: props.length,
        grass: grass.size, trees: trees.size, debris: debris.size,
      },
      villageX0,
    },
  };
}
