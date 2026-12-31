import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { buildMapAssetUsage } from './map_asset_usage.mjs';
import { discoverFollowBackend } from './dashboard_discovery.mjs';
import { createAiDashboardStore } from './ai_dashboard_store.mjs';

const STATIC_FILES = {
  '/assets/dashboard.css': { file: 'test_dashboard.css', type: 'text/css; charset=utf-8' },
  '/assets/dashboard.js': { file: 'test_dashboard.js', type: 'text/javascript; charset=utf-8' },
  '/assets/dashboard-icon.svg': { file: 'test_dashboard_icon.svg', type: 'image/svg+xml' },
  '/assets/map-assets.css': { file: 'map_assets_dashboard.css', type: 'text/css; charset=utf-8' },
  '/assets/map-assets.js': { file: 'map_assets_dashboard.js', type: 'text/javascript; charset=utf-8' },
  '/assets/ai-dashboard.css': { file: 'ai_dashboard.css', type: 'text/css; charset=utf-8' },
  '/assets/ai-dashboard.js': { file: 'ai_dashboard.js', type: 'text/javascript; charset=utf-8' },
};
const MAP_ASSET_WATCH_DIRS = [
  'data/maps', 'data/campaign', 'assets/tiles', 'assets/ui/plant', 'assets/ui/debris',
  'assets/ui/wall', 'assets/ui/furniture', 'assets/ui/fence', 'assets/misc_baked', 'assets/filth',
];
const FONT_FILES = {
  '/fonts/SourceHanSansCN.otf': { file: 'SourceHanSansCN-Regular.otf', type: 'font/otf' },
  '/fonts/SourceHanSerifCN.otf': { file: 'SourceHanSerifCN-SemiBold.otf', type: 'font/otf' },
  '/fonts/BebasNeue.ttf': { file: 'BebasNeue-Regular.ttf', type: 'font/ttf' },
  '/fonts/cambria.ttc': { file: 'cambria.ttc', type: 'font/collection' },
};
const MIME_JSON = 'application/json; charset=utf-8';

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': MIME_JSON,
    'Cache-Control': 'no-store',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

function sendText(res, status, text, contentType = 'text/plain; charset=utf-8') {
  res.writeHead(status, { 'Content-Type': contentType, 'Cache-Control': 'no-store' });
  res.end(text);
}

