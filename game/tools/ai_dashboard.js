/* 敌人AI看板：只读展示 Godot 实时遥测（行动时间线、自然语言解释、程序语言公式/权重/候选、只读示意棋盘）。
   数据由看板后端 /api/ai/* 提供；本文件只读展示，不写回游戏。 */
(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var state = {
    initialized: false,
    connected: false,
    stream: null,
    liveState: null,
    liveBattleId: null,
    liveBattle: null,
    battles: [],
    viewBattleId: null,
    displayBattle: null,
    selectedId: null,
    followLatest: true,
    roundFilter: 'all',
    sideFilter: 'all',
    fullMap: false,
    error: '',
    loadingHistory: false,
    hitUnits: [],
    geom: null,
    selectOptionsSig: '',
    roundOptionsSig: '',
    hintTimer: null,
    pollTimer: null,
  };

  function clean(value) {
    return String(value === undefined || value === null ? '' : value)
      .split(String.fromCharCode(183)).join('，')
      .split('|').join('，');
  }

  function el(tag, className, text) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined && text !== null) node.textContent = clean(text);
    return node;
  }

  function setText(id, text) {
    var node = $(id);
    if (node) node.textContent = clean(text === undefined || text === null ? '' : text);
  }

  function fmtNum(value, digits) {
    var n = Number(value);
    if (!Number.isFinite(n)) return '0.00';
    return n.toFixed(digits === undefined ? 2 : digits);
  }

  function fmtSigned(value, digits) {
    var n = Number(value);
    if (!Number.isFinite(n)) return '+0.00';
    return (n >= 0 ? '+' : '') + n.toFixed(digits === undefined ? 2 : digits);
  }

  function fmtTime(ms) {
    var n = Number(ms);
    if (!Number.isFinite(n) || n <= 0) return '';
    var d = new Date(n);
    try {
      return d.toLocaleString('zh-CN', { hour12: false });
    } catch (err) {
      return d.toISOString().replace('T', ' ').slice(0, 19);
    }
  }

  function sideText(side) {
    if (side === 'ENEMY') return '敌方';
    if (side === 'PLAYER') return '玩家';
    return '阵营未知';
  }

  function categoryOf(entry) {
    if (!entry) return 'other';
    if (entry.ai) return entry.actor && entry.actor.side === 'PLAYER' ? 'player' : 'enemy_ai';
    if (entry.actor && entry.actor.side === 'PLAYER') return 'player';
    return 'other';
  }

  function categoryLabel(cat) {
    if (cat === 'enemy_ai') return '敌方AI';
    if (cat === 'player') return '玩家';
    return '敌方其他';
  }

  function actorText(actor) {
    if (!actor) return '未知单位';
    var name = actor.name || '单位';
    return name + '（u' + (actor.id === undefined || actor.id === null ? '?' : actor.id) + '）';
  }

  function entryActionText(entry) {
    if (!entry) return '行动';
    if (entry.ai && entry.ai.action_text) return clean(entry.ai.action_text);
    if (entry.action) {
      if (entry.action.label) return clean(entry.action.label);
      if (entry.action.kind) return clean(entry.action.kind);
    }
    return '行动';
  }

  function sourceLabel(source) {
    switch (String(source || '')) {
      case 'planner': return '计划器候选评分';
      case 'fixed_cycle': return '固定行动循环';
      case 'authority_era_move': return '威权时代额外移动';
      case 'combo': return '强制连击';
      case 'planner_error': return '规划器异常';
      case 'inactive': return '无法行动';
      default: return source ? String(source) : '';
    }
  }

  function displayEvents() {
    return state.displayBattle && Array.isArray(state.displayBattle.events) ? state.displayBattle.events : [];
  }

  function visibleEvents() {
    var events = displayEvents();
    var out = [];
    for (var i = 0; i < events.length; i += 1) {
      var e = events[i];
      if (!e) continue;
      if (state.roundFilter !== 'all' && Number(e.round) !== Number(state.roundFilter)) continue;
      if (state.sideFilter !== 'all' && categoryOf(e) !== state.sideFilter) continue;
      out.push(e);
    }
    return out;
  }

  function findEntry(battle, id) {
    if (!battle || !Array.isArray(battle.events) || !id) return null;
    for (var i = 0; i < battle.events.length; i += 1) {
      if (battle.events[i] && battle.events[i].id === id) return battle.events[i];
    }
    return null;
  }

  function selectedEntry() {
    var entry = findEntry(state.displayBattle, state.selectedId);
    if (entry && visibleEvents().some(function (e) { return e.id === entry.id; })) return entry;
    var visible = visibleEvents();
    return visible.length > 0 ? visible[visible.length - 1] : null;
  }

  function ensureSelection() {
    var visible = visibleEvents();
    if (visible.length === 0) {
      state.selectedId = null;
      return;
    }
    var liveLatest = state.followLatest && state.viewBattleId === null;
    if (liveLatest) {
      state.selectedId = visible[visible.length - 1].id;
      return;
    }
    var exists = false;
    for (var i = 0; i < visible.length; i += 1) {
      if (visible[i].id === state.selectedId) { exists = true; break; }
    }
    if (!exists) state.selectedId = visible[visible.length - 1].id;
  }

  function setConnected(connected) {
    state.connected = Boolean(connected);
    renderToolbar();
  }

  function setError(message) {
    state.error = message ? clean(message) : '';
    var node = $('aiError');
    if (!node) return;
    node.hidden = !state.error;
    node.textContent = state.error;
  }

  function setBoardHint(message) {
    var node = $('aiBoardHint');
    if (!node) return;
    if (state.hintTimer) clearTimeout(state.hintTimer);
    node.textContent = clean(message || '点击棋盘上的单位，可定位该单位最近一步行动。');
    if (message) {
      state.hintTimer = setTimeout(function () {
        state.hintTimer = null;
        var n = $('aiBoardHint');
        if (n) n.textContent = '点击棋盘上的单位，可定位该单位最近一步行动。';
      }, 4500);
    }
  }

  function summaryFromBattle(battle) {
    if (!battle) return null;
    var events = Array.isArray(battle.events) ? battle.events : [];
    var lastRound = events.length > 0 ? Number(events[events.length - 1].round || 0) : 0;
    return {
      battleId: battle.battleId,
      title: battle.title || battle.battleId,
      levelId: battle.levelId || '',
      startedAt: battle.startedAt || 0,
      endedAt: battle.endedAt || null,
      result: battle.result || '',
      eventCount: events.length,
      lastRound: lastRound,
      width: battle.board ? battle.board.width : 0,
      height: battle.board ? battle.board.height : 0,
      live: battle.battleId === state.liveBattleId,
    };
  }

  function upsertSummaryFromBattle(battle) {
    var summary = summaryFromBattle(battle);
    if (!summary) return;
    var found = false;
    for (var i = 0; i < state.battles.length; i += 1) {
      if (state.battles[i].battleId === summary.battleId) {
        state.battles[i] = summary;
        found = true;
        break;
      }
    }
    if (!found) state.battles.push(summary);
    state.battles.sort(function (a, b) { return (b.startedAt || 0) - (a.startedAt || 0); });
  }

  function upsertEntry(battle, entry) {
    if (!battle || !entry || !entry.id) return;
    if (!Array.isArray(battle.events)) battle.events = [];
    for (var i = 0; i < battle.events.length; i += 1) {
      if (battle.events[i] && battle.events[i].id === entry.id) {
        battle.events[i] = entry;
        return;
      }
    }
    battle.events.push(entry);
  }

  function applyServerState(payload) {
    if (!payload || typeof payload !== 'object') return;
    state.liveState = payload;
    state.battles = Array.isArray(payload.battles) ? payload.battles : [];
    state.liveBattleId = payload.liveBattleId || null;
    if (payload.currentBattle && typeof payload.currentBattle === 'object') {
      state.liveBattle = payload.currentBattle;
    } else if (!payload.currentBattleId) {
      state.liveBattle = null;
    }
    if (state.viewBattleId === null) {
      state.displayBattle = state.liveBattle;
    } else if (!state.displayBattle || state.displayBattle.battleId !== state.viewBattleId) {
      state.displayBattle = null;
    }
    if (state.selectedId && !findEntry(state.displayBattle, state.selectedId)) state.selectedId = null;
    ensureSelection();
    renderAll();
  }

  function fetchState() {
    return fetch('/api/ai/state', { cache: 'no-store' })
      .then(function (res) {
        if (!res.ok) throw new Error('HTTP ' + res.status);
        return res.json();
      })
      .then(function (data) {
        setError('');
        applyServerState(data);
        return data;
      })
      .catch(function (err) {
        setError('无法读取 AI 看板状态：' + (err && err.message ? err.message : '网络错误'));
        return null;
      });
  }

  function fetchBattles() {
    return fetch('/api/ai/battles', { cache: 'no-store' })
      .then(function (res) { if (!res.ok) throw new Error('HTTP ' + res.status); return res.json(); })
      .then(function (data) {
        if (data && Array.isArray(data.battles)) {
          state.battles = data.battles;
          populateBattleSelect();
        }
        return data;
      })
      .catch(function () { return null; });
  }

  function fetchHistoryBattle(battleId) {
    state.loadingHistory = true;
    setError('');
    renderToolbar();
    return fetch('/api/ai/battles/' + encodeURIComponent(battleId), { cache: 'no-store' })
      .then(function (res) {
        if (!res.ok) throw new Error('HTTP ' + res.status);
        return res.json();
      })
      .then(function (data) {
        if (!data || !data.battle) throw new Error('历史场次不存在');
        state.viewBattleId = battleId;
        state.displayBattle = data.battle;
        state.followLatest = false;
        state.selectedId = null;
        state.loadingHistory = false;
        ensureSelection();
        renderAll();
        return data;
      })
      .catch(function (err) {
        state.loadingHistory = false;
        setError('加载历史场次失败：' + (err && err.message ? err.message : '网络错误'));
        renderAll();
        return null;
      });
  }

  function backToLive() {
    state.viewBattleId = null;
    state.followLatest = true;
    state.selectedId = null;
    state.displayBattle = state.liveBattle;
    setError('');
    renderAll();
    fetchState();
  }

  function populateBattleSelect() {
    var select = $('aiBattleSelect');
    if (!select) return;
    var items = state.battles || [];
    var sigParts = ['live'];
    for (var i = 0; i < items.length; i += 1) sigParts.push(items[i].battleId + ':' + (items[i].title || '') + ':' + (items[i].eventCount || 0) + ':' + (items[i].endedAt || 0) + ':' + (items[i].live ? 1 : 0));
    var sig = sigParts.join('~');
    var selectedValue = state.viewBattleId || 'live';
    if (sig !== state.selectOptionsSig) {
      state.selectOptionsSig = sig;
      select.textContent = '';
      var liveOpt = document.createElement('option');
      liveOpt.value = 'live';
      liveOpt.textContent = clean('实时场次');
      select.appendChild(liveOpt);
      for (var j = 0; j < items.length; j += 1) {
        var b = items[j];
        var opt = document.createElement('option');
        opt.value = b.battleId;
        var label = (b.title || b.levelId || b.battleId) + '，' + fmtTime(b.startedAt) + '，' + (b.eventCount || 0) + ' 步';
        if (b.live) label += '，进行中';
        else if (b.endedAt) label += '，已结束';
        opt.textContent = clean(label);
        select.appendChild(opt);
      }
    }
    if (selectedValue !== 'live' && !items.some(function (b) { return b.battleId === selectedValue; })) {
      var extra = document.createElement('option');
      extra.value = selectedValue;
      extra.textContent = clean('历史场次 ' + selectedValue);
      select.appendChild(extra);
    }
    select.value = selectedValue;
  }

  function syncRoundOptions() {
    var select = $('aiRoundFilter');
    if (!select) return;
    var events = displayEvents();
    var rounds = {};
    for (var i = 0; i < events.length; i += 1) {
      var r = Number(events[i].round || 0);
      if (r > 0) rounds[r] = true;
    }
    var keys = Object.keys(rounds).map(Number).sort(function (a, b) { return a - b; });
    if (state.roundFilter !== 'all' && !rounds[Number(state.roundFilter)]) state.roundFilter = 'all';
    var sig = keys.join(',');
    if (sig !== state.roundOptionsSig) {
      state.roundOptionsSig = sig;
      select.textContent = '';
      var allOpt = document.createElement('option');
      allOpt.value = 'all';
      allOpt.textContent = '全部回合';
      select.appendChild(allOpt);
      for (var j = 0; j < keys.length; j += 1) {
        var opt = document.createElement('option');
        opt.value = String(keys[j]);
        opt.textContent = '第 ' + keys[j] + ' 回合';
        select.appendChild(opt);
      }
    }
    select.value = state.roundFilter;
  }

  function renderToolbar() {
    var pill = $('aiLivePill');
    var liveText = $('aiLiveText');
    var isHistory = Boolean(state.viewBattleId);
    if (pill) {
      pill.classList.remove('live', 'history', 'offline');
      pill.classList.add(isHistory ? 'history' : (state.connected ? 'live' : 'offline'));
    }
    setText('aiLiveText', isHistory ? '历史回看' : (state.connected ? '实时连接' : '实时重连中'));
    var battle = state.displayBattle;
    setText('aiBattleTitle', battle ? (battle.title || battle.levelId || battle.battleId) : '暂无场次');
    var meta = '';
    if (battle) {
      var events = displayEvents();
      var lastRound = events.length > 0 ? Number(events[events.length - 1].round || 0) : 0;
      meta = '第 ' + lastRound + ' 回合，' + events.length + ' 步行动，开始 ' + fmtTime(battle.startedAt);
      if (battle.endedAt) meta += '，已结束';
      else if (!isHistory) meta += '，进行中';
    }
    setText('aiBattleMeta', meta);
    var backBtn = $('aiBackLiveBtn');
    if (backBtn) backBtn.hidden = !isHistory;
    var follow = $('aiFollowCheck');
    if (follow) {
      follow.disabled = isHistory;
      follow.checked = !isHistory && state.followLatest;
    }
    var hintNode = $('aiToolbarHint');
    if (hintNode) {
      if (state.loadingHistory) hintNode.textContent = '正在加载历史场次...';
      else if (isHistory) hintNode.textContent = '正在回看历史场次，只读；选择「回到实时」或改选场次可返回当前战斗。';
      else hintNode.textContent = '实时接收 Godot 传来的敌方 AI 决策与玩家行动，展示自然语言解释、程序语言评分与只读示意棋盘。';
    }
  }

  function renderTimeline() {
    var container = $('aiTimeline');
    if (!container) return;
    var visible = visibleEvents();
    setText('aiTimelineCount', visible.length + ' 步');
    container.textContent = '';
    if (visible.length === 0) {
      var emptyText = !state.displayBattle ? '暂无行动记录，运行战斗后自动出现' : (displayEvents().length === 0 ? '等待第一步行动' : '当前筛选没有匹配的行动');
      container.appendChild(el('div', 'ai-timeline-empty', emptyText));
      return;
    }
    for (var i = 0; i < visible.length; i += 1) {
      var entry = visible[i];
      var cat = categoryOf(entry);
      var item = el('button', 'ai-timeline-item' + (entry.id === state.selectedId ? ' selected' : ''));
      item.type = 'button';
      item.dataset.entryId = entry.id;
      var top = el('div', 'ai-item-top');
      top.appendChild(el('span', 'ai-round-badge', '第 ' + Number(entry.round || 0) + ' 回合'));
      top.appendChild(el('span', 'ai-side-badge side-' + cat, categoryLabel(cat)));
      top.appendChild(el('span', 'ai-item-actor', actorText(entry.actor)));
      item.appendChild(top);
      item.appendChild(el('div', 'ai-item-action', entryActionText(entry)));
      var meta = el('div', 'ai-item-meta');
      var left = '';
      if (entry.ai) {
        var src = sourceLabel(entry.ai.source);
        left = src || (entry.ai.kind_name || 'AI 决策');
        if (entry.submitted === false) left += '，未提交';
      } else {
        left = entry.action && entry.action.kind ? clean(entry.action.kind) : (cat === 'player' ? '玩家操作' : '其他行动');
      }
      meta.appendChild(el('span', '', left));
      meta.appendChild(el('span', 'ai-item-score', entry.ai ? '评分 ' + fmtNum(entry.ai.score) : (cat === 'player' ? '玩家操作' : '无 AI 解释')));
      item.appendChild(meta);
      container.appendChild(item);
    }
    var selected = container.querySelector('.ai-timeline-item.selected');
    if (selected && typeof selected.scrollIntoView === 'function') {
      try { selected.scrollIntoView({ block: 'nearest' }); } catch (err) { /* ignore */ }
    }
    if (state.followLatest && state.viewBattleId === null) container.scrollTop = container.scrollHeight;
  }

  function buildCandidatesTable(ai) {
    var wrap = el('div');
    var table = el('table', 'ai-cand-table');
    var thead = document.createElement('thead');
    var hrow = document.createElement('tr');
    ['名次', '候选动作', '类型', '评分', '得分构成'].forEach(function (text) {
      hrow.appendChild(el('th', '', text));
    });
    thead.appendChild(hrow);
    table.appendChild(thead);
    var tbody = document.createElement('tbody');
    var cands = Array.isArray(ai.candidates) ? ai.candidates : [];
    for (var i = 0; i < cands.length; i += 1) {
      var c = cands[i] || {};
      var tr = el('tr', c.selected ? 'selected' : '');
      tr.appendChild(el('td', '', (i + 1) + (c.selected ? ' 选中' : '')));
      var actionText = c.action_text || c.kind_name || c.kind || '候选';
      tr.appendChild(el('td', '', actionText));
      tr.appendChild(el('td', '', (c.kind_name || c.kind || '') + (c.provider ? ' / ' + c.provider : '')));
      tr.appendChild(el('td', 'num', fmtNum(c.score)));
      var terms = c.score_items && c.score_items.length > 0
        ? c.score_items.slice(0, 4).map(function (it) { return (it.label || it.key || '') + ' ' + (it.value_text || fmtSigned(it.value, 1)); }).join('，')
        : Object.keys(c.formula_terms || {}).slice(0, 4).map(function (k) { return k + ' ' + fmtNum(c.formula_terms[k], 2); }).join('，');
      var tdTerms = el('td', '', terms || '无评分项');
      tdTerms.className = 'ai-cand-terms';
      tr.appendChild(tdTerms);
      tbody.appendChild(tr);
    }
    table.appendChild(tbody);
    wrap.appendChild(table);
    return wrap;
  }

  function renderDetail() {
    var entry = selectedEntry();
    var empty = $('aiDetailEmpty');
    var body = $('aiDetailBody');
    var badges = $('aiDetailBadges');
    if (badges) badges.textContent = '';
    var candidatesPanel = $('aiCandidatesPanel');
    var weightsPanel = $('aiWeightsPanel');
    if (!entry) {
      if (empty) {
        empty.hidden = false;
        var msg = !state.displayBattle ? '暂无行动记录，运行战斗后自动出现' : (displayEvents().length === 0 ? '等待第一步行动，实时记录会自动出现在这里' : '当前筛选没有可展示的行动，请调整筛选');
        empty.textContent = clean(msg);
      }
      if (body) body.hidden = true;
      setText('aiDetailTitle', '选择一步查看解释');
      if (candidatesPanel) candidatesPanel.hidden = true;
      if (weightsPanel) weightsPanel.hidden = true;
      setText('aiRawJson', '');
      return;
    }
    if (empty) empty.hidden = true;
    if (body) body.hidden = false;
    var title = '第 ' + Number(entry.round || 0) + ' 回合，' + actorText(entry.actor) + '，' + entryActionText(entry);
    setText('aiDetailTitle', title);
    if (badges) {
      var cat = categoryOf(entry);
      badges.appendChild(el('span', 'ai-badge', categoryLabel(cat)));
      if (entry.ai) {
        badges.appendChild(el('span', 'ai-badge frost', sourceLabel(entry.ai.source) || 'AI 决策'));
        badges.appendChild(el('span', 'ai-badge', '评分 ' + fmtNum(entry.ai.score)));
        if (entry.ai.role_display || entry.ai.role_id) badges.appendChild(el('span', 'ai-badge frost', (entry.ai.role_display || entry.ai.role_id) + ' 角色'));
        if (entry.ai.directive_display || entry.ai.directive_id) badges.appendChild(el('span', 'ai-badge frost', (entry.ai.directive_display || entry.ai.directive_id) + ' 指令'));
        if (entry.submitted === false) badges.appendChild(el('span', 'ai-badge', '未提交'));
      } else if (cat === 'player') {
        badges.appendChild(el('span', 'ai-badge frost', '玩家操作'));
      } else {
        badges.appendChild(el('span', 'ai-badge frost', '无 AI 解释'));
      }
    }
    var natural = entry.explanation && entry.explanation.natural ? entry.explanation.natural : '暂无自然语言解释';
    var program = entry.explanation && entry.explanation.program ? entry.explanation.program : '暂无程序语言解释';
    setText('aiNatural', natural);
    setText('aiProgram', program);
    var ai = entry.ai;
    if (ai && Array.isArray(ai.candidates) && ai.candidates.length > 0) {
      if (candidatesPanel) candidatesPanel.hidden = false;
      var gapText = ai.candidates.length > 1 ? ('选中候选领先 ' + fmtNum(ai.gap) + ' 分') : '唯一可行候选';
      setText('aiGapText', gapText);
      var host = $('aiCandidates');
      if (host) {
        host.textContent = '';
        host.appendChild(buildCandidatesTable(ai));
      }
    } else if (candidatesPanel) {
      candidatesPanel.hidden = true;
    }
    if (ai && ((ai.weights && Object.keys(ai.weights).length > 0) || (ai.directive_mul && Object.keys(ai.directive_mul).length > 0))) {
      if (weightsPanel) weightsPanel.hidden = false;
      var wtext = '// 生效权重 AiWeights\n' + JSON.stringify(ai.weights || {}, null, 2)
        + '\n// 指令倍率\n' + JSON.stringify(ai.directive_mul || {}, null, 2)
        + '\n// 小队计划\n' + JSON.stringify(ai.plan || {}, null, 2);
      setText('aiWeights', wtext);
    } else if (weightsPanel) {
      weightsPanel.hidden = true;
    }
    setText('aiRawJson', JSON.stringify(entry, null, 2));
    renderBoard();
  }

  function shortName(name) {
    var text = String(name || '');
    return text.length > 4 ? text.slice(0, 4) : text;
  }

  function cellInList(list, x, y) {
    if (!Array.isArray(list)) return false;
    for (var i = 0; i < list.length; i += 1) {
      if (Array.isArray(list[i]) && Number(list[i][0]) === x && Number(list[i][1]) === y) return true;
    }
    return false;
  }

  function drawNoBoard(ctx, cssW, cssH, text) {
    ctx.fillStyle = '#070c12';
    ctx.fillRect(0, 0, cssW, cssH);
    ctx.fillStyle = '#93a1b0';
    ctx.font = '13px "Source Han Sans", sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, cssW / 2, cssH / 2);
  }

  function renderBoard() {
    var canvas = $('aiBoardCanvas');
    if (!canvas) return;
    var ctx = canvas.getContext('2d');
    if (!ctx) return;
    var wrap = canvas.parentElement;
    var cssW = Math.max(280, Math.floor((wrap && wrap.clientWidth) || 720));
    var cssH = Math.round(Math.max(270, Math.min(560, cssW * (state.fullMap ? 0.57 : 0.64))));
    var dpr = Math.min(2, window.devicePixelRatio || 1);
    if (canvas.width !== Math.round(cssW * dpr) || canvas.height !== Math.round(cssH * dpr)) {
      canvas.width = Math.round(cssW * dpr);
      canvas.height = Math.round(cssH * dpr);
    }
    canvas.style.height = cssH + 'px';
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    state.hitUnits = [];
    state.geom = null;
    var battle = state.displayBattle;
    if (!battle || !battle.board || !Array.isArray(battle.board.rows)) {
      drawNoBoard(ctx, cssW, cssH, '暂无棋盘快照，运行战斗后自动出现');
      return;
    }
    var board = battle.board;
    var bw = Number(board.width || 0);
    var bh = Number(board.height || 0);
    if (bw <= 0 || bh <= 0) {
      drawNoBoard(ctx, cssW, cssH, '棋盘快照为空');
      return;
    }
    var entry = selectedEntry();
    var overlay = entry && entry.overlay ? entry.overlay : {};
    var units = entry && Array.isArray(entry.units) && entry.units.length > 0 ? entry.units : (Array.isArray(battle.units) ? battle.units : []);
    var doors = entry && Array.isArray(entry.doors) && entry.doors.length > 0 ? entry.doors : (Array.isArray(battle.doors) ? battle.doors : []);
    var vx = 0, vy = 0, vw = bw, vh = bh;
    if (!state.fullMap) {
      var minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
      var count = 0;
      function includeCell(x, y) {
        if (!Number.isFinite(x) || !Number.isFinite(y)) return;
        minX = Math.min(minX, x); maxX = Math.max(maxX, x);
        minY = Math.min(minY, y); maxY = Math.max(maxY, y);
        count += 1;
      }
      if (Array.isArray(overlay.actor_cell)) includeCell(Number(overlay.actor_cell[0]), Number(overlay.actor_cell[1]));
      if (Array.isArray(overlay.path)) {
        for (var pi = 0; pi < overlay.path.length; pi += 1) {
          var pc = overlay.path[pi];
          if (Array.isArray(pc)) includeCell(Number(pc[0]), Number(pc[1]));
        }
      }
      if (Array.isArray(overlay.dest_cell)) includeCell(Number(overlay.dest_cell[0]), Number(overlay.dest_cell[1]));
      if (Array.isArray(overlay.target_cells)) {
        for (var ti = 0; ti < overlay.target_cells.length; ti += 1) {
          var tc = overlay.target_cells[ti];
          if (Array.isArray(tc)) includeCell(Number(tc[0]), Number(tc[1]));
        }
      }
      if (Array.isArray(overlay.centers)) {
        var rad = Math.max(0, Number(overlay.radius || 0));
        for (var ci = 0; ci < overlay.centers.length; ci += 1) {
          var cc = overlay.centers[ci];
          if (Array.isArray(cc)) {
            var cx0 = Number(cc[0]);
            var cy0 = Number(cc[1]);
            includeCell(cx0 - rad, cy0 - rad);
            includeCell(cx0 + rad, cy0 + rad);
          }
        }
      }
      function includeUnitsNearby() {
        var included = 0;
        for (var ui = 0; ui < units.length; ui += 1) {
          var u = units[ui];
          if (!u || !Array.isArray(u.cell)) continue;
          var ux = Number(u.cell[0]);
          var uy = Number(u.cell[1]);
          if (!Number.isFinite(ux) || !Number.isFinite(uy)) continue;
          if (count === 0 || (ux >= minX - 5 && ux <= maxX + 5 && uy >= minY - 5 && uy <= maxY + 5)) {
            includeCell(ux, uy);
            included += 1;
          }
        }
        if (included === 0 && entry && entry.actor && Array.isArray(entry.actor.cell)) {
          includeCell(Number(entry.actor.cell[0]), Number(entry.actor.cell[1]));
        }
      }
      includeUnitsNearby();
      if (count === 0) {
        vx = 0; vy = 0; vw = bw; vh = bh;
      } else {
        minX -= 2; minY -= 2; maxX += 2; maxY += 2;
        var needW = Math.max(14, maxX - minX + 1);
        var needH = Math.max(10, maxY - minY + 1);
        var centerX = (minX + maxX) / 2;
        var centerY = (minY + maxY) / 2;
        minX = Math.floor(centerX - needW / 2);
        minY = Math.floor(centerY - needH / 2);
        maxX = minX + needW - 1;
        maxY = minY + needH - 1;
        if (minX < 0) { maxX -= minX; minX = 0; }
        if (minY < 0) { maxY -= minY; minY = 0; }
        if (maxX >= bw) { minX -= (maxX - bw + 1); maxX = bw - 1; }
        if (maxY >= bh) { minY -= (maxY - bh + 1); maxY = bh - 1; }
        minX = Math.max(0, minX); minY = Math.max(0, minY);
        vx = minX; vy = minY; vw = Math.max(1, maxX - minX + 1); vh = Math.max(1, maxY - minY + 1);
      }
    }
    ctx.fillStyle = '#070c12';
    ctx.fillRect(0, 0, cssW, cssH);
    var pad = 12;
    var cs = Math.min((cssW - pad * 2) / vw, (cssH - pad * 2) / vh);
    cs = Math.max(2, cs);
    var ox = pad + (cssW - pad * 2 - vw * cs) / 2;
    var oy = pad + (cssH - pad * 2 - vh * cs) / 2;
    state.geom = { cs: cs, ox: ox, oy: oy, vx: vx, vy: vy, vw: vw, vh: vh, cssW: cssW, cssH: cssH };
    function px(x) { return ox + (Number(x) - vx + 0.5) * cs; }
    function py(y) { return oy + (Number(y) - vy + 0.5) * cs; }
    var cellColors = ['#0f1821', '#1d3b4d', '#2a3441', '#3a4656', '#0d2f4a'];
    var rows = board.rows || [];
    var doorMap = {};
    for (var di = 0; di < doors.length; di += 1) {
      var d = doors[di];
      if (Array.isArray(d) && d.length >= 3) doorMap[Number(d[0]) + ',' + Number(d[1])] = Boolean(d[2]);
    }
    var propSet = {};
    if (Array.isArray(board.props)) {
      for (var pr = 0; pr < board.props.length; pr += 1) {
        var pcell = board.props[pr];
        if (Array.isArray(pcell) && pcell.length >= 2) propSet[Number(pcell[0]) + ',' + Number(pcell[1])] = true;
      }
    }
    var yStart = Math.max(0, Math.floor(vy));
    var yEnd = Math.min(bh, Math.ceil(vy + vh));
    var xStart = Math.max(0, Math.floor(vx));
    var xEnd = Math.min(bw, Math.ceil(vx + vw));
    for (var y = yStart; y < yEnd; y += 1) {
      var row = String(rows[y] || '');
      for (var x = xStart; x < xEnd; x += 1) {
        var ch = row.charAt(x);
        var code = ch >= '0' && ch <= '4' ? Number(ch) : 0;
        var sx = ox + (x - vx) * cs;
        var sy = oy + (y - vy) * cs;
        ctx.fillStyle = cellColors[code];
        ctx.fillRect(sx, sy, Math.ceil(cs) + 0.5, Math.ceil(cs) + 0.5);
        var dk = x + ',' + y;
        if (Object.prototype.hasOwnProperty.call(doorMap, dk)) {
          ctx.fillStyle = doorMap[dk] ? '#1e3a35' : '#3b2f1e';
          ctx.fillRect(sx + 0.5, sy + 0.5, Math.max(1, cs - 1), Math.max(1, cs - 1));
          ctx.strokeStyle = doorMap[dk] ? '#38b2ac' : '#d69e2e';
          ctx.lineWidth = Math.max(1, cs * 0.12);
          ctx.strokeRect(sx + 0.5, sy + 0.5, Math.max(1, cs - 1), Math.max(1, cs - 1));
        }
        if (Object.prototype.hasOwnProperty.call(propSet, dk)) {
          ctx.fillStyle = 'rgba(244, 210, 122, 0.28)';
          ctx.fillRect(sx + cs * 0.35, sy + cs * 0.35, Math.max(1, cs * 0.3), Math.max(1, cs * 0.3));
        }
      }
    }
    if (cs >= 9) {
      ctx.strokeStyle = 'rgba(147, 161, 176, 0.08)';
      ctx.lineWidth = 1;
      for (var gx = xStart; gx <= xEnd; gx += 1) {
        var lx = ox + (gx - vx) * cs;
        ctx.beginPath(); ctx.moveTo(lx, oy + (yStart - vy) * cs); ctx.lineTo(lx, oy + (yEnd - vy) * cs); ctx.stroke();
      }
      for (var gy = yStart; gy <= yEnd; gy += 1) {
        var ly = oy + (gy - vy) * cs;
        ctx.beginPath(); ctx.moveTo(ox + (xStart - vx) * cs, ly); ctx.lineTo(ox + (xEnd - vx) * cs, ly); ctx.stroke();
      }
    }
    if (Array.isArray(overlay.centers)) {
      var radius = Math.max(0, Number(overlay.radius || 0));
      for (var c2 = 0; c2 < overlay.centers.length; c2 += 1) {
        var ctr = overlay.centers[c2];
        if (!Array.isArray(ctr)) continue;
        var ccx = Number(ctr[0]);
        var ccy = Number(ctr[1]);
        var rx0 = ox + (ccx - radius - vx) * cs;
        var ry0 = oy + (ccy - radius - vy) * cs;
        var rw = (radius * 2 + 1) * cs;
        ctx.fillStyle = 'rgba(255, 123, 123, 0.10)';
        ctx.fillRect(rx0, ry0, rw, rw);
        ctx.strokeStyle = 'rgba(255, 123, 123, 0.55)';
        ctx.lineWidth = 1.5;
        if (ctx.setLineDash) ctx.setLineDash([4, 3]);
        ctx.strokeRect(rx0, ry0, rw, rw);
        if (ctx.setLineDash) ctx.setLineDash([]);
      }
    }
    var pathCells = Array.isArray(overlay.path) ? overlay.path.filter(function (c) { return Array.isArray(c) && c.length >= 2; }) : [];
    if (pathCells.length > 0) {
      ctx.strokeStyle = '#f4d27a';
      ctx.lineWidth = Math.max(1.6, cs * 0.14);
      ctx.lineJoin = 'round';
      ctx.lineCap = 'round';
      ctx.beginPath();
      for (var pidx = 0; pidx < pathCells.length; pidx += 1) {
        var qx = px(pathCells[pidx][0]);
        var qy = py(pathCells[pidx][1]);
        if (pidx === 0) ctx.moveTo(qx, qy);
        else ctx.lineTo(qx, qy);
      }
      ctx.stroke();
      if (pathCells.length > 1) {
        var lastCell = pathCells[pathCells.length - 1];
        var prevCell = pathCells[pathCells.length - 2];
        var ex = px(lastCell[0]);
        var ey = py(lastCell[1]);
        var angle = Math.atan2(Number(lastCell[1]) - Number(prevCell[1]), Number(lastCell[0]) - Number(prevCell[0]));
        var ah = Math.max(5, cs * 0.4);
        ctx.fillStyle = '#f4d27a';
        ctx.beginPath();
        ctx.moveTo(ex, ey);
        ctx.lineTo(ex - ah * Math.cos(angle - Math.PI / 6), ey - ah * Math.sin(angle - Math.PI / 6));
        ctx.lineTo(ex - ah * Math.cos(angle + Math.PI / 6), ey - ah * Math.sin(angle + Math.PI / 6));
        ctx.closePath();
        ctx.fill();
      }
    }
    if (Array.isArray(overlay.target_cells)) {
      for (var t2 = 0; t2 < overlay.target_cells.length; t2 += 1) {
        var tcell = overlay.target_cells[t2];
        if (!Array.isArray(tcell)) continue;
        var tx = ox + (Number(tcell[0]) - vx) * cs;
        var ty = oy + (Number(tcell[1]) - vy) * cs;
        ctx.strokeStyle = 'rgba(255, 123, 123, 0.85)';
        ctx.lineWidth = Math.max(1.5, cs * 0.1);
        ctx.strokeRect(tx + 1, ty + 1, Math.max(1, cs - 2), Math.max(1, cs - 2));
      }
    }
    if (Array.isArray(overlay.dest_cell)) {
      var dx = px(overlay.dest_cell[0]);
      var dy = py(overlay.dest_cell[1]);
      var dr = Math.max(3, cs * 0.24);
      ctx.strokeStyle = '#7fc4ff';
      ctx.lineWidth = Math.max(1.2, cs * 0.09);
      ctx.beginPath();
      ctx.moveTo(dx, dy - dr); ctx.lineTo(dx + dr, dy); ctx.lineTo(dx, dy + dr); ctx.lineTo(dx - dr, dy); ctx.closePath();
      ctx.stroke();
    }
    var targetIds = Array.isArray(overlay.target_unit_ids) ? overlay.target_unit_ids : [];
    var actorId = entry && entry.actor ? Number(entry.actor.id) : -999;
    var actorCell = Array.isArray(overlay.actor_cell) ? overlay.actor_cell : null;
    if (actorCell) {
      var ax = ox + (Number(actorCell[0]) - vx) * cs;
      var ay = oy + (Number(actorCell[1]) - vy) * cs;
      ctx.strokeStyle = 'rgba(244, 210, 122, 0.75)';
      ctx.lineWidth = Math.max(1.2, cs * 0.09);
      ctx.strokeRect(ax + 1, ay + 1, Math.max(1, cs - 2), Math.max(1, cs - 2));
    }
    for (var ui2 = 0; ui2 < units.length; ui2 += 1) {
      var unit = units[ui2];
      if (!unit || !Array.isArray(unit.cell)) continue;
      var ux2 = Number(unit.cell[0]);
      var uy2 = Number(unit.cell[1]);
      if (!Number.isFinite(ux2) || !Number.isFinite(uy2)) continue;
      if (ux2 < vx - 1 || ux2 > vx + vw || uy2 < vy - 1 || uy2 > vy + vh) continue;
      var cxu = px(ux2);
      var cyu = py(uy2);
      var radius2 = Math.max(3.2, Math.min(13, cs * 0.36));
      var status = String(unit.status || 'active');
      var alpha = status === 'downed' ? 0.4 : 1;
      ctx.globalAlpha = alpha;
      ctx.fillStyle = unit.side === 'ENEMY' ? '#ff7b7b' : '#7fc4ff';
      if (unit.scripted_idle) ctx.fillStyle = '#93a1b0';
      ctx.beginPath();
      ctx.arc(cxu, cyu, radius2, 0, Math.PI * 2);
      ctx.fill();
      ctx.globalAlpha = 1;
      ctx.strokeStyle = '#070c12';
      ctx.lineWidth = Math.max(1, radius2 * 0.18);
      ctx.stroke();
      if (Number(unit.id) === actorId) {
        ctx.strokeStyle = '#f4d27a';
        ctx.lineWidth = Math.max(1.5, radius2 * 0.22);
        ctx.beginPath(); ctx.arc(cxu, cyu, radius2 + 2.2, 0, Math.PI * 2); ctx.stroke();
      }
      if (targetIds.indexOf(Number(unit.id)) >= 0) {
        ctx.strokeStyle = '#ffb07a';
        ctx.lineWidth = Math.max(1.4, radius2 * 0.2);
        ctx.beginPath(); ctx.arc(cxu, cyu, radius2 + 4.2, 0, Math.PI * 2); ctx.stroke();
      }
      if (cs >= 9) {
        var fontSize = Math.max(9, Math.min(12, cs * 0.5));
        ctx.font = fontSize + 'px "Source Han Sans", "Microsoft YaHei", sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'top';
        ctx.fillStyle = 'rgba(7, 12, 18, 0.78)';
        var labelW = ctx.measureText(shortName(unit.name)).width + 4;
        ctx.fillRect(cxu - labelW / 2, cyu + radius2 + 1.5, labelW, fontSize + 2);
        ctx.fillStyle = '#e8e2d4';
        ctx.fillText(shortName(unit.name), cxu, cyu + radius2 + 2);
      }
      state.hitUnits.push({ id: Number(unit.id), x: cxu, y: cyu, r: Math.max(radius2 + 4, 9) });
    }
    ctx.textAlign = 'left';
    ctx.textBaseline = 'top';
    var caption = (entry ? ('第 ' + Number(entry.round || 0) + ' 回合') : '初始棋盘') + (state.fullMap ? '，全图' : '，聚焦行动区域');
    ctx.font = '11px "Source Han Sans", "Microsoft YaHei", sans-serif';
    var capW = ctx.measureText(caption).width + 12;
    ctx.fillStyle = 'rgba(7, 12, 18, 0.72)';
    ctx.fillRect(8, 8, capW, 20);
    ctx.fillStyle = '#93a1b0';
    ctx.fillText(caption, 14, 12);
  }

  function selectEvent(entryId) {
    if (!findEntry(state.displayBattle, entryId)) return;
    state.selectedId = entryId;
    state.followLatest = false;
    renderAll();
  }

  function selectLatest() {
    state.viewBattleId = null;
    state.followLatest = true;
    state.selectedId = null;
    ensureSelection();
    renderAll();
  }

  function selectUnitLatest(unitId) {
    var events = displayEvents();
    var found = null;
    for (var i = events.length - 1; i >= 0; i -= 1) {
      var e = events[i];
      if (!e) continue;
      var isActor = e.actor && Number(e.actor.id) === Number(unitId);
      var isTarget = e.overlay && Array.isArray(e.overlay.target_unit_ids) && e.overlay.target_unit_ids.map(Number).indexOf(Number(unitId)) >= 0;
      if (isActor || isTarget) { found = e; break; }
    }
    var name = '';
    var allUnits = (state.displayBattle && Array.isArray(state.displayBattle.units) ? state.displayBattle.units : []).concat(displayEvents().map(function (x) { return x.actor || {}; }));
    for (var j = 0; j < allUnits.length; j += 1) {
      if (allUnits[j] && Number(allUnits[j].id) === Number(unitId) && allUnits[j].name) { name = allUnits[j].name; break; }
    }
    if (!found) {
      setBoardHint((name || ('u' + unitId)) + ' 在本场暂无行动记录');
      return;
    }
    state.selectedId = found.id;
    state.followLatest = false;
    renderAll();
    setBoardHint('已定位 ' + (name || ('u' + unitId)) + ' 的最近一步：第 ' + Number(found.round || 0) + ' 回合 ' + entryActionText(found));
  }

  function onBattleStart(payload) {
    if (!payload || !payload.battle) return;
    var battle = payload.battle;
    state.liveBattle = battle;
    state.liveBattleId = payload.liveBattleId || battle.battleId;
    upsertSummaryFromBattle(battle);
    if (state.viewBattleId === null) {
      state.displayBattle = battle;
      state.followLatest = true;
      state.selectedId = null;
      ensureSelection();
    }
    renderAll();
  }

  function onEntryEvent(payload) {
    if (!payload || !payload.entry) return;
    var entry = payload.entry;
    var battleId = payload.battleId;
    if (state.liveBattle && state.liveBattle.battleId === battleId) {
      upsertEntry(state.liveBattle, entry);
      if (Array.isArray(entry.units) && entry.units.length > 0) state.liveBattle.units = entry.units;
      if (Array.isArray(entry.doors)) state.liveBattle.doors = entry.doors;
      upsertSummaryFromBattle(state.liveBattle);
    }
    if (state.displayBattle && state.displayBattle.battleId === battleId) {
      if (state.displayBattle !== state.liveBattle) {
        upsertEntry(state.displayBattle, entry);
        if (Array.isArray(entry.units) && entry.units.length > 0) state.displayBattle.units = entry.units;
        if (Array.isArray(entry.doors)) state.displayBattle.doors = entry.doors;
      }
      if (state.followLatest && state.viewBattleId === null) state.selectedId = entry.id;
      ensureSelection();
      renderAll();
    } else if (state.battles.length > 0) {
      populateBattleSelect();
    }
  }

  function onBattleEnd(payload) {
    if (!payload || !payload.battleId) return;
    var endedAt = payload.endedAt || Date.now();
    if (state.liveBattle && state.liveBattle.battleId === payload.battleId) {
      state.liveBattle.endedAt = endedAt;
      state.liveBattle.result = payload.result || '';
      upsertSummaryFromBattle(state.liveBattle);
    }
    if (state.displayBattle && state.displayBattle.battleId === payload.battleId) {
      state.displayBattle.endedAt = endedAt;
      state.displayBattle.result = payload.result || '';
      renderAll();
    } else {
      populateBattleSelect();
    }
  }

  function connectStream() {
    if (typeof EventSource === 'undefined') {
      setConnected(false);
      setError('浏览器不支持 SSE 实时推送，请手动刷新状态。');
      return;
    }
    if (state.stream) {
      try { state.stream.close(); } catch (err) { /* ignore */ }
    }
    var es = new EventSource('/api/ai/stream');
    state.stream = es;
    es.onopen = function () {
      setConnected(true);
      setError('');
      fetchState();
    };
    es.onerror = function () {
      setConnected(false);
    };
    es.addEventListener('ai_snapshot', function (event) {
      try { applyServerState(JSON.parse(event.data)); } catch (err) { setError('实时快照解析失败'); }
    });
    es.addEventListener('ai_battle', function (event) {
      try { onBattleStart(JSON.parse(event.data)); } catch (err) { /* ignore */ }
    });
    es.addEventListener('ai_event', function (event) {
      try { onEntryEvent(JSON.parse(event.data)); } catch (err) { /* ignore */ }
    });
    es.addEventListener('ai_battle_end', function (event) {
      try { onBattleEnd(JSON.parse(event.data)); } catch (err) { /* ignore */ }
    });
  }

  function renderAll() {
    populateBattleSelect();
    syncRoundOptions();
    ensureSelection();
    renderToolbar();
    renderTimeline();
    renderDetail();
  }

  function activate() {
    if (!state.initialized) {
      init();
      return;
    }
    renderAll();
    fetchState();
  }

  function bindEvents() {
    var battleSelect = $('aiBattleSelect');
    if (battleSelect) {
      battleSelect.addEventListener('change', function () {
        var value = battleSelect.value;
        if (value === 'live') {
          backToLive();
        } else {
          fetchHistoryBattle(value);
        }
      });
    }
    var roundFilter = $('aiRoundFilter');
    if (roundFilter) {
      roundFilter.addEventListener('change', function () {
        state.roundFilter = roundFilter.value || 'all';
        ensureSelection();
        renderAll();
      });
    }
    var sideFilter = $('aiSideFilter');
    if (sideFilter) {
      sideFilter.addEventListener('change', function () {
        state.sideFilter = sideFilter.value || 'all';
        ensureSelection();
        renderAll();
      });
    }
    var follow = $('aiFollowCheck');
    if (follow) {
      follow.addEventListener('change', function () {
        state.followLatest = Boolean(follow.checked);
        if (state.followLatest && state.viewBattleId === null) {
          ensureSelection();
        }
        renderAll();
      });
    }
    var backBtn = $('aiBackLiveBtn');
    if (backBtn) backBtn.addEventListener('click', backToLive);
    var refreshBtn = $('aiRefreshBtn');
    if (refreshBtn) {
      refreshBtn.addEventListener('click', function () {
        if (state.viewBattleId) fetchHistoryBattle(state.viewBattleId);
        else fetchState().then(fetchBattles);
      });
    }
    var fullMap = $('aiFullMapCheck');
    if (fullMap) {
      fullMap.addEventListener('change', function () {
        state.fullMap = Boolean(fullMap.checked);
        renderBoard();
      });
    }
    var timeline = $('aiTimeline');
    if (timeline) {
      timeline.addEventListener('click', function (event) {
        var node = event.target && event.target.closest ? event.target.closest('.ai-timeline-item') : null;
        if (!node || !node.dataset.entryId) return;
        selectEvent(node.dataset.entryId);
      });
    }
    var canvas = $('aiBoardCanvas');
    if (canvas) {
      canvas.addEventListener('click', function (event) {
        var rect = canvas.getBoundingClientRect();
        if (!rect.width || !rect.height) return;
        var scaleX = (state.geom && state.geom.cssW ? state.geom.cssW : rect.width) / rect.width;
        var scaleY = (state.geom && state.geom.cssH ? state.geom.cssH : rect.height) / rect.height;
        var cx = (event.clientX - rect.left) * scaleX;
        var cy = (event.clientY - rect.top) * scaleY;
        var best = null;
        var bestDist = Infinity;
        for (var i = 0; i < state.hitUnits.length; i += 1) {
          var hit = state.hitUnits[i];
          var d = Math.hypot(cx - hit.x, cy - hit.y);
          if (d <= hit.r && d < bestDist) { best = hit; bestDist = d; }
        }
        if (best) selectUnitLatest(best.id);
      });
    }
    window.addEventListener('resize', function () {
      if (document.body.classList.contains('view-ai')) renderBoard();
    });
    window.addEventListener('dashboard:viewchange', function (event) {
      if (event && event.detail && event.detail.view === 'ai') activate();
    });
  }

  function init() {
    if (state.initialized) return;
    state.initialized = true;
    bindEvents();
    fetchState();
    connectStream();
    state.pollTimer = setInterval(function () {
      if (!state.connected && document.body.classList.contains('view-ai')) fetchState();
    }, 3500);
    if (document.body.classList.contains('view-ai')) renderAll();
  }

  window.AiDashboard = {
    activate: activate,
    refresh: function () { return fetchState(); },
    state: state,
  };

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
