// game/tools/mapgen/make_fairy_trainground.mjs
// vol3 私有地图/关卡 fairy_village_trainground：从 vol1 fairy_village_01 派生（vol1 一字不动）。
// 改动：左下角平整为训练场（尖桩栅栏 + 右侧入口）、旁边 3 块农田；第 9 近卫军训练假人/靶标；3 波敌人 + 军事演习；空剧本（T10 填）。
// 用法：node game/tools/mapgen/make_fairy_trainground.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { rleEncode } from './mapgen.mjs';
import { buildTraingroundScript } from './trainground_script.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const SRC = path.join(gameDir, 'data', 'maps', 'fairy_village_01.json');
const OUT = path.join(gameDir, 'data', 'maps', 'fairy_village_trainground.json');
const W = 115, H = 90;
const I = (x, y) => y * W + x;
const inb = (x, y) => x >= 0 && y >= 0 && x < W && y < H;
const src = JSON.parse(fs.readFileSync(SRC, 'utf8'));
const out = JSON.parse(JSON.stringify(src));

// ---------- decode source layers ----------
function decode(rows) {
  const cells = new Int32Array(W * H).fill(-1);
  for (let y = 0; y < H; y++) {
    let x = 0;
    for (const [count, value] of (rows[y] || [])) {
      for (let k = 0; k < count; k++) { if (x < W) cells[I(x, y)] = value; x++; }
    }
  }
  return cells;
}
const layers = {};
for (const k of ['terrain', 'grass', 'trees', 'debris', 'walls']) layers[k] = decode(src.layers[k]);

function idxOf(layer, name) {
  let i = out.palette[layer].indexOf(name);
  if (i < 0) { i = out.palette[layer].length; out.palette[layer].push(name); }
  return i;
}
function rimKey(x, y) { return String(I(x, y)); }
function clearCell(x, y) {
  if (!inb(x, y)) return;
  const i = I(x, y);
  layers.trees[i] = -1; layers.debris[i] = -1; layers.grass[i] = -1;
}
function clearWall(x, y) {
  if (!inb(x, y)) return;
  const i = I(x, y);
  layers.walls[i] = -1;
  delete out.tints.walls[rimKey(x, y)];
}

// ---------- 1. 左下角平整（x 3..39, y 52..88） ----------
const FLAT = { x0: 3, x1: 39, y0: 52, y1: 88 };
const soil = idxOf('terrain', 'soil');
const soilrich = idxOf('terrain', 'soilrich');
for (let y = FLAT.y0; y <= FLAT.y1; y++) {
  for (let x = FLAT.x0; x <= FLAT.x1; x++) {
    const i = I(x, y);
    layers.terrain[i] = soil;
    layers.grass[i] = -1; layers.trees[i] = -1; layers.debris[i] = -1;
    layers.walls[i] = -1;
    delete out.tints.walls[rimKey(x, y)];
    delete out.tints.terrain[rimKey(x, y)];
  }
}

// ---------- 2. 栅栏工具 ----------
function picketIdx(label) { return idxOf('walls', 'res://assets/ui/fence/Picket_Planks/' + label + '.png'); }
function labelOfMask(mask) { return 'r' + (3 - (mask >> 2)) + 'c' + (mask & 3); }
function addFenceRing(x0, y0, x1, y1, gap = []) {
  const gapSet = new Set(gap.map(([x, y]) => x + ',' + y));
  const cells = [];
  for (let x = x0; x <= x1; x++) {
    for (const y of [y0, y1]) if (!gapSet.has(x + ',' + y)) cells.push([x, y]);
  }
  for (let y = y0 + 1; y < y1; y++) {
    for (const x of [x0, x1]) if (!gapSet.has(x + ',' + y)) cells.push([x, y]);
  }
  const set = new Set(cells.map(([x, y]) => x + ',' + y));
  for (const [x, y] of cells) {
    let mask = 0;
    if (set.has(x + ',' + (y - 1))) mask |= 1; // N
    if (set.has((x + 1) + ',' + y)) mask |= 2; // E
    if (set.has(x + ',' + (y + 1))) mask |= 4; // S
    if (set.has((x - 1) + ',' + y)) mask |= 8; // W
    const i = I(x, y);
    layers.walls[i] = picketIdx(labelOfMask(mask));
    out.tints.walls[rimKey(x, y)] = '#c49a5f';
    layers.trees[i] = -1; layers.debris[i] = -1; layers.grass[i] = -1;
  }
}

