
// game/tools/editor_core.mjs
// 编辑器文档模型（纯逻辑，无 DOM）。编辑器与 Node 测试共用这一份实现。
//
// 约束（规格 6.1）：一切操作都要**返回原因**，不允许静默失败（AGENTS §11 的精神在工具里同样适用）。

export const CELL = 32;
export const MAX_UNDO = 30;

/** 把一件家具旋转 times×90°（顺时针）。返回**新对象**，不改原目录里的定义。 */
export function rotateItem(item, times = 1) {
  const steps = ((times % 4) + 4) % 4;
  if (steps === 0) return item;
  let w = item.w, h = item.h;
  let pieces = item.pieces.map((piece) => ({ ...piece }));
  for (let s = 0; s < steps; s++) {
    const oldW = w, oldH = h;
    // 顺时针 90°：(列,行) → (旧高-1-行, 列)
    pieces = pieces.map((piece) => ({ ...piece, col: oldH - 1 - piece.row, row: piece.col }));
    w = oldH;
    h = oldW;
  }
  return { ...item, w, h, pieces, rotated: steps };
}

export class MapDoc {
  constructor(width = 60, height = 40) {
    this.width = width;
    this.height = height;
    /** @type {{id:number, item:object, x:number, y:number}[]} */
    this.props = [];
    /** 波次数量（含第 0 波=开局）。第 N 波 = 入场波次。 */
  this.waveCount = 1;
  /** @type {{config:string, side:string, faction:string, wave:number, x:number, y:number}[]} 出生格（每个单位一个）
   * faction: ally（盟友）/ enemy（敌人）/ neutral（第三方全部中立）/ hostile（第三方全部敌对） */
    this.spawns = [];
    /** 波次 → 演出标记（如 "vodyanitsa_finale"）：导入时保留、导出时写回，编辑器不做逻辑，只保证不丢 */
    this.waveScripted = {};
    this._nextId = 1;
    this._undo = [];
    this._redo = [];
    this.lastError = '';
  }

  // ------------------------------------------------------------ 撤销
  snapshot() {
    this._undo.push(JSON.stringify({
      width: this.width, height: this.height,
      props: this.props.map((p) => ({
        id: p.id, itemId: p.item.id, x: p.x, y: p.y, tint: p.tint || null,
        flipX: !!p.flipX, flipY: !!p.flipY,
      })),
      spawns: this.spawns.map((s) => ({ config: s.config, side: s.side, faction: s.faction, wave: s.wave, x: s.x, y: s.y })),
      waveCount: this.waveCount,
    }));
    if (this._undo.length > MAX_UNDO) this._undo.shift();
    this._redo.length = 0;
  }

  undo(lookup) {
    if (this._undo.length === 0) { this.lastError = '没有可撤销的操作'; return false; }
    this._redo.push(JSON.stringify({
      width: this.width, height: this.height,
      props: this.props.map((p) => ({
        id: p.id, itemId: p.item.id, x: p.x, y: p.y, tint: p.tint || null,
        flipX: !!p.flipX, flipY: !!p.flipY,
      })),
      spawns: this.spawns.map((s) => ({ config: s.config, side: s.side, faction: s.faction, wave: s.wave, x: s.x, y: s.y })),
      waveCount: this.waveCount,
    }));
    this._apply(JSON.parse(this._undo.pop()), lookup);
    return true;
  }

  redo(lookup) {
    if (this._redo.length === 0) { this.lastError = '没有可重做的操作'; return false; }
    this._undo.push(JSON.stringify({
      width: this.width, height: this.height,
      props: this.props.map((p) => ({
        id: p.id, itemId: p.item.id, x: p.x, y: p.y, tint: p.tint || null,
        flipX: !!p.flipX, flipY: !!p.flipY,
      })),
    }));
    this._apply(JSON.parse(this._redo.pop()), lookup);
    return true;
  }

