(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var CATEGORY_LABELS = {
    terrain: '地形', grass: '植被', trees: '树木', debris: '碎石',
    walls: '墙体', filth: '污渍', furniture: '家具',
  };
  var BASE_PX = 32;
  var state = {
    data: null,
    selectedPath: null,
    category: 'all',
    search: '',
    sort: 'usage',
    only32: false,
    loading: false,
    hasLoaded: false,
    stream: null,
    streamState: 'connecting',
    pollTimer: null,
    lastUpdated: null,
    copyTimer: null,
  };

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

  function clearNode(node) {
    if (!node) return;
    while (node.firstChild) node.removeChild(node.firstChild);
  }

  function fmtInt(value) {
    return Math.round(Number(value) || 0).toLocaleString('en-US');
  }

  function fmtPct(value) {
    var pct = (Number(value) || 0) * 100;
    if (pct >= 10) return pct.toFixed(1) + '%';
    if (pct >= 1) return pct.toFixed(1) + '%';
    return pct.toFixed(2) + '%';
  }

  function fmtBytes(bytes) {
    var n = Number(bytes) || 0;
    if (n < 1024) return n + ' B';
    if (n < 1024 * 1024) return (n / 1024).toFixed(1) + ' KB';
    return (n / 1024 / 1024).toFixed(2) + ' MB';
  }

  function fmtClock(value) {
    if (!value) return '—';
    var d = value instanceof Date ? value : new Date(value);
    if (Number.isNaN(d.getTime())) return '—';
    var pad = function (n) { return String(n).padStart(2, '0'); };
    return pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds());
  }

  function catLabel(id) {
    return CATEGORY_LABELS[id] || id || '未知';
  }

  function assetUrl(assetPath) {
    return '/api/map-assets/image?path=' + encodeURIComponent(assetPath);
  }

  function sizeText(asset) {
    return asset && asset.width && asset.height ? asset.width + '×' + asset.height : '未知';
  }

  function is32(asset) {
    return Boolean(asset && asset.width === BASE_PX && asset.height === BASE_PX);
  }

  function thumbEl(asset, sizeClass) {
    var box = el('div', 'asset-thumb ' + sizeClass);
    if (!asset || !asset.exists) {
      box.appendChild(el('span', 'thumb-missing', '缺图'));
      return box;
    }
    var img = document.createElement('img');
    img.src = assetUrl(asset.path);
    img.alt = '';
    img.loading = 'lazy';
    img.decoding = 'async';
    img.addEventListener('error', function () {
      clearNode(box);
      box.appendChild(el('span', 'thumb-missing', '加载失败'));
    });
    box.appendChild(img);
    return box;
  }

  function setLive(kind, text) {
    state.streamState = kind;
    var pill = $('assetsLiveState');
    var label = $('assetsLiveText');
    if (pill) pill.className = 'live-pill ' + kind;
    if (label) label.textContent = cleanText(text);
  }

  function showError(message) {
    var box = $('assetsError');
    if (!box) return;
    box.hidden = false;
    box.textContent = cleanText((state.data ? '实时扫描出现问题，已保留上一次成功数据：' : '无法读取地图素材统计：') + String(message || '未知错误'));
  }

  function clearError() {
    var box = $('assetsError');
    if (box) {
      box.hidden = true;
      box.textContent = '';
    }
  }

  function ensureSelected() {
    var assets = state.data && Array.isArray(state.data.assets) ? state.data.assets : [];
    if (!assets.length) { state.selectedPath = null; return; }
    var exists = assets.some(function (a) { return a.path === state.selectedPath; });
    if (!exists) state.selectedPath = assets[0].path;
  }

  function applyPayload(data) {
    if (!data || typeof data !== 'object' || !Array.isArray(data.assets) || !Array.isArray(data.maps) || !data.summary) {
      throw new Error('返回的素材统计结构不完整');
    }
    state.data = data;
    state.hasLoaded = true;
    state.lastUpdated = new Date(data.generated_at || Date.now());
    ensureSelected();
    clearError();
    renderAll();
  }

  function updateUpdatedText() {
    var node = $('assetsUpdated');
    if (!node) return;
    if (!state.lastUpdated) { node.textContent = '尚未加载'; return; }
    node.textContent = cleanText('最后更新 ' + fmtClock(state.lastUpdated) + '，实时监视中');
    if (state.streamState !== 'live') node.textContent = cleanText('最后更新 ' + fmtClock(state.lastUpdated));
  }

  function fetchAssets(manual) {
    if (state.loading) return;
    state.loading = true;
    if (manual) setLive(state.streamState === 'live' ? 'live' : 'connecting', '刷新中');
    fetch('/api/map-assets', { cache: 'no-store' })
      .then(function (res) {
        return res.text().then(function (text) {
          var parsed = null;
          try { parsed = JSON.parse(text); } catch (err) { throw new Error('HTTP ' + res.status + ' 返回的不是合法 JSON'); }
          if (!res.ok) throw new Error((parsed && parsed.error) || ('HTTP ' + res.status));
          return parsed;
        });
      })
      .then(function (data) {
        state.loading = false;
        applyPayload(data);
        if (state.streamState !== 'live') {
          setLive(state.hasLoaded ? 'connecting' : 'connecting', '数据已加载，连接实时监视');
          updateUpdatedText();
        }
      })
      .catch(function (err) {
        state.loading = false;
        handleLoadError(err);
      });
  }

  function handleLoadError(err) {
    var message = String(err && err.message ? err.message : err);
    showError(message);
    setLive('error', '加载失败');
    console.error('[map-assets] ' + message);
  }

  function stopPolling() {
    if (state.pollTimer) {
      clearInterval(state.pollTimer);
      state.pollTimer = null;
    }
  }

  function startPolling() {
    if (state.pollTimer) return;
    state.pollTimer = setInterval(function () { fetchAssets(false); }, 8000);
  }

  function connectStream() {
    if (typeof EventSource === 'undefined') {
      setLive('reconnecting', '轮询更新（浏览器不支持 SSE）');
      startPolling();
      return;
    }
    if (state.stream) {
      try { state.stream.close(); } catch (err) { /* ignore */ }
    }
    var stream = new EventSource('/api/map-assets/stream');
    state.stream = stream;
    stream.addEventListener('map_assets', function (event) {
      stopPolling();
      setLive('live', '实时监视中');
      try {
        applyPayload(JSON.parse(event.data));
        updateUpdatedText();
      } catch (err) {
        handleLoadError(err);
      }
    });
    stream.addEventListener('map_assets_error', function (event) {
      var payload = null;
      try { payload = JSON.parse(event.data); } catch (err) { payload = null; }
      var message = payload && payload.error ? payload.error : '地图素材扫描失败';
      showError(message);
      setLive('error', '扫描失败');
      console.error('[map-assets] ' + message);
    });
    stream.onopen = function () {
      stopPolling();
      setLive('live', '实时监视中');
      updateUpdatedText();
      if (!state.hasLoaded) fetchAssets(false);
    };
    stream.onerror = function () {
      setLive('reconnecting', '重连中');
      updateUpdatedText();
      startPolling();
    };
  }

  function getFilteredAssets() {
    var data = state.data;
    if (!data) return [];
    var needle = state.search.trim().toLowerCase();
    var list = data.assets.filter(function (a) {
      if (state.category !== 'all') {
        var hasCat = (a.categories || []).some(function (c) { return c.id === state.category; });
        if (!hasCat) return false;
      }
      if (state.only32 && !is32(a)) return false;
      if (!needle) return true;
      var haystack = [a.name, a.path, a.directory, a.primary_category, catLabel(a.primary_category)]
        .concat(a.source_items || [])
        .concat((a.categories || []).map(function (c) { return catLabel(c.id); }))
        .join(' ').toLowerCase();
      return haystack.indexOf(needle) >= 0;
    });
    list = list.slice();
    if (state.sort === 'name') {
      list.sort(function (a, b) { return a.name.localeCompare(b.name) || (a.path < b.path ? -1 : a.path > b.path ? 1 : 0); });
    } else if (state.sort === 'size') {
      list.sort(function (a, b) {
        var sa = (a.width || 0) * 10000 + (a.height || 0);
        var sb = (b.width || 0) * 10000 + (b.height || 0);
        return (sb - sa) || (b.total - a.total) || a.path.localeCompare(b.path);
      });
    } else if (state.sort === 'maps') {
      list.sort(function (a, b) { return (b.map_count - a.map_count) || (b.total - a.total) || a.path.localeCompare(b.path); });
    } else {
      list.sort(function (a, b) { return (a.rank - b.rank); });
    }
    return list;
  }

  function renderKpis() {
    var data = state.data;
    if (!data) return;
    var s = data.summary;
    var setText = function (id, text) { var n = $(id); if (n) n.textContent = cleanText(text); };
    setText('assetsKpiAssets', fmtInt(s.asset_count));
    setText('assetsKpiPlacements', fmtInt(s.placement_total));
    setText('assetsKpiMaps', fmtInt(s.map_count));
    if (s.top_asset) {
      setText('assetsKpiTopShare', fmtPct(s.top_asset.share));
      setText('assetsKpiTopName', s.top_asset.name + '，' + fmtInt(s.top_asset.total) + ' 次');
    } else {
      setText('assetsKpiTopShare', '—');
      setText('assetsKpiTopName', '暂无数据');
    }
    var missing = $('assetsKpiMissing');
    if (missing) {
      missing.textContent = cleanText(fmtInt(s.missing_asset_count));
      missing.className = 'kpi-value ' + (s.missing_asset_count > 0 ? 'red' : 'green');
    }
    var missingMeta = missing && missing.parentNode ? missing.parentNode.querySelector('.kpi-meta') : null;
    if (missingMeta) missingMeta.textContent = s.missing_asset_count > 0 ? '有源文件缺失，请检查缺失清单' : '全部源文件存在';
  }

  function renderCategoryChips() {
    var box = $('assetCategoryChips');
    if (!box || !state.data) return;
    clearNode(box);
    var total = state.data.summary.asset_count;
    var items = [{ id: 'all', assets: total }].concat(state.data.summary.categories || []);
    items.forEach(function (item) {
      var btn = el('button', 'chip' + (state.category === item.id ? ' active' : ''));
      btn.type = 'button';
      btn.dataset.category = item.id;
      btn.setAttribute('aria-pressed', state.category === item.id ? 'true' : 'false');
      btn.appendChild(document.createTextNode(item.id === 'all' ? '全部' : catLabel(item.id)));
      btn.appendChild(el('span', 'num', fmtInt(item.assets)));
      box.appendChild(btn);
    });
  }

  function renderResultSummary(filtered) {
    var data = state.data;
    if (!data) return;
    var sum = filtered.reduce(function (acc, a) { return acc + a.total; }, 0);
    var text = '显示 ' + fmtInt(filtered.length) + ' / ' + fmtInt(data.summary.asset_count) + ' 项素材，共 ' + fmtInt(sum) + ' 次出现';
    var node = $('assetsResultSummary');
    if (node) node.textContent = cleanText(text);
    var countNode = $('assetsTableCount');
    if (countNode) countNode.textContent = cleanText(fmtInt(filtered.length) + ' 项');
  }

  function renderPriority() {
    var box = $('assetsPriority');
    if (!box || !state.data) return;
    clearNode(box);
    var top = state.data.assets.slice(0, 8);
    if (!top.length) {
      box.appendChild(el('div', 'asset-empty', '当前没有素材统计数据。'));
      return;
    }
    var maxTotal = top[0].total || 1;
    top.forEach(function (asset) {
      var card = el('button', 'priority-card' + (asset.path === state.selectedPath ? ' selected' : ''));
      card.type = 'button';
      card.dataset.path = asset.path;
      card.setAttribute('aria-label', '查看第 ' + asset.rank + ' 名素材 ' + asset.name);
      var topRow = el('div', 'priority-top');
      topRow.appendChild(el('span', 'priority-rank', '#' + asset.rank));
      topRow.appendChild(thumbEl(asset, 'thumb-md'));
      var names = el('div', 'priority-names');
      names.appendChild(el('div', 'priority-name', asset.name));
      names.appendChild(el('div', 'priority-dir', asset.directory));
      topRow.appendChild(names);
      card.appendChild(topRow);
      var figures = el('div', 'priority-figures');
      var count = el('div', 'priority-count');
      count.appendChild(document.createTextNode(fmtInt(asset.total)));
      count.appendChild(el('small', '', '次'));
      figures.appendChild(count);
      var meta = el('div', 'priority-meta');
      meta.appendChild(document.createTextNode('占比 ' + fmtPct(asset.share)));
      meta.appendChild(document.createElement('br'));
      meta.appendChild(document.createTextNode('覆盖 ' + asset.map_count + ' 关，' + sizeText(asset)));
      figures.appendChild(meta);
      card.appendChild(figures);
      var bar = el('div', 'priority-bar');
      var fill = el('i');
      fill.style.width = Math.max(3, Math.round((asset.total / maxTotal) * 100)) + '%';
      bar.appendChild(fill);
      card.appendChild(bar);
      var foot = el('div', 'priority-foot');
      foot.appendChild(el('span', 'category-badge cat-' + asset.primary_category, catLabel(asset.primary_category)));
      foot.appendChild(el('span', '', is32(asset) ? '32px 基准' : (asset.width ? asset.width + 'px 素材' : '文件缺失')));
      card.appendChild(foot);
      box.appendChild(card);
    });
  }

  function renderTable(filtered) {
    var body = $('assetsTableBody');
    if (!body) return;
    var wrap = body.closest ? body.closest('.assets-table-wrap') : null;
    var scrollTop = wrap ? wrap.scrollTop : 0;
    clearNode(body);
    if (!filtered.length) {
      var emptyRow = document.createElement('tr');
      var emptyCell = el('td', 'table-empty', '没有匹配的素材，试试清空搜索或切换分类。');
      emptyCell.colSpan = 7;
      emptyRow.appendChild(emptyCell);
      body.appendChild(emptyRow);
      return;
    }
    var topTotal = state.data && state.data.assets.length ? state.data.assets[0].total || 1 : 1;
    var frag = document.createDocumentFragment();
    filtered.forEach(function (asset) {
      var tr = document.createElement('tr');
      tr.dataset.path = asset.path;
      if (asset.path === state.selectedPath) tr.className = 'selected';
      var rankTd = el('td', 'num');
      var rank = el('span', 'rank-chip' + (asset.rank <= 3 ? ' rank-top' + asset.rank : ''), '#' + asset.rank);
      rankTd.appendChild(rank);
      tr.appendChild(rankTd);

      var assetTd = document.createElement('td');
      var cell = el('div', 'asset-cell');
      cell.appendChild(thumbEl(asset, 'thumb-sm'));
      var text = el('div', 'asset-cell-text');
      var nameBtn = el('button', 'asset-name-btn', asset.name);
      nameBtn.type = 'button';
      nameBtn.dataset.path = asset.path;
      nameBtn.title = asset.path;
      nameBtn.setAttribute('aria-label', '查看素材 ' + asset.name + ' 详情');
      text.appendChild(nameBtn);
      text.appendChild(el('div', 'asset-dir', asset.directory));
      cell.appendChild(text);
      assetTd.appendChild(cell);
      tr.appendChild(assetTd);

      var catTd = document.createElement('td');
      var badge = el('span', 'category-badge cat-' + asset.primary_category, catLabel(asset.primary_category));
      badge.title = (asset.categories || []).map(function (c) { return catLabel(c.id) + ' ' + fmtInt(c.count) + ' 次'; }).join('，');
      catTd.appendChild(badge);
      if ((asset.categories || []).length > 1) {
        catTd.appendChild(document.createTextNode(' '));
        catTd.appendChild(el('span', 'size-note', '+' + (asset.categories.length - 1)));
      }
      tr.appendChild(catTd);

      var countTd = el('td', 'num');
      countTd.appendChild(el('span', 'count-cell' + (asset.rank === 1 ? ' top-count' : ''), fmtInt(asset.total)));
      tr.appendChild(countTd);

      var shareTd = document.createElement('td');
      var shareCell = el('div', 'share-cell');
      var bar = el('div', 'share-bar');
      var fill = el('i');
      fill.style.width = Math.max(2, Math.round((asset.total / topTotal) * 100)) + '%';
      bar.appendChild(fill);
      shareCell.appendChild(bar);
      shareCell.appendChild(el('span', 'share-text', fmtPct(asset.share)));
      shareTd.appendChild(shareCell);
      tr.appendChild(shareTd);

      var mapsTd = el('td', 'num');
      var mapsCell = el('span', 'maps-cell');
      mapsCell.appendChild(el('b', '', fmtInt(asset.map_count)));
      mapsCell.appendChild(document.createTextNode(' 关'));
      mapsTd.appendChild(mapsCell);
      tr.appendChild(mapsTd);

      var sizeTd = document.createElement('td');
      var sizeCell = el('div', 'size-cell');
      sizeCell.appendChild(el('span', '', asset.exists ? sizeText(asset) : '文件缺失'));
      if (asset.exists) sizeCell.appendChild(el('span', 'size-note', is32(asset) ? '基准' : (asset.width && asset.width > BASE_PX ? '高像素' : '')));
      sizeTd.appendChild(sizeCell);
      tr.appendChild(sizeTd);

      frag.appendChild(tr);
    });
    body.appendChild(frag);
    if (wrap) wrap.scrollTop = scrollTop;
  }

  function syncSelectedClasses() {
    var rows = document.querySelectorAll('#assetsTableBody tr[data-path]');
    for (var i = 0; i < rows.length; i += 1) {
      rows[i].classList.toggle('selected', rows[i].dataset.path === state.selectedPath);
    }
    var cards = document.querySelectorAll('#assetsPriority .priority-card[data-path]');
    for (var j = 0; j < cards.length; j += 1) {
      cards[j].classList.toggle('selected', cards[j].dataset.path === state.selectedPath);
    }
  }

  function selectAsset(assetPath) {
    if (!assetPath || !state.data) return;
    if (!state.data.assets.some(function (a) { return a.path === assetPath; })) return;
    state.selectedPath = assetPath;
    syncSelectedClasses();
    renderDetail();
  }

  function copyToClipboard(text, statusNode) {
    var done = function (ok, message) {
      if (statusNode) {
        statusNode.textContent = cleanText(message);
        statusNode.className = 'copy-status' + (ok ? '' : ' error');
      }
      if (!ok) console.warn('[map-assets] ' + message);
    };
    var fallback = function () {
      try {
        var area = document.createElement('textarea');
        area.value = text;
        area.setAttribute('readonly', 'readonly');
        area.style.position = 'fixed';
        area.style.left = '-9999px';
        document.body.appendChild(area);
        area.select();
        var ok = document.execCommand('copy');
        document.body.removeChild(area);
        done(ok, ok ? '已复制 res:// 路径' : '复制失败，请手动选择路径');
      } catch (err) {
        done(false, '复制失败：' + String(err && err.message ? err.message : err));
      }
    };
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
      navigator.clipboard.writeText(text).then(function () { done(true, '已复制 res:// 路径'); }).catch(fallback);
    } else {
      fallback();
    }
  }

  function renderDetail() {
    var box = $('assetsDetailBody');
    if (!box) return;
    clearNode(box);
    if (!state.data) {
      box.className = 'detail-empty';
      box.textContent = '正在加载素材数据…';
      return;
    }
    var asset = state.data.assets.find(function (a) { return a.path === state.selectedPath; });
    if (!asset) {
      box.className = 'detail-empty';
      box.textContent = '点击排行中的素材查看出现关卡与替换信息。';
      return;
    }
    box.className = '';
    var card = el('div', 'detail-card');
    card.appendChild(thumbEl(asset, 'thumb-lg'));

    var titleRow = el('div', 'detail-title-row');
    var titleText = document.createElement('div');
    titleText.appendChild(el('div', 'detail-name', asset.name));
    titleText.appendChild(el('div', 'detail-dir', asset.directory + '，' + catLabel(asset.primary_category) + '，总榜第 ' + asset.rank + ' 名'));
    titleRow.appendChild(titleText);
    titleRow.appendChild(el('div', 'detail-rank', '#' + asset.rank));
    card.appendChild(titleRow);

    var pathBox = el('div', 'detail-path-box');
    pathBox.appendChild(document.createTextNode(asset.path));
    pathBox.appendChild(el('div', 'detail-disk', '磁盘路径：game/' + asset.path.replace(/^res:\/\//, '')));
    card.appendChild(pathBox);

    if (!asset.exists) {
      card.appendChild(el('div', 'missing-banner', '源文件缺失：地图正在引用 ' + asset.path + '，但磁盘上没有找到对应 PNG。请先补齐文件再替换。'));
    }

    var actions = el('div', 'detail-actions');
    var copyBtn = el('button', 'btn ghost btn-sm', '复制 res:// 路径');
    copyBtn.type = 'button';
    var copyStatus = el('span', 'copy-status');
    copyStatus.setAttribute('aria-live', 'polite');
    copyBtn.addEventListener('click', function () { copyToClipboard(asset.path, copyStatus); });
    actions.appendChild(copyBtn);
    actions.appendChild(copyStatus);
    card.appendChild(actions);

    var stats = el('div', 'detail-stats');
    var addStat = function (k, v) {
      var stat = el('div', 'detail-stat');
      stat.appendChild(el('div', 'k', k));
      stat.appendChild(el('div', 'v', v));
      stats.appendChild(stat);
    };
    addStat('出现次数', fmtInt(asset.total) + ' 次');
    addStat('全图占比', fmtPct(asset.share));
    addStat('覆盖关卡', asset.map_count + ' / ' + state.data.maps.length + ' 关');
    addStat('像素尺寸', sizeText(asset));
    addStat('文件大小', asset.exists ? fmtBytes(asset.bytes) : '文件缺失');
    addStat('主分类', catLabel(asset.primary_category) + (asset.categories.length > 1 ? '（+' + (asset.categories.length - 1) + ' 类）' : ''));
    card.appendChild(stats);

    var usageTitle = el('div', 'detail-section-title', '出现关卡');
    card.appendChild(usageTitle);
    var usageList = el('div', 'usage-list');
    var mapById = {};
    state.data.maps.forEach(function (m) { mapById[m.id] = m; });
    var usages = (asset.map_usage || []).slice().sort(function (a, b) { return b.count - a.count; });
    if (!usages.length) {
      usageList.appendChild(el('div', 'detail-note', '当前没有关卡铺设这张素材。'));
    }
    usages.forEach(function (u) {
      var map = mapById[u.id] || { title: u.id, volume: '', volume_title: '' };
      var row = el('div', 'usage-row');
      var head = el('div', 'usage-row-head');
      var mapLabel = map.title + (map.volume_title && map.volume_title !== map.title ? '，' + map.volume_title : '');
      var label = el('span', '', mapLabel);
      head.appendChild(label);
      head.appendChild(el('b', '', fmtInt(u.count) + ' 次'));
      row.appendChild(head);
      var bar = el('div', 'usage-bar');
      var fill = el('i');
      fill.style.width = Math.max(2, Math.round((u.count / (asset.total || 1)) * 100)) + '%';
      bar.appendChild(fill);
      row.appendChild(bar);
      usageList.appendChild(row);
    });
    card.appendChild(usageList);

    if ((asset.categories || []).length > 1) {
      card.appendChild(el('div', 'detail-section-title', '分类构成'));
      var catRows = el('div', 'usage-list');
      asset.categories.forEach(function (c) {
        var row = el('div', 'usage-row');
        var head = el('div', 'usage-row-head');
        head.appendChild(el('span', '', catLabel(c.id)));
        head.appendChild(el('b', '', fmtInt(c.count) + ' 次'));
        row.appendChild(head);
        catRows.appendChild(row);
      });
      card.appendChild(catRows);
    }

    if (asset.source_items && asset.source_items.length) {
      card.appendChild(el('div', 'detail-section-title', '家具 item（pieces 来源）'));
      var chips = el('div', 'detail-chips');
      asset.source_items.forEach(function (item) {
        chips.appendChild(el('span', 'tag gold', item));
      });
      card.appendChild(chips);
    }

    var note = el('p', 'detail-note', '替换提示：直接替换磁盘路径对应的 PNG 可保持 res:// 引用不变。保存后看板会通过文件监视自动重新统计像素、文件大小与出现次数；32×32 为当前地块基准。');
    card.appendChild(note);

    box.appendChild(card);
  }

  function renderMaps() {
    var box = $('assetsMaps');
    if (!box || !state.data) return;
    clearNode(box);
    var maps = state.data.maps;
    if (!maps.length) {
      box.appendChild(el('div', 'asset-empty', '没有正式关卡记录。'));
      return;
    }
    maps.forEach(function (map) {
      var card = el('div', 'map-card');
      var head = el('div', 'map-card-head');
      head.appendChild(el('div', 'map-title', map.title));
      head.appendChild(el('span', 'map-volume', map.volume));
      card.appendChild(head);
      var layerCount = Array.isArray(map.layers) ? map.layers.length : 0;
      card.appendChild(el('div', 'map-meta', map.width + '×' + map.height + ' 格，' + map.volume_title + '，' + layerCount + ' 个图层，' + fmtInt(map.prop_count) + ' 件家具'));
      var totals = el('div', 'map-totals');
      var total = el('div', 'map-total');
      total.appendChild(document.createTextNode(fmtInt(map.placement_total)));
      total.appendChild(el('small', '', '次素材铺设'));
      totals.appendChild(total);
      totals.appendChild(el('span', 'map-total-label', '占全图 ' + fmtPct(state.data.summary.placement_total ? map.placement_total / state.data.summary.placement_total : 0)));
      card.appendChild(totals);
      var usageForMap = state.data.assets.map(function (a) {
        var hit = (a.map_usage || []).find(function (u) { return u.id === map.id; });
        return hit ? { asset: a, count: hit.count } : null;
      }).filter(Boolean).sort(function (a, b) { return (b.count - a.count) || (a.asset.rank - b.asset.rank); }).slice(0, 3);
      if (usageForMap.length) {
        var list = el('ul', 'map-top-list');
        usageForMap.forEach(function (entry) {
          var li = document.createElement('li');
          var name = el('span', '', entry.asset.name);
          name.title = entry.asset.path;
          li.appendChild(name);
          li.appendChild(el('b', '', fmtInt(entry.count) + ' 次'));
          list.appendChild(li);
        });
        card.appendChild(list);
      }
      box.appendChild(card);
    });
  }

  function renderAll() {
    if (!state.data) return;
    renderKpis();
    renderCategoryChips();
    renderPriority();
    var filtered = getFilteredAssets();
    renderResultSummary(filtered);
    renderTable(filtered);
    renderDetail();
    renderMaps();
    updateUpdatedText();
  }

  function activate() {
    if (!state.hasLoaded && !state.loading) fetchAssets(false);
    if (!state.stream) connectStream();
  }

  function bindEvents() {
    var search = $('assetSearch');
    if (search) {
      search.addEventListener('input', function () {
        state.search = search.value || '';
        if (state.data) renderAll();
      });
    }
    var sort = $('assetSort');
    if (sort) {
      sort.addEventListener('change', function () {
        state.sort = sort.value || 'usage';
        if (state.data) renderAll();
      });
    }
    var only32 = $('assetOnlyLowRes');
    if (only32) {
      only32.addEventListener('change', function () {
        state.only32 = Boolean(only32.checked);
        if (state.data) renderAll();
      });
    }
    var chips = $('assetCategoryChips');
    if (chips) {
      chips.addEventListener('click', function (event) {
        var btn = event.target && event.target.closest ? event.target.closest('button[data-category]') : null;
        if (!btn) return;
        state.category = btn.dataset.category || 'all';
        if (state.data) renderAll();
      });
    }
    var tbody = $('assetsTableBody');
    if (tbody) {
      tbody.addEventListener('click', function (event) {
        var row = event.target && event.target.closest ? event.target.closest('tr[data-path]') : null;
        if (!row) return;
        selectAsset(row.dataset.path);
      });
    }
    var priority = $('assetsPriority');
    if (priority) {
      priority.addEventListener('click', function (event) {
        var card = event.target && event.target.closest ? event.target.closest('.priority-card[data-path]') : null;
        if (!card) return;
        selectAsset(card.dataset.path);
      });
    }
    var refresh = $('assetsRefreshBtn');
    if (refresh) refresh.addEventListener('click', function () { fetchAssets(true); });
    window.addEventListener('dashboard:viewchange', function (event) {
      if (event && event.detail && event.detail.view === 'assets') activate();
    });
  }

  function init() {
    bindEvents();
    if (document.body.classList.contains('view-assets')) {
      activate();
    } else {
      fetchAssets(false);
    }
  }

  window.MapAssetsDashboard = {
    activate: activate,
    refresh: function () { fetchAssets(true); },
    state: state,
  };

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
