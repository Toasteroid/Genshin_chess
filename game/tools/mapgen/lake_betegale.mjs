// game/tools/mapgen/lake_betegale.mjs
// 贝特佳勒湖（vol2 / betegale_lake_01）地图生成器 —— **固定 seed，一次落盘冻结**。
//
// 用户口径（2026-12-07 三轮问答）：
//   · 90×60，雪原群系，中央一个巨大的湖泊（**只有浅水**，湖泊可以自由穿行）；
//   · 80 名幸存者的位置与死亡倒计时（8~16 大回合）**生成时 roll 好写进 JSON**，之后永不改变；
//   · 6 名装饰性巡逻线列军沿地图外围绕圈（路线固定在数据里）；
//   · 右下角 7×7 常驻撤离区；
//   · 地表稀疏断壁残垣（钢黑色墙）。
//
// 用法：
//   node game/tools/mapgen/lake_betegale.mjs            # 生成并写盘
//   node game/tools/mapgen/lake_betegale.mjs --verify   # 只核对：同 seed 必须逐字节复现
//
// 为什么是"生成一次然后冻结"：地图完成后位置即固定（地图.md），而 baseline/digest/对拍
// 都要求同一 seed 稳定复现 —— 运行期随机生成会让这一切不可能成立。

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { generateMap, exportMap, createRng, rleEncode } from './mapgen.mjs';
import { buildChapters } from './betegale_story.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const OUT = path.join(gameDir, 'data', 'maps', 'betegale_lake_01.json');

const WIDTH = 90;
const HEIGHT = 60;
const SEED = 20261207;
const LEVEL_ID = 'betegale_lake_01';
const VOLUME = 'vol2';

// 湖泊：中心偏上，上下左右各留 10 格左右（地图.md §1）
const LAKE = { polygon: [[18, 10], [72, 10], [72, 50], [18, 50]] };
// 撤离区：右下角 7×7
const EXIT_X = 82;
const EXIT_Y = 52;
const EXIT_SIZE = 7;

// ------------------------------------------------------------------ 工具

function readColors() {
  const file = path.join(gameDir, 'data', 'mapgen', 'tile_colors.json');
  return JSON.parse(fs.readFileSync(file, 'utf8')).colors;
}

/** 墙体 mask → atlas 标签（与 mapgen/village.mjs 同一套约定）。 */
function wallLabel(mask) {
  return 'r' + (3 - (mask >> 2)) + 'c' + (mask & 3);
}

function isInside(x, y) {
  return x >= 0 && y >= 0 && x < WIDTH && y < HEIGHT;
}

// ------------------------------------------------------------------ 小人外观
// 体型一共 5 种（naked_<type>），衣服素材按体型**分后缀**（<item>_<type>_<dir>.png），
// 所以「体型随机」必须与「衣服后缀」配对，否则整层贴图找不到、小人变裸。
// 下面这 8 件衣服是扫盘确认过 5 种体型全有的（其余 10 件缺某些体型）。
const BODY_TYPES = ['male', 'female', 'fat', 'hulk', 'thin'];
const APPAREL_ITEMS = ['shirtbasic', 'shirtbutton', 'vestplate', 'jacket', 'parka', 'duster', 'tribala', 'powerarmor'];
const HAIRS = ['afro', 'bob', 'braidbun', 'burgundy', 'curly', 'firestarter', 'flowy', 'gaston',
  'greasyswoop', 'long', 'mess', 'mohawk', 'mop', 'pigtails', 'princess', 'scat', 'scorpiontail',
  'senorita', 'shaved', 'spikes', 'topdog', 'troubadour', 'tuft', 'wavy'];
