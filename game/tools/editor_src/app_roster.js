  // ---------------- 单位名册 ----------------
  // 六个固定栏位（用户 2026-11-25 要求）：我方 NPC / 我方角色 / 敌方 Normal / Elite / Inscribed / BOSS
  const UNIT_GROUPS = [
    { id: 'ally_npc', label: '我方 NPC', match: (u) => !!u.npc },
    { id: 'ally', label: '我方角色', match: (u) => !u.npc && u.side !== 'ENEMY' },
    { id: 'enemy_normal', label: '敌方 Normal', match: (u) => u.side === 'ENEMY' && rankOf(u) === 'Normal' },
    { id: 'enemy_elite', label: '敌方 Elite', match: (u) => u.side === 'ENEMY' && rankOf(u) === 'Elite' },
    { id: 'enemy_inscribed', label: '敌方 Inscribed', match: (u) => u.side === 'ENEMY' && rankOf(u) === 'Inscribed' },
    { id: 'enemy_boss', label: '敌方 BOSS', match: (u) => u.side === 'ENEMY' && rankOf(u) === 'BOSS' },
  ];

  function rankOf(unit) {
    return String(unit.rank || 'Normal');
  }

  // 六个固定栏位做成页签：单位多时只渲染当前页签，列表在模块内部滚动
  const ROSTER_TAB_LABELS = {
    ally_npc: 'NPC', ally: '我方', enemy_normal: 'Normal', enemy_elite: 'Elite',
    enemy_inscribed: 'Inscribed', enemy_boss: 'BOSS',
  };

  function unitNameOf(config) {
    const unit = UNIT_ROSTER.units.find((item) => item.config === config);
    return unit ? unit.name : config;
  }

  function renderRoster() {
    const tabs = document.getElementById('rosterTabs');
    const box = document.getElementById('roster');
    tabs.innerHTML = '';
    box.innerHTML = '';
    const groups = UNIT_GROUPS.map((group) => ({
      group,
      members: UNIT_ROSTER.units.filter((unit) => group.match(unit)),
    }));
    if (!groups.some((entry) => entry.group.id === activeRosterGroup)) {
      activeRosterGroup = groups[0] ? groups[0].group.id : '';
    }
    for (const entry of groups) {
      const button = document.createElement('button');
      button.dataset.group = entry.group.id;
      button.title = entry.group.label;
      button.textContent = ROSTER_TAB_LABELS[entry.group.id] + ' ' + entry.members.length;
      if (entry.group.id === activeRosterGroup) button.classList.add('on');
      button.addEventListener('click', () => {
        activeRosterGroup = entry.group.id;
        renderRoster();
      });
      tabs.appendChild(button);
    }
    const active = groups.find((entry) => entry.group.id === activeRosterGroup);
    const section = document.createElement('div');
    section.className = 'unit-group';
    section.dataset.group = activeRosterGroup;
    if (!active || active.members.length === 0) {
      const empty = document.createElement('div');
      empty.className = 'empty';
      empty.textContent = active ? '暂无' : '名册为空';
      section.appendChild(empty);
    }
    if (active) {
      for (const unit of active.members) {
        const button = document.createElement('button');
        button.style.textAlign = 'left';
        button.dataset.config = unit.config;
        button.textContent = unit.name + '（' + unit.role + '）';
        button.style.borderColor = spawnConfig === unit.config ? '#4aa3ff' : '';
        button.addEventListener('click', () => {
          spawnConfig = unit.config;
          setTool('spawn');
          renderRoster();
          say('已选 ' + unit.name + '，点画布放出生格（当前阵营：' + FACTION_LABELS[spawnFaction] + '）');
        });
        section.appendChild(button);
      }
    }
    box.appendChild(section);
  }
  // ---------------- 选中格子：列出这一格上的所有对象，可单独删除 ----------------
  const OVERLAY_LABELS = { grass: '草', trees: '树', debris: '碎石', walls: '墙', filth: '污渍' };

  function regionBounds(rect) {
    return {
      x0: Math.min(rect.x0, rect.x1), x1: Math.max(rect.x0, rect.x1),
      y0: Math.min(rect.y0, rect.y1), y1: Math.max(rect.y0, rect.y1),
    };
  }

  function regionArea(rect) {
    const b = regionBounds(rect);
    return (b.x1 - b.x0 + 1) * (b.y1 - b.y0 + 1);
  }

  function isRegionSelection() {
    return !!selectRect && regionArea(selectRect) > 1;
  }

  // 区域内「除地皮以外」的资产：墙/门、家具、草/树/碎石/污渍（生成层与手绘层都算）
  function regionEntriesFor(rect) {
    const b = regionBounds(rect);
    const grouped = new Map();
    const add = (kind, name) => {
      const key = kind + '|' + name;
      if (!grouped.has(key)) grouped.set(key, { kind, name, count: 0 });
      grouped.get(key).count += 1;
    };
    for (let y = b.y0; y <= b.y1; y++) {
      for (let x = b.x0; x <= b.x1; x++) {
        const i = y * doc.width + x;
        for (const layer of ['grass', 'trees', 'debris', 'walls', 'filth']) {
          if (generated && generated[layer] && generated[layer].cells && generated[layer].cells.has(i)) {
            add(OVERLAY_LABELS[layer], OVERLAY_LABELS[layer] + '（生成）');
          }
          const item = hand[layer] && hand[layer].get(i);
          if (item) add(OVERLAY_LABELS[layer], item.label || item.id);
        }
      }
    }
    for (const prop of doc.props) {
      const overlaps = prop.x + prop.item.w > b.x0 && prop.x <= b.x1
        && prop.y + prop.item.h > b.y0 && prop.y <= b.y1;
      if (!overlaps) continue;
      add('家具', prop.item.label || prop.item.id);
    }
    return [...grouped.values()].sort((a, c) => (a.kind + a.name).localeCompare(c.kind + c.name));
  }

  function clearRegion(rect) {
    const b = regionBounds(rect);
    for (let y = b.y0; y <= b.y1; y++) {
      for (let x = b.x0; x <= b.x1; x++) {
        const i = y * doc.width + x;
        for (const layer of HAND_LAYERS) hand[layer].delete(i);
        if (generated) {
          for (const layer of ['grass', 'trees', 'debris']) {
            if (generated[layer] && generated[layer].cells) generated[layer].cells.delete(i);
          }
        }
        if (handTint.walls) handTint.walls.delete(i);
      }
    }
    const doomed = doc.props.filter((prop) =>
      prop.x + prop.item.w > b.x0 && prop.x <= b.x1 && prop.y + prop.item.h > b.y0 && prop.y <= b.y1);
    for (const prop of doomed) doc.removeProp(prop);
    return doomed.length;
  }

  function baseItemById(id) {
    for (const tab of TABS) for (const item of tab.items) if (item.id === id) return item;
    return null;
  }

  function firstItemOfLayer(layer) {
    for (const tab of TABS) for (const item of tab.items) if (item.layer === layer) return item;
    return null;
  }

  function cellEntriesFor(cell) {
    const entries = [];
    const index = cell.y * doc.width + cell.x;
    if (generated && generated.terrainNames && generated.terrainNames[index]) {
      const tileName = generated.terrainNames[index];
      const groundItem = TABS.find((tab) => tab.id === 'ground')
        ? TABS.find((tab) => tab.id === 'ground').items.find((item) => item.label === tileName)
        : null;
      entries.push({
        kind: '地基',
        name: tileName,
        detail: '',
        asset: groundItem ? { item: groundItem, layer: 'terrain', tint: handTint.terrain.get(index) || null, rotation: 0 } : null,
        remove: () => { generated.terrainNames[index] = null; handTint.terrain.delete(index); },
      });
    }
    for (const prop of doc.props) {
      if (cell.x >= prop.x && cell.x < prop.x + prop.item.w &&
          cell.y >= prop.y && cell.y < prop.y + prop.item.h) {
        entries.push({
          kind: '家具',
          name: prop.item.label || prop.item.id,
          detail: prop.item.w + '×' + prop.item.h + (prop.flipX ? ' · 镜像↔' : '') + (prop.flipY ? ' · 镜像↕' : ''),
          asset: {
            item: baseItemById(prop.item.id) || prop.item,
            layer: 'furniture',
            tint: prop.tint || null,
            rotation: prop.item.variantRotation || prop.item.rotated || 0,
            flipX: !!prop.flipX,
            flipY: !!prop.flipY,
          },
          prop,
          remove: () => { doc.removeProp(prop); },
        });
      }
    }
    for (const key of ['grass', 'trees', 'debris', 'walls', 'filth']) {
      if (generated && generated[key] && generated[key].cells && generated[key].cells.has(index)) {
        entries.push({
          kind: OVERLAY_LABELS[key],
          name: OVERLAY_LABELS[key],
          detail: '生成',
          asset: { item: firstItemOfLayer(key), layer: key, tint: null, rotation: 0 },
          remove: () => { generated[key].cells.delete(index); },
        });
      }
      if (hand[key] && hand[key].has(index)) {
        const item = hand[key].get(index);
        const itemTint = key === 'walls' ? (handTint.walls.get(index) || null) : null;
        entries.push({
          kind: OVERLAY_LABELS[key],
          name: item.label || item.id || OVERLAY_LABELS[key],
          detail: '手绘',
          asset: {
          item: baseItemById(item.id) || item,
          layer: key,
          tint: itemTint,
          // 墙/门的朝向记在 handDoorRotation（素材本身不带旋转）
          rotation: key === 'walls' ? (handDoorRotation.get(index) || 0) : (item.rotated || 0),
        },
          remove: () => { hand[key].delete(index); if (key === 'walls') handTint.walls.delete(index); },
        });
      }
    }
    return entries;
  }

  function renderCellObjects() {
    const pick = document.getElementById('cellPick');
    const box = document.getElementById('cellObjects');
    if (!selectedCell) {
      pick.textContent = '切到「选中」工具后点画布';
      box.innerHTML = '';
      return;
    }
    if (isRegionSelection()) {
      const b = regionBounds(selectRect);
      const w = b.x1 - b.x0 + 1, h = b.y1 - b.y0 + 1;
      pick.textContent = '区域 ' + w + '×' + h + '（' + cellObjects.length + ' 类资产）';
      box.innerHTML = '';
      if (cellObjects.length === 0) {
        const empty = document.createElement('div');
        empty.className = 'obj-empty';
        empty.textContent = '这个区域没有可扒的资产';
        box.appendChild(empty);
        return;
      }
      for (const entry of cellObjects) {
        const row = document.createElement('div');
        row.className = 'obj-row';
        row.dataset.kind = entry.kind;
        const name = document.createElement('span');
        name.className = 'obj-name';
        name.textContent = entry.name;
        const kind = document.createElement('span');
        kind.className = 'obj-kind';
        kind.textContent = entry.kind + ' ×' + entry.count;
        row.appendChild(name);
        row.appendChild(kind);
        box.appendChild(row);
      }
      const clear = document.createElement('button');
      clear.className = 'region-clear';
      clear.textContent = '一键扒光（' + cellObjects.reduce((n, e) => n + e.count, 0) + ' 个对象）';
      clear.addEventListener('click', () => {
        const removedProps = clearRegion(selectRect);
        refreshCellObjects();
        draw();
        say('已扒光区域：' + cellObjects.length + ' 类，家具 ' + removedProps + ' 件');
      });
      box.appendChild(clear);
      return;
    }
    pick.textContent = '格 ' + selectedCell.x + ',' + selectedCell.y + '（' + cellObjects.length + ' 个对象'
      + (selectedEntryIndex >= 0 ? '，第 ' + (selectedEntryIndex + 1) + ' 个' : '') + '）';
    box.innerHTML = '';
    if (cellObjects.length === 0) {
      const empty = document.createElement('div');
      empty.className = 'obj-empty';
      empty.textContent = '这一格没有可列出的对象';
      box.appendChild(empty);
      return;
    }
    cellObjects.forEach((entry, index) => {
      const row = document.createElement('div');
      row.className = 'obj-row' + (index === selectedEntryIndex ? ' on' : '');
      row.dataset.kind = entry.kind;
      row.addEventListener('click', () => {
        selectedEntryIndex = index;
        selectedEntryExplicit = true;
        renderCellObjects();
        draw();
        say('选中 ' + entry.kind + ' ' + entry.name + '，Ctrl+C 复制');
      });
      const name = document.createElement('span');
      name.className = 'obj-name';
      name.textContent = entry.name + (entry.detail ? '（' + entry.detail + '）' : '');
      const kind = document.createElement('span');
      kind.className = 'obj-kind';
      kind.textContent = entry.kind;
      const remove = document.createElement('button');
      remove.textContent = '删除';
      remove.addEventListener('click', () => {
        entry.remove();
        refreshCellObjects();
        draw();
        say('已删除：' + entry.kind + ' ' + entry.name);
      });
      row.appendChild(name);
      row.appendChild(kind);
      row.appendChild(remove);
      box.appendChild(row);
    });
  }

  // 「选中」工具下的默认行：优先家具，其次墙/栅栏、树、碎石、草、污渍，最后才是地皮。
  // 以前固定从 0 开始（= 地皮），所以 Ctrl+C 永远复制地皮。
  const ENTRY_PRIORITY = ['furniture', 'walls', 'trees', 'debris', 'grass', 'filth', 'terrain'];

  function defaultEntryIndex() {
    for (const layer of ENTRY_PRIORITY) {
      const index = cellObjects.findIndex((e) => e && e.asset && e.asset.layer === layer);
      if (index >= 0) return index;
    }
    return cellObjects.length > 0 ? 0 : -1;
  }

  function refreshCellObjects() {
    cellObjects = selectRect && isRegionSelection()
      ? regionEntriesFor(selectRect)
      : (selectedCell ? cellEntriesFor(selectedCell) : []);
    if (isRegionSelection() || cellObjects.length === 0) {
      selectedEntryIndex = -1;
    } else if (selectedEntryIndex < 0 || selectedEntryIndex >= cellObjects.length) {
      selectedEntryIndex = defaultEntryIndex();
    }
    selectedEntryExplicit = false;
    renderCellObjects();
  }

  async function loadRosterLive() {
    if (location.protocol === 'file:') {
      rosterSource = 'baked';
      document.getElementById('rosterSource').textContent = '名册来源：内置快照（file:// 下不 fetch；改单位后跑 node tools/watch_map_editor.mjs）';
      return false;
    }
    try {
      const response = await fetch('../data/mapgen/unit_roster.json', { cache: 'no-store' });
      if (!response.ok) throw new Error('HTTP ' + response.status);
      const json = await response.json();
      if (!json || !Array.isArray(json.units) || json.units.length === 0) throw new Error('名册为空');
      UNIT_ROSTER = json;
      rosterSource = 'live';
      renderRoster();
      document.getElementById('rosterSource').textContent = '名册来源：实时（' + UNIT_ROSTER.units.length + ' 个单位）';
      return true;
    } catch (error) {
      rosterSource = 'baked';
      document.getElementById('rosterSource').textContent = '名册来源：内置快照（file:// 下读不到 json；加角色后跑 node tools/watch_map_editor.mjs）';
      return false;
    }
  }
  renderRoster();
  loadRosterLive();
