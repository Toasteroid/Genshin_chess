  // ---------------- 染色（墙/门/家具） ----------------
  const TINT_PRESETS = [
    '#ffffff', '#d9d9d9', '#8c8c8c', '#404040', '#000000',
    '#ff4d4f', '#ff7a45', '#ffa940', '#ffd666', '#bae637',
    '#73d13d', '#36cfc9', '#40a9ff', '#597ef7', '#9254de',
    '#f759ab', '#d4380d', '#ad6800', '#08979c', '#237804',
  ];
  const TINT_TABS = ['ground', 'wall', 'door', 'furniture'];

  function rgbHex(r, g, b) {
    const clamp = (v) => Math.max(0, Math.min(255, Number(v) || 0));
    return '#' + [clamp(r), clamp(g), clamp(b)].map((v) => v.toString(16).padStart(2, '0')).join('');
  }
  function hexRgb(hex) {
    const text = String(hex || '').replace('#', '');
    const value = parseInt(text.length === 3 ? text.split('').map((c) => c + c).join('') : text, 16);
    if (!Number.isFinite(value)) return { r: 255, g: 102, b: 0 };
    return { r: (value >> 16) & 255, g: (value >> 8) & 255, b: value & 255 };
  }
  function syncTintInputs() {
    const rgb = hexRgb(tintColor);
    document.getElementById('tintColor').value = tintColor;
    document.getElementById('tintR').value = rgb.r;
    document.getElementById('tintG').value = rgb.g;
    document.getElementById('tintB').value = rgb.b;
    for (const button of document.querySelectorAll('#tintSwatches button')) {
      button.classList.toggle('on', button.dataset.color.toLowerCase() === tintColor.toLowerCase());
    }
  }

  function updateTintPanel(tabId) {
    const visible = TINT_TABS.includes(tabId);
    document.getElementById('tintTitle').style.display = visible ? 'block' : 'none';
    document.getElementById('tintPanel').style.display = visible ? 'block' : 'none';
  }

  function applyTintToProp(prop, color) {
    if (!prop) return false;
    prop.tint = color || null;
    return true;
  }
  function applyTintToWallCell(x, y, color) {
    const index = y * doc.width + x;
    if (!hand.walls.has(index)) return false;
    if (color) handTint.walls.set(index, color); else handTint.walls.delete(index);
    return true;
  }
  function applyTintToTerrainCell(x, y, color) {
    const index = y * doc.width + x;
    if (!generated || !generated.terrainNames || !generated.terrainNames[index]) return false;
    if (color) handTint.terrain.set(index, color); else handTint.terrain.delete(index);
    return true;
  }

  function applyTintToSelection(color) {
    let count = 0;
    const region = isRegionSelection && isRegionSelection();
    const b = region ? regionBounds(selectRect) : null;
    if (activeTab === 'ground') {
      if (region) {
        for (let y = b.y0; y <= b.y1; y++) for (let x = b.x0; x <= b.x1; x++) if (applyTintToTerrainCell(x, y, color)) count++;
      } else if (selectedCell && applyTintToTerrainCell(selectedCell.x, selectedCell.y, color)) {
        count++;
      }
    } else if (activeTab === 'furniture') {
      if (region) {
        for (const prop of doc.props) {
          const overlaps = prop.x + prop.item.w > b.x0 && prop.x <= b.x1 && prop.y + prop.item.h > b.y0 && prop.y <= b.y1;
          if (overlaps && applyTintToProp(prop, color)) count++;
        }
      } else if (selected && applyTintToProp(selected, color)) {
        count++;
      }
    } else {
      if (region) {
        for (let y = b.y0; y <= b.y1; y++) for (let x = b.x0; x <= b.x1; x++) if (applyTintToWallCell(x, y, color)) count++;
      } else if (selectedCell && applyTintToWallCell(selectedCell.x, selectedCell.y, color)) {
        count++;
      }
    }
    draw();
    refreshCellObjects();
    return count;
  }

  document.getElementById('tintColor').addEventListener('input', (event) => {
    tintColor = event.target.value;
    syncTintInputs();
  });
  for (const id of ['tintR', 'tintG', 'tintB']) {
    document.getElementById(id).addEventListener('input', () => {
      tintColor = rgbHex(document.getElementById('tintR').value, document.getElementById('tintG').value, document.getElementById('tintB').value);
      syncTintInputs();
    });
  }
  document.getElementById('tintEnabled').addEventListener('change', (event) => {
    tintEnabled = event.target.checked;
    say(tintEnabled ? '染色：开（新放置的墙/家具使用当前颜色）' : '染色：关（已有染色保留）');
  });
  document.getElementById('btnApplyTint').addEventListener('click', () => {
    const n = applyTintToSelection(tintColor);
    say(n > 0 ? '已染色 ' + n + ' 个对象' : '没有可染色的选中对象');
  });
  document.getElementById('btnClearTint').addEventListener('click', () => {
    const n = applyTintToSelection(null);
    say(n > 0 ? '已取消染色 ' + n + ' 个对象' : '没有可取消染色的选中对象');
  });
  for (const color of TINT_PRESETS) {
    const button = document.createElement('button');
    button.dataset.color = color;
    button.style.background = color;
    button.title = color;
    button.addEventListener('click', () => { tintColor = color; syncTintInputs(); });
    document.getElementById('tintSwatches').appendChild(button);
  }
  syncTintInputs();
