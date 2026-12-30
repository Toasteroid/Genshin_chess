// game/tools/mapgen/vol4_trainground.mjs
// vol4《第一次军事演习·下》地图/关卡构建器：以 vol3 地图为底（地形一字不动），换队伍/假人/剧本。
// 源文档：doc/关卡说明/第一次军事演习-下/第一次军事演习剧本（下）.md（台词文本来源）
// 产物：game/data/maps/fairy_village_trainground_2.json（运行时唯一数据 = 单文件关卡 + script）
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.join(here, '..', '..', '..');
const MD_PATH = path.join(repoRoot, 'doc', '关卡说明', '第一次军事演习-下', '第一次军事演习剧本（下）.md');
const SRC_MAP = path.join(repoRoot, 'game', 'data', 'maps', 'fairy_village_trainground.json');
const OUT_MAP = path.join(repoRoot, 'game', 'data', 'maps', 'fairy_village_trainground_2.json');
const MV_LINES_PATH = path.join(repoRoot, 'doc', '关卡说明', '第一次军事演习-下', 'MV台词.md');

// MV 台词（MV台词.md 的 `台词：分.秒.毫秒~分.秒.毫秒：中文 /English` 行）→ 字幕时间轴（距视频开始秒数）。
// 台词不烘进视频：运行时由 StoryVideoPlayer 的 MvSubtitleOverlay 以视频开始为 0 时刻同步叠加。
function parseMvSeconds(token) {
  const parts = String(token).trim().split('.');
  if (parts.length !== 3) throw new Error('MV 时间格式非法：' + token);
  return Number(parts[0]) * 60 + Number(parts[1]) + Number(parts[2]) / 1000;
}

function parseSubtitleLines() {
  const raw = fs.readFileSync(MV_LINES_PATH, 'utf8').split(/\r?\n/);
  const out = [];
  for (const line of raw) {
    const m = line.match(/^台词[:：]\s*([\d.]+)\s*~\s*([\d.]+)[:：]\s*(.+?)\s*\/\s*(.+?)\s*$/);
    if (!m) continue;
    out.push({ from: parseMvSeconds(m[1]), to: parseMvSeconds(m[2]), cn: m[3].trim(), en: m[4].trim() });
  }
  if (out.length !== 10) throw new Error('MV 台词解析数量异常：' + out.length);
  return out;
}

const SPEAKERS = {
  '薇斯纳': '薇斯纳',
  '沃雅妮莎': '沃雅妮莎',
  '阿廖莎': '阿廖莎',
  '马克西姆': '马克西姆·科兹耶夫十世',
  '车尔尼': '耶利米亚·车尔尼四世',
  '西蒙': '西蒙·爱格霍夫十三世',
  '维萨戈': '维萨戈·彼得罗夫三世',
  '萨拉': '叶甫格尼雅·萨拉耶夫九世',
  '众人': '众人',
};
const BGM_FILES = { jovian_cycle: 'jovian_cycle', dont_freeze_up: 'dont_freeze_up', close_the_gates: 'close_the_gates', ceta: 'ceta', metal_and_steel: 'metal_and_steel' };
const BG_FILES = { 'settle_3.jpg': 'settle_3.jpg', 'settle_4.jpg': 'settle_4.jpg' };

const say = (speaker, text) => ({ op: 'say', speaker, text, advance: 'click' });
const narrate = (text) => ({ op: 'narrate', text, advance: 'click' });
const bg = (file) => ({ op: 'set_background', image: file ? 'res://assets/ui/story/' + BG_FILES[file] : '', transition: 'fade' });
const bgm = (name) => ({ op: 'bgm', path: 'res://assets/audio/' + BGM_FILES[name] + '.ogg' });
const objective = (text) => ({ op: 'objective_set', text });
const objectiveClear = () => ({ op: 'objective_clear' });
const wait = (data) => ({ wait: data });
const ec = (filters) => wait({
  type: 'event_count',
  kind: filters.kind,
  ...(filters.unit !== undefined ? { unit: filters.unit } : {}),
  ...(filters.other !== undefined ? { other: filters.other } : {}),
  ...(filters.text !== undefined ? { text: filters.text } : {}),
  ...(filters.text_prefix !== undefined ? { text_prefix: filters.text_prefix } : {}),
  ...(filters.tag !== undefined ? { tag: filters.tag } : {}),
  count: filters.count,
});
const spawn = (entry) => ({ op: 'spawn_unit', entry });
const removeUnit = (unit, recycle = true) => ({ op: 'remove_unit', unit, recycle });