// ---------- 3. 训练场围栏（右侧入口 y=76..78 三格缺口） ----------
const FIELD = { x0: 6, y0: 61, x1: 34, y1: 85 };
const GATE = [[34, 76], [34, 77], [34, 78]];
addFenceRing(FIELD.x0, FIELD.y0, FIELD.x1, FIELD.y1, GATE);

// ---------- 4. 农田（训练场旁 3 块，soilrich + 作物 + 尖桩围栏） ----------
const cropNames = ['cornplanta', 'potatoplant', 'riceplanta', 'strawberryplant', 'cottonplant', 'hopsplanta', 'devilstrand', 'smokeleafplanta'];
const cropIdx = cropNames.map((n) => {
  let k = out.palette.grass.findIndex((p) => String(p).includes(n));
  if (k < 0) k = idxOf('grass', 'res://assets/ui/plant/' + n + '/grass'); // fallback（正常不会走到）
  return k;
});
const plots = [
  { x0: 34, y0: 54, x1: 39, y1: 59, seed: 1 },
  { x0: 35, y0: 80, x1: 39, y1: 84, seed: 2 },
  { x0: 10, y0: 53, x1: 16, y1: 57, seed: 3 },
];
for (const p of plots) {
  for (let y = p.y0 + 1; y < p.y1; y++) {
    for (let x = p.x0 + 1; x < p.x1; x++) {
      const i = I(x, y);
      layers.terrain[i] = soilrich;
      layers.trees[i] = -1; layers.debris[i] = -1;
      layers.grass[i] = ((x * 7 + y * 13 + p.seed * 5) % 5 === 0) ? -1 : cropIdx[(x * 3 + y * 5 + p.seed) % cropIdx.length];
    }
  }
  addFenceRing(p.x0, p.y0, p.x1, p.y1);
}

// ---------- 5. 全身掩体木墙（居高临下训练：训练场中部竖直 3 格） ----------
for (const [x, y, mask] of [[22, 77, 4], [22, 78, 5], [22, 79, 1]]) {
  const i = I(x, y);
  layers.walls[i] = idxOf('walls', 'res://assets/ui/wall/wall_atlas_planks/' + labelOfMask(mask) + '.png');
  out.tints.walls[rimKey(x, y)] = '#b8863f';
  layers.trees[i] = -1; layers.debris[i] = -1; layers.grass[i] = -1;
}

// ---------- 6. props：移除旧靶标与平整区家具；加入 11 个新靶标 ----------
const targetTemplate = src.props.find((p) => p.item === 'furniture:target');
const props = src.props.filter((p) => {
  if (p.item === 'furniture:target') return false;
  if (p.x >= FLAT.x0 && p.x <= FLAT.x1 && p.y >= FLAT.y0 && p.y <= FLAT.y1) return false;
  return true;
});
const targetCells = [];
const addTarget = (x, y) => targetCells.push([x, y]);
// 安妮西娅：近战 T1 / 翔坠 T2
addTarget(29, 74); addTarget(30, 73);
// 大风车：正前方两侧各 4 个（y=73/75, x=24..27）
for (const y of [73, 75]) for (const x of [24, 25, 26, 27]) addTarget(x, y);
// 阿廖莎：瞄准靶标
addTarget(27, 78);
targetCells.sort((a, b) => (a[1] - b[1]) || (a[0] - b[0]));
for (const [x, y] of targetCells) {
  props.push({
    item: 'furniture:target', layer: 'furniture', x, y, w: 1, h: 1, rotated: 0,
    kind: 'OPEN', tint: null, pieces: JSON.parse(JSON.stringify(targetTemplate.pieces)),
  });
}

