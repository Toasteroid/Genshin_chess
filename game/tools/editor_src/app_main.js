  // ---------------------------------------------------------------- 启动
  resizeCanvas();
  for (const tab of TABS) {
    const button = document.createElement('button');
    button.dataset.tab = tab.id;
    button.textContent = tab.label;
    button.addEventListener('click', () => setTab(tab.id));
    document.getElementById('tabs').appendChild(button);
  }
  setTab(activeTab);
  zoom = Math.max(0.4, Math.min(1.5, canvas.width / (doc.width * CELL)));
  refreshStatus();
  draw();
  // 供自动化测试/截图使用
  // 把「生成结果」与「手绘层」合并成最终导出（手绘覆盖生成）
  function buildExport() {
    const seed = +document.getElementById('pSeed').value;
    const out = generated
      ? MapGen.exportMap(generated, { id: 'editor_' + seed })
      : { version: 1, id: 'editor_' + seed, size: [doc.width, doc.height], seed, palette: {}, layers: {}, regions: [] };
    for (const layer of ['grass', 'trees', 'debris', 'walls', 'filth']) {
      const cells = hand[layer];
      if (cells.size === 0) continue;
      const palette = [];
      const indexOf = new Map();
      const grid = new Int32Array(doc.width * doc.height).fill(-1);
      // 先取生成结果的同层（草/树/碎石可能有）
      const existing = out.layers[layer];
      if (existing) {
        const decoded = MapGen.rleDecode(doc.width, doc.height, existing);
        const oldPalette = out.palette[layer] || [];
        for (let i = 0; i < decoded.length; i++) grid[i] = decoded[i];
        for (const name of oldPalette) { indexOf.set(name, palette.length); palette.push(name); }
        for (let i = 0; i < grid.length; i++) if (grid[i] >= 0) grid[i] = grid[i];
      }
      for (const [cell, item] of cells) {
        const raw = item.pieces[0].file;
        const file = raw.startsWith('res://') ? raw : ('res://' + raw);
        if (!indexOf.has(file)) { indexOf.set(file, palette.length); palette.push(file); }
        grid[cell] = indexOf.get(file);
      }
      out.palette[layer] = palette;
      out.layers[layer] = MapGen.rleEncode(doc.width, doc.height, grid);
    }
    if (!out.layers.terrain) out.layers.terrain = MapGen.rleEncode(doc.width, doc.height, new Int32Array(doc.width * doc.height).fill(-1));
    out.palette.terrain = out.palette.terrain || [];
    out.props = doc.props.map((prop) => ({
      item: prop.item.id,
      layer: prop.item.layer || 'furniture',
      x: prop.x,
      y: prop.y,
      w: prop.item.w,
      h: prop.item.h,
      rotated: prop.item.variantRotation || prop.item.rotated || 0,
      kind: prop.item.kind || 'OPEN',
      tint: prop.tint || null,
      // 镜像只在为 true 时写出，避免给每件家具平白加两个字段
      ...(prop.flipX ? { flip_x: true } : {}),
      ...(prop.flipY ? { flip_y: true } : {}),
      pieces: (prop.item.pieces || []).map((piece) => ({ file: piece.file, col: piece.col, row: piece.row })),
    }));
    out.spawns = doc.exportJson().spawns;
    out.tints = { walls: Object.fromEntries(handTint.walls), terrain: Object.fromEntries(handTint.terrain) };
    out.door_rotations = Object.fromEntries([...handDoorRotation].filter(([, rotation]) => rotation % 2 === 1));
    out.schema_version = 2;
    validateExport(out);
    return out;
  }

  // P0-1：导出前校验。任何未在素材目录登记的贴图都必须让导出失败，不允许静默 fallback。
  function validateExport(out) {
    const missing = [];
    const byFile = itemByFileMap();
    const groundNames = new Set((TABS.find((tab) => tab.id === 'ground') || { items: [] }).items.map((item) => item.label));
    for (const name of out.palette.terrain || []) {
      if (!groundNames.has(name) && !String(name).startsWith('res://')) missing.push('terrain: ' + name);
    }
    for (const layer of ['grass', 'trees', 'debris', 'walls', 'filth']) {
      for (const file of out.palette[layer] || []) {
        const raw = String(file).replace(/^res:\/\//, '');
        if (!byFile.has(raw) && !byFile.has('res://' + raw)) missing.push(layer + ': ' + file);
      }
    }
    for (const prop of out.props || []) {
      const item = lookup.get(prop.item);
      if (!item) missing.push('prop item: ' + prop.item);
      else if (!item.kind) missing.push('prop kind: ' + prop.item);
    }
    if (missing.length > 0) {
      throw new Error('导出校验失败（未登记素材）：\n' + missing.slice(0, 20).join('\n')
        + (missing.length > 20 ? '\n…共 ' + missing.length + ' 项' : ''));
    }
    return true;
  }

  window.__editor = { doc, TABS, lookup, setZoom: (z) => { zoom = z; draw(); },
    hand, setActiveItem: (id) => { activeItem = lookup.get(id); },
    roster: UNIT_ROSTER.units,
    rosterSource: () => rosterSource,
    reloadRoster: () => loadRosterLive(),
    getSpawns: () => doc.spawns.map((s) => ({ config: s.config, side: s.side, faction: s.faction, wave: s.wave, x: s.x, y: s.y })),
    setSpawnConfig: (config) => { spawnConfig = config; setTool('spawn'); },
    setSpawnFaction: (faction) => applyFaction(faction),
    resetCamera: () => { camX = 0; camY = 0; zoom = 1; draw(); },
    centerOnCell: (x, y) => {
      camX = (x + 0.5) * CELL - canvas.width / (2 * zoom);
      camY = (y + 0.5) * CELL - canvas.height / (2 * zoom);
      draw();
    },
    setWave: (wave) => { setCurrentWave(wave); refreshWaveSelect(); },
    getWave: () => currentWave,
    getWaveStats: () => doc.waveStats(),
    refreshWavePanel: () => { refreshWavePanel(); return true; },
    setOnlyWave: (on) => {
      onlyCurrentWave = !!on;
      const box = document.getElementById('onlyWave');
      if (box) box.checked = onlyCurrentWave;
      refreshWavePanel();
      draw();
      return onlyCurrentWave;
    },
    getOnlyWave: () => onlyCurrentWave,
    clearWave: (wave) => { const res = doc.clearWave(wave); refreshWavePanel(); draw(); return res; },
    removeWave: (wave) => { const res = doc.removeWave(wave); refreshWavePanel(); draw(); return res; },
    getWaveCount: () => doc.waveCount,
    addWave: () => { const wave = doc.addWave(); currentWave = wave; refreshWaveSelect(); return wave; },
    getSpawnFaction: () => spawnFaction,
    getSpawnConfig: () => spawnConfig,
    getUnitName: (config) => unitNameOf(config),
    setToolByName: (name) => setTool(name),
    selectCell: (x, y) => {
      setTool('select');
      const same = selectedCell && selectedCell.x === x && selectedCell.y === y && !isRegionSelection();
      const prev = selectedEntryIndex;
      dragging = null;
      moving = null;
      selectedCell = { x, y };
      selectRect = { x0: x, y0: y, x1: x, y1: y };
      refreshCellObjects();
      if (cellObjects.length > 0) {
        selectedEntryIndex = same ? (prev + 1) % cellObjects.length : defaultEntryIndex();
        selectedEntryExplicit = true;
      }
      const pickedEntry = selectedEntryIndex >= 0 ? cellObjects[selectedEntryIndex] : null;
      selected = pickedEntry && pickedEntry.prop ? pickedEntry.prop : null;
      renderCellObjects();
      draw();
    },
    getClipboard: () => (clipboardAsset ? {
      id: clipboardAsset.item.id, tint: clipboardAsset.tint, rotation: clipboardAsset.rotation,
      layer: clipboardAsset.layer, flipX: !!clipboardAsset.flipX, flipY: !!clipboardAsset.flipY,
    } : null),
    hoverCell: (x, y) => { mouseCell = { x: x, y: y }; draw(); },
    normalizeDoors: () => normalizeDoors(),
    selfCheck: () => {
      const fixed = normalizeDoors();
      draw();
      return { fixed, summary: doorSummary(fixed) };
    },
    getWallDrawItem: (x, y) => {
      const index = y * doc.width + x;
      const item = hand.walls.get(index);
      if (!item) return null;
      const drawn = doorDrawItemFor(item, index);
      return { id: drawn.id, w: drawn.w, h: drawn.h, rotated: drawn.rotated || 0,
        rotation: handDoorRotation.get(index) || 0 };
    },
    countVerticalDoors: () => {
      let doors = 0;
      let vertical = 0;
      for (let y = 0; y < doc.height; y += 1) {
        for (let x = 0; x < doc.width; x += 1) {
          const item = hand.walls.get(y * doc.width + x);
          if (!item || !isDoorItem(item)) continue;
          doors += 1;
          if ((handDoorRotation.get(y * doc.width + x) || 0) % 2 === 1) vertical += 1;
        }
      }
      return { doors, vertical };
    },
    getDoorRotationAt: (x, y) => handDoorRotation.get(y * doc.width + x) || 0,
    setHandWall: (x, y, id) => {
      const item = lookup.get(id);
      if (!item) return false;
      hand.walls.set(y * doc.width + x, item);
      return true;
    },
    copyAsset: () => copySelectedAsset(),
    flipHeld: (axis) => flipHeldItem(axis || 'x'),
    getGhostFlip: () => ({ x: ghostFlipX, y: ghostFlipY }),
    getPropFlip: (x, y) => {
      const prop = doc.propAtPixel(x * CELL, y * CELL);
      return prop ? { flipX: !!prop.flipX, flipY: !!prop.flipY, id: prop.item.id } : null;
    },
    setGhostRotation: (n) => { ghostRotation = ((Number(n) || 0) % 4 + 4) % 4; draw(); },
    getCellScreen: (x, y) => cellToScreen(x, y),
    getSelectedEntry: () => (selectedEntryIndex >= 0 && cellObjects[selectedEntryIndex])
      ? { kind: cellObjects[selectedEntryIndex].kind, name: cellObjects[selectedEntryIndex].name, index: selectedEntryIndex,
          total: cellObjects.length, asset: cellObjects[selectedEntryIndex].asset || null }
      : null,
    getSelectedCell: () => selectedCell,
    getCellObjects: () => cellObjects.map((entry) => ({ kind: entry.kind, name: entry.name, detail: entry.detail })),
    deleteCellObject: (index) => {
      const entry = cellObjects[index];
      if (!entry) return false;
      entry.remove();
      refreshCellObjects();
      draw();
      return true;
    },
    presets: () => MAP_PRESETS.map((item) => item.id),
    presetJson: (id) => {
      const preset = MAP_PRESETS.find((item) => item.id === id);
      return preset ? JSON.parse(JSON.stringify(preset.json)) : null;
    },
    loadPreset: (id) => {
      const preset = MAP_PRESETS.find((item) => item.id === id);
      return preset ? importMapJson(preset.json) : { ok: false, reason: '没有这个预置' };
    },
    importMapJson,
    validateExportForTest: (out) => validateExport(out),
    exportBundleJson: () => JSON.stringify(buildExportBundle()),
    exportLevelBundleJson: () => JSON.stringify(buildLevelBundle()),
    exportLevelJson: () => JSON.stringify(doc.exportLevel('test_level', UNIT_ROSTER_BACKUP())),
    biomes: () => BIOME_IDS.slice(),
    buildExport,
    setTab, setTool, paintCellsAt, generateMapFromPainting,
    paint, getGenerated: () => generated,
    exportMapJson: () => JSON.stringify(buildExport()),
    setBiome: (id) => { biome = id; },
    setBrush: (n) => { brush = n; },
    setWallAuto: (on) => { wallAuto = !!on; },
    paintCells: (x, y) => paintCellsAt({ x, y }),
    getHandItem: (layer, x, y) => {
      const item = hand[layer] && hand[layer].get(y * doc.width + x);
      return item ? { id: item.id, label: item.label, dir: item.dir, layer: item.layer } : null;
    },
    getPieceRects: (itemId, cellX, cellY) => {
      const item = lookup.get(itemId);
      if (!item) return null;
      return itemPieceRects(item, cellX, cellY, 32).map((rect) => ({ sx: rect.sx, sy: rect.sy, w: rect.w, h: rect.h }));
    },
    selectRegion: (x0, y0, x1, y1) => { setTool('select'); selectRect = { x0, y0, x1, y1 }; selectedCell = { x: x1, y: y1 }; refreshCellObjects(); draw(); },
    clearRegion: (x0, y0, x1, y1) => { const n = clearRegion({ x0, y0, x1, y1 }); refreshCellObjects(); draw(); return n; },
    getRegionEntries: () => cellObjects.map((e) => ({ kind: e.kind, name: e.name, count: e.count })),
    getPaintDrag: () => paintDrag ? { axis: paintDrag.axis, count: paintDrag.cells.length, first: paintDrag.cells[0], last: paintDrag.cells[paintDrag.cells.length - 1] } : null,
    getTintedAlpha: (file, color, x, y) => { const surface = tintedImage(file, color); if (!surface) return null; return surface.getContext('2d').getImageData(x, y, 1, 1).data[3]; },
    setTint: (enabled, color) => { tintEnabled = !!enabled; if (color) tintColor = color; ghostTint = null; ghostTintOverride = false; },
    getWallTint: (x, y) => handTint.walls.get(y * doc.width + x) || null,
    getPropTint: (index) => (doc.props[index] ? (doc.props[index].tint || null) : null),
    getTintEnabled: () => tintEnabled,
    getTerrainName: (x, y) => (generated && generated.terrainNames ? generated.terrainNames[y * doc.width + x] : null),
    getActiveItem: () => activeItem ? { id: activeItem.id, layer: activeItem.layer } : null,
    getDragState: () => ({ dragging: !!dragging, moving: !!moving, rotation: ghostRotation, ghost: ghostCell ? { x: ghostCell.x, y: ghostCell.y } : null, tool }),
    getWallMask: (x, y) => wallMaskAt(x, y, (hand.walls.get(y * doc.width + x) || {}).dir),
    getWallItem: (x, y) => {
      const it = hand.walls.get(y * doc.width + x);
      return it ? { id: it.id, dir: it.dir, rotation: handDoorRotation.get(y * doc.width + x) || 0 } : null;
    },
    getWallRotation: (x, y) => handDoorRotation.get(y * doc.width + x) || 0,
    getFurnitureForRotation: (id, rotation) => furnitureForRotation(lookup.get(id), rotation),
    getWallPreviewItem: (x, y) => {
      if (!activeItem || activeItem.layer !== 'walls') return null;
      const cells = wallGhostCellsForDrag();
      return isDoorItem(activeItem)
        ? ghostDoorItemAt(x, y, cells).id
        : ghostWallItemAt(x, y, activeItem.dir, cells).id;
    },
    getPreviewRotation: (x, y) => {
      if (!isDoorItem(activeItem)) return 0;
      return doorRotationAt(x, y, wallGhostCellsForDrag());
    },
    autotileAllWalls: () => { for (let y = 0; y < doc.height; y++) for (let x = 0; x < doc.width; x++) autotileWallAt(x, y); draw(); },
    getCam: () => ({ x: camX, y: camY, zoom }),
    itemsOf,
    state: () => ({
      props: doc.props.length, zoom,
      tabs: TABS.map((t) => ({ id: t.id, label: t.label, count: t.items.length })),
      total: TABS.reduce((sum, t) => sum + t.items.length, 0),
    }) };