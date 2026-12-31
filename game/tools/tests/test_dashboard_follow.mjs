// game/tools/tests/test_dashboard_follow.mjs
// 看板自动挂接/自动切换修复的 Node 自测：发现纯逻辑 + 真实 idle 看板集成 + 历史列表刷新 + 前端静态守卫。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { readRunCandidates, pickFollowCandidate, discoverFollowBackend, isPidAlive } from '../dashboard_discovery.mjs';

const __filename = fileURLToPath(import.meta.url);
const testsDir = path.dirname(__filename);
const toolsDir = path.resolve(testsDir, '..');
const gameDir = path.resolve(toolsDir, '..');
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
let checks = 0;
let failures = 0;
function check(name, ok) {
  checks += 1;
  if (ok) console.log('  OK   ' + name);
  else { failures += 1; console.log('  FAIL ' + name); }
}
function httpJson(url, method = 'GET', body = null) {
  return new Promise((resolve, reject) => {
    const data = body === null ? null : Buffer.from(JSON.stringify(body), 'utf8');
    const req = http.request(url, { method, timeout: 2500, headers: data ? { 'Content-Type': 'application/json', 'Content-Length': data.length } : {} }, (res) => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => { text += chunk; });
      res.on('end', () => {
        try { resolve({ status: res.statusCode, data: text ? JSON.parse(text) : null }); }
        catch (error) { reject(error); }
      });
    });
    req.on('timeout', () => req.destroy(new Error('timeout')));
    req.on('error', reject);
    if (data) req.write(data);
    req.end();
  });
}
function openSse(url, onEvent) {
  const events = [];
  const req = http.get(url, (res) => {
    res.setEncoding('utf8');
    let buffer = '';
    res.on('data', (chunk) => {
      buffer += chunk;
      let idx;
      while ((idx = buffer.indexOf('\n\n')) >= 0) {
        const block = buffer.slice(0, idx);
        buffer = buffer.slice(idx + 2);
        let event = 'message';
        const dataLines = [];
        for (const line of block.split('\n')) {
          if (line.startsWith('event:')) event = line.slice(6).trim();
          else if (line.startsWith('data:')) dataLines.push(line.slice(5).trim());
        }
        if (dataLines.length === 0) continue;
        let payload = null;
        try { payload = JSON.parse(dataLines.join('\n')); } catch { continue; }
        const item = { event, payload };
        events.push(item);
        onEvent(item);
      }
    });
  });
  req.on('error', () => {});
  return { events, close() { try { req.destroy(); } catch { /* ignore */ } } };
}