const HEADS = {
  male: ['male_average_normal', 'male_average_pointy', 'male_average_wide',
    'male_narrow_normal', 'male_narrow_pointy', 'male_narrow_wide'],
  female: ['female_average_normal', 'female_average_pointy', 'female_average_wide',
    'female_narrow_normal', 'female_narrow_pointy', 'female_narrow_wide'],
};
const HEADGEARS = ['', '', '', '', 'tuque', 'simplehelmet', 'advancedhelmet', 'bowlerhat', 'cowboyhat'];
const HAIR_TINTS = ['#2b1d14', '#3d2a1c', '#4a3122', '#6B4A2F', '#8C7A66', '#b39364', '#d9c08a', '#8f2f2f', '#4a4a4a', '#d8d2c6'];
const APPAREL_TINTS = ['#7A5B3A', '#5E5A54', '#3f4b5a', '#6b6f57', '#7d4a4a', '#4a5f6b', '#8a8050', '#5a4a6b', '#8d7a5c'];
const SKIN_TINTS = ['#F1D9C6', '#E8DCD0', '#d9b79a', '#c79a78', '#a8795a'];

/** 扫 res://assets/audio 下以 prefix 开头的音频，返回 res:// 路径数组（排序，保证可复现）。 */
function listAudio(prefix) {
  // here = game/tools/mapgen → 项目根是 game/
  const dir = path.resolve(here, '..', '..', 'assets', 'audio');
  return fs.readdirSync(dir)
    .filter((name) => name.startsWith(prefix) && /\.(ogg|mp3|wav)$/i.test(name))
    .sort()
    .map((name) => 'res://assets/audio/' + name);
}

function pick(rng, list) {
  return list[Math.floor(rng() * list.length)];
}

/** 一套自洽的小人外观：体型 → 性别 → 头型/衣服后缀全部按体型走。 */
function makePawn(rng, forcedType = null) {
  // forcedType：主角阿廖莎是男孩子，体型不随机（性别不能掷）；其余单位全随机。
  const type = forcedType || pick(rng, BODY_TYPES);
  const gender = type === 'female' ? 'female' : 'male';
  const apparel = pick(rng, APPAREL_ITEMS);
  const headgear = pick(rng, HEADGEARS);
  const skin = pick(rng, SKIN_TINTS);
  return {
    body: 'res://assets/ui/pawns/preset/bodies/naked_' + type,
    head: 'res://assets/ui/pawns/preset/heads/' + gender + '/' + pick(rng, HEADS[gender]),
    hair: 'res://assets/ui/pawns/preset/hairs/' + pick(rng, HAIRS),
    apparel: 'res://assets/ui/pawns/preset/apparel/' + apparel + '/' + apparel + '_' + type,
    headgear: headgear
      ? 'res://assets/ui/pawns/preset/apparel/' + headgear + '/' + headgear
      : '',
    tints: {
      hair: pick(rng, HAIR_TINTS),
      apparel: pick(rng, APPAREL_TINTS),
      head: skin,
      body: skin,
    },
    head_scale: 0.94 + rng() * 0.12,
  };
}

// ------------------------------------------------------------------ 生成

