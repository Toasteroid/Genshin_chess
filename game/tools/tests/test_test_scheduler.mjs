import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync, spawn } from 'node:child_process';
import http from 'node:http';
import * as lib from '../test_scheduler_lib.mjs';

const __filename = fileURLToPath(import.meta.url);
const testsToolsDir = path.dirname(__filename);
const toolsDir = path.resolve(testsToolsDir, '..');
const gameDir = path.resolve(toolsDir, '..');
let checks = 0;
let failures = 0;

function check(name, ok) {
  checks += 1;
  if (ok) {
    console.log('  OK   ' + name);
  } else {
    failures += 1;
    console.log('  FAIL ' + name);
  }
}

function testDiscovery() {
  console.log('=== discovery / config ===');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_sched_'));
  try {
    fs.writeFileSync(path.join(tmp, 'test_b.gd'), '');
    fs.writeFileSync(path.join(tmp, 'test_a.gd'), '');
    fs.writeFileSync(path.join(tmp, 'helper.gd'), '');
    check('discover default test_*.gd sorted', JSON.stringify(lib.discoverTestFiles(tmp)) === JSON.stringify(['test_a.gd', 'test_b.gd']));
    check('discover custom filter', JSON.stringify(lib.discoverTestFiles(tmp, 'test_a*.gd')) === JSON.stringify(['test_a.gd']));
    const config = lib.loadConfig(gameDir);
    check('real config loads & has workers/sharding/server', Boolean(config && config.workers && config.sharding && config.server && config.sharding.require_marker === 'GMAT_SHARD'));
    check('real tests detection: save_random_parity supports GMAT_SHARD', lib.detectShardSupport(path.join(gameDir, 'tests', 'test_save_random_parity.gd')));
    check('real tests detection: non-sharded suite false', !lib.detectShardSupport(path.join(gameDir, 'tests', 'test_ai_behavior_metrics.gd')));
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

function testShardingAndPlan() {
  console.log('=== sharding / plan ===');
  const config = {
    slow_first: ['slow_a.gd', 'slow_b.gd'],
    fallback_seconds: { 'slow_a.gd': 120, 'slow_b.gd': 18 },
    default_estimate_seconds: 12,
    watchdog_seconds: 45,
    heavy_budgets: { 'slow_a.gd': 120 },
    sharding: { target_seconds: 10, default_max_shards: 4, min_estimated_seconds: 8, known_max_shards: { 'slow_a.gd': 4 } },
  };
  const noShard = lib.chooseShardCount({ suite: 'x.gd', estimatedSeconds: 120, shardable: false, config });
  check('no shard support => 1', noShard.shards === 1 && noShard.reason === 'not_shardable');
  const sp = lib.chooseShardCount({ suite: 'slow_a.gd', shardable: true, config });
  check('save_random_parity fallback 120s => 4 shards', sp.shards === 4 && sp.estimateSource === 'fallback' && sp.reason.startsWith('auto:fallback'));
  const s25 = lib.chooseShardCount({ suite: 'x.gd', estimatedSeconds: 25, shardable: true, config });
  check('estimate 25s => 3 shards', s25.shards === 3);
  const s7 = lib.chooseShardCount({ suite: 'x.gd', estimatedSeconds: 7, shardable: true, config });
  check('estimate 7s (<8s min) => 1', s7.shards === 1 && s7.reason === 'below_min_seconds');
  const s8 = lib.chooseShardCount({ suite: 'x.gd', estimatedSeconds: 8, shardable: true, config });
  check('estimate 8s (ceil 8/10=1) => 1 target_not_exceeded', s8.shards === 1 && s8.reason === 'target_not_exceeded');
  const hist = lib.normalizeHistory([{ suiteDurations: { 'x.gd': 25 } }, { suiteDurations: { 'x.gd': 27 } }]);
  check('normalizeHistory median', Math.abs(hist['x.gd'].median - 26) < 0.001);
  const sHist = lib.chooseShardCount({ suite: 'x.gd', shardable: true, config, historyBySuite: hist });
  check('history median 26s overrides fallback => 3 shards source=history', sHist.shards === 3 && sHist.estimateSource === 'history');
  const capped = lib.chooseShardCount({ suite: 'x.gd', estimatedSeconds: 500, shardable: true, config });
  check('shards capped by default_max_shards', capped.shards === 4);
  const plan = lib.buildPlan({
    tests: ['fast.gd', 'slow_a.gd', 'slow_b.gd'],
    testsDir: gameDir,
    config,
    historyBySuite: {},
    shardSupport: { 'fast.gd': false, 'slow_a.gd': true, 'slow_b.gd': false },
  });
  const ids = plan.tasks.map((t) => t.id);
  check('plan shard tasks & ids for slow_a', plan.shardPlans['slow_a.gd'].shards === 4 && ids.includes('slow_a.gd#0') && ids.includes('slow_a.gd#3'));
  check('plan slow_a first (LPT 30s per shard > slow_b 18s > fast 12s)', ids[0] === 'slow_a.gd#0' && ids[3] === 'slow_a.gd#3' && ids[4] === 'slow_b.gd');
  check('plan shard env & budget', plan.tasks.find((t) => t.id === 'slow_a.gd#2').envShard === '2/4' && plan.tasks.find((t) => t.id === 'slow_a.gd#0').watchdogSeconds === 120);
  check('plan single-file no GMAT_SHARD env', plan.tasks.find((t) => t.id === 'slow_b.gd').envShard === null);
}

function testAdaptive() {
  console.log('=== adaptive concurrency ===');
  const idleCap = lib.computeStartupCap({ cpuCount: 24, busyPct: 0.0, minWorkers: 4, maxWorkers: 24 });
  check('startup idle 24 cores => 24', idleCap === 24);
  const halfCap = lib.computeStartupCap({ cpuCount: 24, busyPct: 0.5, minWorkers: 4, maxWorkers: 24 });
  check('startup 50% external busy => external cores reserved (15)', halfCap === 15);
  const clamped = lib.computeStartupCap({ cpuCount: 24, busyPct: 1.0, minWorkers: 4, maxWorkers: 24 });
  check('startup full external load leaves ~5 workers (clamped 4..5)', clamped === 5);
  const cfg = { workers: { memory_high_water: 0.88, memory_low_water: 0.80, cpu_idle_threshold: 0.65, cpu_saturated_threshold: 0.95 } };
  check('memory high => halve target', lib.computeAdaptiveTarget({ currentTarget: 16, busyPct: 0.3, memUsedPct: 0.9, queueRemaining: 5, minWorkers: 4, maxWorkers: 24, config: cfg }).target === 8);
  check('memory pressure => target - 1', lib.computeAdaptiveTarget({ currentTarget: 16, busyPct: 0.3, memUsedPct: 0.82, queueRemaining: 5, minWorkers: 4, maxWorkers: 24, config: cfg }).target === 15);
  check('cpu saturated => hold', lib.computeAdaptiveTarget({ currentTarget: 12, busyPct: 0.99, memUsedPct: 0.3, queueRemaining: 10, minWorkers: 4, maxWorkers: 24, config: cfg }).target === 12);
  const up = lib.computeAdaptiveTarget({ currentTarget: 12, busyPct: 0.2, memUsedPct: 0.3, queueRemaining: 10, minWorkers: 4, maxWorkers: 24, config: cfg });
  check('cpu idle with queue => +1', up.target === 13 && up.reason === 'cpu_underutilized');
  const noQueue = lib.computeAdaptiveTarget({ currentTarget: 12, busyPct: 0.2, memUsedPct: 0.3, queueRemaining: 0, minWorkers: 4, maxWorkers: 24, config: cfg });
  check('cpu idle no queue => steady', noQueue.target === 12 && noQueue.reason === 'steady');
  check('target never exceeds max', lib.computeAdaptiveTarget({ currentTarget: 24, busyPct: 0.1, memUsedPct: 0.3, queueRemaining: 5, minWorkers: 4, maxWorkers: 24, config: cfg }).target === 24);
  const p = lib.sampleCpuTimes([{ times: { user: 10, nice: 0, sys: 10, irq: 0, idle: 80 } }]);
  const q = lib.sampleCpuTimes([{ times: { user: 20, nice: 0, sys: 10, irq: 0, idle: 90 } }]);
  check('cpuBusyPercent from deltas', Math.abs(lib.cpuBusyPercent(p, q) - 0.5) < 0.001);
  check('memoryUsedPercent', Math.abs(lib.memoryUsedPercent(100, 25) - 0.75) < 0.001);
}

function testParsing() {
  console.log('=== parsing / aggregation / contract ===');
  const ok = lib.parseSuiteOutput('hello\n检查 15 项，失败 0 项\nbye\n', '');
  check('Chinese summary parsed (15/0)', ok.checks === 15 && ok.fails === 0 && ok.summaryOk === true);
  const failed = lib.parseSuiteOutput('  [FAIL] something\n检查 10 项，失败 2 项\n', 'Parse Error: bad');
  check('failed summary parsed (10/2) and not ok', failed.checks === 10 && failed.fails === 2 && failed.summaryOk === false);
  check('bad lines collected from stdout+stderr', failed.badLines.some((x) => x.includes('FAIL')) && failed.badLines.some((x) => x.includes('Parse Error')));
  const none = lib.parseSuiteOutput('no summary here\n', '');
  check('missing summary => checks 0 summaryOk false', none.checks === 0 && none.summaryOk === false);
  const zero = lib.parseSuiteOutput('检查 0 项，失败 0 项\n', '');
  check('zero assertions => not ok', zero.checks === 0 && zero.summaryOk === false);
  const good = lib.parseSuiteOutput('检查 8 项，失败 0 项\n', '');
  const good2 = lib.parseSuiteOutput('检查 7 项，失败 0 项\n', '');
  const agg = lib.aggregateShards('s.gd', [{ parsed: good }, { parsed: good2 }]);
  check('shard aggregation sum checks/fails & pass', agg.checks === 15 && agg.fails === 0 && agg.summaryOk === true && agg.messages.length === 0);
  const badShard = { parsed: { checks: 4, fails: 1, summaryOk: false, rawLine: '检查 4 项，失败 1 项', badLines: ['[FAIL] boom'] } };
  const aggBad = lib.aggregateShards('s.gd', [{ parsed: good }, badShard]);
  check('shard aggregation failure produces bad + NOT GREEN', aggBad.checks === 12 && aggBad.fails === 1 && aggBad.messages.length === 2 && aggBad.messages[1].includes('NOT GREEN'));
  const aggZero = lib.aggregateShards('s.gd', [{ stdout: 'no summary', stderr: '' }]);
  check('aggregate zero assertions => NO ASSERTIONS RAN', aggZero.messages.some((m) => m.includes('NO ASSERTIONS RAN')));
  check('formatSummaryLine exact contract', lib.formatSummaryLine({ suites: 339, total: 11673, failSuites: 0, wallSeconds: 118.8 }) === 'SUITES=339 TOTAL=11673 FAILSUITES=0 WALL=118.8s');
  check('formatSlowest strips .gd/#n & sorts', lib.formatSlowest({ 'b.gd#1': 12.34, 'a.gd': 20.05, 'c.gd': 5.0 }, 2) === 'a:20.1s,b:12.3s');
  const slow = lib.slowList({ 'a.gd': 9.9, 'b.gd#0': 10.0, 'c.gd': 12.5 });
  check('slowList >=10 sorted desc', slow.length === 2 && slow[0].name === 'c.gd' && slow[1].name === 'b.gd#0');
  const eta = lib.estimateEtaSeconds({ pending: [{ estimateSeconds: 10 }, { estimateSeconds: 10 }], running: [], targetWorkers: 4 });
  check('estimateEtaSeconds = pending/target', Math.abs(eta - 5) < 0.001);
}

function testCpuCap() {
  console.log('=== CPU cap controller ===');
  check('normalize accepts 50/80/100 & strings', lib.normalizeCpuCapPercent(50) === 50 && lib.normalizeCpuCapPercent('80') === 80 && lib.normalizeCpuCapPercent(100) === 100);
  check('normalize rejects out of range/decimal/text/empty', lib.normalizeCpuCapPercent(49) === null && lib.normalizeCpuCapPercent(101) === null && lib.normalizeCpuCapPercent('80.5') === null && lib.normalizeCpuCapPercent('abc') === null && lib.normalizeCpuCapPercent('') === null);
  check('initial allowed 24 workers at 80/75/70/100%', lib.initialCapAllowed({ baseTarget: 24, capPercent: 80 }) === 19 && lib.initialCapAllowed({ baseTarget: 24, capPercent: 75 }) === 18 && lib.initialCapAllowed({ baseTarget: 24, capPercent: 70 }) === 17 && lib.initialCapAllowed({ baseTarget: 24, capPercent: 100 }) === 24);
  check('initial allowed clamps min 1', lib.initialCapAllowed({ baseTarget: 1, capPercent: 50 }) === 1);
  const disabled = lib.stepCpuCap({ capPercent: 100, baseTarget: 24, allowedWorkers: 10, holding: true, busyPercent: 99 });
  check('cap 100 disables cap & returns base target', disabled.enabled === false && disabled.holding === false && disabled.allowedWorkers === 24 && disabled.state === 'disabled');
  const ramp = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 19, allowedWorkers: 19, holding: false, busyPercent: 70, rampWorkers: 2 });
  check('below resume threshold ramps +2', ramp.allowedWorkers === 21 && ramp.state === 'ramping' && ramp.reason === 'cpu_cap_ramp' && ramp.holding === false);
  const hold = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 19, allowedWorkers: 19, holding: false, busyPercent: 80, rampWorkers: 2 });
  check('at/above cap holds & stops dispatch', hold.holding === true && hold.allowedWorkers === 19 && hold.state === 'holding' && hold.reason === 'cpu_cap_hold');
  const holdStay = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 19, allowedWorkers: 19, holding: true, busyPercent: 76, rampWorkers: 2 });
  check('holding stays while busy above resume threshold', holdStay.holding === true && holdStay.reason === 'cpu_cap_hold');
  const recover = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 12, allowedWorkers: 19, holding: true, busyPercent: 75, rampWorkers: 2 });
  check('hysteresis resume resets allowed to running workers', recover.holding === false && recover.allowedWorkers === 12 && recover.state === 'recovering' && recover.reason === 'cpu_cap_recovered');
  const recoverZero = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 0, allowedWorkers: 19, holding: true, busyPercent: 70, rampWorkers: 2 });
  check('resume with zero running starts from ramp step', recoverZero.holding === false && recoverZero.allowedWorkers === 2 && recoverZero.reason === 'cpu_cap_recovered');
  const band = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 19, allowedWorkers: 19, holding: false, busyPercent: 77, rampWorkers: 2 });
  check('busy in hysteresis band keeps allowed & steady', band.allowedWorkers === 19 && band.state === 'open' && band.reason === 'cpu_cap_steady');
  const toBase = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 23, allowedWorkers: 23, holding: false, busyPercent: 70, rampWorkers: 2 });
  check('ramp clamps to base target', toBase.allowedWorkers === 24 && toBase.reason === 'cpu_cap_ramp');
  const atBase = lib.stepCpuCap({ capPercent: 80, baseTarget: 24, runningWorkers: 24, allowedWorkers: 24, holding: false, busyPercent: 60, rampWorkers: 2 });
  check('at base target below threshold stays steady', atBase.allowedWorkers === 24 && atBase.state === 'open' && atBase.reason === 'cpu_cap_steady');
}