  _apply(state, lookup) {
    this.width = state.width;
    this.height = state.height;
    this.props = [];
    for (const entry of state.props) {
      const item = lookup(entry.itemId);
      if (!item) continue;
      this.props.push({ id: entry.id, item, x: entry.x, y: entry.y, tint: entry.tint || null,
        flipX: !!entry.flipX, flipY: !!entry.flipY });
      this._nextId = Math.max(this._nextId, entry.id + 1);
    }
    this.spawns = (state.spawns || []).map((s) => ({
      config: s.config, side: s.side, faction: s.faction || (s.side === 'ENEMY' ? 'enemy' : 'ally'),
      wave: Number.isInteger(s.wave) ? s.wave : 0, x: s.x, y: s.y,
    }));
    this.waveCount = Number(state.waveCount) || 1;
  }

  // ------------------------------------------------------------ 尺寸
  resize(width, height) {
    if (width <= 0 || height <= 0) { this.lastError = '尺寸必须大于 0'; return { ok: false, dropped: 0 }; }
    this.snapshot();
    const dropped = this.props.filter((p) => p.x + p.item.w > width || p.y + p.item.h > height);
    this.props = this.props.filter((p) => p.x + p.item.w <= width && p.y + p.item.h <= height);
    this.width = width;
    this.height = height;
    this.lastError = dropped.length ? '尺寸缩小，移除了 ' + dropped.length + ' 件越界家具' : '';
    return { ok: true, dropped: dropped.length };
  }

  // ------------------------------------------------------------ 放置与移动
  _cells(item, x, y) {
    const out = [];
    for (const piece of item.pieces) out.push([x + piece.col, y + piece.row]);
    return out;
  }

  _occupied(excludeId = -1) {
    const set = new Set();
    for (const prop of this.props) {
      if (prop.id === excludeId) continue;
      for (const [cx, cy] of this._cells(prop.item, prop.x, prop.y)) set.add(cx + ',' + cy);
    }
    return set;
  }

  /** 能否放在 (x,y)。返回 { ok, reason }。 */
  canPlace(item, x, y, excludeId = -1) {
    if (!item) return { ok: false, reason: '没有家具' };
    if (x < 0 || y < 0 || x + item.w > this.width || y + item.h > this.height) {
      return { ok: false, reason: '超出地图范围（家具 ' + item.w + '×' + item.h + '）' };
    }
    const occupied = this._occupied(excludeId);
    for (const [cx, cy] of this._cells(item, x, y)) {
      if (occupied.has(cx + ',' + cy)) return { ok: false, reason: '与已有家具重叠' };
    }
    return { ok: true, reason: '' };
  }

  addProp(item, x, y, options) {
    const verdict = this.canPlace(item, x, y);
    if (!verdict.ok) { this.lastError = verdict.reason; return { ok: false, reason: verdict.reason, prop: null }; }
    this.snapshot();
    const opts = options || {};
    const prop = {
      id: this._nextId++, item, x, y,
      flipX: !!opts.flipX, flipY: !!opts.flipY,
    };
    this.props.push(prop);
    this.lastError = '';
    return { ok: true, reason: '', prop };
  }

  /** 镜像一件已放置的家具：axis = 'x'（左右）| 'y'（上下）。 */
  flipProp(prop, axis) {
    if (!prop || !this.props.includes(prop)) { this.lastError = '没有选中家具'; return { ok: false, reason: this.lastError }; }
    this.snapshot();
    if ((axis || 'x') === 'y') prop.flipY = !prop.flipY;
    else prop.flipX = !prop.flipX;
    this.lastError = '';
    return { ok: true, reason: '', prop };
  }

  moveProp(prop, x, y) {
    if (!prop || !this.props.includes(prop)) { this.lastError = '没有选中家具'; return { ok: false, reason: this.lastError }; }
    const verdict = this.canPlace(prop.item, x, y, prop.id);
    if (!verdict.ok) { this.lastError = verdict.reason; return { ok: false, reason: verdict.reason }; }
    this.snapshot();
    prop.x = x;
    prop.y = y;
    this.lastError = '';
    return { ok: true, reason: '' };
  }

  removeProp(prop) {
    const index = this.props.indexOf(prop);
    if (index < 0) { this.lastError = '没有选中家具'; return { ok: false, reason: this.lastError }; }
    this.snapshot();
    this.props.splice(index, 1);
    this.lastError = '';
    return { ok: true, reason: '' };
  }

