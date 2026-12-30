
// game/tools/test_map_editor_dom.mjs
// 真浏览器验收（Edge headless + CDP）：驱动编辑器 UI，验证拖放、重叠拒绝、撤销、导出、多格还原。
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const pagePath = path.join(here, '..', 'map_editor.html');
const shotPath = path.join(here, '_editor_placed.png');
const genShotPath = path.join(here, '_editor_generated.png');
const fixturePath = path.join(here, 'fixtures', 'editor_map.json');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const port = 9333 + Math.floor(Math.random() * 200);

const browser = spawn(EDGE, [
  '--headless=new', '--disable-gpu', '--hide-scrollbars', '--window-size=1600,980',
  '--allow-file-access-from-files', '--remote-debugging-port=' + port,
  '--user-data-dir=' + path.join(os.tmpdir(), 'genshin_editor_edge_' + port),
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
// 等编辑器初始化完成（499 张素材要建 Image，急不得）
let ready = false;
for (let i = 0; i < 30; i++) {
  await sleep(300);
  const type = await evaluate('typeof window.__editor');
  if (type === 'object') { ready = true; break; }
}
check('编辑器初始化完成（window.__editor 可用）', ready);
if (!ready) { console.log('初始化失败，退出'); ws.close(); browser.kill(); setTimeout(() => process.exit(1), 200); }
await sleep(600);

console.log('=== 编辑器真浏览器验收 ===');

const state0 = await evaluate('window.__editor.state()');
check('共 9 个分类页签（实际 ' + state0.tabs.length + '）', state0.tabs.length === 9);
check('分类顺序为 地面 植被 树 碎石 墙 门 栅栏 污渍 家具',
  state0.tabs.map((t) => t.label).join(',') === '地面,植被,树,碎石,墙,门,栅栏,污渍,家具');
check('素材总数 500（实际 ' + state0.total + '）', state0.total === 500);
check('地面 36 件（含镂空地形格 void）', state0.tabs[0].count === 36);
check('墙 128 件（门已拆出）', state0.tabs[4].count === 128);
check('栅栏 176 件', state0.tabs[6].count === 176);
check('门 6 件', state0.tabs[5].count === 6);
check('污渍 18 件', state0.tabs[7].count === 18);
check('家具 78 件', state0.tabs[8].count === 78);

const switchTab = await evaluate('(window.__editor.setTab("tree"), document.querySelectorAll("#tabs button.on").length)');
check('切换页签生效（选中 1 个）', switchTab === 1);
const afterSwitch = await evaluate('window.__editor.itemsOf("tree").length');
check('树页签有 14 件', afterSwitch === 14);

const dragExpr = [
  '(function () {',
  '  window.__editor.setTab("furniture");',
  '  var card = document.querySelector(".card");',
  '  var rect = card.getBoundingClientRect();',
  '  card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, clientX: rect.left + 5, clientY: rect.top + 5 }));',
  '  var canvas = document.getElementById("canvas");',
  '  var cr = canvas.getBoundingClientRect();',
  '  var px = cr.left + 300, py = cr.top + 260;',
  '  canvas.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: px, clientY: py }));',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: px, clientY: py }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: px, clientY: py }));',
  '  var doc = window.__editor.doc;',
  '  return { count: doc.props.length, item: doc.props[0] ? doc.props[0].item.id : null, x: doc.props[0] ? doc.props[0].x : -1 };',
  '})()',
].join('\n');
const placed = await evaluate(dragExpr);
check('拖放后地图上出现 1 件家具（实际 ' + String(placed.count) + '）', placed.count === 1);
check('放置的是选中的家具（' + String(placed.item) + '）', String(placed.item).indexOf('furniture:') === 0);

// R 键旋转：选一件 3×1 长桌，按 R 一次后放置，占用应变 1×3
const rotateExpr = [
  '(function () {',
  '  var ed = window.__editor;',
  '  var table = ed.lookup.get("furniture:tablelong_side");',
  '  ed.setTab("furniture");',
  '  ed.setActiveItem(table.id);',
  '  var cards = Array.prototype.slice.call(document.querySelectorAll(".card"));',
  '  var card = cards.filter(function (c) { return c.dataset.id === "furniture:tablelong_side"; })[0];',
  '  var r = card.getBoundingClientRect();',
  '  card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, clientX: r.left + 5, clientY: r.top + 5 }));',
  '  document.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, key: "r" }));',
  '  var c = document.getElementById("canvas");',
  '  var cr = c.getBoundingClientRect();',
  '  var px = cr.left + 640, py = cr.top + 520;',
  '  c.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: px, clientY: py }));',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: px, clientY: py }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: px, clientY: py }));',
  '  var props = ed.doc.props;',
  '  var last = props[props.length - 1];',
  '  return { w: last ? last.item.w : -1, h: last ? last.item.h : -1, total: props.length };',
  '})()',
].join('\n');
const rotated = await evaluate(rotateExpr);
check('按 R 后放置的 3×1 长桌变成 1×3（实际 ' + rotated.w + '×' + rotated.h + '）', rotated.w === 1 && rotated.h === 3);

const countBeforeOverlap = await evaluate('window.__editor.doc.props.length');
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
check('被拒后家具数量不变（' + overlap.count + ' / ' + countBeforeOverlap + '）', overlap.count === countBeforeOverlap);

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

const beforeUndo = await evaluate('window.__editor.doc.props.length');
const undone = await evaluate('(document.getElementById("btnUndo").click(), window.__editor.doc.props.length)');
check('点撤销后少一件（' + beforeUndo + ' → ' + undone + '）', undone === beforeUndo - 1);

const exported = await evaluate('JSON.stringify(window.__editor.doc.exportJson())');
const parsed = JSON.parse(exported);
check('导出含 size 与 props', Array.isArray(parsed.size) && Array.isArray(parsed.props));
check('导出道具带 item id 与格坐标', parsed.props.length >= 1 && typeof parsed.props[0].item === 'string'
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
const beforeFill = await evaluate('window.__editor.doc.props.length');
const filled = await evaluate(fillExpr);
check('再放 5 件后数量 +5（' + beforeFill + ' → ' + filled + '）', filled === beforeFill + 5);
await sleep(500);

const shot = await send('Page.captureScreenshot', { format: 'png' });
fs.writeFileSync(shotPath, Buffer.from(shot.result.data, 'base64'));
check('截图已生成', fs.existsSync(shotPath));


// ---------------- 区域画笔 + 一键生成 ----------------
const paintResult = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTool("region");',
  '  ed.setBiome("forest");',
  '  ed.setBrush(10);',
  '  var c = document.getElementById("canvas");',
  '  var r = c.getBoundingClientRect();',
  '  function clickCell(x, y) {',
  '    var sx = r.left + (x * 32 + 16) - 0, sy = r.top + (y * 32 + 16) - 0;',
  '    c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: sx, clientY: sy }));',
  '    window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: sx, clientY: sy }));',
  '  }',
  '  for (var i = 0; i < 6; i++) clickCell(6 + i * 3, 8 + i * 2);',
  '  var painted = 0;',
  '  for (var k = 0; k < ed.paint.length; k++) if (ed.paint[k] >= 0) painted++;',
  '  return { painted: painted, tool: true };',
  '})()',
].join('\n'));
check('区域画笔真的涂上了格子（' + paintResult.painted + ' 格）', paintResult.painted > 100);

const genResult = await evaluate('(function () { var r = window.__editor.generateMapFromPainting(); var g = window.__editor.getGenerated(); return { ok: r.ok, regions: r.stats, water: r.water, size: g ? [g.width, g.height] : null }; })()');
check('一键生成成功', genResult.ok === true && genResult.regions >= 1);
check('生成结果尺寸与地图一致', genResult.size && genResult.size[0] === 60 && genResult.size[1] === 40);

const statsText = await evaluate('document.getElementById("genStats").textContent');
check('生成后右侧统计有内容', String(statsText).indexOf('区域') >= 0);

const exportedMap = await evaluate('window.__editor.exportMapJson()');
check('能导出完整地图 JSON', typeof exportedMap === 'string' && exportedMap.length > 1000);
const mapJson = JSON.parse(exportedMap);
check('导出含 size 与 palette', Array.isArray(mapJson.size) && mapJson.size[0] === 60);
check('导出含 terrain 层 RLE（行数 = 高度）', Array.isArray(mapJson.layers.terrain) && mapJson.layers.terrain.length === 40);
check('导出含 grass/trees/debris 层', ['grass', 'trees', 'debris'].every((k) => Array.isArray(mapJson.layers[k])));
check('地形 palette 名字是地图素材名（不是 res 路径）', mapJson.palette.terrain.every((n) => !String(n).startsWith('res://')));


// 画湖再生成
const lakeResult = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTool("lake");',
  '  ed.setBrush(6);',
  '  var c = document.getElementById("canvas");',
  '  var r = c.getBoundingClientRect();',
  '  var sx = r.left + (20 * 32 + 16), sy = r.top + (20 * 32 + 16);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: sx, clientY: sy }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: sx, clientY: sy }));',
  '  var out = ed.generateMapFromPainting();',
  '  return { ok: out.ok, water: out.water };',
  '})()',
].join('\n'));
check('画湖后生成出水域（' + lakeResult.water + ' 格）', lakeResult.ok === true && lakeResult.water > 0);
const mapWithLake = await evaluate('window.__editor.exportMapJson()');
const lakeJson = JSON.parse(mapWithLake);
const hasWaterTile = (lakeJson.palette.terrain || []).some((n) => String(n).indexOf('water') >= 0 || n === 'ocean');
check('含湖导出里真的有水贴图（palette: ' + (lakeJson.palette.terrain || []).join(',') + '）', hasWaterTile);
fs.mkdirSync(path.dirname(fixturePath), { recursive: true });
fs.writeFileSync(fixturePath, mapWithLake, 'utf8');
check('已把「含湖」的地图写成 Godot 测试夹具', fs.existsSync(fixturePath));
await sleep(400);
const genShot = await send('Page.captureScreenshot', { format: 'png' });
fs.writeFileSync(genShotPath, Buffer.from(genShot.result.data, 'base64'));
check('生成后截图已保存', fs.existsSync(genShotPath));

// ---------------- 手绘层：墙 + 污渍 ----------------
const handResult = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var walls = ed.itemsOf("wall");',
  '  ed.setActiveItem(walls[0].id);',
  '  ed.setTool("paint");',
  '  ed.setBrush(3);',
  '  var c = document.getElementById("canvas");',
  '  var r = c.getBoundingClientRect();',
  '  var sx = r.left + (10 * 32 + 16), sy = r.top + (10 * 32 + 16);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: sx, clientY: sy }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: sx, clientY: sy }));',
  '  var filth = ed.itemsOf("filth");',
  '  ed.setActiveItem(filth[0].id);',
  '  ed.setBrush(2);',
  '  var fsx = r.left + (30 * 32 + 16), fsy = r.top + (28 * 32 + 16);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: fsx, clientY: fsy }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: fsx, clientY: fsy }));',
  '  return { walls: ed.hand.walls.size, filth: ed.hand.filth.size, wallId: walls[0].id, filthId: filth[0].id };',
  '})()',
].join('\n'));
check('墙笔刷真的画上了（' + handResult.walls + ' 格）', handResult.walls > 0);
check('污渍笔刷真的画上了（' + handResult.filth + ' 格）', handResult.filth > 0);

