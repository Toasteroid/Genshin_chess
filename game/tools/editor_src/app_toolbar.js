  // ---------------------------------------------------------------- 工具栏
  document.getElementById('search').addEventListener('input', (event) => buildList(event.target.value));
  document.getElementById('btnUndo').addEventListener('click', () => { doc.undo((id) => lookup.get(id)); selected = null; draw(); });
  document.getElementById('btnRedo').addEventListener('click', () => { doc.redo((id) => lookup.get(id)); selected = null; draw(); });
  document.getElementById('btnClear').addEventListener('click', () => { doc.clear(); selected = null; draw(); });
  document.getElementById('btnResize').addEventListener('click', () => {
    const w = Math.max(20, Math.min(275, Number(document.getElementById('inW').value)));
    const h = Math.max(20, Math.min(275, Number(document.getElementById('inH').value)));
    const result = doc.resize(w, h);
    resetPainting(w, h);
    say(result.dropped ? '尺寸已改，移除 ' + result.dropped + ' 件越界家具' : '尺寸已改为 ' + w + '×' + h);
    refreshStatus();
    draw();
  });
  // ---------------- 工具按钮 ----------------
  const toolButtons = { pan: 'toolPan', select: 'toolSelect', prop: 'toolProp', paint: 'toolPaint', region: 'toolRegion', lake: 'toolLake', erase: 'toolErase', spawn: 'toolSpawn' };
  function setTool(next) {
    tool = next;
    for (const [key, id] of Object.entries(toolButtons)) {
      document.getElementById(id).classList.toggle('on', key === next);
    }
    document.getElementById('biomes').style.display = next === 'region' ? 'flex' : 'none';
    canvas.style.cursor = next === 'pan' ? 'grab' : (next === 'select' ? 'pointer' : 'crosshair');
    say('');

    draw();
  }
  for (const [key, id] of Object.entries(toolButtons)) {
    document.getElementById(id).addEventListener('click', () => setTool(key));
  }
  const biomeBar = document.getElementById('biomes');
  for (const id of BIOME_IDS) {
    const button = document.createElement('button');
    button.textContent = BIOME_LABELS[id];
    button.dataset.biome = id;
    if (id === biome) button.classList.add('on');
    button.addEventListener('click', () => {
      biome = id;
      for (const el of biomeBar.querySelectorAll('button')) el.classList.toggle('on', el.dataset.biome === id);
    });
    biomeBar.appendChild(button);
  }
  document.getElementById('brush').addEventListener('input', (event) => {
    brush = Math.max(1, Math.min(12, Number(event.target.value) || 1));
  });
  document.getElementById('wallAuto').addEventListener('change', (event) => {
    wallAuto = event.target.checked;
    if (wallAuto) {
      for (let y = 0; y < doc.height; y++) for (let x = 0; x < doc.width; x++) autotileWallAt(x, y);
    }
    say(wallAuto ? '墙自动连接：开' : '墙自动连接：关');
    draw();
  });