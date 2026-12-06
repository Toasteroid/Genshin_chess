// game/tools/migrations/tag_volume.mjs
// 一次性迁移：给每个内容 JSON 显式打上 "volume" 归属（DEVELOPMENT.md §3）。
// 只做「插入一行」的语义最小改动，不重新序列化文件（避免数值/格式噪声）。
// 幂等：已有 volume 的文件跳过。
// 用法：node game/tools/migrations/tag_volume.mjs [--dry]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const game = path.resolve(here, '..', '..');
const dry = process.argv.includes('--dry');

/** 目录 → 默认归属 */
const DIRS = [
  ['data/units', 'shared'],
  ['data/skills', 'shared'],
  ['data/weapons', 'shared'],
  ['data/hediffs', 'shared'],
  ['data/ai/profiles', 'shared'],
  ['data/combat/target_profiles', 'shared'],
  ['data/maps', 'shared'],
  ['data/story', 'shared'],
];

/** 逐文件覆盖（章私有内容） */
const OVERRIDES = {
  'data/maps/fairy_village_01.json': 'vol1',
  'data/story/fairy_village_epilogue.json': 'vol1',
};

let changed = 0, skipped = 0;
const touched = [];
for (const [dir, fallback] of DIRS) {
  const full = path.join(game, dir);
  if (!fs.existsSync(full)) continue;
  for (const name of fs.readdirSync(full)) {
    if (!name.endsWith('.json') || name.startsWith('_')) continue;
    const rel = dir + '/' + name;
    const file = path.join(game, rel);
    const text = fs.readFileSync(file, 'utf8');
    if (/^\s*"volume"\s*:/m.test(text)) { skipped++; continue; }
    const volume = OVERRIDES[rel] || fallback;
    const newline = text.includes('\r\n') ? '\r\n' : '\n';
    const lines = text.split(newline);
    if (lines[0].trim() !== '{') {
      console.log('  SKIP（首行不是 "{"）：' + rel);
      continue;
    }
    lines.splice(1, 0, '  "volume": "' + volume + '",');
    const out = lines.join(newline);
    JSON.parse(out); // 解析失败就抛，不写坏文件
    if (!dry) fs.writeFileSync(file, out, 'utf8');
    changed++;
    touched.push(rel + ' -> ' + volume);
  }
}
console.log('本轮打标：' + changed + ' 个文件，跳过（已有 volume）：' + skipped);
for (const line of touched) console.log('  ' + line);
if (dry) console.log('（--dry：未写入）');
