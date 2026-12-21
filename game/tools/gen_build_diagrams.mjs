// game/tools/gen_build_diagrams.mjs
// 生成 doc/build/*.svg（BUILD.md 用的结构图）。与地图生成器同一条规矩：
//   · 数据（节点/边）在这里是唯一来源，SVG 是产物，不许手改；
//   · 生成后自检「文字是否溢出方框」，溢出就报错（不是靠眼睛看）。
// 运行：node game/tools/gen_build_diagrams.mjs
import fs from 'node:fs';
import path from 'node:path';

const here = path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const root = path.resolve(here, '..', '..');
const outDir = path.join(root, 'doc', 'build');
fs.mkdirSync(outDir, { recursive: true });

const PALETTE = {
  pub:   { fill: '#12283d', stroke: '#4aa8ff', text: '#dcecff' },
  priv1: { fill: '#2a2118', stroke: '#d9a441', text: '#ffe9c2' },
  priv2: { fill: '#231a2b', stroke: '#b07ee0', text: '#f0e2ff' },
  guard: { fill: '#1b2620', stroke: '#6fe0b0', text: '#d8ffe9' },
  plain: { fill: '#1c2431', stroke: '#5a6b80', text: '#e6edf6' },
};

// 粗略字宽：CJK 全宽，ASCII 0.56 宽（只用于溢出检查，不做像素级排版）
const textWidth = (s, size) => {
  let w = 0;
  for (const ch of s) w += /[\u3000-\u9fff\uff00-\uffef]/.test(ch) ? size : size * 0.56;
  return w;
};

function render(name, nodes, edges, width, height, title) {
  const byId = new Map(nodes.map((n) => [n.id, n]));
  const parts = [];
  const overflow = [];
  parts.push('<svg xmlns="http://www.w3.org/2000/svg" width="' + width + '" height="' + height + '" viewBox="0 0 ' + width + ' ' + height + '" font-family="Microsoft YaHei, PingFang SC, Noto Sans CJK SC, sans-serif">');
  parts.push('<rect width="' + width + '" height="' + height + '" fill="#0d1117"/>');
  parts.push('<text x="' + width / 2 + '" y="30" fill="#9fb2c8" font-size="15" text-anchor="middle">' + title + '</text>');
  parts.push('<defs><marker id="ar" markerWidth="10" markerHeight="8" refX="9" refY="4" orient="auto"><path d="M0,0 L10,4 L0,8 z" fill="#7f93aa"/></marker></defs>');
  for (const e of edges) {
    const a = byId.get(e.from), b = byId.get(e.to);
    if (!a || !b) throw new Error(name + ': 边端点不存在 ' + e.from + '->' + e.to);
    const ax = a.x + a.w / 2, ay = a.y + a.h, bx = b.x + b.w / 2, by = b.y;
    const midY = (ay + by) / 2;
    parts.push('<path d="M ' + ax + ' ' + ay + ' C ' + ax + ' ' + midY + ', ' + bx + ' ' + midY + ', ' + bx + ' ' + by + '" fill="none" stroke="#7f93aa" stroke-width="1.4"' + (e.dashed ? ' stroke-dasharray="6 4"' : '') + ' marker-end="url(#ar)"/>');
    if (e.label) parts.push('<text x="' + ((ax + bx) / 2 + 8) + '" y="' + (midY - 6) + '" fill="#8fa3b8" font-size="12">' + e.label + '</text>');
  }
  for (const n of nodes) {
    const c = PALETTE[n.kind || 'plain'];
    parts.push('<rect x="' + n.x + '" y="' + n.y + '" width="' + n.w + '" height="' + n.h + '" rx="9" fill="' + c.fill + '" stroke="' + c.stroke + '" stroke-width="1.6"/>');
    const lineH = 17;
    const startY = n.y + n.h / 2 - ((n.label.length - 1) * lineH) / 2 + 5;
    n.label.forEach((ln, i) => {
      const size = i === 0 ? 15 : 12.5;
      const w = textWidth(ln, size);
      if (w > n.w - 12) overflow.push(name + ': 文字溢出「' + ln + '」' + Math.round(w) + ' > ' + (n.w - 12));
      parts.push('<text x="' + (n.x + n.w / 2) + '" y="' + (startY + i * lineH) + '" fill="' + (i === 0 ? c.text : '#9fb2c8') + '" font-size="' + size + '" text-anchor="middle">' + ln + '</text>');
    });
  }
  parts.push('</svg>');
  fs.writeFileSync(path.join(outDir, name + '.svg'), parts.join('\n'), 'utf8');
  return overflow;
}