const handExport = JSON.parse(await evaluate('window.__editor.exportMapJson()'));
check('导出含 walls 层', Array.isArray(handExport.layers.walls) && handExport.layers.walls.length === 40);
check('导出含 filth 层', Array.isArray(handExport.layers.filth) && handExport.layers.filth.length === 40);
check('walls 的 palette 是 res 路径', Array.isArray(handExport.palette.walls) && handExport.palette.walls.every((n) => String(n).startsWith('res://')));
// 夹具在「区域 + 湖 + 手绘墙/污渍」都画完之后再写，Godot 侧才能覆盖所有层
fs.writeFileSync(fixturePath, JSON.stringify(handExport), 'utf8');
check('夹具已更新为含墙与污渍的最终结果', fs.existsSync(fixturePath));

// 清空区域后再生成必须被拒绝（不静默）
const emptyResult = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTool("erase");',
  '  ed.setBrush(12);',
  '  var c = document.getElementById("canvas");',
  '  var r = c.getBoundingClientRect();',
  '  for (var y = 0; y < 40; y += 6) for (var x = 0; x < 60; x += 6) {',
  '    var sx = r.left + (x * 32 + 16), sy = r.top + (y * 32 + 16);',
  '    c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: sx, clientY: sy }));',
  '    window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: sx, clientY: sy }));',
  '  }',
  '  var before = window.__editor.getGenerated();',
  '  var out = ed.generateMapFromPainting();',
  '  return { ok: out.ok, err: document.getElementById("err").textContent, keptOld: !!before };',
  '})()',
].join('\n'));
check('没有区域时生成被拒绝', emptyResult.ok === false);
check('拒绝时给出了提示（' + emptyResult.err + '）', String(emptyResult.err).indexOf('先画') >= 0 || String(emptyResult.err).length > 0);


// ---------------- 平移：拖拽工具 / 右键拖动 / 右键点删除 ----------------
const panTest = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var canvas = document.getElementById("canvas");',
  '  var r = canvas.getBoundingClientRect();',
  '  var cx = r.left + 400, cy = r.top + 300;',
  '  var before = ed.getCam();',
  '  document.getElementById("toolPan").click();',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: cx, clientY: cy }));',
  '  canvas.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: cx + 120, clientY: cy + 40 }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: cx + 120, clientY: cy + 40 }));',
  '  var after = ed.getCam();',
  '  return { hadPanTool: !!document.getElementById("toolPan"), dx: after.x - before.x, dy: after.y - before.y };',
  '})()',
].join('\n'));
check('工具条有「拖拽」按钮', panTest.hadPanTool === true);
check('拖拽工具左键拖动会平移地图（dx=' + Math.round(panTest.dx) + '）', panTest.dx < -10);

const rightDragTest = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var canvas = document.getElementById("canvas");',
  '  var r = canvas.getBoundingClientRect();',
  '  var cx = r.left + 400, cy = r.top + 300;',
  '  document.getElementById("toolProp").click();',
  '  var before = ed.getCam();',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 2, clientX: cx, clientY: cy }));',
  '  canvas.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: cx - 90, clientY: cy }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, button: 2, clientX: cx - 90, clientY: cy }));',
  '  var after = ed.getCam();',
  '  return { dx: after.x - before.x };',
  '})()',
].join('\n'));
check('右键拖动也能平移（dx=' + Math.round(rightDragTest.dx) + '）', rightDragTest.dx > 10);

const rightClickDelete = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var props = ed.doc.props;',
  '  if (!props.length) return { ok: false, reason: "没有家具" };',
  '  var target = props[props.length - 1];',
  '  var canvas = document.getElementById("canvas");',
  '  var r = canvas.getBoundingClientRect();',
  '  var zoom = ed.getCam().zoom;',
  '  var cam = ed.getCam();',
  '  var px = r.left + (target.x * 32 + 16 - cam.x) * zoom;',
  '  var py = r.top + (target.y * 32 + 16 - cam.y) * zoom;',
  '  var before = props.length;',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 2, clientX: px, clientY: py }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, button: 2, clientX: px, clientY: py }));',
  '  return { ok: true, before: before, after: ed.doc.props.length };',
  '})()',
].join('\n'));
check('右键点（不拖动）删除家具（' + rightClickDelete.before + ' → ' + rightClickDelete.after + '）',
  rightClickDelete.ok === false || rightClickDelete.after === rightClickDelete.before - 1);


// ---------------- 出生格与单位关联 ----------------
const rosterInfo = await evaluate('window.__editor.roster.length');
check('名册有 37 个单位（data/units 全量）', rosterInfo === 37);

const spawnTest = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var canvas = document.getElementById("canvas");',
  '  var r = canvas.getBoundingClientRect();',
  '  ed.setSpawnConfig("layla");',
  '  var px = r.left + (20 * 32 + 16), py = r.top + (20 * 32 + 16);',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: px, clientY: py }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: px, clientY: py }));',
  '  var first = ed.getSpawns();',
  '  // 同一单位再放一次 → 应该被拒',
  '  var px2 = r.left + (24 * 32 + 16), py2 = r.top + (24 * 32 + 16);',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: px2, clientY: py2 }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: px2, clientY: py2 }));',
  '  var afterDup = ed.getSpawns();',
  '  // 敌方单位放一个',
  '  ed.setSpawnFaction("enemy");\n  ed.setSpawnConfig("vesna");',
  '  var px3 = r.left + (40 * 32 + 16), py3 = r.top + (10 * 32 + 16);',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: px3, clientY: py3 }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: px3, clientY: py3 }));',
  '  var finalSpawns = ed.getSpawns();',
  '  return { first: first, afterDup: afterDup.length, finalSpawns: finalSpawns, err: document.getElementById("err").textContent };',
  '})()',
].join('\n'));
check('点画布放下了 1 个出生格', spawnTest.first.length >= 1);
check('同一单位重复放置被拒（数量 ' + spawnTest.afterDup + '）', spawnTest.afterDup === spawnTest.first.length);
check('可以放敌方阵营的出生格（' + JSON.stringify(spawnTest.finalSpawns) + '）', spawnTest.finalSpawns.some((s) => s.faction === 'enemy' && s.config === 'vesna'));

const mapWithSpawns = JSON.parse(await evaluate('window.__editor.exportMapJson()'));
check('导出地图 JSON 带 spawns', Array.isArray(mapWithSpawns.spawns) && mapWithSpawns.spawns.length >= 2);
check('spawns 含单位与格坐标', typeof mapWithSpawns.spawns[0].config === 'string' && Array.isArray(mapWithSpawns.spawns[0].cell));
check('spawns 带阵营 faction', mapWithSpawns.spawns.every((s) => typeof s.faction === 'string' && s.faction.length > 0));

const levelJson = JSON.parse(await evaluate('window.__editor.exportLevelJson()'));
check('导出关卡 JSON 有 units 与 grid_size', Array.isArray(levelJson.units) && Array.isArray(levelJson.grid_size));
check('关卡单位带 config/side/cell', levelJson.units.every((u) => u.config && u.side && Array.isArray(u.cell)));
check('关卡单位数量 = 出生格数量', levelJson.units.length === mapWithSpawns.spawns.length);
const levelPath = path.join(here, '..', 'tests', 'fixtures', 'editor_level.json');
fs.writeFileSync(levelPath, JSON.stringify(levelJson), 'utf8');
check('已把导出的关卡 JSON 写成 Godot 夹具', fs.existsSync(levelPath));
await sleep(300);
const spawnShot = await send('Page.captureScreenshot', { format: 'png' });
fs.writeFileSync(path.join(here, '_editor_spawns.png'), Buffer.from(spawnShot.result.data, 'base64'));
check('出生格截图已保存', fs.existsSync(path.join(here, '_editor_spawns.png')));

// ---------------- 导入地图 ----------------
const imported = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var json = ' + JSON.stringify(JSON.stringify(mapWithSpawns)) + ';',
  '  var result = ed.importMapJson(JSON.parse(json));',
  '  return { ok: result.ok, size: [ed.doc.width, ed.doc.height], props: ed.doc.props.length, spawns: ed.doc.spawns.length };',
  '})()',
].join('\n'));
check('导入地图成功', imported.ok === true);
check('导入后尺寸一致（' + imported.size.join('×') + '）', imported.size[0] === mapWithSpawns.size[0] && imported.size[1] === mapWithSpawns.size[1]);
check('导入后出生格恢复（' + imported.spawns + '）', imported.spawns === mapWithSpawns.spawns.length);


// ---------------- 名册来源（烘入 vs 实时） ----------------
const rosterMeta = await evaluate('({ source: window.__editor.rosterSource(), count: window.__editor.roster.length, text: document.getElementById("rosterSource").textContent })');
check('名册来源是 live 或 baked（实际 ' + rosterMeta.source + '）', rosterMeta.source === 'live' || rosterMeta.source === 'baked');
check('界面明确了名册来源（' + rosterMeta.text + '）', String(rosterMeta.text).indexOf('名册来源') >= 0);
check('名册 37 个单位', rosterMeta.count === 37);

const reloaded = await evaluate('window.__editor.reloadRoster()');
check('点「重新读取名册」不报错（返回 ' + reloaded + '）', reloaded === true || reloaded === false);


// ---------------- 载入底图（data/maps 预置） ----------------
const presets = await evaluate('window.__editor.presets()');
check('预置里有 fairy_village_01', presets.includes('fairy_village_01'));
const loaded = await evaluate('window.__editor.loadPreset("fairy_village_01")');
check('载入妖精村底图成功', loaded.ok === true);
const loadedSize = await evaluate('[window.__editor.doc.width, window.__editor.doc.height]');
check('载入后尺寸 115×90（' + loadedSize.join('×') + '）', loadedSize[0] === 115 && loadedSize[1] === 90);
const terrainStats = await evaluate('(function(){var g=window.__editor.getGenerated(); if(!g) return {g:false}; var n=0; for (var i=0;i<g.terrainNames.length;i++) if (g.terrainNames[i]) n++; return {g:true, n:n, sample:g.terrainNames.slice(0,6)};})()');
check('载入后地形非空（' + JSON.stringify(terrainStats) + '）', terrainStats.g === true && terrainStats.n > 10000);


// ---------------- 波次添加器 ----------------
// 妖精村预置现在是**完整单文件导出**（自带 units/waves），载入后波次=4；
// 这一段测的是「空文档新增波次」，所以先清空出生格与波次。
await evaluate('(function () { var ed = window.__editor; ed.doc.spawns = []; ed.doc.waveCount = 1; ed.refreshWavePanel(); ed.setWave(0); return true; })()');
const waveBefore = await evaluate('window.__editor.getWaveCount()');
check('默认 1 波', waveBefore === 1);
const newWave = await evaluate('window.__editor.addWave()');
check('新增波次返回 1', newWave === 1);
const waveSelectOptions = await evaluate('document.getElementById("waveSelect").options.length');
check('波次下拉有 2 项', waveSelectOptions === 2);
await evaluate('window.__editor.resetCamera()');
const wavePlaced = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setSpawnFaction("enemy");',
  '  ed.setWave(1);',
  '  ed.setSpawnConfig("fatui_guerrilla");',
  '  var canvas = document.getElementById("canvas");',
  '  var r = canvas.getBoundingClientRect();',
  '  var px = r.left + (8 * 32 + 16), py = r.top + (8 * 32 + 16);',
  '  canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: px, clientY: py }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: px, clientY: py }));',
  '  var placed = ed.getSpawns().find(function (s) { return s.config === "fatui_guerrilla"; });',
  '  return { wave: placed ? placed.wave : -1, count: ed.getWaveCount(), spawns: ed.getSpawns(), cfg: ed.doc.width };',
  '})()',
].join('\n'));
check('放在第 1 波的出生格带 wave=1（' + JSON.stringify(wavePlaced) + '）', wavePlaced.wave === 1);
const levelWithWave = JSON.parse(await evaluate('window.__editor.exportLevelJson()'));
check('导出关卡带 waves', Array.isArray(levelWithWave.waves) && levelWithWave.waves.length === 1);
check('第 1 波触发 flow_start（进入战斗流程才入场）', levelWithWave.waves[0].trigger.type === 'flow_start');
check('第 1 波包含刚从编辑器放的敌人', levelWithWave.waves[0].units.some((u) => u.config === 'fatui_guerrilla'));


