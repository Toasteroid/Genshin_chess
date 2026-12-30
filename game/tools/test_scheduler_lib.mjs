import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';

export const WATCHDOG_DEFAULT_SECONDS = 45;

export function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

export function round1(value) {
  return Math.round(Number(value) * 10) / 10;
}

export function globToRegExp(glob) {
  let pattern = String(glob || 'test_*.gd');
  let out = '^';
  for (const ch of pattern) {
    if (ch === '*') out += '.*';
    else if (ch === '?') out += '.';
    else out += ch.replace(/[.+^$(){}|[\]\\]/g, '\\$&');
  }
  out += '$';
  return new RegExp(out);
}

export function discoverTestFiles(testsDir, filter = 'test_*.gd') {
  const re = globToRegExp(filter);
  return fs.readdirSync(testsDir, { withFileTypes: true })
    .filter((entry) => entry.isFile() && re.test(entry.name))
    .map((entry) => entry.name)
    .sort();
}

export function loadConfig(projectDir) {
  const configPath = path.join(projectDir, 'tools', 'test_scheduler_config.json');
  if (!fs.existsSync(configPath)) throw new Error('missing scheduler config: ' + configPath);
  const config = JSON.parse(fs.readFileSync(configPath, 'utf8'));
  if (!config || typeof config !== 'object') throw new Error('invalid scheduler config: ' + configPath);
  return config;
}

export function detectShardSupport(testFilePath, marker = 'GMAT_SHARD') {
  try {
    const text = fs.readFileSync(testFilePath, 'utf8');
    return text.includes(marker);
  } catch {
    return false;
  }
}

export function normalizeHistory(historyRuns = []) {
  const bySuite = {};
  for (const run of historyRuns) {
    if (!run || typeof run !== 'object') continue;
    const durations = run.suiteDurations && typeof run.suiteDurations === 'object'
      ? run.suiteDurations
      : {};
    for (const [suite, raw] of Object.entries(durations)) {
      const value = Number(raw);
      if (!Number.isFinite(value) || value <= 0) continue;
      if (!bySuite[suite]) bySuite[suite] = { samples: [], median: 0, mean: 0 };
      bySuite[suite].samples.push(value);
    }
  }
  for (const stats of Object.values(bySuite)) {
    const sorted = stats.samples.slice().sort((a, b) => a - b);
    const n = sorted.length;
    stats.median = n % 2 === 1 ? sorted[(n - 1) / 2] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2;
    stats.mean = sorted.reduce((a, b) => a + b, 0) / Math.max(1, n);
  }
  return bySuite;
}

export function estimateSuiteSeconds(suite, config, historyBySuite) {
  const hist = historyBySuite && historyBySuite[suite];
  if (hist && Number.isFinite(hist.median) && hist.median > 0) {
    return { seconds: hist.median, source: 'history' };
  }
  const fallback = config && config.fallback_seconds && Number.isFinite(Number(config.fallback_seconds[suite]))
    ? Number(config.fallback_seconds[suite])
    : null;
  if (fallback && fallback > 0) return { seconds: fallback, source: 'fallback' };
  return { seconds: Number(config && config.default_estimate_seconds) || 12, source: 'default' };
}

export function chooseShardCount({ suite, estimatedSeconds, shardable, config, historyBySuite }) {
  const sh = (config && config.sharding) || {};
  const target = Number(sh.target_seconds) > 0 ? Number(sh.target_seconds) : 10;
  const defaultMax = Math.max(1, Number(sh.default_max_shards) || 4);
  const known = sh.known_max_shards && Number(sh.known_max_shards[suite]);
  const maxShards = Math.max(1, Number.isFinite(known) && known > 0 ? known : defaultMax);
  const minEstimate = Number(sh.min_estimated_seconds) > 0 ? Number(sh.min_estimated_seconds) : 8;
  const estInfo = Number.isFinite(Number(estimatedSeconds))
    ? { seconds: Number(estimatedSeconds), source: 'provided' }
    : estimateSuiteSeconds(suite, config, historyBySuite);
  const estimate = estInfo.seconds;
  if (!shardable) {
    return { shards: 1, estimateSeconds: estimate, estimateSource: estInfo.source, maxShards, reason: 'not_shardable' };
  }
  if (estimate < minEstimate) {
    return { shards: 1, estimateSeconds: estimate, estimateSource: estInfo.source, maxShards, reason: 'below_min_seconds' };
  }
  const desired = Math.max(1, Math.min(maxShards, Math.ceil(estimate / Math.max(1, target))));
  if (desired <= 1) {
    return { shards: 1, estimateSeconds: estimate, estimateSource: estInfo.source, maxShards, reason: 'target_not_exceeded' };
  }
  return {
    shards: desired,
    estimateSeconds: estimate,
    estimateSource: estInfo.source,
    maxShards,
    reason: 'auto:' + estInfo.source + '_' + estimate + 's/target_' + target + 's/max_' + maxShards + '_shards=' + desired,
  };
}