  // ------------------------------------------------------------ 出生格
  spawnAt(x, y) {
    return this.spawns.find((s) => s.x === x && s.y === y) || null;
  }

  spawnOf(config) {
    return this.spawns.find((s) => s.config === config) || null;
  }

  /** 放置出生格：同一格不能有两个；**我方角色唯一**（敌人/第三方允许同类多个，波次需要 3 个线列军这种）。 */
  addSpawn(config, side, x, y, faction, wave) {
    if (!config) { this.lastError = '没有选单位'; return { ok: false, reason: this.lastError }; }
    if (x < 0 || y < 0 || x >= this.width || y >= this.height) {
      this.lastError = '出生格超出地图范围';
      return { ok: false, reason: this.lastError };
    }
    const resolvedFaction = faction || (side === 'ENEMY' ? 'enemy' : 'ally');
    if (resolvedFaction === 'ally' && this.spawnOf(config)) {
      this.lastError = config + ' 已经有出生格了（我方角色只能放一个）';
      return { ok: false, reason: this.lastError };
    }
    if (this.spawnAt(x, y)) { this.lastError = '这一格已经有出生格'; return { ok: false, reason: this.lastError }; }
    this.snapshot();
    const resolved = faction || (side === 'ENEMY' ? 'enemy' : 'ally');
    const spawn = { config, side: side || 'PLAYER', faction: resolved, wave: Number.isInteger(wave) ? wave : 0, x, y };
    this.spawns.push(spawn);
    this.lastError = '';
    return { ok: true, reason: '', spawn };
  }

  moveSpawn(spawn, x, y) {
    if (!spawn || !this.spawns.includes(spawn)) { this.lastError = '没有选中出生格'; return { ok: false, reason: this.lastError }; }
    if (x < 0 || y < 0 || x >= this.width || y >= this.height) {
      this.lastError = '出生格超出地图范围';
      return { ok: false, reason: this.lastError };
    }
    const other = this.spawnAt(x, y);
    if (other && other !== spawn) { this.lastError = '这一格已经有出生格'; return { ok: false, reason: this.lastError }; }
    this.snapshot();
    spawn.x = x;
    spawn.y = y;
    this.lastError = '';
    return { ok: true, reason: '' };
  }

  /** 每一波的统计：我方/敌方/第三方人数 + 单位组成（按出现次数降序）。
   * 纯逻辑、不碰 DOM —— 编辑器面板与 Node 测试共用同一份。 */
  waveStats() {
    const out = [];
    for (let wave = 0; wave < this.waveCount; wave += 1) {
      const list = this.spawns.filter((s) => (s.wave || 0) === wave);
      const byConfig = new Map();
      let ally = 0, enemy = 0, other = 0;
      for (const spawn of list) {
        const faction = spawn.faction || ((spawn.side || 'PLAYER') === 'ENEMY' ? 'enemy' : 'ally');
        if (faction === 'ally') ally += 1;
        else if (faction === 'enemy') enemy += 1;
        else other += 1;
        byConfig.set(spawn.config, (byConfig.get(spawn.config) || 0) + 1);
      }
      const units = Array.from(byConfig.entries())
        .map(([config, count]) => ({ config, count }))
        .sort((a, b) => (b.count - a.count) || a.config.localeCompare(b.config));
      out.push({
        wave,
        total: list.length,
        ally,
        enemy,
        other,
        units,
        trigger: wave === 0 ? 'start' : (wave === 1 ? 'start' : 'wave_cleared'),
      });
    }
    return out;
  }

  /** 清空某一波的出生格（保留波次本身）。 */
  clearWave(wave) {
    if (!Number.isInteger(wave) || wave < 0 || wave >= this.waveCount) {
      this.lastError = '波次不存在：' + wave;
      return { ok: false, reason: this.lastError, removed: 0 };
    }
    const before = this.spawns.length;
    this.snapshot();
    this.spawns = this.spawns.filter((s) => (s.wave || 0) !== wave);
    return { ok: true, reason: '', removed: before - this.spawns.length };
  }