function build() {
  const colors = readColors();
  const map = generateMap({
    width: WIDTH,
    height: HEIGHT,
    seed: SEED,
    // 整张图一个雪原区域；湖单独给（generateMap 会把水系从区域里挖出来）
    regions: [{ biome: 'snow', polygon: [[0, 0], [WIDTH, 0], [WIDTH, HEIGHT], [0, HEIGHT]] }],
    lakes: [LAKE],
    colors,
  });

  // 「最深处是浅海，没有深海」：把所有深水格改成浅水（湖泊可自由穿行）。
  let deepFixed = 0;
  for (let i = 0; i < map.terrainNames.length; i++) {
    const name = map.terrainNames[i];
    if (name === 'waterdeepramp' || name === 'ocean') {
      map.terrainNames[i] = 'watershallowramp';
      deepFixed++;
    }
  }

  const exported = exportMap(map, { id: LEVEL_ID });
  const rng = createRng(SEED ^ 0x5eed);

  // ---------------- 断壁残垣：稀疏短墙（钢黑色墙），不挡湖心、不封撤离区
  const wallGrid = new Int32Array(WIDTH * HEIGHT).fill(-1);
  const wallPalette = [];
  const wallIndex = new Map();
  const isExit = (x, y) => x >= EXIT_X && y >= EXIT_Y && x < EXIT_X + EXIT_SIZE && y < EXIT_Y + EXIT_SIZE;
  const inLake = (x, y) => x >= LAKE.polygon[0][0] && x <= LAKE.polygon[1][0] &&
    y >= LAKE.polygon[0][1] && y <= LAKE.polygon[2][1];

  const wallCells = new Set();
  const wallCount = 34;
  for (let n = 0; n < wallCount; n++) {
    const x0 = 2 + Math.floor(rng() * (WIDTH - 6));
    const y0 = 2 + Math.floor(rng() * (HEIGHT - 6));
    const horizontal = rng() < 0.5;
    const length = 2 + Math.floor(rng() * 4);
    for (let s = 0; s < length; s++) {
      const x = horizontal ? x0 + s : x0;
      const y = horizontal ? y0 : y0 + s;
      if (!isInside(x, y) || inLake(x, y) || isExit(x, y)) continue;
      wallCells.add(y * WIDTH + x);
    }
  }
  const hasWall = (x, y) => isInside(x, y) && wallCells.has(y * WIDTH + x);
  for (const index of wallCells) {
    const x = index % WIDTH;
    const y = Math.floor(index / WIDTH);
    const mask = (hasWall(x, y - 1) ? 1 : 0) | (hasWall(x + 1, y) ? 2 : 0) |
      (hasWall(x, y + 1) ? 4 : 0) | (hasWall(x - 1, y) ? 8 : 0);
    const file = 'res://assets/ui/wall/compactedmachinery_atlas/' + wallLabel(mask) + '.png';
    if (!wallIndex.has(file)) {
      wallIndex.set(file, wallPalette.length);
      wallPalette.push(file);
    }
    wallGrid[index] = wallIndex.get(file);
  }
  exported.palette.walls = wallPalette;
  exported.layers.walls = rleEncode(WIDTH, HEIGHT, wallGrid);

  // ---------------- 出生点：阿廖莎在湖心
  const alyoshaCell = [Math.floor(WIDTH / 2), Math.floor(HEIGHT / 2)];

  // ---------------- 80 名幸存者：位置 + 死亡倒计时全部 roll 好落盘
  const units = [{
    unit_id: 1,
    config: 'alyosha',
    side: 'PLAYER',
    cell: alyoshaCell,
    avatar: 'Alyosha-strike',   // 头像/立绘不变（身份靠头像区分）
    // 主角**不随机**：外观用 data/units/alyosha.json 的原设（用户口径 2026-12-13）。
    // 武器也不覆盖：照搬 vol1 的预设（equipment.main = sniper_01）。写空字符串会把预设抹掉，
    // 选人界面就报「阿廖莎没有主武器」（用户 2026-12-13 报障）。
    // 本关移动力（用户口径 SPEED 36）：只覆盖 SPEED，不碰 MOTIVE（bigmap 注释里的坑）
    // 移动速度（2026-12-13 按「完美操作刚好救满 9 人」反算；士兵搬到身边后重算过一次）：
    //   · 一个大回合 2 AP，最多走 2×SPEED 格；
    //   · 第④章只需走到身边那名士兵旁（2 格）= 1 个大回合以内，幸存者倒计时基本不吃亏；
    //   · 80 名幸存者 dying_in 8~16 大回合，离撤离区 3~80 格（中位 44）。
    //   真实寻路 + Moore-Hodgson 最优排程：SPEED 7 → 最多 8 人；SPEED 8 → 刚好 9 人；
    //   SPEED 10/11 → 10 人（太松）；SPEED 36（最初的值）→ ≥13 人。
    level1_override: { SPEED: 8 },
    rank: 'Normal',
  }];
  const survivorCells = [];
  const idleUnits = [];
  const used = new Set([alyoshaCell[1] * WIDTH + alyoshaCell[0]]);
  const survivors = 80;
  let nextId = 2;
  let guard = 0;
  while (survivorCells.length < survivors && guard < 20000) {
    guard++;
    const x = 1 + Math.floor(rng() * (WIDTH - 2));
    const y = 1 + Math.floor(rng() * (HEIGHT - 2));
    const index = y * WIDTH + x;
    if (used.has(index) || wallCells.has(index) || isExit(x, y)) continue;
    // 幸存者不站在撤离区里，也不站在阿廖莎脚下
    used.add(index);
    survivorCells.push([x, y]);
  }
  // 注意：幸存者也必须列进 script.idle_units —— 行动轴只排除「死亡/离场/撤离/剧本待机」，
  // 倒地**不会**自动排除（vol1 的规则：倒地队友仍占槽位）。不标待机的话 80 个幸存者
  // 会在左侧行动轴各占一个空格子（真机截图 2026-12-13 用户报障）。
  for (const [x, y] of survivorCells) {
    const survivorId = nextId++;
    idleUnits.push(survivorId);
    units.push({
      unit_id: survivorId,
      config: 'fae_survivor',
      side: 'PLAYER',
      cell: [x, y],
      avatar: 'Alyosha-strike',   // 暂无同族平民立绘：先用阿廖莎同框（数据里显式写，避免空头像）
      // 外观**在这里 roll 一次就固化落盘**（和位置/倒计时一样）：运行期不再随机，
      // 同一 seed 重跑生成器逐字节一致（--verify 会挡住手改）。
      pawn: makePawn(rng),
      dying_in: 8 + Math.floor(rng() * 9), // 8..16 大回合
      rank: 'Normal',
    });
  }

  // ---------------- 6 名装饰性巡逻线列军：绕地图外圈的四条边
  const ring = [];
  for (let x = 2; x < WIDTH - 2; x++) ring.push([x, 2]);
  for (let y = 3; y < HEIGHT - 2; y++) ring.push([WIDTH - 3, y]);
  for (let x = WIDTH - 4; x >= 2; x--) ring.push([x, HEIGHT - 3]);
  for (let y = HEIGHT - 4; y >= 3; y--) ring.push([2, y]);
  const patrols = 6;
  for (let i = 0; i < patrols; i++) {
    const start = Math.floor((ring.length / patrols) * i);
    const [x, y] = ring[start];
    const patrolId = nextId++;
    idleUnits.push(patrolId);
    units.push({
      unit_id: patrolId,
      config: 'fatui_line_infantry',
      side: 'ENEMY',
      cell: [x, y],
      avatar: 'fatui_line_infantry',
      // 愚人众部队**不随机**：外观用 data/units/fatui_line_infantry.json 的原设
      rank: 'Normal',
      // 路线整圈写进数据：挡住就停（PatrolDriver 留痕），不穿人
      patrol: { path: ring, stride: 4, start },
    });
  }

  // ---------------- 阿廖莎身边的一名线列军（2026-12-13 用户要求）
  // 作用一：第④章「走到附近士兵旁按 F」不用再从湖心走到地图角上；
  // 作用二：红格标在**他四周 4 格**上，玩家一眼看出该站哪儿。
  // 他**不巡逻**（没有 patrol 段）也不占行动轴（进 idle_units），开战后也站在原地。
  const escortX = alyoshaCell[0];
  const escortY = alyoshaCell[1] + 3;
  const escortId = nextId++;
  idleUnits.push(escortId);
  units.push({
    unit_id: escortId,
    config: 'fatui_line_infantry',
    side: 'ENEMY',
    cell: [escortX, escortY],
    avatar: 'fatui_line_infantry',
    rank: 'Normal',
  });
  // 红格：他上下左右 4 格
  const MARK_CELLS = [
    [escortX, escortY - 1], [escortX + 1, escortY],
    [escortX, escortY + 1], [escortX - 1, escortY],
  ].filter(([x, y]) => isInside(x, y));

  // ---------------- 撤离区（右下角 7×7）
  const extraction = [];
  for (let y = EXIT_Y; y < EXIT_Y + EXIT_SIZE; y++) {
    for (let x = EXIT_X; x < EXIT_X + EXIT_SIZE; x++) {
      if (isInside(x, y)) extraction.push([x, y]);
    }
  }

  return {
    ...exported,
    volume: VOLUME,
    _comment: '贝特佳勒湖（vol2）：固定 seed 生成后冻结。位置/倒计时全部落盘，运行期不再随机。',
    _generator: 'game/tools/mapgen/lake_betegale.mjs',
    schema_version: 2,
    level_id: LEVEL_ID,
    title: '贝特佳勒湖（营救）',
    grid_size: [WIDTH, HEIGHT],
    player_units_source: 'fixed',
    required_units: ['alyosha'],
    auto_units: ['alyosha'],
    extraction,
    // BGM（用户 2026-12-13）：非战斗部分随机播 village 开头的任意一首，
    // 战斗（营救）部分随机播 fight 开头的任意一首。池子在这里扫盘写死，运行期只随机选。
    // BGM 走 vol1 的模型：由剧本里的 bgm 动作点播（池子在下面 buildChapters 里传进去），
    // 湖面金色流动遮罩（地图.md）：表现层读这个开关，浓度/流速也在数据里
    // 半透明 + 向心渐变：湖边几格保持原样，越往湖心越浓（浓度由离岸深度决定）
    water_overlay: { enabled: true, density: 0.45, flow_speed: 0.08 },

    // 结束条件（唯一判据）+ 评价档位 = 同一份数据（AGENTS §15.5 判例表「关卡结束条件」）
    // 营救型：救够 required 算通关；救到最高档就没必要再等，直接收摊。
    clear: {
      type: 'rescue',
      gate: 'battle_start',
      required: 3,
      tiers: [
        { rescued: 3, label: '通关' },
        { rescued: 6, label: '优秀' },
        { rescued: 9, label: '完美' },
      ],
    },
    restrictions: {
      alyosha: {
        actions: ['main_weapon_fire', 'sub_weapon_fire', 'melee_fire', 'emergent_medical'],
        skills: { only: ['alyosha_carry'] },
      },
    },
    units,
    // 剧本 9 章（数据源 = betegale_story.mjs）；巡逻线列军与幸存者都列进 idle_units → 不占行动轴。
    // markCells：第④章「按下 F」要亮的**红色格子** = 阿廖莎身边那名士兵四周 4 格。
    script: {
      version: 1,
      retry: 'chapter',
      idle_units: idleUnits,
      chapters: buildChapters({
        markCells: MARK_CELLS,
        bgmStory: listAudio('village'),
        bgmBattle: listAudio('fight'),
      }),
    },
    waves: [],
    targets: [],
    _stats: {
      survivors: survivorCells.length,
      patrols,
      walls: wallCells.size,
      deep_water_fixed: deepFixed,
      extraction: extraction.length,
    },
  };
}

