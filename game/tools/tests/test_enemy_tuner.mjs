// game/tools/tests/test_enemy_tuner.mjs
// 真浏览器验收（Edge headless + CDP）：敌人单位进了调参器，可「摆好一个类型 → 应用到同类型全部 → 一键预览」。
// 用法：node game/tools/tests/test_enemy_tuner.mjs
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const pagePath = path.join(here, '..', 'pawn_tuner.html');
const shotPath = path.join(here, '..', '..', '..', 'doc', 'enemy_pawns_preview', 'tuner_preview_windfae.png');
const shotFPath = path.join(here, '..', '..', '..', 'doc', 'enemy_pawns_preview', 'tuner_preview_fatui.png');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const port = 9600 + Math.floor(Math.random() * 200);

const browser = spawn(EDGE, [
  '--headless=new', '--disable-gpu', '--hide-scrollbars', '--window-size=1500,1000',
  '--allow-file-access-from-files', '--remote-debugging-port=' + port,
  '--user-data-dir=' + path.join(os.tmpdir(), 'genshin_tuner_edge_' + port),
  'file:///' + pagePath.replace(/\\/g, '/'),
], { stdio: 'ignore' });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function getPageTarget() {
  for (let i = 0; i < 80; i++) {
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
const check = (label, ok) => { checks++; if (ok) console.log('  OK   ' + label); else { failures++; console.log('  [FAIL] ' + label); } };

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
await send('Page.enable');
await send('Emulation.setDeviceMetricsOverride', { width: 1500, height: 1000, deviceScaleFactor: 1, mobile: false });

// 等启动完成（PRESETS + 敌人预设 + vodyanitsa 载入）
let ready = false;
for (let i = 0; i < 80; i++) {
  await sleep(250);
  try {
    const n = await evaluate('(typeof PRESETS !== "undefined") ? Object.keys(PRESETS).length : 0');
    if (n >= 31) { ready = true; break; }
  } catch {}
}
check('调参器初始化完成（PRESETS ≥ 31）', ready);
if (!ready) { console.log('初始化失败'); ws.close(); browser.kill(); setTimeout(() => process.exit(1), 200); }

console.log('=== 敌人调参器（真浏览器） ===');
// 回归守卫：开机在 vodyanitsa（之前修好的角色）——层序必须 = 单位 JSON 的 layer_order（头发压在裙子外面、裙子压住头）
const vodyBoot = await evaluate('({preset: currentPreset, order: order.join(","), jsonOrder: (PRESETS.vodyanitsa.layer_order||[]).join(",")})');
check('开机角色 = vodyanitsa', vodyBoot.preset === 'vodyanitsa');
check('vodyanitsa 层序 = 单位 JSON 的 layer_order（实际 ' + vodyBoot.order + '）', vodyBoot.order === 'body,head,apparel,hair,headgear,weapon');
{
  const shotV = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  const vPath = path.join(here, '..', '..', '..', 'doc', 'enemy_pawns_preview', 'tuner_vodyanitsa.png');
  fs.mkdirSync(path.dirname(vPath), { recursive: true });
  fs.writeFileSync(vPath, Buffer.from(shotV.result.data, 'base64'));
  check('vodyanitsa 截图已保存', fs.existsSync(vPath));
}
const counts = await evaluate('(function(){const v=Object.values(PRESETS);return {fatui:v.filter(p=>p.type==="fatui").length, windfae:v.filter(p=>p.type==="windfae").length, total:v.length};})()');
check('愚人众 17 个（实际 ' + counts.fatui + '）', counts.fatui === 17);
check('冬契军 8 个（实际 ' + counts.windfae + '）', counts.windfae === 8);
check('中文名可用', await evaluate('PRESETS.windfae_artillery.label === "冬契军炮兵" && PRESETS.fatui_line_infantry.label === "愚人众线列军"'));

// 切到冬契军炮兵：三向素材都载入、body 隐藏、head 层 = 烘焙图（sx=1，无运行时 head_scale）
await evaluate('applyPreset("windfae_artillery")');
await sleep(300);
const windOk = await evaluate('(function(){const d=["south","east","north"];let ok=true;for(const k of d){for(const l of ["head","hair","apparel"]){if(!STATES[k][l].img)ok=false;}}return {ok, err:LOAD_ERRORS.filter(x=>x.indexOf("windfae")>=0), bodyVisible:STATES.south.body.visible, headSx:STATES.south.head.sx, hairDx:STATES.south.hair.dx};})()');
check('冬契军三方向 head/hair/apparel 贴图全部载入', windOk.ok === true);
check('冬契军无素材加载错误（' + JSON.stringify(windOk.err) + '）', windOk.err.length === 0);
check('冬契军 body 层隐藏（show_body=false）', windOk.bodyVisible === false);
check('冬契军 head 层 = 烘焙图（sx=1，无运行时 head_scale）', Math.abs(windOk.headSx - 1) < 1e-6);

// 摆好一个：改 hair.dx 与 apparel.dy（只动 south），应用到同类型全部
await evaluate('(function(){STATES.south.hair.dx=0.125;STATES.south.hair.sx=1.1;STATES.east.apparel.dy=0.06;applyFixToType();})()');
await evaluate('applyPreset("windfae_priest")');
await sleep(250);
const applied = await evaluate('({hairDx:STATES.south.hair.dx, hairSx:STATES.south.hair.sx, appDy:STATES.east.apparel.dy, flag:!!PRESETS.windfae_priest._typeFix})');
check('同类型应用：windfae_priest 的 hair.dx 已跟随 0.125（实际 ' + applied.hairDx + '）', Math.abs(applied.hairDx - 0.125) < 1e-6);
check('同类型应用：windfae_priest 的 hair.sx 已跟随 1.1', Math.abs(applied.hairSx - 1.1) < 1e-6);
check('同类型应用：windfae_priest 的 east apparel.dy 已跟随 0.06', Math.abs(applied.appDy - 0.06) < 1e-6);
check('同类型应用：标记已挂到该单位', applied.flag === true);

// 愚人众不受影响
await evaluate('applyPreset("fatui_line_infantry")');
await sleep(250);
const fatui = await evaluate('({hairDx: STATES.south.hair ? STATES.south.hair.dx : "no-hair", bodyVisible:STATES.south.body.visible, bodySrc: PRESETS.fatui_line_infantry.bases.body, headDx:STATES.south.head.dx, hasFix:!!PRESETS.fatui_line_infantry._typeFix})');
check('愚人众未受冬契军修正影响（head.dx=' + fatui.headDx + '）', Math.abs(fatui.headDx) < 1e-9 && fatui.hasFix === false);
check('愚人众 body 可见（正常身体+遮罩 <id>_body）', fatui.bodyVisible === true && String(fatui.bodySrc).indexOf('_body') >= 0);
const layerOrder = await evaluate('(function(){return {order: order.join(","), rows: Array.prototype.slice.call(document.querySelectorAll("#layers .row")).map(function(r){return r.dataset.key;}).join(",")};})()');
check('调参器图层顺序 = 游戏 PawnSprite.LAYER_ORDER（自底向上 body,apparel,head,hair,headgear,weapon；实际 ' + layerOrder.order + '）',
  layerOrder.order === 'body,apparel,head,hair,headgear,weapon');
check('页面图层列表自上而下 = weapon,headgear,hair,head,apparel,body（实际 ' + layerOrder.rows + '）',
  layerOrder.rows === 'weapon,headgear,hair,head,apparel,body');

// 一键预览：windfae
await evaluate('applyPreset("windfae_artillery")');
await sleep(250);
await evaluate('previewType()');
const prev = await evaluate('(function(){const c=lastPreviewCanvas;if(!c)return null;const ctx=c.getContext("2d");const d=ctx.getImageData(0,0,c.width,c.height).data;let nonBg=0;for(let i=0;i<d.length;i+=4){if(d[i]>40||d[i+1]>40||d[i+2]>50)nonBg++;}return {w:c.width,h:c.height,nb:nonBg,wrap:document.getElementById("typePreviewWrap").children.length,dataUrl:(function(){try{return c.toDataURL("image/png").length}catch(e){return "ERR:"+e.name}})()};})()');
check('一键预览生成画布（8 列 × 3 行）', !!prev && prev.w === 8 * 120 && prev.h === 46 + 3 * (240 + 16));
check('预览画布有像素内容（nonBg=' + (prev ? prev.nb : -1) + '）', !!prev && prev.nb > 2000);
check('预览画布已挂进页面（wrap 子节点=' + (prev ? prev.wrap : -1) + '）', !!prev && prev.wrap === 1);
console.log('  info 预览画布 toDataURL：' + (prev ? String(prev.dataUrl).slice(0, 40) : '?'));

// 导出带 type_corrections
await evaluate('document.getElementById("exportBtn").click()');
const exported = await evaluate('JSON.parse(document.getElementById("out").value)');
check('导出：enemy_type = windfae', exported.enemy_type === 'windfae');
check('导出：type_corrections.south.hair.dx = 0.125', exported.type_corrections && Math.abs(exported.type_corrections.south.hair.dx - 0.125) < 1e-6);

// 截图（冬契军调参页 + 预览）
if (true) {
  const shot = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  try {
    fs.mkdirSync(path.dirname(shotPath), { recursive: true });
    fs.writeFileSync(shotPath, Buffer.from(shot.result.data, 'base64'));
    check('截图已保存 ' + path.basename(shotPath), fs.existsSync(shotPath));
  } catch (e) { check('截图保存失败：' + e.message, false); }
}

// 清除同类型修正：回到默认值
await evaluate('clearTypeFix()');
await evaluate('applyPreset("windfae_priest")');
await sleep(250);
const cleared = await evaluate('({dx:STATES.south.hair.dx,sx:STATES.south.hair.sx,flag:!!PRESETS.windfae_priest._typeFix})');
check('清除同类型修正：windfae_priest 回到默认（dx=' + cleared.dx + ', sx=' + cleared.sx + '）', Math.abs(cleared.dx) < 1e-9 && Math.abs(cleared.sx - 1) < 1e-9);
check('清除同类型修正：标记已移除', cleared.flag === false);

// 愚人众调参页截图（含脚部预览）
await evaluate('applyPreset("fatui_line_infantry")');
await sleep(300);
if (true) {
  const shot2 = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  try {
    fs.mkdirSync(path.dirname(shotFPath), { recursive: true });
    fs.writeFileSync(shotFPath, Buffer.from(shot2.result.data, 'base64'));
    check('截图已保存 ' + path.basename(shotFPath), fs.existsSync(shotFPath));
  } catch (e) { check('截图保存失败：' + e.message, false); }
}

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
ws.close();
browser.kill();
setTimeout(() => process.exit(failures > 0 ? 1 : 0), 200);