  /** 删除某一波：该波出生格一起删掉，并把后面的波次序号前移（不留空洞）。 */
  removeWave(wave) {
    if (!Number.isInteger(wave) || wave <= 0 || wave >= this.waveCount) {
      this.lastError = wave === 0 ? '开局波（第 0 波）不能删除' : ('波次不存在：' + wave);
      return { ok: false, reason: this.lastError, removed: 0 };
    }
    this.snapshot();
    const before = this.spawns.length;
    this.spawns = this.spawns.filter((s) => (s.wave || 0) !== wave);
    for (const spawn of this.spawns) if ((spawn.wave || 0) > wave) spawn.wave -= 1;
    this.waveCount -= 1;
    // 演出标记跟着波次序号一起前移/删除
    const shifted = {};
    for (const [key, value] of Object.entries(this.waveScripted)) {
      const id = Number(key);
      if (id === wave) continue;
      shifted[id > wave ? id - 1 : id] = value;
    }
    this.waveScripted = shifted;
    return { ok: true, reason: '', removed: before - this.spawns.length };
  }

  /** 新增一个波次（返回新波次编号） */
  addWave() {
    this.snapshot();
    this.waveCount += 1;
    return this.waveCount - 1;
  }

  /** 把某个出生格改到指定波次 */
  setSpawnWave(spawn, wave) {
    if (!spawn || !this.spawns.includes(spawn)) { this.lastError = '没有选中出生格'; return { ok: false, reason: this.lastError }; }
    if (!Number.isInteger(wave) || wave < 0 || wave >= this.waveCount) {
      this.lastError = '波次不存在：' + wave;
      return { ok: false, reason: this.lastError };
    }
    this.snapshot();
    spawn.wave = wave;
    return { ok: true, reason: '' };
  }

  /** 改阵营（工具栏选了新类型后点已有出生格就改它） */
  setSpawnFaction(spawn, faction) {
    if (!spawn || !this.spawns.includes(spawn)) { this.lastError = '没有选中出生格'; return { ok: false, reason: this.lastError }; }
    this.snapshot();
    spawn.faction = faction;
    spawn.side = faction === 'ally' ? 'PLAYER' : 'ENEMY';
    return { ok: true, reason: '' };
  }

  setSpawnSide(spawn, side) {
    if (!spawn || !this.spawns.includes(spawn)) { this.lastError = '没有选中出生格'; return { ok: false, reason: this.lastError }; }
    this.snapshot();
    spawn.side = side;
    return { ok: true, reason: '' };
  }

  removeSpawn(spawn) {
    const index = this.spawns.indexOf(spawn);
    if (index < 0) { this.lastError = '没有选中出生格'; return { ok: false, reason: this.lastError }; }
    this.snapshot();
    this.spawns.splice(index, 1);
    return { ok: true, reason: '' };
  }

  /** 命中测试：像素坐标 → 家具。 */
  propAtPixel(px, py) {
    const cx = Math.floor(px / CELL);
    const cy = Math.floor(py / CELL);
    for (let i = this.props.length - 1; i >= 0; i--) {
      const prop = this.props[i];
      for (const [x, y] of this._cells(prop.item, prop.x, prop.y)) {
        if (x === cx && y === cy) return prop;
      }
    }
    return null;
  }

  clear() {
    this.snapshot();
    this.props = [];
  }

  exportJson() {
    return {
      version: 1,
      size: [this.width, this.height],
      props: this.props.map((p) => ({
        item: p.item.id, layer: p.item.layer || 'furniture', x: p.x, y: p.y, tint: p.tint || null,
        // 只在镜像时写字段，避免给每件家具平白加两个 false
        ...(p.flipX ? { flip_x: true } : {}),
        ...(p.flipY ? { flip_y: true } : {}),
      })),
      spawns: this.spawns.map((s) => ({ config: s.config, side: s.side, faction: s.faction, wave: s.wave, cell: [s.x, s.y] })),
      wave_count: this.waveCount,
    };
  }