// ------------------------------------------------------------------ 主流程

const verified = process.argv.includes('--verify');
const level = build();
const text = JSON.stringify(level);

if (verified) {
  const existing = fs.existsSync(OUT) ? fs.readFileSync(OUT, 'utf8') : '';
  if (existing !== text) {
    console.error('✗ 复现失败：同 seed 生成结果与落盘文件不一致（禁止手改地图文件）');
    console.error('  落盘 ' + existing.length + ' 字节 / 现算 ' + text.length + ' 字节');
    process.exit(1);
  }
  console.log('✓ 复现一致：' + OUT + '（' + (Buffer.byteLength(text) / 1024).toFixed(1) + 'KB）');
  process.exit(0);
}

fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, text, 'utf8');
console.log('地图 ' + WIDTH + '×' + HEIGHT + ' seed=' + SEED + ' -> ' + OUT);
console.log('  体积 ' + (Buffer.byteLength(text) / 1024).toFixed(1) + 'KB');
console.log('  地形 ' + level.palette.terrain.length + ' 种 / 幸存者 ' + level._stats.survivors +
  ' 名 / 巡逻 ' + level._stats.patrols + ' 名 / 墙 ' + level._stats.walls +
  ' 格 / 深水改浅 ' + level._stats.deep_water_fixed + ' 格 / 撤离 ' + level._stats.extraction + ' 格');