function testDashboardTextPolicy() {
  console.log('=== dashboard text separator policy ===');
  const policyFiles = ['test_dashboard.html', 'test_dashboard.css', 'test_dashboard.js'];
  const dot = String.fromCharCode(183);
  const pipe = String.fromCharCode(124);
  let dotFound = false;
  for (const name of policyFiles) {
    const text = fs.readFileSync(path.join(toolsDir, name), 'utf8');
    if (text.includes(dot)) dotFound = true;
  }
  check('dashboard files contain no middle-dot separator (U+00B7)', !dotFound);
  const html = fs.readFileSync(path.join(toolsDir, 'test_dashboard.html'), 'utf8');
  check('dashboard static HTML contains no pipe separator', !html.includes(pipe));
  const js = fs.readFileSync(path.join(toolsDir, 'test_dashboard.js'), 'utf8');
  check('dashboard JS has no spaced pipe separator in user text', !js.includes(' ' + pipe + ' '));
  check('dashboard JS sanitizes dynamic text (cleanText)', js.includes('function cleanText') && js.includes('String.fromCharCode(183)') && js.includes("split('|').join('，')"));
  check('dashboard exposes CPU cap slider & API hook', html.includes('id="cpuCapSlider"') && js.includes('/api/cpu-cap') && js.includes('function postCpuCap'));
}

