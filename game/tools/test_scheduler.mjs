#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { fileURLToPath } from 'node:url';
import { spawn, spawnSync } from 'node:child_process';
import * as lib from './test_scheduler_lib.mjs';
import { startDashboardServer } from './test_scheduler_server.mjs';

const __filename = fileURLToPath(import.meta.url);
const toolsDir = path.dirname(__filename);
const projectDir = path.resolve(toolsDir, '..');
const testsDir = path.join(projectDir, 'tests');
const VERSION = '1.0.0';

function killProcessTree(child) {
  if (!child) return;
  try {
    if (process.platform === 'win32' && child.pid) {
      const killer = spawn('taskkill', ['/PID', String(child.pid), '/T', '/F'], { windowsHide: true, stdio: 'ignore' });
      if (killer && killer.on) killer.on('error', () => { try { child.kill(); } catch { /* ignore */ } });
      return;
    }
    child.kill('SIGKILL');
  } catch {
    try { child.kill(); } catch { /* ignore */ }
  }
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function nowStamp() {
  return new Date().toISOString();
}

function openBrowser(url) {
  try {
    let command;
    let args;
    if (process.platform === 'win32') {
      command = 'cmd';
      args = ['/c', 'start', '', url];
    } else if (process.platform === 'darwin') {
      command = 'open';
      args = [url];
    } else {
      command = 'xdg-open';
      args = [url];
    }
    const child = spawn(command, args, { detached: true, stdio: 'ignore', windowsHide: true });
    child.on('error', () => {});
    child.unref();
    return true;
  } catch {
    return false;
  }
}

function parseArgs(argv) {
  const opts = {
    filter: 'test_*.gd',
    workers: 0,
    port: null,
    noUi: false,
    noHistory: false,
    dataDir: null,
    noLock: false,
    lockFile: null,
    lingerMs: 0,
    cpuCap: null,
    open: false,
    keepAlive: false,
    idle: false,
    help: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--help' || arg === '-h') opts.help = true;
    else if (arg === '--no-ui') opts.noUi = true;
    else if (arg === '--open') opts.open = true;
    else if (arg === '--keep-alive') opts.keepAlive = true;
    else if (arg === '--idle') opts.idle = true;
    else if (arg === '--no-history') opts.noHistory = true;
    else if (arg === '--no-lock') opts.noLock = true;
    else if (arg.startsWith('--filter=')) opts.filter = arg.slice('--filter='.length);
    else if (arg === '--filter') { i += 1; opts.filter = argv[i] || opts.filter; }
    else if (arg.startsWith('--workers=')) opts.workers = Number(arg.slice('--workers='.length)) || 0;
    else if (arg === '--workers') { i += 1; opts.workers = Number(argv[i]) || 0; }
    else if (arg.startsWith('--port=')) opts.port = Number(arg.slice('--port='.length));
    else if (arg === '--port') { i += 1; opts.port = Number(argv[i]); }
    else if (arg.startsWith('--data-dir=')) opts.dataDir = arg.slice('--data-dir='.length);
    else if (arg === '--data-dir') { i += 1; opts.dataDir = argv[i] || null; }
    else if (arg.startsWith('--lock-file=')) opts.lockFile = arg.slice('--lock-file='.length);
    else if (arg === '--lock-file') { i += 1; opts.lockFile = argv[i] || null; }
    else if (arg.startsWith('--linger-ms=')) opts.lingerMs = Math.max(0, Number(arg.slice('--linger-ms='.length)) || 0);
    else if (arg === '--linger-ms') { i += 1; opts.lingerMs = Math.max(0, Number(argv[i]) || 0); }
    else if (arg.startsWith('--cpu-cap=')) opts.cpuCap = arg.slice('--cpu-cap='.length);
    else if (arg === '--cpu-cap') { i += 1; opts.cpuCap = argv[i] === undefined ? '' : argv[i]; }
  }
  return opts;
}

function printHelp() {
  console.log('Genshin Chess test scheduler ' + VERSION);
  console.log('Usage: node tools/test_scheduler.mjs [options]');
  console.log('  --filter <glob>      test file glob (default test_*.gd)');
  console.log('  --workers <n>        fixed concurrency (0/omitted = auto by load)');
  console.log('  --port <n>           dashboard port (default 8787; 0 = ephemeral)');
  console.log('  --no-ui              disable built-in HTTP/SSE dashboard');
  console.log('  --open               open the dashboard URL in the default browser when UI is ready');
  console.log('  --cpu-cap <percent>  CPU usage cap 50..100 (100 = unlimited; overrides saved setting)');
  console.log('  --no-history         do not read/write local history or local settings');
  console.log('  --data-dir <dir>     history/settings data directory');
  console.log('  --no-lock            disable single-instance lock');
  console.log('  --lock-file <path>   override lock file path');
  console.log('  --linger-ms <n>      keep UI server alive after run for inspection');
  console.log('  --keep-alive         keep backend server alive after run (tray mode; requires UI)');
  console.log('  --idle               start only the dashboard and wait for manual start (requires UI)');
}

function pullGitInfo() {
  const info = { commit: null, branch: null, dirty: false };
  try {
    const commit = spawnSync('git', ['rev-parse', '--short', 'HEAD'], { cwd: projectDir, encoding: 'utf8' });
    if (commit.status === 0) info.commit = String(commit.stdout || '').trim();
    const branch = spawnSync('git', ['rev-parse', '--abbrev-ref', 'HEAD'], { cwd: projectDir, encoding: 'utf8' });
    if (branch.status === 0) info.branch = String(branch.stdout || '').trim();
    const dirty = spawnSync('git', ['status', '--porcelain'], { cwd: projectDir, encoding: 'utf8' });
    if (dirty.status === 0) info.dirty = String(dirty.stdout || '').trim().length > 0;
  } catch {
    // git optional
  }
  return info;
}

function acquireLock(opts) {
  if (opts.noLock) return { release() {}, path: null, conflict: false };
  const lockPath = opts.lockFile || path.join(os.tmpdir(), 'genshin_run_all.lock');
  try {
    if (fs.existsSync(lockPath)) {
      const first = fs.readFileSync(lockPath, 'utf8').split(/\r?\n/)[0].trim();
      const pid = Number(first);
      if (Number.isInteger(pid) && pid > 0) {
        let alive = false;
        try {
          process.kill(pid, 0);
          alive = true;
        } catch (error) {
          if (error && error.code === 'EPERM') alive = true;
        }
        if (alive && pid !== process.pid) return { lockPath, conflict: true, pid, release() {} };
      }
      try { fs.unlinkSync(lockPath); } catch { /* stale */ }
    }
    fs.writeFileSync(lockPath, String(process.pid), 'ascii');
  } catch (error) {
    return { lockPath, conflict: false, release() {}, error: String(error && error.message ? error.message : error) };
  }
  let released = false;
  const release = () => {
    if (released) return;
    released = true;
    try {
      if (fs.existsSync(lockPath)) {
        const first = fs.readFileSync(lockPath, 'utf8').split(/\r?\n/)[0].trim();
        if (Number(first) === process.pid) fs.unlinkSync(lockPath);
      }
    } catch {
      // ignore
    }
  };
  return { lockPath, conflict: false, release };
}

function defaultDataDir() {
  if (process.env.LOCALAPPDATA) return path.join(process.env.LOCALAPPDATA, 'GenshinChess', 'test_scheduler');
  return path.join(os.homedir(), '.genshin_chess_test_scheduler');
}

function makeRunId() {
  return String(Date.now()) + '-' + process.pid;
}

function createSettingsStore(opts) {
  const enabled = !opts.noHistory;
  const dataDir = opts.dataDir || defaultDataDir();
  const file = path.join(dataDir, 'settings.json');
  let cpuCapPercent = null;
  if (enabled) {
    try {
      if (fs.existsSync(file)) {
        const raw = JSON.parse(fs.readFileSync(file, 'utf8'));
        const value = lib.normalizeCpuCapPercent(raw && raw.cpu_cap_percent);
        if (value !== null) cpuCapPercent = value;
      }
    } catch {
      cpuCapPercent = null;
    }
  }
  return {
    enabled,
    file,
    getCpuCapPercent() { return cpuCapPercent; },
    setCpuCapPercent(percent) {
      const value = lib.normalizeCpuCapPercent(percent);
      if (value === null) return false;
      cpuCapPercent = value;
      if (!enabled) return true;
      try {
        fs.mkdirSync(dataDir, { recursive: true });
        fs.writeFileSync(file, JSON.stringify({ schema_version: 1, cpu_cap_percent: value, updated_at: nowStamp() }, null, 2) + '\n');
        return true;
      } catch {
        return false;
      }
    },
  };
}

function createHistoryStore(opts, config) {
  const enabled = !opts.noHistory;
  const dataDir = opts.dataDir || defaultDataDir();
  const runsDir = path.join(dataDir, 'runs');
  const maxRuns = Math.max(1, Number((config.history && config.history.max_runs) || 40));
  let summaries = [];
  const byId = new Map();
  const bySuite = {};
  function summarizeRun(run) {
    return {
      runId: run.runId,
      startedAt: run.startedAt || null,
      finishedAt: run.finishedAt || null,
      status: run.status || 'unknown',
      wallSeconds: run.wallSeconds || 0,
      totalSeconds: run.totalSeconds || 0,
      summary: run.summary || null,
      slowest: run.slowest || '',
      slowOver10: run.slowOver10 || [],
      failures: run.failures || [],
      failureCount: Array.isArray(run.failures) ? run.failures.length : 0,
      git: run.git || {},
      command: run.command || {},
      cpuCap: run.cpuCap || null,
      suiteDurations: run.suiteDurations || {},
    };
  }
  // 每次刷新都从 runs 目录重读：其它调度器进程新写入的历史记录无需重启即可被旧看板看到。
  function refreshSummaries() {
    let next = [];
    const nextById = new Map();
    if (enabled) {
      try {
        if (fs.existsSync(runsDir)) {
          const files = fs.readdirSync(runsDir).filter((name) => name.endsWith('.json')).sort();
          for (const file of files) {
            try {
              const run = JSON.parse(fs.readFileSync(path.join(runsDir, file), 'utf8'));
              if (run && run.runId) {
                next.push(summarizeRun(run));
                nextById.set(run.runId, run);
              }
            } catch {
              // ignore corrupt history entries
            }
          }
          next.sort((a, b) => (b.startedAt || 0) - (a.startedAt || 0));
          next = next.slice(0, maxRuns);
        }
      } catch {
        next = [];
      }
    }
    summaries = next;
    byId.clear();
    for (const [id, run] of nextById.entries()) byId.set(id, run);
    const normalized = lib.normalizeHistory(summaries);
    for (const key of Object.keys(bySuite)) delete bySuite[key];
    Object.assign(bySuite, normalized);
  }
  refreshSummaries();
  function list() {
    if (enabled) refreshSummaries();
    return summaries.slice();
  }
  function get(runId) {
    if (!enabled) return null;
    try {
      const file = path.join(runsDir, runId + '.json');
      if (fs.existsSync(file)) {
        const run = JSON.parse(fs.readFileSync(file, 'utf8'));
        byId.set(runId, run);
        return run;
      }
    } catch {
      // fall through to cached lookup
    }
    if (byId.has(runId)) return byId.get(runId);
    return null;
  }
  function save(runState, suiteDurations, failureLogs) {
    if (!enabled) return;
    try {
      fs.mkdirSync(runsDir, { recursive: true });
      const record = Object.assign({}, runState, { suiteDurations, failureLogs });
      const file = path.join(runsDir, runState.runId + '.json');
      fs.writeFileSync(file, JSON.stringify(record));
      const allFiles = fs.readdirSync(runsDir).filter((name) => name.endsWith('.json')).sort();
      const extra = allFiles.length - maxRuns;
      for (let i = 0; i < extra; i += 1) {
        try { fs.unlinkSync(path.join(runsDir, allFiles[i])); } catch { /* ignore */ }
      }
      refreshSummaries();
    } catch {
      // history is best effort; never fail the test gate because of history IO
    }
  }
  return { enabled, dataDir, runsDir, list, get, save, bySuite };
}

function runCapture(command, args, options = {}) {
  return new Promise((resolve) => {
    let stdout = '';
    let stderr = '';
    let child;
    try {
      child = spawn(command, args, {
        cwd: options.cwd || projectDir,
        env: options.env || process.env,
        windowsHide: true,
        stdio: ['ignore', 'pipe', 'pipe'],
      });
    } catch (error) {
      resolve({ exit: 1, stdout: '', stderr: String(error && error.message ? error.message : error) });
      return;
    }
    if (child.stdout) child.stdout.setEncoding('utf8');
    if (child.stderr) child.stderr.setEncoding('utf8');
    if (child.stdout) child.stdout.on('data', (chunk) => { stdout += chunk; });
    if (child.stderr) child.stderr.on('data', (chunk) => { stderr += chunk; });
    child.on('error', (error) => resolve({ exit: 1, stdout, stderr: stderr + String(error && error.message ? error.message : error) }));
    child.on('close', (code, signal) => resolve({ exit: code === null ? 1 : code, stdout, stderr, signal }));
  });
}

function lastNonEmptyLine(text) {
  const lines = String(text || '').split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  return lines.length ? lines[lines.length - 1] : '';
}

function guardSummary(stdout, stderr) {
  const outLines = String(stdout || '').split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  for (let i = outLines.length - 1; i >= 0; i -= 1) {
    if (/检查\s*\d+\s*项/.test(outLines[i])) return outLines[i];
  }
  if (outLines.length) return outLines[outLines.length - 1];
  return lastNonEmptyLine(stderr);
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    printHelp();
    return 0;
  }
  const config = lib.loadConfig(projectDir);
  const capCfg = config.cpu_cap || {};
  const capMin = Math.max(1, Number(capCfg.min_percent) || lib.CPU_CAP_MIN);
  const capMax = Math.max(capMin, Number(capCfg.max_percent) || lib.CPU_CAP_MAX);
  if (opts.cpuCap !== null && opts.cpuCap !== undefined) {
    const normalized = lib.normalizeCpuCapPercent(opts.cpuCap, capMin, capMax);
    if (normalized === null) {
      console.error('[scheduler] invalid --cpu-cap: ' + opts.cpuCap + ' (expected integer ' + capMin + '..' + capMax + ')');
      return 2;
    }
    opts.cpuCap = normalized;
  }
  if (opts.idle && opts.noUi) {
    console.error('[scheduler] --idle requires the dashboard UI (cannot combine with --no-ui)');
    return 2;
  }
  const godotPath = process.env.GMAT_GODOT || config.godot;
  const tests = lib.discoverTestFiles(testsDir, opts.filter);
  let lock = opts.idle ? { release() {}, path: null, conflict: false, error: null } : acquireLock(opts);
  if (!opts.idle && lock.conflict) {
    console.log('ALREADY_RUNNING pid=' + lock.pid + '（不并发跑全量；等它结束或先结束它）');
    return 2;
  }
  if (!opts.idle && lock.error) {
    console.error('[scheduler] lock error: ' + lock.error);
    return 1;
  }

  const historyStore = createHistoryStore(opts, config);
  const settingsStore = createSettingsStore(opts);
  const plan = lib.buildPlan({
    tests,
    testsDir,
    config,
    historyBySuite: historyStore.bySuite,
  });
  const gitInfo = pullGitInfo();
  const runId = makeRunId();
  let startedAt = Date.now();
  const cpus = os.cpus();
  const cpuCount = Math.max(1, cpus.length);
  const wcfg = config.workers || {};
  const minWorkers = Math.max(1, Number(wcfg.min) || 4);
  const fixedWorkers = opts.workers && opts.workers > 0 ? Math.floor(opts.workers) : 0;
  const autoMax = Math.max(minWorkers, Math.min(Number(wcfg.max) || 24, Math.max(cpuCount, minWorkers)));
  const maxWorkers = fixedWorkers > 0 ? Math.max(minWorkers, fixedWorkers) : autoMax;
  const startupSampleMs = Math.max(0, Number(wcfg.startup_sample_ms) || 500);
  const sampleIntervalMs = Math.max(250, Number(wcfg.sample_interval_ms) || 1000);
  const sampleLimit = Math.max(5, Number(wcfg.sample_history_limit) || 60);
  const maxFailureLogBytes = Math.max(4096, Number(config.history && config.history.max_failure_log_bytes) || 200000);
  const totalMem = os.totalmem();

  let targetWorkers = fixedWorkers > 0 ? fixedWorkers : Math.min(minWorkers, maxWorkers);
  let currentReason = fixedWorkers > 0 ? 'fixed' : 'startup';
  let startupBusy = 0.0;
  let prevCpu = lib.sampleCpuTimes();
  if (fixedWorkers <= 0) {
    await sleep(startupSampleMs);
    const sample = lib.sampleCpuTimes();
    startupBusy = lib.cpuBusyPercent(prevCpu, sample);
    prevCpu = sample;
    targetWorkers = lib.computeStartupCap({
      cpuCount,
      busyPct: startupBusy,
      minWorkers,
      maxWorkers,
      reserveCores: Number(wcfg.external_reserve_cores) || 0.75,
      externalFactor: Number(wcfg.startup_external_factor) || 0.8,
    });
    currentReason = 'startup_load';
  }
  const capDefault = lib.normalizeCpuCapPercent(capCfg.default_percent, capMin, capMax);
  const capHysteresis = Math.max(0, Number(capCfg.hysteresis_pct) || 5);
  const capRampWorkers = Math.max(1, Number(capCfg.ramp_workers) || 2);
  let capPercent = 100;
  let capSource = 'default';
  if (opts.cpuCap !== null && opts.cpuCap !== undefined) {
    capPercent = opts.cpuCap;
    capSource = 'cli';
  } else {
    const persistedCap = lib.normalizeCpuCapPercent(settingsStore.getCpuCapPercent(), capMin, capMax);
    if (persistedCap !== null) {
      capPercent = persistedCap;
      capSource = 'persisted';
    } else {
      capPercent = capDefault === null ? lib.CPU_CAP_DEFAULT : capDefault;
      capSource = 'default';
    }
  }
  let cpuCapHolding = false;
  let cpuCapAllowed = lib.initialCapAllowed({ baseTarget: targetWorkers, capPercent });
  let cpuCapState = capPercent < 100 ? 'open' : 'disabled';
  let cpuCapReason = '';
  function capEnabled() { return capPercent < 100; }

  const shardPlans = {};
  for (const [suite, choice] of Object.entries(plan.shardPlans)) {
    shardPlans[suite] = {
      shards: choice.shards,
      shardable: Boolean(choice.shardable),
      reason: choice.reason,
      estimateSeconds: lib.round1(choice.estimateSeconds),
      estimateSource: choice.estimateSource,
      maxShards: choice.maxShards,
    };
  }
  const phases = [
    { id: 'tests', label: '测试套件', status: opts.idle ? 'pending' : 'running' },
    { id: 'arch', label: 'ARCH_GUARD', status: 'pending' },
    { id: 'fresh', label: 'FRESH_GUARD', status: 'pending' },
    { id: 'commit', label: 'COMMIT_GUARD', status: 'pending' },
    { id: 'smoke', label: 'SMOKE', status: 'pending' },
  ];
  const state = {
    schema_version: 1,
    schedulerVersion: VERSION,
    runId,
    startedAt: opts.idle ? null : startedAt,
    finishedAt: null,
    status: opts.idle ? 'idle' : 'running',
    projectDir,
    git: gitInfo,
    command: {
      filter: opts.filter,
      workers: fixedWorkers > 0 ? fixedWorkers : 'auto',
      cpuCap: capPercent,
      shards: shardPlans,
    },
    wallSeconds: 0,
    totalSeconds: 0,
    etaSeconds: null,
    progress: {
      doneSuites: 0,
      totalSuites: tests.length,
      doneTasks: 0,
      totalTasks: plan.tasks.length,
    },
    concurrency: {
      target: capEnabled() ? Math.min(targetWorkers, cpuCapAllowed) : targetWorkers,
      active: 0,
      min: minWorkers,
      max: maxWorkers,
      mode: fixedWorkers > 0 ? 'fixed' : 'auto',
      reason: capEnabled() ? 'cpu_cap_steady' : currentReason,
      baseTarget: targetWorkers,
      baseReason: currentReason,
    },
    cpuCap: {
      percent: capPercent,
      enabled: capEnabled(),
      source: capSource,
      minPercent: capMin,
      maxPercent: capMax,
      step: lib.CPU_CAP_STEP,
      hysteresisPct: capHysteresis,
      rampWorkers: capRampWorkers,
      holding: cpuCapHolding,
      allowedWorkers: capEnabled() ? Math.min(cpuCapAllowed, targetWorkers) : targetWorkers,
      state: capEnabled() ? 'open' : 'disabled',
      resumeThresholdPct: capEnabled() ? Math.max(0, capPercent - capHysteresis) : null,
      baseTarget: targetWorkers,
      baseReason: currentReason,
    },
    load: {
      cpuCount,
      busyPct: Number((startupBusy * 100).toFixed(1)),
      memUsedPct: Number((lib.memoryUsedPercent(totalMem, os.freemem()) * 100).toFixed(1)),
      memFreeGb: Math.round((os.freemem() / 1073741824) * 10) / 10,
      startupBusyPct: Number((startupBusy * 100).toFixed(1)),
      samples: [],
    },
    phases,
    guards: {
      arch: { status: 'pending', exit: null, summary: '' },
      fresh: { status: 'pending', exit: null, summary: '' },
      commit: { status: 'pending', exit: null, summary: '' },
      smoke: { status: 'pending', exit: null, summary: '' },
    },
    shardPlans,
    tasks: [],
    suites: [],
    failures: [],
    alerts: [],
    summary: null,
    slowest: '',
    slowOver10: [],
    dataDir: historyStore.enabled ? historyStore.dataDir : null,
  };
  const taskStateById = new Map();
  const taskMetaById = new Map();
  for (const meta of plan.tasks) {
    taskMetaById.set(meta.id, meta);
    const ts = {
      id: meta.id,
      suite: meta.suite,
      shardIndex: meta.shardIndex,
      shardTotal: meta.shardTotal,
      status: 'pending',
      startedAt: null,
      finishedAt: null,
      durationSeconds: 0,
      estimateSeconds: lib.round1(meta.estimateSeconds),
      checks: 0,
      fails: 0,
      summaryOk: null,
      stuck: false,
      badLines: 0,
      exitCode: null,
      lastLogLine: '',
      watchdogSeconds: meta.watchdogSeconds,
    };
    taskStateById.set(meta.id, ts);
    state.tasks.push(ts);
  }
  const taskIdsBySuite = new Map();
  for (const meta of plan.tasks) {
    if (!taskIdsBySuite.has(meta.suite)) taskIdsBySuite.set(meta.suite, []);
    taskIdsBySuite.get(meta.suite).push(meta);
  }
  const suiteStateBySuite = new Map();
  for (const suite of tests) {
    const choice = plan.shardPlans[suite];
    const ss = {
      suite,
      status: 'waiting',
      checks: 0,
      fails: 0,
      durationSeconds: 0,
      shards: choice.shards,
      shardable: Boolean(choice.shardable),
      shardReason: choice.reason,
      estimateSeconds: lib.round1(choice.estimateSeconds),
      failedReasons: [],
      slow: false,
    };
    suiteStateBySuite.set(suite, ss);
    state.suites.push(ss);
  }
  const taskResults = new Map();
  const taskLogs = new Map();
  const taskChildProcesses = new Set();
  const stateRef = { state };
  let dashboard = null;
  const runtimeDataDir = historyStore.enabled ? historyStore.dataDir : null;
  const activeRunPath = runtimeDataDir ? path.join(runtimeDataDir, 'active_run.json') : null;
  const idleRunPath = runtimeDataDir ? path.join(runtimeDataDir, 'idle_run.json') : null;
  const alertsLogPath = runtimeDataDir ? path.join(runtimeDataDir, 'alerts.jsonl') : null;
  const lastAlertPath = runtimeDataDir ? path.join(runtimeDataDir, 'last_alert.json') : null;
  const alerts = [];
  let alertSeq = 0;
  let shuttingDown = false;
  let respawning = false;
  let idleStartResolve = null;
  let activeCount = 0;
  const stallSilenceSeconds = Math.max(1, Number(config.stall_silence_seconds) || lib.DEFAULT_STALL_SILENCE_SECONDS);

  function writeActiveRun(runStateName) {
    if (shuttingDown || respawning) return;
    if (!runtimeDataDir || !dashboard) return;
    try {
      fs.mkdirSync(runtimeDataDir, { recursive: true });
      const finished = runStateName !== 'running';
      const payload = {
        schema_version: 1,
        pid: process.pid,
        runId,
        port: dashboard.port,
        url: dashboard.url,
        state: runStateName,
        status: state.status || null,
        startedAt,
        finishedAt: finished ? (state.finishedAt || Date.now()) : null,
        updatedAt: Date.now(),
        alertsCount: alerts.length,
        progress: {
          doneSuites: state.progress.doneSuites,
          totalSuites: state.progress.totalSuites,
          doneTasks: state.progress.doneTasks,
          totalTasks: state.progress.totalTasks,
        },
        wallSeconds: state.wallSeconds || 0,
        etaSeconds: state.etaSeconds === null || state.etaSeconds === undefined ? null : state.etaSeconds,
        summary: state.summary || null,
      };
      fs.writeFileSync(activeRunPath, JSON.stringify(payload));
    } catch { /* discovery is best-effort */ }
  }

  function removeActiveRun() {
    if (!activeRunPath) return;
    try {
      if (fs.existsSync(activeRunPath)) {
        const raw = JSON.parse(fs.readFileSync(activeRunPath, 'utf8'));
        if (Number(raw && raw.pid) === process.pid) fs.unlinkSync(activeRunPath);
      }
    } catch { /* ignore */ }
  }

  function writeIdleRun() {
    if (!idleRunPath || !dashboard) return;
    if (shuttingDown || respawning) return;
    try {
      fs.mkdirSync(runtimeDataDir, { recursive: true });
      const payload = {
        schema_version: 1,
        pid: process.pid,
        runId,
        port: dashboard.port,
        url: dashboard.url,
        state: 'idle',
        startedAt: Date.now(),
      };
      fs.writeFileSync(idleRunPath, JSON.stringify(payload));
    } catch { /* discovery is best-effort */ }
  }

  function removeIdleRun() {
    if (!idleRunPath) return;
    try {
      if (fs.existsSync(idleRunPath)) {
        const raw = JSON.parse(fs.readFileSync(idleRunPath, 'utf8'));
        if (Number(raw && raw.pid) === process.pid) fs.unlinkSync(idleRunPath);
      }
    } catch { /* ignore */ }
  }

  function emitAlert(input) {
    alertSeq += 1;
    const alert = lib.makeAlert(Object.assign({
      seq: alertSeq,
      id: 'a' + alertSeq,
      time: Date.now(),
      runId,
    }, input || {}));
    alerts.push(alert);
    if (alerts.length > 200) alerts.shift();
    state.alerts = alerts.slice();
    if (alertsLogPath) {
      try {
        fs.mkdirSync(runtimeDataDir, { recursive: true });
        fs.appendFileSync(alertsLogPath, JSON.stringify(alert) + '\n');
        if (lastAlertPath) fs.writeFileSync(lastAlertPath, JSON.stringify(alert));
      } catch { /* alert persistence is best-effort */ }
    }
    console.log('ALERT[' + alert.level + '] ' + alert.kind + ' ' + alert.suite + ' ' + alert.message);
    if (dashboard) {
      try { dashboard.broadcastAlert(alert); } catch { /* ignore */ }
    }
    return alert;
  }
  const historyListForServer = () => historyStore.list();
  const historyRunForServer = (id) => historyStore.get(id);
  const logsForServer = (runIdArg, taskId) => {
    if (!taskId) return null;
    if (runIdArg === 'current' || runIdArg === runId || !runIdArg) {
      const lines = taskLogs.get(taskId);
      if (lines) return { lines: lines.slice(), text: lines.join('\n') };
      if (taskResults.has(taskId)) {
        const result = taskResults.get(taskId);
        const text = result.stdout + (result.stderr ? '\n[stderr]\n' + result.stderr : '');
        return { lines: text.split(/\r?\n/), text };
      }
      return null;
    }
    const run = historyStore.get(runIdArg);
    if (!run) return null;
    const failureLogs = run.failureLogs || {};
    if (Object.prototype.hasOwnProperty.call(failureLogs, taskId)) return { text: String(failureLogs[taskId] || '') };
    const task = Array.isArray(run.tasks) ? run.tasks.find((item) => item.id === taskId) : null;
    if (!task) return null;
    return { text: '', note: 'no retained log for this task in history' };
  };

  function applyCpuCapChange(percent, source = 'dashboard', persist = true) {
    const normalized = lib.normalizeCpuCapPercent(percent, capMin, capMax);
    if (normalized === null) {
      return { ok: false, error: 'CPU cap must be an integer between ' + capMin + ' and ' + capMax };
    }
    const wasEnabled = capEnabled();
    const previous = capPercent;
    capPercent = normalized;
    if (source) capSource = source;
    if (!capEnabled()) {
      cpuCapHolding = false;
      cpuCapAllowed = targetWorkers;
      cpuCapState = 'disabled';
      cpuCapReason = '';
    } else {
      const latest = state.load.samples.length ? state.load.samples[state.load.samples.length - 1] : null;
      const latestBusy = latest && Number.isFinite(Number(latest.busyPct)) ? Number(latest.busyPct) : (Number(state.load.busyPct) || 0);
      const resume = Math.max(0, capPercent - capHysteresis);
      cpuCapAllowed = Math.max(1, Math.min(targetWorkers, cpuCapAllowed));
      if (!wasEnabled) {
        cpuCapAllowed = lib.initialCapAllowed({ baseTarget: targetWorkers, capPercent });
        cpuCapHolding = latestBusy >= capPercent;
        cpuCapState = cpuCapHolding ? 'holding' : 'open';
        cpuCapReason = cpuCapHolding ? 'cpu_cap_hold' : 'cpu_cap_steady';
      } else if (latestBusy >= capPercent) {
        cpuCapHolding = true;
        cpuCapState = 'holding';
        cpuCapReason = 'cpu_cap_hold';
      } else if (cpuCapHolding) {
        if (latestBusy <= resume) {
          cpuCapHolding = false;
          cpuCapState = 'recovering';
          cpuCapReason = 'cpu_cap_recovered';
          cpuCapAllowed = Math.max(1, Math.min(targetWorkers, activeCount > 0 ? activeCount : capRampWorkers));
        } else {
          cpuCapState = 'holding';
          cpuCapReason = 'cpu_cap_hold';
        }
      } else {
        cpuCapState = 'open';
        cpuCapReason = 'cpu_cap_steady';
      }
    }
    let persisted = false;
    if (persist) persisted = settingsStore.setCpuCapPercent(capPercent);
    publish(true);
    pump();
    return { ok: true, previousPercent: previous, persisted, cpuCap: state.cpuCap };
  }

  if (opts.open && opts.noUi) console.log('[scheduler] WARN --open ignored because --no-ui is set');
  if (!opts.noUi) {
    try {
      dashboard = await startDashboardServer({
        projectDir,
        toolsDir,
        config,
        port: opts.port,
        stateRef,
        dataDir: runtimeDataDir,
        onHistoryList: historyListForServer,
        onHistoryRun: historyRunForServer,
        onLogs: logsForServer,
        onCpuCapChange: (percent) => applyCpuCapChange(percent, 'dashboard', true),
        onStart: () => handleStartRequest(),
        onShutdown: () => { handleShutdown(0); },
      });
      console.log('[scheduler] dashboard: ' + dashboard.url);
      if (opts.idle) {
        state.status = 'idle';
        state.startedAt = null;
        phases[0].status = 'pending';
        writeIdleRun();
        publish(true);
        console.log('[scheduler] idle: waiting for manual start');
      } else {
        writeActiveRun('running');
      }
      if (opts.open) {
        const opened = openBrowser(dashboard.url);
        if (!opened) console.log('[scheduler] WARN could not open default browser; open ' + dashboard.url + ' manually');
      }
    } catch (error) {
      console.log('[scheduler] WARN dashboard disabled: ' + String(error && error.message ? error.message : error));
      dashboard = null;
    }
  }

  function handleShutdown(code = 0) {
    if (shuttingDown) return;
    shuttingDown = true;
    for (const child of taskChildProcesses) {
      killProcessTree(child);
    }
    removeActiveRun();
    removeIdleRun();
    setTimeout(async () => {
      try { if (dashboard) await dashboard.close(); } catch { /* ignore */ }
      lock.release();
      process.exit(code);
    }, 80);
  }

  function readLiveActiveRun() {
    if (!activeRunPath) return null;
    try {
      if (!fs.existsSync(activeRunPath)) return null;
      const info = JSON.parse(fs.readFileSync(activeRunPath, 'utf8'));
      if (!info || !info.pid || !info.url) return null;
      const pid = Number(info.pid);
      if (!Number.isInteger(pid) || pid <= 0 || pid === process.pid) return null;
      try { process.kill(pid, 0); } catch { return null; }
      return info;
    } catch {
      return null;
    }
  }

  function buildRestartArgs(port) {
    const src = process.argv.slice(2);
    const out = [];
    for (let i = 0; i < src.length; i += 1) {
      const arg = src[i];
      if (arg === '--idle' || arg === '--open' || arg === '--keep-alive') continue;
      if (arg === '--port') { i += 1; continue; }
      if (arg.startsWith('--port=')) continue;
      out.push(arg);
    }
    out.push('--port', String(port), '--keep-alive');
    return out;
  }

  async function handleStartRequest() {
    if (shuttingDown || respawning) return { ok: false, error: '调度器正在退出' };
    if (state.status === 'running') return { ok: true, running: true, alreadyRunning: true };
    if (state.status === 'idle') {
      const existing = readLiveActiveRun();
      if (existing) return { ok: true, attached: true, redirectUrl: existing.url };
      const got = acquireLock(opts);
      if (got.conflict) {
        const live = readLiveActiveRun();
        if (live) return { ok: true, attached: true, redirectUrl: live.url };
        return { ok: false, error: '已有测试正在运行（pid ' + got.pid + '）' };
      }
      if (got.error) return { ok: false, error: '无法获取单实例锁：' + got.error };
      lock = got;
      startedAt = Date.now();
      state.startedAt = startedAt;
      state.status = 'running';
      phases[0].status = 'running';
      removeIdleRun();
      writeActiveRun('running');
      publish(true);
      if (idleStartResolve) {
        const resolve = idleStartResolve;
        idleStartResolve = null;
        resolve();
      }
      return { ok: true, started: true, url: dashboard ? dashboard.url : null };
    }
    if (state.status === 'passed' || state.status === 'failed' || state.status === 'error') {
      if (!dashboard) return { ok: false, error: '重跑需要 Dashboard 服务' };
      respawning = true;
      removeIdleRun();
      const url = dashboard.url;
      const port = dashboard.port;
      const args = buildRestartArgs(port);
      const schedulerPath = process.argv[1];
      const cwd = process.cwd();
      setTimeout(async () => {
        try { await dashboard.close(); } catch { /* ignore */ }
        try { lock.release(); } catch { /* ignore */ }
        try {
          const child = spawn(process.execPath, [schedulerPath].concat(args), { cwd, detached: true, stdio: 'ignore', windowsHide: true });
          child.on('error', () => {});
          child.unref();
        } catch (error) {
          console.error('[scheduler] restart failed: ' + String(error && error.message ? error.message : error));
        }
        process.exit(0);
      }, 50);
      return { ok: true, restarting: true, url };
    }
    return { ok: false, error: '当前状态不支持开始测试：' + String(state.status) };
  }
  const handleSignal = () => { handleShutdown(130); };
  process.once('SIGINT', handleSignal);
  process.once('SIGTERM', handleSignal);

  function effectiveTarget() {
    if (!capEnabled()) return targetWorkers;
    return Math.max(0, Math.min(targetWorkers, cpuCapAllowed));
  }

  function activeReason() {
    if (capEnabled()) return cpuCapHolding ? 'cpu_cap_hold' : (cpuCapReason || 'cpu_cap_steady');
    return currentReason;
  }

  function syncConcurrency() {
    state.concurrency.active = activeCount;
    state.concurrency.target = effectiveTarget();
    state.concurrency.reason = activeReason();
    state.concurrency.baseTarget = targetWorkers;
    state.concurrency.baseReason = currentReason;
    state.cpuCap = {
      percent: capPercent,
      enabled: capEnabled(),
      source: capSource,
      minPercent: capMin,
      maxPercent: capMax,
      step: lib.CPU_CAP_STEP,
      hysteresisPct: capHysteresis,
      rampWorkers: capRampWorkers,
      holding: cpuCapHolding,
      allowedWorkers: capEnabled() ? Math.min(cpuCapAllowed, targetWorkers) : targetWorkers,
      state: capEnabled() ? (cpuCapHolding ? 'holding' : (cpuCapState || 'open')) : 'disabled',
      resumeThresholdPct: capEnabled() ? Math.max(0, capPercent - capHysteresis) : null,
      baseTarget: targetWorkers,
      baseReason: currentReason,
    };
  }

  function publish(immediate = false) {
    syncConcurrency();
    if (dashboard) dashboard.updateState(state, immediate);
  }

  function suiteFailures() {
    const out = [];
    for (const suite of tests) {
      const ss = suiteStateBySuite.get(suite);
      if (!ss || ss.status !== 'failed') continue;
      for (const message of ss.failedReasons) out.push({ kind: 'suite', suite, message });
    }
    return out;
  }

  function refreshLiveFailures() {
    state.failures = suiteFailures();
  }

  function finishSuiteIfReady(suite) {
    const ss = suiteStateBySuite.get(suite);
    if (!ss || ss.status === 'passed' || ss.status === 'failed') return;
    const metas = taskIdsBySuite.get(suite) || [];
    if (metas.length === 0) return;
    for (const meta of metas) {
      if (!taskResults.has(meta.id)) return;
    }
    const results = metas.map((meta) => taskResults.get(meta.id));
    const agg = lib.aggregateShards(suite, results);
    ss.checks = agg.checks;
    ss.fails = agg.fails;
    ss.failedReasons = agg.messages;
    ss.status = agg.messages.length > 0 ? 'failed' : 'passed';
    let maxDuration = 0;
    for (const result of results) maxDuration = Math.max(maxDuration, result.duration || 0);
    ss.durationSeconds = lib.round1(maxDuration);
    ss.slow = results.some((result) => lib.round1(result.duration || 0) >= 10);
    state.progress.doneSuites = tests.reduce((count, name) => {
      const current = suiteStateBySuite.get(name);
      return count + (current && (current.status === 'passed' || current.status === 'failed') ? 1 : 0);
    }, 0);
    refreshLiveFailures();
  }

  let testWaveWall = 0;
  let checksTotal = 0;
  let runStarted = false;
  const taskDurations = {};
  let testWaveStart = 0;
  const runningTasks = new Map();
  let pendingTasks = plan.tasks.slice();
  if (plan.tasks.length === 0) {
    // no test matches filter: mirror old behavior (0 suites, guards/smoke still run)
    pendingTasks = [];
  }

  function taskShardLabel(meta) {
    return meta.shardTotal > 1 ? String(meta.shardIndex + 1) + '/' + String(meta.shardTotal) : '';
  }

  function recentLogLines(meta) {
    const ring = taskLogs.get(meta.id) || [];
    return ring.slice(-12);
  }

  function scheduleSilenceAlert(entry, meta) {
    if (entry.silenceTimer) {
      clearTimeout(entry.silenceTimer);
      entry.silenceTimer = null;
    }
    if (entry.finished || entry.fatalAbort) return;
    entry.silenceTimer = setTimeout(() => {
      entry.silenceTimer = null;
      if (entry.finished || entry.fatalAbort || entry.silenceWarned) return;
      entry.silenceWarned = true;
      const elapsedMs = Math.max(0, Date.now() - entry.startedAt);
      const ts = taskStateById.get(meta.id);
      emitAlert({
        suite: meta.suite,
        shard: taskShardLabel(meta),
        level: 'warning',
        kind: 'stalled',
        title: '输出静默',
        message: meta.suite + ' 已 ' + Math.round(elapsedMs / 1000) + 's 无新输出（静默预警 ' + stallSilenceSeconds + 's，硬预算 ' + entry.hardBudgetSeconds + 's）',
        detail: ts ? ts.lastLogLine : '',
        elapsedMs,
        pid: entry.child && entry.child.pid ? entry.child.pid : null,
        logTail: recentLogLines(meta),
      });
    }, stallSilenceSeconds * 1000);
  }

  function appendTaskLine(entry, meta, ts, streamName, line) {
    const text = String(line);
    let ring = taskLogs.get(meta.id);
    if (!ring) {
      ring = [];
      taskLogs.set(meta.id, ring);
    }
    ring.push(text);
    if (ring.length > 500) ring.shift();
    if (text.length > 0) ts.lastLogLine = text.slice(0, 240);
    entry.lastOutputAt = Date.now();
    if (entry.silenceWarned) entry.silenceWarned = false;
    scheduleSilenceAlert(entry, meta);
    const fatalKind = lib.detectFatalErrorLine(text);
    if (fatalKind && !entry.finished && !entry.fatalAbort) {
      entry.fatalAbort = true;
      entry.fatalKind = fatalKind;
      entry.fatalLine = text.slice(0, 500);
      emitAlert({
        suite: meta.suite,
        shard: taskShardLabel(meta),
        level: 'fatal',
        kind: 'fatal_error',
        title: '脚本或解析错误，已立即终止',
        message: meta.suite + ' 出现 ' + fatalKind + '，已立即终止（未等待看门狗）',
        detail: text.slice(0, 500),
        elapsedMs: Math.max(0, Date.now() - entry.startedAt),
        pid: entry.child && entry.child.pid ? entry.child.pid : null,
        logTail: ring.slice(-12),
      });
      console.log('FATAL_ABORT: ' + meta.id + ' (' + fatalKind + ') ' + text.trim().slice(0, 200));
      killProcessTree(entry.child);
    }
    if (dashboard) {
      dashboard.broadcastLog({
        taskId: meta.id,
        suite: meta.suite,
        shardIndex: meta.shardIndex,
        shardTotal: meta.shardTotal,
        stream: streamName,
        line: text,
        ts: Date.now(),
      });
    }
  }

  function makeLineHandler(entry, meta, ts, streamName) {
    let buffer = '';
    return {
      push(chunk) {
        buffer += chunk;
        const parts = buffer.split(/\r?\n/);
        buffer = parts.pop() || '';
        for (const line of parts) appendTaskLine(entry, meta, ts, streamName, line);
      },
      flush() {
        if (buffer.length > 0) {
          appendTaskLine(entry, meta, ts, streamName, buffer);
          buffer = '';
        }
      },
    };
  }

  function finishTask(meta, entry, code, signal, spawnError) {
    if (entry.finished) return;
    entry.finished = true;
    if (entry.watchdogTimer) clearTimeout(entry.watchdogTimer);
    if (entry.warnTimer) clearTimeout(entry.warnTimer);
    if (entry.silenceTimer) clearTimeout(entry.silenceTimer);
    if (entry.stdoutHandler) entry.stdoutHandler.flush();
    if (entry.stderrHandler) entry.stderrHandler.flush();
    const ts = taskStateById.get(meta.id);
    const duration = Math.max(0, (Date.now() - entry.startedAt) / 1000);
    const parsed = lib.parseSuiteOutput(entry.stdout, entry.stderr);
    if (spawnError) {
      parsed.summaryOk = false;
      parsed.badLines.push('spawn error: ' + String(spawnError));
    }
    if (entry.stuck) {
      parsed.summaryOk = false;
      parsed.badLines.push('WATCHDOG');
    }
    if (entry.fatalAbort) {
      parsed.summaryOk = false;
      const mark = 'FATAL_ABORT: ' + String(entry.fatalKind || 'fatal') + ' ' + String(entry.fatalLine || '');
      if (!parsed.badLines.includes(mark)) parsed.badLines.push(mark);
    }
    const result = {
      meta,
      stdout: entry.stdout,
      stderr: entry.stderr,
      parsed,
      stuck: Boolean(entry.stuck),
      duration,
      startedAt: entry.startedAt,
      finishedAt: Date.now(),
      exitCode: code === null || code === undefined ? null : code,
      signal: signal || null,
      spawnError: spawnError || null,
      fatalAbort: Boolean(entry.fatalAbort),
      fatalKind: entry.fatalKind || null,
    };
    taskResults.set(meta.id, result);
    ts.status = entry.stuck ? 'timeout' : (code === 0 && parsed.summaryOk ? 'passed' : 'failed');
    ts.finishedAt = result.finishedAt;
    ts.durationSeconds = lib.round1(duration);
    ts.checks = parsed.checks;
    ts.fails = parsed.fails;
    ts.summaryOk = parsed.summaryOk && !entry.stuck;
    ts.badLines = parsed.badLines.length;
    ts.exitCode = result.exitCode;
    ts.stuck = Boolean(entry.stuck);
    taskDurations[meta.id] = duration;
    runningTasks.delete(meta.id);
    activeCount = runningTasks.size;
    state.progress.doneTasks += 1;
    finishSuiteIfReady(meta.suite);
    publish(false);
    if (ts.status === 'failed' && !entry.stuck && !entry.fatalAbort) {
      const detail = parsed.badLines.length > 0 ? parsed.badLines[0] : (parsed.rawLine || String(result.spawnError || ''));
      emitAlert({
        suite: meta.suite,
        shard: taskShardLabel(meta),
        level: 'error',
        kind: 'suite_failed',
        title: '测试失败',
        message: meta.suite + ' 未通过（' + lib.round1(duration) + 's，退出码 ' + String(result.exitCode) + '）',
        detail,
        elapsedMs: Math.round(duration * 1000),
        pid: entry.child && entry.child.pid ? entry.child.pid : null,
        logTail: recentLogLines(meta),
      });
    }
    pump();
    if (runningTasks.size === 0 && pendingTasks.length === 0) finishWave();
  }

  function startTask(meta) {
    const ts = taskStateById.get(meta.id);
    const entry = {
      meta,
      startedAt: Date.now(),
      stdout: '',
      stderr: '',
      stuck: false,
      finished: false,
      watchdogTimer: null,
      warnTimer: null,
      silenceTimer: null,
      warnSeconds: 0,
      historySeconds: 0,
      hardBudgetSeconds: 0,
      lastOutputAt: Date.now(),
      slowWarned: false,
      silenceWarned: false,
      fatalAbort: false,
      fatalKind: '',
      fatalLine: '',
      stdoutHandler: null,
      stderrHandler: null,
    };
    const budgetSeconds = Number(meta.watchdogSeconds) || Number(config.watchdog_seconds) || 45;
    const rawHistorySeconds = Number(lib.estimateSuiteSeconds(meta.suite, config, historyStore.bySuite));
    const historySeconds = Number.isFinite(rawHistorySeconds) && rawHistorySeconds > 0 ? rawHistorySeconds : 0;
    const warnSeconds = lib.computeWarnSeconds({ hardSeconds: budgetSeconds, historySeconds });
    entry.hardBudgetSeconds = budgetSeconds;
    entry.historySeconds = historySeconds;
    entry.warnSeconds = warnSeconds;
    ts.status = 'running';
    ts.startedAt = entry.startedAt;
    ts.finishedAt = null;
    const ss = suiteStateBySuite.get(meta.suite);
    if (ss && ss.status === 'waiting') ss.status = 'running';
    runningTasks.set(meta.id, entry);
    activeCount = runningTasks.size;
    const env = Object.assign({}, process.env);
    if (meta.envShard) env.GMAT_SHARD = meta.envShard;
    else delete env.GMAT_SHARD;
    let child;
    try {
      child = spawn(godotPath, ['--headless', '--path', projectDir, '-s', 'res://tests/' + meta.suite], {
        cwd: projectDir,
        env,
        windowsHide: true,
        stdio: ['ignore', 'pipe', 'pipe'],
      });
    } catch (error) {
      finishTask(meta, entry, 1, null, String(error && error.message ? error.message : error));
      return;
    }
    taskChildProcesses.add(child);
    entry.child = child;
    if (child.stdout) child.stdout.setEncoding('utf8');
    if (child.stderr) child.stderr.setEncoding('utf8');
    entry.stdoutHandler = makeLineHandler(entry, meta, ts, 'stdout');
    entry.stderrHandler = makeLineHandler(entry, meta, ts, 'stderr');
    if (child.stdout) {
      child.stdout.on('data', (chunk) => {
        entry.stdout += chunk;
        entry.stdoutHandler.push(chunk);
      });
    }
    if (child.stderr) {
      child.stderr.on('data', (chunk) => {
        entry.stderr += chunk;
        entry.stderrHandler.push(chunk);
      });
    }
    child.on('error', (error) => {
      taskChildProcesses.delete(child);
      finishTask(meta, entry, 1, null, String(error && error.message ? error.message : error));
    });
    child.on('close', (code, signal) => {
      taskChildProcesses.delete(child);
      finishTask(meta, entry, code, signal, null);
    });
    entry.warnTimer = setTimeout(() => {
      if (entry.finished || entry.slowWarned) return;
      entry.slowWarned = true;
      const elapsedMs = Math.max(0, Date.now() - entry.startedAt);
      emitAlert({
        suite: meta.suite,
        shard: taskShardLabel(meta),
        level: 'warning',
        kind: 'slow',
        title: '运行偏慢',
        message: meta.suite + ' 已运行 ' + Math.round(elapsedMs / 1000) + 's，超过预警线 ' + warnSeconds + 's（硬预算 ' + budgetSeconds + 's，历史估算 ' + lib.round1(historySeconds) + 's）',
        detail: ts.lastLogLine || '',
        elapsedMs,
        pid: child.pid || null,
        logTail: recentLogLines(meta),
      });
    }, Math.max(250, warnSeconds * 1000));
    scheduleSilenceAlert(entry, meta);
    entry.watchdogTimer = setTimeout(() => {
      if (entry.finished) return;
      entry.stuck = true;
      ts.stuck = true;
      const elapsedMs = Math.max(0, Date.now() - entry.startedAt);
      emitAlert({
        suite: meta.suite,
        shard: taskShardLabel(meta),
        level: 'error',
        kind: 'watchdog',
        title: '超过硬预算，已强制终止',
        message: meta.suite + ' 超过硬预算 ' + budgetSeconds + 's（实测 ' + Math.round(elapsedMs / 1000) + 's），已强杀，可能卡死或性能异常',
        detail: ts.lastLogLine || '',
        elapsedMs,
        pid: child.pid || null,
        logTail: recentLogLines(meta),
      });
      console.log('WATCHDOG: ' + meta.id + ' 超过预算 ' + budgetSeconds + 's（实测 ' + Math.round(elapsedMs / 1000) + 's），已强杀 —— 卡死或性能问题');
      killProcessTree(child);
    }, budgetSeconds * 1000);
    ts.startedAt = entry.startedAt;
    publish(false);
  }

  function pump() {
    if (!runStarted) return;
    const limit = capEnabled() ? (cpuCapHolding ? 0 : Math.min(targetWorkers, cpuCapAllowed)) : targetWorkers;
    while (runningTasks.size < limit && pendingTasks.length > 0) {
      const next = pendingTasks.shift();
      startTask(next);
    }
    syncConcurrency();
  }

  let waveFinished = false;
  let waveResolve = null;
  function finishWave() {
    if (waveFinished) return;
    waveFinished = true;
    if (waveResolve) waveResolve();
  }

  if (opts.idle) {
    if (!dashboard) {
      console.error('[scheduler] idle mode requires the dashboard server');
      return 1;
    }
    publish(true);
    await new Promise((resolve) => { idleStartResolve = resolve; });
  }
  runStarted = true;
  testWaveStart = Date.now();
  const wavePromise = new Promise((resolve) => { waveResolve = resolve; });
  let loadInterval = null;
  if (plan.tasks.length > 0) {
    loadInterval = setInterval(() => {
      try {
        const now = Date.now();
        const sample = lib.sampleCpuTimes();
        const busyPct = lib.cpuBusyPercent(prevCpu, sample);
        prevCpu = sample;
        const memUsedPct = lib.memoryUsedPercent(totalMem, os.freemem());
        if (fixedWorkers <= 0) {
          const adj = lib.computeAdaptiveTarget({
            currentTarget: targetWorkers,
            busyPct,
            memUsedPct,
            queueRemaining: pendingTasks.length,
            minWorkers,
            maxWorkers,
            config,
          });
          targetWorkers = adj.target;
          currentReason = adj.reason;
        } else {
          currentReason = 'fixed';
        }
        if (capEnabled()) {
          cpuCapAllowed = Math.max(1, Math.min(targetWorkers, cpuCapAllowed));
          const capStep = lib.stepCpuCap({
            capPercent,
            baseTarget: targetWorkers,
            runningWorkers: runningTasks.size,
            allowedWorkers: cpuCapAllowed,
            holding: cpuCapHolding,
            busyPercent: busyPct * 100,
            hysteresisPct: capHysteresis,
            rampWorkers: capRampWorkers,
          });
          cpuCapHolding = capStep.holding;
          cpuCapAllowed = Math.max(1, Math.min(targetWorkers, capStep.allowedWorkers));
          cpuCapState = capStep.state;
          cpuCapReason = capStep.reason;
        }
        const memFreeGb = Math.round((os.freemem() / 1073741824) * 10) / 10;
        const sampleEntry = {
          t: now,
          busyPct: Math.round(busyPct * 1000) / 10,
          memUsedPct: Math.round(memUsedPct * 1000) / 10,
          memFreeGb,
          target: effectiveTarget(),
          active: runningTasks.size,
          reason: activeReason(),
          capPercent: capEnabled() ? capPercent : null,
          capHolding: capEnabled() ? cpuCapHolding : false,
          capAllowed: capEnabled() ? Math.min(cpuCapAllowed, targetWorkers) : targetWorkers,
        };
        state.load.samples.push(sampleEntry);
        if (state.load.samples.length > sampleLimit) state.load.samples.shift();
        state.load.busyPct = sampleEntry.busyPct;
        state.load.memUsedPct = sampleEntry.memUsedPct;
        state.load.memFreeGb = memFreeGb;
        state.wallSeconds = (Date.now() - testWaveStart) / 1000;
        state.etaSeconds = Math.round(lib.estimateEtaSeconds({
          pending: pendingTasks,
          running: Array.from(runningTasks.values()).map((entry) => ({ estimateSeconds: entry.meta.estimateSeconds, startedAt: entry.startedAt })),
          targetWorkers: Math.max(1, effectiveTarget()),
        }));
        for (const entry of runningTasks.values()) {
          const ts = taskStateById.get(entry.meta.id);
          if (ts) ts.durationSeconds = lib.round1((Date.now() - entry.startedAt) / 1000);
        }
        publish(false);
        writeActiveRun('running');
        pump();
      } catch {
        // keep scheduler alive even if a load sample fails
      }
    }, sampleIntervalMs);
    pump();
    if (runningTasks.size === 0 && pendingTasks.length === 0) finishWave();
  } else {
    finishWave();
  }
  await wavePromise;
  if (loadInterval) clearInterval(loadInterval);
  testWaveWall = Math.max(0, (Date.now() - testWaveStart) / 1000);

  // finalize test phase / suite aggregates
  for (const suite of tests) finishSuiteIfReady(suite);
  for (const suite of tests) {
    const ss = suiteStateBySuite.get(suite);
    if (ss) checksTotal += Number(ss.checks) || 0;
  }
  const liveTestFailures = suiteFailures();
  phases[0].status = liveTestFailures.length > 0 ? 'failed' : 'passed';

  // guards + smoke in parallel
  phases[1].status = 'running';
  phases[2].status = 'running';
  phases[3].status = 'running';
  phases[4].status = 'running';
  publish(true);
  const archPromise = runCapture(process.execPath, [path.join(toolsDir, 'tests', 'test_architecture.mjs')], { cwd: projectDir });
  const freshPromise = runCapture(process.execPath, [path.join(toolsDir, 'tests', 'test_generated_data_fresh.mjs')], { cwd: projectDir });
  const commitPromise = runCapture(process.execPath, [path.join(toolsDir, 'check_commit_msg.mjs'), '--self-test'], { cwd: projectDir });
  const smokePromise = runCapture(godotPath, ['--headless', '--path', projectDir, '--quit-after', '60'], { cwd: projectDir });
  const [archRes, freshRes, commitRes, smokeRes] = await Promise.all([archPromise, freshPromise, commitPromise, smokePromise]);

  state.guards.arch = { status: archRes.exit === 0 ? 'passed' : 'failed', exit: archRes.exit, summary: guardSummary(archRes.stdout, archRes.stderr) };
  state.guards.fresh = { status: freshRes.exit === 0 ? 'passed' : 'failed', exit: freshRes.exit, summary: guardSummary(freshRes.stdout, freshRes.stderr) };
  state.guards.commit = { status: commitRes.exit === 0 ? 'passed' : 'failed', exit: commitRes.exit, summary: guardSummary(commitRes.stdout, commitRes.stderr) };
  state.guards.smoke = { status: smokeRes.exit === 0 ? 'passed' : 'failed', exit: smokeRes.exit, summary: 'SMOKE_EXIT=' + smokeRes.exit };
  phases[1].status = state.guards.arch.status;
  phases[2].status = state.guards.fresh.status;
  phases[3].status = state.guards.commit.status;
  phases[4].status = state.guards.smoke.status;

  const failMessages = [];
  for (const suite of tests) {
    const ss = suiteStateBySuite.get(suite);
    if (ss && ss.status === 'failed') {
      for (const message of ss.failedReasons) failMessages.push(message);
    }
  }
  const stuckIds = [];
  for (const meta of plan.tasks) {
    const result = taskResults.get(meta.id);
    if (result && result.stuck) stuckIds.push(meta.id);
  }
  if (stuckIds.length > 0) failMessages.push('WATCHDOG 被强杀：' + stuckIds.join(', '));
  if (archRes.exit !== 0) failMessages.push('test_architecture.mjs: ' + guardSummary(archRes.stdout, archRes.stderr));
  if (freshRes.exit !== 0) failMessages.push('test_generated_data_fresh.mjs: ' + guardSummary(freshRes.stdout, freshRes.stderr));
  if (commitRes.exit !== 0) failMessages.push('check_commit_msg self-test FAIL');

  const slowest = lib.formatSlowest(taskDurations, 5);
  const slowOver10 = lib.slowList(taskDurations);
  const wallRounded = lib.round1(testWaveWall);
  const totalSeconds = lib.round1((Date.now() - startedAt) / 1000);
  const finalStatus = failMessages.length > 0 || smokeRes.exit !== 0 ? 'failed' : 'passed';

  state.finishedAt = Date.now();
  state.status = finalStatus;
  state.wallSeconds = wallRounded;
  state.totalSeconds = totalSeconds;
  state.etaSeconds = 0;
  state.progress.doneTasks = plan.tasks.length;
  state.progress.doneSuites = tests.length;
  state.failures = [];
  for (const suite of tests) {
    const ss = suiteStateBySuite.get(suite);
    if (ss && ss.status === 'failed') {
      for (const message of ss.failedReasons) state.failures.push({ kind: 'suite', suite, message });
    }
  }
  for (const id of stuckIds) state.failures.push({ kind: 'watchdog', taskId: id, message: 'WATCHDOG: ' + id });
  if (archRes.exit !== 0) state.failures.push({ kind: 'guard', suite: 'ARCH_GUARD', message: guardSummary(archRes.stdout, archRes.stderr) });
  if (freshRes.exit !== 0) state.failures.push({ kind: 'guard', suite: 'FRESH_GUARD', message: guardSummary(freshRes.stdout, freshRes.stderr) });
  if (commitRes.exit !== 0) state.failures.push({ kind: 'guard', suite: 'COMMIT_GUARD', message: 'self-test FAIL' });
  state.summary = {
    suites: tests.length,
    total: checksTotal,
    failSuites: failMessages.length,
    wall: wallRounded,
    totalSeconds,
  };
  state.slowest = slowest;
  state.slowOver10 = slowOver10;
  activeCount = 0;
  syncConcurrency();

  // suiteDurations for future estimation (sum of task durations per suite)
  const suiteDurations = {};
  for (const suite of tests) {
    let sum = 0;
    for (const meta of (taskIdsBySuite.get(suite) || [])) {
      const result = taskResults.get(meta.id);
      if (result) sum += result.duration || 0;
    }
    suiteDurations[suite] = lib.round1(sum);
  }
  // failure logs retained for history/detail
  const failureLogs = {};
  for (const meta of plan.tasks) {
    const result = taskResults.get(meta.id);
    if (!result) continue;
    const failed = result.stuck || !result.parsed.summaryOk || result.parsed.badLines.length > 0 || (result.exitCode !== null && result.exitCode !== 0);
    if (!failed) continue;
    let text = result.stdout || '';
    if (result.stderr) text += '\n[stderr]\n' + result.stderr;
    if (text.length > maxFailureLogBytes) {
      text = text.slice(0, maxFailureLogBytes) + '\n...[truncated ' + text.length + ' bytes]';
    }
    failureLogs[meta.id] = text;
  }
  historyStore.save(state, suiteDurations, failureLogs);
  publish(true);
  writeActiveRun('finished');
  if (dashboard) dashboard.flushState();

  // stdout contract, same order as legacy runner
  if (archRes.exit === 0) console.log('ARCH_GUARD=PASS');
  else {
    console.log('ARCH_GUARD=FAIL');
    for (const line of (archRes.stdout + '\n' + archRes.stderr).split(/\r?\n/)) {
      if (/FAIL|WARN/.test(line)) console.log('  ' + line);
    }
  }
  if (freshRes.exit === 0) console.log('FRESH_GUARD=PASS');
  else {
    console.log('FRESH_GUARD=FAIL');
    for (const line of (freshRes.stdout + '\n' + freshRes.stderr).split(/\r?\n/)) {
      if (/FAIL/.test(line)) console.log('  ' + line);
    }
  }
  if (commitRes.exit === 0) console.log('COMMIT_GUARD=PASS');
  else {
    console.log('COMMIT_GUARD=FAIL');
    for (const line of (commitRes.stdout + '\n' + commitRes.stderr).split(/\r?\n/)) {
      if (/FAIL/.test(line)) console.log('  ' + line);
    }
  }
  console.log('SUITES=' + tests.length + ' TOTAL=' + checksTotal + ' FAILSUITES=' + failMessages.length + ' WALL=' + wallRounded + 's');
  console.log('SLOWEST=' + slowest);
  console.log('SLOW_OVER_10s=' + slowOver10.length);
  for (const item of slowOver10) console.log('  SLOW ' + item.name + ' ' + item.seconds + 's');
  for (const message of failMessages) console.log(message);
  console.log('SMOKE_EXIT=' + smokeRes.exit);

  if (opts.lingerMs > 0) {
    if (dashboard) console.log('[scheduler] UI linger ' + opts.lingerMs + 'ms at ' + dashboard.url);
    await sleep(opts.lingerMs);
  }
  const exitCode = failMessages.length > 0 || smokeRes.exit !== 0 ? 1 : 0;
  if (opts.keepAlive && dashboard) {
    try { lock.release(); } catch { /* ignore */ }
    if (opts.open === false) console.log('[scheduler] keep-alive: dashboard available at ' + dashboard.url);
    else console.log('[scheduler] keep-alive: dashboard available until stopped at ' + dashboard.url);
    return exitCode;
  }
  removeActiveRun();
  try { if (dashboard) await dashboard.close(); } catch { /* ignore */ }
  lock.release();
  return exitCode;
}

const mainPromise = main();
let exitCode = 1;
try {
  exitCode = await mainPromise;
} catch (error) {
  console.error('[scheduler] fatal: ' + String(error && error.stack ? error.stack : error));
  exitCode = 1;
}
process.exitCode = exitCode;
