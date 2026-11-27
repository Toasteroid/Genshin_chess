
// game/tools/sync_editor_roster.mjs
// 从 data/units/*.json + 竞技场参考关卡生成编辑器用的「单位名册」。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const unitsDir = path.join(gameDir, 'data', 'units');
const arenaPath = path.join(gameDir, 'data', 'battles', 'skirmish_3v3_arena.json');
const outPath = path.join(gameDir, 'data', 'mapgen', 'unit_roster.json');

const arena = JSON.parse(fs.readFileSync(arenaPath, 'utf8'));
const byConfig = new Map();
for (const entry of arena.units || []) byConfig.set(entry.config, entry);

const units = [];
for (const name of fs.readdirSync(unitsDir).sort()) {
  if (!name.endsWith('.json') || name.startsWith('_')) continue;
  const data = JSON.parse(fs.readFileSync(path.join(unitsDir, name), 'utf8'));
  const ref = byConfig.get(data.id) || {};
  // 单位完整数据（元素/三级属性/技能/小人）直接带上：编辑器不需要再猜，也不会硬编码名单
  units.push({
    ...data,
    config: data.id,
    name: data.name || data.id,
    avatar: data.avatar || '',
    role: data.role || '',
    // 阵营只看单位文件自己的 side_hint（编辑器里按「我方/敌方」分组），不再沿用参考关卡的阵营
    side: String(data.side_hint || 'player').toUpperCase() === 'ENEMY' ? 'ENEMY' : 'PLAYER',
    main_weapon: ref.main_weapon || ((data.equipment && data.equipment.main) || ''),
    unit_id: ref.unit_id || 0,
    file: 'data/units/' + name,
  });
}
units.sort((a, b) => (a.side === b.side ? a.name.localeCompare(b.name) : a.side === 'PLAYER' ? -1 : 1));
fs.writeFileSync(outPath, JSON.stringify({
  _comment: '编辑器单位名册（由 tools/sync_editor_roster.mjs 生成）。side/武器取自参考关卡，可在编辑器里改。',
  version: 1,
  units,
}, null, 2), 'utf8');
console.log('单位名册：' + units.length + ' 个 → ' + outPath);
for (const u of units) console.log('  ' + u.side.padEnd(6) + ' ' + u.config.padEnd(12) + ' ' + u.name + ' / ' + u.role + ' / ' + u.main_weapon);