export function buildPlan({ tests, testsDir, config, historyBySuite = {}, shardSupport = {}, detector = detectShardSupport }) {
  const slowFirst = Array.isArray(config.slow_first) ? config.slow_first : [];
  const slowRank = new Map(slowFirst.map((name, idx) => [name, idx]));
  const shardPlans = {};
  const tasks = [];
  for (const suite of tests) {
    const shardable = Object.prototype.hasOwnProperty.call(shardSupport, suite)
      ? Boolean(shardSupport[suite])
      : detector(path.join(testsDir, suite), (config.sharding && config.sharding.require_marker) || 'GMAT_SHARD');
    const est = estimateSuiteSeconds(suite, config, historyBySuite);
    const choice = chooseShardCount({
      suite,
      estimatedSeconds: est.seconds,
      shardable,
      config,
      historyBySuite,
    });
    choice.shardable = shardable;
    shardPlans[suite] = choice;
    const budget = Number((config.heavy_budgets && config.heavy_budgets[suite]) || config.watchdog_seconds || WATCHDOG_DEFAULT_SECONDS);
    for (let i = 0; i < choice.shards; i += 1) {
      const id = choice.shards > 1 ? suite + '#' + i : suite;
      tasks.push({
        id,
        suite,
        shardIndex: i,
        shardTotal: choice.shards,
        envShard: choice.shards > 1 ? i + '/' + choice.shards : null,
        estimateSeconds: choice.estimateSeconds / choice.shards,
        suiteEstimateSeconds: choice.estimateSeconds,
        estimateSource: choice.estimateSource,
        watchdogSeconds: budget,
      });
    }
  }
  tasks.sort((a, b) => {
    if (b.estimateSeconds !== a.estimateSeconds) return b.estimateSeconds - a.estimateSeconds;
    const ra = slowRank.has(a.suite) ? slowRank.get(a.suite) : Number.MAX_SAFE_INTEGER;
    const rb = slowRank.has(b.suite) ? slowRank.get(b.suite) : Number.MAX_SAFE_INTEGER;
    if (ra !== rb) return ra - rb;
    if (a.suite !== b.suite) return a.suite < b.suite ? -1 : 1;
    return a.shardIndex - b.shardIndex;
  });
  return { tasks, shardPlans };
}

export function sampleCpuTimes(cpus = os.cpus()) {
  let idle = 0;
  let total = 0;
  for (const cpu of cpus || []) {
    const t = cpu && cpu.times ? cpu.times : null;
    if (!t) continue;
    idle += Number(t.idle) || 0;
    total += (Number(t.user) || 0) + (Number(t.nice) || 0) + (Number(t.sys) || 0)
      + (Number(t.irq) || 0) + (Number(t.idle) || 0);
  }
  return { idle, total, timestamp: Date.now() };
}

export function cpuBusyPercent(prev, cur) {
  if (!prev || !cur) return 0;
  const deltaTotal = cur.total - prev.total;
  const deltaIdle = cur.idle - prev.idle;
  if (!(deltaTotal > 0)) return 0;
  return clamp(1 - deltaIdle / deltaTotal, 0, 1);
}

export function memoryUsedPercent(totalmem, freemem) {
  if (!(Number(totalmem) > 0)) return 0;
  return clamp(1 - Number(freemem) / Number(totalmem), 0, 1);
}