function readRequestBody(req, limit = 4096) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > limit) {
        const error = new Error('request body too large');
        error.code = 'BODY_TOO_LARGE';
        reject(error);
        try { req.destroy(); } catch { /* ignore */ }
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function sendSse(res, event, payload) {
  try {
    res.write('event: ' + event + '\n');
    res.write('data: ' + JSON.stringify(payload) + '\n\n');
  } catch {
    // client disconnected; caller cleans up
  }
}

function listenOnce(server, port, host) {
  return new Promise((resolve, reject) => {
    const onError = (error) => {
      server.removeListener('listening', onListening);
      reject(error);
    };
    const onListening = () => {
      server.removeListener('error', onError);
      resolve();
    };
    server.once('error', onError);
    server.once('listening', onListening);
    server.listen(port, host);
  });
}

export async function startDashboardServer(options) {
  const {
    projectDir,
    toolsDir,
    config = {},
    port,
    host,
    stateRef,
    onHistoryList,
    onHistoryRun,
    onLogs,
    onCpuCapChange,
    onStart,
    onShutdown,
    dataDir,
    discoveryPollMs,
    selfPid: selfPidOption,
    healthCheck: healthCheckOption,
    aiStore: aiStoreOption,
  } = options;
  const serverCfg = config.server || {};
  const bindHost = host || serverCfg.host || '127.0.0.1';
  const requestedPort = port !== undefined && port !== null ? Number(port) : Number(serverCfg.port) || 8787;
  const scan = Math.max(0, Number(serverCfg.port_scan) || 20);
  const stateThrottleMs = Math.max(30, Number(serverCfg.state_throttle_ms) || 150);
  const heartbeatMs = Math.max(5000, Number(serverCfg.heartbeat_ms) || 15000);

  const clients = new Set();
  let actualPort = requestedPort;
  let stateTimer = null;
  let lastStateSentAt = 0;
  let pendingState = stateRef.state;
  let heartbeatTimer = null;
  let closing = false;
  const assetClients = new Set();
  const aiClients = new Set();
  const aiStore = aiStoreOption || createAiDashboardStore({
    dataDir,
    maxBattles: serverCfg.ai_max_battles,
    maxEvents: serverCfg.ai_max_events,
  });
  let latestAssets = null;
  let latestAssetPaths = new Set();
  let assetError = null;
  let assetRefreshTimer = null;
  const assetWatchers = [];
  let followBackend = null;
  let discoveryTimer = null;
  let discoveryBusy = false;
  const discoveryIntervalMs = Math.max(80, Number(discoveryPollMs !== undefined ? discoveryPollMs : (config.server && config.server.discovery_poll_ms)) || 700);
  const selfPid = (selfPidOption !== undefined && selfPidOption !== null && Number(selfPidOption) > 0) ? Number(selfPidOption) : process.pid;

  const fontsDir = path.join(projectDir, 'assets', 'fonts');
  const pagePath = path.join(toolsDir, 'test_dashboard.html');

  function broadcastMapAssets() {
    if (!latestAssets) return;
    for (const res of assetClients) sendSse(res, 'map_assets', latestAssets);
  }

  function broadcastAi(eventName, payload) {
    for (const res of aiClients) {
      try { sendSse(res, eventName, payload); } catch { aiClients.delete(res); }
    }
  }

  function refreshMapAssets() {
    try {
      const data = buildMapAssetUsage({ projectDir, toolsDir });
      latestAssets = data;
      latestAssetPaths = new Set(data.assets.filter((a) => a.exists).map((a) => a.path));
      assetError = null;
      broadcastMapAssets();
      return { ok: true, data };
    } catch (error) {
      assetError = String(error && error.message ? error.message : error);
      console.error('[dashboard] map asset scan failed: ' + assetError);
      for (const res of assetClients) sendSse(res, 'map_assets_error', { error: assetError, at: Date.now() });
      return { ok: false, error: assetError };
    }
  }

  function scheduleAssetRefresh() {
    if (closing || assetRefreshTimer) return;
    assetRefreshTimer = setTimeout(() => {
      assetRefreshTimer = null;
      if (!closing) refreshMapAssets();
    }, 250);
  }

  function watchMapAssetSources() {
    for (const rel of MAP_ASSET_WATCH_DIRS) {
      const target = path.join(projectDir, rel);
      if (!fs.existsSync(target)) continue;
      try {
        const watcher = fs.watch(target, { recursive: true, persistent: false }, () => scheduleAssetRefresh());
        watcher.on('error', (error) => {
          console.error('[dashboard] map asset watcher error (' + rel + '): ' + String(error && error.message ? error.message : error));
        });
        assetWatchers.push(watcher);
      } catch (error) {
        console.error('[dashboard] map asset watcher unavailable (' + rel + '): ' + String(error && error.message ? error.message : error));
      }
    }
    const manifestPath = path.join(projectDir, 'data', 'content_manifest.json');
    if (fs.existsSync(manifestPath)) {
      try {
        const watcher = fs.watch(manifestPath, { persistent: false }, () => scheduleAssetRefresh());
        watcher.on('error', (error) => {
          console.error('[dashboard] map asset manifest watcher error: ' + String(error && error.message ? error.message : error));
        });
        assetWatchers.push(watcher);
      } catch (error) {
        console.error('[dashboard] map asset manifest watcher unavailable: ' + String(error && error.message ? error.message : error));
      }
    }
  }

  function currentState() {
    return stateRef.state || {};
  }

  function flushState() {
    if (stateTimer) {
      clearTimeout(stateTimer);
      stateTimer = null;
    }
    const payload = pendingState || currentState();
    lastStateSentAt = Date.now();
    if (clients.size === 0) return;
    for (const res of clients) sendSse(res, 'state', payload);
  }

  function scheduleState(state, immediate = false) {
    stateRef.state = state;
    pendingState = state;
    if (clients.size === 0) return;
    const wait = immediate ? 0 : Math.max(0, stateThrottleMs - (Date.now() - lastStateSentAt));
    if (wait <= 0) flushState();
    else if (!stateTimer) stateTimer = setTimeout(flushState, wait);
  }

  function broadcastAlert(payload) {
    if (clients.size === 0) return;
    for (const res of clients) sendSse(res, 'alert', payload);
  }

  function broadcastLog(payload) {
    if (clients.size === 0) return;
    for (const res of clients) sendSse(res, 'log', payload);
  }

  function broadcastSnapshot() {
    const snapshot = currentState();
    for (const res of clients) sendSse(res, 'snapshot', snapshot);
  }

  function selfUrl() {
    return 'http://' + bindHost + ':' + actualPort + '/';
  }

  function broadcastBackend() {
    const payload = { followUrl: followBackend ? followBackend.url : null, follow: followBackend || null };
    for (const res of clients) {
      try { sendSse(res, 'backend', payload); } catch { clients.delete(res); }
    }
  }

  async function refreshDiscovery() {
    if (!dataDir) return null;
    if (discoveryBusy) return followBackend;
    discoveryBusy = true;
    try {
      const state = currentState();
      const self = {
        pid: selfPid,
        url: selfUrl(),
        runId: state.runId ? String(state.runId) : '',
        state: state.status ? String(state.status) : 'idle',
        startedAt: state.startedAt || null,
      };
      const opts = { dataDir, self };
      if (healthCheckOption !== undefined) opts.healthCheck = healthCheckOption;
      const found = await discoverFollowBackend(opts);
      const previous = JSON.stringify(followBackend || null);
      const next = JSON.stringify(found || null);
      if (previous !== next) {
        followBackend = found || null;
        broadcastBackend();
      }
      return followBackend;
    } catch {
      return followBackend;
    } finally {
      discoveryBusy = false;
    }
  }

  function startDiscovery() {
    if (!dataDir || discoveryTimer) return;
    discoveryTimer = setInterval(() => { refreshDiscovery(); }, discoveryIntervalMs);
    if (discoveryTimer.unref) discoveryTimer.unref();
    refreshDiscovery();
  }

  async function handleRequest(req, res) {
    let url;
    try {
      url = new URL(req.url, 'http://' + bindHost + ':' + actualPort);
    } catch {
      sendText(res, 400, 'bad request');
      return;
    }
    const pathname = decodeURIComponent(url.pathname);
    if (pathname === '/api/cpu-cap' && req.method === 'POST') {
      if (typeof onCpuCapChange !== 'function') {
        sendJson(res, 503, { ok: false, error: 'cpu cap control unavailable' });
        return;
      }
      let raw = '';
      try {
        raw = await readRequestBody(req, 4096);
      } catch (error) {
        if (error && error.code === 'BODY_TOO_LARGE') sendJson(res, 413, { ok: false, error: 'request body too large' });
        else sendJson(res, 400, { ok: false, error: String(error && error.message ? error.message : error) });
        return;
      }
      let parsed;
      try {
        parsed = raw ? JSON.parse(raw) : {};
      } catch {
        sendJson(res, 400, { ok: false, error: 'invalid json' });
        return;
      }
      const percent = parsed && typeof parsed === 'object' && Object.prototype.hasOwnProperty.call(parsed, 'percent') ? parsed.percent : parsed;
      try {
        const result = await Promise.resolve(onCpuCapChange(percent));
        if (result && result.ok) sendJson(res, 200, result);
        else sendJson(res, 400, result || { ok: false, error: 'invalid CPU cap' });
      } catch (error) {
        sendJson(res, 500, { ok: false, error: String(error && error.message ? error.message : error) });
      }
      return;
    }
    if (pathname === '/api/start' && req.method === 'POST') {
      if (typeof onStart !== 'function') {
        sendJson(res, 503, { ok: false, error: 'start control unavailable' });
        return;
      }
      try {
        await readRequestBody(req, 4096);
      } catch (error) {
        if (error && error.code === 'BODY_TOO_LARGE') sendJson(res, 413, { ok: false, error: 'request body too large' });
        else sendJson(res, 400, { ok: false, error: String(error && error.message ? error.message : error) });
        return;
      }
      try {
        const result = await Promise.resolve(onStart());
        if (result && result.ok) sendJson(res, 200, result);
        else sendJson(res, 409, result || { ok: false, error: 'cannot start' });
      } catch (error) {
        sendJson(res, 500, { ok: false, error: String(error && error.message ? error.message : error) });
      }
      return;
    }
    if (pathname === '/api/shutdown' && req.method === 'POST') {
      if (typeof onShutdown !== 'function') {
        sendJson(res, 503, { ok: false, error: 'shutdown control unavailable' });
        return;
      }
      try {
        await readRequestBody(req, 4096);
      } catch (error) {
        if (error && error.code === 'BODY_TOO_LARGE') sendJson(res, 413, { ok: false, error: 'request body too large' });
        else sendJson(res, 400, { ok: false, error: String(error && error.message ? error.message : error) });
        return;
      }
      sendJson(res, 200, { ok: true });
      setImmediate(() => { try { Promise.resolve(onShutdown()).catch(() => {}); } catch { /* ignore */ } });
      return;
    }
    if (req.method !== 'GET' && req.method !== 'HEAD' && !(pathname === '/api/ai/event' && req.method === 'POST')) {
      sendText(res, 405, 'method not allowed');
      return;
    }
    if (pathname === '/' || pathname === '/index.html') {
      try {
        const html = fs.readFileSync(pagePath, 'utf8');
        sendText(res, 200, html, 'text/html; charset=utf-8');
      } catch {
        sendText(res, 500, 'dashboard page missing');
      }
      return;
    }
    if (STATIC_FILES[pathname]) {
      try {
        const text = fs.readFileSync(path.join(toolsDir, STATIC_FILES[pathname].file), 'utf8');
        sendText(res, 200, text, STATIC_FILES[pathname].type);
      } catch {
        sendText(res, 404, 'asset missing');
      }
      return;
    }
    if (FONT_FILES[pathname]) {
      try {
        const bytes = fs.readFileSync(path.join(fontsDir, FONT_FILES[pathname].file));
        res.writeHead(200, {
          'Content-Type': FONT_FILES[pathname].type,
          'Cache-Control': 'public, max-age=3600',
          'Content-Length': bytes.length,
        });
        res.end(bytes);
      } catch {
        sendText(res, 404, 'font missing');
      }
      return;
    }
    if (pathname === '/favicon.ico') {
      try {
        const bytes = fs.readFileSync(path.join(toolsDir, 'test_dashboard_icon.ico'));
        res.writeHead(200, {
          'Content-Type': 'image/x-icon',
          'Cache-Control': 'public, max-age=3600',
          'Content-Length': bytes.length,
        });
        res.end(bytes);
      } catch {
        res.writeHead(204);
        res.end();
      }
      return;
    }
    if (pathname === '/api/map-assets') {
      const result = refreshMapAssets();
      if (result.ok) sendJson(res, 200, result.data);
      else sendJson(res, 500, { ok: false, error: result.error });
      return;
    }
    if (pathname === '/api/map-assets/stream') {
      res.writeHead(200, {
        'Content-Type': 'text/event-stream; charset=utf-8',
        'Cache-Control': 'no-cache, no-transform',
        'Connection': 'keep-alive',
        'X-Accel-Buffering': 'no',
      });
      res.write('retry: 1500\n\n');
      if (!latestAssets) refreshMapAssets();
      if (latestAssets) sendSse(res, 'map_assets', latestAssets);
      else sendSse(res, 'map_assets_error', { error: assetError || 'map asset scan unavailable', at: Date.now() });
      assetClients.add(res);
      req.on('close', () => {
        assetClients.delete(res);
      });
      return;
    }
    if (pathname === '/api/map-assets/image') {
      const assetPath = url.searchParams.get('path') || '';
      if (!latestAssets) refreshMapAssets();
      if (!assetPath || !latestAssetPaths.has(assetPath)) {
        sendJson(res, 404, { error: 'map asset not found' });
        return;
      }
      const assetsRoot = path.resolve(projectDir, 'assets');
      const fullPath = path.resolve(projectDir, assetPath.slice('res://'.length));
      if (!fullPath.startsWith(assetsRoot + path.sep)) {
        sendJson(res, 404, { error: 'map asset not found' });
        return;
      }
      try {
        const bytes = fs.readFileSync(fullPath);
        const ext = path.extname(fullPath).toLowerCase();
        const type = ext === '.png' ? 'image/png' : ext === '.jpg' || ext === '.jpeg' ? 'image/jpeg' : ext === '.webp' ? 'image/webp' : 'application/octet-stream';
        res.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-store', 'Content-Length': bytes.length });
        res.end(bytes);
      } catch {
        sendJson(res, 404, { error: 'map asset unreadable' });
      }
      return;
    }
    if (pathname === '/api/ai/health') {
      const state = aiStore.getState();
      sendJson(res, 200, {
        ok: true,
        service: 'ai-dashboard',
        currentBattleId: state.currentBattleId,
        liveBattleId: state.liveBattleId,
        battles: state.battles.length,
        now: Date.now(),
      });
      return;
    }
    if (pathname === '/api/ai/state') {
      sendJson(res, 200, aiStore.getState());
      return;
    }
    if (pathname === '/api/ai/battles') {
      sendJson(res, 200, { ok: true, battles: aiStore.listBattles() });
      return;
    }
    if (pathname.startsWith('/api/ai/battles/')) {
      const battleId = pathname.slice('/api/ai/battles/'.length);
      if (!/^[A-Za-z0-9._-]{1,120}$/.test(battleId)) {
        sendJson(res, 400, { ok: false, code: 'invalid_battle_id', error: 'invalid battle id' });
        return;
      }
      const battle = aiStore.getBattle(battleId);
      if (!battle) sendJson(res, 404, { ok: false, code: 'battle_not_found', error: 'battle not found' });
      else sendJson(res, 200, { ok: true, battle });
      return;
    }
    if (pathname === '/api/ai/stream') {
      res.writeHead(200, {
        'Content-Type': 'text/event-stream; charset=utf-8',
        'Cache-Control': 'no-cache, no-transform',
        'Connection': 'keep-alive',
        'X-Accel-Buffering': 'no',
      });
      res.write('retry: 1500\n\n');
      sendSse(res, 'ai_snapshot', aiStore.getState());
      aiClients.add(res);
      req.on('close', () => { aiClients.delete(res); });
      return;
    }
    if (pathname === '/api/ai/event') {
      if (req.method !== 'POST') {
        sendJson(res, 405, { ok: false, code: 'method_not_allowed', error: 'POST required' });
        return;
      }
      let rawText = '';
      try {
        rawText = await readRequestBody(req, 512 * 1024);
      } catch (error) {
        if (error && error.code === 'BODY_TOO_LARGE') sendJson(res, 413, { ok: false, code: 'body_too_large', error: 'request body too large' });
        else sendJson(res, 400, { ok: false, code: 'body_read_failed', error: String(error && error.message ? error.message : error) });
        return;
      }
      let rawEvent = null;
      try {
        rawEvent = JSON.parse(rawText);
      } catch {
        sendJson(res, 400, { ok: false, code: 'invalid_json', error: 'invalid json' });
        return;
      }
      let result;
      try {
        result = aiStore.ingest(rawEvent);
      } catch (error) {
        sendJson(res, 500, { ok: false, code: 'ingest_failed', error: String(error && error.message ? error.message : error) });
        return;
      }
      if (!result || !result.ok) {
        const code = result && result.code ? result.code : 'ingest_failed';
        let status = 400;
        if (code === 'event_limit') status = 413;
        else if (code === 'battle_not_found' || code === 'action_not_found') status = 409;
        sendJson(res, status, { ok: false, code, error: (result && result.error) || 'invalid ai event' });
        return;
      }
      if (result.type === 'battle_start') {
        const state = aiStore.getState();
        broadcastAi('ai_battle', { battle: result.battle, currentBattleId: state.currentBattleId, liveBattleId: state.liveBattleId });
      } else if (result.type === 'battle_end') {
        broadcastAi('ai_battle_end', {
          battleId: result.battleId,
          endedAt: result.battle ? result.battle.endedAt : null,
          result: result.battle ? result.battle.result : '',
        });
      } else {
        broadcastAi('ai_event', { battleId: result.battleId, entry: result.entry, updated: Boolean(result.updated) });
      }
      sendJson(res, 200, {
        ok: true,
        type: result.type,
        battleId: result.battleId,
        entryId: result.entry ? result.entry.id : null,
        created: Boolean(result.created),
        updated: Boolean(result.updated),
        persisted: Boolean(result.persisted),
      });
      return;
    }
    if (pathname === '/api/discover') {
      const found = await refreshDiscovery();
      sendJson(res, 200, {
        ok: true,
        followUrl: found ? found.url : null,
        follow: found || null,
      });
      return;
    }
    if (pathname === '/api/instance') {
      const state = currentState();
      sendJson(res, 200, {
        ok: true,
        pid: process.pid,
        runId: state.runId || null,
        state: state.status === 'running' ? 'running' : state.status === 'idle' ? 'idle' : (state.status ? 'finished' : 'starting'),
        status: state.status || 'starting',
        port: actualPort,
        url: 'http://' + bindHost + ':' + actualPort + '/',
        startedAt: state.startedAt || null,
        finishedAt: state.finishedAt || null,
        alertsCount: Array.isArray(state.alerts) ? state.alerts.length : 0,
        followUrl: followBackend ? followBackend.url : null,
        followRunId: followBackend ? followBackend.runId : null,
        followState: followBackend ? followBackend.state : null,
        follow: followBackend || null,
        clients: clients.size,
        now: Date.now(),
      });
      return;
    }
    if (pathname === '/api/alerts') {
      const state = currentState();
      sendJson(res, 200, { alerts: Array.isArray(state.alerts) ? state.alerts : [] });
      return;
    }
    if (pathname === '/api/health') {
      const state = currentState();
      sendJson(res, 200, {
        ok: true,
        status: state.status || 'starting',
        runId: state.runId || null,
        port: actualPort,
        clients: clients.size,
        now: Date.now(),
      });
      return;
    }
    if (pathname === '/api/state') {
      sendJson(res, 200, currentState());
      return;
    }
    if (pathname === '/api/stream') {
      res.writeHead(200, {
        'Content-Type': 'text/event-stream; charset=utf-8',
        'Cache-Control': 'no-cache, no-transform',
        'Connection': 'keep-alive',
        'X-Accel-Buffering': 'no',
      });
      res.write('retry: 1500\n\n');
      sendSse(res, 'snapshot', currentState());
      if (followBackend) sendSse(res, 'backend', { followUrl: followBackend.url, follow: followBackend });
      clients.add(res);
      req.on('close', () => {
        clients.delete(res);
      });
      return;
    }
    if (pathname === '/api/history') {
      try {
        const runs = onHistoryList ? await Promise.resolve(onHistoryList()) : [];
        sendJson(res, 200, { runs: runs || [] });
      } catch (error) {
        sendJson(res, 500, { error: String(error && error.message ? error.message : error) });
      }
      return;
    }
    if (pathname.startsWith('/api/history/')) {
      const runId = pathname.slice('/api/history/'.length);
      if (!/^[A-Za-z0-9._-]+$/.test(runId)) {
        sendJson(res, 400, { error: 'invalid run id' });
        return;
      }
      try {
        const run = onHistoryRun ? await Promise.resolve(onHistoryRun(runId)) : null;
        if (!run) sendJson(res, 404, { error: 'run not found' });
        else sendJson(res, 200, run);
      } catch (error) {
        sendJson(res, 500, { error: String(error && error.message ? error.message : error) });
      }
      return;
    }
    if (pathname === '/api/logs') {
      const taskId = url.searchParams.get('task') || '';
      const runId = url.searchParams.get('run') || 'current';
      if (!taskId) {
        sendJson(res, 400, { error: 'missing task' });
        return;
      }
      try {
        const payload = onLogs ? await Promise.resolve(onLogs(runId, taskId)) : null;
        if (!payload) {
          sendJson(res, 404, { error: 'log not found', taskId, run: runId });
          return;
        }
        if (typeof payload === 'string') {
          const lines = payload.split(/\r?\n/);
          sendJson(res, 200, { taskId, run: runId, text: payload, lines });
        } else {
          sendJson(res, 200, {
            taskId,
            run: runId,
            text: payload.text || (Array.isArray(payload.lines) ? payload.lines.join('\n') : ''),
            lines: Array.isArray(payload.lines) ? payload.lines : String(payload.text || '').split(/\r?\n/),
          });
        }
      } catch (error) {
        sendJson(res, 500, { error: String(error && error.message ? error.message : error) });
      }
      return;
    }
    sendText(res, 404, 'not found');
  }

  const server = http.createServer((req, res) => {
    Promise.resolve(handleRequest(req, res)).catch((error) => {
      try {
        sendJson(res, 500, { error: String(error && error.message ? error.message : error) });
      } catch {
        // ignore
      }
    });
  });

  let lastError = null;
  const startPort = requestedPort === 0 ? 0 : Math.max(0, requestedPort);
  const attempts = requestedPort === 0 ? 1 : scan + 1;
  for (let i = 0; i < attempts; i += 1) {
    const candidate = requestedPort === 0 ? 0 : startPort + i;
    try {
      await listenOnce(server, candidate, bindHost);
      const address = server.address();
      actualPort = typeof address === 'object' && address ? address.port : candidate;
      lastError = null;
      break;
    } catch (error) {
      lastError = error;
      if (error && error.code === 'EADDRINUSE' && i < attempts - 1) continue;
      throw error;
    }
  }
  if (lastError) throw lastError;

  heartbeatTimer = setInterval(() => {
    for (const res of clients) {
      try {
        res.write(': ping\n\n');
      } catch {
        clients.delete(res);
      }
    }
    for (const res of assetClients) {
      try {
        res.write(': ping\n\n');
      } catch {
        assetClients.delete(res);
      }
    }
    for (const res of aiClients) {
      try {
        res.write(': ping\n\n');
      } catch {
        aiClients.delete(res);
      }
    }
  }, heartbeatMs);
  if (heartbeatTimer.unref) heartbeatTimer.unref();
  refreshMapAssets();
  watchMapAssetSources();
  startDiscovery();

  return {
    port: actualPort,
    host: bindHost,
    url: 'http://' + bindHost + ':' + actualPort + '/',
    updateState: scheduleState,
    broadcastAlert,
    broadcastLog,
    broadcastSnapshot,
    flushState,
    discover: refreshDiscovery,
    followBackend: () => followBackend,
    aiStore,
    clientsCount: () => clients.size,
    async close() {
      if (closing) return;
      closing = true;
      if (stateTimer) clearTimeout(stateTimer);
      if (assetRefreshTimer) clearTimeout(assetRefreshTimer);
      if (discoveryTimer) { clearInterval(discoveryTimer); discoveryTimer = null; }
      if (heartbeatTimer) clearInterval(heartbeatTimer);
      for (const res of aiClients) {
        try { res.end(); } catch { /* ignore */ }
      }
      aiClients.clear();
      for (const watcher of assetWatchers) {
        try { watcher.close(); } catch { /* ignore */ }
      }
      assetWatchers.length = 0;
      for (const res of assetClients) {
        try { res.end(); } catch { /* ignore */ }
      }
      assetClients.clear();
      for (const res of clients) {
        try {
          res.end();
        } catch {
          // ignore
        }
      }
      clients.clear();
      await new Promise((resolve) => {
        try {
          server.close(() => resolve());
        } catch {
          resolve();
        }
        if (server.closeAllConnections) {
          try {
            server.closeAllConnections();
          } catch {
            // ignore
          }
        }
        setTimeout(resolve, 500);
      });
    },
  };
}