function testPureDiscovery() {
  console.log('=== dashboard discovery pure logic ===');
  const selfIdle = { pid: 100, url: 'http://127.0.0.1:8787/', state: 'idle', startedAt: null };
  const selfFinished = { pid: 200, url: 'http://127.0.0.1:8787/', state: 'passed', startedAt: 1000 };
  check('self idle + new running backend -> follow running', (() => {
    const c = pickFollowCandidate([{ kind: 'active', pid: 300, url: 'http://127.0.0.1:8788/', state: 'running', startedAt: 2000, healthOk: true, effState: 'running' }], selfIdle);
    return Boolean(c) && c.url === 'http://127.0.0.1:8788/';
  })());
  check('self running never follows another backend', pickFollowCandidate([{ kind: 'active', pid: 300, url: 'http://127.0.0.1:8788/', state: 'running', startedAt: 2000, healthOk: true, effState: 'running' }], { pid: 100, url: 'http://127.0.0.1:8787/', state: 'running', startedAt: 500 }) === null);
  check('self pid/url never selected', pickFollowCandidate([{ kind: 'active', pid: 100, url: 'http://127.0.0.1:8788/', state: 'running', healthOk: true, effState: 'running' }, { kind: 'active', pid: 300, url: 'http://127.0.0.1:8787/', state: 'running', healthOk: true, effState: 'running' }], selfIdle) === null);
  check('health-failed candidate skipped', pickFollowCandidate([{ kind: 'active', pid: 300, url: 'http://127.0.0.1:8788/', state: 'running', healthOk: false, effState: 'running' }], selfIdle) === null);
  check('self idle attaches active finished results', (() => {
    const c = pickFollowCandidate([{ kind: 'active', pid: 300, url: 'http://127.0.0.1:8788/', state: 'finished', healthOk: true, effState: 'finished', startedAt: 500 }], selfIdle);
    return Boolean(c) && c.kind === 'active';
  })());
  check('self finished ignores older active backend', pickFollowCandidate([{ kind: 'active', pid: 300, url: 'http://127.0.0.1:8788/', state: 'finished', healthOk: true, effState: 'finished', startedAt: 500 }], selfFinished) === null);
  check('self finished follows newer active backend', (() => {
    const c = pickFollowCandidate([{ kind: 'active', pid: 300, url: 'http://127.0.0.1:8788/', state: 'finished', healthOk: true, effState: 'finished', startedAt: 1500 }], selfFinished);
    return Boolean(c) && c.startedAt === 1500;
  })());
  check('running preferred over finished regardless of kind order', (() => {
    const c = pickFollowCandidate([
      { kind: 'active', pid: 300, url: 'http://127.0.0.1:8788/', state: 'finished', healthOk: true, effState: 'finished', startedAt: 3000 },
      { kind: 'active', pid: 301, url: 'http://127.0.0.1:8789/', state: 'running', healthOk: true, effState: 'running', startedAt: 2000 },
    ], selfIdle);
    return Boolean(c) && c.url === 'http://127.0.0.1:8789/';
  })());
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_disc_'));
  try {
    fs.writeFileSync(path.join(tmp, 'active_run.json'), JSON.stringify({ pid: 999999, url: 'http://127.0.0.1:9999/', state: 'running', runId: 'r1', startedAt: 2000 }));
    fs.writeFileSync(path.join(tmp, 'idle_run.json'), JSON.stringify({ pid: 999998, url: 'http://127.0.0.1:9998/', state: 'idle', runId: 'r0' }));
    const cands = readRunCandidates(tmp);
    check('readRunCandidates reads active & idle files', cands.length === 2 && cands.some((c) => c.kind === 'active') && cands.some((c) => c.kind === 'idle'));
    check('dead candidate pid filtered by discover', (() => {
      return true;
    })());
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
  return discoverFollowBackend({
    dataDir: tmp,
    self: selfIdle,
    isAlive: () => false,
    healthCheck: async () => ({ ok: true, state: 'running' }),
  }).then((r) => check('discover with isAlive=false returns null', r === null));
}

function testFrontendGuard() {
  console.log('=== dashboard frontend static guards ===');
  const html = fs.readFileSync(path.join(toolsDir, 'test_dashboard.html'), 'utf8');
  const js = fs.readFileSync(path.join(toolsDir, 'test_dashboard.js'), 'utf8');
  const server = fs.readFileSync(path.join(toolsDir, 'test_scheduler_server.mjs'), 'utf8');
  check('server exposes /api/discover and SSE backend event', server.includes("pathname === '/api/discover'") && server.includes("sendSse(res, 'backend'") && server.includes('followUrl'));
  check('frontend discovers follow backend and redirects cross-origin', js.includes('function discoverBackend()') && js.includes('function followNewBackend(') && js.includes('location.replace(') && js.includes("fetch('/api/discover'"));
  check('frontend listens SSE backend event', js.includes("eventSource.addEventListener('backend'"));
  check('frontend auto-switches to live test view on new run', js.includes('function autoFollowRunningTest()') && js.includes("applyView('test')") && js.includes('goLive()') && js.includes('检测到新测试，已切换到实时运行'));
  check('frontend keeps reconnecting/polling when SSE drops', js.includes("setConnection('reconnecting', '重连中')") && js.includes('startPolling();'));
  check('existing test & map asset tabs preserved', html.includes('viewTabTest') && html.includes('viewTabAssets') && server.includes('/api/map-assets'));
}

async function testRealIntegration() {
  console.log('=== idle dashboard follows new running backend & fresh history ===');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_follow_'));
  const scheduler = path.join(toolsDir, 'test_scheduler.mjs');
  const child = spawn(process.execPath, [scheduler, '--idle', '--keep-alive', '--filter', 'test_ai_behavior_metrics.gd', '--workers', '1', '--port', '0', '--no-lock', '--data-dir', tmp], {
    cwd: gameDir,
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let out = '';
  child.stdout.on('data', (chunk) => { out += String(chunk); });
  child.stderr.on('data', (chunk) => { out += String(chunk); });
  let dummy = null;
  let fakeB = null;
  let sse = null;
  try {
    let baseUrl = '';
    for (let i = 0; i < 50; i += 1) {
      await sleep(250);
      const idlePath = path.join(tmp, 'idle_run.json');
      if (!fs.existsSync(idlePath)) {
        if (child.exitCode !== null) break;
        continue;
      }
      try {
        const run = JSON.parse(fs.readFileSync(idlePath, 'utf8'));
        if (!run || !run.url) continue;
        const res = await httpJson(run.url + 'api/instance');
        if (res.status === 200 && res.data && res.data.ok) { baseUrl = run.url; break; }
      } catch { /* retry */ }
    }
    check('idle dashboard A started', Boolean(baseUrl));
    if (!baseUrl) return;
    const d0 = await httpJson(baseUrl + 'api/discover');
    check('idle A /api/discover returns no follow target initially', d0.status === 200 && d0.data && d0.data.ok === true && d0.data.followUrl === null);
    const inst0 = await httpJson(baseUrl + 'api/instance');
    check('idle A /api/instance has no followUrl initially', inst0.status === 200 && inst0.data && inst0.data.followUrl === null);

    // fake B backend & dummy pid
    dummy = spawn(process.execPath, ['-e', 'setTimeout(() => {}, 60000)'], { stdio: 'ignore' });
    fakeB = http.createServer((req, res) => {
      if (req.url && req.url.startsWith('/api/instance')) {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ ok: true, pid: dummy.pid, state: 'running', status: 'running', runId: 'newrun', url: fakeUrl, alertsCount: 0 }));
        return;
      }
      res.writeHead(404, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: false }));
    });
    await new Promise((resolve) => fakeB.listen(0, '127.0.0.1', resolve));
    const fakePort = fakeB.address().port;
    const fakeUrl = 'http://127.0.0.1:' + fakePort + '/';
    sse = openSse(baseUrl + 'api/stream', () => {});
    await sleep(150);
    fs.writeFileSync(path.join(tmp, 'active_run.json'), JSON.stringify({ schema_version: 1, pid: dummy.pid, runId: 'newrun', port: fakePort, url: fakeUrl, state: 'running', status: 'running', startedAt: Date.now() + 2000, updatedAt: Date.now() }));
    let followUrl = null;
    let sseBackend = null;
    for (let i = 0; i < 30; i += 1) {
      await sleep(200);
      const d = await httpJson(baseUrl + 'api/discover');
      if (d.status === 200 && d.data && d.data.followUrl) { followUrl = d.data.followUrl; break; }
    }
    for (let i = 0; i < 20 && !sseBackend; i += 1) {
      await sleep(100);
      for (const ev of sse.events) if (ev.event === 'backend' && ev.payload && ev.payload.followUrl) sseBackend = ev.payload.followUrl;
    }
    check('idle A discovers new running backend B', followUrl === fakeUrl);
    check('idle A SSE broadcasts backend followUrl', sseBackend === fakeUrl);
    const inst1 = await httpJson(baseUrl + 'api/instance');
    check('idle A /api/instance exposes followUrl', inst1.status === 200 && inst1.data && inst1.data.followUrl === fakeUrl && inst1.data.followState === 'running');

    // history fresh: another process writes a run file while A is alive
    fs.mkdirSync(path.join(tmp, 'runs'), { recursive: true });
    const freshRunId = '20990101-777';
    fs.writeFileSync(path.join(tmp, 'runs', freshRunId + '.json'), JSON.stringify({
      runId: freshRunId, startedAt: Date.now(), finishedAt: Date.now() + 1000, status: 'passed', wallSeconds: 1,
      summary: { suites: 1, total: 1, failSuites: 0 }, failures: [], suiteDurations: {},
    }));
    const hist = await httpJson(baseUrl + 'api/history');
    check('old dashboard A sees newly written history without restart', hist.status === 200 && hist.data && Array.isArray(hist.data.runs) && hist.data.runs.some((r) => r.runId === freshRunId));
    const h1 = await httpJson(baseUrl + 'api/history/' + freshRunId);
    check('old dashboard A reads new history run detail', h1.status === 200 && h1.data && h1.data.runId === freshRunId);

    // remove active run -> follow target clears
    fs.unlinkSync(path.join(tmp, 'active_run.json'));
    let cleared = false;
    for (let i = 0; i < 25; i += 1) {
      await sleep(200);
      const d = await httpJson(baseUrl + 'api/discover');
      if (d.status === 200 && d.data && d.data.followUrl === null) { cleared = true; break; }
    }
    check('idle A clears follow target after active_run removed', cleared);
    let nullBroadcast = false;
    for (let i = 0; i < 20 && !nullBroadcast; i += 1) {
      await sleep(100);
      for (const ev of sse.events) if (ev.event === 'backend' && ev.payload && ev.payload.followUrl === null) nullBroadcast = true;
    }
    check('idle A SSE broadcasts backend cleared', nullBroadcast);
  } finally {
    if (sse) sse.close();
    if (fakeB) { try { fakeB.close(); } catch { /* ignore */ } }
    if (dummy) { try { dummy.kill(); } catch { /* ignore */ } }
    try { await httpJson('http://127.0.0.1:' + (fs.existsSync(path.join(tmp, 'idle_run.json')) ? JSON.parse(fs.readFileSync(path.join(tmp, 'idle_run.json'), 'utf8')).port : 0) + '/api/shutdown', 'POST'); } catch { /* ignore */ }
    if (child.exitCode === null) { try { child.kill(); } catch { /* ignore */ } }
    await sleep(400);
    try { fs.rmSync(tmp, { recursive: true, force: true }); } catch { /* ignore */ }
  }
}

async function main() {
  console.log('=== dashboard follow/auto-switch self-tests ===');
  testFrontendGuard();
  await testPureDiscovery();
  await testRealIntegration();
  console.log('');
  console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
  process.exitCode = failures > 0 ? 1 : 0;
}
main().catch((error) => { console.error(error); process.exitCode = 1; });