function testCpuCapCliRejectsInvalid() {
  console.log('=== CPU cap CLI validation ===');
  const scheduler = path.join(toolsDir, 'test_scheduler.mjs');
  const result = spawnSync(process.execPath, [scheduler, '--cpu-cap', '49', '--no-ui', '--no-history', '--no-lock'], {
    cwd: gameDir,
    encoding: 'utf8',
    timeout: 15000,
  });
  const out = String((result.stderr || '') + (result.stdout || ''));
  check('invalid --cpu-cap exits nonzero with clear error', result.status !== 0 && out.includes('invalid --cpu-cap'));
}

function testSmokeIntegration() {
  console.log('=== CLI integration smoke (single suite, --no-ui) ===');
  const scheduler = path.join(toolsDir, 'test_scheduler.mjs');
  const result = spawnSync(process.execPath, [scheduler, '--filter', 'test_ai_behavior_metrics.gd', '--no-ui', '--no-history', '--no-lock'], {
    cwd: gameDir,
    encoding: 'utf8',
    timeout: 60000,
  });
  const out = String(result.stdout || '');
  check('scheduler CLI exit 0', result.status === 0);
  check('stdout contains SUITES=1 TOTAL=15 FAILSUITES=0', /SUITES=1 TOTAL=15 FAILSUITES=0/.test(out));
  check('stdout contains guards & smoke contract', out.includes('ARCH_GUARD=PASS') && out.includes('FRESH_GUARD=PASS') && out.includes('COMMIT_GUARD=PASS') && out.includes('SMOKE_EXIT=0'));
  check('stdout contains SLOWEST/SLOW_OVER_10s lines', out.includes('SLOWEST=') && out.includes('SLOW_OVER_10s='));
}


