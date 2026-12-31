// game/tools/dashboard_discovery.mjs
// 看板跨进程自动挂接：读 test_scheduler 的 active_run.json / idle_run.json，发现比当前后端更新/正在运行的后端。
// 只读本地发现文件 + 轻量 /api/instance 探活；不写任何文件，不影响测试调度。
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';

export const RUN_FILES = [
  { file: 'active_run.json', kind: 'active' },
  { file: 'idle_run.json', kind: 'idle' },
];

export function originOf(url) {
  try {
    return new URL(String(url)).origin;
  } catch {
    return '';
  }
}

export function isPidAlive(pid) {
  const n = Number(pid);
  if (!Number.isInteger(n) || n <= 0) return false;
  try {
    process.kill(n, 0);
    return true;
  } catch (error) {
    return Boolean(error && error.code === 'EPERM');
  }
}

export function readRunCandidates(dataDir) {
  const out = [];
  if (!dataDir) return out;
  for (const entry of RUN_FILES) {
    const file = path.join(dataDir, entry.file);
    try {
      if (!fs.existsSync(file)) continue;
      const data = JSON.parse(fs.readFileSync(file, 'utf8'));
      if (!data || !data.url) continue;
      const pid = Number(data.pid);
      if (!Number.isInteger(pid) || pid <= 0) continue;
      out.push({
        kind: entry.kind,
        file: entry.file,
        pid,
        url: String(data.url),
        runId: data.runId ? String(data.runId) : '',
        state: data.state ? String(data.state) : '',
        startedAt: data.startedAt || null,
        updatedAt: data.updatedAt || null,
      });
    } catch {
      // 损坏/半写文件忽略：下一轮轮询或对应后端自己恢复
    }
  }
  return out;
}

function stripCandidate(c) {
  return {
    url: c.url,
    kind: c.kind,
    pid: Number(c.pid),
    runId: c.effRunId || c.healthRunId || c.runId || '',
    state: c.effState || c.healthState || c.state || '',
    startedAt: c.startedAt || null,
  };
}

/** 纯选择逻辑：输入已探活的候选（healthOk/effState/effRunId）。 */
export function pickFollowCandidate(candidates, self) {
  if (!self || !self.url) return null;
  const selfState = String(self.state || '');
  if (selfState === 'running' || selfState === 'starting') return null;
  const selfOrigin = originOf(self.url);
  const selfPid = Number(self.pid);
  const selfStarted = Number(self.startedAt) || 0;
  const ok = [];
  for (const raw of candidates || []) {
    if (!raw || !raw.url) continue;
    if (raw.healthOk === false) continue;
    const pid = Number(raw.pid);
    if (!Number.isInteger(pid) || pid <= 0 || pid === selfPid) continue;
    if (originOf(raw.url) === selfOrigin) continue;
    const effState = String(raw.effState || raw.healthState || raw.state || '');
    ok.push(Object.assign({}, raw, { effState }));
  }
  const byNewest = (a, b) => (Number(b.startedAt || b.updatedAt) || 0) - (Number(a.startedAt || a.updatedAt) || 0);
  const running = ok.filter((c) => c.effState === 'running').sort(byNewest);
  if (running.length > 0) return stripCandidate(running[0]);
  if (selfState === 'idle') {
    const active = ok.filter((c) => c.kind === 'active').sort(byNewest);
    if (active.length > 0) return stripCandidate(active[0]);
    return null;
  }
  const activeNewer = ok.filter((c) => c.kind === 'active' && (Number(c.startedAt) || 0) > selfStarted).sort(byNewest);
  if (activeNewer.length > 0) return stripCandidate(activeNewer[0]);
  return null;
}

function defaultHealthCheck(url, timeoutMs) {
  return new Promise((resolve) => {
    let settled = false;
    const done = (value) => { if (!settled) { settled = true; resolve(value); } };
    let target;
    try {
      target = new URL(String(url).replace(/\/$/, '') + '/api/instance');
    } catch {
      done(null);
      return;
    }
    const req = http.get(target, { timeout: timeoutMs }, (res) => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => { text += chunk; });
      res.on('end', () => {
        if (res.statusCode !== 200) { done(null); return; }
        try {
          const data = JSON.parse(text);
          done(data && data.ok ? data : null);
        } catch {
          done(null);
        }
      });
    });
    req.on('timeout', () => { try { req.destroy(); } catch { /* ignore */ } done(null); });
    req.on('error', () => done(null));
  });
}

export async function discoverFollowBackend(options) {
  const { dataDir, self, healthCheck = defaultHealthCheck, isAlive = isPidAlive, timeoutMs = 450 } = options || {};
  if (!dataDir || !self || !self.url) return null;
  if (String(self.state || '') === 'running' || String(self.state || '') === 'starting') return null;
  const selfOrigin = originOf(self.url);
  const selfPid = Number(self.pid);
  const checked = [];
  for (const candidate of readRunCandidates(dataDir)) {
    if (candidate.pid === selfPid) continue;
    if (candidate.url && originOf(candidate.url) === selfOrigin) continue;
    if (!isAlive(candidate.pid)) continue;
    let health = null;
    try {
      health = await healthCheck(candidate.url, timeoutMs);
    } catch {
      health = null;
    }
    if (!health || health.ok !== true) continue;
    const effState = String(health.state || health.status || candidate.state || '');
    checked.push(Object.assign({}, candidate, {
      healthOk: true,
      healthState: effState,
      effState,
      healthRunId: health.runId ? String(health.runId) : '',
      effRunId: health.runId ? String(health.runId) : candidate.runId,
    }));
  }
  return pickFollowCandidate(checked, self);
}