const W = 980;
let over = [];

over = over.concat(render('tree_top', [
  { id: 'root', x: 340, y: 50, w: 300, h: 48, label: ['Game 仓库根', 'AGENTS DEVELOPMENT BUILD doc'], kind: 'pub' },
  { id: 'proj', x: 390, y: 140, w: 200, h: 42, label: ['game/  Godot 工程'], kind: 'pub' },
  { id: 'scripts', x: 30,  y: 236, w: 196, h: 54, label: ['scripts/  264 gd', '五层逻辑'], kind: 'pub' },
  { id: 'data',    x: 248, y: 236, w: 180, h: 54, label: ['data/  151 json', '纯内容数据'], kind: 'pub' },
  { id: 'scenes',  x: 450, y: 236, w: 160, h: 54, label: ['scenes/  22 tscn', '装配器'], kind: 'pub' },
  { id: 'assets',  x: 620, y: 236, w: 168, h: 54, label: ['assets/ textures/', '美术与音频'], kind: 'pub' },
  { id: 'tools',   x: 800, y: 236, w: 168, h: 54, label: ['tools/', '跑测与生成器'], kind: 'guard' },
], [
  { from: 'root', to: 'proj' }, { from: 'proj', to: 'scripts' }, { from: 'proj', to: 'data' },
  { from: 'proj', to: 'scenes' }, { from: 'proj', to: 'assets' }, { from: 'proj', to: 'tools' },
], W, 320, '顶层结构：仓库 → 工程 → 一级目录'));

over = over.concat(render('tree_scripts', [
  { id: 's', x: 420, y: 50, w: 140, h: 40, label: ['scripts'], kind: 'pub' },
  { id: 'ui', x: 40,  y: 146, w: 176, h: 58, label: ['ui/  98', '表现层 battle 79'], kind: 'pub' },
  { id: 'sys', x: 240, y: 146, w: 176, h: 58, label: ['systems/  57', '服务 combat 23'], kind: 'pub' },
  { id: 'core', x: 440, y: 146, w: 176, h: 58, label: ['core/  100', '规则 ai 23'], kind: 'pub' },
  { id: 'sh', x: 640, y: 146, w: 150, h: 58, label: ['shared/  7', '零出边'], kind: 'pub' },
  { id: 'tst', x: 812, y: 146, w: 136, h: 58, label: ['testing/  2', '点击驱动'], kind: 'plain' },
  { id: 'uib', x: 40, y: 266, w: 176, h: 44, label: ['battle_scene 装配器'], kind: 'plain' },
  { id: 'cb', x: 240, y: 266, w: 176, h: 44, label: ['命中 伤害 Hediff'], kind: 'plain' },
  { id: 'ru', x: 440, y: 266, w: 176, h: 44, label: ['结束条件 行动栈'], kind: 'plain' },
], [
  { from: 's', to: 'ui' }, { from: 's', to: 'sys' }, { from: 's', to: 'core' }, { from: 's', to: 'sh' }, { from: 's', to: 'tst' },
  { from: 'ui', to: 'uib' }, { from: 'sys', to: 'cb' }, { from: 'core', to: 'ru' },
], W, 344, 'scripts 五层：依赖只能向下（ui → systems → core → shared）'));

over = over.concat(render('shared_vs_private', [
  { id: 'sh',  x: 30,  y: 60,  w: 190, h: 44, label: ['shared/ 纯常量与规则'], kind: 'pub' },
  { id: 'core', x: 30, y: 132, w: 190, h: 44, label: ['core/ 战斗规则真相'], kind: 'pub' },
  { id: 'sys', x: 30,  y: 204, w: 190, h: 44, label: ['systems/ 领域服务'], kind: 'pub' },
  { id: 'ui',  x: 250, y: 60,  w: 200, h: 44, label: ['ui/ 公用表现层'], kind: 'pub' },
  { id: 'sc',  x: 250, y: 132, w: 200, h: 44, label: ['scenes/ 公用场景'], kind: 'pub' },
  { id: 'as',  x: 250, y: 204, w: 200, h: 44, label: ['shared 资产 已声明'], kind: 'pub' },
  { id: 'v1',  x: 520, y: 60,  w: 200, h: 54, label: ['vol1 妖精村 私有', '关卡 JSON 尾声 资产'], kind: 'priv1' },
  { id: 'v1b', x: 520, y: 140, w: 200, h: 44, label: ['doc 关卡说明 妖精村'], kind: 'priv1' },
  { id: 'v2',  x: 752, y: 60,  w: 200, h: 54, label: ['vol2 湖战役 私有', '关卡 JSON 生成器'], kind: 'priv2' },
  { id: 'v2b', x: 752, y: 140, w: 200, h: 44, label: ['doc 关卡说明 湖战役'], kind: 'priv2' },
], [
  { from: 'sh', to: 'core' }, { from: 'core', to: 'sys' }, { from: 'ui', to: 'sc' }, { from: 'sys', to: 'sc' },
  { from: 'sc', to: 'v1' }, { from: 'sc', to: 'v2' },
  { from: 'v1', to: 'v2', dashed: true, label: 'campaign next / requires' },
], W, 300, '公用底层（蓝）与应用私有（金 = vol1，紫 = vol2）'));