// ---------- 7. 关卡数据：units / waves / targets / spawns / clear / script ----------
const wavesSpec = [
  { id: 1, trigger: { type: 'flow_start' }, units: [
    ['fatui_line_infantry', 6, 5, 'Normal'], ['fatui_line_infantry', 9, 7, 'Normal'], ['fatui_line_infantry', 12, 5, 'Normal'],
    ['fatui_guerrilla', 15, 7, 'Normal'], ['fatui_guerrilla', 18, 5, 'Normal'], ['fatui_guerrilla', 10, 10, 'Normal'],
    ['fatui_7thguard_captain', 12, 8, 'Elite'],
  ]},
  { id: 2, trigger: { type: 'wave_cleared', wave: 1 }, units: [
    ['fatui_7thguard_arsonist', 8, 9, 'Elite'], ['fatui_7thguard_arsonist', 14, 7, 'Elite'],
    ['fatui_7thguard_arsonist', 17, 11, 'Elite'], ['fatui_mutant', 10, 13, 'Normal'], ['fatui_mutant', 4, 9, 'Normal'],
  ]},
  { id: 3, trigger: { type: 'wave_cleared', wave: 2 }, units: [
    ['fatui_towerguard', 7, 11, 'Elite'], ['fatui_ghost', 13, 11, 'Elite'],
    ['fatui_ghost', 18, 11, 'Elite'], ['fatui_blizzard_artillery', 16, 9, 'Elite'],
  ]},
];
const waveMeta = {
  fatui_line_infantry: { role: 'strike', avatar: 'fatui_line_infantry' },
  fatui_guerrilla: { role: 'support', avatar: 'fatui_guerrilla' },
  fatui_7thguard_captain: { role: 'shield', avatar: 'fatui_7thguard_captain' },
  fatui_7thguard_arsonist: { role: 'strike', avatar: 'fatui_7thguard_arsonist' },
  fatui_mutant: { role: 'strike', avatar: 'fatui_mutant' },
  fatui_towerguard: { role: 'shield', avatar: 'fatui_towerguard' },
  fatui_ghost: { role: 'support', avatar: 'fatui_ghost' },
  fatui_blizzard_artillery: { role: 'strike', avatar: 'fatui_blizzard_artillery' },
};
const waves = wavesSpec.map((w) => ({
  id: w.id,
  trigger: w.trigger,
  units: w.units.map(([config, x, y, rank]) => ({
    avatar: waveMeta[config].avatar,
    role: waveMeta[config].role,
    side: 'ENEMY', faction: 'enemy', config, cell: [x, y],
    main_weapon: 'fatui_rifle', rank,
    start_hediffs: ['military_exercise'],
  })),
}));

const party = [
  [1, 'maxim', 30, 76, 'sword_01', 'Maxim', 'strike'],
  [2, 'alyosha', 31, 80, 'sniper_01', 'Alyosha-strike', 'strike'],
  [3, 'anisya', 30, 74, 'sword_01', 'Anisya', 'strike'],
  [4, 'prasatige', 31, 82, 'sword_01', 'Prasatige-shield', 'shield'],
  [5, 'vesna', 32, 77, 'sniper_01', 'Vesna-strike', 'strike'],
];
const units = party.map(([unit_id, config, x, y, main_weapon, avatar, role]) => ({
  unit_id, avatar, role, side: 'PLAYER', faction: 'ally', config, cell: [x, y], main_weapon, rank: 'Normal',
}));
const enemyDummy = (unit_id, x, y, extra = {}) => ({
  unit_id, avatar: 'fatui_line_infantry', role: 'strike', side: 'ENEMY', faction: 'enemy',
  config: 'fatui_line_infantry', cell: [x, y], main_weapon: 'fatui_rifle', rank: 'Normal', ...extra,
});
// 3 个地形战术假人（HP1，排成一行 y=80，间隔 1 空位）
units.push(enemyDummy(6, 29, 80, { level1_override: { HP: 1 } }));
units.push(enemyDummy(7, 27, 80, { level1_override: { HP: 1 } }));
units.push(enemyDummy(8, 25, 80, { level1_override: { HP: 1 } }));
// 1 个全身掩体后假人（HP4，在 x=22 木墙后）
units.push(enemyDummy(9, 20, 78));
// 4 个 2×2 射击假人（HP4）
units.push(enemyDummy(10, 27, 82));
units.push(enemyDummy(11, 28, 82));
units.push(enemyDummy(12, 27, 83));
units.push(enemyDummy(13, 28, 83));
// 5 个倒地假人（PLAYER，血脉相连训练）
for (const [idx, [x, y]] of [[14, [30, 81]], [15, [31, 81]], [16, [32, 81]], [17, [30, 82]], [18, [32, 82]]]) {
  units.push({
    unit_id: idx, avatar: 'Alyosha', role: 'support', side: 'PLAYER', faction: 'ally',
    config: 'training_dummy', cell: [x, y], rank: 'Normal', dying_in: 99,
  });
}
// 1 个撬棍训练假人（HP5，抗住 4 伤害后仍存活被击退；20? -> id19）
units.push(enemyDummy(19, 29, 76, { level1_override: { HP: 5 } }));