// ---------------- 单位与出生格：页签 + 滚动 + 中文名 ----------------
const rosterTabsInfo = await evaluate([
  '(function () {',
  '  var tabs = Array.from(document.querySelectorAll("#rosterTabs button"));',
  '  var list = Array.from(document.querySelectorAll("#roster .unit-group button")).map(function (b) { return b.dataset.config; });',
  '  var roster = document.getElementById("roster");',
  '  var style = getComputedStyle(roster);',
  '  var right = document.getElementById("right");',
  '  return { tabs: tabs.map(function (b) { return b.dataset.group; }), list: list,',
  '    overflow: style.overflowY, maxHeight: style.maxHeight, width: right.getBoundingClientRect().width,',
  '    name: window.__editor.getUnitName("alyosha") };',
  '})()',
].join('\n'));
check('单位模块有 6 个页签', rosterTabsInfo.tabs.length === 6);
check('页签顺序（NPC/我方/Normal/Elite/Inscribed/BOSS）',
  rosterTabsInfo.tabs.join(',') === 'ally_npc,ally,enemy_normal,enemy_elite,enemy_inscribed,enemy_boss');
check('默认页签显示阿廖莎', rosterTabsInfo.list.includes('alyosha'));
check('右侧栏宽度 ≥340（' + Math.round(rosterTabsInfo.width) + 'px）', rosterTabsInfo.width >= 340);
check('名册内部有滚动条（overflow-y=' + rosterTabsInfo.overflow + '，max-height=' + rosterTabsInfo.maxHeight + '）',
  rosterTabsInfo.overflow === 'auto' && rosterTabsInfo.maxHeight !== 'none');
check('中文名查询正常（' + rosterTabsInfo.name + '）', rosterTabsInfo.name.indexOf('阿廖莎') >= 0);

const tabSwitch = await evaluate([
  '(function () {',
  '  var tabs = Array.from(document.querySelectorAll("#rosterTabs button"));',
  '  function click(group) { var b = tabs.find(function (x) { return x.dataset.group === group; }); if (b) b.click(); }',
  '  function list() { return Array.from(document.querySelectorAll("#roster .unit-group button")).map(function (b) { return b.dataset.config; }); }',
  '  click("ally");',
  '  var ally = list();',
  '  click("enemy_elite");',
  '  var elite = list();',
  '  click("enemy_inscribed");',
  '  var inscribed = list();',
  '  click("ally_npc");',
  '  return { ally: ally, elite: elite, inscribed: inscribed };',
  '})()',
].join('\n'));
check('我方页签 17 人（含薇斯纳/沃雅妮莎）', tabSwitch.ally.length === 17
  && tabSwitch.ally.includes('vesna') && tabSwitch.ally.includes('vodyanitsa'));
check('敌方 Elite 页签 8 人', tabSwitch.elite.length === 8
  && tabSwitch.elite.includes('fatui_7thguard_captain') && tabSwitch.elite.includes('fatui_7thguard_arsonist'));
check('敌方 Inscribed 页签 3 人（元帅/政委/指挥官）', tabSwitch.inscribed.length === 3
  && tabSwitch.inscribed.includes('fatui_psychics_marshal') && tabSwitch.inscribed.includes('fatui_commissar')
  && tabSwitch.inscribed.includes('fatui_commander'));

// ---------------- 多格家具分片绘制（不是每片拉伸到整件尺寸） ----------------
const pieceRects = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var bed = ed.TABS.find(function (t) { return t.id === "furniture"; }).items.find(function (i) { return i.w === 2 && i.h === 1; });',
  '  var bedRects = ed.getPieceRects(bed.id, 10, 10);',
  '  var treeTab = ed.TABS.find(function (t) { return t.id === "tree"; });',
  '  var tree = treeTab.items[0];',
  '  var treeRects = ed.getPieceRects(tree.id, 10, 10);',
  '  return { bed: bedRects, tree: treeRects };',
  '})()',
].join('\n'));
check('2×1 床的每一片仍按 1 格绘制（' + JSON.stringify(pieceRects.bed) + '）',
  pieceRects.bed.length === 2 && pieceRects.bed.every(function (r) { return r.w === 32 && r.h === 32; }));
check('2×2 视觉的树按 2 格绘制（' + JSON.stringify(pieceRects.tree) + '）',
  pieceRects.tree.length === 1 && pieceRects.tree[0].w === 64 && pieceRects.tree[0].h === 64);

// ---------------- 家具幽灵预览 + R 旋转 ----------------
const dragState = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var canvas = document.getElementById("canvas");',
  '  var r = canvas.getBoundingClientRect();',
  '  var card = document.querySelector("#list .card");',
  '  card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0 }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, button: 0 }));',
  '  var immediate = ed.getDragState();',
  '  canvas.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: r.left + (10 * 32 + 16), clientY: r.top + (10 * 32 + 16) }));',
  '  var before = ed.getDragState();',
  '  var search = document.getElementById("search");',
  '  search.focus();',
  '  card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0 }));',
  '  document.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, key: "r" }));',
  '  var after = ed.getDragState();',
  '  return { immediate: immediate, before: before, after: after, active: document.activeElement ? document.activeElement.id : "" };',
  '})()',
].join('\n'));
check('选中即出现幽灵（' + JSON.stringify(dragState.immediate) + '）',
  dragState.immediate.dragging === true && dragState.immediate.ghost !== null);
check('点击（含 mouseup）后幽灵仍在（' + JSON.stringify(dragState.before.ghost) + '）',
  dragState.before.dragging === true && dragState.before.ghost !== null);
check('搜索框有焦点时点家具 + R 也能旋转幽灵（' + (dragState.after.rotation * 90) + '°）',
  dragState.after.rotation === 1 && dragState.active !== "search");

const imeRotate = await evaluate([
  '(function () {',
  '  var before = window.__editor.getDragState().rotation;',
  '  document.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, key: "Process", code: "KeyR" }));',
  '  return { before: before, after: window.__editor.getDragState().rotation };',
  '})()',
].join('\n'));
check('中文输入法下（key=Process, code=KeyR）也能旋转（' + imeRotate.before + '→' + imeRotate.after + '）',
  imeRotate.after === (imeRotate.before + 1) % 4);

const rotateButton = await evaluate([
  '(function () {',
  '  var before = window.__editor.getDragState().rotation;',
  '  document.getElementById("btnRotateGhost").click();',
  '  return { before: before, rotation: window.__editor.getDragState().rotation, build: document.getElementById("stBuild").textContent };',
  '})()',
].join('\n'));
check('旋转按钮可用（' + rotateButton.before + '→' + rotateButton.rotation + '，版本 ' + rotateButton.build + '）',
  rotateButton.rotation === (rotateButton.before + 1) % 4 && rotateButton.build === 'v2026-11-27k');

// 清理拖拽状态，避免影响后续用例
await evaluate('window.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, key: "Escape" }))');

// ---------------- 导出关卡 JSON 再导入（不是地图 JSON 也要能用） ----------------
const levelRoundtrip = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.doc.spawns = [];',
  '  ed.doc.waveCount = 1;',
  '  ed.doc.addWave();',
  '  ed.doc.addSpawn("layla", "PLAYER", 5, 5, "ally", 0);',
  '  ed.doc.addSpawn("vesna", "PLAYER", 7, 5, "ally", 0);',
  '  ed.doc.addSpawn("fatui_guerrilla", "ENEMY", 9, 5, "enemy", 1);',
  '  var level = ed.doc.exportLevel("probe_level", ed.roster);',
  '  var result = ed.importMapJson(level);',
  '  return { ok: result.ok, kind: result.kind, units: result.units, waves: result.waves,',
  '    spawns: ed.doc.spawns.length, waveCount: ed.doc.waveCount };',
  '})()',
].join('\n'));
check('导出关卡 JSON 再导入成功（' + JSON.stringify(levelRoundtrip) + '）',
  levelRoundtrip.ok === true && levelRoundtrip.kind === 'level' && levelRoundtrip.units === 3);
check('关卡导入恢复出生格与波次', levelRoundtrip.spawns === 3 && levelRoundtrip.waveCount === 2);

// P0-1：导出契约/校验/道具逻辑字段
const exportContract = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var f = ed.TABS.find(function (t) { return t.id === "furniture"; }).items[0];',
  '  var placed = ed.doc.addProp(f, 50, 5);',
  '  var bundle = JSON.parse(ed.exportBundleJson());',
  '  var prop = bundle.props[bundle.props.length - 1];',
  '  var badError = "";',
  '  try { ed.validateExportForTest({ palette: { terrain: [], grass: ["res://nope.png"], trees: [], debris: [], walls: [], filth: [] }, props: [] }); }',
  '  catch (error) { badError = error.message; }',
  '  return { schema: bundle.schema_version, prop: prop, badError: badError };',
  '})()',
].join('\n'));
check('导出的家具带 w/h/rotated/kind 逻辑字段（' + JSON.stringify(exportContract.prop) + '）',
  exportContract.prop && exportContract.prop.w >= 1 && exportContract.prop.h >= 1
  && typeof exportContract.prop.rotated === 'number' && !!exportContract.prop.kind);
check('单文件带 schema_version=2', exportContract.schema === 2);
check('未登记素材会让导出校验失败（' + exportContract.badError.slice(0, 40) + '）',
  exportContract.badError.includes('grass') && exportContract.badError.includes('nope.png'));

// 单文件 JSON：地图 + 单位/波次在同一层
const mergedExport = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var bundle = JSON.parse(ed.exportBundleJson());',
  '  ed.doc.resize(40, 30);',
  '  var result = ed.importMapJson(bundle);',
  '  return { size: bundle.size, grid: bundle.grid_size, units: bundle.units.length,',
  '    waves: bundle.waves.length, result: result, finalSize: [ed.doc.width, ed.doc.height],',
  '    terrain: ed.getTerrainName(5, 5) };',
  '})()',
].join('\n'));
check('单文件 JSON 同时含地图与单位（' + JSON.stringify(mergedExport) + '）',
  mergedExport.size[0] === mergedExport.grid[0] && mergedExport.size[1] === mergedExport.grid[1]
  && Array.isArray(mergedExport.units) === false && mergedExport.units >= 0
  && mergedExport.result.ok === true && mergedExport.finalSize[0] === mergedExport.size[0]
  && mergedExport.finalSize[1] === mergedExport.size[1]);

