// game/tools/tests/e2e_dashboard_follow.mjs
// 真浏览器验收（Edge headless + CDP）：
//  A) 旧 idle 看板页存在时，新 running 后端在另一端口启动 -> 页面自动跳转挂接新后端并实时更新到最新结果（无需重启/刷新）。
//  B) 同后端新测试开始（idle -> running）时，页面当前在地图素材分页 -> 自动切回测试调度实时视图并跟随到结束。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const testsDir = path.dirname(__filename);
const toolsDir = path.resolve(testsDir, '..');
const gameDir = path.resolve(toolsDir, '..');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let checks = 0;
let failures = 0;
function check(label, ok) {
  checks += 1;
  if (ok) console.log('  OK   ' + label);
  else { failures += 1; console.log('  FAIL ' + label); }
}
function httpJson(url, method = 'GET', body = null) {
  return new Promise((resolve, reject) => {
    const data = body === null ? null : Buffer.from(JSON.stringify(body), 'utf8');
    const req = http.request(url, { method, timeout: 2500, headers: data ? { 'Content-Type': 'application/json', 'Content-Length': data.length } : {} }, (res) => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', (c) => { text += c; });
      res.on('end', () => {
        try { resolve({ status: res.statusCode, data: text ? JSON.parse(text) : null }); }
        catch { resolve({ status: res.statusCode, data: null }); }
      });
    });
    req.on('timeout', () => req.destroy(new Error('timeout')));
    req.on('error', reject);
    if (data) req.write(data);
    req.end();
  });
}
async function waitInstance(url, want, timeoutMs = 12000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const r = await httpJson(url + 'api/instance');
      if (r.status === 200 && r.data && r.data.ok && (want(r.data) || false)) return r.data;
    } catch { /* retry */ }
    await sleep(150);
  }
  return null;
}
async function startIdle(dataDir, slowName) {
  const scheduler = path.join(toolsDir, 'test_scheduler.mjs');
  const child = spawn(process.execPath, [scheduler, '--idle', '--keep-alive', '--filter', slowName, '--workers', '1', '--port', '0', '--no-lock', '--data-dir', dataDir], { cwd: gameDir, stdio: 'ignore' });
  const deadline = Date.now() + 15000;
  while (Date.now() < deadline) {
    await sleep(200);
    try {
      const f = path.join(dataDir, 'idle_run.json');
      if (!fs.existsSync(f)) continue;
      const info = JSON.parse(fs.readFileSync(f, 'utf8'));
      if (!info || !info.url) continue;
      const inst = await waitInstance(info.url, (d) => d.state === 'idle', 1000);
      if (inst) return { child, url: inst.url, pid: info.pid };
    } catch { /* retry */ }
    if (child.exitCode !== null) break;
  }
  return { child, url: '', pid: 0 };
}
async function stopChild(child) {
  if (!child) return;
  try {
    if (child.exitCode === null) {
      const pid = child.pid;
      // 尝试通过发现文件找到 URL 并 shutdown；失败直接 kill
      try { process.kill(pid, 'SIGTERM'); } catch { /* ignore */ }
      await sleep(200);
      if (child.exitCode === null) { try { child.kill(); } catch { /* ignore */ } }
    }
  } catch { /* ignore */ }
}
function startEdge(port, userDir) {
  return spawn(EDGE, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--window-size=1600,1000', '--remote-debugging-port=' + port, '--user-data-dir=' + userDir, 'about:blank'], { stdio: 'ignore' });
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
  await send('Emulation.setDeviceMetricsOverride', { width: 1600, height: 1000, deviceScaleFactor: 1, mobile: false });
  async function evaluate(expression) {
    const res = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    if (res.result && res.result.exceptionDetails) return undefined;
    return res.result && res.result.result ? res.result.result.value : undefined;
  }
  async function navigate(url) {
    await send('Page.navigate', { url });
    for (let i = 0; i < 60; i += 1) {
      await sleep(150);
      const ready = await evaluate('document.readyState');
      if (ready === 'complete') return true;
    }
    return false;
  }
  async function waitFor(expression, timeoutMs = 10000, intervalMs = 150) {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const v = await evaluate(expression);
      if (v) return v;
      await sleep(intervalMs);
    }
    return null;
  }
  return { ws, send, evaluate, navigate, waitFor, close() { try { ws.close(); } catch { /* ignore */ } } };
}