// 要求行（源文档行号） → 等待链（unit = 关卡 unit_id：1 车尔尼 / 2 西蒙 / 3 维萨戈 / 4 萨拉 / 5 薇斯纳；假人 101..105）
const REQUIREMENT_WAITS = {
  24: [ec({ kind: 'SKILL', unit: 1, text: 'jeremia_net', count: 1 }), ec({ kind: 'ACTION', unit: 1, text: 'net', count: 1 })],
  // kind 名必须是 BattleEvent.kind_name() 的词：UNIT_DIED 的对外名字是 "DIED"（旧值 UNIT_DIED 永不命中 → 击杀假人后要求不通过，2026-12-27 用户报障）
  41: [ec({ kind: 'SKILL', unit: 2, text: 'semion_blink', count: 1 }), ec({ kind: 'DIED', unit: 102, count: 1 })],
  56: [ec({ kind: 'SKILL', unit: 3, text: 'visage_splitter', count: 1 }), ec({ kind: 'DAMAGE', unit: 3, other: 103, text: 'splitter:1', count: 1 })],
  62: [ec({ kind: 'SKILL', unit: 3, text: 'visage_headhunt', count: 1 }), ec({ kind: 'ACTION', unit: 3, text: 'headhunt', count: 1 })],
  69: [ec({ kind: 'SKILL', unit: 3, text: 'visage_flail', count: 1 }), ec({ kind: 'DAMAGE', unit: 3, other: 104, text_prefix: 'flail', count: 1 })],
  83: [ec({ kind: 'SKILL', unit: 4, text: 'yevgeniya_rob', count: 1 }), ec({ kind: 'ACTION', unit: 4, other: 105, text: 'rob_ok', count: 1 })],
  93: [ec({ kind: 'SKILL', unit: 4, text: 'yevgeniya_vanishing', count: 1 }), ec({ kind: 'ACTION', unit: 4, text: 'vanishing', count: 1 })],
};