function testP254Helpers() {
  console.log('=== P2.5.4 alert & discovery helpers ===');
  check('fatal parse error detected', lib.detectFatalErrorLine('SCRIPT ERROR: Parse Error: boom') === 'parse_error');
  check('runtime script error not treated as fatal compile/load error', lib.detectFatalErrorLine('SCRIPT ERROR: Invalid call') === null);
  check('fatal load script detected', lib.detectFatalErrorLine('ERROR: Failed to load script "res://tests/x.gd"') === 'script_load');
  check('normal log line not fatal', lib.detectFatalErrorLine('OK   normal test line') === null);
  check('warn threshold with history', lib.computeWarnSeconds({ hardSeconds: 240, historySeconds: 110 }) === 151.5);
  check('warn threshold without history (60%)', lib.computeWarnSeconds({ hardSeconds: 45, historySeconds: 0 }) === 27);
  const alert = lib.makeAlert({ seq: 3, runId: 'r1', suite: 'x.gd', level: 'fatal', kind: 'fatal_error', title: 't', message: 'm', elapsedMs: 12.6, logTail: ['a', 'b'] });
  check('alert normalized fields', alert.seq === 3 && alert.level === 'fatal' && alert.elapsedMs === 13 && alert.logTail.length === 2 && alert.id === 'a3');
  check('alert level validation fallback', lib.makeAlert({ level: 'bogus' }).level === 'warning');
  const active = lib.normalizeActiveRun(JSON.stringify({ pid: 123, port: 8787, url: 'http://127.0.0.1:8787/', runId: 'r1', state: 'running', extra: 1 }));
  check('active run valid', active && active.pid === 123 && active.port === 8787 && active.state === 'running');
  check('active run rejects bad url', lib.normalizeActiveRun({ pid: 1, port: 1, url: 'http://example.com/', state: 'running' }) === null);
  check('attach requires pid & reachable', lib.shouldAttachToRun({ instance: active, pidAlive: true, reachable: true }) === true
    && lib.shouldAttachToRun({ instance: active, pidAlive: false, reachable: true }) === false
    && lib.shouldAttachToRun({ instance: active, pidAlive: true, reachable: false }) === false);
  const html = fs.readFileSync(path.join(toolsDir, 'test_dashboard.html'), 'utf8');
  const js = fs.readFileSync(path.join(toolsDir, 'test_dashboard.js'), 'utf8');
  const trayPath = path.join(toolsDir, 'test_scheduler_tray.ps1');
  const vbsPath = path.join(toolsDir, 'open_test_dashboard.vbs');
  const tray = fs.existsSync(trayPath) ? fs.readFileSync(trayPath, 'utf8') : '';
  const vbs = fs.existsSync(vbsPath) ? fs.readFileSync(vbsPath, 'utf8') : '';
  check('dashboard has alert banner & alerts list & notify button', html.includes('id="alertBanner"') && html.includes('id="alertsList"') && html.includes('id="notifyBtn"'));
  check('dashboard JS handles alert SSE & browser notification', js.includes("addEventListener('alert'") && js.includes('function handleLiveAlert') && js.includes('function notifyBrowser') && js.includes('function renderAlerts'));
  check('dashboard JS contains no static pipe separator', !js.includes(' ' + String.fromCharCode(124) + ' '));
  const dot = String.fromCharCode(183);
  check('tray/VBS files exist and contain no middle-dot separator', Boolean(tray) && Boolean(vbs) && !tray.includes(dot) && !vbs.includes(dot));
  check('tray script hides node process & supports tray notifications & shutdown', tray.includes('NotifyIcon') && tray.includes('WindowStyle Hidden') && tray.includes('ShowBalloonTip') && tray.includes('/api/shutdown') && tray.includes('/api/instance'));
  check('VBS launches PowerShell hidden without console', vbs.includes('powershell.exe') && vbs.includes('-WindowStyle Hidden') && vbs.includes('sh.Run cmd, 0, False'));
}