over = over.concat(render('battle_pipeline', [
  { id: 'in',  x: 14,  y: 66,  w: 150, h: 46, label: ['点击 / AI 决策'], kind: 'plain' },
  { id: 'act', x: 190, y: 66,  w: 150, h: 46, label: ['BattleAction'], kind: 'pub' },
  { id: 'fire', x: 366, y: 66, w: 170, h: 46, label: ['CombatFireService'], kind: 'pub' },
  { id: 'tgt', x: 562, y: 66,  w: 150, h: 46, label: ['CombatTarget'], kind: 'pub' },
  { id: 'res', x: 730, y: 66,  w: 218, h: 46, label: ['AttackResolver 命中链'], kind: 'pub' },
  { id: 'ev',  x: 730, y: 172, w: 218, h: 42, label: ['BattleEvent 事件流'], kind: 'plain' },
  { id: 'pr',  x: 480, y: 172, w: 210, h: 42, label: ['表现层 presenter / view'], kind: 'plain' },
  { id: 'clr', x: 160, y: 172, w: 210, h: 42, label: ['LevelClearRule clear 段'], kind: 'guard' },
  { id: 'ses', x: 170, y: 256, w: 210, h: 42, label: ['BattleSession 结束判定'], kind: 'guard' },
  { id: 'disp', x: 140, y: 332, w: 420, h: 46, label: ['按类型分派：rescue 出结算页 / 歼灭 弹横幅'], kind: 'plain' },
], [
  { from: 'in', to: 'act' }, { from: 'act', to: 'fire' }, { from: 'fire', to: 'tgt' }, { from: 'tgt', to: 'res' },
  { from: 'res', to: 'ev' }, { from: 'ev', to: 'pr' }, { from: 'clr', to: 'ses' }, { from: 'ses', to: 'disp' },
], W, 400, '战斗主链路：开火只有一条链，结束条件只有一份判据'));

over = over.concat(render('guards', [
  { id: 'g1', x: 20,  y: 66, w: 216, h: 56, label: ['ARCH_GUARD', '依赖方向 零出边 禁令表'], kind: 'guard' },
  { id: 'g2', x: 252, y: 66, w: 216, h: 56, label: ['VolumeAudit', '归属 跨卷 资产三态'], kind: 'guard' },
  { id: 'g3', x: 484, y: 66, w: 216, h: 56, label: ['指纹 与 digest', '资产 与控制流 hash'], kind: 'guard' },
  { id: 'g4', x: 716, y: 66, w: 244, h: 56, label: ['212 套件 7232 断言', '存档对拍 真实点击'], kind: 'guard' },
  { id: 'run', x: 360, y: 190, w: 260, h: 46, label: ['run_all_tests.ps1 8 路并行'], kind: 'pub' },
  { id: 'ok',  x: 400, y: 274, w: 180, h: 40, label: ['PASS 才允许提交'], kind: 'pub' },
], [
  { from: 'g1', to: 'run' }, { from: 'g2', to: 'run' }, { from: 'g3', to: 'run' }, { from: 'g4', to: 'run' }, { from: 'run', to: 'ok' },
], W, 330, '四道门禁：全绿才允许提交'));

if (over.length) {
  console.error('文字溢出（先把方框加宽或换行）：');
  for (const o of over) console.error('  ' + o);
  process.exit(1);
}
console.log('✓ 5 张图已生成：' + fs.readdirSync(outDir).filter((f) => f.endsWith('.svg')).join(', '));