export function buildVol4Script() {
  const lines = fs.readFileSync(MD_PATH, 'utf8').split(/\r?\n/);
  const lineOf = (n) => {
    if (n < 1 || n > lines.length) throw new Error('script md line out of range: ' + n);
    return lines[n - 1].trim();
  };
  const canonicalSpeaker = (raw) => {
    const name = raw.replace(/（.*?）/g, '').replace(/\(.*?\)/g, '').trim();
    if (!(name in SPEAKERS)) throw new Error('未知说话人：' + raw + ' → ' + name);
    return SPEAKERS[name];
  };
  const parseRange = (from, to) => {
    const out = [];
    for (let n = from; n <= to; n++) {
      const raw = lineOf(n);
      if (!raw) continue;
      if (/^-{3,}$/.test(raw) || raw === '--完--') continue;
      if (/^【注[:：]/.test(raw)) continue;
      if (/^【假人特殊要求[:：]/.test(raw)) continue;
      if (/^【剧本动作[:：]/.test(raw)) {
        if (n === 88) {
          out.push({ op: 'input_lock', on: true });
          out.push({ op: 'scripted_shot', flag: 'vol4_dodge_done', shots: [{ unit: 105, target: 4, force_miss: true, damage: 1 }] });
          out.push(wait({ type: 'flag', name: 'vol4_dodge_done' }));
          out.push({ op: 'input_lock', on: false });
        } else {
          throw new Error('未映射的剧本动作行：' + n + ' ' + raw);
        }
        continue;
      }
      let m = raw.match(/^【要求[:：](.*)】$/);
      if (m) {
        out.push(objective(m[1]));
        const waits = REQUIREMENT_WAITS[n];
        if (!waits) throw new Error('要求行没有等待映射：' + n + ' ' + raw);
        out.push(...waits.map((w) => JSON.parse(JSON.stringify(w))));
        out.push(objectiveClear());
        continue;
      }
      m = raw.match(/^【背景[:：](.*?)】$/);
      if (m) {
        out.push(bg(m[1]));
        continue;
      }
      m = raw.match(/^【BGM[:：](.*?)\.m4a(?:（.*）)?】$/);
      if (m) {
        out.push(bgm(m[1]));
        continue;
      }
      if (/^【切换为地图】$/.test(raw)) {
        out.push(bg(''));
        continue;
      }
      m = raw.match(/^【(.+?)】[:：](.*)$/);
      if (m) {
        out.push(say(canonicalSpeaker(m[1]), m[2]));
        continue;
      }
      if (/^【.*】$/.test(raw)) {
        throw new Error('未识别的标记行：' + n + ' ' + raw);
      }
      out.push(narrate(raw));
    }
    return out;
  };

  const chapters = [
    {
      id: 'vol4_1_prelude', title: '演习前·A5特勤队',
      steps: [bgm('jovian_cycle'), bg('settle_3.jpg'), ...parseRange(4, 12), bgm('dont_freeze_up'), bg(''), { op: 'chapter_done' }],
    },
    {
      id: 'vol4_2_jeremia', title: '车尔尼的训练',
      steps: [
        bgm('dont_freeze_up'),
        { op: 'control_units', units: [1] },
        // 假人放在训练场左半侧（x<=20），与右侧入口附近的我方 5 人分开（用户 2026-12-27：假人和角色放一起没看出来）
        // 101/103 为通用被动假人（HP6 不攻击）；102 西蒙专属反击假人（SHOOT 100%，3×1，正常闪避/防御链）
        spawn({ unit_id: 101, avatar: 'Alyosha', role: 'support', side: 'ENEMY', faction: 'enemy', config: 'vol4_training_dummy', cell: [19, 76], rank: 'Normal' }),
        ...parseRange(18, 27),
        removeUnit(101),
        { op: 'chapter_done' },
      ],
    },
    {
      id: 'vol4_3_semion', title: '西蒙的训练',
      steps: [
        bgm('dont_freeze_up'),
        { op: 'control_units', units: [2] },
        spawn({ unit_id: 102, avatar: 'Alyosha', role: 'support', side: 'ENEMY', faction: 'enemy', config: 'vol4_training_dummy_attack', cell: [19, 80], rank: 'Normal' }),
        ...parseRange(31, 48),
        removeUnit(102),
        { op: 'chapter_done' },
      ],
    },
    {
      id: 'vol4_4_visage', title: '维萨戈的训练',
      steps: [
        bgm('dont_freeze_up'),
        { op: 'control_units', units: [3] },
        // 维萨戈的两个假人横向分开且顺序符合交互流程（用户 2026-12-27 纠正）：维萨戈在右侧 (30,74)，先对「面前的假人」用【分裂人】
        // → 6 血被动假人 103 在右边靠近维萨戈 (20,74)；20 血专属假人 104 在它左边 (17,74)，之后用【颅具链枷】攻击它。
        // 104 为维萨戈专属假人（SHOOT 1%、不反击，只作为颅具链枷目标）
        spawn({ unit_id: 103, avatar: 'Alyosha', role: 'support', side: 'ENEMY', faction: 'enemy', config: 'vol4_training_dummy', cell: [20, 74], rank: 'Normal' }),
        spawn({ unit_id: 104, avatar: 'Alyosha', role: 'support', side: 'ENEMY', faction: 'enemy', config: 'vol4_training_dummy_visage', cell: [17, 74], rank: 'Normal' }),
        ...parseRange(52, 71),
        removeUnit(103),
        removeUnit(104),
        { op: 'chapter_done' },
      ],
    },
    {
      id: 'vol4_5_yevgeniya', title: '萨拉的训练',
      steps: [
        bgm('dont_freeze_up'),
        { op: 'control_units', units: [4] },
        // 萨拉专属假人（105）：HP20 / SHOOT 1% / 连发步枪+制式手枪 / 不反击；剧本第 88 行 scripted_shot（force_miss）开火一次
        spawn({ unit_id: 105, avatar: 'Alyosha', role: 'support', side: 'ENEMY', faction: 'enemy', config: 'vol4_training_dummy_sara', cell: [19, 82], rank: 'Normal' }),
        ...parseRange(75, 95),
        removeUnit(105),
        { op: 'chapter_done' },
      ],
    },
    {
      id: 'vol4_6_prebattle', title: '开战前',
      steps: [
        bgm('dont_freeze_up'),
        // 特训结束：交还全部 5 人的操作权（否则白名单停在最后一位受训者萨拉 [4]，开战后只有萨拉能动）
        { op: 'control_units', units: [1, 2, 3, 4, 5] },
        ...parseRange(99, 110),
        // 113-117 是玩家/敌方阵容清单（数据在 waves 里，不是台词）
        { op: 'battle_start' },
        { op: 'chapter_done' },
      ],
    },
    {
      id: 'vol4_7_battle', title: '演习战斗',
      steps: [
        bgm('close_the_gates'),
        objective('击退三波冬契军陪练部队'),
        wait({ type: 'wave_cleared', wave: 1 }),
        wait({ type: 'wave_cleared', wave: 2 }),
        wait({ type: 'wave_cleared', wave: 3 }),
        objectiveClear(),
        { op: 'chapter_done' },
      ],
    },
    {
      id: 'vol4_8_epilogue', title: '演习后',
      steps: [
        bgm('ceta'),
        bg('settle_3.jpg'),
        ...parseRange(124, 131),
        bg('settle_4.jpg'),
        ...parseRange(136, 148),
        // 用户 2026-12-27：仅在 MV 这一段 BGM 不循环（只播一遍，播完即止）。
        { ...bgm('metal_and_steel'), loop: false },
        { op: 'video', path: 'res://assets/video/vol4_mv.ogv', skippable: true, flag: 'vol4_mv_done', subtitles: parseSubtitleLines(),
          // 结尾报幕同样不压进视频（视频结尾段已是纯黑）：运行时按 MV 绝对时间叠 1920×1080 大理石字卡。
          ending: {
            start: 104.252, fade_in: 0.9, fade_out: 0.7,
            cards: [
              { texture: 'res://assets/video/ending/card1.png', in: 105.352, out: 111.552 },
              { texture: 'res://assets/video/ending/card2.png', in: 113.052, out: 121.152 },
            ],
          } },
        wait({ type: 'flag', name: 'vol4_mv_done' }),
        { op: 'level_clear' },
        { op: 'chapter_done' },
      ],
    },
  ];
  return { version: 1, retry: 'chapter', idle_units: [101, 102, 103, 104, 105], chapters };
}

