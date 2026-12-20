// game/tools/mapgen/trainground_script.mjs
// vol3《第一次军事演习·上》上篇剧本构建器：从剧本文档逐行转成单文件关卡 script JSON。
// 约定：源文档是台词文本来源；生成结果（data/maps/fairy_village_trainground.json 的 script 段）是运行时唯一数据。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.join(here, '..', '..', '..');
const MD_PATH = path.join(repoRoot, 'doc', '关卡说明', '第一次军事演习-上', '第一次军事演习剧本（上）.md');

const SPEAKERS = {
  '薇斯纳': '薇斯纳',
  '沃雅妮莎': '沃雅妮莎',
  '阿廖莎': '阿廖莎',
  '马克西姆': '马克西姆·科兹耶夫十世',
  '安妮西娅': '安妮西娅·戈布诺夫五世',
  '帕拉萨提': '帕拉萨提·诺维亚六世',
  '众人': '众人',
  '薇斯纳&安妮西娅': '薇斯纳&安妮西娅',
};
const BGM_FILES = { 'jovian_cycle': 'jovian_cycle', 'close_the_gates': 'close_the_gates', 'ceta': 'ceta' };
const BG_FILES = {
  'Vodyanitsa_novel.png': 'Vodyanitsa_novel.png',
  'settle_1.jpg': 'settle_1.jpg',
  'settle_2.jpg': 'settle_2.jpg',
};

const say = (speaker, text) => ({ op: 'say', speaker, text, advance: 'click' });
const narrate = (text) => ({ op: 'narrate', text, advance: 'click' });
const bg = (file) => ({
  op: 'set_background',
  image: file ? 'res://assets/ui/story/' + BG_FILES[file] : '',
  transition: 'fade',
});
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
  ...(filters.tag !== undefined ? { tag: filters.tag } : {}),
  count: filters.count,
});

// 10 条要求：源文档行号 → 等待链（T6 映射；unit/other 是关卡 unit_id，数字）
const REQUIREMENT_WAITS = {
  125: [ec({ kind: 'TARGET_DESTROYED', unit: 3, tag: 'melee', count: 1 })],
  139: [ec({ kind: 'TARGET_DESTROYED', unit: 3, tag: 'anisya_slam', count: 1 })],
  147: [ec({ kind: 'TARGET_DESTROYED', unit: 3, tag: 'anisya_whirlwind', count: 8 })],
  163: [
    ec({ kind: 'SKILL', unit: 2, text: 'alyosha_aim', count: 1 }),
    ec({ kind: 'TARGET_DESTROYED', unit: 2, count: 1 }),
  ],
  170: [ec({ kind: 'DAMAGE', unit: 2, text: 'terrain_push', count: 3 })],
  177: [
    ec({ kind: 'SKILL', unit: 2, text: 'alyosha_high_ground', count: 1 }),
    ec({ kind: 'ACTION', unit: 2, other: 9, text: 'attack', count: 1 }),
  ],
  188: [ec({ kind: 'ACTION', unit: 1, other: 19, tag: 'maxim_crowbar', count: 1 })],
  205: [ec({ kind: 'ACTION', unit: 1, other: 5, tag: 'maxim_middle_finger', count: 1 })],
  224: [ec({ kind: 'EVACUATED', other: 4, text: 'assist_retreat', count: 5 })],
  232: [
    { op: 'input_lock', on: true },
    {
      op: 'scripted_shot',
      flag: 'vol3_retaliate_done',
      shots: [
        { unit: 10, target: 4, damage: 1 },
        { unit: 11, target: 4, damage: 1 },
        { unit: 12, target: 4, damage: 1 },
        { unit: 13, target: 4, damage: 1 },
      ],
    },
    wait({ type: 'flag', name: 'vol3_retaliate_done' }),
    { op: 'input_lock', on: false },
    ec({ kind: 'DAMAGE', unit: 4, text: 'retaliate', count: 4 }),
  ],
};

export function buildTraingroundScript() {
  const lines = fs.readFileSync(MD_PATH, 'utf8').split(/\r?\n/);
  const lineOf = (n) => {
    if (n < 1 || n > lines.length) throw new Error('script md line out of range: ' + n);
    return lines[n - 1].trim();
  };
  const canonicalSpeaker = (raw) => {
    const name = raw.replace(/（.*?）/g, '').trim();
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
      m = raw.match(/^【BGM[:：](.*?)\.m4a】$/);
      if (m) {
        out.push(bgm(m[1]));
        continue;
      }
      if (/^【地图[:：].*】$/.test(raw)) {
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
      id: 'vol3_1_prelude', title: '演习前',
      steps: [
        bgm('jovian_cycle'),
        bg('Vodyanitsa_novel.png'),
        { op: 'title_card', text: '欢迎来到至冬，雪原，以及——雪原上的人们。' },
        wait({ type: 'time', seconds: 5.0 }),
        { op: 'title_card_hide' },
        bg('settle_1.jpg'),
        ...parseRange(47, 74),
        bg('settle_2.jpg'),
        ...parseRange(78, 110),
        bg(''),
        { op: 'chapter_done' },
      ],
    },
    { id: 'vol3_2_anisya', title: '安妮西娅训练', steps: [bgm('jovian_cycle'), ...parseRange(113, 151), { op: 'chapter_done' }] },
    { id: 'vol3_3_alyosha', title: '阿廖莎训练', steps: [bgm('jovian_cycle'), ...parseRange(153, 183), { op: 'chapter_done' }] },
    { id: 'vol3_4_maxim', title: '马克西姆训练', steps: [bgm('jovian_cycle'), ...parseRange(185, 210), { op: 'chapter_done' }] },
    { id: 'vol3_5_prasatige', title: '帕拉萨提训练', steps: [bgm('jovian_cycle'), ...parseRange(212, 239), { op: 'chapter_done' }] },
    {
      id: 'vol3_6_prebattle', title: '开战前',
      steps: [bgm('jovian_cycle'), ...parseRange(243, 249), { op: 'battle_start' }, { op: 'chapter_done' }],
    },
    {
      id: 'vol3_7_battle', title: '演习战斗',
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
      id: 'vol3_8_epilogue', title: '演习后',
      steps: [
        bgm('ceta'),
        bg('settle_2.jpg'),
        ...parseRange(263, 272),
        narrate('——完——'),
        { op: 'level_clear' },
        { op: 'chapter_done' },
      ],
    },
  ];
  return { version: 1, retry: 'chapter', idle_units: [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19], chapters };
}