  /** 导出 Godot 关卡 JSON（BattleScenario 的格式）。roster 提供 avatar/role/weapon。 */
  exportLevel(id, roster) {
    const byConfig = new Map((roster || []).map((u) => [u.config, u]));
    const asUnit = (s, index) => {
      const meta = byConfig.get(s.config) || {};
      return {
        unit_id: index,
        avatar: meta.avatar || s.config,
        role: meta.role || '',
        side: s.side,
        faction: s.faction,
        config: s.config,
        cell: [s.x, s.y],
        main_weapon: meta.main_weapon || meta.weapon_hint || '',
        rank: meta.rank || 'Normal',   // 名册里带 rank（Elite 等），导出必须保留
      };
    };
    // 波次单位是**生成模板**，不写 unit_id：运行时会分配新 id，
    // 如果每波都从 1 开始编号，会和初始单位撞（"unit_id 重复：1"）。
    const asWaveUnit = (s) => {
      const unit = asUnit(s, 0);
      delete unit.unit_id;   // 生成模板不写 id（运行时分配，否则每波都从 1 开始会撞）
      return unit;
    };
    const initial = this.spawns.filter((s) => (s.wave || 0) === 0).map((s, index) => asUnit(s, index + 1));
    const waves = [];
    for (let wave = 1; wave < this.waveCount; wave += 1) {
      const units = this.spawns.filter((s) => (s.wave || 0) === wave).map(asWaveUnit);
      if (units.length === 0) continue;
      waves.push({
        id: wave,
        // 第 1 波用 flow_start：进入战斗流程（第一个我方回合）才入场，不是开局就刷（用户 2026-11-28 裁决）
        trigger: wave === 1 ? { type: 'flow_start' } : { type: 'wave_cleared', wave: wave - 1 },
        ...(this.waveScripted[wave] ? { scripted: this.waveScripted[wave] } : {}),
        units,
      });
    }
    return { id: id || 'generated_level', grid_size: [this.width, this.height], seed: 20261126, units: initial, waves };
  }

  /** 导入地图 JSON：恢复尺寸、道具、出生格（地图图层由调用方保留为背景）。 */
  importMap(json, findItem) {
    if (!json || !Array.isArray(json.size) || json.size.length !== 2) {
      this.lastError = '不是地图 JSON（缺 size）';
      return { ok: false, reason: this.lastError };
    }
    this.snapshot();
    this.width = Number(json.size[0]);
    this.height = Number(json.size[1]);
    this.props = [];
    for (const entry of json.props || []) {
      // 兼容两种 id：素材清单里是 "furniture:xxx"，纯家具目录里是 "xxx"
      const raw = String(entry.item || '');
      const item = findItem
        ? (findItem(raw) || findItem('furniture:' + raw) || findItem(raw.replace(/^furniture:/, '')))
        : null;
      if (!item) continue;
      const rotation = Number(entry.rotated) || 0;
      let placedItem = item;
      if (Array.isArray(item.variants) && item.variants.length > 0) {
        const v = item.variants[((rotation % item.variants.length) + item.variants.length) % item.variants.length];
        placedItem = { ...item, w: v.w, h: v.h, pieces: v.pieces.map((p) => ({ ...p })), rotated: 0, variantRotation: rotation };
      } else if (rotation) {
        placedItem = rotateItem(item, rotation);
      }
      this.props.push({
        id: this._nextId++, item: placedItem, x: Number(entry.x), y: Number(entry.y), tint: entry.tint || null,
        flipX: !!entry.flip_x, flipY: !!entry.flip_y,
      });
    }
    this.spawns = (json.spawns || []).map((s) => ({
      config: s.config,
      side: s.side || 'PLAYER',
      faction: s.faction || ((s.side || 'PLAYER') === 'ENEMY' ? 'enemy' : 'ally'),
      wave: Number.isInteger(s.wave) ? s.wave : 0,
      x: Number((s.cell && s.cell[0]) || 0),
      y: Number((s.cell && s.cell[1]) || 0),
    }));
    this.waveCount = Math.max(1, Number(json.wave_count) || 1);
    this.waveScripted = {};
    for (const wave of json.waves || []) {
      if (wave && wave.scripted) this.waveScripted[Number(wave.id) || 0] = String(wave.scripted);
    }
    this.lastError = '';
    return { ok: true, reason: '', props: this.props.length, spawns: this.spawns.length };
  }
}
