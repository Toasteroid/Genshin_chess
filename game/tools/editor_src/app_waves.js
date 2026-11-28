  // ---------------- 波次面板（出生点 / 敌人波次的可见视图） ----------------
  const wavePanel = document.getElementById('wavePanel');
  const onlyWaveBox = document.getElementById('onlyWave');

  function waveLabel(wave) {
    if (wave === 0) return '第 0 波（开局）';
    if (wave === 1) return '第 1 波（开场触发）';
    return '第 ' + wave + ' 波（W' + (wave - 1) + ' 清空后）';
  }

  function waveUnitsText(row) {
    return row.units.length
      ? row.units.map((u) => unitNameOf(u.config) + '×' + u.count).join('、')
      : '（空波，导出时会被跳过）';
  }

  /** 重建「波次」下拉框选项并夹住当前波（面板与下拉框共用一个真相：doc.waveCount + currentWave）。 */
  function syncWaveOptions() {
    const select = document.getElementById('waveSelect');
    if (!select) return;
    select.innerHTML = '';
    for (let wave = 0; wave < doc.waveCount; wave += 1) {
      const option = document.createElement('option');
      option.value = String(wave);
      option.textContent = wave === 0 ? '第 0 波（开局）' : '第 ' + wave + ' 波';
      select.appendChild(option);
    }
    if (currentWave >= doc.waveCount) currentWave = doc.waveCount - 1;
    if (currentWave < 0) currentWave = 0;
    select.value = String(currentWave);
  }

  function refreshWavePanel() {
    if (!wavePanel) return;
    syncWaveOptions();
    wavePanel.innerHTML = '';
    const stats = doc.waveStats();
    for (const row of stats) {
      const rowEl = document.createElement('div');
      rowEl.className = 'wave-row' + (row.wave === currentWave ? ' on' : '');
      rowEl.title = waveUnitsText(row);

      const head = document.createElement('div');
      head.className = 'wave-head';
      const name = document.createElement('span');
      name.textContent = waveLabel(row.wave);
      const count = document.createElement('span');
      count.className = 'wave-count';
      count.textContent = '我方 ' + row.ally + ' · 敌方 ' + row.enemy
        + (row.other ? ' · 第三方 ' + row.other : '') + ' · 共 ' + row.total;
      head.appendChild(name);
      head.appendChild(count);
      rowEl.appendChild(head);

      const units = document.createElement('div');
      units.className = 'wave-units';
      units.textContent = waveUnitsText(row);
      rowEl.appendChild(units);

      const actions = document.createElement('div');
      actions.className = 'wave-actions';
      const clearBtn = document.createElement('button');
      clearBtn.textContent = '清空该波';
      clearBtn.disabled = row.total === 0;
      clearBtn.addEventListener('click', (event) => {
        event.stopPropagation();
        const res = doc.clearWave(row.wave);
        say(res.ok ? ('已清空' + waveLabel(row.wave) + '：移除 ' + res.removed + ' 个出生格') : res.reason);
        refreshWavePanel();
        draw();
      });
      actions.appendChild(clearBtn);
      if (row.wave > 0) {
        const delBtn = document.createElement('button');
        delBtn.textContent = '删除该波';
        delBtn.addEventListener('click', (event) => {
          event.stopPropagation();
          const res = doc.removeWave(row.wave);
          if (res.ok) {
            say('已删除' + waveLabel(row.wave) + '（' + res.removed + ' 个出生格），后面的波次序号前移');
            refreshWaveSelect();
          } else {
            say(res.reason);
          }
          refreshWavePanel();
          draw();
        });
        actions.appendChild(delBtn);
      }
      rowEl.appendChild(actions);

      rowEl.addEventListener('click', () => {
        setCurrentWave(row.wave);
        say('当前波次：' + waveLabel(row.wave) + '（新放的出生格进这一波）');
      });
      wavePanel.appendChild(rowEl);
    }
    const summary = document.getElementById('waveSummary');
    if (summary) {
      summary.textContent = '出生点 ' + doc.spawns.length + ' 个 / ' + doc.waveCount + ' 波（含开局波）'
        + (onlyCurrentWave ? ' · 只显示当前波' : '');
    }
  }

  /** 切换当前波：下拉框、面板高亮、画布高亮三处同步。 */
  function setCurrentWave(wave) {
    const next = Math.max(0, Math.min(doc.waveCount - 1, Number(wave) || 0));
    currentWave = next;
    refreshWavePanel();   // 内部会同步下拉框
    draw();
  }

  // 一键载入关卡预置（data/battles/*.json）的出生点与波次，省得手点 18 个格子
  const presetLevelSelect = document.getElementById('presetLevel');
  if (presetLevelSelect && typeof LEVEL_PRESETS !== 'undefined') {
    for (const preset of LEVEL_PRESETS) {
      const option = document.createElement('option');
      option.value = preset.id;
      option.textContent = preset.id;
      presetLevelSelect.appendChild(option);
    }
    presetLevelSelect.addEventListener('change', () => {
      const preset = LEVEL_PRESETS.find((item) => item.id === presetLevelSelect.value);
      presetLevelSelect.value = '';
      if (!preset) return;
      const applied = applyLevelUnits(preset.json);
      refreshWavePanel();
      draw();
      say('已载入关卡 ' + preset.id + '：出生点 ' + applied.units + ' 个 / 波次 ' + applied.waves
        + '（面板里可切波查看）');
    });
  }

  if (onlyWaveBox) {
    onlyWaveBox.checked = onlyCurrentWave;
    onlyWaveBox.addEventListener('change', () => {
      onlyCurrentWave = !!onlyWaveBox.checked;
      refreshWavePanel();
      draw();
      say(onlyCurrentWave ? '只显示第 ' + currentWave + ' 波的出生格' : '显示全部波次的出生格');
    });
  }
