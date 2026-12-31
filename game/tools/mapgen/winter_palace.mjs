// game/tools/mapgen/winter_palace.mjs
// vol5《复仇者们》关卡生成器 → game/data/maps/winter_palace_01.json
// 源文档：doc/关卡说明/复仇者们/复仇者们剧本.md、doc/关卡说明/复仇者们/第五章修复施工单.md
//
// 分工（用户 2026-12-31 确认）：
//   · 地图几何 = **手工设计**，在真编辑器（game/tools/map_editor.html）里落盘并导出，
//     入库为 game/tools/mapgen/maps/winter_palace_01.map.json（只含 size/palette/layers/props/tints/door_rotations）。
//     地图设计预览见 doc/关卡说明/复仇者们/第五章地图设计预览_v6.png。
//   · 本脚本只生成**剧本 / 波次 / 单位 / 难度**，把上面的几何**合并**成单文件关卡 JSON。
// 用法：node game/tools/mapgen/winter_palace.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const OUT = path.join(gameDir, 'data', 'maps', 'winter_palace_01.json');
const GEOM_PATH = path.join(here, 'maps', 'winter_palace_01.map.json');
const INDEX_PATH = path.join(gameDir, 'data', 'mapgen', 'asset_index.json');

const GEOM = JSON.parse(fs.readFileSync(GEOM_PATH, 'utf8'));
const W = GEOM.size[0], H = GEOM.size[1], SEED = GEOM.seed || 20261231;
if (W !== 150 || H !== 50) throw new Error('winter_palace_01 地图几何尺寸应为 150×50，实际 ' + W + '×' + H);
const I = (x, y) => y * W + x;
const inb = (x, y) => x >= 0 && y >= 0 && x < W && y < H;

// ---------- 单位（8 名角色，用户 2026-12-31：A2 四人 + A5 四人；薇斯纳是敌方 BOSS 不是我方） ----------
// 出生点取地图设计 v6：A2 四人在西区侧门外（x 2..3 / y 36..39），A5 四人在东区正门内（x 146..147 / y 36..39）。
const players = [
  { unit_id: 1, config: 'vodyanitsa', cell: [2, 36] },   // 沃雅妮莎（A2）
  { unit_id: 2, config: 'yevgeniya', cell: [2, 38] },    // 萨拉（A2）
  { unit_id: 3, config: 'anisya', cell: [3, 37] },       // 安妮西娅（A2）
  { unit_id: 4, config: 'maxim', cell: [3, 39] },        // 马克西姆（A2）
  { unit_id: 5, config: 'prasatige', cell: [147, 36] },  // 帕拉萨提（A5）
  { unit_id: 6, config: 'jeremia', cell: [147, 38] },    // 车尔尼（A5）
  { unit_id: 7, config: 'semion', cell: [146, 37] },     // 西蒙（A5）
  { unit_id: 8, config: 'visage', cell: [146, 39] },     // 维萨戈（A5）
];
const A2_IDS = [1, 2, 3, 4];
const A5_IDS = [5, 6, 7, 8];

// 单位条目的 avatar/role/rank/main_weapon 从单位配置读（唯一真相：data/units/<config>.json），不在这里手写第二份。
function unitData(config) {
  const file = path.join(gameDir, 'data', 'units', config + '.json');
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}
function unitInfo(config) {
  const data = unitData(config);
  return { avatar: data.avatar || config, role: data.role || '', rank: data.rank || 'Normal',
    main_weapon: (data.equipment && data.equipment.main) || '' };
}
const UNITS = players.map((p) => ({ unit_id: p.unit_id, ...unitInfo(p.config), side: 'PLAYER', faction: 'ally',
  config: p.config, cell: p.cell }));