export function computeStartupCap({ cpuCount, busyPct, minWorkers, maxWorkers, reserveCores = 0.75, externalFactor = 0.8 }) {
  const externalBusyCores = Math.max(0, busyPct * cpuCount - reserveCores);
  const cap = Math.round(cpuCount - externalBusyCores * externalFactor);
  return clamp(cap, minWorkers, maxWorkers);
}

export function computeAdaptiveTarget({ currentTarget, busyPct, memUsedPct, queueRemaining, minWorkers, maxWorkers, config = {} }) {
  const workersCfg = (config && config.workers) || {};
  const high = Number(workersCfg.memory_high_water) > 0 ? Number(workersCfg.memory_high_water) : 0.88;
  const low = Number(workersCfg.memory_low_water) > 0 ? Number(workersCfg.memory_low_water) : 0.80;
  const idle = Number(workersCfg.cpu_idle_threshold) > 0 ? Number(workersCfg.cpu_idle_threshold) : 0.65;
  const saturated = Number(workersCfg.cpu_saturated_threshold) > 0 ? Number(workersCfg.cpu_saturated_threshold) : 0.95;
  let target = clamp(Math.round(Number(currentTarget) || minWorkers), minWorkers, maxWorkers);
  if (memUsedPct > high) {
    return { target: clamp(Math.floor(target / 2), minWorkers, maxWorkers), reason: 'memory_high' };
  }
  if (memUsedPct > low) {
    return { target: clamp(target - 1, minWorkers, maxWorkers), reason: 'memory_pressure' };
  }
  if (busyPct > saturated) {
    return { target, reason: 'cpu_saturated' };
  }
  if (busyPct < idle && queueRemaining > 0 && target < maxWorkers) {
    return { target: clamp(target + 1, minWorkers, maxWorkers), reason: 'cpu_underutilized' };
  }
  return { target, reason: 'steady' };
}

export function parseSuiteOutput(stdout, stderr) {
  const outText = String(stdout || '');
  const errText = String(stderr || '');
  const outLines = outText.split(/\r?\n/);
  const errLines = errText.split(/\r?\n/);
  let rawLine = '';
  for (const line of outLines) {
    if (/\d+\s+\D+\s+\d+/.test(line)) rawLine = line.trim();
  }
  let checks = 0;
  let fails = 0;
  let summaryOk = false;
  const match = rawLine ? /(\d+)\s+\D+\s+(\d+)/.exec(rawLine) : null;
  if (match) {
    checks = Number(match[1]);
    fails = Number(match[2]);
    summaryOk = fails === 0 && checks > 0;
  }
  const badLines = [];
  for (const line of outLines) {
    if (/\[FAIL\]|Parse Error|SCRIPT ERROR/.test(line)) badLines.push(line.trim());
  }
  for (const line of errLines) {
    if (/Parse Error|Failed to load script/.test(line)) badLines.push(line.trim());
  }
  return { checks, fails, summaryOk, rawLine, badLines };
}

export function aggregateShards(suite, shardResults = []) {
  let checks = 0;
  let fails = 0;
  let summaryOk = true;
  let detailLine = '';
  const badLines = [];
  let stuck = false;
  for (const result of shardResults) {
    const parsed = result.parsed || parseSuiteOutput(result.stdout, result.stderr);
    checks += parsed.checks;
    fails += parsed.fails;
    if (!parsed.summaryOk) summaryOk = false;
    if (parsed.rawLine) detailLine = parsed.rawLine;
    for (const line of parsed.badLines) badLines.push(line);
    if (result.stuck) stuck = true;
  }
  if (shardResults.length === 0) summaryOk = false;
  const messages = [];
  if (badLines.length > 0) messages.push(suite + ': ' + badLines.join(' | '));
  if (!summaryOk) {
    let detail = detailLine;
    if (checks <= 0) detail = 'NO ASSERTIONS RAN (parse error / not executed): ' + detail;
    messages.push(suite + ': NOT GREEN -> ' + detail);
  }
  return { checks, fails, summaryOk, detailLine, badLines, stuck, messages };
}

export const CPU_CAP_MIN = 50;
export const CPU_CAP_MAX = 100;
export const CPU_CAP_STEP = 5;
export const CPU_CAP_DEFAULT = 100;