// 关卡 JSON 内嵌地图：单文件能还原整张图
const levelBundle = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.doc.resize(60, 40);',
  '  var g = ed.TABS.find(function (t) { return t.id === "ground"; });',
  '  var soil = g.items.find(function (i) { return i.label === "soil"; }) || g.items[0];',
  '  ed.setTab("ground"); ed.setToolByName("paint"); ed.setActiveItem(soil.id); ed.paintCells(10, 10);',
  '  var bundle = JSON.parse(ed.exportLevelBundleJson());',
  '  ed.doc.resize(40, 30);',
  '  var result = ed.importMapJson(bundle);',
  '  return { mapSize: bundle.map && bundle.map.size, result: result,',
  '    size: [ed.doc.width, ed.doc.height], terrain: ed.getTerrainName(10, 10) };',
  '})()',
].join('\n'));
check('关卡 JSON 内嵌地图并单文件还原（' + JSON.stringify(levelBundle) + '）',
  levelBundle.mapSize && levelBundle.result.ok === true
  && levelBundle.size[0] === levelBundle.mapSize[0] && levelBundle.size[1] === levelBundle.mapSize[1]
  && levelBundle.terrain !== null);

// 导入地图（size 与当前画布不同）必须扩充/调整画布
const mapResize = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.doc.resize(40, 30);',
  '  var result = ed.importMapJson({ size: [115, 90], props: [], spawns: [] });',
  '  return { ok: result.ok, size: [ed.doc.width, ed.doc.height],',
  '    inputs: [document.getElementById("inW").value, document.getElementById("inH").value] };',
  '})()',
].join('\n'));
check('导入 115×90 地图自动扩充画布（' + JSON.stringify(mapResize) + '）',
  mapResize.ok === true && mapResize.size[0] === 115 && mapResize.size[1] === 90
  && mapResize.inputs[0] === '115' && mapResize.inputs[1] === '90');
await evaluate('window.__editor.loadPreset("fairy_village_01")');

// 关卡尺寸与当前画布不一致：不拦，自动调整画布
const levelResize = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.doc.resize(40, 30);',
  '  var wallTab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  ed.setTab("wall"); ed.setToolByName("paint"); ed.setActiveItem(wallTab.items[0].id); ed.paintCells(5, 5);',
  '  var result = ed.importMapJson({ grid_size: [115, 90], units: [{',
  '    config: "fatui_guerrilla", side: "ENEMY", faction: "enemy", cell: [100, 80]',
  '  }], waves: [] });',
  '  return { ok: result.ok, resized: result.resized, kind: result.kind,',
  '    size: [ed.doc.width, ed.doc.height], spawns: ed.doc.spawns.map(function (s) { return [s.x, s.y]; }),',
  '    wallKept: ed.getWallItem(5, 5) !== null };',
  '})()',
].join('\n'));
check('关卡尺寸不一致不拦导入，自动调整画布（' + JSON.stringify(levelResize) + '）',
  levelResize.ok === true && levelResize.resized === true && levelResize.kind === 'level'
  && levelResize.size[0] === 115 && levelResize.size[1] === 90
  && levelResize.spawns.length === 1 && levelResize.spawns[0][0] === 100 && levelResize.spawns[0][1] === 80
  && levelResize.wallKept === true);

// ---------------- 墙自动连接（同材质 16 变体按四邻选形） ----------------
await evaluate(`(function () {
  var ed = window.__editor;
  var tab = ed.TABS.find(function (t) { return t.id === 'wall'; });
  var base = tab.items.find(function (i) { return i.dir === 'wall_atlas_smooth'; });
  ed.setToolByName('paint');
  ed.setBrush(1);
  ed.setActiveItem(base.id);
  ed.paintCells(5, 5);
  ed.paintCells(6, 5);
  ed.paintCells(6, 6);
  return true;
})()`);
await sleep(1600);
const wallVariants = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  function id(x, y) { var it = ed.getWallItem(x, y); return it ? it.id.split("/").pop() : null; }',
  '  return { a: id(5, 5), b: id(6, 5), c: id(6, 6) };',
  '})()',
].join('\n'));
check('墙自动连接：三点各自选了不同变体（' + JSON.stringify(wallVariants) + '）',
  wallVariants.a !== wallVariants.b && wallVariants.b !== wallVariants.c);
check('墙自动连接：拐角/端点符合四邻 mask（期望 r3c2 / r0c0 / r3c1）',
  wallVariants.a === 'r3c2.png' && wallVariants.b === 'r0c0.png' && wallVariants.c === 'r3c1.png');


// 栅栏：页面按系列折叠
const fenceFold = await evaluate([
  '(function () {',
  '  var ed = window.__editor; ed.setTab("fence");',
  '  var bodies = Array.prototype.map.call(document.querySelectorAll("#list .series-items"), function (b) { return getComputedStyle(b).display; });',
'  return { series: document.querySelectorAll("#list .series").length, visible: bodies.filter(function (d) { return d !== "none"; }).length };',
  '})()',
].join('\n'));
check('栅栏按 11 个系列折叠（' + JSON.stringify(fenceFold) + '）',
  fenceFold.series === 11 && fenceFold.visible === 0);

// 栅栏：复用墙的四邻自动连接
const fenceAuto = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTab("fence");',
  '  var items = ed.TABS.find(function (t) { return t.id === "fence"; }).items;',
  '  var dir = items[0].dir;',
  '  for (var x = 50; x <= 52; x++) { ed.setToolByName("erase"); ed.paintCells(x, 40); }',
  '  ed.setToolByName("paint"); ed.setActiveItem(items[0].id);',
  '  ed.paintCells(50, 40); ed.paintCells(51, 40); ed.paintCells(52, 40);',
  '  function id(x) { var it = ed.getWallItem(x, 40); return it ? it.id.split("/").pop() : null; }',
  '  return { dir: dir, a: id(50), b: id(51), c: id(52) };',
  '})()',
].join('\n'));
check('栅栏四邻自动连接（' + JSON.stringify(fenceAuto) + '）',
  fenceAuto.a && fenceAuto.a !== fenceAuto.b && fenceAuto.b !== fenceAuto.c);

const fenceCorner = await evaluate([
  '(function () {',
  '  var ed = window.__editor; ed.setTab("fence"); var item = ed.TABS.find(function(t){return t.id==="fence";}).items[0];',
  '  ed.setToolByName("erase"); for (var y=40;y<=42;y++) for (var x=50;x<=52;x++) ed.paintCells(x,y);',
  '  ed.setToolByName("paint"); ed.setActiveItem(item.id);',
  '  ed.paintCells(50,40); ed.paintCells(51,40); ed.paintCells(50,41);',
  '  var it=ed.getWallItem(50,40);',
  '  return { mask: ed.getWallMask(50,40), id: it?it.id.split("/").pop():null, right:ed.getWallMask(51,40), down:ed.getWallMask(50,41) };',
  '})()',
].join('\n'));
check('栅栏 E+S 角连接（' + JSON.stringify(fenceCorner) + '）', fenceCorner.mask === 6 && fenceCorner.id === 'r2c2');

const fenceCanvasShot = await send('Page.captureScreenshot', { format: 'png' });
if (fenceCanvasShot.result && fenceCanvasShot.result.data) {
  fs.writeFileSync('D:\\Genshin_chess\\_fence_canvas.png', Buffer.from(fenceCanvasShot.result.data, 'base64'));
}
// 回归：先点墙，再点颜色，拉出来的墙必须带染色（不能因为「启用染色」没勾而变白）
const wallTintOrder = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTab("wall");',
  '  var head = document.querySelector("#list .series-head");',
  '  head.click();',
  '  var swatch = Array.prototype.find.call(document.querySelectorAll("#tintSwatches button"), function (b) { return b.dataset.color === "#c00000"; });',
  '  swatch.click();',
  '  ed.paintCells(50, 20);',
  '  return { tint: ed.getWallTint(50, 20), enabled: ed.getTintEnabled(), item: ed.getHandItem("walls", 50, 20) };',
  '})()',
].join('\n'));
check('先选墙再点颜色：墙格自动带染色（' + JSON.stringify(wallTintOrder) + '）',
  wallTintOrder.item && wallTintOrder.tint === '#c00000' && wallTintOrder.enabled === true);

// 回归：按住鼠标拖墙期间，幽灵墙按「真实墙 + 当前拖拽幽灵墙」共同算四邻变体
const dragGhost = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setToolByName("erase");',
  '  ed.paintCells(20, 15); ed.paintCells(21, 15); ed.paintCells(22, 15);',
  '  var tab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  var base = tab.items.find(function (i) { return i.dir === "wall_atlas_smooth"; });',
  '  ed.setToolByName("paint"); ed.setBrush(1); ed.setActiveItem(base.id);',
  '  ed.paintCells(22, 15);',
  '  var c = document.getElementById("canvas"); var rect = c.getBoundingClientRect();',
  '  var a = ed.getCellScreen(20, 15), b = ed.getCellScreen(21, 15);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: rect.left + a[0] + 1, clientY: rect.top + a[1] + 1 }));',
  '  c.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: rect.left + b[0] + 1, clientY: rect.top + b[1] + 1 }));',
  '  function name(id) { return id ? id.split("/").pop() : null; }',
  '  var before = { p20: name(ed.getWallPreviewItem(20, 15)), p21: name(ed.getWallPreviewItem(21, 15)), drag: ed.getPaintDrag() };',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: rect.left + b[0] + 1, clientY: rect.top + b[1] + 1 }));',
  '  before.actual20 = ed.getWallItem(20, 15) ? ed.getWallItem(20, 15).id.split("/").pop() : null;',
  '  before.actual21 = ed.getWallItem(21, 15) ? ed.getWallItem(21, 15).id.split("/").pop() : null;',
  '  return before;',
  '})()',
].join('\n'));
check('拖墙幽灵：按下未松时就按相邻真实墙/幽灵墙选形（' + JSON.stringify(dragGhost) + '）',
  dragGhost.drag && dragGhost.drag.count === 2
  && dragGhost.p20 === 'r3c2.png' && dragGhost.p21 === 'r1c2.png'
  && dragGhost.actual20 === 'r3c2.png' && dragGhost.actual21 === 'r1c2.png');

// 回归：门只有横/竖两种形态，按四邻墙体自动选；R 可锁定旋转
const doorRotation = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var wallTab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  var wall = wallTab.items.find(function (i) { return i.dir === "wall_atlas_smooth"; });',
  '  var doorTab = ed.TABS.find(function (t) { return t.id === "door"; });',
  '  var door = doorTab.items[0];',
  '  function clear(x, y) { ed.setToolByName("erase"); ed.paintCells(x, y); }',
  '  function wallAt(x, y) { ed.setToolByName("paint"); ed.setActiveItem(wall.id); ed.paintCells(x, y); }',
  '  function placeDoor(x, y) {',
  '    ed.setTab("door"); ed.setToolByName("paint");',
  '    var card = document.querySelector("#list .card");',
  '    card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true }));',
  '    ed.paintCells(x, y);',
  '    return { rotation: ed.getWallRotation(x, y), preview: ed.getWallPreviewItem(x, y) };',
  '  }',
  '  clear(12, 15); clear(13, 15); clear(14, 15);',
  '  wallAt(12, 15); wallAt(14, 15);',
  '  var horizontal = placeDoor(13, 15);',
  '  clear(13, 10); clear(13, 11); clear(13, 12);',
  '  wallAt(13, 10); wallAt(13, 12);',
  '  var vertical = placeDoor(13, 11);',
  '  clear(20, 20);',
  '  var card2 = document.querySelector("#list .card");',
  '  card2.dispatchEvent(new MouseEvent("mousedown", { bubbles: true }));',
  '  document.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, key: "r", code: "KeyR" }));',
  '  var preview = ed.getPreviewRotation(20, 20);',
  '  ed.paintCells(20, 20);',
  '  var manual = ed.getWallRotation(20, 20);',
  '  var exported = JSON.parse(ed.exportMapJson()).door_rotations || {};',
  '  var W = ed.doc.width;',
  '  var keyVertical = 11 * W + 13;   // 竖墙上的那扇门',
  '  var keyManual = 20 * W + 20;     // R 锁定的那扇门',
  '  return { horizontal: horizontal.rotation, vertical: vertical.rotation, preview: preview, manual: manual,',
  '    exported: exported, keyVertical: keyVertical, keyManual: keyManual };',
  '})()',
].join('\n'));
check('门自动适配：横墙=横门、竖墙=竖门；R 可切竖门',
  doorRotation.horizontal === 0 && doorRotation.vertical === 1
  && doorRotation.preview === 1 && doorRotation.manual === 1);
