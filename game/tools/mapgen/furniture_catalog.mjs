
// game/tools/furniture_catalog.mjs
// 多格家具「还原」的纯逻辑（唯一的算法实现，编辑器与同步脚本共用）。
//
// 背景（用户 2026-11-24 / 规格 6.1）：家具素材被切成了 32×32 的小块，文件名里带着位置：
//   <家具名>_<朝向>_r<行>c<列>.png      例如 bed_front_r1c0.png
//   <家具名>_<朝向>.png                 例如 armchair_back.png（单格，没有行列）
//   <家具名>.png                        例如 chesstable.png（单格，无朝向）
// 还原 = 按 r/c 把小块摆回它原来的位置，拼成一整件家具。

export const CELL = 32;

const POSITIONAL = /^(?<base>.+?)_(?<orientation>back|front|side)_r(?<row>\d+)c(?<col>\d+)$/;
const ORIENTED = /^(?<base>.+?)_(?<orientation>back|front|side)$/;

/**
 * 解析一个文件名（不含扩展名）。
 * 返回 { base, orientation, row, col, positional } 或 null（认不出）。
 */
export function parsePieceName(name) {
  const m = POSITIONAL.exec(name);
  if (m) {
    return {
      base: m.groups.base,
      orientation: m.groups.orientation,
      row: Number(m.groups.row),
      col: Number(m.groups.col),
      positional: true,
    };
  }
  const o = ORIENTED.exec(name);
  if (o) {
    return { base: o.groups.base, orientation: o.groups.orientation, row: 0, col: 0, positional: false };
  }
  if (!name) return null;
  return { base: name, orientation: "", row: 0, col: 0, positional: false };
}

/**
 * 把素材清单分组成家具。
 * files: [{ file: String, w: Number, h: Number }]（file 为文件名，含 .png）
 * 返回 items: [{
 *   id, base, orientation, w, h,          // w/h 以「格」为单位
 *   pieces: [{ file, col, row, w, h }],   // 小块的位置（格）与像素尺寸
 *   complete: Boolean                     // 所有格都被覆盖（无空洞）
 * }]
 */
export function buildCatalog(files) {
  const groups = new Map();
  for (const entry of files) {
    const name = String(entry.file || '').replace(/\.png$/i, '');
    const parsed = parsePieceName(name);
    if (!parsed) continue;
    const key = parsed.base + (parsed.orientation ? '_' + parsed.orientation : '');
    if (!groups.has(key)) {
      groups.set(key, {
        id: key,
        base: parsed.base,
        orientation: parsed.orientation,
        pieces: [],
      });
    }
    groups.get(key).pieces.push({
      file: entry.file,
      col: parsed.col,
      row: parsed.row,
      w: entry.w || CELL,
      h: entry.h || CELL,
    });
  }
  const items = [];
  for (const group of groups.values()) {
    let maxCol = 0;
    let maxRow = 0;
    for (const piece of group.pieces) {
      maxCol = Math.max(maxCol, piece.col + Math.max(1, Math.round(piece.w / CELL)));
      maxRow = Math.max(maxRow, piece.row + Math.max(1, Math.round(piece.h / CELL)));
    }
    // 一片可能占多格（整图家具：一张 256×256 就是 8×8），要把覆盖的每一格都记上，
    // 否则整图家具会被误判成「有空格」。
    const covered = new Set();
    for (const piece of group.pieces) {
      const spanCols = Math.max(1, Math.round(piece.w / CELL));
      const spanRows = Math.max(1, Math.round(piece.h / CELL));
      for (let dr = 0; dr < spanRows; dr++) {
        for (let dc = 0; dc < spanCols; dc++) {
          covered.add((piece.row + dr) + ',' + (piece.col + dc));
        }
      }
    }
    let complete = true;
    for (let row = 0; row < maxRow; row++) {
      for (let col = 0; col < maxCol; col++) {
        if (!covered.has(row + ',' + col)) complete = false;
      }
    }
    items.push({
      id: group.id,
      base: group.base,
      orientation: group.orientation,
      w: maxCol,
      h: maxRow,
      pieces: group.pieces.slice().sort((a, b) => (a.row - b.row) || (a.col - b.col)),
      complete,
    });
  }
  items.sort((a, b) => (a.base.localeCompare(b.base)) || a.orientation.localeCompare(b.orientation));
  return items;
}

/** 校验：同一格不能有两块；尺寸必须整除 32；缺格要在 issues 里写出来。 */
export function validateCatalog(items) {
  const issues = [];
  const ids = new Set();
  for (const item of items) {
    if (ids.has(item.id)) issues.push('重复的家具 id：' + item.id);
    ids.add(item.id);
    if (item.w <= 0 || item.h <= 0) issues.push(item.id + '：尺寸非法 ' + item.w + '×' + item.h);
    if (!item.complete) issues.push(item.id + '：有空格（' + item.w + '×' + item.h + '）');
    const seen = new Set();
    for (const piece of item.pieces) {
      const key = piece.row + ',' + piece.col;
      if (seen.has(key)) issues.push(item.id + '：同一格有两块（' + key + '）');
      seen.add(key);
      if (piece.w % CELL !== 0 || piece.h % CELL !== 0) {
        issues.push(piece.file + '：像素尺寸不是 32 的整数倍（' + piece.w + '×' + piece.h + '）');
      }
    }
  }
  return issues;
}

/** 家具在某个格上占用的所有格坐标（用于地图落点与冲突检测）。 */
export function cellsOf(item, originX, originY) {
  const out = [];
  for (const piece of item.pieces) {
    const spanCols = Math.max(1, Math.round((piece.w || CELL) / CELL));
    const spanRows = Math.max(1, Math.round((piece.h || CELL) / CELL));
    for (let dr = 0; dr < spanRows; dr++) {
      for (let dc = 0; dc < spanCols; dc++) {
        out.push([originX + piece.col + dc, originY + piece.row + dr]);
      }
    }
  }
  return out;
}

/** 两件家具是否重叠。 */
export function overlaps(a, ax, ay, b, bx, by) {
  const set = new Set(cellsOf(a, ax, ay).map((c) => c[0] + ',' + c[1]));
  return cellsOf(b, bx, by).some((c) => set.has(c[0] + ',' + c[1]));
}

/** 家具的像素包围盒（用于编辑器预览与命中测试）。 */
export function pixelRect(item, originX, originY) {
  return {
    x: originX * CELL,
    y: originY * CELL,
    w: item.w * CELL,
    h: item.h * CELL,
  };
}
