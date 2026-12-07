// game/tools/check_commit_msg.mjs
// 提交守则的**机器执行版**（DEVELOPMENT.md §10 提交模板 / §12 开工 10 问里必须强制的三条）。
//
// 用法：
//   node game/tools/check_commit_msg.mjs <msgfile>              # 校验正文 + 已暂存文件的基线耦合
//   node game/tools/check_commit_msg.mjs <msgfile> --no-staged  # 只校验正文
//   node game/tools/check_commit_msg.mjs --self-test            # 自测（并入 run_all_tests.ps1）
//
// 强制字段（缺一个就拒绝提交）：
//   影响层：L0 | L1 | L2 | L3          —— 我改的是哪一级，对应门禁跑了吗
//   影响卷：...                        —— 哪些章会变（不变也要写）
//   共享层：无新增章/关卡分支与字面量  —— 共享层里为了本章方便加分支 = 错
//   基线：...                          —— 基线 diff 是否预期、能否逐处解释
//   未验证项：...                      —— 没有就写「无」
// 另有一条机械规则：**基线文件不允许单独提交**（只有 tests/fixtures/volume_*/battle_flow_10 改，
// 没有对应的 data/scripts/assets/scenes 改动）—— 手改基线让测试变绿是最常见的绕过方式。
import fs from 'node:fs';
import { execSync } from 'node:child_process';

const BASELINE_RE = /^game\/tests\/fixtures\/(volume_fingerprints\.json|volume_digest\.json|battle_flow_10\.json)$/;
const TRIGGER_RE = /^game\/(data|scripts|assets|scenes)\//;
const HEADER_RE = /^(feat|fix|test|docs|refactor|perf|chore|revert|build)\([^)]+\):\s*\S/;

const FIELD_RULES = [
  {
    label: '影响层',
    test: (line) => /影响层\s*[:：]\s*L[0-3]\b/.test(line),
    hint: '影响层：L0 内容 / L1 共享内容 / L2 共享逻辑 / L3 战斗公式',
  },
  {
    label: '影响卷',
    test: (line) => /影响卷\s*[:：]\s*\S/.test(line),
    hint: '影响卷：vol1（不变）/ vol2（更新指纹+digest）',
  },
  {
    label: '共享层',
    test: (line) => /共享层\s*[:：]/.test(line) && /(无|没有|没加|不含)/.test(line) && /(分支|字面量|关卡)/.test(line),
    hint: '共享层：无新增章/关卡分支与字面量（有就是错）',
  },
  {
    label: '基线',
    test: (line) => /基线\s*[:：]\s*\S/.test(line) && /(不变|→|->|前后|变)/.test(line),
    hint: '基线：volume_fingerprints（vol1 变）/ volume_digest（story 段变）/ battle_flow_10（不变）',
  },
  {
    label: '未验证项',
    test: (line) => /未验证项\s*[:：]\s*\S/.test(line),
    hint: '未验证项：无 / 或列出没验证的条目',
  },
];

export function validateMessage(text) {
  const problems = [];
  const lines = text.split(/\r?\n/);
  const header = lines.find((line) => line.trim().length > 0) ?? '';
  if (!HEADER_RE.test(header.trim())) {
    problems.push('标题行必须是 "type(scope): 中文标题"（feat/fix/test/docs/refactor/perf/chore/revert/build）');
  }
  for (const rule of FIELD_RULES) {
    if (!lines.some((line) => rule.test(line))) {
      problems.push('缺少必填字段「' + rule.label + '」：' + rule.hint);
    }
  }
  return problems;
}

export function validateStaged(files) {
  const baselines = files.filter((file) => BASELINE_RE.test(file));
  const triggers = files.filter((file) => TRIGGER_RE.test(file));
  if (baselines.length > 0 && triggers.length === 0) {
    return ['基线文件不能单独提交（' + baselines.join(', ') + '）：更新基线必须与触发它的 data/scripts/assets/scenes 改动同一次提交'];
  }
  return [];
}

function stagedFiles() {
  try {
    const out = execSync('git diff --cached --name-only', { encoding: 'utf8' });
    return out.split('\n').map((line) => line.trim()).filter(Boolean);
  } catch (error) {
    return [];
  }
}

function selfTest() {
  const ok = [
    'test(vol2): 开章骨架',
    '',
    '影响层：L0（只加 vol2 私有内容）',
    '影响卷：vol2（新增指纹+digest）；vol1（不变）',
    '共享层：无新增章/关卡分支与字面量',
    '基线：volume_fingerprints（vol2 新增）/ volume_digest（vol2 新增）/ battle_flow_10（不变）',
    '未验证项：无',
  ].join('\n') + '\n';
  const cases = [
    { name: '合规正文通过', message: ok, expect: 0 },
    { name: '缺影响层', message: ok.replace(/影响层：.*\n/, ''), expect: 1 },
    { name: '缺影响卷', message: ok.replace(/影响卷：.*\n/, ''), expect: 1 },
    { name: '缺共享层声明', message: ok.replace(/共享层：.*\n/, ''), expect: 1 },
    { name: '缺基线说明', message: ok.replace(/基线：.*\n/, ''), expect: 1 },
    { name: '缺未验证项', message: ok.replace(/未验证项：.*\n/, ''), expect: 1 },
    { name: '标题不合规', message: ok.replace('test(vol2): 开章骨架', '开章骨架'), expect: 1 },
  ];
  let failures = 0;
  for (const item of cases) {
    const problems = validateMessage(item.message);
    const failed = problems.length > 0 ? 1 : 0;
    const pass = failed === item.expect;
    console.log((pass ? '  OK   ' : '  FAIL ') + item.name + (pass ? '' : '（期望 ' + item.expect + '，实得 ' + failed + '）'));
    if (!pass) failures++;
  }
  const baselineOnly = validateStaged(['game/tests/fixtures/volume_fingerprints.json']);
  const baselineWithData = validateStaged(['game/tests/fixtures/volume_fingerprints.json', 'game/data/maps/x.json']);
  const pairCases = [
    { name: '基线单独提交被拒', failed: baselineOnly.length > 0, expect: true },
    { name: '基线与内容同提交放行', failed: baselineWithData.length > 0, expect: false },
  ];
  for (const item of pairCases) {
    const pass = item.failed === item.expect;
    console.log((pass ? '  OK   ' : '  FAIL ') + item.name);
    if (!pass) failures++;
  }
  console.log('');
  console.log('检查 ' + (cases.length + pairCases.length) + ' 项，失败 ' + failures + ' 项');
  return failures === 0 ? 0 : 1;
}

function main() {
  const args = process.argv.slice(2);
  if (args.includes('--self-test')) {
    process.exit(selfTest());
  }
  const messagePath = args.find((arg) => !arg.startsWith('--'));
  if (!messagePath) {
    console.error('用法：node game/tools/check_commit_msg.mjs <msgfile> [--no-staged]');
    process.exit(2);
  }
  const text = fs.readFileSync(messagePath, 'utf8');
  let problems = validateMessage(text);
  if (!args.includes('--no-staged')) {
    problems = problems.concat(validateStaged(stagedFiles()));
  }
  if (problems.length > 0) {
    console.error('[提交守则] 拒绝提交：');
    for (const problem of problems) {
      console.error('  - ' + problem);
    }
    console.error('');
    console.error('模板：game/tools/commit_msg_template.txt（git config commit.template 可用它）');
    process.exit(1);
  }
  console.log('[提交守则] 通过：字段齐全，基线没有单独提交');
  process.exit(0);
}

if (process.argv[1] && process.argv[1].endsWith('check_commit_msg.mjs')) {
  main();
}
