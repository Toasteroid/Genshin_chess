// game/tools/test_pawn_tuner.mjs
// 调参器（pawn_tuner.html）的自动化验收：守「手柄登记位置 == 屏幕上画出来的位置」。
// 背景：2026-11-24 用户报「拖放手柄错位、点绿圆圈没反应」——
//       根因是旋转后把局部坐标当屏幕坐标，画对但点不到。
// 用法：node game/tools/test_pawn_tuner.mjs   （失败退出码 1）
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const htmlPath = path.join(here, '..', 'pawn_tuner.html');
const html = fs.readFileSync(htmlPath, 'utf8');
const m = html.match(/<script>([\s\S]*)<\/script>/);
if (!m) { console.error('找不到 <script>'); process.exit(1); }
const code = m[1];

let checks = 0, failures = 0;
const check = (label, ok) => { checks++; if (ok) console.log('  OK   ' + label); else { failures++; console.log('  [FAIL] ' + label); } };

const ctxStub = new Proxy({}, { get: () => () => ({ width: 10 }), set: () => true });
const cvHandlers = {}, winHandlers = {}, els = {};
const stubEl = () => ({
  value: '', textContent: '', innerHTML: '', style: {}, checked: true, dataset: {},
  classList: { add() {}, remove() {}, toggle() {} },
  addEventListener() {}, appendChild() {}, select() {},
  querySelectorAll: () => [], querySelector: () => stubEl(),
  width: 720, height: 700, getContext: () => ctxStub,
  getBoundingClientRect: () => ({ left: 0, top: 0, width: 720, height: 700 }),
});
const documentStub = {
  getElementById: (id) => {
    if (!els[id]) {
      els[id] = stubEl();
      if (id === 'cv') els[id].addEventListener = (ev, fn) => { cvHandlers[ev] = fn; };
    }
    return els[id];
  },
  createElement: () => stubEl(),
  querySelectorAll: () => [],
  activeElement: null,
  addEventListener() {},
};
class ImageStub {
  naturalWidth = 32; naturalHeight = 32; width = 32; height = 32;
  onload = null; onerror = null;
  set src(_v) { setTimeout(() => this.onload && this.onload(), 0); }
  get src() { return ''; }
}
const windowStub = { addEventListener: (ev, fn) => { winHandlers[ev] = fn; } };
globalThis.location = { hash: "" };

const exposed = code + '\n;globalThis.__t = { STATES, dir, getSelected: () => selected, setSelected: (k) => { selected = k; buildRows(); draw(); }, getHandleRects: () => handleRects, distToHandle, layerContentRect, draw };';
new Function('document', 'window', 'Image', 'requestAnimationFrame', exposed)(documentStub, windowStub, ImageStub, (fn) => setTimeout(fn, 0));
await new Promise((r) => setTimeout(r, 500));
const T = globalThis.__t;
const evt = (x, y) => ({ clientX: x, clientY: y });

// ---- 期望的手柄屏幕位置（独立于实现再算一遍）
function expectedHandlePos(name, base, rot) {
  const rad = (rot * Math.PI) / 180;
  const cx = base.x + base.w / 2, cy = base.y + base.h / 2;
  const OFF = 8;
  const local = {
    scale: [base.w / 2 + OFF, base.h / 2 + OFF],
    rot: [0, -base.h / 2 - OFF * 2.6],
  }[name];
  return {
    x: cx + local[0] * Math.cos(rad) - local[1] * Math.sin(rad),
    y: cy + local[0] * Math.sin(rad) + local[1] * Math.cos(rad),
  };
}

console.log('=== 调参器（pawn_tuner.html）===');
T.setSelected('weapon');
await new Promise((r) => setTimeout(r, 20));
const st = T.STATES[T.dir].weapon;