check('门旋转写入单文件 door_rotations（' + JSON.stringify(doorRotation.exported) + '）',
  doorRotation.exported
  && doorRotation.exported[doorRotation.keyVertical] === 1
  && doorRotation.exported[doorRotation.keyManual] === 1
  // 导入的妖精村竖门也会被恢复，所以这里只断言「写进去的都是竖门」，不断言总数
  && Object.values(doorRotation.exported).every(function (v) { return v === 1; }));

await evaluate(`(function () {
  var ed = window.__editor;
  ed.setToolByName('erase');
  ed.paintCells(5, 5);
  return true;
})()`);
await sleep(300);
const afterErase = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  function id(x, y) { var it = ed.getWallItem(x, y); return it ? it.id.split("/").pop() : null; }',
  '  return { a: id(5, 5), b: id(6, 5) };',
  '})()',
].join('\n'));
check('擦掉一格后邻居重新连接（' + JSON.stringify(afterErase) + '）',
  afterErase.a === null && afterErase.b === 'r2c0.png');

// 第二组材质（sandbags）验证命名约定，不依赖图片边缘
await evaluate(`(function () {
  var ed = window.__editor;
  var tab = ed.TABS.find(function (t) { return t.id === 'wall'; });
  var base = tab.items.find(function (i) { return i.dir === 'sandbags_atlas'; });
  ed.setToolByName('paint');
  ed.setBrush(1);
  ed.setActiveItem(base.id);
  ed.paintCells(12, 5);
  ed.paintCells(13, 5);
  ed.paintCells(13, 6);
  return true;
})()`);
await sleep(400);
const sandbagVariants = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  function id(x, y) { var it = ed.getWallItem(x, y); return it ? it.id.split("/").pop() : null; }',
  '  return { a: id(12, 5), b: id(13, 5), c: id(13, 6) };',
  '})()',
].join('\n'));
check('第二组材质也按同样约定自动连接（' + JSON.stringify(sandbagVariants) + '）',
  sandbagVariants.a === 'r3c2.png' && sandbagVariants.b === 'r0c0.png' && sandbagVariants.c === 'r3c1.png');

// ---------------- 选中轮换 / Ctrl+C / Ctrl+V / 幽灵保留 ----------------
const copyPaste = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var wallTab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  var furn = ed.TABS.find(function (t) { return t.id === "furniture"; }).items[0];',
  '  ed.setTab("wall");',
  '  ed.setTint(true, "#ff2200");',
  '  ed.setToolByName("paint");',
  '  ed.setActiveItem(wallTab.items[0].id);',
  '  ed.paintCells(30, 30);',
  '  var placed = ed.doc.addProp(furn, 30, 30);',
  '  placed.prop.tint = "#00ff66";',
  '  ed.selectCell(30, 30);',
  '  var first = ed.getSelectedEntry();',
  '  ed.selectCell(30, 30);',
  '  var second = ed.getSelectedEntry();',
  '  var wallEntry = null;',
  '  for (var i = 0; i < 4; i++) {',
  '    var entry = ed.getSelectedEntry();',
  '    if (entry && entry.kind === "墙") { wallEntry = entry; break; }',
  '    ed.selectCell(30, 30);',
  '  }',
  '  window.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, ctrlKey: true, key: "c" }));',
  '  window.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, ctrlKey: true, key: "v" }));',
  '  var pasted = ed.getDragState();',
  '  ed.paintCells(35, 30);',
  '  ed.paintCells(36, 30);',
  '  return { first: first, second: second, wallEntry: wallEntry, pasted: pasted,',
  '    tints: [ed.getWallTint(35, 30), ed.getWallTint(36, 30)],',
  '    clip: ed.getClipboard() };',
  '})()',
].join('\n'));
check('同一格再次点击会轮换素材（' + JSON.stringify([copyPaste.first.kind, copyPaste.second.kind, copyPaste.wallEntry && copyPaste.wallEntry.kind]) + '）',
  copyPaste.first.index === 0 && copyPaste.second.index === 1
  && copyPaste.first.kind !== copyPaste.second.kind && copyPaste.wallEntry && copyPaste.wallEntry.kind === '墙');
check('Ctrl+C/Ctrl+V 粘贴墙染色并保留幽灵连续放置（' + JSON.stringify(copyPaste) + '）',
  copyPaste.clip && copyPaste.clip.tint === '#ff2200'
  && copyPaste.pasted.tool === 'paint' && copyPaste.tints[0] === '#ff2200' && copyPaste.tints[1] === '#ff2200');


// 新家具变体：R1 应切换成横版 2×1，并随导出保留 rotated / 图片
const variantFurniture = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var item = ed.getFurnitureForRotation("furniture:barrel_b", 1);',
  '  var n = ed.doc.props.length; var placed = ed.doc.addProp(item, 10, 10);',
  '  var props = JSON.parse(ed.exportMapJson()).props;',
  '  return { w: placed.ok ? placed.prop.item.w : -1, h: placed.ok ? placed.prop.item.h : -1,',
  '    rotated: props.length ? props[props.length - 1].rotated : null,',
  '    file: props.length ? props[props.length - 1].pieces[0].file : null };',
  '})()',
].join('\n'));
check('新家具 R1 变横版 2×1 并导出 rotated=1（' + JSON.stringify(variantFurniture) + '）',
  variantFurniture.w === 2 && variantFurniture.h === 1 && variantFurniture.rotated === 1
  && /barrel_b_r1\.png$/.test(variantFurniture.file || ''));
const propRepeat = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTab("furniture");',
  '  ed.setTint(true, "#3366ff");',
  '  var card = Array.prototype.filter.call(document.querySelectorAll("#list .card"), function (c) {',
  '    return c.dataset.id === "furniture:armchair_back";',
  '  })[0];',
  '  if (!card) return { error: "找不到 armchair_back 卡片" };',
  '  card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0 }));',
  '  ed.setGhostRotation(1);',
  '  var c = document.getElementById("canvas");',
  '  var rect = c.getBoundingClientRect();',
  '  var a = ed.getCellScreen(41, 30), b = ed.getCellScreen(44, 30);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: rect.left + a[0], clientY: rect.top + a[1] }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: rect.left + a[0], clientY: rect.top + a[1] }));',
  '  var afterOne = ed.doc.props.length;',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: rect.left + b[0], clientY: rect.top + b[1] }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: rect.left + b[0], clientY: rect.top + b[1] }));',
  '  var props = ed.doc.props.slice(-2);',
  '  return { afterOne: afterOne, afterTwo: ed.doc.props.length, dragging: ed.getDragState().dragging,',
  '    props: props.map(function (p) { return { x: p.x, y: p.y, tint: p.tint || null, rotation: p.item.rotated || 0 }; }) };',
  '})()',
].join('\n'));
check('家具放置两次且染色/旋转一致（' + JSON.stringify(propRepeat.props) + '）',
  propRepeat.afterTwo === propRepeat.afterOne + 1 && propRepeat.dragging === true
  && propRepeat.props.every(function (p) { return p.tint === '#3366ff' && p.rotation === 1; }));

const copyRotation = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var p = ed.doc.props[ed.doc.props.length - 1];',
  '  for (var i = 0; i < 6; i++) { ed.selectCell(p.x, p.y); var entry = ed.getSelectedEntry(); if (entry && entry.kind === "家具") break; }',
  '  window.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, ctrlKey: true, key: "c" }));',
  '  window.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, ctrlKey: true, key: "v" }));',
  '  return { clip: ed.getClipboard(), ghost: ed.getDragState().rotation };',
  '})()',
].join('\n'));
check('复制/粘贴保留旋转角度（' + JSON.stringify(copyRotation) + '）',
  copyRotation.clip && copyRotation.clip.rotation === 1 && copyRotation.ghost === 1);

// ---------------- 地面绘制/染色 + 拖动整排/整列 ----------------
const groundTint = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var tab = ed.TABS.find(function (t) { return t.id === "ground"; });',
  '  var soil = tab.items.find(function (i) { return i.label === "soil"; }) || tab.items[0];',
  '  ed.setTab("ground");',
  '  ed.setTint(true, "#00aaff");',
  '  ed.setToolByName("paint");',
  '  ed.setBrush(1);',
  '  ed.setActiveItem(soil.id);',
  '  ed.paintCells(20, 20);',
  '  var before = { terrain: ed.getTerrainName(20, 20), tint: ed.getWallTint(20, 20) };',
  '  var json = JSON.parse(ed.exportMapJson());',
  '  var result = ed.importMapJson(json);',
  '  var after = { terrain: ed.getTerrainName(20, 20), tint: ed.getTintEnabled() };',
  '  return { before: before, after: after, ok: result.ok, tints: json.tints && json.tints.terrain };',
  '})()',
].join('\n'));
check('地面可绘制并染色（' + JSON.stringify(groundTint) + '）',
  groundTint.before.terrain === 'soil' && groundTint.tints && Object.keys(groundTint.tints).length > 0 && groundTint.ok === true);

const dragLine = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTab("wall");',
  '  var tab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  ed.setTint(false);',
  '  ed.setToolByName("paint");',
  '  ed.setActiveItem(tab.items[0].id);',
  '  var c = document.getElementById("canvas");',
  '  var r = c.getBoundingClientRect();',
  '  function at(cx, cy) { return { x: r.left + cx * 32 * 0 + (cx * 32 + 16), y: r.top + (cy * 32 + 16) }; }',
  '  var a = at(10, 10), b = at(15, 11);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: a.x, clientY: a.y }));',
  '  c.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: b.x, clientY: b.y }));',
  '  var preview = ed.getPaintDrag();',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: b.x, clientY: b.y }));',
  '  var row = [];',
  '  var masks = [];',
  '  var ids = [];',
  '  for (var x = 10; x <= 15; x++) { var it = ed.getWallItem(x, 10); row.push(it !== null); masks.push(ed.getWallMask(x, 10)); ids.push(it ? it.id : null); }',
  '  return { preview: preview, row: row, wrongRow: ed.getWallItem(12, 11) !== null, masks: masks, ids: ids };',
  '})()',
].join('\n'));
check('拖动按横向量出整排（' + JSON.stringify(dragLine.preview) + '）',
  dragLine.preview && dragLine.preview.axis === 'h' && dragLine.preview.count === 6);
check('松手后放置 6 格墙且不串行', dragLine.row.every(Boolean) && dragLine.wrongRow === false);
check('拖动造的整排墙仍自动连接（实际变体按四邻重算）',
  dragLine.ids && dragLine.ids.length === 6 && new Set(dragLine.ids).size > 1);

