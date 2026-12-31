// game/tools/tests/e2e_ai_dashboard.mjs
// 真浏览器 + 真 Godot 端到端验收（Edge headless + CDP + 真实 BattleScene + BattleScene 遥测桥 + 看板后端）：
// 1) 页面先打开「敌人AI」空态；运行真实 Godot 战斗，实时 SSE 推送出现敌方 AI 决策与玩家行动；
// 2) 选中敌方 AI 步骤，验证自然语言/程序语言/候选/权重/示意图棋盘绘制；截图；
// 3) 再运行第二场真实战斗，验证新场次实时切换、历史场次回看与回到实时。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { startDashboardServer } from '../test_scheduler_server.mjs';

const __filename = fileURLToPath(import.meta.url);
const testsDir = path.dirname(__filename);
const toolsDir = path.resolve(testsDir, '..');
const gameDir = path.resolve(toolsDir, '..');
const repoDir = path.resolve(gameDir, '..');
const GODOT = 'D:\\Godot_v4.7.2-stable_mono_win64\\Godot_v4.7.2-stable_mono_win64\\Godot_v4.7.2-stable_mono_win64_console.exe';
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const SHOT_PATH = path.join(repoDir, 'AI升级执行文档', '看板_敌人AI分页截图.png');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let checks = 0;
let failures = 0;
function check(label, ok) {
  checks += 1;
  if (ok) console.log('  OK   ' + label);
  else { failures += 1; console.log('  FAIL ' + label); }
}
function startEdge(port, userDir) {
  return spawn(EDGE, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--window-size=1600,1500', '--remote-debugging-port=' + port, '--user-data-dir=' + userDir, 'about:blank'], { stdio: 'ignore' });
}
async function connectCdp(port) {
  let target = null;
  for (let i = 0; i < 80; i += 1) {
    try {
      const res = await fetch('http://127.0.0.1:' + port + '/json/list');
      const list = await res.json();
      target = list.find((t) => t.type === 'page');
      if (target) break;
    } catch { /* retry */ }
    await sleep(150);
  }
  if (!target) throw new Error('Edge CDP target not found');
  const ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => { ws.onopen = resolve; ws.onerror = reject; });
  let msgId = 0;
  const pending = new Map();
  ws.onmessage = (ev) => {
    const data = JSON.parse(ev.data);
    if (data.id && pending.has(data.id)) { pending.get(data.id)(data); pending.delete(data.id); }
  };
  const send = (method, params) => new Promise((resolve) => {
    const id = ++msgId;
    pending.set(id, resolve);
    ws.send(JSON.stringify({ id, method, params: params || {} }));
  });
  await send('Runtime.enable');
  await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 1600, height: 1500, deviceScaleFactor: 1, mobile: false });
  async function evaluate(expression) {
    const res = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    if (res.result && res.result.exceptionDetails) return undefined;
    return res.result && res.result.result ? res.result.result.value : undefined;
  }
  async function navigate(url) {
    await send('Page.navigate', { url });
    for (let i = 0; i < 80; i += 1) {
      await sleep(150);
      const ready = await evaluate('document.readyState');
      if (ready === 'complete') return true;
    }
    return false;
  }
  async function waitFor(expression, timeoutMs = 12000, intervalMs = 150) {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const v = await evaluate(expression);
      if (v) return v;
      await sleep(intervalMs);
    }
    return null;
  }
  return { send, evaluate, navigate, waitFor, close() { try { ws.close(); } catch { /* ignore */ } } };
}
function runGodotBattle(baseUrl, dataDir) {
  return new Promise((resolve) => {
    const child = spawn(GODOT, ['--headless', '--path', gameDir, '-s', 'res://tools/showcase/ai_dashboard_e2e_driver.gd'], {
      cwd: gameDir,
      env: Object.assign({}, process.env, {
        GMAT_AI_DASHBOARD_URL: baseUrl,
        GMAT_SCHEDULER_DATA_DIR: dataDir,
      }),
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let out = '';
    child.stdout.on('data', (c) => { out += String(c); });
    child.stderr.on('data', (c) => { out += String(c); });
    const timer = setTimeout(() => { try { child.kill(); } catch { /* ignore */ } }, 45000);
    child.on('close', (code) => {
      clearTimeout(timer);
      resolve({ code, out });
    });
    child.on('error', (err) => {
      clearTimeout(timer);
      resolve({ code: -1, out: String(err) });
    });
  });
}
async function getState(base) {
  const res = await fetch(base.replace(/\/$/, '') + '/api/ai/state');
  return res.json();
}

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_ai_e2e_'));
const edgeDir = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_ai_e2e_edge_'));
const edgePort = 9800 + Math.floor(Math.random() * 120);
let server = null;
let edge = null;
let cdp = null;
try {
  const stateRef = { state: { status: 'idle', runId: 'ai-e2e', alerts: [] } };
  server = await startDashboardServer({
    projectDir: gameDir, toolsDir, port: 0, config: {}, stateRef, dataDir: tmp,
    onHistoryList: async () => [], onHistoryRun: async () => null, onLogs: async () => null,
  });
  const base = server.url;
  console.log('=== E2E AI dashboard: real Godot battle + Edge live view ===');
  edge = startEdge(edgePort, edgeDir);
  cdp = await connectCdp(edgePort);
  const navOk = await cdp.navigate(base + '#ai');
  check('browser opens dashboard AI tab directly', Boolean(navOk));
  const ready = await cdp.waitFor('!!document.getElementById("aiView") && !document.getElementById("aiView").hidden && document.getElementById("pageTitle").textContent === "敌人AI看板"', 6000);
  check('AI tab is active and page title is 敌人AI看板', Boolean(ready));
  const emptyShown = await cdp.waitFor('(document.getElementById("aiTimeline")||{}).textContent.includes("暂无行动记录") || (document.getElementById("aiDetailEmpty")||{}).textContent.includes("暂无")', 5000);
  check('AI tab shows empty state before any battle', Boolean(emptyShown));

  // ---------- real Godot battle #1 ----------
  console.log('--- running real Godot BattleScene #1 ---');
  const run1 = await runGodotBattle(base, tmp);
  check('Godot real BattleScene run #1 exits 0', run1.code === 0);
  check('Godot bridge enabled and sent events', /E2E_BRIDGE enabled=true/.test(run1.out) && /E2E_DONE sent=([2-9]|[1-9][0-9]+)/.test(run1.out));
  if (run1.code !== 0 || !/E2E_DONE/.test(run1.out)) console.log(run1.out.slice(-1800));
  const state1 = await getState(base);
  const battle1 = state1.currentBattle;
  const events1 = battle1 && Array.isArray(battle1.events) ? battle1.events : [];
  const enemyAi1 = events1.filter((e) => e.ai && e.ai.candidates && e.ai.candidates.length > 0);
  const playerEvents1 = events1.filter((e) => !e.ai && e.actor && e.actor.side === 'PLAYER');
  check('server stores real battle with static board and timeline events (events=' + events1.length + ')', Boolean(battle1) && battle1.board && battle1.board.width > 0 && events1.length >= 2);
  check('real enemy AI decision includes candidates/weights/natural explanation', enemyAi1.length >= 1 && enemyAi1.some((e) => e.explanation && e.explanation.natural.includes('候选对比') && e.explanation.program.includes('weights = ') && e.ai.weights && Object.keys(e.ai.weights).length > 0));
  check('real player action is recorded (player events=' + playerEvents1.length + ')', playerEvents1.length >= 1 && playerEvents1.every((e) => e.explanation && e.explanation.natural.includes('玩家操作')));

  // browser live SSE update
  const liveSeen = await cdp.waitFor('(function(){var pill=document.getElementById("aiLivePill"); return pill && pill.classList.contains("live") && document.querySelectorAll(".ai-timeline-item").length >= 2 ? document.querySelectorAll(".ai-timeline-item").length : 0;})()', 8000);
  check('browser receives real Godot events live via SSE (items=' + String(liveSeen) + ')', Number(liveSeen) >= 2);
  const enemyItemClicked = await cdp.evaluate('(function(){var items=document.querySelectorAll(".ai-timeline-item"); for(var i=items.length-1;i>=0;i--){ if(items[i].querySelector(".side-enemy_ai")){ items[i].click(); return items[i].dataset.entryId; } } return "";})()');
  check('clicking an enemy AI timeline item selects it', Boolean(enemyItemClicked));
  await sleep(400);
  const detail = await cdp.evaluate('(function(){var n=document.getElementById("aiNatural").textContent||""; var p=document.getElementById("aiProgram").textContent||""; var rows=document.querySelectorAll("#aiCandidates .ai-cand-table tbody tr").length; var weights=document.getElementById("aiWeights").textContent||""; return {n:n,p:p,rows:rows,weights:weights};})()');
  check('detail shows natural language explanation', detail.n.includes('回合') && detail.n.includes('评分') && (detail.n.includes('角色') || detail.n.includes('炮兵') || detail.n.includes('护卫')));
  check('detail shows program-language formula/weights/candidates', detail.p.includes('weights = ') && detail.p.includes('candidates = [') && detail.p.includes('selected = candidates[0]') && detail.rows >= 1 && detail.weights.includes('AiWeights'));
  const canvasPixels = await cdp.evaluate('(function(){var c=document.getElementById("aiBoardCanvas"); if(!c) return -1; var ctx=c.getContext("2d"); var d=ctx.getImageData(0,0,c.width,c.height).data; var n=0; for(var i=0;i<d.length;i+=4){ if(d[i]+d[i+1]+d[i+2] > 150) n++; } return n;})()');
  check('schematic board canvas draws non-empty pixels (pixels=' + String(canvasPixels) + ')', Number(canvasPixels) > 1000);
  // screenshot
  await cdp.evaluate('window.scrollTo(0, 0)');
  await sleep(250);
  const shot = await cdp.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  fs.mkdirSync(path.dirname(SHOT_PATH), { recursive: true });
  fs.writeFileSync(SHOT_PATH, Buffer.from(shot.result.data, 'base64'));
  check('AI tab screenshot saved', fs.existsSync(SHOT_PATH) && fs.statSync(SHOT_PATH).size > 20000);

  // ---------- real Godot battle #2: live switch & history selector ----------
  console.log('--- running real Godot BattleScene #2 ---');
  await sleep(250);
  const run2 = await runGodotBattle(base, tmp);
  check('Godot real BattleScene run #2 exits 0', run2.code === 0);
  if (run2.code !== 0) console.log(run2.out.slice(-1500));
  const updated = await cdp.waitFor('(function(){var s=window.AiDashboard && window.AiDashboard.state; return s && s.liveBattle && s.liveBattle.battleId && s.liveBattle.battleId !== ' + JSON.stringify(battle1.battleId) + ' && document.querySelectorAll(".ai-timeline-item").length >= 2 ? s.liveBattle.battleId : "";})()', 9000);
  check('second real battle replaces live battle automatically in browser', Boolean(updated) && updated !== battle1.battleId);
  const historyCount = await cdp.evaluate('(document.getElementById("aiBattleSelect")||{}).options ? document.getElementById("aiBattleSelect").options.length : 0');
  check('battle selector lists live + 2 real battles', Number(historyCount) >= 3);
  const switchedHistory = await cdp.evaluate('(function(){var s=document.getElementById("aiBattleSelect"); if(!s) return ""; s.value=' + JSON.stringify(battle1.battleId) + '; s.dispatchEvent(new Event("change")); return s.value;})()');
  const historyShown = await cdp.waitFor('(function(){var s=window.AiDashboard && window.AiDashboard.state; var pill=document.getElementById("aiLiveText"); var btn=document.getElementById("aiBackLiveBtn"); return s && s.viewBattleId===' + JSON.stringify(battle1.battleId) + ' && pill && pill.textContent==="历史回看" && btn && !btn.hidden ? "history" : "";})()', 6000);
  check('history selector loads archived battle read-only (history view)', Boolean(switchedHistory) && historyShown === 'history');
  const historyItems = await cdp.evaluate('document.querySelectorAll(".ai-timeline-item").length');
  check('archived battle timeline renders real recorded steps (items=' + String(historyItems) + ')', Number(historyItems) >= 2);
  await cdp.evaluate('document.getElementById("aiBackLiveBtn").click()');
  const backLive = await cdp.waitFor('(function(){var s=window.AiDashboard && window.AiDashboard.state; var pill=document.getElementById("aiLiveText"); return s && s.viewBattleId===null && pill && (pill.textContent==="实时连接" || pill.textContent==="实时重连中") && document.getElementById("aiBattleSelect").value==="live" ? "live" : "";})()', 6000);
  check('back-to-live returns to realtime current battle', backLive === 'live');
  const finalState = await getState(base);
  check('server keeps 2 independent real battle files', finalState.battles.length === 2 && finalState.battles.every((b) => fs.existsSync(path.join(tmp, 'ai_battles', b.battleId + '.json'))));
} catch (error) {
  failures += 1;
  console.log('  FAIL unexpected error: ' + String(error && error.stack ? error.stack : error));
} finally {
  try { if (cdp) cdp.close(); } catch { /* ignore */ }
  try { if (edge) edge.kill(); } catch { /* ignore */ }
  try { if (server) await server.close(); } catch { /* ignore */ }
  try { fs.rmSync(tmp, { recursive: true, force: true }); } catch { /* ignore */ }
  try { fs.rmSync(edgeDir, { recursive: true, force: true }); } catch { /* ignore */ }
  await sleep(200);
  console.log('');
  console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
  process.exitCode = failures > 0 ? 1 : 0;
}