const slowName = 'test__e2e_follow_slow.gd';
const slowPath = path.join(gameDir, 'tests', slowName);
const edgeDir = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_follow_edge_'));
const edgePort = 9700 + Math.floor(Math.random() * 150);
let edge = null;
let cdp = null;
const cleanup = [];
try {
  fs.writeFileSync(slowPath, 'extends SceneTree\nfunc _initialize() -> void:\n\tOS.delay_msec(5200)\n\tprint("检查 1 项，失败 0 项")\n\tquit(0)\n', 'utf8');
  edge = startEdge(edgePort, edgeDir);
  cdp = await connectCdp(edgePort);

  // ---------- 场景 A：跨后端/跨端口自动挂接 ----------
  console.log('=== E2E A: old idle dashboard auto-attaches new running backend on another port ===');
  const tmpA = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_follow_a_'));
  const a = await startIdle(tmpA, slowName);
  cleanup.push(() => stopChild(a.child));
  check('idle backend A ready', Boolean(a.url));
  if (a.url) {
    const navOk = await cdp.navigate(a.url);
    check('browser loaded idle dashboard A', Boolean(navOk));
    await cdp.waitFor('!!document.getElementById("viewTabTest")', 5000);
    const idleStatus = await cdp.waitFor('(document.getElementById("runStatusText") || {}).textContent === "等待开始" && "ok"', 5000);
    check('A page shows idle waiting status', idleStatus === 'ok');
    await cdp.evaluate('window.__e2eFollowMarker = "page-a"');
    // start B: same dataDir, auto-run keep-alive, new process/port
    const scheduler = path.join(toolsDir, 'test_scheduler.mjs');
    const childB = spawn(process.execPath, [scheduler, '--filter', slowName, '--workers', '1', '--port', '0', '--keep-alive', '--no-lock', '--data-dir', tmpA], { cwd: gameDir, stdio: 'ignore' });
    cleanup.push(() => stopChild(childB));
    let bUrl = '';
    const deadlineB = Date.now() + 12000;
    while (Date.now() < deadlineB) {
      await sleep(200);
      try {
        const f = path.join(tmpA, 'active_run.json');
        if (fs.existsSync(f)) {
          const info = JSON.parse(fs.readFileSync(f, 'utf8'));
          if (info && info.pid === childB.pid && info.url) {
            const inst = await waitInstance(info.url, (d) => d.ok === true && d.pid === childB.pid, 800);
            if (inst) { bUrl = inst.url; break; }
          }
        }
      } catch { /* retry */ }
    }
    check('new running backend B started on another port', Boolean(bUrl) && new URL(bUrl).origin !== new URL(a.url).origin);
    if (bUrl) {
      const bOrigin = new URL(bUrl).origin;
      const moved = await cdp.waitFor('location.origin === ' + JSON.stringify(bOrigin) + ' && document.readyState === "complete" && !!document.getElementById("viewTabTest") && "moved"', 8000);
      check('browser auto-redirects/attaches to new backend B', moved === 'moved');
      check('A page was replaced (marker gone after cross-origin navigation)', (await cdp.evaluate('window.__e2eFollowMarker || "none"')) === 'none');
      await cdp.evaluate('window.__e2eFollowMarker = "page-b"');
      const runningSeen = await cdp.waitFor('(function(){var t=(document.getElementById("runStatusText")||{}).textContent||""; return (t==="运行中" || t==="全部通过") ? t : "";})()', 4000);
      check('B page shows running/passed state live', runningSeen === '运行中' || runningSeen === '全部通过');
      const passed = await cdp.waitFor('(document.getElementById("runStatusText")||{}).textContent === "全部通过" && "passed"', 9000);
      check('B page updates to latest finished results without restart/refresh', passed === 'passed');
      const markerStill = await cdp.evaluate('window.__e2eFollowMarker || "none"');
      const kpi = await cdp.evaluate('(document.getElementById("kpiSuites")||{}).textContent || ""');
      check('B page live-updated in same document after attach', markerStill === 'page-b');
      check('B page displays finished suite result (kpiSuites=' + kpi + ')', kpi.includes('1/1'));
      const testVisible = await cdp.evaluate('!!document.getElementById("testView") && !document.getElementById("testView").hidden');
      check('after auto attach homepage is on test view', testVisible === true);
      try { await httpJson(bUrl + 'api/shutdown', 'POST'); } catch { /* ignore */ }
      await stopChild(childB);
    }
    try { await httpJson(a.url + 'api/shutdown', 'POST'); } catch { /* ignore */ }
    await stopChild(a.child);
    await sleep(300);
  }
  try { fs.rmSync(tmpA, { recursive: true, force: true }); } catch { /* ignore */ }

  // ---------- 场景 B：同后端新 run 出现时自动切回实时测试视图 ----------
  console.log('=== E2E B: new run auto-switches from map assets tab to live test view ===');
  const tmpB = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_follow_b_'));
  const a2 = await startIdle(tmpB, slowName);
  cleanup.push(() => stopChild(a2.child));
  check('idle backend A2 ready', Boolean(a2.url));
  if (a2.url) {
    await cdp.navigate(a2.url);
    await cdp.waitFor('!!document.getElementById("viewTabAssets")', 5000);
    await cdp.evaluate('document.getElementById("viewTabAssets").click()');
    await sleep(200);
    const onAssets = await cdp.evaluate('(function(){var a=document.getElementById("assetsView"), t=document.getElementById("testView"); return !!a && !a.hidden && !!t && t.hidden;})()');
    check('user is viewing map assets tab before test starts', onAssets === true);
    await cdp.evaluate('window.__e2eSwitchMarker = "same-page"');
    const started = await httpJson(a2.url + 'api/start', 'POST');
    check('POST /api/start triggers new run on idle backend', started.status === 200 && started.data && started.data.ok === true);
    const switched = await cdp.waitFor('(function(){var t=document.getElementById("testView"), a=document.getElementById("assetsView"), tab=document.getElementById("viewTabTest"); return !!t && !t.hidden && !!a && a.hidden && !!tab && tab.classList.contains("active");})()', 5000);
    check('homepage auto-switches from map assets tab to live test view', switched === true);
    const liveStatus = await cdp.waitFor('(function(){var t=(document.getElementById("runStatusText")||{}).textContent||""; return (t==="运行中"||t==="全部通过") ? t : "";})()', 3000);
    check('auto-switched page tracks running/passed test state', liveStatus === '运行中' || liveStatus === '全部通过');
    const hint = await cdp.waitFor('((document.getElementById("startHint")||{}).textContent || "").includes("检测到新测试") ? "hint" : ""', 3000);
    check('auto-switch notice is shown non-blockingly', hint === 'hint');
    const terminal2 = await cdp.waitFor('(function(){var t=(document.getElementById("runStatusText")||{}).textContent||""; return (t==="全部通过"||t==="存在失败"||t==="异常"||t==="运行结束") ? t : "";})()', 16000);
    check('live view reaches finished results without refresh/restart (status=' + String(terminal2) + ')', terminal2 === '全部通过');
    check('auto-switch stayed in same document (no forced reload)', (await cdp.evaluate('window.__e2eSwitchMarker || "none"')) === 'same-page');
    const kpi2 = await cdp.evaluate('(document.getElementById("kpiSuites")||{}).textContent || ""');
    check('auto-switched live view shows latest suite result (kpiSuites=' + kpi2 + ')', kpi2.includes('1/1'));
    try { await httpJson(a2.url + 'api/shutdown', 'POST'); } catch { /* ignore */ }
    await stopChild(a2.child);
    await sleep(300);
  }
  try { fs.rmSync(tmpB, { recursive: true, force: true }); } catch { /* ignore */ }

  // ---------- 场景 C：历史回看中开始新测试 -> 自动退出历史回看并切到实时 ----------
  console.log('=== E2E C: new run auto-exits history review and switches to live test view ===');
  const tmpC = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_follow_c_'));
  fs.mkdirSync(path.join(tmpC, 'runs'), { recursive: true });
  const histId = '20990101-321';
  fs.writeFileSync(path.join(tmpC, 'runs', histId + '.json'), JSON.stringify({
    runId: histId, startedAt: Date.now() - 60000, finishedAt: Date.now() - 58000, status: 'passed', wallSeconds: 2,
    summary: { suites: 3, total: 30, failSuites: 0 }, failures: [], suiteDurations: {},
  }));
  const a3 = await startIdle(tmpC, slowName);
  cleanup.push(() => stopChild(a3.child));
  check('idle backend A3 ready', Boolean(a3.url));
  if (a3.url) {
    await cdp.navigate(a3.url);
    await cdp.waitFor('document.getElementById("historySelect") && document.getElementById("historySelect").options.length >= 2', 5000);
    await cdp.evaluate('(function(){var s=document.getElementById("historySelect"); s.value=' + JSON.stringify(histId) + '; s.dispatchEvent(new Event("change"));})()');
    const archived = await cdp.waitFor('(function(){var s=document.getElementById("historySelect"); var txt=(document.getElementById("archivedText")||{}).textContent||""; return !!s && s.value===' + JSON.stringify(histId) + ' ? "archived" : "";})()', 5000);
    check('user is reviewing an archived history run before test starts', archived === 'archived');
    await cdp.evaluate('window.__e2eHistoryMarker = "same-page-history"');
    const started3 = await httpJson(a3.url + 'api/start', 'POST');
    check('POST /api/start starts new run while reviewing history', started3.status === 200 && started3.data && started3.data.ok === true);
    const liveBack = await cdp.waitFor('(function(){var s=document.getElementById("historySelect"); var t=document.getElementById("testView"); return !!s && s.value==="live" && !!t && !t.hidden ? "live" : "";})()', 6000);
    check('new run auto-exits history review to live view (historySelect=live)', liveBack === 'live');
    const hint3 = await cdp.waitFor('((document.getElementById("startHint")||{}).textContent || "").includes("检测到新测试") ? "hint" : ""', 3000);
    check('history auto-switch notice is shown', hint3 === 'hint');
    const passed3 = await cdp.waitFor('(function(){var t=(document.getElementById("runStatusText")||{}).textContent||""; return (t==="全部通过"||t==="存在失败"||t==="异常") ? t : "";})()', 16000);
    check('live view reaches finished results after leaving history review (status=' + String(passed3) + ')', passed3 === '全部通过');
    check('history auto-switch stayed in same document (no forced reload)', (await cdp.evaluate('window.__e2eHistoryMarker || "none"')) === 'same-page-history');
    try { await httpJson(a3.url + 'api/shutdown', 'POST'); } catch { /* ignore */ }
    await stopChild(a3.child);
    await sleep(300);
  }
  try { fs.rmSync(tmpC, { recursive: true, force: true }); } catch { /* ignore */ }
} catch (error) {
  failures += 1;
  console.log('  FAIL unexpected error: ' + String(error && error.stack ? error.stack : error));
} finally {
  try { if (cdp) cdp.close(); } catch { /* ignore */ }
  try { if (edge) edge.kill(); } catch { /* ignore */ }
  for (const fn of cleanup) { try { await fn(); } catch { /* ignore */ } }
  try { if (fs.existsSync(slowPath)) fs.unlinkSync(slowPath); } catch { /* ignore */ }
  try { fs.rmSync(edgeDir, { recursive: true, force: true }); } catch { /* ignore */ }
  await sleep(200);
  console.log('');
  console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
  process.exitCode = failures > 0 ? 1 : 0;
}