function testP254FatalIntegration() {
  console.log('=== P2.5.4 fatal error immediate abort & alert integration ===');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_p254_fatal_'));
  const fakeName = 'test__p254_fatal_fake.gd';
  const fakePath = path.join(gameDir, 'tests', fakeName);
  const scheduler = path.join(toolsDir, 'test_scheduler.mjs');
  try {
    const lines = ['extends SceneTree', 'func _initialize() -> void:', '	print("SCRIPT ERROR: Parse Error: p254 fake fatal")', '	# intentionally no quit'];
    fs.writeFileSync(fakePath, lines.join('\n') + '\n', 'utf8');
    const started = Date.now();
    const result = spawnSync(process.execPath, [scheduler, '--filter', fakeName, '--workers', '1', '--port', '0', '--data-dir', tmp, '--no-lock'], {
      cwd: gameDir,
      encoding: 'utf8',
      timeout: 30000,
    });
    const wall = (Date.now() - started) / 1000;
    const out = String(result.stdout || '') + String(result.stderr || '');
    check('scheduler exits nonzero for fatal test', result.status !== 0);
    check('fatal abort does not wait 45s watchdog (wall=' + lib.round1(wall) + 's)', wall < 20);
    check('stdout contains fatal alert line', out.includes('ALERT[fatal]') && out.includes('fatal_error'));
    const alertsFile = path.join(tmp, 'alerts.jsonl');
    let alerts = [];
    try {
      alerts = fs.readFileSync(alertsFile, 'utf8').split(/\r?\n/).filter(Boolean).map((line) => JSON.parse(line));
    } catch { alerts = []; }
    const fatal = alerts.find((a) => a.kind === 'fatal_error');
    check('alerts.jsonl records fatal alert', Boolean(fatal) && fatal.level === 'fatal' && fatal.suite === fakeName && fatal.elapsedMs < 5000);
    check('last_alert.json records latest alert', fs.existsSync(path.join(tmp, 'last_alert.json')));
    check('active_run.json cleaned after normal exit', !fs.existsSync(path.join(tmp, 'active_run.json')));
  } finally {
    try { if (fs.existsSync(fakePath)) fs.unlinkSync(fakePath); } catch { /* ignore */ }
    try { fs.rmSync(tmp, { recursive: true, force: true }); } catch { /* ignore */ }
  }
}