export function buildVol4Map() {
  const base = JSON.parse(fs.readFileSync(SRC_MAP, 'utf8'));
  const map = JSON.parse(JSON.stringify(base));
  map.volume = 'vol4';
  map.id = 'fairy_village_trainground_2';
  map.level_id = 'fairy_village_trainground_2';
  map.title = '第一次军事演习·下';
  map._derived_from = 'fairy_village_trainground';
  map._comment = 'vol4 私有地图/关卡：由 vol3 地图（fairy_village_trainground）派生，地形/家具/门/波次一字不动；仅换我方队伍（A5 特勤队 5 人）与剧本。假人由剧本章节 spawn_unit 按章生成并在章末回收（101-105，训练场左半侧 x≤20，与我方 x≈30 一线分开）：101/103 通用被动假人 HP6；102 西蒙专属反击假人 SHOOT 100%（3×1，正常防御/闪避链）；104 维萨戈专属 20 血假人 SHOOT 1%（不反击，仅颅具链枷目标）；105 萨拉专属 20 血持枪假人 SHOOT 1%（不反击）。维萨戈章 6 血假人 103 在右 (20,74) 靠近维萨戈、20 血假人 104 在左 (17,74)，同排横向分开（先分裂人打 103、后颅具链枷打 104）。特训期间 control_units 只允许操作被特训者。';
  map.units = [
    { unit_id: 1, avatar: 'Jeremia', role: 'support', side: 'PLAYER', faction: 'ally', config: 'jeremia', cell: [30, 76], main_weapon: 'sword_01', rank: 'Normal' },
    { unit_id: 2, avatar: 'Semion', role: 'shield', side: 'PLAYER', faction: 'ally', config: 'semion', cell: [31, 80], main_weapon: 'burst_rifle', rank: 'Normal' },
    { unit_id: 3, avatar: 'Visage-strike', role: 'strike', side: 'PLAYER', faction: 'ally', config: 'visage', cell: [30, 74], main_weapon: 'sword_01', rank: 'Normal' },
    { unit_id: 4, avatar: 'Yevgeniya', role: 'support', side: 'PLAYER', faction: 'ally', config: 'yevgeniya', cell: [31, 82], main_weapon: 'sword_01', rank: 'Normal' },
    { unit_id: 5, avatar: 'Vesna-strike', role: 'strike', side: 'PLAYER', faction: 'ally', config: 'vesna', cell: [32, 77], main_weapon: 'sniper_01', rank: 'Normal' },
  ];
  map.required_units = ['jeremia', 'semion', 'visage', 'yevgeniya', 'vesna'];
  map.auto_units = [];
  map.targets = [];
  map.difficulty = 'hard';
  map.clear = { type: 'annihilation', gate: 'story_end' };
  map.script = buildVol4Script();
  if (map._stats && typeof map._stats === 'object') {
    map._stats = { derived_from: 'fairy_village_trainground', training_dummies: 5, waves: 3 };
  }
  return map;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const map = buildVol4Map();
  fs.writeFileSync(OUT_MAP, JSON.stringify(map, null, 2) + '\n', 'utf8');
  const s = map.script;
  console.log('wrote', OUT_MAP);
  console.log('chapters:', s.chapters.map((c) => c.id + '(' + c.steps.length + ')').join(' '));
  const total = s.chapters.reduce((n, c) => n + c.steps.length, 0);
  console.log('total steps', total, 'idle_units', JSON.stringify(s.idle_units));
}
