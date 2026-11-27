
// game/tools/test_unit_skills.mjs
// P1 契约守卫：单位数据必须具备「元素 / 三级属性 / 3 个技能元数据 / 技能图标真实存在」
// 以及特殊 NPC（阿廖莎）的自动加入与白模染色信息。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
let checks = 0, failures = 0;
const check = (label, ok) => { checks++; if (!ok) { failures++; console.log('  [FAIL] ' + label); } };

const ELEMENTS = new Set(['cryo', 'hydro', 'anemo', 'pyro', 'electro', 'geo', 'dendro']);
const REQUIRED_SKILL_KEYS = ['id', 'name', 'kind', 'cd', 'ap', 'end_turn', 'targets', 'range', 'icon', 'description'];
const PLAYABLE = ['vesna', 'vodyanitsa'];
const NPCS = ['alyosha'];

function loadUnit(id) {
  const p = path.join(gameDir, 'data', 'units', id + '.json');
  check('单位文件存在：' + id + '.json', fs.existsSync(p));
  if (!fs.existsSync(p)) return null;
  try { return JSON.parse(fs.readFileSync(p, 'utf8')); } catch (e) { check(id + '.json 可解析', false); return null; }
}
function assetExists(resPath) {
  if (!resPath || !resPath.startsWith('res://')) return false;
  return fs.existsSync(path.join(gameDir, resPath.replace('res://', '')));
}

for (const id of [...PLAYABLE, ...NPCS]) {
  const unit = loadUnit(id);
  if (!unit) continue;
  check(id + ' 有 element 且合法', ELEMENTS.has(String(unit.element || '')));
  check(id + ' 有三级属性 level1/level2/level3', !!(unit.level1 && unit.level2 && unit.level3));
  check(id + ' level1 六项一级属性齐全',
    ['HP', 'SPEED', 'SHOOT', 'STRIKE', 'WILL', 'MOTIVE'].every((k) => typeof unit.level1[k] === 'number'));

  const skills = unit.skills;
  check(id + ' 有 3 个技能元数据', Array.isArray(skills) && skills.length === 3);
  for (const [index, skill] of (skills || []).entries()) {
    const missing = REQUIRED_SKILL_KEYS.filter((k) => !(k in skill));
    check(id + ' 技能 ' + (index + 1) + ' 字段齐全（缺：' + (missing.join(',') || '无') + '）', missing.length === 0);
    check(id + ' 技能 ' + (index + 1) + ' 图标真实存在', assetExists(skill.icon));
    check(id + ' 技能 ' + (index + 1) + ' CD 合法', skill.cd === 'PASSIVE' || (typeof skill.cd === 'number' && skill.cd > 0));
    check(id + ' 技能 ' + (index + 1) + ' 有特效目录（若有 effect 字段）', !skill.effect || assetExists(skill.effect));
  }
}

// 特殊 NPC：自动加入 + 白模染色
const alyosha = loadUnit('alyosha');
if (alyosha) {
  check('阿廖莎是特殊 NPC（npc 块存在）', !!alyosha.npc);
  check('阿廖莎首次登场自动加入 fairy_village_01',
    Array.isArray(alyosha.npc && alyosha.npc.auto_join_levels) && alyosha.npc.auto_join_levels.includes('fairy_village_01'));
  check('阿廖莎有白模染色配置（tints）', !!(alyosha.pawn && alyosha.pawn.tints && Object.keys(alyosha.pawn.tints).length > 0));
  check('阿廖莎小人五层齐全', !!(alyosha.pawn && alyosha.pawn.body && alyosha.pawn.head && alyosha.pawn.apparel));
}

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