// ① 未旋转时：手柄登记位置必须等于它画的位置
st.rot = 0;
T.draw();
let base = T.layerContentRect('weapon');
let hs = T.getHandleRects();
check('武器层有两个手柄（scale/rot）', hs.length === 2 && hs.some((h) => h.name === 'scale') && hs.some((h) => h.name === 'rot'));
for (const name of ['scale', 'rot']) {
  const got = hs.find((h) => h.name === name);
  const want = expectedHandlePos(name, base, 0);
  check(`未旋转：${name} 登记位置 = 画出来的位置（${got.x.toFixed(1)},${got.y.toFixed(1)} vs ${want.x.toFixed(1)},${want.y.toFixed(1)}）`,
    Math.hypot(got.x - want.x, got.y - want.y) < 0.6);
}

// ② 旋转后：仍然必须一致（这就是「错位」的回归点）
st.rot = -18;
T.draw();
base = T.layerContentRect('weapon');
hs = T.getHandleRects();
for (const name of ['scale', 'rot']) {
  const got = hs.find((h) => h.name === name);
  const want = expectedHandlePos(name, base, -18);
  check(`旋转 -18°：${name} 登记位置 = 画出来的位置（差 ${Math.hypot(got.x - want.x, got.y - want.y).toFixed(2)}px）`,
    Math.hypot(got.x - want.x, got.y - want.y) < 0.6);
}
check('旋转后手柄仍在画布内', hs.every((h) => h.x >= 0 && h.x <= 720 && h.y >= 0 && h.y <= 700));

// ③ 点在手柄上必须命中它（点不到就是用户报的那个 bug）
for (const name of ['scale', 'rot']) {
  const h = hs.find((x) => x.name === name);
  check(`鼠标点在 ${name} 手柄上 -> 命中 ${name}`, T.distToHandle(h.x, h.y) === name);
}

// ④ 拖旋转手柄 40° -> rot 变化 ≈ 40
const rotH = hs.find((h) => h.name === 'rot');
const cx = base.x + base.w / 2, cy = base.y + base.h / 2;
const R = Math.hypot(rotH.x - cx, rotH.y - cy);
const a0 = Math.atan2(rotH.y - cy, rotH.x - cx);
const rotBefore = st.rot;
cvHandlers.mousedown(evt(rotH.x, rotH.y));
winHandlers.mousemove(evt(cx + R * Math.cos(a0 + (40 * Math.PI) / 180), cy + R * Math.sin(a0 + (40 * Math.PI) / 180)));
check(`拖旋转手柄 40°：rot ${rotBefore} -> ${st.rot.toFixed(1)}`, Math.abs(st.rot - (rotBefore + 40)) < 1.0);

// ⑤ 拖缩放手柄 ×1.5 -> sx/sy ×1.5，且 rot 不变
T.draw();
const hs2 = T.getHandleRects();
const scaleH = hs2.find((h) => h.name === 'scale');
const base2 = T.layerContentRect('weapon');
const cx2 = base2.x + base2.w / 2, cy2 = base2.y + base2.h / 2;
const sx0 = st.sx, sy0 = st.sy, rotKeep = st.rot;
cvHandlers.mousedown(evt(scaleH.x, scaleH.y));
winHandlers.mousemove(evt(cx2 + (scaleH.x - cx2) * 1.5, cy2 + (scaleH.y - cy2) * 1.5));
check(`拖缩放手柄 ×1.5：sx ${sx0} -> ${st.sx.toFixed(3)}`, Math.abs(st.sx / sx0 - 1.5) < 0.05);
check(`缩放时 sy 同步（${sy0} -> ${st.sy.toFixed(3)}）`, Math.abs(st.sy / sy0 - 1.5) < 0.05);
check('缩放不改变 rot', Math.abs(st.rot - rotKeep) < 0.01);


