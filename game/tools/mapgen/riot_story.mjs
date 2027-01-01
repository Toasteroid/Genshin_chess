// game/tools/mapgen/riot_story.mjs
// vol6《天国与地狱》剧本构建器：以 doc/关卡说明/天国与地狱/天国与地狱剧本.md 为唯一文本来源，
// 解析出两章节（战前 + 战后）的 StoryRunner 动作序列；在战斗间用 wait flag battle_result_continue 等待结算页「继续」。
// 产物由 riot_plaza.mjs 并入单文件关卡 JSON；本模块不落盘（避免双数据面）。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.join(here, '..', '..', '..');
const MD_PATH = path.join(repoRoot, 'doc', '关卡说明', '天国与地狱', '天国与地狱剧本.md');

const BG = {
  'Vodyanitsa_Alignment_3.png': 'res://assets/ui/story/Vodyanitsa_Alignment_3.png',
  'Vodyanitsa_Alignment_4.png': 'res://assets/ui/story/Vodyanitsa_Alignment_4.png',
  'settle_5.png': 'res://assets/ui/story/settle_5.png',
  'Vodyanitsa_7.png': 'res://assets/ui/story/Vodyanitsa_7.png',
  '地图，进入“作乱”战斗': '',
};
const MUSIC = {
  'burning_down': 'res://assets/audio/burning_down.ogg',
  'distant_heart_longing': 'res://assets/audio/distant_heart_longing.ogg',
};
// 简称 → 全称（与 vol5 口径一致：中文全称 = data/units/<id>.json 的 name，且 StoryView.SPEAKER_ART 能查到）
const SPEAKER_FULL = {
  '沃雅妮莎': '沃雅妮莎',
  '帕拉萨提': '帕拉萨提·诺维亚六世',
  '阿廖莎': '阿廖莎·林德贝克五世',
  '安妮西娅': '安妮西娅·戈布诺夫四世',
  '马克西姆': '马克西姆·科兹耶夫十世',
  '薇斯纳': '薇斯纳·丝翠维莎',
  '众人': '众人',
};

function fullSpeaker(raw) {
  const name = String(raw).replace(/（不需要头像）$/, '').trim();
  if (!Object.prototype.hasOwnProperty.call(SPEAKER_FULL, name)) {
    throw new Error('剧本说话人没有全称映射：' + name);
  }
  return SPEAKER_FULL[name];
}

function stepOfLine(raw) {
  const t = raw.trim();
  if (!t) return null;
  const bg = t.match(/^【背景：(.+?)】$/);
  if (bg) {
    if (!Object.prototype.hasOwnProperty.call(BG, bg[1])) throw new Error('未映射背景：' + bg[1]);
    return { op: 'set_background', image: BG[bg[1]], transition: 'fade' };
  }
  const mus = t.match(/^【音乐：(.+?)】$/);
  if (mus) {
    if (mus[1] === '无') return null;
    if (!Object.prototype.hasOwnProperty.call(MUSIC, mus[1])) throw new Error('未映射音乐：' + mus[1]);
    return { op: 'bgm', path: MUSIC[mus[1]] };
  }
  const say = t.match(/^【([^：]+)】：(.*)$/);
  if (say) return { op: 'say', speaker: fullSpeaker(say[1]), text: say[2], advance: 'click' };
  if (/^【/.test(t)) throw new Error('未识别的舞台标记：' + t);
  return { op: 'narrate', text: t, advance: 'click' };
}

function stepsOfLines(lines) {
  const steps = [];
  for (const line of lines) {
    const step = stepOfLine(line);
    if (step) steps.push(step);
  }
  return steps;
}

export function buildScript() {
  const lines = fs.readFileSync(MD_PATH, 'utf8').split(/\r?\n/);
  // 文档行号从 1 起：105 音乐无 / 106 背景 / 127 进战斗 / 129 战后 BGM / 159 尾句
  const at = (n) => lines[n - 1] ?? '';
  if (!at(105).includes('音乐')) throw new Error('剧本结构变了：105 行不是【音乐：无】');
  if (!at(127).includes('进入“作乱”战斗')) throw new Error('剧本结构变了：127 行不是进战斗');
  const prelude = stepsOfLines(lines.slice(105, 125));
  const epilogue = stepsOfLines(lines.slice(128, 159));
  const chapters = [
    {
      id: 'vol6_1_prelude', title: '天国与地狱',
      steps: [
        ...prelude,
        { op: 'set_background', image: '', transition: 'fade' },
        { op: 'objective_set', text: '在 12 回合内砸出 150 分（回合余量见上方计量槽）' },
        { op: 'battle_start' },
        { wait: { type: 'flag', name: 'battle_result_continue' } },
        { op: 'objective_clear' },
        { op: 'chapter_done' },
      ],
    },
    {
      id: 'vol6_2_epilogue', title: '余烬',
      steps: [
        ...epilogue,
        { op: 'level_clear' },
        { op: 'chapter_done' },
      ],
    },
  ];
  return { version: 1, retry: 'chapter', idle_units: [], chapters };
}

export const STORY_MD = MD_PATH;
