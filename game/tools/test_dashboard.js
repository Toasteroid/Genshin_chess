(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var liveState = null;
  var viewState = null;
  var archivedRunId = null;
  var liveRunId = null;
  var eventSource = null;
  var pollTimer = null;
  var renderTimer = null;
  var historyRuns = [];
  var selectedSuite = null;
  var selectedTaskId = null;
  var drawerLogTaskKey = null;
  var currentFilter = 'all';
  var currentSort = 'default';
  var currentSearch = '';
  var logCache = new Map();
  var lastFocus = null;
  var historyRefreshTimer = null;
  var capPendingValue = null;
  var capPostTimer = null;
  var capPostError = null;
  var capErrorTimer = null;
  var liveAlerts = [];
  var alertsDismissedSeq = 0;
  var notifiedAlertSeqs = {};
  var startRequestInFlight = false;
  var currentView = 'test';
  var followRedirecting = false;
  var firstSnapshotSeen = false;
  var pollTick = 0;
  var autoSwitchNoticeTimer = null;

  function cleanText(value) {
    return String(value === undefined || value === null ? '' : value)
      .split(String.fromCharCode(183)).join('，')
      .split('|').join('，');
  }

  function el(tag, className, text) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined && text !== null) node.textContent = cleanText(text);
    return node;
  }

  function setText(id, text) {
    var node = $(id);
    if (node) node.textContent = cleanText(text === undefined || text === null ? '' : text);
  }

  function setKpi(id, main, unit, tone) {
    var node = $(id);
    if (!node) return;
    node.textContent = '';
    node.appendChild(document.createTextNode(cleanText(main)));
    if (unit !== undefined && unit !== null && unit !== '') node.appendChild(el('small', '', unit));
    if (tone) node.className = 'kpi-value ' + tone;
  }

  function round1(v) { return Math.round(Number(v) * 10) / 10; }

  function fmtDuration(sec) {
    if (sec === null || sec === undefined || Number.isNaN(Number(sec))) return '—';
    var s = Math.max(0, Number(sec));
    if (s < 60) return s.toFixed(1) + 's';
    var m = Math.floor(s / 60);
    var rem = Math.floor(s % 60);
    return m + 'm ' + String(rem).padStart(2, '0') + 's';
  }

  function fmtElapsed(sec) {
    if (sec === null || sec === undefined || Number.isNaN(Number(sec))) return '—';
    var s = Math.max(0, Math.floor(Number(sec)));
    var h = Math.floor(s / 3600);
    var m = Math.floor((s % 3600) / 60);
    var r = s % 60;
    if (h > 0) return h + ':' + String(m).padStart(2, '0') + ':' + String(r).padStart(2, '0');
    return m + ':' + String(r).padStart(2, '0');
  }

  function fmtClock(ms) {
    if (!ms) return '—';
    var d = new Date(Number(ms));
    if (Number.isNaN(d.getTime())) return '—';
    var pad = function (n) { return String(n).padStart(2, '0'); };
    return pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds());
  }

  function fmtDateTime(ms) {
    if (!ms) return '—';
    var d = new Date(Number(ms));
    if (Number.isNaN(d.getTime())) return '—';
    var pad = function (n) { return String(n).padStart(2, '0'); };
    return (d.getMonth() + 1) + '/' + d.getDate() + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes());
  }

  function shortSuite(name) {
    return String(name || '').replace(/\.gd$/, '');
  }

  function statusText(status) {
    var map = {
      running: '运行中', passed: '全部通过', failed: '存在失败', error: '异常',
      waiting: '等待中', pending: '待执行', skipped: '已跳过', timeout: '超时',
      idle: '等待开始', starting: '正在启动',
    };
    return map[status] || status || '未知';
  }

  function reasonText(reason) {
    var map = {
      startup: '启动采样', startup_load: '启动外部负载预留', steady: '负载平稳',
      cpu_underutilized: 'CPU 有余量，上调并发', cpu_saturated: 'CPU 接近饱和，保持并发',
      memory_high: '内存高压，降档', memory_pressure: '内存偏紧，降档', fixed: '固定并发',
      cpu_cap_hold: '达到 CPU 上限，停止派发新任务', cpu_cap_recovered: '低于滞回阈值，解除暂停',
      cpu_cap_ramp: '低于滞回阈值，逐步恢复并发', cpu_cap_steady: 'CPU 上限生效，保持派发窗口',
    };
    return map[reason] || reason || '—';
  }

  function setConnection(kind, text) {
    var box = $('connState');
    var label = $('connText');
    if (!box || !label) return;
    box.className = 'conn ' + (kind || '');
    label.textContent = text || (kind === 'connected' ? '已连接' : kind === 'reconnecting' ? '重连中' : kind === 'done' ? '已结束' : '连接中');
  }

  function scheduleRender() {
    if (renderTimer) return;
    renderTimer = setTimeout(function () {
      renderTimer = null;
      render();
    }, 60);
  }

  function currentState() {
    return viewState || liveState;
  }

  function isArchived() {
    return Boolean(archivedRunId);
  }

  function followNewBackend(url) {
    if (!url || followRedirecting) return false;
    try {
      var target = new URL(url, location.href);
      if (target.origin === location.origin) return false;
      followRedirecting = true;
      try { location.replace(target.href); } catch (err) { window.location.href = target.href; }
      return true;
    } catch (err) {
      return false;
    }
  }

  function discoverBackend() {
    return fetch('/api/discover', { cache: 'no-store' })
      .then(function (res) { if (!res.ok) throw new Error('discover ' + res.status); return res.json(); })
      .then(function (data) {
        if (data && data.followUrl) followNewBackend(data.followUrl);
        return data;
      })
      .catch(function () { return null; });
  }

  function autoFollowRunningTest() {
    if (archivedRunId) {
      goLive();
    } else {
      selectedSuite = null;
      selectedTaskId = null;
      drawerLogTaskKey = null;
      logCache.clear();
      resetCapPending();
      closeDrawer();
      viewState = liveState;
      var select = $('historySelect');
      if (select) select.value = 'live';
    }
    if (currentView !== 'test') applyView('test');
    scheduleRender();
    setStartHint('检测到新测试，已切换到实时运行', false);
    if (autoSwitchNoticeTimer) clearTimeout(autoSwitchNoticeTimer);
    autoSwitchNoticeTimer = setTimeout(function () {
      autoSwitchNoticeTimer = null;
      setStartHint('', false);
    }, 5000);
  }

  function updateStateFromServer(snapshot) {
    if (!snapshot || typeof snapshot !== 'object') return;
    var incomingRunId = snapshot.runId ? String(snapshot.runId) : '';
    var incomingStatus = snapshot.status ? String(snapshot.status) : '';
    var incomingStartedAt = snapshot.startedAt || null;
    var previousStatus = liveState && liveState.status ? String(liveState.status) : '';
    var previousRunId = liveRunId ? String(liveRunId) : '';
    var previousStartedAt = liveState ? (liveState.startedAt || null) : null;
    var newRun = false;
    if (firstSnapshotSeen) {
      if (incomingRunId && previousRunId && incomingRunId !== previousRunId) {
        newRun = true;
      } else if ((incomingStatus === 'running' || incomingStatus === 'starting') && previousStatus !== 'running' && previousStatus !== 'starting') {
        newRun = true;
      } else if ((incomingStatus === 'running' || incomingStatus === 'starting') && incomingStartedAt && previousStartedAt && incomingStartedAt !== previousStartedAt) {
        newRun = true;
      }
    }
    if (incomingRunId && liveRunId && incomingRunId !== liveRunId) resetLiveAlerts();
    liveState = snapshot;
    if (incomingRunId) liveRunId = snapshot.runId;
    if (Array.isArray(snapshot.alerts)) setLiveAlerts(snapshot.alerts);
    firstSnapshotSeen = true;
    if (!isArchived()) {
      viewState = liveState;
      scheduleRender();
    }
    if (newRun) {
      autoFollowRunningTest();
      scheduleHistoryRefresh();
    }
    if (snapshot.status && snapshot.status !== 'running') {
      scheduleHistoryRefresh();
    }
  }

  function resetLiveAlerts() {
    liveAlerts = [];
    alertsDismissedSeq = 0;
    notifiedAlertSeqs = {};
  }

  function setLiveAlerts(list) {
    var merged = liveAlerts.slice();
    for (var i = 0; i < list.length; i += 1) {
      var a = list[i];
      if (!a || typeof a !== 'object') continue;
      var seq = Number(a.seq) || 0;
      var exists = false;
      for (var j = 0; j < merged.length; j += 1) {
        if ((Number(merged[j].seq) || 0) === seq && String(merged[j].id || '') === String(a.id || '')) { exists = true; break; }
      }
      if (!exists) merged.push(a);
    }
    merged.sort(function (x, y) { return (Number(x.seq) || 0) - (Number(y.seq) || 0); });
    if (merged.length > 200) merged = merged.slice(merged.length - 200);
    liveAlerts = merged;
    if (liveState) liveState.alerts = liveAlerts.slice();
  }

  function mergeLiveAlert(alert) {
    if (!alert || typeof alert !== 'object') return;
    var seq = Number(alert.seq) || 0;
    for (var i = 0; i < liveAlerts.length; i += 1) {
      if ((Number(liveAlerts[i].seq) || 0) === seq) return;
    }
    liveAlerts.push(alert);
    liveAlerts.sort(function (x, y) { return (Number(x.seq) || 0) - (Number(y.seq) || 0); });
    if (liveAlerts.length > 200) liveAlerts.shift();
    if (liveState) liveState.alerts = liveAlerts.slice();
  }

  function alertsForState(s) {
    if (!s) return [];
    if (!isArchived()) return liveAlerts.slice();
    return Array.isArray(s.alerts) ? s.alerts.slice() : [];
  }

  function alertLevelText(level) {
    if (level === 'fatal') return '致命';
    if (level === 'error') return '错误';
    if (level === 'warning') return '预警';
    return '提醒';
  }

  function handleLiveAlert(alert) {
    mergeLiveAlert(alert);
    scheduleRender();
    notifyBrowser(alert);
  }

  function notifyBrowser(alert) {
    if (!alert || archivedRunId) return;
    if (typeof Notification === 'undefined' || Notification.permission !== 'granted') return;
    var seq = Number(alert.seq) || 0;
    if (notifiedAlertSeqs[seq]) return;
    notifiedAlertSeqs[seq] = true;
    try {
      var n = new Notification(String(alert.title || '测试调度台警报'), {
        body: String(alert.message || ''),
        tag: 'gmat-alert-' + String(alert.id || seq),
      });
      n.onclick = function () { try { window.focus(); n.close(); } catch (err) { /* ignore */ } };
    } catch (err) { /* browser may block notifications */ }
  }

  function updateNotifyButton() {
    var btn = $('notifyBtn');
    if (!btn) return;
    if (typeof Notification === 'undefined') { btn.hidden = true; return; }
    btn.hidden = false;
    if (Notification.permission === 'granted') {
      btn.textContent = cleanText('桌面通知已开启');
      btn.disabled = true;
    } else if (Notification.permission === 'denied') {
      btn.textContent = cleanText('桌面通知被拒绝');
      btn.disabled = true;
    } else {
      btn.textContent = cleanText('开启桌面通知');
      btn.disabled = false;
    }
  }

  function fetchStateOnce() {
    return fetch('/api/state', { cache: 'no-store' })
      .then(function (res) { if (!res.ok) throw new Error('state ' + res.status); return res.json(); })
      .then(function (data) {
        updateStateFromServer(data);
        if (!isArchived()) setConnection('connected', '已连接');
        if (data && data.status && data.status !== 'running') setConnection('done', '运行结束');
        return data;
      })
      .catch(function () { return null; });
  }

  function stopPolling() {
    if (pollTimer) {
      clearInterval(pollTimer);
      pollTimer = null;
    }
  }

  function startPolling() {
    if (pollTimer) return;
    pollTimer = setInterval(function () {
      fetchStateOnce();
      pollTick += 1;
      if (pollTick % 3 === 0) discoverBackend();
    }, 1300);
  }

  function connectStream() {
    if (typeof EventSource === 'undefined') {
      startPolling();
      return;
    }
    if (eventSource) {
      try { eventSource.close(); } catch (err) { /* ignore */ }
    }
    eventSource = new EventSource('/api/stream');
    eventSource.addEventListener('snapshot', function (event) {
      stopPolling();
      setConnection('connected', '已连接');
      try { updateStateFromServer(JSON.parse(event.data)); } catch (err) { /* ignore */ }
    });
    eventSource.addEventListener('state', function (event) {
      stopPolling();
      setConnection('connected', '已连接');
      try { updateStateFromServer(JSON.parse(event.data)); } catch (err) { /* ignore */ }
    });
    eventSource.addEventListener('log', function (event) {
      try { handleLiveLog(JSON.parse(event.data)); } catch (err) { /* ignore */ }
    });
    eventSource.addEventListener('alert', function (event) {
      try { handleLiveAlert(JSON.parse(event.data)); } catch (err) { /* ignore */ }
    });
    eventSource.addEventListener('backend', function (event) {
      try {
        var payload = JSON.parse(event.data);
        if (payload && payload.followUrl) followNewBackend(payload.followUrl);
      } catch (err) { /* ignore */ }
    });
    eventSource.onopen = function () {
      stopPolling();
      setConnection('connected', '已连接');
      discoverBackend();
    };
    eventSource.onerror = function () {
      stopPolling();
      setConnection('reconnecting', '重连中');
      startPolling();
    };
  }

  function scheduleHistoryRefresh() {
    if (historyRefreshTimer) return;
    historyRefreshTimer = setTimeout(function () {
      historyRefreshTimer = null;
      loadHistory();
    }, 500);
  }

  function loadHistory() {
    return fetch('/api/history', { cache: 'no-store' })
      .then(function (res) { if (!res.ok) throw new Error('history ' + res.status); return res.json(); })
      .then(function (data) {
        historyRuns = Array.isArray(data.runs) ? data.runs : [];
        renderHistoryOptions();
      })
      .catch(function () { /* history is optional */ });
  }

  function renderHistoryOptions() {
    var select = $('historySelect');
    if (!select) return;
    var desired = archivedRunId || 'live';
    select.textContent = '';
    var liveOpt = el('option', '', '实时运行');
    liveOpt.value = 'live';
    select.appendChild(liveOpt);
    for (var i = 0; i < historyRuns.length; i += 1) {
      var run = historyRuns[i];
      var timeLabel = fmtDateTime(run.startedAt || run.finishedAt);
      var statusLabel = statusText(run.status);
      var failLabel = run.failureCount ? '，' + run.failureCount + ' 失败' : '';
      var wallLabel = run.wallSeconds ? '，' + fmtDuration(run.wallSeconds) : '';
      var opt = el('option', '', timeLabel + '，' + statusLabel + failLabel + wallLabel);
      opt.value = run.runId;
      select.appendChild(opt);
    }
    if (desired !== 'live' && !historyRuns.some(function (r) { return r.runId === desired; })) {
      var missing = el('option', '', '历史 ' + desired);
      missing.value = desired;
      select.appendChild(missing);
    }
    select.value = desired;
  }

  function resetCapPending() {
    if (capPostTimer) { clearTimeout(capPostTimer); capPostTimer = null; }
    if (capErrorTimer) { clearTimeout(capErrorTimer); capErrorTimer = null; }
    capPendingValue = null;
    capPostError = null;
  }

  function viewHistory(runId) {
    if (!runId || runId === 'live') { goLive(); return; }
    resetCapPending();
    fetch('/api/history/' + encodeURIComponent(runId), { cache: 'no-store' })
      .then(function (res) { if (!res.ok) throw new Error('run ' + res.status); return res.json(); })
      .then(function (data) {
        archivedRunId = runId;
        viewState = data;
        selectedSuite = null;
        selectedTaskId = null;
        drawerLogTaskKey = null;
        logCache.clear();
        closeDrawer();
        var select = $('historySelect');
        if (select) select.value = runId;
        render();
      })
      .catch(function () {
        var select = $('historySelect');
        if (select) select.value = archivedRunId || 'live';
      });
  }

  function goLive() {
    archivedRunId = null;
    selectedSuite = null;
    selectedTaskId = null;
    drawerLogTaskKey = null;
    resetCapPending();
    logCache.clear();
    closeDrawer();
    viewState = liveState;
    var select = $('historySelect');
    if (select) select.value = 'live';
    render();
  }

  function setStartHint(text, isError) {
    var node = $('startHint');
    if (!node) return;
    node.textContent = cleanText(text || '');
    node.className = 'start-hint' + (isError ? ' error' : '');
  }

  function renderStartButton(s) {
    var btn = $('startBtn');
    if (!btn) return;
    if (isArchived()) { btn.hidden = true; return; }
    btn.hidden = false;
    var status = s && s.status ? s.status : 'idle';
    if (startRequestInFlight) {
      btn.disabled = true;
      btn.textContent = '正在启动…';
      return;
    }
    if (status === 'running' || status === 'starting') {
      btn.disabled = true;
      btn.textContent = status === 'starting' ? '正在启动…' : '测试运行中';
      return;
    }
    btn.disabled = false;
    btn.textContent = (status === 'passed' || status === 'failed' || status === 'error') ? '重新运行' : '开始测试';
  }

  function waitForRestart() {
    var deadline = Date.now() + 20000;
    function retry() {
      if (Date.now() > deadline) {
        startRequestInFlight = false;
        setStartHint('重启超时，请重新打开工具或刷新页面。', true);
        scheduleRender();
        return;
      }
      setTimeout(probe, 350);
    }
    function probe() {
      fetch('/api/health', { cache: 'no-store' }).then(function (res) { return res.json(); }).then(function (data) {
        if (data && data.ok) { window.location.reload(); return; }
        retry();
      }).catch(retry);
    }
    setTimeout(probe, 400);
  }

  function startRun() {
    if (startRequestInFlight) return;
    var s = liveState || {};
    if (s.status === 'running' || s.status === 'starting') return;
    startRequestInFlight = true;
    setStartHint('正在启动测试…');
    scheduleRender();
    fetch('/api/start', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })
      .then(function (res) {
        return res.json().then(function (data) { return { ok: res.ok, data: data || {} }; });
      })
      .then(function (result) {
        var data = result.data || {};
        if (data.redirectUrl) {
          setStartHint('检测到已有测试正在运行，正在打开已有看板…');
          window.location.href = data.redirectUrl;
          return;
        }
        if (data.restarting) {
          setStartHint('调度器正在重启，准备重新运行…');
          waitForRestart();
          return;
        }
        if (result.ok && data.ok) {
          startRequestInFlight = false;
          setStartHint(data.alreadyRunning ? '测试正在运行。' : (data.started ? '已开始测试。' : ''));
          fetchStateOnce().then(function () { scheduleRender(); });
          scheduleRender();
          return;
        }
        startRequestInFlight = false;
        setStartHint(data.error || '开始测试失败，请稍后重试。', true);
        scheduleRender();
      })
      .catch(function () {
        startRequestInFlight = false;
        setStartHint('无法连接调度器，请确认后台仍在运行。', true);
        scheduleRender();
      });
  }

  function renderHeader(s) {
    var status = s.status || 'running';
    var badge = $('runStatus');
    var statusTextNode = $('runStatusText');
    if (badge) {
      var cls = status === 'passed' ? 'passed' : status === 'failed' || status === 'error' ? 'failed' : (status === 'idle' ? 'idle' : 'running');
      badge.className = 'badge status-' + cls;
      if (statusTextNode) statusTextNode.textContent = isArchived() ? '历史回看，' + statusText(status) : statusText(status);
    }
    var git = s.git || {};
    setText('metaCommit', (git.commit || '—') + (git.dirty ? ' *' : ''));
    setText('metaBranch', git.branch || '—');
    setText('metaStarted', fmtClock(s.startedAt));
    var elapsed = 0;
    if (status === 'running') elapsed = Math.max(0, (Date.now() - (Number(s.startedAt) || Date.now())) / 1000);
    else elapsed = Number(s.totalSeconds || s.wallSeconds || 0);
    setText('elapsed', fmtElapsed(elapsed));
    var banner = $('archivedBanner');
    var liveBtn = $('liveBtn');
    if (banner) banner.hidden = !isArchived();
    if (liveBtn) liveBtn.hidden = !isArchived();
    if (banner && isArchived()) {
      setText('archivedText', '历史回看，' + archivedRunId + '，' + statusText(status) + '，只读（实时流不会覆盖当前视图）');
    }
    setText('footerUrl', location.origin && location.protocol !== 'file:' ? location.origin + '/' : '未通过 HTTP 打开');
    setText('footerDataDir', s.dataDir || '历史未启用');
    setText('footerVersion', s.schedulerVersion ? 'v' + s.schedulerVersion : '—');
    setText('footerUpdated', fmtClock(s.finishedAt || Date.now()));
  }

  function computeProgress(s) {
    var suites = Array.isArray(s.suites) ? s.suites : [];
    var tasks = Array.isArray(s.tasks) ? s.tasks : [];
    var progress = s.progress || {};
    var totalSuites = Number(progress.totalSuites);
    if (!Number.isFinite(totalSuites)) totalSuites = suites.length;
    var doneSuites = Number(progress.doneSuites);
    if (!Number.isFinite(doneSuites)) doneSuites = suites.filter(function (x) { return x.status === 'passed' || x.status === 'failed'; }).length;
    var totalTasks = Number(progress.totalTasks);
    if (!Number.isFinite(totalTasks)) totalTasks = tasks.length;
    var doneTasks = Number(progress.doneTasks);
    if (!Number.isFinite(doneTasks)) doneTasks = tasks.filter(function (x) { return x.status === 'passed' || x.status === 'failed' || x.status === 'timeout'; }).length;
    return { totalSuites: totalSuites, doneSuites: doneSuites, totalTasks: totalTasks, doneTasks: doneTasks, suites: suites, tasks: tasks };
  }

  function capStateLabel(state) {
    var map = {
      disabled: '不限制', open: '上限生效', holding: '超限，暂停派发', recovering: '恢复中',
      ramping: '恢复中，逐步加并发', pending: '保存中…', archived: '历史快照，只读', error: '设置失败',
    };
    return map[state] || '上限生效';
  }

  function updateCapDisplay(percent, state) {
    setText('cpuCapValue', percent + '%');
    var badge = $('cpuCapState');
    if (badge) {
      badge.textContent = capStateLabel(state);
      badge.className = 'cap-state ' + (state || 'open');
    }
  }

  function postCpuCap(value) {
    if (isArchived()) return;
    var targetValue = Math.round(Number(value) || 100);
    fetch('/api/cpu-cap', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ percent: targetValue }),
    })
      .then(function (res) {
        return res.json().then(function (data) { return { ok: res.ok, data: data }; });
      })
      .then(function (result) {
        if (!result.ok || !result.data || !result.data.ok) {
          throw new Error(result.data && result.data.error ? result.data.error : 'rejected');
        }
        capPostError = null;
        if (capErrorTimer) { clearTimeout(capErrorTimer); capErrorTimer = null; }
        capPendingValue = null;
        fetchStateOnce();
        scheduleRender();
      })
      .catch(function (error) {
        capPostError = String(error && error.message ? error.message : error);
        capPendingValue = null;
        if (capErrorTimer) clearTimeout(capErrorTimer);
        capErrorTimer = setTimeout(function () {
          capErrorTimer = null;
          capPostError = null;
          scheduleRender();
        }, 3600);
        updateCapDisplay(targetValue, 'error');
        fetchStateOnce();
        scheduleRender();
      });
  }

  function renderOverview(s) {
    var p = computeProgress(s);
    var status = s.status || 'running';
    var pct = p.totalSuites > 0 ? Math.min(100, Math.round((p.doneSuites / p.totalSuites) * 100)) : (status === 'passed' ? 100 : 0);
    var ring = $('progressRing');
    if (ring) ring.style.setProperty('--pct', String(pct));
    setText('progressPct', pct);
    setText('doneSuites', p.doneSuites);
    setText('totalSuites', p.totalSuites);
    setText('doneTasks', p.doneTasks);
    setText('totalTasks', p.totalTasks);
    var bar = $('progressBar');
    if (bar) {
      bar.setAttribute('aria-valuenow', String(pct));
      var fill = bar.querySelector('i');
      if (fill) fill.style.width = pct + '%';
    }
    var elapsed = status === 'running' ? Math.max(0, (Date.now() - (Number(s.startedAt) || Date.now())) / 1000) : Number(s.totalSeconds || s.wallSeconds || 0);
    var wall = s.summary && s.summary.wall !== undefined ? s.summary.wall : s.wallSeconds;
    setText('elapsedValue', fmtElapsed(elapsed));
    setText('totalWall', status === 'running' || status === 'idle' ? '—' : fmtDuration(wall));
    setText('etaValue', status === 'running' ? fmtDuration(s.etaSeconds) : '—');
    var active = s.concurrency && s.concurrency.active !== undefined ? s.concurrency.active : p.tasks.filter(function (t) { return t.status === 'running'; }).length;
    var target = s.concurrency && s.concurrency.target !== undefined ? s.concurrency.target : 0;
    var runningSuites = p.suites.filter(function (x) { return x.status === 'running'; }).length;
    var sub = '并发 ' + active + '/' + target + '，运行中套件 ' + runningSuites + '，' + (s.archived ? '历史运行' : status === 'running' ? '实时调度中' : status === 'idle' ? '等待手动开始测试' : '运行已结束');
    if (isArchived()) sub = '历史回看，' + statusText(status) + '，并发目标 ' + target;
    setText('progressSub', sub);

    var failCount = Array.isArray(s.failures) ? s.failures.length : 0;
    var checks = s.summary && s.summary.total !== undefined ? s.summary.total : p.suites.reduce(function (acc, x) { return acc + (Number(x.checks) || 0); }, 0);
    var slowList = Array.isArray(s.slowOver10) ? s.slowOver10 : [];
    var slowCount = slowList.length;
    if (!slowCount && status === 'running') slowCount = p.tasks.filter(function (t) { return Number(t.durationSeconds) >= 10; }).length;
    var shardableCount = p.suites.filter(function (x) { return Number(x.shards) > 1; }).length;
    var totalShards = p.suites.reduce(function (acc, x) { return acc + (Number(x.shards) || 0); }, 0);

    setKpi('kpiSuites', p.doneSuites, '/' + p.totalSuites, 'gold');
    setText('kpiSuitesMeta', status === 'running' ? '已完成 ' + p.doneSuites + ' / ' + p.totalSuites + '，等待 ' + (p.totalSuites - p.doneSuites) : status === 'idle' ? '尚未开始，共 ' + p.totalSuites + ' 套件' : '全部完成，共 ' + p.totalSuites + ' 套件');
    setKpi('kpiFail', failCount, '', failCount > 0 ? 'red' : 'green');
    setText('kpiFailMeta', failCount > 0 ? '套件失败信息 + 守门 + 看门狗' : '当前无失败条目');
    setKpi('kpiChecks', checks, '', '');
    setText('kpiChecksMeta', status === 'running' ? '已汇总（完成套件）' : status === 'idle' ? '尚未开始测试' : '断言总数已汇总');
    setKpi('kpiSlow', slowCount, '', slowCount > 0 ? 'warn' : '');
    setText('kpiSlowMeta', slowList.length ? '最慢 ' + slowList[0].name + ' ' + slowList[0].seconds + 's' : 'watchdog 有迹可循');
    var concurrency = s.concurrency || {};
    setKpi('kpiWorkers', active, '/' + target, 'frost');
    setText('kpiWorkersMeta', (concurrency.mode === 'fixed' ? '固定并发' : '自适应并发') + '，' + reasonText(concurrency.reason));
    setKpi('kpiTasks', p.doneTasks, '/' + p.totalTasks, '');
    setText('kpiTasksMeta', '自动分片 ' + shardableCount + ' 套 / 共 ' + totalShards + ' 任务片');
    var load = s.load || {};
    var cpuPct = Number(load.busyPct || 0);
    var memPct = Number(load.memUsedPct || 0);
    setKpi('kpiCpu', cpuPct.toFixed(1), '%', cpuPct >= 90 ? 'warn' : '');
    var startupBusyLabel = load.startupBusyPct !== undefined && load.startupBusyPct !== null && !Number.isNaN(Number(load.startupBusyPct)) ? Number(load.startupBusyPct).toFixed(1) : '—';
    setText('kpiCpuMeta', '逻辑核 ' + (load.cpuCount || '—') + '，启动采样 ' + startupBusyLabel + '%');
    setKpi('kpiMem', memPct.toFixed(1), '%', memPct >= 80 ? 'warn' : 'frost');
    setText('kpiMemMeta', '空闲内存 ' + (load.memFreeGb !== undefined ? load.memFreeGb : '—') + ' GB');
    setKpi('kpiEta', status === 'running' ? fmtDuration(s.etaSeconds) : '—', '', 'frost');
    setText('kpiEtaMeta', status === 'running' ? '按当前目标并发 ' + target : status === 'idle' ? '尚未开始测试' : '运行结束，已归档');
    setText('loadCpu', cpuPct.toFixed(1) + '%');
    setText('loadMem', memPct.toFixed(1) + '%');
    setText('loadFree', (load.memFreeGb !== undefined ? load.memFreeGb : '—') + ' GB');
    setText('loadSamples', Array.isArray(load.samples) ? load.samples.length : 0);
    setText('loadShards', shardableCount + ' 套 / ' + totalShards + ' 片');
    setText('loadReason', '并发目标 ' + target + '，活跃 ' + active + '，' + reasonText(concurrency.reason) + '（' + (concurrency.reason || '—') + '）');
    var cap = s.cpuCap || { percent: 100, enabled: false, holding: false, state: 'disabled', source: 'default' };
    var capPercent = Number.isFinite(Number(cap.percent)) ? Number(cap.percent) : 100;
    var capSlider = $('cpuCapSlider');
    var archived = isArchived();
    if (capSlider) {
      capSlider.disabled = archived;
      if (archived || (capPendingValue === null && document.activeElement !== capSlider)) {
        capSlider.value = String(capPercent);
      }
    }
    var shownCapPercent = archived ? capPercent : (capPendingValue !== null ? capPendingValue : capPercent);
    var capBadgeState = archived ? 'archived' : (capPendingValue !== null ? 'pending' : (capPostError ? 'error' : (cap.state || (cap.enabled ? 'open' : 'disabled'))));
    updateCapDisplay(shownCapPercent, capBadgeState);
    setText('loadCapAllowed', cap.enabled ? String(cap.allowedWorkers !== undefined && cap.allowedWorkers !== null ? cap.allowedWorkers : '—') : '不限制');
    var chip = $('adaptiveChip');
    if (chip) {
      if (cap.enabled) chip.textContent = '上限 ' + capPercent + '%，目标 ' + target;
      else chip.textContent = (concurrency.mode === 'fixed' ? 'FIXED ' : 'AUTO ') + target;
    }
    drawSparkline(s);
  }

  function drawSparkline(s) {
    var canvas = $('loadCanvas');
    if (!canvas) return;
    var rect = canvas.getBoundingClientRect();
    var width = Math.max(220, Math.floor(rect.width || 600));
    var height = 108;
    var dpr = window.devicePixelRatio || 1;
    if (canvas.width !== Math.round(width * dpr) || canvas.height !== Math.round(height * dpr)) {
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
    }
    var ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, width, height);
    var load = s.load || {};
    var samples = Array.isArray(load.samples) ? load.samples.slice() : [];
    if (samples.length === 0) {
      samples = [{ busyPct: Number(load.busyPct || 0), memUsedPct: Number(load.memUsedPct || 0), target: (s.concurrency && s.concurrency.target) || 0 }];
    }
    var maxWorkers = Math.max(1, Number((s.concurrency && s.concurrency.max) || 1));
    var padL = 30;
    var padR = 10;
    var padT = 8;
    var padB = 12;
    var plotW = Math.max(10, width - padL - padR);
    var plotH = Math.max(10, height - padT - padB);
    ctx.font = '10px "Segoe UI", sans-serif';
    ctx.fillStyle = 'rgba(147, 161, 176, 0.55)';
    ctx.strokeStyle = 'rgba(244, 210, 122, 0.08)';
    ctx.lineWidth = 1;
    for (var g = 0; g <= 4; g += 1) {
      var gy = padT + (plotH * g) / 4;
      ctx.beginPath();
      ctx.moveTo(padL, gy);
      ctx.lineTo(width - padR, gy);
      ctx.stroke();
      ctx.fillText(String(100 - g * 25), 4, gy + 3);
    }
    var xOf = function (index) {
      if (samples.length <= 1) return padL + plotW / 2;
      return padL + (plotW * index) / (samples.length - 1);
    };
    var yOf = function (value) {
      return padT + plotH - (Math.max(0, Math.min(100, Number(value) || 0)) / 100) * plotH;
    };
    var drawLine = function (key, color, lineWidth, dashed) {
      ctx.save();
      ctx.strokeStyle = color;
      ctx.lineWidth = lineWidth || 1.6;
      ctx.lineJoin = 'round';
      ctx.lineCap = 'round';
      if (dashed) ctx.setLineDash([5, 4]);
      ctx.beginPath();
      for (var i = 0; i < samples.length; i += 1) {
        var value = key === 'target' ? ((Number(samples[i].target) || 0) / maxWorkers) * 100 : Number(samples[i][key] || 0);
        var x = xOf(i);
        var y = yOf(value);
        if (i === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      }
      ctx.stroke();
      ctx.restore();
    };
    // subtle CPU area
    ctx.save();
    var grad = ctx.createLinearGradient(0, padT, 0, padT + plotH);
    grad.addColorStop(0, 'rgba(244, 210, 122, 0.16)');
    grad.addColorStop(1, 'rgba(244, 210, 122, 0.0)');
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.moveTo(xOf(0), padT + plotH);
    for (var i = 0; i < samples.length; i += 1) ctx.lineTo(xOf(i), yOf(samples[i].busyPct || 0));
    ctx.lineTo(xOf(samples.length - 1), padT + plotH);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
    drawLine('memUsedPct', 'rgba(127, 196, 255, 0.86)', 1.6, false);
    drawLine('busyPct', 'rgba(249, 224, 140, 0.95)', 1.8, false);
    drawLine('target', 'rgba(143, 224, 184, 0.75)', 1.3, true);
    var capData = s.cpuCap || {};
    if (capData.enabled && Number.isFinite(Number(capData.percent))) {
      var capY = yOf(Number(capData.percent));
      ctx.save();
      ctx.strokeStyle = 'rgba(255, 123, 123, 0.72)';
      ctx.lineWidth = 1.2;
      ctx.setLineDash([2, 3]);
      ctx.beginPath();
      ctx.moveTo(padL, capY);
      ctx.lineTo(width - padR, capY);
      ctx.stroke();
      ctx.restore();
    }
    // endpoint dots
    for (var k = 0; k < 2; k += 1) {
      var key = k === 0 ? 'busyPct' : 'memUsedPct';
      var last = samples[samples.length - 1];
      ctx.beginPath();
      ctx.fillStyle = k === 0 ? '#f9e08c' : '#7fc4ff';
      ctx.arc(xOf(samples.length - 1), yOf(last[key] || 0), 2.6, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  function renderGuards(s) {
    var guards = s.guards || {};
    var ids = ['arch', 'fresh', 'commit', 'smoke'];
    for (var i = 0; i < ids.length; i += 1) {
      var id = ids[i];
      var g = guards[id] || { status: 'pending' };
      var status = g.status || 'pending';
      var card = document.querySelector('[data-guard="' + id + '"]');
      if (card) card.className = 'guard-card ' + status;
      var label = statusText(status);
      if (id === 'smoke' && g.exit !== undefined && g.exit !== null) label = statusText(status) + '，exit ' + g.exit;
      setText('guard-' + id + '-status', label);
      var summary = '';
      if (id === 'smoke') summary = g.exit !== undefined && g.exit !== null ? 'SMOKE_EXIT=' + g.exit : 'SMOKE_EXIT';
      else summary = g.summary || (status === 'pending' ? (id === 'arch' ? '依赖方向 / 平行系统' : id === 'fresh' ? '生成物新鲜度' : '提交守则自检') : '');
      setText('guard-' + id + '-summary', summary);
    }
  }

  function renderWorkers(s) {
    var grid = $('workersGrid');
    if (!grid) return;
    var tasks = Array.isArray(s.tasks) ? s.tasks : [];
    var running = tasks.filter(function (t) { return t.status === 'running'; });
    running.sort(function (a, b) { return (a.startedAt || 0) - (b.startedAt || 0); });
    var target = s.concurrency && s.concurrency.target !== undefined ? s.concurrency.target : 0;
    setText('workersCount', running.length + ' 个活动任务，并发目标 ' + target);
    grid.textContent = '';
    if (running.length === 0) {
      var hintText = s.status === 'running' ? '当前没有运行中的任务（调度器可能在采样或收尾）…' : s.status === 'idle' ? '尚未开始测试，点击右上角“开始测试”启动。' : '当前没有运行中的任务。';
      grid.appendChild(el('div', 'worker-empty', hintText));
      return;
    }
    var now = Date.now();
    for (var i = 0; i < running.length; i += 1) {
      var task = running[i];
      var started = task.startedAt || now;
      var elapsed = Math.max(0, (now - started) / 1000);
      var estimate = Math.max(0.1, Number(task.estimateSeconds) || 1);
      var ratio = Math.max(0, Math.min(1, elapsed / estimate));
      var card = el('button', 'worker-card');
      card.type = 'button';
      card.dataset.suite = task.suite;
      card.dataset.taskId = task.id;
      var top = el('div', 'worker-top');
      top.appendChild(el('span', 'worker-name', shortSuite(task.suite)));
      top.appendChild(el('span', 'worker-shard', task.shardTotal > 1 ? '分片 ' + (task.shardIndex + 1) + '/' + task.shardTotal : '单文件'));
      card.appendChild(top);
      var meta = el('div', 'worker-meta');
      meta.appendChild(el('span', '', '已用 ' + fmtDuration(elapsed)));
      meta.appendChild(el('span', '', '估算 ~' + fmtDuration(estimate)));
      card.appendChild(meta);
      var bar = el('div', 'worker-bar');
      var fill = el('i');
      fill.style.width = Math.round(ratio * 100) + '%';
      bar.appendChild(fill);
      card.appendChild(bar);
      var log = el('div', 'worker-log');
      log.appendChild(el('b', '', '▸ '));
      log.appendChild(document.createTextNode(cleanText(task.lastLogLine || '等待输出…')));
      card.appendChild(log);
      grid.appendChild(card);
    }
  }

  function matchesSuite(suite, s) {
    var ss = s && Array.isArray(s.suites) ? s.suites.find(function (x) { return x.suite === suite; }) : null;
    if (!ss) return false;
    if (currentFilter === 'failed') return ss.status === 'failed';
    if (currentFilter === 'passed') return ss.status === 'passed';
    if (currentFilter === 'running') return ss.status === 'running';
    if (currentFilter === 'slow') {
      if (ss.slow) return true;
      var tasks = Array.isArray(s.tasks) ? s.tasks.filter(function (t) { return t.suite === suite; }) : [];
      return tasks.some(function (t) { return Number(t.durationSeconds) >= 10; });
    }
    return true;
  }

  function statusPill(status) {
    var map = {
      waiting: '等待', pending: '待执行', running: '运行中', passed: '通过', failed: '失败', timeout: '超时', skipped: '跳过', error: '异常',
    };
    var wrap = el('span', 'status-pill ' + status);
    wrap.appendChild(el('i'));
    wrap.appendChild(document.createTextNode(cleanText(map[status] || status || '—')));
    return wrap;
  }

  function suiteStatusPriority(status) {
    if (status === 'failed') return 0;
    if (status === 'running') return 1;
    if (status === 'waiting' || status === 'pending') return 2;
    return 3;
  }

  function renderTable(s) {
    var suites = Array.isArray(s.suites) ? s.suites.slice() : [];
    var tasks = Array.isArray(s.tasks) ? s.tasks : [];
    var total = suites.length;
    var runningCount = suites.filter(function (x) { return x.status === 'running'; }).length;
    var failedCount = suites.filter(function (x) { return x.status === 'failed'; }).length;
    var passedCount = suites.filter(function (x) { return x.status === 'passed'; }).length;
    var slowCount = suites.filter(function (x) { return x.slow || tasks.some(function (t) { return t.suite === x.suite && Number(t.durationSeconds) >= 10; }); }).length;
    setText('chipAll', total);
    setText('chipRunning', runningCount);
    setText('chipFailed', failedCount);
    setText('chipPassed', passedCount);
    setText('chipSlow', slowCount);
    var chips = document.querySelectorAll('#filterChips .chip');
    for (var c = 0; c < chips.length; c += 1) {
      var chip = chips[c];
      chip.classList.toggle('active', chip.dataset.filter === currentFilter);
    }
    var q = currentSearch.trim().toLowerCase();
    var list = suites.filter(function (ss) {
      if (q && ss.suite.toLowerCase().indexOf(q) === -1) return false;
      return matchesSuite(ss.suite, s);
    });
    list.sort(function (a, b) {
      if (currentSort === 'name') return a.suite < b.suite ? -1 : a.suite > b.suite ? 1 : 0;
      if (currentSort === 'duration') return (Number(b.durationSeconds) || 0) - (Number(a.durationSeconds) || 0) || (a.suite < b.suite ? -1 : 1);
      if (currentSort === 'checks') return (Number(b.checks) || 0) - (Number(a.checks) || 0) || (a.suite < b.suite ? -1 : 1);
      if (currentSort === 'fails') return (Number(b.fails) || 0) - (Number(a.fails) || 0) || (a.suite < b.suite ? -1 : 1);
      var pa = suiteStatusPriority(a.status);
      var pb = suiteStatusPriority(b.status);
      if (pa !== pb) return pa - pb;
      var ea = Number(a.estimateSeconds) || 0;
      var eb = Number(b.estimateSeconds) || 0;
      if (ea !== eb) return eb - ea;
      return a.suite < b.suite ? -1 : a.suite > b.suite ? 1 : 0;
    });
    setText('suiteCount', '显示 ' + list.length + ' / ' + total + ' 套件');
    var body = $('suiteBody');
    if (!body) return;
    body.textContent = '';
    if (list.length === 0) {
      var emptyRow = el('tr');
      var emptyCell = el('td', 'table-empty', '没有符合筛选条件的套件');
      emptyCell.colSpan = 7;
      emptyRow.appendChild(emptyCell);
      body.appendChild(emptyRow);
      return;
    }
    var frag = document.createDocumentFragment();
    for (var i = 0; i < list.length; i += 1) {
      var ss = list[i];
      var tr = el('tr');
      tr.dataset.suite = ss.suite;
      tr.tabIndex = 0;
      if (selectedSuite === ss.suite) tr.classList.add('selected');
      var tdStatus = el('td');
      tdStatus.appendChild(statusPill(ss.status));
      tr.appendChild(tdStatus);
      var tdSuite = el('td');
      var name = el('span', 'suite-name', ss.suite);
      tdSuite.appendChild(name);
      if (Number(ss.shards) > 1) {
        var shardTag = el('span', 'tag gold', '自动分片 ×' + ss.shards);
        shardTag.title = cleanText(ss.shardReason || '');
        tdSuite.appendChild(el('span', 'suite-meta')).appendChild(shardTag);
      }
      tr.appendChild(tdSuite);
      var tdShards = el('td', 'num', ss.shards || 1);
      tr.appendChild(tdShards);
      var tdDuration = el('td', 'num', ss.durationSeconds > 0 ? fmtDuration(ss.durationSeconds) : (ss.status === 'running' ? '…' : '—'));
      tr.appendChild(tdDuration);
      var tdChecks = el('td', 'num', ss.checks !== undefined && ss.checks !== null ? ss.checks : '—');
      tr.appendChild(tdChecks);
      var tdFails = el('td', 'num', ss.fails !== undefined && ss.fails !== null ? ss.fails : 0);
      if (Number(ss.fails) > 0) tdFails.style.color = 'var(--red)';
      tr.appendChild(tdFails);
      var tdNote = el('td');
      var noteText = '';
      if (Array.isArray(ss.failedReasons) && ss.failedReasons.length > 0) {
        noteText = ss.failedReasons[0];
        tdNote.appendChild(el('span', 'fail-reasons', noteText));
        tdNote.title = cleanText(ss.failedReasons.join('\n'));
      } else {
        var est = '~' + fmtDuration(ss.estimateSeconds);
        var source = ss.shardable ? (ss.shards > 1 ? '自动分片，' + est : '可分片，' + est) : est;
        tdNote.appendChild(el('span', 'row-count', source));
        tdNote.title = cleanText(ss.shardReason || '');
      }
      tr.appendChild(tdNote);
      frag.appendChild(tr);
    }
    body.appendChild(frag);
  }

  function getTasksForSuite(suite, s) {
    if (!s || !Array.isArray(s.tasks)) return [];
    return s.tasks.filter(function (t) { return t.suite === suite; }).sort(function (a, b) { return (a.shardIndex || 0) - (b.shardIndex || 0); });
  }

  function chooseTask(suite, s) {
    var tasks = getTasksForSuite(suite, s);
    if (tasks.length === 0) return null;
    var preferred = tasks.find(function (t) { return t.status === 'timeout' || t.status === 'failed'; });
    if (preferred) return preferred.id;
    var running = tasks.find(function (t) { return t.status === 'running'; });
    if (running) return running.id;
    return tasks[0].id;
  }

  function openDrawer(suite, taskId) {
    var s = currentState();
    if (!s) return;
    selectedSuite = suite;
    selectedTaskId = taskId || chooseTask(suite, s);
    drawerLogTaskKey = null;
    lastFocus = document.activeElement;
    var wrap = $('drawerWrap');
    if (wrap) wrap.hidden = false;
    renderDrawer();
    scheduleRender();
    ensureDrawerLog();
    var closeBtn = $('drawerClose');
    if (closeBtn) closeBtn.focus();
  }

  function closeDrawer() {
    var wrap = $('drawerWrap');
    if (wrap) wrap.hidden = true;
    selectedSuite = null;
    selectedTaskId = null;
    drawerLogTaskKey = null;
    if (lastFocus && typeof lastFocus.focus === 'function') {
      try { lastFocus.focus(); } catch (err) { /* ignore */ }
    }
    lastFocus = null;
  }

  function renderDrawer() {
    var wrap = $('drawerWrap');
    if (!wrap || wrap.hidden || !selectedSuite) return;
    var s = currentState();
    if (!s) return;
    var ss = Array.isArray(s.suites) ? s.suites.find(function (x) { return x.suite === selectedSuite; }) : null;
    if (!ss) { closeDrawer(); return; }
    setText('drawerTitle', ss.suite);
    setText('drawerSub', (isArchived() ? '历史回看，' : '实时运行，') + statusText(ss.status) + '，' + (ss.shardable ? '自动分片支持' : '单文件'));
    var badges = $('drawerBadges');
    if (badges) {
      badges.textContent = '';
      var pill = statusPill(ss.status);
      pill.className += ' badge';
      badges.appendChild(pill);
      badges.appendChild(el('span', 'badge', '分片 ' + (ss.shards || 1)));
      badges.appendChild(el('span', 'badge', '耗时 ' + (ss.durationSeconds > 0 ? fmtDuration(ss.durationSeconds) : '—')));
      badges.appendChild(el('span', 'badge', '断言 ' + (ss.checks !== undefined ? ss.checks : '—')));
      badges.appendChild(el('span', 'badge', '失败 ' + (ss.fails || 0)));
      if (isArchived()) badges.appendChild(el('span', 'badge', 'ARCHIVED，只读'));
    }
    var kv = $('drawerKv');
    if (kv) {
      kv.textContent = '';
      var items = [
        ['套件名', ss.suite],
        ['状态', statusText(ss.status)],
        ['分片数', String(ss.shards || 1)],
        ['估算耗时', '~' + fmtDuration(ss.estimateSeconds)],
        ['分片依据', ss.shardReason || '—'],
        ['备注', ss.failedReasons && ss.failedReasons.length ? ss.failedReasons.join('，') : (ss.shardable ? '自动识别 GMAT_SHARD' : '—')],
      ];
      for (var i = 0; i < items.length; i += 1) {
        var box = el('div', 'kv');
        box.appendChild(el('div', 'k', items[i][0]));
        box.appendChild(el('div', 'v', items[i][1]));
        kv.appendChild(box);
      }
    }
    var failureSection = $('drawerFailureSection');
    var failuresList = $('drawerFailures');
    if (failureSection && failuresList) {
      var reasons = Array.isArray(ss.failedReasons) ? ss.failedReasons : [];
      failureSection.hidden = reasons.length === 0;
      failuresList.textContent = '';
      for (var f = 0; f < reasons.length; f += 1) failuresList.appendChild(el('li', '', reasons[f]));
    }
    var tasks = getTasksForSuite(ss.suite, s);
    if (!selectedTaskId || !tasks.some(function (t) { return t.id === selectedTaskId; })) {
      selectedTaskId = chooseTask(ss.suite, s);
      drawerLogTaskKey = null;
    }
    var tabs = $('drawerShardTabs');
    if (tabs) {
      tabs.textContent = '';
      if (tasks.length > 1) {
        for (var t = 0; t < tasks.length; t += 1) {
          var task = tasks[t];
          var btn = el('button', 'shard-tab' + (task.id === selectedTaskId ? ' active' : ''), '分片 ' + (task.shardIndex + 1) + '/' + task.shardTotal + '，' + statusText(task.status));
          btn.type = 'button';
          btn.dataset.taskId = task.id;
          if (task.durationSeconds > 0) btn.title = cleanText('耗时 ' + fmtDuration(task.durationSeconds) + '，断言 ' + (task.checks || 0) + '，失败 ' + (task.fails || 0));
          tabs.appendChild(btn);
        }
      } else if (tasks.length === 1) {
        var only = tasks[0];
        var label = el('span', 'shard-tab active', '单任务，' + statusText(only.status));
        tabs.appendChild(label);
      }
    }
    ensureDrawerLog();
  }

  function logKey() {
    return (archivedRunId ? 'history:' + archivedRunId : 'current') + '|' + (selectedTaskId || '');
  }

  function ensureDrawerLog() {
    if (!selectedSuite || !selectedTaskId) return;
    var key = logKey();
    if (drawerLogTaskKey === key) {
      updateDrawerLogText();
      return;
    }
    drawerLogTaskKey = key;
    var pre = $('drawerLog');
    if (pre) pre.textContent = '正在加载日志…';
    setText('drawerLogHint', '');
    var runParam = archivedRunId || 'current';
    fetch('/api/logs?task=' + encodeURIComponent(selectedTaskId) + '&run=' + encodeURIComponent(runParam), { cache: 'no-store' })
      .then(function (res) {
        if (!res.ok) throw new Error('logs ' + res.status);
        return res.json();
      })
      .then(function (data) {
        if (logKey() !== key) return;
        var lines = Array.isArray(data.lines) ? data.lines.slice() : [];
        logCache.set(key, lines);
        var hint = '';
        if (archivedRunId) hint = lines.length ? '历史记录仅保留失败任务的完整日志（最多 200KB）。' : '该历史任务没有保留日志（仅失败任务保留日志）。';
        else {
          var current = currentState();
          var task = current && Array.isArray(current.tasks) ? current.tasks.find(function (x) { return x.id === selectedTaskId; }) : null;
          hint = task && task.status === 'running' ? '实时日志：SSE 流式追加（末尾 500 行），点击分片可切换。' : '日志来自本次运行的末尾缓冲；失败任务会保留完整日志用于历史回看。';
        }
        setText('drawerLogHint', hint);
        updateDrawerLogText();
      })
      .catch(function () {
        if (logKey() !== key) return;
        setText('drawerLogHint', '日志不可用（任务可能尚未产出日志或历史未保留）。');
        var preNode = $('drawerLog');
        if (preNode) preNode.textContent = '';
      });
  }

  function updateDrawerLogText() {
    var pre = $('drawerLog');
    if (!pre) return;
    var key = logKey();
    var lines = logCache.get(key);
    if (!lines) return;
    var nearBottom = true;
    var box = pre.parentElement;
    if (box) nearBottom = box.scrollTop + box.clientHeight >= box.scrollHeight - 40;
    pre.textContent = cleanText(lines.join('\n'));
    if (box && nearBottom) box.scrollTop = box.scrollHeight;
  }

  function handleLiveLog(payload) {
    if (!payload || !payload.taskId) return;
    var key = 'current|' + payload.taskId;
    if (!logCache.has(key)) return;
    var lines = logCache.get(key);
    lines.push(String(payload.line === undefined ? '' : payload.line));
    if (lines.length > 500) lines.shift();
    if (!archivedRunId && selectedTaskId === payload.taskId && !$('drawerWrap').hidden) {
      updateDrawerLogText();
    }
  }

  function renderAlertBanner(s) {
    var banner = $('alertBanner');
    if (!banner) return;
    if (isArchived()) { banner.hidden = true; return; }
    var list = alertsForState(s);
    var latest = null;
    for (var i = list.length - 1; i >= 0; i -= 1) {
      var a = list[i];
      if (!a) continue;
      if (a.level === 'fatal' || a.level === 'error') { latest = a; break; }
      if (!latest && a.level === 'warning') latest = a;
    }
    if (!latest || (Number(latest.seq) || 0) <= alertsDismissedSeq) { banner.hidden = true; return; }
    banner.hidden = false;
    var warnOnly = latest.level !== 'fatal' && latest.level !== 'error';
    banner.className = 'alert-banner' + (warnOnly ? ' warning' : '');
    setText('alertBannerLevel', alertLevelText(latest.level));
    setText('alertBannerTitle', latest.title || latest.kind || '异常警报');
    var meta = [];
    if (latest.suite) meta.push(latest.suite + (latest.shard ? ' #' + latest.shard : ''));
    if (latest.elapsedMs) meta.push('已运行 ' + fmtDuration(Number(latest.elapsedMs) / 1000));
    meta.push(fmtClock(latest.time));
    setText('alertBannerText', (meta.length ? meta.join('，') + '，' : '') + String(latest.message || latest.detail || ''));
  }

  function renderAlerts(s) {
    renderAlertBanner(s);
    var list = alertsForState(s);
    var sorted = list.slice().sort(function (a, b) { return (Number(b.seq) || 0) - (Number(a.seq) || 0); });
    var countNode = $('alertsCount');
    if (countNode) {
      countNode.textContent = String(sorted.length);
      countNode.className = 'alerts-count' + (sorted.length === 0 ? ' zero' : '');
    }
    var wrap = $('alertsList');
    if (!wrap) return;
    wrap.textContent = '';
    if (sorted.length === 0) {
      var empty = el('div', 'alerts-empty', '暂无异常警报，测试运行保持平稳。');
      empty.id = 'alertsEmpty';
      wrap.appendChild(empty);
      return;
    }
    var limit = Math.min(sorted.length, 60);
    for (var i = 0; i < limit; i += 1) {
      var a = sorted[i] || {};
      var level = String(a.level || 'warning');
      var item = el('div', 'alert-item level-' + level);
      var head = el('div', 'alert-item-head');
      head.appendChild(el('span', 'alert-level', alertLevelText(level)));
      head.appendChild(el('strong', 'alert-title', a.title || a.kind || '警报'));
      var metaParts = [];
      if (a.suite) metaParts.push(String(a.suite) + (a.shard ? ' #' + String(a.shard) : ''));
      if (a.elapsedMs) metaParts.push('已运行 ' + fmtDuration(Number(a.elapsedMs) / 1000));
      metaParts.push(fmtClock(a.time));
      head.appendChild(el('span', 'alert-meta', metaParts.join('，')));
      item.appendChild(head);
      item.appendChild(el('p', 'alert-item-message', a.message || ''));
      var detailLines = [];
      if (a.detail) detailLines.push('详情：' + String(a.detail));
      if (Array.isArray(a.logTail) && a.logTail.length) {
        detailLines.push('最后日志：');
        for (var k = 0; k < a.logTail.length; k += 1) detailLines.push(String(a.logTail[k]));
      }
      if (detailLines.length > 0) {
        var det = document.createElement('details');
        det.className = 'alert-item-detail';
        var sum = document.createElement('summary');
        sum.textContent = '查看详情与最后日志';
        det.appendChild(sum);
        var pre = document.createElement('pre');
        pre.textContent = cleanText(detailLines.join('\n'));
        det.appendChild(pre);
        item.appendChild(det);
      }
      wrap.appendChild(item);
    }
  }

  function render() {
    var s = currentState();
    if (!s) return;
    renderHeader(s);
    renderStartButton(s);
    renderAlerts(s);
    renderOverview(s);
    renderGuards(s);
    renderWorkers(s);
    renderTable(s);
    renderDrawer();
  }

  function viewFromLocation() {
    var params = new URLSearchParams(location.search || '');
    var view = params.get('view');
    if (view === 'assets' || view === 'ai' || view === 'test') return view;
    var hash = location.hash || '';
    if (hash === '#assets') return 'assets';
    if (hash === '#ai') return 'ai';
    return 'test';
  }

  function applyView(view, opts) {
    var next = view === 'assets' ? 'assets' : (view === 'ai' ? 'ai' : 'test');
    currentView = next;
    var testView = $('testView');
    var assetsView = $('assetsView');
    var aiView = $('aiView');
    if (testView) testView.hidden = next !== 'test';
    if (assetsView) assetsView.hidden = next !== 'assets';
    if (aiView) aiView.hidden = next !== 'ai';
    document.body.classList.toggle('view-assets', next === 'assets');
    document.body.classList.toggle('view-ai', next === 'ai');
    var tabs = document.querySelectorAll('.view-tab');
    for (var i = 0; i < tabs.length; i += 1) {
      var isOn = tabs[i].dataset.view === next;
      tabs[i].classList.toggle('active', isOn);
      tabs[i].setAttribute('aria-selected', isOn ? 'true' : 'false');
      tabs[i].tabIndex = isOn ? 0 : -1;
    }
    var title = $('pageTitle');
    var viewTitle = next === 'assets' ? '地图素材看板' : (next === 'ai' ? '敌人AI看板' : '测试调度台');
    if (title) title.textContent = viewTitle;
    document.title = viewTitle;
    if (!opts || !opts.skipHistory) {
      try {
        var url = new URL(location.href);
        url.searchParams.delete('view');
        url.hash = next === 'assets' ? 'assets' : (next === 'ai' ? 'ai' : '');
        history.replaceState(null, '', url.pathname + url.search + url.hash);
      } catch (err) { /* ignore */ }
    }
    try {
      window.dispatchEvent(new CustomEvent('dashboard:viewchange', { detail: { view: next } }));
    } catch (err) { /* ignore */ }
  }

  function setupViewTabs() {
    var tabs = document.querySelectorAll('.view-tab');
    for (var i = 0; i < tabs.length; i += 1) {
      tabs[i].addEventListener('click', function (event) {
        applyView(event.currentTarget.dataset.view || 'test');
      });
      tabs[i].addEventListener('keydown', function (event) {
        if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight' && event.key !== 'Home' && event.key !== 'End') return;
        event.preventDefault();
        var list = document.querySelectorAll('.view-tab');
        var index = Array.prototype.indexOf.call(list, event.currentTarget);
        var target = index;
        if (event.key === 'ArrowLeft') target = (index - 1 + list.length) % list.length;
        else if (event.key === 'ArrowRight') target = (index + 1) % list.length;
        else if (event.key === 'Home') target = 0;
        else if (event.key === 'End') target = list.length - 1;
        if (list[target]) {
          list[target].focus();
          applyView(list[target].dataset.view || 'test');
        }
      });
    }
    applyView(viewFromLocation(), { skipHistory: true });
  }

  function bindEvents() {
    var select = $('historySelect');
    if (select) {
      select.addEventListener('change', function () {
        if (select.value === 'live') goLive();
        else viewHistory(select.value);
      });
    }
    var startBtn = $('startBtn');
    if (startBtn) startBtn.addEventListener('click', startRun);
    var liveBtn = $('liveBtn');
    if (liveBtn) liveBtn.addEventListener('click', goLive);
    var archivedLiveBtn = $('archivedLiveBtn');
    if (archivedLiveBtn) archivedLiveBtn.addEventListener('click', goLive);
    var search = $('suiteSearch');
    if (search) {
      search.addEventListener('input', function () {
        currentSearch = search.value || '';
        scheduleRender();
      });
    }
    var chips = document.querySelectorAll('#filterChips .chip');
    for (var i = 0; i < chips.length; i += 1) {
      chips[i].addEventListener('click', function (event) {
        var target = event.currentTarget;
        currentFilter = target.dataset.filter || 'all';
        scheduleRender();
      });
    }
    var sort = $('suiteSort');
    if (sort) {
      sort.addEventListener('change', function () {
        currentSort = sort.value || 'default';
        scheduleRender();
      });
    }
    var capSlider = $('cpuCapSlider');
    if (capSlider) {
      capSlider.addEventListener('input', function () {
        var v = Math.max(50, Math.min(100, Math.round(Number(capSlider.value) || 100)));
        capPendingValue = v;
        capPostError = null;
        updateCapDisplay(v, 'pending');
        if (capPostTimer) clearTimeout(capPostTimer);
        capPostTimer = setTimeout(function () { capPostTimer = null; postCpuCap(v); }, 180);
      });
      capSlider.addEventListener('change', function () {
        var v = Math.max(50, Math.min(100, Math.round(Number(capSlider.value) || 100)));
        if (capPendingValue !== null) {
          capPendingValue = v;
          if (capPostTimer) { clearTimeout(capPostTimer); capPostTimer = null; }
          postCpuCap(v);
        }
      });
      capSlider.addEventListener('blur', function () {
        if (capPendingValue === null) scheduleRender();
      });
    }
    var body = $('suiteBody');
    if (body) {
      body.addEventListener('click', function (event) {
        var row = event.target && event.target.closest ? event.target.closest('tr[data-suite]') : null;
        if (!row) return;
        openDrawer(row.dataset.suite, null);
      });
      body.addEventListener('keydown', function (event) {
        if (event.key !== 'Enter' && event.key !== ' ') return;
        var row = event.target && event.target.closest ? event.target.closest('tr[data-suite]') : null;
        if (!row) return;
        event.preventDefault();
        openDrawer(row.dataset.suite, null);
      });
    }
    var workers = $('workersGrid');
    if (workers) {
      workers.addEventListener('click', function (event) {
        var card = event.target && event.target.closest ? event.target.closest('.worker-card') : null;
        if (!card) return;
        openDrawer(card.dataset.suite, card.dataset.taskId || null);
      });
    }
    var tabs = $('drawerShardTabs');
    if (tabs) {
      tabs.addEventListener('click', function (event) {
        var tab = event.target && event.target.closest ? event.target.closest('[data-task-id]') : null;
        if (!tab) return;
        selectedTaskId = tab.dataset.taskId;
        drawerLogTaskKey = null;
        renderDrawer();
        ensureDrawerLog();
      });
    }
    var bannerDismiss = $('alertBannerDismiss');
    if (bannerDismiss) {
      bannerDismiss.addEventListener('click', function () {
        if (liveAlerts.length) alertsDismissedSeq = Number(liveAlerts[liveAlerts.length - 1].seq) || 0;
        scheduleRender();
      });
    }
    var notifyBtn = $('notifyBtn');
    if (notifyBtn) {
      notifyBtn.addEventListener('click', function () {
        if (typeof Notification === 'undefined') return;
        try {
          var result = Notification.requestPermission(function () { updateNotifyButton(); });
          if (result && typeof result.then === 'function') result.then(updateNotifyButton);
        } catch (err) { /* ignore */ }
        updateNotifyButton();
      });
    }
    var closeBtn = $('drawerClose');
    if (closeBtn) closeBtn.addEventListener('click', closeDrawer);
    var backdrop = $('drawerBackdrop');
    if (backdrop) backdrop.addEventListener('click', closeDrawer);
    document.addEventListener('keydown', function (event) {
      if (event.key === 'Escape' && $('drawerWrap') && !$('drawerWrap').hidden) closeDrawer();
    });
    window.addEventListener('resize', function () { scheduleRender(); });
  }

  function init() {
    bindEvents();
    setupViewTabs();
    updateNotifyButton();
    setConnection('', '连接中');
    discoverBackend();
    var params = new URLSearchParams(location.search || '');
    var noStream = params.get('noStream') === '1';
    fetchStateOnce().then(function (state) {
      if (!state) return;
      if (!isArchived()) viewState = liveState;
      render();
      if (noStream) {
        setConnection(liveState && liveState.status === 'running' ? 'reconnecting' : 'done', liveState && liveState.status === 'running' ? '快照模式' : '运行结束');
      }
    });
    loadHistory();
    if (!noStream) connectStream();
    setInterval(function () {
      if (!archivedRunId && liveState && liveState.status === 'running') scheduleRender();
    }, 1000);
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'visible') {
        fetchStateOnce();
        discoverBackend();
      }
    });
    window.addEventListener('focus', function () {
      fetchStateOnce();
      discoverBackend();
    });
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
