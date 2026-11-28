  // ---------------- 染色（墙/门/家具） ----------------
  // Excel 默认调色板 10×6：10 个主题色列 × 5 档（浅→深）+ 标准色 1 行
  // 主题列：背景1/文本1/背景2/文本2/蓝/橙/灰/金/浅蓝/绿（Office 默认主题）
  const TINT_THEMES = [
    '#ffffff', '#000000', '#e7e6e6', '#44546a', '#4472c4',
    '#ed7d31', '#a5a5a5', '#ffc000', '#5b9bd5', '#70ad47',
  ];
  const TINT_THEME_LEVELS = [
    { target: '#ffffff', amount: 0.80 },
    { target: '#ffffff', amount: 0.60 },
    { target: '#ffffff', amount: 0.40 },
    { target: null, amount: 0 },
    { target: '#000000', amount: 0.25 },
  ];
  // Excel「标准色」一行
  const TINT_STANDARD = [
    '#c00000', '#ff0000', '#ff9900', '#ffff00', '#92d050',
    '#00b050', '#00b0f0', '#0070c0', '#002060', '#7030a0',
  ];
  function mixHex(hex, target, amount) {
    if (target == null || amount === 0) return hex.toLowerCase();
    const a = hexRgb(hex), b = hexRgb(target);
    return rgbHex(
      Math.round(a.r + (b.r - a.r) * amount),
      Math.round(a.g + (b.g - a.g) * amount),
      Math.round(a.b + (b.b - a.b) * amount),
    );
  }
  // 行优先：5 行主题色（上浅下深）+ 第 6 行标准色，CSS 10 列
  const TINT_PRESETS = [];
  for (const level of TINT_THEME_LEVELS) {
    for (const theme of TINT_THEMES) TINT_PRESETS.push(mixHex(theme, level.target, level.amount));
  }
  for (const color of TINT_STANDARD) TINT_PRESETS.push(color);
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
  // 点颜色/改颜色 = 明确想染色：自动勾选「启用染色」，避免「选了墙再选颜色仍然是白墙」
  function chooseTint(color) {
    tintColor = color;
    tintEnabled = true;
    const enabled = document.getElementById('tintEnabled');
    if (enabled) enabled.checked = true;
    syncTintInputs();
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
    chooseTint(event.target.value);
  });
  for (const id of ['tintR', 'tintG', 'tintB']) {
    document.getElementById(id).addEventListener('input', () => {
      chooseTint(rgbHex(document.getElementById('tintR').value, document.getElementById('tintG').value, document.getElementById('tintB').value));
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
    button.addEventListener('click', () => { chooseTint(color); });
    document.getElementById('tintSwatches').appendChild(button);
  }
  syncTintInputs();