export function normalizeCpuCapPercent(value, min = CPU_CAP_MIN, max = CPU_CAP_MAX) {
  if (value === null || value === undefined || value === '') return null;
  if (typeof value === 'boolean') return null;
  const text = String(value).trim();
  if (!/^\d+$/.test(text)) return null;
  const num = Number(text);
  if (!Number.isInteger(num) || num < min || num > max) return null;
  return num;
}

export function initialCapAllowed({ baseTarget, capPercent }) {
  const base = Math.max(1, Math.round(Number(baseTarget) || 1));
  const cap = Number(capPercent);
  if (!(cap < 100)) return base;
  const scaled = Math.round((base * Math.max(0, cap)) / 100);
  return clamp(scaled, 1, base);
}

export function stepCpuCap({
  capPercent,
  baseTarget,
  runningWorkers = 0,
  allowedWorkers,
  holding = false,
  busyPercent = 0,
  hysteresisPct = 5,
  rampWorkers = 2,
}) {
  const base = Math.max(1, Math.round(Number(baseTarget) || 1));
  const cap = Number(capPercent);
  if (!(cap < 100)) {
    return { enabled: false, holding: false, allowedWorkers: base, state: 'disabled', reason: '' };
  }
  const busy = clamp(Number(busyPercent) || 0, 0, 100);
  const resume = Math.max(0, cap - Math.max(0, Number(hysteresisPct) || 0));
  const step = Math.max(1, Math.round(Number(rampWorkers) || 1));
  let allowed = clamp(Math.round(Number.isFinite(Number(allowedWorkers)) ? Number(allowedWorkers) : base), 1, base);
  let hold = Boolean(holding);
  if (hold) {
    if (busy > resume) {
      return { enabled: true, holding: true, allowedWorkers: allowed, state: 'holding', reason: 'cpu_cap_hold', resumeThresholdPct: resume };
    }
    let nextAllowed;
    if (Number(runningWorkers) > 0) nextAllowed = clamp(Math.round(Number(runningWorkers)), 1, base);
    else nextAllowed = Math.min(base, Math.max(1, step));
    return { enabled: true, holding: false, allowedWorkers: nextAllowed, state: 'recovering', reason: 'cpu_cap_recovered', resumeThresholdPct: resume };
  }
  if (busy >= cap) {
    return { enabled: true, holding: true, allowedWorkers: allowed, state: 'holding', reason: 'cpu_cap_hold', resumeThresholdPct: resume };
  }
  if (busy <= resume) {
    if (allowed < base) {
      return { enabled: true, holding: false, allowedWorkers: Math.min(base, allowed + step), state: 'ramping', reason: 'cpu_cap_ramp', resumeThresholdPct: resume };
    }
    return { enabled: true, holding: false, allowedWorkers: allowed, state: 'open', reason: 'cpu_cap_steady', resumeThresholdPct: resume };
  }
  return { enabled: true, holding: false, allowedWorkers: allowed, state: 'open', reason: 'cpu_cap_steady', resumeThresholdPct: resume };
}

export function estimateEtaSeconds({ pending = [], running = [], targetWorkers = 1 }) {
  const remPending = pending.reduce((acc, task) => acc + (Number(task.estimateSeconds) || 0), 0);
  const now = Date.now();
  let remRunningSum = 0;
  let maxRunningRemaining = 0;
  for (const task of running) {
    const elapsed = task.startedAt ? (now - task.startedAt) / 1000 : 0;
    const remaining = Math.max(0.5, (Number(task.estimateSeconds) || 5) - elapsed);
    remRunningSum += remaining;
    maxRunningRemaining = Math.max(maxRunningRemaining, remaining);
  }
  const workers = Math.max(1, Number(targetWorkers) || 1);
  return Math.max(remPending > 0 || running.length > 0 ? 1 : 0, (remPending + remRunningSum) / workers);
}

export function formatSummaryLine({ suites, total, failSuites, wallSeconds }) {
  return 'SUITES=' + suites + ' TOTAL=' + total + ' FAILSUITES=' + failSuites + ' WALL=' + round1(wallSeconds) + 's';
}