const tintMask = await evaluate('(function(){var a=window.__editor.getTintedAlpha("res://assets/ui/wall/wall_atlas_smooth/r3c0.png", "#ff0000", 0, 0); var b=window.__editor.getTintedAlpha("res://assets/ui/wall/wall_atlas_smooth/r3c0.png", "#ff0000", 16, 16); return {corner:a, center:b};})()');
check('染色只影响素材不透明部分（角 a=' + tintMask.corner + '，中心 a=' + tintMask.center + '）',
  tintMask.corner === 0 && tintMask.center > 0);

const dragMore = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var c = document.getElementById("canvas");',
  '  var r = c.getBoundingClientRect();',
  '  function at(cx, cy) { return { x: r.left + cx * 32 + 16, y: r.top + cy * 32 + 16 }; }',
  '  var ground = ed.TABS.find(function (t) { return t.id === "ground"; });',
  '  var soil = ground.items.find(function (i) { return i.label === "soil"; }) || ground.items[0];',
  '  ed.setTab("ground");',
  '  ed.setToolByName("paint");',
  '  ed.setActiveItem(soil.id);',
  '  var a = at(20, 25), b = at(24, 26);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: a.x, clientY: a.y }));',
  '  c.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: b.x, clientY: b.y }));',
  '  var groundPreview = ed.getPaintDrag();',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: b.x, clientY: b.y }));',
  '  var groundRow = [];',
  '  for (var x = 20; x <= 24; x++) groundRow.push(ed.getTerrainName(x, 25));',
  '  var wallTab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  ed.setTab("wall");',
  '  ed.setToolByName("paint");',
  '  ed.setActiveItem(wallTab.items[0].id);',
  '  var c1 = at(30, 30), c2 = at(31, 34);',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: c1.x, clientY: c1.y }));',
  '  c.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: c2.x, clientY: c2.y }));',
  '  var wallPreview = ed.getPaintDrag();',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: c2.x, clientY: c2.y }));',
  '  var wallCol = [];',
  '  for (var y = 30; y <= 34; y++) wallCol.push(ed.getWallItem(30, y) !== null);',
  '  return { groundPreview: groundPreview, groundRow: groundRow, wallPreview: wallPreview, wallCol: wallCol };',
  '})()',
].join('\n'));
check('地面拖动也按横向量整排（' + JSON.stringify(dragMore.groundPreview) + '）',
  dragMore.groundPreview && dragMore.groundPreview.axis === 'h' && dragMore.groundPreview.count === 5
  && dragMore.groundRow.every(function (v) { return v !== null; }));
check('竖向拖动只放整列（' + JSON.stringify(dragMore.wallPreview) + '）',
  dragMore.wallPreview && dragMore.wallPreview.axis === 'v' && dragMore.wallPreview.count === 5
  && dragMore.wallCol.every(Boolean));

// ---------------- 染色：墙/门/家具 + 导出/导入 ----------------
const tintPanel = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTab("wall");',
  '  var shown = document.getElementById("tintPanel").style.display !== "none";',
  '  ed.setTab("grass");',
  '  var hidden = document.getElementById("tintPanel").style.display === "none";',
  '  ed.setTab("wall");',
  '  var buttons = Array.from(document.querySelectorAll("#tintSwatches button"));',
  '  var lum = function (hex) { var n = parseInt(hex.slice(1), 16); return 0.2126 * ((n >> 16) & 255) + 0.7152 * ((n >> 8) & 255) + 0.0722 * (n & 255); };',
  '  var columns = [];',
  '  for (var c = 0; c < 10; c++) columns.push(lum(buttons[c].dataset.color) > lum(buttons[c + 40].dataset.color));',
  '  return { shown: shown, hidden: hidden, presets: buttons.length, columns: columns,',
  '    grid: getComputedStyle(document.getElementById("tintSwatches")).gridTemplateColumns.split(" ").length,',
  '    standard: buttons.slice(50).map(function (b) { return b.dataset.color; }) };',
  '})()',
].join('\n'));
check('墙/门/家具页签显示 Excel 10×6 调色板（' + JSON.stringify(tintPanel) + '）',
  tintPanel.shown === true && tintPanel.hidden === true && tintPanel.presets === 60
  && tintPanel.grid === 10 && tintPanel.columns.every(Boolean)
  && tintPanel.standard.includes('#c00000') && tintPanel.standard.includes('#7030a0'));

const tintWall = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var tab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  ed.setToolByName("paint");',
  '  ed.setBrush(1);',
  '  ed.setTint(true, "#ff0000");',
  '  ed.setActiveItem(tab.items[0].id);',
  '  ed.paintCells(50, 20);',
  '  var before = ed.getWallTint(50, 20);',
  '  var json = JSON.parse(ed.exportMapJson());',
  '  var result = ed.importMapJson(json);',
  '  return { before: before, after: ed.getWallTint(50, 20), ok: result.ok, tint: json.tints && json.tints.walls };',
  '})()',
].join('\n'));
check('墙染色并随导出/导入保留（' + JSON.stringify(tintWall) + '）',
  tintWall.before === '#ff0000' && tintWall.after === '#ff0000' && tintWall.ok === true);

const tintFurniture = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTab("furniture");',
  '  ed.setTint(true, "#00ff00");',
  '  var card = document.querySelector("#list .card");',
  '  card.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0 }));',
  '  var c = document.getElementById("canvas");',
  '  var r = c.getBoundingClientRect();',
  '  c.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: r.left + 200, clientY: r.top + 200 }));',
  '  c.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, button: 0, clientX: r.left + 200, clientY: r.top + 200 }));',
  '  window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX: r.left + 200, clientY: r.top + 200 }));',
  '  var index = ed.doc.props.length - 1;',
  '  var before = ed.getPropTint(index);',
  '  var json = JSON.parse(ed.exportMapJson());',
  '  ed.importMapJson(json);',
  '  return { before: before, after: ed.getPropTint(index) };',
  '})()',
].join('\n'));
check('家具染色并随导出/导入保留（' + JSON.stringify(tintFurniture) + '）',
  tintFurniture.before === '#00ff00' && tintFurniture.after === '#00ff00');

// ---------------- 区域选择 + 一键扒光 + 墙系列分组 ----------------
const regionClear = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var tab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  ed.doc.props.length = 0;',
  '  var wall = tab.items[0];',
  '  ed.setToolByName("paint");',
  '  ed.setBrush(1);',
  '  ed.setActiveItem(wall.id);',
  '  ed.paintCells(10, 10);',
  '  ed.paintCells(11, 10);',
  '  var furniture = ed.TABS.find(function (t) { return t.id === "furniture"; }).items[0];',
  '  ed.doc.addProp(furniture, 10, 10);',
  '  var beforeTerrain = ed.getTerrainName(10, 10);',
  '  ed.selectRegion(10, 10, 11, 10);',
  '  var entries = ed.getRegionEntries();',
  '  var removed = ed.clearRegion(10, 10, 11, 10);',
  '  return { entries: entries, removed: removed, walls: [ed.getHandItem("walls", 10, 10), ed.getHandItem("walls", 11, 10)],',
  '    props: ed.doc.props.length, terrain: [beforeTerrain, ed.getTerrainName(10, 10)] };',
  '})()',
].join('\n'));
check('区域面板列出资产（' + JSON.stringify(regionClear.entries) + '）',
  regionClear.entries.some(function (e) { return e.kind === '墙'; })
  && regionClear.entries.some(function (e) { return e.kind === '家具'; }));
check('一键扒光清掉墙与家具、保留地皮（' + JSON.stringify(regionClear.terrain) + '）',
  regionClear.walls[0] === null && regionClear.walls[1] === null && regionClear.props === 0
  && regionClear.terrain[0] === regionClear.terrain[1]);

const wallSeries = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setTab("wall");',
  '  var list = document.getElementById("list");',
  '  var series = list.querySelectorAll(".series").length;',
  '  var visibleCards = function () { return Array.from(list.querySelectorAll(".card")).filter(function (c) { return c.offsetParent !== null; }).length; };',
  '  var cardsCollapsed = visibleCards();',
  '  list.querySelector(".series-caret").click();',
  '  var cardsExpanded = visibleCards();',
  '  var head = list.querySelector(".series-head");',
  '  head.click();',
  '  var ghost = ed.getDragState().ghost;',
  '  ed.setToolByName("select");',
  '  return { series: series, collapsed: cardsCollapsed, expanded: cardsExpanded,',
  '    active: ed.getActiveItem(), tool: ed.getDragState().tool };',
  '})()',
].join('\n'));
check('墙按系列分 8 组且默认收起（' + JSON.stringify(wallSeries) + '）',
  wallSeries.series === 8 && wallSeries.collapsed === 0 && wallSeries.expanded === 16);
check('点系列头直接拿墙画笔并出幽灵（' + JSON.stringify(wallSeries.ghost) + '）',
  wallSeries.active && wallSeries.active.layer === 'walls' && wallSeries.ghost !== null);

// ---------------- 树根锚点 + 物种在导出/导入后保留 ----------------
const treeAnchor = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var tab = ed.TABS.find(function (t) { return t.id === "tree"; });',
  '  var tree = tab.items[0];',
  '  var rect = ed.getPieceRects(tree.id, 10, 10)[0];',
  '  return { w: rect.w, h: rect.h, sy: rect.sy };',
  '})()',
].join('\n'));
check('树贴图 2 格，树根在格心（sy=' + treeAnchor.sy + '）',
  treeAnchor.w === 64 && treeAnchor.h === 64 && treeAnchor.sy === 10 * 32 - 48);

const speciesRoundtrip = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var treeTab = ed.TABS.find(function (t) { return t.id === "tree"; });',
  '  var a = treeTab.items.find(function (i) { return i.dir === "treeoak"; }) || treeTab.items[0];',
  '  var b = treeTab.items.find(function (i) { return i.dir !== a.dir; });',
  '  ed.setToolByName("paint");',
  '  ed.setBrush(1);',
  '  ed.setActiveItem(a.id);',
  '  ed.paintCells(30, 30);',
  '  ed.setActiveItem(b.id);',
  '  ed.paintCells(31, 30);',
  '  var before = [ed.getHandItem("trees", 30, 30), ed.getHandItem("trees", 31, 30)];',
  '  var json = JSON.parse(ed.exportMapJson());',
  '  var result = ed.importMapJson(json);',
  '  var after = [ed.getHandItem("trees", 30, 30), ed.getHandItem("trees", 31, 30)];',
  '  return { ok: result.ok, before: before, after: after };',
  '})()',
].join('\n'));
check('导出/导入后两种树都保留（' + JSON.stringify(speciesRoundtrip.after) + '）',
  speciesRoundtrip.ok === true && speciesRoundtrip.after[0] !== null && speciesRoundtrip.after[1] !== null
  && speciesRoundtrip.after[0].id !== speciesRoundtrip.after[1].id);

// 碎石变体也要保留（不能全变成一种）
const debrisRoundtrip = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var tab = ed.TABS.find(function (t) { return t.id === "debris"; });',
  '  if (tab.items.length < 2) return { skip: true };',
  '  var a = tab.items[0], b = tab.items[1];',
  '  ed.setToolByName("paint");',
  '  ed.setBrush(1);',
  '  ed.setActiveItem(a.id);',
  '  ed.paintCells(40, 30);',
  '  ed.setActiveItem(b.id);',
  '  ed.paintCells(41, 30);',
  '  var json = JSON.parse(ed.exportMapJson());',
  '  var result = ed.importMapJson(json);',
  '  var after = [ed.getHandItem("debris", 40, 30), ed.getHandItem("debris", 41, 30)];',
  '  return { ok: result.ok, after: after };',
  '})()',
].join('\n'));
check('碎石变体导出/导入后保留（' + JSON.stringify(debrisRoundtrip.after) + '）',
  debrisRoundtrip.skip === true || (debrisRoundtrip.ok === true && debrisRoundtrip.after[0] !== null
    && debrisRoundtrip.after[1] !== null && debrisRoundtrip.after[0].id !== debrisRoundtrip.after[1].id));

