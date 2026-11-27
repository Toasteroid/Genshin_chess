  // ---------------- 放置阵营 ----------------
  const factionButtons = { ally: 'factionAlly', enemy: 'factionEnemy', neutral: 'factionNeutral', hostile: 'factionHostile' };
  function applyFaction(faction) {
    spawnFaction = faction;
    for (const [key, id] of Object.entries(factionButtons)) {
      document.getElementById(id).classList.toggle('on', key === faction);
    }
    say('放置阵营：' + FACTION_LABELS[faction]);
  }
  for (const [key, id] of Object.entries(factionButtons)) {
    document.getElementById(id).addEventListener('click', () => applyFaction(key));
  }

  // ---------------- 波次 ----------------
  const waveSelect = document.getElementById('waveSelect');
  function refreshWaveSelect() {
    waveSelect.innerHTML = '';
    for (let wave = 0; wave < doc.waveCount; wave += 1) {
      const option = document.createElement('option');
      option.value = String(wave);
      option.textContent = wave === 0 ? '第 0 波（开局）' : '第 ' + wave + ' 波';
      waveSelect.appendChild(option);
    }
    if (currentWave >= doc.waveCount) currentWave = doc.waveCount - 1;
    waveSelect.value = String(currentWave);
  }
  waveSelect.addEventListener('change', () => {
    currentWave = parseInt(waveSelect.value, 10) || 0;
    say('出生格将放入第 ' + currentWave + ' 波');
  });
  document.getElementById('btnAddWave').addEventListener('click', () => {
    const wave = doc.addWave();
    currentWave = wave;
    refreshWaveSelect();
    say('已新增第 ' + wave + ' 波（放到这一波的出生格会在该波触发时入场）');
    draw();
  });
  refreshWaveSelect();

  // ---------------- 载入底图（data/maps 烘进来的预置） ----------------
  const presetSelect = document.getElementById('presetMap');
  for (const preset of MAP_PRESETS) {
    const option = document.createElement('option');
    option.value = preset.id;
    option.textContent = preset.id;
    presetSelect.appendChild(option);
  }
  presetSelect.addEventListener('change', () => {
    const preset = MAP_PRESETS.find((item) => item.id === presetSelect.value);
    presetSelect.value = '';
    if (!preset) return;
    const result = importMapJson(preset.json);
    refreshWaveSelect();
    say(result.ok ? '已载入底图：' + preset.id + '（' + preset.json.size[0] + '×' + preset.json.size[1] + '，家具 ' + doc.props.length + '，出生格 ' + doc.spawns.length + '）' : result.reason);
    draw();
  });
  document.getElementById('btnReloadRoster').addEventListener('click', async () => {
    const ok = await loadRosterLive();
    say(ok ? '名册已重新读取（' + UNIT_ROSTER.units.length + ' 个单位）' : '读不到名册文件，仍用内置快照');
  });

  // ---------------- 导入地图 ----------------
  document.getElementById('importFile').addEventListener('change', async (event) => {
    const file = event.target.files && event.target.files[0];
    if (!file) return;
    try {
      const json = JSON.parse(await file.text());
      const result = importMapJson(json);
      refreshWaveSelect();
      say(result.ok
        ? (result.kind === 'level'
          ? '已导入关卡：' + result.units + ' 个单位 / ' + result.waves + ' 波（地图保持当前）'
          : '已导入地图：' + doc.width + '×' + doc.height + '，家具 ' + doc.props.length + '，出生格 ' + doc.spawns.length)
        : result.reason);
      draw();
    } catch (error) {
      say('导入失败：' + error.message);
    }
  });

  // ---------------- 导出关卡 ----------------
  document.getElementById('btnExportLevel').addEventListener('click', () => {
    const level = doc.exportLevel('fairy_village_01', UNIT_ROSTER.units);
    const blob = new Blob([JSON.stringify(level, null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = level.id + '.json';
    a.click();
    URL.revokeObjectURL(a.href);
    say('已导出关卡 JSON（' + level.units.length + ' 个单位）');
  });

  document.getElementById('btnGenerate').addEventListener('click', () => generateMapFromPainting());
  document.getElementById('showOverlay').addEventListener('change', () => {
    if (generated) renderGenerated(generated);
    draw();
  });

  document.getElementById('btnExport').addEventListener('click', () => {
    if (generated) {
      const exported = MapGen.exportMap(generated, { id: 'editor_' + (+document.getElementById('pSeed').value) });
      exported.props = doc.exportJson().props;
      const blob = new Blob([JSON.stringify(exported, null, 2)], { type: 'application/json' });
      const a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = 'map_' + exported.id + '.json';
      a.click();
      URL.revokeObjectURL(a.href);
      say('已导出地图 JSON（' + exported.palette.terrain.length + ' 种地形，' + exported.props.length + ' 件家具）');
      return;
    }
    const text = JSON.stringify(doc.exportJson(), null, 2);
    const blob = new Blob([text], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'map_editor_export.json';
    a.click();
    URL.revokeObjectURL(a.href);
    say('已导出 ' + doc.props.length + ' 件家具');
  });

  window.addEventListener('resize', () => { resizeCanvas(); draw(); });
  // 布局尺寸变化（右侧参数面板/页签换行）也要重新定画布大小，否则画布下方留黑边
  if (typeof ResizeObserver !== 'undefined') {
    new ResizeObserver(() => { resizeCanvas(); draw(); }).observe(wrap);
  }
