
// game/tools/test_map_editor_dom.mjs
// 真浏览器验收（Edge headless + CDP）：驱动编辑器 UI，验证拖放、重叠拒绝、撤销、导出、多格还原。
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const pagePath = path.join(here, 'map_editor.html');
const shotPath = path.join(here, '_editor_placed.png');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const port = 9333 + Math.floor(Math.random() * 200);

const browser = spawn(EDGE, [
  '--headless=new', '--disable-gpu', '--hide-scrollbars', '--window-size=1600,980',
  '--allow-file-access-from-files', '--remote-debugging-port=' + port,
  '--user-data-dir=' + path.join(here, '_edge_profile'),
  'file:///' + pagePath.replace(/\\/g, '/'),
], { stdio: 'ignore' });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function getPageTarget() {
  for (let i = 0; i < 60; i++) {
    try {
      const res = await fetch('http://127.0.0.1:' + port + '/json/list');
      const list = await res.json();
      const page = list.find((t) => t.type === 'page');
      if (page) return page;
    } catch {}
    await sleep(200);
  }
  throw new Error('连不上 Edge 调试端口');
}

let checks = 0, failures = 0;
const check = (label, ok) => { checks++; if (!ok) { failures++; console.log('  [FAIL] ' + label); } };

const target = await getPageTarget();
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((resolve, reject) => { ws.onopen = resolve; ws.onerror = reject; });
let msgId = 0;
const pending = new Map();
ws.onmessage = (event) => {
  const data = JSON.parse(event.data);
  if (data.id && pending.has(data.id)) { pending.get(data.id)(data); pending.delete(data.id); }
};
function send(method, params) {
  const id = ++msgId;
  return new Promise((resolve) => { pending.set(id, resolve); ws.send(JSON.stringify({ id, method, params: params || {} })); });
}
async function evaluate(expression) {
  const res = await send('Runtime.evaluate', { expression: expression, returnByValue: true, awaitPromise: true });
  if (res.result && res.result.exceptionDetails) throw new Error(JSON.stringify(res.result.exceptionDetails));
  return res.result && res.result.result ? res.result.result.value : undefined;
}

await send('Runtime.enable');
await sleep(900);
await evaluate('new Promise(function (r) { setTimeout(r, 900); })');

console.log('=== 编辑器真浏览器验收 ===');

const state0 = await evaluate('window.__editor.state()');
check('共 6 个分类页签（实际 ' + state0.tabs.length + '）', state0.tabs.length === 6);
check('分类顺序为 地面 植被 树 碎石 墙 家具',
  state0.tabs.map((t) => t.label).join(',') === '地面,植被,树,碎石,墙,家具');
check('素材总数 273（实际 ' + state0.total + '）', state0.total === 273);
check('地面 35 件', state0.tabs[0].count === 35);
check('墙 134 件', state0.tabs[4].count === 134);
check('家具 46 件', state0.tabs[5].count === 46);

const switchTab = await evaluate('(window.__editor.setTab("tree"), document.querySelectorAll("#tabs button.on").length)');
check('切换页签生效（选中 1 个）', switchTab === 1);
const afterSwitch = await evaluate('window.__editor.itemsOf("tree").length');
check('树页签有 14 件', afterSwitch === 14);

const dragExpr = [
  '(function () {',
  '  var card = document.querySelector(".card");',
  '  var rect = card.getBoundingClientRect();',
  '  card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, clientX: rect.left + 5, clientY: rect.top + 5 }));',
  '  var canvas = document.getElementById("canvas");',
  '  var cr = canvas.getBoundingClientRect();',
  '  var px = cr.left + 300, py = cr.top + 260;',
  '  canvas.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: px, clientY: py }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: px, clientY: py }));',
  '  var doc = window.__editor.doc;',
  '  return { count: doc.props.length, item: doc.props[0] ? doc.props[0].item.id : null, x: doc.props[0] ? doc.props[0].x : -1 };',
  '})()',
].join('\n');
const placed = await evaluate(dragExpr);
check('拖放后地图上出现 1 件家具（实际 ' + String(placed.count) + '）', placed.count === 1);
check('放置的是被拖的素材（' + String(placed.item) + '）', String(placed.item).indexOf('assets/ui/plant/') >= 0);