// ---------------- 手绘墙 导出→导入 不丢 ----------------
const wallRoundtrip = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var tab = ed.TABS.find(function (t) { return t.id === "wall"; });',
  '  var base = tab.items.find(function (i) { return i.dir === "wall_atlas_bricks"; });',
  '  ed.setToolByName("paint");',
  '  ed.setBrush(1);',
  '  ed.setActiveItem(base.id);',
  '  ed.paintCells(20, 20);',
  '  ed.paintCells(21, 20);',
  '  var before = [ed.getWallItem(20, 20), ed.getWallItem(21, 20)];',
  '  var json = JSON.parse(ed.exportMapJson());',
  '  var result = ed.importMapJson(json);',
  '  var after = [ed.getWallItem(20, 20), ed.getWallItem(21, 20)];',
  '  return { ok: result.ok, before: before, after: after, empty: ed.getWallItem(22, 20) };',
  '})()',
].join('\n'));
check('导出地图 JSON 带手绘墙（' + JSON.stringify(wallRoundtrip.before) + '）',
  wallRoundtrip.before[0] !== null && wallRoundtrip.before[1] !== null);
check('导入后手绘墙仍在（' + JSON.stringify(wallRoundtrip.after) + '）',
  wallRoundtrip.ok === true && wallRoundtrip.after[0] !== null && wallRoundtrip.after[1] !== null);
check('导入后邻格没被误填', wallRoundtrip.empty === null);

// ---------------- 选中格子：列出地基/家具并单独删除 ----------------
const cellInspect = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setToolByName("select");',
  '  ed.selectCell(10, 10);',
  '  var before = ed.getCellObjects();',
  '  var terrainIndex = before.findIndex(function (o) { return o.kind === "地基"; });',
  '  var deletedTerrain = terrainIndex >= 0 ? ed.deleteCellObject(terrainIndex) : false;',
  '  var after = ed.getCellObjects();',
  '  var item = ed.TABS.find(function (t) { return t.id === "furniture"; }).items[0];',
  '  ed.doc.addProp(item, 30, 30);',
  '  ed.selectCell(30, 30);',
  '  var withProp = ed.getCellObjects();',
  '  var propIndex = withProp.findIndex(function (o) { return o.kind === "家具"; });',
  '  var deletedProp = propIndex >= 0 ? ed.deleteCellObject(propIndex) : false;',
  '  return { before: before.map(function (o) { return o.kind + ":" + o.name; }),',
  '    deletedTerrain: deletedTerrain, afterTerrainCount: after.filter(function (o) { return o.kind === "地基"; }).length,',
  '    withProp: withProp.map(function (o) { return o.kind + ":" + o.name; }), deletedProp: deletedProp };',
  '})()',
].join('\n'));
check('选中格子能列出地基（' + JSON.stringify(cellInspect.before) + '）',
  cellInspect.before.some(function (x) { return x.indexOf('地基:') === 0; }));
check('删除地基后该格不再有地基', cellInspect.deletedTerrain && cellInspect.afterTerrainCount === 0);
check('放家具后选中格子能列出家具（' + JSON.stringify(cellInspect.withProp) + '）',
  cellInspect.withProp.some(function (x) { return x.indexOf('家具:') === 0; }));
check('删除家具后列表恢复', cellInspect.deletedProp === true);


// ---------------- 出生点 / 波次面板 ----------------
const wavePanelInfo = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var doc = ed.doc;',
  '  doc.spawns = [];',
  '  doc.waveCount = 1;',
  '  doc.addSpawn("alyosha", "PLAYER", 12, 12, "ally", 0);',
  '  doc.addWave();',
  '  doc.addWave();',
  '  doc.addSpawn("fatui_line_infantry", "ENEMY", 20, 20, "enemy", 1);',
  '  doc.addSpawn("fatui_guerrilla", "ENEMY", 21, 20, "enemy", 1);',
  '  doc.addSpawn("fatui_7thguard_captain", "ENEMY", 22, 20, "enemy", 2);',
  '  ed.refreshWavePanel();',
  '  var rows = Array.prototype.slice.call(document.querySelectorAll("#wavePanel .wave-row"));',
  '  return {',
  '    rows: rows.length,',
  '    waveCount: doc.waveCount,',
  '    first: rows[0] ? rows[0].textContent : "",',
  '    second: rows[1] ? rows[1].textContent : "",',
  '    third: rows[2] ? rows[2].textContent : "",',
  '    summary: (document.getElementById("waveSummary") || {}).textContent || "",',
  '    stats: ed.getWaveStats().map(function (s) { return s.wave + ":" + s.ally + "/" + s.enemy; })',
  '  };',
  '})()',
].join('\n'));
check('波次面板按波次渲染（' + wavePanelInfo.rows + ' 行 / waveCount ' + wavePanelInfo.waveCount + '）',
  wavePanelInfo.rows === wavePanelInfo.waveCount && wavePanelInfo.rows === 3);
check('第 0 波行显示「开局」与我方 1（' + wavePanelInfo.first + '）',
  wavePanelInfo.first.indexOf('第 0 波（开局）') >= 0 && wavePanelInfo.first.indexOf('我方 1') >= 0);
check('第 1 波行显示敌方 2 与单位名（' + wavePanelInfo.second + '）',
  wavePanelInfo.second.indexOf('敌方 2') >= 0 && wavePanelInfo.second.indexOf('线列军') >= 0
  && wavePanelInfo.second.indexOf('游击兵') >= 0);
check('第 2 波行显示触发方式「W1 清空后」与队长',
  wavePanelInfo.third.indexOf('W1 清空后') >= 0 && wavePanelInfo.third.indexOf('队长') >= 0);
check('摘要显示出生点与波数（' + wavePanelInfo.summary + '）',
  wavePanelInfo.summary.indexOf('出生点 4 个') >= 0 && wavePanelInfo.summary.indexOf('3 波') >= 0);
check('waveStats 逐波统计正确（' + wavePanelInfo.stats.join(' ') + '）',
  wavePanelInfo.stats.join(',') === '0:1/0,1:0/2,2:0/1');

const waveSwitch = await evaluate([
  '(function () {',
  '  var rows = Array.prototype.slice.call(document.querySelectorAll("#wavePanel .wave-row"));',
  '  rows[2].click();',
  '  return {',
  '    current: window.__editor.getWave(),',
  '    select: document.getElementById("waveSelect").value,',
  '    onRow: document.querySelectorAll("#wavePanel .wave-row.on").length',
  '  };',
  '})()',
].join('\n'));
check('点第 2 波行 → 当前波切到 2（下拉框 ' + waveSwitch.select + '）',
  waveSwitch.current === 2 && waveSwitch.select === '2');
check('面板同一时刻只有一行高亮', waveSwitch.onRow === 1);

const waveExport = await evaluate([
  '(function () {',
  '  var level = window.__editor.doc.exportLevel("panel_test", []);',
  '  return { units: level.units.length, waves: level.waves.length,',
  '    trigger: level.waves[0] ? level.waves[0].trigger.type : "", ids: level.waves.map(function (w) { return w.id; }) };',
  '})()',
].join('\n'));
check('导出关卡：开局 1 个单位 / 2 波（id ' + JSON.stringify(waveExport.ids) + '）',
  waveExport.units === 1 && waveExport.waves === 2 && waveExport.trigger === 'flow_start');

const waveAdd = await evaluate([
  '(function () {',
  '  document.getElementById("btnAddWave").click();',
  '  return { count: window.__editor.doc.waveCount, rows: document.querySelectorAll("#wavePanel .wave-row").length };',
  '})()',
].join('\n'));
check('点「＋ 新增波次」后波次与面板行同时 +1（' + waveAdd.count + '）',
  waveAdd.count === 4 && waveAdd.rows === 4);

const onlyWave = await evaluate([
  '(function () {',
  '  var box = document.getElementById("onlyWave");',
  '  box.checked = true;',
  '  box.dispatchEvent(new Event("change", { bubbles: true }));',
  '  var on = window.__editor.getOnlyWave();',
  '  var summary = document.getElementById("waveSummary").textContent;',
  '  box.checked = false;',
  '  box.dispatchEvent(new Event("change", { bubbles: true }));',
  '  return { on: on, off: window.__editor.getOnlyWave(), summary: summary };',
  '})()',
].join('\n'));
check('「只看当前波」开关生效', onlyWave.on === true && onlyWave.off === false);
check('开启时摘要提示「只显示当前波」（' + onlyWave.summary + '）', onlyWave.summary.indexOf('只显示当前波') >= 0);

const waveClear = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  ed.setWave(1);',
  '  var rows = Array.prototype.slice.call(document.querySelectorAll("#wavePanel .wave-row"));',
  '  rows[1].querySelector(".wave-actions button").click();',
  '  var after = Array.prototype.slice.call(document.querySelectorAll("#wavePanel .wave-row"));',
  '  return { text: after[1].textContent, removed: ed.getWaveStats()[1].total,',
  '    disabled: after[1].querySelector(".wave-actions button").disabled };',
  '})()',
].join('\n'));
check('「清空该波」清掉第 1 波的出生格（' + waveClear.text + '）',
  waveClear.removed === 0 && waveClear.text.indexOf('共 0') >= 0);
check('清空后按钮置灰', waveClear.disabled === true);

const waveRemove = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var before = ed.doc.waveCount;',
  '  var res = ed.removeWave(2);',
  '  var rows = document.querySelectorAll("#wavePanel .wave-row").length;',
  '  var captain = ed.doc.spawns.filter(function (s) { return s.config === "fatui_7thguard_captain"; })[0];',
  '  var zero = ed.removeWave(0);',
  '  return { ok: res.ok, before: before, after: ed.doc.waveCount, rows: rows,',
  '    captain: captain ? captain.wave : -1, zeroOk: zero.ok, zeroReason: zero.reason };',
  '})()',
].join('\n'));
check('删除第 2 波：波次与面板行同时 -1（' + waveRemove.before + ' → ' + waveRemove.after + '）',
  waveRemove.ok === true && waveRemove.after === waveRemove.before - 1 && waveRemove.rows === waveRemove.after);
check('删除后后面的波次序号前移（队长 wave=' + waveRemove.captain + '）', waveRemove.captain === -1);
check('第 0 波不能删除（' + waveRemove.zeroReason + '）', waveRemove.zeroOk === false);


