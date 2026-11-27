  // ---------------- 墙自动连接（同材质组 rXcY 16 变体） ----------------
  // 变体图按 alpha 边缘自动建 mask -> item 映射，不依赖文件名约定。
  const WALL_GROUPS = new Map();   // dir -> {ready, items, maskToItem}
  const WALL_MASKS = { N: 1, E: 2, S: 4, W: 8 };

  function wallItemsOf(dir) {
    const tab = TABS.find((item) => item.id === 'wall');
    return tab ? tab.items.filter((item) => item.dir === dir) : [];
  }

  function edgeMaskOf(data, width, height) {
    const margin = Math.max(2, Math.floor(width / 8));
    const middle = (points) => {
      let hit = 0;
      for (const [x, y] of points) if (data[(y * width + x) * 4 + 3] > 128) hit += 1;
      return hit / Math.max(1, points.length) > 0.3;
    };
    const nx = [], ex = [], sx = [], wx = [];
    for (let i = margin; i < width - margin; i++) { nx.push([i, margin]); sx.push([i, height - 1 - margin]); }
    for (let i = margin; i < height - margin; i++) { ex.push([width - 1 - margin, i]); wx.push([margin, i]); }
    let mask = 0;
    if (middle(nx)) mask |= WALL_MASKS.N;
    if (middle(ex)) mask |= WALL_MASKS.E;
    if (middle(sx)) mask |= WALL_MASKS.S;
    if (middle(wx)) mask |= WALL_MASKS.W;
    return mask;
  }

  // rXcY 命名与 mask 的固定约定：mask = (3 - row) * 4 + col
  // （smooth/planks/bricks 的 alpha 边缘实测完全一致；有阴影的图集靠约定避免误判）
  function wallMaskFromLabel(label) {
    const match = /^r([0-3])c([0-3])$/.exec(String(label));
    if (!match) return -1;
    return (3 - Number(match[1])) * 4 + Number(match[2]);
  }

  function wallGroup(dir) {
    if (WALL_GROUPS.has(dir)) return WALL_GROUPS.get(dir);
    const items = wallItemsOf(dir);
    const cache = { ready: false, items, maskToItem: new Map() };
    WALL_GROUPS.set(dir, cache);
    // 优先用文件名约定；只有命名不齐（<16 个 mask）才退回 alpha 边缘分析
    for (const item of items) {
      const mask = wallMaskFromLabel(item.label);
      if (mask >= 0) cache.maskToItem.set(mask, item);
    }
    if (cache.maskToItem.size === 16) {
      cache.ready = true;
      return cache;
    }
    let pending = items.length;
    const finish = () => {
      pending -= 1;
      if (pending <= 0) { cache.ready = true; autotileAll(dir); draw(); }
    };
    for (const item of items) {
      const img = new Image();
      img.onload = () => {
        try {
          const surface = document.createElement('canvas');
          surface.width = img.width; surface.height = img.height;
          const g = surface.getContext('2d');
          g.drawImage(img, 0, 0);
          const data = g.getImageData(0, 0, img.width, img.height).data;
          cache.maskToItem.set(edgeMaskOf(data, img.width, img.height), item);
        } catch (error) {
          console.warn('墙变体分析失败：' + item.id, error);
        }
        finish();
      };
      img.onerror = finish;
      const file = item.pieces[0].file;
      img.src = '../' + (file.startsWith('res://') ? file.slice(6) : file);
    }
    if (items.length === 0) cache.ready = true;
    return cache;
  }

  function wallMaskAt(x, y, dir) {
    let mask = 0;
    const at = (nx, ny, bit) => {
      if (nx < 0 || ny < 0 || nx >= doc.width || ny >= doc.height) return;
      const item = hand.walls.get(ny * doc.width + nx);
      if (item && item.dir === dir) mask |= bit;
    };
    at(x, y - 1, WALL_MASKS.N);
    at(x + 1, y, WALL_MASKS.E);
    at(x, y + 1, WALL_MASKS.S);
    at(x - 1, y, WALL_MASKS.W);
    return mask;
  }

  function autotileWallAt(x, y) {
    const index = y * doc.width + x;
    const item = hand.walls.get(index);
    if (!item) return false;
    const cache = wallGroup(item.dir);
    if (!cache.ready) return false;
    const variant = cache.maskToItem.get(wallMaskAt(x, y, item.dir));
    if (!variant || variant === item) return false;
    hand.walls.set(index, variant);
    return true;
  }

  function autotileAround(cells) {
    if (!wallAuto) return;
    const affected = new Set();
    for (const [x, y] of cells) {
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= doc.width || ny >= doc.height) continue;
          affected.add(ny * doc.width + nx);
        }
      }
    }
    for (const index of affected) autotileWallAt(index % doc.width, Math.floor(index / doc.width));
  }

  function autotileAll(dir) {
    for (let y = 0; y < doc.height; y++) {
      for (let x = 0; x < doc.width; x++) {
        const item = hand.walls.get(y * doc.width + x);
        if (item && item.dir === dir) autotileWallAt(x, y);
      }
    }
  }

  // ---------------- 画笔 ----------------
  function paintCellsAt(cell) {
    const half = Math.floor((brush - 1) / 2);
    const touched = [];
    for (let dy = -half; dy <= brush - 1 - half; dy++) {
      for (let dx = -half; dx <= brush - 1 - half; dx++) {
        const x = cell.x + dx, y = cell.y + dy;
        if (x < 0 || y < 0 || x >= doc.width || y >= doc.height) continue;
        const i = y * doc.width + x;
        if (tool === 'region') { paint[i] = BIOME_IDS.indexOf(biome); lakeCells.delete(i); }
        else if (tool === 'lake') { lakeCells.add(i); paint[i] = -1; }
        else if (tool === 'erase') {
          paint[i] = -1;
          lakeCells.delete(i);
          for (const layer of HAND_LAYERS) hand[layer].delete(i);
          touched.push([x, y]);
        } else if (tool === 'paint') {
          if (!activeItem) continue;
          const layer = activeItem.layer;
          if (!hand[layer]) continue;
          hand[layer].set(i, activeItem);
          if (layer !== 'filth') { paint[i] = -1; lakeCells.delete(i); }
          if (layer === 'walls') touched.push([x, y]);
        }
      }
    }
    // 墙：同材质四邻自动选变体；擦除后也要重算邻居
    if (touched.length > 0) autotileAround(touched);
    draw();
  }

  function hasPainting() {
    for (let i = 0; i < paint.length; i++) if (paint[i] >= 0) return true;
    return lakeCells.size > 0;
  }

  function resetPainting(width, height) {
    const next = new Int32Array(width * height).fill(-1);
    for (let y = 0; y < Math.min(height, Math.floor(paint.length / doc.width)); y++) {
      for (let x = 0; x < Math.min(width, doc.width); x++) {
        next[y * width + x] = paint[y * doc.width + x];
      }
    }
    paint = next;
    const kept = new Set();
    for (const i of lakeCells) {
      const x = i % doc.width, y = Math.floor(i / doc.width);
      if (x < width && y < height) kept.add(y * width + x);
    }
    lakeCells = kept;
    generated = null;
  }

  // 生成结果预览：每格 8 像素 + **真实贴图**（1 像素 1 格的色块会被看成马赛克）
  const PREVIEW_PX = 8;
  const tileImages = new Map();
  function tileImage(assetPath) {
    if (tileImages.has(assetPath)) return tileImages.get(assetPath);
    const img = new Image();
    img.src = '../' + assetPath;
    // 贴图是异步加载的：加载完必须重绘，否则导入后只画到一次空图 → 看起来是「空地图」
    img.onload = () => draw();
    img.onerror = () => console.warn('地图编辑器：贴图加载失败 ' + img.src);
    tileImages.set(assetPath, img);
    return img;
  }
  // 生成结果的贴图按需缓存；真正的绘制在 draw() 里按屏幕尺度做可见区域
  function renderGenerated(map) {
    for (const name of new Set(map.terrainNames)) {
      if (name) tileImage('assets/tiles/' + name + '.png');
    }
    tileImage('assets/ui/plant/grass/grassa.png');
    tileImage('assets/ui/debris/debrisstone_a.png');
    tileImage('assets/ui/plant/treeoak/treeoaka.png');
  }

  // 导入成品地图：恢复尺寸/背景/家具/出生格
  // 文件路径 -> 素材（含 res:// 与裸路径两种键），供导入/生成共用
  function itemByFileMap() {
    const map = new Map();
    for (const tab of TABS) {
      for (const item of tab.items) {
        for (const piece of item.pieces || []) {
          const raw = piece.file || '';
          const resPath = raw.startsWith('res://') ? raw : ('res://' + raw);
          map.set(raw, item);
          map.set(resPath, item);
        }
      }
    }
    return map;
  }

  // 生成结果里的物种 Map 落到 hand 层（否则生成后仍按单种贴图显示）
  function adoptGeneratedSpecies(map, stats) {
    const itemByFile = itemByFileMap();
    for (const layer of ['grass', 'trees', 'debris']) {
      hand[layer].clear();
      const scatter = map[layer];
      if (!scatter) continue;
      if (stats) stats[layer] = scatter.species ? scatter.species.size : scatter.cells.size;
      for (const [i, file] of (scatter.species || new Map())) {
        const item = itemByFile.get(file) || itemByFile.get('res://' + file);
        if (item) hand[layer].set(i, item);
      }
      if (scatter.cells) scatter.cells.clear();
    }
  }

  // 导入关卡 JSON（导出关卡按钮的产物：grid_size + units/waves）
  function importLevelJson(json) {
    const W = Number(json.grid_size[0]), H = Number(json.grid_size[1]);
    if (W !== doc.width || H !== doc.height) {
      return { ok: false, reason: '关卡尺寸 ' + W + '×' + H + ' 与当前地图 ' + doc.width + '×' + doc.height + ' 不一致' };
    }
    doc.snapshot();
    doc.spawns = [];
    const waveOf = new Map();
    let maxWave = 0;
    for (const wave of json.waves || []) {
      const id = Number(wave.id) || 0;
      maxWave = Math.max(maxWave, id);
      for (const unit of wave.units || []) waveOf.set(unit, id);
    }
    doc.waveCount = Math.max(1, maxWave + 1);
    let added = 0;
    const pushUnit = (unit, wave) => {
      const cell = unit.cell || [];
      if (cell.length !== 2 || !unit.config) return;
      doc.spawns.push({
        config: String(unit.config),
        side: unit.side || (String(unit.faction || '') === 'ally' ? 'PLAYER' : 'ENEMY'),
        faction: unit.faction || (String(unit.side || 'PLAYER') === 'PLAYER' ? 'ally' : 'enemy'),
        wave: Number.isInteger(wave) ? wave : 0,
        x: Number(cell[0]),
        y: Number(cell[1]),
      });
      added += 1;
    };
    for (const unit of json.units || []) pushUnit(unit, 0);
    for (const [unit, wave] of waveOf.entries()) pushUnit(unit, wave);
    currentWave = 0;
    return { ok: true, kind: 'level', units: added, waves: doc.waveCount - 1, reason: '' };
  }

  function importMapJson(json) {
    if (json && Array.isArray(json.grid_size) && Array.isArray(json.units)) return importLevelJson(json);
    if (!json || !Array.isArray(json.size)) return { ok: false, reason: '不是地图 JSON（缺 size），也不是关卡 JSON（缺 grid_size/units）' };
    const W = Number(json.size[0]), H = Number(json.size[1]);
    const result = doc.importMap(json, (id) => lookup.get(id));
    if (!result.ok) return result;
    // 先重置画笔层：resetPainting 会把 generated 置空，晚于赋值就会把刚导入的背景清掉
    resetPainting(W, H);
    paint.fill(-1);
    lakeCells.clear();
    const widthInput = document.getElementById('inW');
    const heightInput = document.getElementById('inH');
    if (widthInput) widthInput.value = W;
    if (heightInput) heightInput.value = H;
    if (json.layers && json.palette) {
      const terrain = MapGen.rleDecode(W, H, json.layers.terrain || []);
      const palette = json.palette.terrain || [];
      const names = new Array(W * H).fill(null);
      for (let i = 0; i < terrain.length; i++) {
        if (terrain[i] >= 0) names[i] = palette[terrain[i]] || null;
      }
      const layerSet = (key) => {
        const cells = MapGen.rleDecode(W, H, json.layers[key] || []);
        const set = new Set();
        for (let i = 0; i < cells.length; i++) if (cells[i] >= 0) set.add(i);
        return set;
      };
      generated = {
        width: W, height: H, terrainNames: names,
        grass: { cells: layerSet('grass') },
        trees: { cells: layerSet('trees') },
        debris: { cells: layerSet('debris') },
      };
      renderGenerated(generated);
    } else {
      generated = null;
    }
    // 手绘墙 / 污渍不在 generated 里：导出时被合并进 layers，导入必须还原回 hand
    const itemByFile = itemByFileMap();
    for (const layer of HAND_LAYERS) hand[layer].clear();
    for (const layer of ['grass', 'trees', 'debris', 'walls', 'filth']) {
      const encoded = json.layers && json.layers[layer];
      if (!encoded) continue;
      const palette = (json.palette && json.palette[layer]) || [];
      const cells = MapGen.rleDecode(W, H, encoded);
      let missing = 0;
      for (let i = 0; i < cells.length; i++) {
        if (cells[i] < 0) continue;
        const file = palette[cells[i]];
        const item = itemByFile.get(file) || itemByFile.get('res://' + file);
        if (item) hand[layer].set(i, item);
        else missing += 1;
      }
      if (missing > 0) console.warn('导入 ' + layer + '：' + missing + ' 格找不到对应素材');
    }
    // 叠加层已经还原成 hand（带物种），清掉 generated 里的单种叠加，避免重影/物种被覆盖
    if (generated) {
      generated.grass.cells.clear();
      generated.trees.cells.clear();
      generated.debris.cells.clear();
    }
    return result;
  }

  function generateMapFromPainting() {
    if (!hasPainting()) { say('先画一片区域，再生成地图'); return { ok: false, reason: '没有区域' }; }
    const grouped = new Map();
    for (let i = 0; i < paint.length; i++) {
      if (paint[i] < 0) continue;
      const id = BIOME_IDS[paint[i]];
      if (!grouped.has(id)) grouped.set(id, []);
      grouped.get(id).push(i);
    }
    const painted = [...grouped.entries()].map(([id, cells]) => ({ biome: id, cells }));
    const seed = +document.getElementById('pSeed').value;
    const options = {
      colorThreshold: +document.getElementById('pColor').value,
      paintJitter: +document.getElementById('pJitter').value,
      lakeJitter: +document.getElementById('pLake').value,
      waterWidth: [+document.getElementById('pShallow').value, +document.getElementById('pDeep').value],
      clusterSize: [+document.getElementById('pClusterMin').value, +document.getElementById('pClusterMax').value],
    };
    const labelOut = MapGen.paintToLabel(doc.width, doc.height, painted, seed, options);
    const map = MapGen.generateMap({
      width: doc.width, height: doc.height, seed,
      label: labelOut.label, regionBiomes: labelOut.regionBiomes,
      lakes: lakeCells.size ? [{ cells: [...lakeCells] }] : [],
      colors: TILE_COLORS, options,
    });
    generated = map;
    renderGenerated(map);
    const speciesCounts = {};
    adoptGeneratedSpecies(map, speciesCounts);
    const stat = map.layerStats.map((s) => s.biome + ' ' + (s.ratio * 100).toFixed(0) + '%').join('，');
    let water = 0;
    for (const v of map.water.ring.cells) if (v >= 0) water++;
    document.getElementById('genStats').textContent =
      '区域 ' + map.layerStats.length + ' 块（色差 ' + stat + '）\n'
      + '草 ' + (speciesCounts.grass || 0) + '，树 ' + (speciesCounts.trees || 0) + '，碎石 ' + (speciesCounts.debris || 0) + '\n'
      + '水域 ' + water + ' 格（浅 ' + map.water.shallowWidth + ' / 深 ' + map.water.deepWidth + '）';
    say('已生成：' + map.width + '×' + map.height);
    draw();
    return { ok: true, stats: map.layerStats.length, water };
  }

  function refreshStatus() {
    document.getElementById('stCell').textContent = '格 ' + mouseCell.x + ',' + mouseCell.y;
    document.getElementById('stCount').textContent = '家具 ' + doc.props.length;
    document.getElementById('stZoom').textContent = '缩放 ' + Math.round(zoom * 100) + '%';
    document.getElementById('inW').value = doc.width;
    document.getElementById('inH').value = doc.height;
  }

  // ---------------------------------------------------------------- 左侧列表
  function setTab(tabId) {
    activeTab = tabId;
    for (const button of document.querySelectorAll('#tabs button')) {
      button.classList.toggle('on', button.dataset.tab === tabId);
    }
    const tab = TABS.find((t) => t.id === tabId);
    document.getElementById('tabHint').textContent = tab ? tab.hint + '（' + tab.items.length + ' 件）' : '';
    buildList(document.getElementById('search').value);
  }

  function buildList(filter = '') {
    listEl.innerHTML = '';
    const needle = filter.trim().toLowerCase();
    for (const item of itemsOf(activeTab)) {
      const title = item.label || item.id;
      if (needle && !(title + ' ' + (item.dir || '')).toLowerCase().includes(needle)) continue;
      const card = document.createElement('div');
      card.className = 'card';
      card.dataset.id = item.id;
      const preview = document.createElement('canvas');
      const scale = Math.min(2, Math.max(1, Math.floor(56 / Math.max(item.w, item.h) / CELL)));
      preview.width = item.w * CELL * scale;
      preview.height = item.h * CELL * scale;
      const pctx = preview.getContext('2d');
      pctx.imageSmoothingEnabled = false;
      for (const piece of item.pieces) {
        const img = imageOf(piece.file);
        const px = piece.col * CELL * scale;
        const py = piece.row * CELL * scale;
        if (img.complete) pctx.drawImage(img, px, py, CELL * scale, CELL * scale);
        else img.addEventListener('load', () => {
          pctx.imageSmoothingEnabled = false;
          pctx.drawImage(img, px, py, CELL * scale, CELL * scale);
        }, { once: true });
      }
      const meta = document.createElement('div');
      meta.className = 'meta';
      const kindText = KIND_LABEL[item.kind] || '';
      meta.innerHTML = '<div class="name">' + title + '</div>'
        + '<div class="size">' + item.w + '×' + item.h + ' 格'
        + (item.visual ? '（视觉 ' + item.visual[0] + '×' + item.visual[1] + '）' : '')
        + (kindText ? '  ' + kindText : '')
        + (item.dir && item.dir !== 'tiles' ? '  ' + item.dir : '') + '</div>';
      card.appendChild(preview);
      card.appendChild(meta);
      card.addEventListener('mousedown', (event) => {
        event.preventDefault();
        // 搜索框等输入控件可能仍持有焦点：先失焦，R / Delete 才能到画布快捷键
        if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
        activeItem = item;
        ghostRotation = 0;
        if (item.layer && item.layer !== 'furniture') { setTool('paint'); dragging = null; }
        else { setTool('prop'); dragging = { item }; }
        say('已选中，移动到目标格再点一下放置（R 旋转）');
        // 选中即显示幽灵：不用先把鼠标移进画布
        ghostCell = (mouseCell.x >= 0 && mouseCell.y >= 0) ? { x: mouseCell.x, y: mouseCell.y } : null;
        for (const el of listEl.querySelectorAll('.card.sel')) el.classList.remove('sel');
        card.classList.add('sel');
        say('已选 ' + (item.label || item.id) + '：幽灵跟随鼠标，R 或「旋转 90°」旋转');
        draw();
      });
      listEl.appendChild(card);
    }
  }

  // ---------------------------------------------------------------- 交互
  canvas.addEventListener('mousemove', (event) => {
    const rect = canvas.getBoundingClientRect();
    const px = event.clientX - rect.left;
    const py = event.clientY - rect.top;
    mouseCell = screenToCell(px, py);
    if (painting) { paintCellsAt(mouseCell); refreshStatus(); return; }
    if (dragging) ghostCell = mouseCell;
    if (moving) {
      moving.prop.x = mouseCell.x - moving.offX;
      moving.prop.y = mouseCell.y - moving.offY;
    }
    refreshStatus();
    draw();
  });

  canvas.addEventListener('mousedown', (event) => {
    const rect = canvas.getBoundingClientRect();
    const px = event.clientX - rect.left;
    const py = event.clientY - rect.top;
    const cell = screenToCell(px, py);
    // 平移：中键、右键（任何工具下）、或「拖拽」工具的左键
    if (event.button === 1 || event.button === 2 || tool === 'pan') {
      if (event.button === 2) event.preventDefault();
      panning = { x: event.clientX, y: event.clientY, button: event.button, moved: false, cell };
      canvas.style.cursor = 'grabbing';
      return;
    }
    // 画笔类工具（区域/湖/画笔/橡皮）走 paintCellsAt；出生格单独处理
    if (tool === 'paint' || tool === 'region' || tool === 'lake' || tool === 'erase') {
      if (event.button === 2) return;      // 右键在画笔模式下不删东西
      painting = true;
      paintCellsAt(cell);
      return;
    }
    if (tool === 'select') {
      selectedCell = { x: cell.x, y: cell.y };
      refreshCellObjects();
      say('选中格 ' + cell.x + ',' + cell.y + '（' + cellObjects.length + ' 个对象）');
      draw();
      return;
    }
    if (tool === 'spawn') {
      const existing = doc.spawnAt(cell.x, cell.y);
      if (event.button === 2) {
        if (existing) { doc.removeSpawn(existing); say('已删除 ' + existing.config + ' 的出生格'); }
        draw();
        return;
      }
      if (existing) {
        doc.setSpawnFaction(existing, spawnFaction);
        const moved = doc.setSpawnWave(existing, currentWave);
        say(moved.ok ? '已把 ' + existing.config + ' 改成' + FACTION_LABELS[spawnFaction] + '，第 ' + currentWave + ' 波' : moved.reason);
        draw();
        return;
      }
      if (!spawnConfig) { say('先在右侧选一个单位'); draw(); return; }
      const placed = doc.addSpawn(spawnConfig, spawnFaction === 'ally' ? 'PLAYER' : 'ENEMY', cell.x, cell.y, spawnFaction, currentWave);
      say(placed.ok ? '已放 ' + spawnConfig + ' 出生格（' + FACTION_LABELS[spawnFaction] + '，第 ' + currentWave + ' 波）' : placed.reason);
      draw();
      return;
    }

    // 家具：先点选素材，再点画布放置
    if (dragging) {
      if (event.button !== 0) { dragging = null; say('已取消'); draw(); return; }
      const item = EditorCore.rotateItem(dragging.item, ghostRotation);
      const placed = doc.addProp(item, cell.x, cell.y);
      if (placed.ok) { selected = placed.prop; dragging = null; say(''); }
      else { say(placed.reason + '，换个位置再点'); }
      draw();
      return;
    }
    const prop = doc.propAtPixel(cell.x * CELL, cell.y * CELL);
    if (!prop) { selected = null; draw(); return; }
    selected = prop;
    moving = { prop, offX: cell.x - prop.x, offY: cell.y - prop.y, startX: prop.x, startY: prop.y };
    draw();
  });

  window.addEventListener('mouseup', (event) => {
    if (panning) {
      const wasClick = !panning.moved && panning.button === 2 && tool !== 'pan';
      const cell = panning.cell;
      panning = null;
      canvas.style.cursor = tool === 'pan' ? 'grab' : 'crosshair';
      if (wasClick) {
        // 右键**点**（没拖动）才删除；拖动则是平移
        const prop = doc.propAtPixel(cell.x * CELL, cell.y * CELL);
        if (prop) { doc.removeProp(prop); if (selected === prop) selected = null; }
      }
      draw();
      return;
    }
    if (painting) { painting = false; return; }
    if (moving) {
      const targetX = moving.prop.x;
      const targetY = moving.prop.y;
      // 先还原到起点，再走 moveProp（这样撤销快照才是「移动前」）
      moving.prop.x = moving.startX;
      moving.prop.y = moving.startY;
      const result = doc.moveProp(moving.prop, targetX, targetY);
      say(result.ok ? '' : result.reason + '，已放回原位');
      moving = null;
      draw();
    }
  });

  canvas.addEventListener('mousemove', (event) => {
    if (!panning) return;
    const dx = event.clientX - panning.x;
    const dy = event.clientY - panning.y;
    if (Math.abs(dx) + Math.abs(dy) > 1) panning.moved = true;
    camX -= dx / zoom;
    camY -= dy / zoom;
    panning.x = event.clientX;
    panning.y = event.clientY;
    draw();
  });

  canvas.addEventListener('wheel', (event) => {
    event.preventDefault();
    const rect = canvas.getBoundingClientRect();
    const px = event.clientX - rect.left;
    const py = event.clientY - rect.top;
    const before = { x: px / zoom + camX, y: py / zoom + camY };
    zoom = Math.max(0.2, Math.min(3, zoom * (event.deltaY < 0 ? 1.12 : 1 / 1.12)));
    camX = before.x - px / zoom;
    camY = before.y - py / zoom;
    refreshStatus();
    draw();
  }, { passive: false });

  canvas.addEventListener('contextmenu', (event) => event.preventDefault());

  function rotateHeldItem() {
    if (dragging) {
      ghostRotation = (ghostRotation + 1) % 4;
      say('旋转 ' + (ghostRotation * 90) + '°');
      draw();
      return true;
    }
    if (moving) {
      moving.prop.item = EditorCore.rotateItem(moving.prop.item, 1);
      say('旋转后的占格 ' + moving.prop.item.w + '×' + moving.prop.item.h);
      draw();
      return true;
    }
    say('先在左侧选一件家具，或拿起已放置的家具');
    return false;
  }

  // R：用 event.code 兜底（中文输入法/键盘布局下 event.key 可能不是 'r'）
  function onRotateShortcut(event) {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    const isR = event.key === 'r' || event.key === 'R' || event.code === 'KeyR';
    if (!isR) return;
    const target = event.target;
    if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA')) return;
    if (!dragging && !moving) return;
    event.preventDefault();
    rotateHeldItem();
  }
  document.addEventListener('keydown', onRotateShortcut, true);
  document.getElementById('btnRotateGhost').addEventListener('click', rotateHeldItem);

  window.addEventListener('keydown', (event) => {
    if (event.key === 'Delete' || event.key === 'Backspace') {
      if (selected) { doc.removeProp(selected); selected = null; draw(); }
    } else if (event.key === 'Escape') {
      dragging = null; moving = null; selected = null; ghostRotation = 0; say(''); draw();
    } else if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'z') {
      doc.undo((id) => lookup.get(id)); selected = null; draw();
    } else if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'y') {
      doc.redo((id) => lookup.get(id)); selected = null; draw();
    }
  });