export function formatSlowest(durations, maxItems = 5) {
  return Object.entries(durations || {})
    .sort((a, b) => (b[1] - a[1]) || (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0))
    .slice(0, maxItems)
    .map(([name, value]) => (name.replace(/#\d+$/, '').replace(/\.gd$/, '') + ':' + round1(value) + 's'))
    .join(',');
}

export function slowList(durations) {
  return Object.entries(durations || {})
    .filter(([, value]) => round1(value) >= 10)
    .sort((a, b) => (b[1] - a[1]) || (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0))
    .map(([name, value]) => ({ name, seconds: round1(value) }));
}

// ---------------------------------------------------------------- P2.5.4 异常即时警报 / 发现

export const DEFAULT_STALL_SILENCE_SECONDS = 12;

const FATAL_ERROR_PATTERNS = [
  { kind: 'parse_error', re: /\bParse Error:/ },
  { kind: 'compile_error', re: /\bCompile Error:/ },
  { kind: 'script_load', re: /Failed to load script\b/ },
  { kind: 'dependency_compile', re: /Failed to compile depended scripts\b/ },
  { kind: 'test_resource_load', re: /Failed loading resource:\s*res:\/\/tests\/[^\s]+\.gd\b/ },
];

export function detectFatalErrorLine(line) {
  const text = String(line === undefined || line === null ? '' : line);
  for (const item of FATAL_ERROR_PATTERNS) {
    if (item.re.test(text)) return item.kind;
  }
  return null;
}

export function computeWarnSeconds({ hardSeconds, historySeconds }) {
  const hard = Math.max(1, Number(hardSeconds) || WATCHDOG_DEFAULT_SECONDS);
  const raw = Number(historySeconds);
  const hist = Number.isFinite(raw) && raw > 0 ? raw : 0;
  if (hist > 0) {
    return round1(Math.min(hard * 0.85, Math.max(hard * 0.5, hist * 1.35 + 3)));
  }
  return round1(hard * 0.6);
}

export function makeAlert(input = {}) {
  const seq = Math.max(0, Math.floor(Number(input.seq) || 0));
  const level = ['warning', 'error', 'fatal'].includes(input.level) ? input.level : 'warning';
  const logTail = Array.isArray(input.logTail)
    ? input.logTail.slice(-12).map((line) => String(line).slice(0, 500))
    : [];
  return {
    seq,
    id: String(input.id || ('a' + seq)),
    time: Number(input.time) || Date.now(),
    runId: input.runId ? String(input.runId) : '',
    suite: input.suite ? String(input.suite) : '',
    shard: input.shard === undefined || input.shard === null ? '' : String(input.shard),
    level,
    kind: String(input.kind || 'alert'),
    title: String(input.title || ''),
    message: String(input.message || ''),
    detail: String(input.detail || ''),
    elapsedMs: Math.max(0, Math.round(Number(input.elapsedMs) || 0)),
    pid: input.pid === undefined || input.pid === null ? null : Number(input.pid),
    logTail,
  };
}

export function normalizeActiveRun(raw) {
  let data = raw;
  if (typeof raw === 'string') {
    try { data = JSON.parse(raw); } catch { return null; }
  }
  if (!data || typeof data !== 'object') return null;
  const pid = Number(data.pid);
  const port = Number(data.port);
  const url = String(data.url || '');
  if (!Number.isFinite(pid) || pid <= 0) return null;
  if (!Number.isFinite(port) || port <= 0) return null;
  if (!/^http:\/\/127\.0\.0\.1:\d+\/$/.test(url)) return null;
  const state = String(data.state || '');
  if (!['running', 'finished', 'idle'].includes(state)) return null;
  return {
    schema_version: 1,
    pid,
    runId: String(data.runId || ''),
    port,
    url,
    state,
    status: data.status ? String(data.status) : null,
    startedAt: Number(data.startedAt) || null,
    finishedAt: data.finishedAt ? Number(data.finishedAt) : null,
    updatedAt: Number(data.updatedAt) || null,
    alertsCount: Math.max(0, Number(data.alertsCount) || 0),
    summary: data.summary && typeof data.summary === 'object' ? data.summary : null,
  };
}

export function shouldAttachToRun({ instance, pidAlive, reachable }) {
  if (!instance) return false;
  if (!pidAlive) return false;
  if (!reachable) return false;
  return true;
}
