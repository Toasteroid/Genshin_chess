import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const here = path.dirname(new URL(import.meta.url).pathname.replace(/^\//, ''));
const pagePath = path.join(here, '..', 'map_editor.html');
const fixturePath = path.join(here, '..', '..', 'tests', 'fixtures', 'e2e_export.json');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const GODOT = 'D:/Godot_v4.7.2-stable_mono_win64/Godot_v4.7.2-stable_mono_win64/Godot_v4.7.2-stable_mono_win64_console.exe';
const port = 9720 + Math.floor(Math.random() * 60);
const profile = path.join(os.tmpdir(), 'genshin_edge_e2e_' + process.pid);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const browser = spawn(EDGE, ['--headless=new','--disable-gpu','--hide-scrollbars','--window-size=1600,980','--remote-debugging-port='+port,'--user-data-dir='+profile,'file:///'+pagePath.replace(/\\/g,'/')], { stdio: 'ignore' });
let target = null;
for (let i = 0; i < 100; i++) { try { const list = await (await fetch('http://127.0.0.1:'+port+'/json/list')).json(); target = list.find((t) => t.type === 'page'); if (target) break; } catch {} await sleep(200); }
if (!target) { console.error('E2E: Edge 没起来'); process.exit(1); }
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
let id = 0; const pending = new Map();
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } };
const send = (method, params) => new Promise((res) => { const n = ++id; pending.set(n, res); ws.send(JSON.stringify({ id: n, method, params: params || {} })); });
const evaluate = async (expression) => {
  const res = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
  if (res.result && res.result.exceptionDetails) {
    console.error('E2E: 页面脚本异常 ' + JSON.stringify(res.result.exceptionDetails).slice(0, 600));
    process.exit(1);
  }
  return res.result.result.value;
};
for (let i = 0; i < 100; i++) { if (await evaluate('typeof window.__editor !== "undefined"')) break; await sleep(200); }

const prepared = await evaluate(`(function(){
  var ed = window.__editor;
  ed.doc.resize(60, 40);
  ed.setTab('ground');
  var g = ed.TABS.find(function (t) { return t.id === 'ground'; });
  var soil = g.items.find(function (i) { return i.label === 'soil'; }) || g.items[0];
  ed.setToolByName('paint'); ed.setBrush(1); ed.setActiveItem(soil.id); ed.setTint(true, '#2277ff'); ed.paintCells(10, 10);
  ed.setTab('wall');
  var w = ed.TABS.find(function (t) { return t.id === 'wall'; });
  ed.setTint(true, '#ff3300'); ed.setActiveItem(w.items[0].id); ed.paintCells(20, 20);
  // 用固定 id 取家具，别依赖分类里的顺序（加素材会变）
  var f = ed.lookup.get('furniture:armchair_back') || ed.TABS.find(function (t) { return t.id === 'furniture'; }).items[0];
  var placed = ed.doc.addProp(f, 30, 30); placed.prop.tint = '#00cc66';
  // 镜像家具（T）：导出必须带 flip_x，Godot 端要按镜像画
  var flipItem = ed.lookup.get('furniture:tablelong_side') || f;
  var flipSpot = null;
  for (var fy = 32; fy < ed.doc.height && !flipSpot; fy++) {
    for (var fx = 32; fx < ed.doc.width; fx++) {
      if (ed.doc.canPlace(flipItem, fx, fy).ok) { flipSpot = { x: fx, y: fy }; break; }
    }
  }
  var flippedProp = ed.doc.addProp(flipItem, flipSpot.x, flipSpot.y, { flipX: true });
  if (!flippedProp || flippedProp.ok === false) throw new Error('flipped prop failed: ' + JSON.stringify(flippedProp));
  var spawned = ed.doc.addSpawn('alyosha', 'PLAYER', 40, 30, 'ally', 0);
  if (!spawned || spawned.ok === false) throw new Error('spawn failed: ' + JSON.stringify(spawned));
  // 敌人波次：新增第 1 波，放 3 个敌人（验证编辑器导出的 waves 能被 Godot 读到）
  ed.doc.addWave();
  var enemies = [
    ['fatui_line_infantry', 44, 34],
    ['fatui_line_infantry', 46, 34],
    ['fatui_guerrilla', 48, 34]
  ];
  for (var i = 0; i < enemies.length; i++) {
    var res = ed.doc.addSpawn(enemies[i][0], 'ENEMY', enemies[i][1], enemies[i][2], 'enemy', 1);
    if (!res || res.ok === false) throw new Error('enemy spawn failed: ' + JSON.stringify(res));
  }
  return { size: [ed.doc.width, ed.doc.height], props: ed.doc.props.length,
    spawns: ed.doc.spawns.length, waves: ed.doc.waveCount };
})()`);
console.log('prepared', JSON.stringify(prepared));

const exportResult = await evaluate(`(async function(){
  var captured = null;
  var origCreate = URL.createObjectURL;
  URL.createObjectURL = function (blob) { captured = blob; return origCreate.call(URL, blob); };
  URL.revokeObjectURL = function () {};
  document.getElementById('btnExport').click();
  for (var i = 0; i < 100 && !captured; i++) await new Promise(function (r) { setTimeout(r, 50); });
  if (!captured) throw new Error('点击导出没有产生 Blob');
  return await captured.text();
})()`);
fs.mkdirSync(path.dirname(fixturePath), { recursive: true });
fs.writeFileSync(fixturePath, exportResult, 'utf8');
const parsed = JSON.parse(exportResult);
const exportedWaves = parsed.waves || [];
const waveUnits = exportedWaves.reduce((n, w) => n + (w.units || []).length, 0);
console.log('exported', JSON.stringify({ size: parsed.size, grid: parsed.grid_size, units: (parsed.units || []).length,
  waves: exportedWaves.length, waveUnits: waveUnits, props: (parsed.props || []).length }));
if (!parsed.size || !parsed.grid_size || !parsed.units || parsed.units.length !== 1) { console.error('E2E: 导出文件字段不完整'); process.exit(1); }
if (exportedWaves.length !== 1 || waveUnits !== 3) { console.error('E2E: 敌人波次没进导出文件'); process.exit(1); }
const flippedProps = (parsed.props || []).filter((p) => p.flip_x === true);
console.log('flipped', JSON.stringify({ count: flippedProps.length, at: flippedProps.map((p) => [p.x, p.y, p.item]) }));
if (flippedProps.length !== 1) { console.error('E2E: 镜像家具没有进导出文件'); process.exit(1); }

const run = spawnSync(GODOT, ['--headless','--path', path.join(here, '..', '..'), '-s', 'res://tests/test_e2e_export.gd'], { encoding: 'utf8', timeout: 60000 });
console.log(run.stdout || '');
if (run.stderr) console.error(run.stderr.slice(0, 2000));
browser.kill();
try { fs.rmSync(profile, { recursive: true, force: true }); } catch {}
const ok = run.status === 0 && /检查 \d+ 项，失败 0 项/.test(run.stdout || '');
console.log(ok ? 'E2E PASS: 编辑器导出 → Godot 全链路' : 'E2E FAIL: Godot 读取失败');
process.exit(ok ? 0 : 1);