// ================================================================ ⑥ 调参器 vs 游戏数据（防漂移）
// 用户 2026-11-24 报「Vodyanitsa 侧面/背面图层被弄乱」——真因是调参器的 PRESETS 是手抄的副本，
// 只抄了 south，east/north 一直是默认值，看起来就像图层坏了。这里把它钉死：
//   a) HTML 里烘入的 FIT_FROM_GAME 必须等于 data/units/*.json；
//   b) 页面启动后，各方向的实际参数必须等于 JSON。
console.log('');
console.log('调参器 vs 游戏数据');
const unitsDir = path.join(here, '..', '..', 'data', 'units');
const gameFit = {};
for (const f of fs.readdirSync(unitsDir).filter((x) => x.endsWith('.json')).sort()) {
  const id = f.replace(/\.json$/, '');
  const cfg = JSON.parse(fs.readFileSync(path.join(unitsDir, f), 'utf8'));
  const pawn = cfg.pawn || {};
  if (pawn.layer_fit && Object.keys(pawn.layer_fit).length > 0) gameFit[id] = pawn.layer_fit;
}
const bakedMatch = html.match(/const FIT_FROM_GAME = ([\s\S]*?);\r?\nconst HEAD_SCALE_FROM_GAME/);
let baked = {};
if (bakedMatch) { try { baked = JSON.parse(bakedMatch[1]); } catch (_e) { baked = {}; } }
for (const id of Object.keys(gameFit)) {
  const g = gameFit[id];
  const b = baked[id] || {};
  for (const d of Object.keys(g)) {
    for (const layer of Object.keys(g[d])) {
      const gv = g[d][layer], bv = b[d] && b[d][layer];
      const same = bv && ['dx','dy','sx','sy'].every((k) => Math.abs(Number(bv[k]) - Number(gv[k])) < 1e-6);
      check(`烘入参数 = 游戏 JSON：${id}/${d}/${layer}`, !!same);
    }
  }
}

// b) 启动后实际状态（页面默认打开 vodyanitsa）
for (const d of ['south', 'east', 'north']) {
  const g = gameFit.vodyanitsa && gameFit.vodyanitsa[d];
  if (!g) continue;
  for (const layer of Object.keys(g)) {
    const st2 = T.STATES[d][layer];
    const ok = st2 && ['dx','dy','sx','sy'].every((k) => Math.abs(Number(st2[k]) - Number(g[layer][k])) < 1e-6);
    check(`页面启动后 ${d}/${layer} 与游戏 JSON 一致`, !!ok);
  }
}


// ⑦ 武器在最下层（背面）：烘入值/页面状态都必须与 JSON 的 weapon_below_dirs 一致
console.log('');
console.log('武器分层（背面在最下层）');
const belowMatch = html.match(/const WEAPON_BELOW_FROM_GAME = ([\s\S]*?);\r?\n/);
let belowBaked = {};
if (belowMatch) { try { belowBaked = JSON.parse(belowMatch[1]); } catch (_e) { belowBaked = {}; } }
for (const f of fs.readdirSync(unitsDir).filter((x) => x.endsWith('.json')).sort()) {
  const id = f.replace(/\.json$/, '');
  const cfg = JSON.parse(fs.readFileSync(path.join(unitsDir, f), 'utf8'));
  const dirs = (cfg.pawn && cfg.pawn.weapon_below_dirs) || [];
  if (dirs.length === 0) continue;
  const bakedDirs = belowBaked[id] || [];
  check(`烘入 weapon_below = 游戏 JSON：${id} (${dirs.join(',')})`,
    dirs.every((d) => bakedDirs.includes(d)) && bakedDirs.length === dirs.length);
  for (const d of ['south', 'east', 'north']) {
    const want = dirs.includes(d);
    const got = !!(T.STATES[d].weapon && T.STATES[d].weapon.below);
    check(`页面 ${d} 的「武器最下层」= ${want}`, got === want);
  }
}

console.log('');
console.log(`检查 ${checks} 项，失败 ${failures} 项`);
process.exit(failures > 0 ? 1 : 0);
