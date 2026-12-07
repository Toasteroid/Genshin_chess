// game/tools/check_volume_baseline.mjs
// 新开一章的第 6+7 步**原子检查**（DEVELOPMENT.md §5 / §9）：
//   要么「审计通过 + 该章基线已生成」全齐，要么这一章不算开好。
//
// 用法：node game/tools/check_volume_baseline.mjs vol2
// 检查项（任一失败 → exit 1 并打印补齐命令）：
//   1. content_manifest.volumes[vol] 存在，title 非空，levels 非空
//   2. 每个 level 都有 campaign 节点、节点 volume == vol、level_path 文件存在且文件里的 volume == vol
//   3. volume_fingerprints.json 有该卷
//   4. volume_digest.json 有该卷，且每个 level 都在里面
//   5. 手测清单 doc/关卡说明/<title 或 vol>/手测清单.md 存在
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.resolve(here, '..');
const repo = path.resolve(gameDir, '..');
const readJson = (file) => JSON.parse(fs.readFileSync(file, 'utf8'));

function main() {
  const vol = (process.argv[2] || '').trim();
  if (!vol || !/^vol[0-9]+$/.test(vol)) {
    console.error('用法：node game/tools/check_volume_baseline.mjs volN');
    process.exit(2);
  }
  const manifest = readJson(path.join(gameDir, 'data/content_manifest.json'));
  const campaign = readJson(path.join(gameDir, 'data/campaign/campaign.json'));
  const fingerprints = readJson(path.join(gameDir, 'tests/fixtures/volume_fingerprints.json')).volumes || {};
  const digest = readJson(path.join(gameDir, 'tests/fixtures/volume_digest.json')).volumes || {};
  const entry = (manifest.volumes || {})[vol];
  const problems = [];

  if (!entry) {
    problems.push('content_manifest 里没有 ' + vol + '（第 1 步：volumes.' + vol + ' = {title, levels, story_files, unlocks_from}）');
  } else {
    if (!String(entry.title || '').trim()) problems.push(vol + ' 缺 title（手测清单目录名要用它）');
    const levels = entry.levels || [];
    if (levels.length === 0) problems.push(vol + ' 的 levels 为空（至少一张关卡）');
    for (const level of levels) {
      const node = (campaign.nodes || []).find((item) => item.id === level);
      if (!node) {
        problems.push('campaign 里没有节点 ' + level + '（第 2 步：加节点并写 volume/requires/next）');
      } else if (node.volume !== vol) {
        problems.push('campaign 节点 ' + level + ' 的 volume=' + node.volume + '，应为 ' + vol);
      }
      const levelPath = node && node.level_path ? node.level_path : 'res://data/maps/' + level + '.json';
      const file = path.join(gameDir, levelPath.replace('res://', ''));
      if (!fs.existsSync(file)) {
        problems.push('关卡文件不存在：' + levelPath);
      } else {
        const data = JSON.parse(fs.readFileSync(file, 'utf8'));
        if (data.volume !== vol) problems.push(path.relative(repo, file) + ' 里的 volume=' + data.volume + '，应为 ' + vol);
      }
    }
    const title = String(entry.title || '').trim();
    const candidates = [];
    if (typeof entry.checklist === 'string' && entry.checklist.trim()) {
      candidates.push(path.join(repo, entry.checklist.trim()));
    }
    if (title) candidates.push(path.join(repo, 'doc/关卡说明', title, '手测清单.md'));
    candidates.push(path.join(repo, 'doc/关卡说明', vol, '手测清单.md'));
    if (!candidates.some((file) => fs.existsSync(file))) {
      problems.push('缺手测清单 doc/关卡说明/<' + (title || vol) + '>/手测清单.md（第 8 步：观感/演出无法机械验证，必须落盘）');
    }
  }
  if (!Object.prototype.hasOwnProperty.call(fingerprints, vol)) {
    problems.push('volume_fingerprints.json 缺 ' + vol + '（第 7 步：godot --headless --path game -s res://tools/godot_tools/volume_fingerprint.gd -- save res://tests/fixtures/volume_fingerprints.json）');
  }
  if (!Object.prototype.hasOwnProperty.call(digest, vol)) {
    problems.push('volume_digest.json 缺 ' + vol + '（第 7 步：godot --headless --path game -s res://tools/godot_tools/volume_digest.gd -- save res://tests/fixtures/volume_digest.json）');
  } else {
    for (const level of (entry && entry.levels) || []) {
      if (!Object.prototype.hasOwnProperty.call(digest[vol], level)) {
        problems.push('volume_digest.json 的 ' + vol + ' 缺关卡 ' + level + '（重新跑 digest save）');
      }
    }
  }

  if (problems.length > 0) {
    console.log('[开章原子检查] ' + vol + ' 未完成（第 6+7 步必须一起过）：');
    for (const problem of problems) console.log('  - ' + problem);
    process.exit(1);
  }
  console.log('[开章原子检查] ' + vol + ' 通过：manifest / campaign / 关卡 volume / 指纹 / digest / 手测清单 全齐');
  process.exit(0);
}

main();