// ---------- 地图几何解码（刷怪带内挑落点 / 自检共用） ----------
const index = JSON.parse(fs.readFileSync(INDEX_PATH, 'utf8'));
const kindOf = new Map(index.assets.map((a) => [String(a.path).replace(/^res:\/\//, ''), a.kind]));
const decode = (rows) => {
  const out2 = [];
  for (const row of rows) {
    const r = [];
    for (const [n, v] of row) for (let k = 0; k < n; k += 1) r.push(v);
    out2.push(r);
  }
  return out2;
};
const tCells = decode(GEOM.layers.terrain);
const wCells = decode(GEOM.layers.walls);
const grCells = GEOM.layers.trees ? decode(GEOM.layers.trees) : null;
const propCells = new Set();
for (const p of GEOM.props) for (let dy = 0; dy < p.h; dy += 1) for (let dx = 0; dx < p.w; dx += 1) propCells.add(I(p.x + dx, p.y + dy));
const blocked = new Uint8Array(W * H);
let voidCells = 0;
for (let y = 0; y < H; y += 1) for (let x = 0; x < W; x += 1) {
  if (GEOM.palette.terrain[tCells[y][x]] === 'void') { blocked[I(x, y)] = 1; voidCells += 1; continue; }
  if (wCells[y][x] >= 0) {
    const k = kindOf.get(String(GEOM.palette.walls[wCells[y][x]]).replace(/^res:\/\//, '')) || 'OPEN';
    if (k === 'IMPASSABLE_COVER' || k === 'BLOCKER') blocked[I(x, y)] = 1;
  }
  if (grCells && grCells[y][x] >= 0) blocked[I(x, y)] = 1;
}
const floodFrom = (sx, sy) => {
  const seen = new Set([I(sx, sy)]);
  const q = [[sx, sy]];
  while (q.length) {
    const [cx, cy] = q.pop();
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = cx + dx, ny = cy + dy;
      if (!inb(nx, ny) || blocked[I(nx, ny)] || seen.has(I(nx, ny))) continue;
      seen.add(I(nx, ny)); q.push([nx, ny]);
    }
  }
  return seen;
};
const seen = floodFrom(players[0].cell[0], players[0].cell[1]);
const playerCells = new Set(players.map((p) => I(p.cell[0], p.cell[1])));

// ---------- 波次（成分照《复仇者们剧本.md》；触发 region_entered） ----------
// 刷怪区（用户 2026-12-30 口径，bug 6）：按波数在**各自战区内等宽切竖带**（垂直于推进方向）；
// 走进某带 → 立刻在该带内空格里刷出这一波；逐波清空后若有人已踩进下一带 → 下一次检查立刻连刷下一波。
//   西战区 A2：x 6..48 等分 2 带 → 第 1 波 x 6..27（22 列）/ 第 2 波 x 28..48（21 列）；（x 1..5 是我方出生区，不能开局就踩在带里）
//   东战区 A5：x 75..143 等分 3 带 → 第 3 波 x 121..143 / 第 4 波 x 98..120 / 第 5 波 x 75..97（各 23 列）；（x 144..149 是我方出生区）
// 决战（第 6 波）：前 5 波清空后刷 薇斯纳 Alter + 巴格拉米扬元帅（wave_cleared 5，坐标在中央广场）：
// 用户 2026-12-30 位置口径：薇斯纳与最上一排蜡烛齐平（y=18），元帅与上数第二排蜡烛齐平（y=24）；
// 同日追加：两位 BOSS 整体往右偏一格才对称为 x=63（(63,18)/(63,24)）。
const REGION_BANDS = {
  1: { x0: 6, x1: 27, y0: 26, y1: 48, units: A2_IDS },
  2: { x0: 28, x1: 48, y0: 26, y1: 48, units: A2_IDS },
  3: { x0: 121, x1: 143, y0: 26, y1: 48, units: A5_IDS },
  4: { x0: 98, x1: 120, y0: 26, y1: 48, units: A5_IDS },
  5: { x0: 75, x1: 97, y0: 26, y1: 48, units: A5_IDS },
};
function bandCells(id) {
  const b = REGION_BANDS[id];
  const cells = [];
  for (let y = b.y0; y <= b.y1; y += 1) for (let x = b.x0; x <= b.x1; x += 1) cells.push([x, y]);
  return cells;
}
function regionTrigger(id) {
  const b = REGION_BANDS[id];
  const trig = { type: 'region_entered', cells: bandCells(id), units: b.units.slice() };
  // 顺序闯关（用户 2026-12-30，bug 6）：第 N 波必须等第 N-1 波**清空**后才允许触发；
  // 提前站进下一带不会刷，上一波清空后已经站在带里的人立刻触发下一波。
  if (id > 1) trig.after_wave = id - 1;
  return trig;
}
// 带内挑落点（用户 2026-12-30 优化）：敌人在带内**纵向刷出**——排布垂直于我方推进方向（不是横排）。
// 规则：把该带里「实际可达的行」（y 有可站格的）当成一列，按槽位中心 (k+0.5)*n/count 均匀取行；
// 每人落在自己那一行里离「带中线列」最近的可站格（带内可达 / 非阻挡 / 无家具 / 非我方出生格）；
// 人多行少时（A5 带内可达区是走廊 7 行、第 3 波 9 人）同一行再就近并排一列。
const usedSpawn = new Set();
function bandSpawnCells(band, count) {
  const cands = [];
  for (let y = band.y0; y <= band.y1; y += 1) for (let x = band.x0; x <= band.x1; x += 1) {
    const i = I(x, y);
    if (blocked[i] || propCells.has(i) || playerCells.has(i) || !seen.has(i)) continue;
    cands.push([x, y]);
  }
  const rows = [...new Set(cands.map((c) => c[1]))].sort((a, b) => a - b);
  if (!rows.length) throw new Error('刷怪带内没有可站格：band ' + band.x0 + '..' + band.x1);
  const n = rows.length;
  const cx = (band.x0 + band.x1) / 2;
  const out = [];
  for (let k = 0; k < count; k += 1) {
    const slot = ((k + 0.5) * n) / count;
    const want = Math.min(n - 1, Math.max(0, Math.floor(slot + 0.5 - 1e-9)));
    // 行优先 want；该行满了就向上下最近的行扩散
    const order = rows.map((y, idx) => ({ y, idx })).sort((a, b) => (Math.abs(a.idx - want) - Math.abs(b.idx - want)) || (a.idx - b.idx));
    let pick = null;
    for (const row of order) {
      const inRow = cands.filter((c) => c[1] === row.y).sort((a, b) => (Math.abs(a[0] - cx) - Math.abs(b[0] - cx)) || (a[0] - b[0]));
      for (const c of inRow) { if (!usedSpawn.has(I(c[0], c[1]))) { pick = c; break; } }
      if (pick) break;
    }
    if (!pick) throw new Error('刷怪带内空格不足：band ' + band.x0 + '..' + band.x1 + ' 需要 ' + count + ' 格');
    usedSpawn.add(I(pick[0], pick[1]));
    out.push(pick);
  }
  return out;
}
// 每波只写「敌人成分」；落点由触发带内自动挑（一定落在带内空格）
const WAVE_SPECS = [
  { id: 1, units: ['fatui_line_infantry', 'fatui_line_infantry', 'fatui_line_infantry', 'fatui_biochemicals'] },
  { id: 2, units: ['fatui_towerguard', 'fatui_towerguard', 'fatui_7thguard_captain', 'fatui_7thguard_captain'] },
  { id: 3, units: ['fatui_line_infantry', 'fatui_line_infantry', 'fatui_line_infantry', 'fatui_line_infantry',
    'fatui_line_infantry', 'fatui_towerguard', 'fatui_towerguard', 'fatui_7thguard_captain', 'fatui_7thguard_captain'] },
  { id: 4, units: ['fatui_commander', 'fatui_biochemicals', 'fatui_biochemicals', 'fatui_biochemicals',
    'fatui_mutant', 'fatui_mutant', 'fatui_mutant'] },
  { id: 5, units: ['fatui_commissar', 'fatui_houndtrainer', 'fatui_meteorology',
    'fatui_ghost', 'fatui_ghost', 'fatui_ghost'] },
];
const waveDefs = WAVE_SPECS.map((spec) => {
  const spawns = bandSpawnCells(REGION_BANDS[spec.id], spec.units.length);
  return { id: spec.id, trigger: regionTrigger(spec.id), units: spec.units.map((cfg, i) => [cfg, spawns[i][0], spawns[i][1]]) };
});
// 第 6 波（决战）：元帅 / 薇斯纳 Alter 用**固定 unit_id**（101 / 102）—— 后续剧本演出动作
// （阿廖莎之死章：把薇斯纳逼退到地图最上边缘、元帅与薇斯纳从地图上方消失）按 id 引用这两个单位。
waveDefs.push({ id: 6, trigger: { type: 'wave_cleared', wave: 5 }, units: [
  // 用户 2026-12-30：薇斯纳 = 中侧正中间 x63 + 最上一排蜡烛 y18；元帅 = 中侧正中间 x63 + 上数第二排蜡烛 y24
  ['fatui_psychics_marshal', 63, 24, 101], ['Vesna_alter', 63, 18, 102],
] });
const WAVES = waveDefs.map((w) => ({ id: w.id, trigger: w.trigger, units: w.units.map(([cfg, x, y, uid]) => {
  const info = unitInfo(cfg);
  const entry = { avatar: info.avatar, role: info.role, side: 'ENEMY', faction: 'enemy', config: cfg, cell: [x, y],
    main_weapon: info.main_weapon, rank: info.rank };
  if (uid) entry.unit_id = uid;   // 仅剧本演出需要按 id 引用的单位（决战 BOSS）显式给 id
  return entry;
}) }));

// ---------- 剧本：逐段照《复仇者们剧本.md》解析 ----------
// 五部分（剧本 25-27 行）：战斗前 → A2 预备队 → A5 特勤队 → 对决灵能士兵与薇斯纳 → 阿廖莎之死（尾声）。
// 背景 / 音乐按剧本标注取；三张「地图」背景 = 战场本身（发 set_background '' 露出棋盘）。
// 说话人：剧本里是简称，这里按用户 2026-12-31 口径还原成「中文全称 + 剧本里出现过的全名」，
// 并接入头像表（game/scripts/ui/battle/story_view.gd 的 SPEAKER_ART）。
const SCRIPT_MD = path.join(gameDir, '..', 'doc', '关卡说明', '复仇者们', '复仇者们剧本.md');
const mdLines = fs.readFileSync(SCRIPT_MD, 'utf8').split(/\r?\n/);
const BG = {
  'Vesna_2.png': 'res://assets/ui/story/Vesna_2.png', // shared
  'Vodyanitsa_Alignment.png': 'res://assets/ui/story/Vodyanitsa_Alignment.png', // vol5
  'Vodyanitsa_Alignment_2.png': 'res://assets/ui/story/Vodyanitsa_Alignment_2.png', // vol5
  '左侧地图': '',
  '右侧地图': '',
  '中间地图': '',
  'Vesna_Alyosha.png': 'res://assets/ui/story/Vesna_Alyosha.png', // vol5
};
const MUSIC = {
  'call_to_action': 'res://assets/audio/call_to_action.ogg', // vol5
  'metal_and_steel': 'res://assets/audio/metal_and_steel.ogg', // shared
  'outpost': 'res://assets/audio/outpost.ogg', // vol5
  'lethal_assault': 'res://assets/audio/lethal_assault.ogg', // vol5
  'warlock': 'res://assets/audio/warlock.ogg', // vol5
};
// 简称 → 全称（用户 2026-12-31 提问答复：「中文全称 + 剧本里出现过的全名」）
const SPEAKER_FULL = {
  '沃雅妮莎': '沃雅妮莎',
  '薇斯纳': '薇斯纳·丝翠维莎',                 // 剧本原文全名（第 151 行）
  '萨拉': '叶甫格尼雅·萨拉耶夫九世',            // data/units/yevgeniya.json name
  '车尔尼': '耶利米亚·车尔尼四世',              // jeremia
  '安妮西娅': '安妮西娅·戈布诺夫四世',          // anisya（四世 = units name 唯一真相）
  '帕拉萨提': '帕拉萨提·诺维亚六世',            // prasatige
  '维萨戈': '维萨戈·彼得罗夫三世',              // visage
  '西蒙': '西蒙·爱格霍夫十三世',                // semion
  '马克西姆': '马克西姆·科兹耶夫十世',          // maxim
  '巴格拉米扬': '伊万·赫里斯托福罗维奇·巴格拉米扬元帅', // 剧本原文全名（第 151 行）
  '阿廖莎': '阿廖莎·林德贝克五世',              // alyosha
  '众人': '众人',                              // 无头像
};
function fullSpeaker(raw) {
  const name = String(raw).replace(/（不需要头像）$/, '').trim();
  if (!Object.prototype.hasOwnProperty.call(SPEAKER_FULL, name)) {
    throw new Error('剧本说话人没有全称映射：' + name + '（请在 SPEAKER_FULL 登记，并同步 StoryView.SPEAKER_ART）');
  }
  return SPEAKER_FULL[name];
}
function storyStepOf(rawLine) {
  const t = rawLine.trim();
  if (!t) return null;
  const bg = t.match(/^【背景：(.+?)】$/);
  if (bg) { return Object.prototype.hasOwnProperty.call(BG, bg[1]) ? { op: 'set_background', image: BG[bg[1]], transition: 'fade' } : null; }
  const mus = t.match(/^【音乐：(.+?)】$/);
  if (mus) { const p = MUSIC[mus[1]]; return p ? { op: 'bgm', path: p } : null; }
  const say = t.match(/^【([^】]+)】：(.*)$/);
  if (say) {
    return { op: 'say', speaker: fullSpeaker(say[1]), text: say[2], advance: 'click' };
  }
  if (t.startsWith('【')) {
    return { op: 'narrate', text: t.replace(/^【/, '').replace(/】$/, ''), advance: 'click' };
  }
  return { op: 'narrate', text: t, advance: 'click' };
}
// 舞台描述块（【...】且不是【背景：】/【音乐：】/【角色】：台词）——**不是台词，不进入游戏内文本**（用户 2026-12-31）。
// 支持跨多行（如剧本 150-151 行的【特效：地图上展开…元帅，与薇斯纳…】）；整块跳过，实际演出由剧本动作接入。
function isStageDirectionStart(t) {
  if (!t.startsWith('【')) return false;
  if (/^【(背景|音乐)：/.test(t)) return false;
  if (/^【[^】]+】：/.test(t)) return false;
  return true;
}
function storySteps(fromLine, toLine) {
  const out2 = [];
  for (let i = fromLine; i <= toLine; i += 1) {
    const raw = mdLines[i - 1] || '';
    const t = raw.trim();
    if (!t) continue;
    if (isStageDirectionStart(t)) {
      // 跨行描述块：一直吞到出现收尾 】 为止；单行描述也直接丢弃
      let j = i;
      let block = t;
      while (!block.endsWith('】') && j < toLine) {
        j += 1;
        block = (mdLines[j - 1] || '').trim();
      }
      i = j;
      continue;
    }
    const step = storyStepOf(raw);
    if (step) out2.push(step);
  }
  return out2;
}
const control = (ids) => ({ op: 'control_units', units: ids.slice() });
// 我方小队退场走位落点（地图中侧下方，广场南侧 (62,45) 一带；空地与可达已核对）
const SQUAD_EXIT_CELLS = [[62, 45], [61, 45], [63, 45], [60, 45], [64, 45], [62, 46], [61, 46], [63, 46]];
// 尾声演出（用户 2026-12-30 bug 10 答复）：「其他人走向地图中侧下方消失」——
// 8 名我方单位走到中侧下方，等走位播完后集体退场（remove_unit recycle=true = 不画 >> 标记、直接消失）。
// ⚠ wait 必须夹在走位与退场之间；退场 + objective_clear + level_clear 之间**不能有 wait**
//（否则退场后先跑一轮战斗推进会因 players_active==0 判负）。
function squadExitSteps() {
  const out2 = [];
  [...A2_IDS, ...A5_IDS].forEach((uid, i) => {
    out2.push({ op: 'move_unit', unit: uid, cell: SQUAD_EXIT_CELLS[i] });
  });
  out2.push({ wait: { type: 'time', seconds: 1.4 } });
  [...A2_IDS, ...A5_IDS].forEach((uid) => {
    out2.push({ op: 'remove_unit', unit: uid, recycle: true });
  });
  return out2;
}
const script = { version: 1, retry: 'chapter', idle_units: [], chapters: [
  { id: 'vol5_1_prelude', title: '复仇者们',
    steps: [...storySteps(31, 51), ...storySteps(53, 76), ...storySteps(78, 97),
      control(A2_IDS), { op: 'chapter_done' }] },
  { id: 'vol5_2_a2', title: 'A2 预备队',
    steps: [...storySteps(100, 101), ...storySteps(110, 116),
      control(A2_IDS),
      { op: 'objective_set', text: '击溃冬宫的守军' },
      { op: 'battle_start' },
      { wait: { type: 'wave_cleared', wave: 1 } },
      { wait: { type: 'wave_cleared', wave: 2 } },
      { op: 'chapter_done' }] },
  { id: 'vol5_3_a5', title: 'A5 特勤队',
    steps: [...storySteps(119, 120), ...storySteps(128, 135),
      control(A5_IDS),
      { wait: { type: 'wave_cleared', wave: 3 } },
      { wait: { type: 'wave_cleared', wave: 4 } },
      { wait: { type: 'wave_cleared', wave: 5 } },
      { op: 'chapter_done' }] },
  { id: 'vol5_4_merge', title: '汇合',
    steps: [...storySteps(138, 147), control([...A2_IDS, ...A5_IDS]), { op: 'chapter_done' }] },
  // 决战章（用户 2026-12-30 第 2 轮 bug 9）：不再「2 回合后自动撤军」——必须**击杀巴格拉米扬元帅**
  // （unit_dead 等待，按配置 id 匹配）才结束决战。
  // bug 9：元帅被击杀后**不显示尸体**（unit JSON death_visual="stand"）→ 小人立刻以【平常移动速度】
  // 沿寻路路径走到地图中部上边缘 (62,1)（stage_walk：视觉先行、普通速度、不瞬移）→ 消失（remove_unit recycle）。
  // 等 cell_reached 而不是固定 wait 秒数：距离取决于元帅阵亡位置。
  { id: 'vol5_5_boss', title: '灵能士兵与薇斯纳',
    // 用户 2026-12-31：
    //   · 原剧本 150-151 行【特效：地图上展开…元帅，与薇斯纳…】是**舞台描述不是台词**（storySteps 跳过【】描述块，不再进游戏文本）。
    //   · 实际接入演出：① 所有不在中央广场区域（x50..74 中央 25×50）的我方脚下出现灵能漩涡（psionic_vortex）→
    //     ② 等 1.2s 让玩家看清 → ③ 这些人被传送到广场中央下方（psionic_teleport；优先站 dest_cells、不足按离 anchor 最近补；
    //     落点必须在中央区域内、可走、未被占/道具）→ 镜头对准 BOSS 站位。方便接下来的 BOSS 战。
    //   · 用户 2026-12-30 位置口径（中央广场地标，见 map.json 家具道具）：
    //       薇斯纳   = 中侧正中间 x63（用户确认对称轴），与最上一排蜡烛齐平 y18（蜡烛 x60/64,y18）
    //       巴格拉米扬元帅 = 中侧正中间 x63，与上数第二排蜡烛齐平 y24（蜡烛 x60/64,y24）
    //       被传送的我方 = 中侧下方、与两个象棋桌（x53/x71,y38）大致齐平（差 ≤2 行）→ 两排 y37/y38，居中 x59..65（列 59/61/63/65）
    //     镜头：传送后先对准 BOSS（中心 (63,22)，覆盖 y18/24 两排），台词后转回战场（中心 (63,31)，同时框住元帅 y24 与我方 y37/38）。
    steps: [
      { op: 'psionic_vortex', area: [50, 0, 25, 50], side: 'PLAYER', effect: 'psionic_vortex' },
      { wait: { type: 'time', seconds: 1.2 } },
      { op: 'psionic_teleport', area: [50, 0, 25, 50], dest_area: [51, 1, 23, 48], side: 'PLAYER',
        dest_cells: [[59, 37], [61, 37], [63, 37], [65, 37], [59, 38], [61, 38], [63, 38], [65, 38]],
        anchor: [62, 38], face: 'north' },
      { op: 'camera', mode: 'focus', cells: [[56, 18], [70, 26]] },
      ...storySteps(150, 165),
      { op: 'camera', mode: 'focus', cells: [[56, 26], [70, 36]] },
      { wait: { type: 'unit_dead', config: 'fatui_psychics_marshal' } },
      { op: 'camera', mode: 'follow', unit: 101 },
      { op: 'move_unit', unit: 101, cell: [62, 1], stage_pose: true },
      { wait: { type: 'cell_reached', unit: 101, cell: [62, 1] } },
      { op: 'remove_unit', unit: 101, recycle: true },
      { op: 'camera', mode: 'stop' },
      { op: 'chapter_done' }] },
  // 阿廖莎之死（用户 2026-12-30 第 2 轮 bug 10 三条：
  //   (1) 阿廖莎出现后移动到薇斯纳 Alter 小人的**正下方 2 格**（相对锚点 relative_to=102, offset=[0,2]：
  //       薇斯纳的战中位置是动态的，剧本写不出绝对格）；
  //   (2) 阿廖莎背对镜头（face=north，朝北走=前进）、薇斯纳 Alter 正对镜头（face=south，朝南锁朝向往北退=后退），
  //       两个人一起后退到地图中部上方边缘（薇斯纳 (62,1)、阿廖莎 (62,3) 保持正下方 2 格），**不消失**；
  //   (3) 播放台词（原文 172 行起，182 行切到 CG 背景 Vesna_Alyosha.png）。
  // stage_walk：视觉先沿真实路径以普通速度走完（host.move_seconds 每格）再落逻辑格；wait cell_reached 等它；
  // pacing_enabled=false 的测试里立即落格。
  { id: 'vol5_6_after', title: '阿廖莎之死',
    steps: [...storySteps(168, 170),
      { op: 'spawn_unit', entry: { config: 'alyosha', side: 'PLAYER', cell: [62, 44], unit_id: 103 } },
      { op: 'camera', mode: 'follow', unit: 103 },
      { op: 'move_unit', unit: 103, relative_to: 102, offset: [0, 2] },
      { wait: { type: 'cell_reached', unit: 103, relative_to: 102, offset: [0, 2] } },
      { op: 'camera', mode: 'focus', cells: [[62, 1], [62, 3]] },
      { op: 'move_unit', unit: 102, cell: [62, 1], face: 'south', keep_facing: true },
      { op: 'move_unit', unit: 103, cell: [62, 3], face: 'north', keep_facing: true },
      { wait: { type: 'cell_reached', unit: 102, cell: [62, 1] } },
      { wait: { type: 'cell_reached', unit: 103, cell: [62, 3] } },
      ...storySteps(172, 188), { op: 'chapter_done' }] },
  // 尾声：我方其他人走向地图中侧下方并消失 → 结章通关。
  { id: 'vol5_7_epilogue', title: '尾声',
    steps: [...squadExitSteps(), { op: 'objective_clear' }, { op: 'level_clear' }, { op: 'chapter_done' }] },
] };

const out = {
  volume: 'vol5',
  id: 'winter_palace_01',
  version: 1,
  schema_version: 2,
  level_id: 'winter_palace_01',
  title: '复仇者们',
  size: [W, H],
  grid_size: [W, H],
  seed: SEED,
  palette: GEOM.palette,
  layers: GEOM.layers,
  props: GEOM.props,
  tints: GEOM.tints || { walls: {}, terrain: {} },
  door_rotations: GEOM.door_rotations || {},
  clear: { type: 'annihilation', gate: 'story_end' },
  units: UNITS,
  waves: WAVES,
  targets: [],
  difficulty: 'epic',
  player_units_source: 'party',
  required_units: players.map((p) => p.config),
  auto_units: [],
  regions: [],
  options: {},
  script,
  _comment: 'vol5 单文件关卡：150×50 三区（西 A2 50×25 / 中 广场 25×50 / 东 A5 75×25）；上方非战场 = 镂空 void 地形格。地图几何为手工设计（编辑器导出，见 tools/mapgen/maps/winter_palace_01.map.json，预览 doc/关卡说明/复仇者们/第五章地图设计预览_v6.png）；剧本/波次/单位由 game/tools/mapgen/winter_palace.mjs 合并生成，不要手改。',
};

// ---------- 自检（连通性 / 出生点 / 波次落点 / 带内落点） ----------
const unreachablePlayers = players.filter((p) => !seen.has(I(p.cell[0], p.cell[1])));
const unreachableWaves = [];
for (const w of WAVES) for (const u of w.units) if (!seen.has(I(u.cell[0], u.cell[1]))) unreachableWaves.push(String(w.id) + ':' + u.config + '@' + u.cell);
const blockersOnPlayers = players.filter((p) => blocked[I(p.cell[0], p.cell[1])]);
const propsOnPlayers = players.filter((p) => propCells.has(I(p.cell[0], p.cell[1])));
// 波次落点不能和我方出生点重合（digest 会把波次单位并入开局名单，重合就装配失败）
const waveOnPlayers = [];
for (const w of WAVES) for (const u of w.units) if (playerCells.has(I(u.cell[0], u.cell[1]))) waveOnPlayers.push(String(w.id) + ':' + u.config + '@' + u.cell);
// 第 1..5 波的敌人必须刷在自己的触发带内（用户 2026-12-30：走入刷怪区 → 立刻在该区域内刷出一批）
const waveOutsideBand = [];
for (const w of WAVES) {
  if (w.trigger.type !== 'region_entered') continue;
  const band = new Set(w.trigger.cells.map(([x, y]) => I(x, y)));
  for (const u of w.units) if (!band.has(I(u.cell[0], u.cell[1]))) waveOutsideBand.push(String(w.id) + ':' + u.config + '@' + u.cell);
}
if (unreachablePlayers.length || unreachableWaves.length || blockersOnPlayers.length || propsOnPlayers.length
    || waveOnPlayers.length || waveOutsideBand.length) {
  console.error('自检失败：', JSON.stringify({ unreachablePlayers, unreachableWaves, blockersOnPlayers, propsOnPlayers, waveOnPlayers, waveOutsideBand }));
  process.exit(1);
}
out._stats = {
  props: GEOM.props.length,
  doors: Object.keys(GEOM.door_rotations || {}).length,
  walls: GEOM.layers.walls.reduce((n, row) => n + row.reduce((m, e) => m + (e[1] >= 0 ? e[0] : 0), 0), 0),
  void_cells: voidCells,
  reachable: seen.size,
};
fs.writeFileSync(OUT, JSON.stringify(out, null, 2) + '\n', 'utf8');
console.log('[winter_palace] 写出 ' + path.relative(gameDir, OUT) + '：props=' + out._stats.props
  + ' walls=' + out._stats.walls + ' void=' + voidCells + ' reachable=' + seen.size);
console.log('[winter_palace] 单位 ' + UNITS.length + ' 人（A2 ' + A2_IDS.length + ' + A5 ' + A5_IDS.length
  + '）；波次 ' + WAVES.length + '（1..5 region_entered，6 wave_cleared 5）；难度 ' + out.difficulty);
