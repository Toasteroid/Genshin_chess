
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
    this._nextId = 1;
    this._undo = [];
    this._redo = [];
    this.lastError = '';
  }

  // ------------------------------------------------------------ 撤销
  snapshot() {
    this._undo.push(JSON.stringify({ width: this.width, height: this.height, props: this.props.map((p) => ({ id: p.id, itemId: p.item.id, x: p.x, y: p.y })) }));
    if (this._undo.length > MAX_UNDO) this._undo.shift();
    this._redo.length = 0;
  }

  undo(lookup) {
    if (this._undo.length === 0) { this.lastError = '没有可撤销的操作'; return false; }
    this._redo.push(JSON.stringify({ width: this.width, height: this.height, props: this.props.map((p) => ({ id: p.id, itemId: p.item.id, x: p.x, y: p.y })) }));
    this._apply(JSON.parse(this._undo.pop()), lookup);
    return true;
  }

  redo(lookup) {
    if (this._redo.length === 0) { this.lastError = '没有可重做的操作'; return false; }
    this._undo.push(JSON.stringify({ width: this.width, height: this.height, props: this.props.map((p) => ({ id: p.id, itemId: p.item.id, x: p.x, y: p.y })) }));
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
      this.props.push({ id: entry.id, item, x: entry.x, y: entry.y });
      this._nextId = Math.max(this._nextId, entry.id + 1);
    }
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

  addProp(item, x, y) {
    const verdict = this.canPlace(item, x, y);
    if (!verdict.ok) { this.lastError = verdict.reason; return { ok: false, reason: verdict.reason, prop: null }; }
    this.snapshot();
    const prop = { id: this._nextId++, item, x, y };
    this.props.push(prop);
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
      props: this.props.map((p) => ({ item: p.item.id, layer: p.item.layer || 'furniture', x: p.x, y: p.y })),
    };
  }
}