// ---------------- 单文件关卡：地图预置自带出生点/波次（不再有独立关卡预置） ----------------
const mapPreset = await evaluate([
  '(function () {',
  '  var sel = document.getElementById("presetMap");',
  '  var options = Array.prototype.slice.call(sel.options).map(function (o) { return o.value; }).filter(Boolean);',
  '  sel.value = "fairy_village_01";',
  '  sel.dispatchEvent(new Event("change", { bubbles: true }));',
  '  var stats = window.__editor.getWaveStats();',
  '  var level = window.__editor.doc.exportLevel("fairy_village_01", window.__editor.roster);',
  '  var legacy = document.getElementById("presetLevel");',
  '  return {',
  '    options: options,',
  '    legacyPreset: !!legacy,',
  '    spawns: window.__editor.doc.spawns.length,',
  '    waves: window.__editor.doc.waveCount,',
  '    rows: document.querySelectorAll("#wavePanel .wave-row").length,',
  '    ally0: stats[0] ? stats[0].ally : -1,',
  '    w1: stats[1] ? stats[1].enemy : -1,',
  '    w2: stats[2] ? stats[2].enemy : -1,',
  '    w3: stats[3] ? stats[3].enemy : -1,',
  '    exportUnits: level.units.length,',
  '    exportWaves: level.waves.length,',
  '    ranks: level.waves.map(function (w) { return w.units.map(function (u) { return u.rank; }).join("/"); }),',
  '    scripted: level.waves.filter(function (w) { return w.scripted; }).map(function (w) { return w.scripted; })',
  '  };',
  '})()',
].join('\n'));
check('地图预置列表含 fairy_village_01（' + mapPreset.options.join(',') + '）',
  mapPreset.options.indexOf('fairy_village_01') >= 0);
check('独立的关卡预置下拉已移除（单文件关卡）', mapPreset.legacyPreset === false);
check('载入单文件关卡：出生点 18 个 / 4 波（含开局）',
  mapPreset.spawns === 18 && mapPreset.waves === 4);
check('波次面板同步显示 4 行', mapPreset.rows === 4);
check('三波敌人数量 6/7/3（' + mapPreset.w1 + '/' + mapPreset.w2 + '/' + mapPreset.w3 + '）',
  mapPreset.w1 === 6 && mapPreset.w2 === 7 && mapPreset.w3 === 3);
check('开局波我方 2 人（' + mapPreset.ally0 + '）', mapPreset.ally0 === 2);
check('导出关卡：2 个初始单位 / 3 波', mapPreset.exportUnits === 2 && mapPreset.exportWaves === 3);
check('导出保留波次 rank（' + JSON.stringify(mapPreset.ranks) + '）',
  mapPreset.ranks[1] === 'Normal/Normal/Normal/Normal/Normal/Normal/Elite' && mapPreset.ranks[2] === 'Elite/Elite/Elite');
check('导出保留第三波演出标记（' + JSON.stringify(mapPreset.scripted) + '）',
  mapPreset.scripted.length === 1 && mapPreset.scripted[0] === 'vodyanitsa_finale');


// ---------------- Ctrl+C 分层复制 + T 镜像 ----------------
const copyLayer = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var doc = ed.doc;',
  '  var table = ed.lookup.get("furniture:doublebed_back") || ed.lookup.get("furniture:tablelong_side");',
  '  var spot = null;',
  '  for (var y = 0; y < doc.height && !spot; y++) {',
  '    for (var x = 0; x < doc.width; x++) {',
  '      if (doc.canPlace(table, x, y).ok) { spot = { x: x, y: y }; break; }',
  '    }',
  '  }',
  '  if (!spot) return { error: "找不到空地放家具" };',
  '  var placed = doc.addProp(table, spot.x, spot.y);',
  '  ed.setToolByName("select");',
  '  ed.selectCell(spot.x, spot.y);',
  '  var entry = ed.getSelectedEntry();',
  '  ed.copyAsset();',
  '  var clipA = ed.getClipboard();',
  '  ed.setToolByName("prop");',
  '  ed.hoverCell(spot.x, spot.y);',
  '  ed.copyAsset();',
  '  var clipB = ed.getClipboard();',
  '  return {',
  '    spot: spot, ok: placed.ok, total: ed.doc.props.length,',
  '    entryLayer: entry && entry.asset ? entry.asset.layer : "",',
  '    layerSelect: clipA && clipA.layer, idSelect: clipA && clipA.id,',
  '    layerProp: clipB && clipB.layer,',
  '    expectId: table.id',
  '  };',
  '})()',
].join('\n'));
check('选中工具点家具格：默认行是该格家具而非地皮（' + (copyLayer.entryLayer || copyLayer.error) + '）',
  copyLayer.entryLayer === 'furniture');
check('Ctrl+C 复制的是家具（' + copyLayer.layerSelect + ' / ' + copyLayer.idSelect + '）',
  copyLayer.layerSelect === 'furniture' && copyLayer.idSelect === copyLayer.expectId);
check('家具工具下 Ctrl+C 复制光标下的家具（' + copyLayer.layerProp + '）',
  copyLayer.layerProp === 'furniture');

const mirror = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var doc = ed.doc;',
  '  var spot = ' + JSON.stringify(copyLayer.spot || { x: 0, y: 0 }) + ';',
  '  ed.setToolByName("select");',
  '  ed.copyAsset();',
  '  var before = ed.getPropFlip(spot.x, spot.y);',
  '  ed.flipHeld("x");',
  '  var afterX = ed.getPropFlip(spot.x, spot.y);',
  '  ed.copyAsset();',
  '  var clip = ed.getClipboard();',
  '  var exported = doc.exportJson().props.filter(function (p) {',
  '    return p.x === spot.x && p.y === spot.y;',
  '  })[0] || {};',
  '  ed.flipHeld("y");',
  '  var afterY = ed.getPropFlip(spot.x, spot.y);',
  '  ed.flipHeld("y");',
  '  ed.flipHeld("x");',
  '  var restored = ed.getPropFlip(spot.x, spot.y);',
  '  return {',
  '    before: before, afterX: afterX, afterY: afterY, restored: restored,',
  '    clipFlipX: clip && clip.flipX, exportedFlipX: exported.flip_x === true',
  '  };',
  '})()',
].join('\n'));
check('T 镜像：家具从「无镜像」变成 flipX（' + JSON.stringify(mirror.afterX) + '）',
  mirror.before && mirror.before.flipX === false && mirror.afterX && mirror.afterX.flipX === true);
check('镜像后的导出带 flip_x（' + mirror.exportedFlipX + '）', mirror.exportedFlipX === true);
check('Shift+T 是上下镜像（' + JSON.stringify(mirror.afterY) + '）',
  mirror.afterY && mirror.afterY.flipY === true);
check('再按 T 能镜像回来（' + JSON.stringify(mirror.restored) + '）',
  mirror.restored && mirror.restored.flipX === false && mirror.restored.flipY === false);
check('复制家具时把镜像一起带走（' + mirror.clipFlipX + '）', mirror.clipFlipX === true);

// ---------------- 门朝向：导入恢复 + 自检纠正（竖墙必须竖门） ----------------
const doorImport = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var raw = ed.presetJson("fairy_village_01");',
  '  if (!raw) return { error: "没有妖精村预置" };',
  '  var fileVertical = Object.keys(raw.door_rotations || {}).length;',
  '  // ① 正常导入：文件里的竖门必须被恢复（以前这里只 clear，导致全变横门）',
  '  var loaded = ed.importMapJson(raw);',
  '  var afterImport = ed.countVerticalDoors();',
  '  // ② 破坏版导入：把所有 door_rotations 删掉（= 竖墙上的横门），自检必须自动纠正',
  '  var broken = JSON.parse(JSON.stringify(raw));',
  '  broken.door_rotations = {};',
  '  var fixed = ed.importMapJson(broken);',
  '  var afterFix = ed.countVerticalDoors();',
  '  var exported = JSON.parse(ed.exportBundleJson());',
  '  return {',
  '    fileVertical: fileVertical,',
  '    importVertical: afterImport.vertical, importDoors: afterImport.doors,',
  '    fixedCount: fixed.doorFixed, fixedVertical: afterFix.vertical,',
  '    exportedVertical: Object.keys(exported.door_rotations || {}).length',
  '  };',
  '})()',
].join('\n'));
check('导入妖精村后竖门数 = 文件里的竖门数（' + doorImport.importVertical + '/' + doorImport.fileVertical + '）',
  doorImport.fileVertical === 8 && doorImport.importVertical === doorImport.fileVertical);
check('删掉 door_rotations 再导入：自检纠正与竖门数对得上（纠正 ' + doorImport.fixedCount + ' 扇 → ' + doorImport.fixedVertical + ' 竖门）',
  doorImport.fixedCount === 8 && doorImport.fixedVertical === 8);
check('导出又把竖门写回去（' + doorImport.exportedVertical + ' 扇）', doorImport.exportedVertical === 8);

// 画布实际画出来的门贴图必须是「旋转过的」——否则朝向表对了，玩家看到的还是横门（用户 2026-11-28 报）
const doorDraw = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var vertical = null;',
  '  var horizontal = null;',
  '  for (var y = 0; y < ed.doc.height && (!vertical || !horizontal); y += 1) {',
  '    for (var x = 0; x < ed.doc.width; x += 1) {',
  '      var seen = ed.getWallDrawItem(x, y);',
  '      if (!seen || seen.id.indexOf("/door_") < 0) continue;',
  '      if (seen.rotation === 1 && !vertical) vertical = { x: x, y: y, drawn: seen };',
  '      if (seen.rotation === 0 && !horizontal) horizontal = { x: x, y: y, drawn: seen };',
  '    }',
  '  }',
  '  return { vertical: vertical, horizontal: horizontal };',
  '})()',
].join('\n'));
check('画布把竖门画成旋转后的贴图（' + JSON.stringify(doorDraw.vertical && doorDraw.vertical.drawn) + '）',
  doorDraw.vertical && doorDraw.vertical.drawn.rotated === 1 && doorDraw.vertical.drawn.rotation === 1);
check('横门保持不旋转（' + JSON.stringify(doorDraw.horizontal && doorDraw.horizontal.drawn) + '）',
  doorDraw.horizontal && doorDraw.horizontal.drawn.rotated === 0);
// 自检必须在界面里可见（用户 2026-11-28：「Ctrl+F5 后自检没有发生」——它其实跑了，但没说话）
const doorSay = await evaluate([
  '(function () {',
  '  var sel = document.getElementById("presetMap");',
  '  sel.value = "fairy_village_01";',
  '  sel.dispatchEvent(new Event("change", { bubbles: true }));',
  '  return document.getElementById("err").textContent;',
  '})()',
].join('\n'));
check('载入底图后状态栏显示门朝向自检（' + doorSay + '）',
  typeof doorSay === 'string' && doorSay.indexOf('门朝向自检') >= 0);

// 「✔ 自检」按钮：手动触发也要能纠正并报告（用户要求自检可见可操作）
const selfCheck = await evaluate([
  '(function () {',
  '  var ed = window.__editor;',
  '  var raw = ed.presetJson("fairy_village_01");',
  '  var broken = JSON.parse(JSON.stringify(raw));',
  '  broken.door_rotations = {};',
  '  ed.importMapJson(broken);',
  '  document.getElementById("btnSelfCheck").click();',
  '  return { text: document.getElementById("err").textContent, vertical: ed.countVerticalDoors().vertical };',
  '})()',
].join('\n'));
check('点「✔ 自检」后状态栏报告并纠正竖门（' + selfCheck.text + '）',
  typeof selfCheck.text === 'string' && selfCheck.text.indexOf('门朝向自检') >= 0 && selfCheck.vertical === 8);

// 把镜头对准一扇竖门并截图，人工复核「画布上确实是竖的」
if (doorDraw.vertical) {
  await evaluate('(function () { var ed = window.__editor; ed.setZoom(2.2); ed.centerOnCell(' 
    + doorDraw.vertical.x + ', ' + doorDraw.vertical.y + '); return true; })()');
  await sleep(120);
  const doorShot = await send('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(path.join(here, '_editor_door.png'), Buffer.from(doorShot.result.data, 'base64'));
}

console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
ws.close();
browser.kill();
setTimeout(() => process.exit(failures > 0 ? 1 : 0), 200);