const overlapExpr = [
  '(function () {',
  '  var doc = window.__editor.doc;',
  '  var item = doc.props[0].item;',
  '  var res = doc.addProp(item, doc.props[0].x, doc.props[0].y);',
  '  return { ok: res.ok, reason: res.reason, count: doc.props.length };',
  '})()',
].join('\n');
const overlap = await evaluate(overlapExpr);
check('重叠放置被拒（' + String(overlap.reason) + '）', overlap.ok === false && String(overlap.reason).indexOf('重叠') >= 0);
check('被拒后家具数量不变', overlap.count === 1);

const multiExpr = [
  '(function () {',
  '  var doc = window.__editor.doc;',
  '  var bed = window.__editor.lookup.get("furniture:doublebed_back");',
  '  var res = doc.addProp(bed, 5, 5);',
  '  return { ok: res.ok, w: bed.w, h: bed.h, pieces: bed.pieces.length, complete: bed.complete };',
  '})()',
].join('\n');
const multi = await evaluate(multiExpr);
check('doublebed_back 还原为 2×2（' + multi.w + '×' + multi.h + '，' + multi.pieces + ' 块）',
  multi.ok === true && multi.w === 2 && multi.h === 2 && multi.pieces === 4 && multi.complete === true);

const oobExpr = [
  '(function () {',
  '  var doc = window.__editor.doc;',
  '  var bed = window.__editor.lookup.get("furniture:doublebed_back");',
  '  var res = doc.addProp(bed, doc.width - 1, 2);',
  '  return { ok: res.ok, reason: res.reason };',
  '})()',
].join('\n');
const oob = await evaluate(oobExpr);
check('越界放置被拒（' + String(oob.reason) + '）', oob.ok === false && String(oob.reason).indexOf('超出地图范围') >= 0);

const undone = await evaluate('(document.getElementById("btnUndo").click(), window.__editor.doc.props.length)');
check('点撤销后回到 1 件（实际 ' + String(undone) + '）', undone === 1);

const exported = await evaluate('JSON.stringify(window.__editor.doc.exportJson())');
const parsed = JSON.parse(exported);
check('导出含 size 与 props', Array.isArray(parsed.size) && Array.isArray(parsed.props));
check('导出道具带 item id 与格坐标', parsed.props.length === 1 && typeof parsed.props[0].item === 'string'
  && Number.isInteger(parsed.props[0].x));

const fillExpr = [
  '(function () {',
  '  var doc = window.__editor.doc;',
  '  var find = function (id) { return window.__editor.lookup.get("furniture:" + id); };',
  '  doc.addProp(find("doublebed_front"), 12, 5);',
  '  doc.addProp(find("tablelong_side"), 8, 14);',
  '  doc.addProp(find("shelf_side"), 20, 8);',
  '  doc.addProp(find("tablestovefueled_back"), 26, 16);',
  '  doc.addProp(find("diningchair_side"), 14, 20);',
  '  window.__editor.setZoom(0.9);',
  '  return doc.props.length;',
  '})()',
].join('\n');
const filled = await evaluate(fillExpr);
check('再放 5 件后共 6 件（实际 ' + String(filled) + '）', filled === 6);
await sleep(500);

const shot = await send('Page.captureScreenshot', { format: 'png' });
fs.writeFileSync(shotPath, Buffer.from(shot.result.data, 'base64'));
check('截图已生成', fs.existsSync(shotPath));

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
ws.close();
browser.kill();
setTimeout(() => process.exit(failures > 0 ? 1 : 0), 200);