const dummyIds = units.filter((u) => u.unit_id >= 6).map((u) => u.unit_id);

const targets = targetCells.map(([x, y]) => ({ cell: [x, y], hp: 1 }));
const spawns = [];
for (const u of units) spawns.push({ config: u.config, side: u.side, faction: u.faction, wave: 0, cell: u.cell });
for (const w of waves) for (const u of w.units) spawns.push({ config: u.config, side: u.side, faction: u.faction, wave: w.id, cell: u.cell });

out.id = 'fairy_village_trainground';
out.volume = 'vol3';
out.level_id = 'fairy_village_trainground';
out.title = '第一次军事演习·上';
// T12 高难度标记：关卡 JSON 顶层字段驱动选关红卡/发光、选人警告、敌情简报按钮；BGM 区分由本关剧本 bgm 数据声明。
out.difficulty = 'hard';
out._comment = 'vol3 私有地图/关卡：由 fairy_village_01 派生（vol1 一字不动）。左下角为尖桩栅栏训练场（右侧入口）与农田；靶标/假人/三波敌军（全员军事演习）。剧本在 T10 填入；T12 高难度 difficulty=hard。';
out._derived_from = 'fairy_village_01';
out.grid_size = [W, H];
out.size = [W, H];
out.layers = {
  terrain: rleEncode(W, H, layers.terrain),
  grass: rleEncode(W, H, layers.grass),
  trees: rleEncode(W, H, layers.trees),
  debris: rleEncode(W, H, layers.debris),
  walls: rleEncode(W, H, layers.walls),
};
out.props = props;
out.units = units;
out.waves = waves;
out.targets = targets;
out.spawns = spawns;
out.clear = { type: 'annihilation', gate: 'story_end' };
out.player_units_source = 'party';
out.required_units = ['maxim', 'alyosha', 'anisya', 'prasatige', 'vesna'];
out.auto_units = ['maxim', 'alyosha', 'anisya'];
out.script = buildTraingroundScript();
out.script.idle_units = dummyIds;
out._comment = 'vol3 私有地图/关卡：由 fairy_village_01 派生（vol1 一字不动）。左下角为尖桩栅栏训练场（右侧入口）与农田；靶标/假人/三波敌军（全员军事演习）；上篇完整剧本章节见 script（T10）。';
delete out.regions;
out.regions = [];
out.options = out.options || {};
out._stats = {
  derived_from: 'fairy_village_01',
  training_field: { x0: FIELD.x0, y0: FIELD.y0, x1: FIELD.x1, y1: FIELD.y1, gate_y: [76, 77, 78] },
  farms: plots,
  targets: targetCells.length,
  dummies: dummyIds.length,
  waves: waves.length,
};

fs.writeFileSync(OUT, JSON.stringify(out), 'utf8');
console.log('wrote', OUT, (fs.statSync(OUT).size / 1024).toFixed(1) + 'KB', 'units', units.length, 'dummies', dummyIds.length, 'targets', targets.length, 'waves', waves.map((w) => w.units.length).join('/'));