function httpJson(url, method = 'GET') {
  return new Promise((resolve, reject) => {
    const req = http.request(url, { method, timeout: 2000 }, (res) => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => { text += chunk; });
      res.on('end', () => {
        try { resolve({ status: res.statusCode, data: text ? JSON.parse(text) : null }); }
        catch (error) { reject(error); }
      });
    });
    req.on('timeout', () => { req.destroy(new Error('timeout')); });
    req.on('error', reject);
    if (method !== 'GET') req.write('{}');
    req.end();
  });
}

async function testP254KeepAliveDiscovery() {
  console.log('=== P2.5.4 keep-alive instance discovery & alert endpoints ===');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_p254_keep_'));
  const scheduler = path.join(toolsDir, 'test_scheduler.mjs');
  const child = spawn(process.execPath, [scheduler, '--filter', 'test_ai_behavior_metrics.gd', '--workers', '1', '--port', '0', '--keep-alive', '--no-lock', '--data-dir', tmp], {
    cwd: gameDir,
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let out = '';
  child.stdout.on('data', (chunk) => { out += String(chunk); });
  child.stderr.on('data', (chunk) => { out += String(chunk); });
  const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
  try {
    let active = null;
    let instance = null;
    for (let i = 0; i < 120; i += 1) {
      await sleep(250);
      const activePath = path.join(tmp, 'active_run.json');
      if (!fs.existsSync(activePath)) continue;
      try {
        const raw = fs.readFileSync(activePath, 'utf8');
        active = lib.normalizeActiveRun(raw);
        if (!active) continue;
        const res = await httpJson(active.url + 'api/instance');
        if (res.status === 200 && res.data && res.data.ok) { instance = res.data; break; }
      } catch { /* retry */ }
      if (child.exitCode !== null) break;
    }
    check('active_run.json discoverable while backend alive', Boolean(active));
    check('instance endpoint reports same pid/url', Boolean(instance) && instance.pid === child.pid && instance.url === (active && active.url));
    check('instance endpoint reports running/finished state', Boolean(instance) && ['running', 'finished'].includes(instance.state));
    if (instance) {
      let finished = false;
      for (let w = 0; w < 120; w += 1) {
        try {
          const instRes = await httpJson(instance.url + 'api/instance');
          if (instRes.status === 200 && instRes.data && instRes.data.state === 'finished') { finished = true; break; }
        } catch { /* retry */ }
        await sleep(250);
      }
      check('keep-alive backend stays alive after run finishes', finished);
      const stateRes = await httpJson(instance.url + 'api/state');
      check('state endpoint includes alerts array', stateRes.status === 200 && Array.isArray(stateRes.data && stateRes.data.alerts));
      const alertsRes = await httpJson(instance.url + 'api/alerts');
      check('alerts endpoint returns array', alertsRes.status === 200 && Array.isArray(alertsRes.data && alertsRes.data.alerts));
      const shutdown = await httpJson(instance.url + 'api/shutdown', 'POST');
      check('shutdown endpoint acknowledges', shutdown.status === 200 && shutdown.data && shutdown.data.ok === true);
    }
    const exitCode = await new Promise((resolve) => {
      if (child.exitCode !== null) { resolve(child.exitCode); return; }
      const timer = setTimeout(() => resolve('timeout'), 8000);
      child.once('exit', (code) => { clearTimeout(timer); resolve(code); });
    });
    check('keep-alive backend stops cleanly on shutdown (exit=' + String(exitCode) + ')', exitCode === 0);
    check('active_run.json removed after shutdown', !fs.existsSync(path.join(tmp, 'active_run.json')));
    check('keep-alive stdout contract still complete', out.includes('SUITES=1') && out.includes('FAILSUITES=0'));
  } finally {
    if (child.exitCode === null) { try { child.kill(); } catch { /* ignore */ } }
    await sleep(200);
    try { fs.rmSync(tmp, { recursive: true, force: true }); } catch { /* ignore */ }
  }
}

async function main() {
  console.log('=== P2.5 test scheduler self-tests ===');
  testDiscovery();
  testShardingAndPlan();
  testAdaptive();
  testParsing();
  testCpuCap();
  testDashboardTextPolicy();
  testCpuCapCliRejectsInvalid();
  testSmokeIntegration();
  testP254Helpers();
  testP254FatalIntegration();
  await testP254KeepAliveDiscovery();
  console.log('');
  console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
  process.exitCode = failures > 0 ? 1 : 0;
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
