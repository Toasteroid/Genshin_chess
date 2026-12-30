// game/tools/sync/sync_editor_roster.mjs
// 从 data/units/*.json + 竞技场参考关卡生成编辑器用的「单位名册」。
// 唯一构造实现 = buildRoster()：CLI 写盘与守卫（tools/tests/test_generated_data_fresh.mjs 重算比对）共用。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { isMain } from './is_main.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const unitsDir = path.join(gameDir, 'data', 'units');
// 参考关卡：3v3 竞技场（单文件关卡）。2026-12-31 修正：旧路径 data/battles/ 早已迁到 data/maps/，
// 脚本一直 ENOENT 抛错 → unit_roster.json 从没再生成过（名册停留在 13 个单位，DOM 验收红）。
const arenaPath = path.join(gameDir, 'data', 'maps', 'skirmish_3v3_arena.json');
const outPath = path.join(gameDir, 'data', 'mapgen', 'unit_roster.json');

/** 纯构造：读当前 data/units/*.json + 参考关卡，返回名册对象。 */
export function buildRoster() {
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
      // 阵营只看单位文件自己的 side_hint（编辑器里按「我方/敌方」分组）
      side: String(data.side_hint || 'player').toUpperCase() === 'ENEMY' ? 'ENEMY' : 'PLAYER',
      main_weapon: ref.main_weapon || ((data.equipment && data.equipment.main) || ''),
      unit_id: ref.unit_id || 0,
      file: 'data/units/' + name,
    });
  }
  units.sort((a, b) => (a.side === b.side ? a.name.localeCompare(b.name) : a.side === 'PLAYER' ? -1 : 1));
  return {
    _comment: '编辑器单位名册（由 tools/sync_editor_roster.mjs 生成）。side/武器取自参考关卡，可在编辑器里改。',
    version: 1,
    units,
  };
}

/** 写盘文本（守卫按同一序列化比对）。 */
export function serializeRoster() {
  return JSON.stringify(buildRoster(), null, 2);
}

export function writeRoster() {
  const payload = buildRoster();
  fs.writeFileSync(outPath, JSON.stringify(payload, null, 2), 'utf8');
  return payload;
}

if (isMain(import.meta.url)) {
  const payload = writeRoster();
  console.log('单位名册：' + payload.units.length + ' 个 → ' + outPath);
  for (const u of payload.units) console.log('  ' + u.side.padEnd(6) + ' ' + u.config.padEnd(12) + ' ' + u.name + ' / ' + u.role + ' / ' + u.main_weapon);
}
