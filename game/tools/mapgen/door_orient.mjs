// game/tools/mapgen/door_orient.mjs
// 门朝向的唯一判定规则（生成器、编辑器、Godot 自检共用同一口径）。
//
// 口径：门要「顺着它所在的那段墙」——墙沿南北走 => 竖门（rotation 1）；墙沿东西走 => 横门（rotation 0）。
// 判法：从门格往四个方向数连续墙格（门格自己也算墙），南北总长 > 东西总长就是竖门。
// 为什么不能只看四邻：门在墙角附近时四邻会同时有墙（横竖都算），只看四邻会误判成横门。

export const DOOR_HORIZONTAL = 0;
export const DOOR_VERTICAL = 1;

/** 从 (x,y) 沿 (dx,dy) 数连续墙格（不含自身）。 */
function runLength(isWallCell, x, y, dx, dy, limit) {
  let length = 0;
  let cx = x + dx;
  let cy = y + dy;
  while (length < limit && isWallCell(cx, cy)) {
    length += 1;
    cx += dx;
    cy += dy;
  }
  return length;
}

/**
 * 门在 (x,y) 的朝向。
 * @param {(x:number,y:number)=>boolean} isWallCell 该格是不是墙/门（要包含门自己）
 * @returns {0|1} 0 = 横门，1 = 竖门
 */
export function doorOrientation(isWallCell, x, y, limit = 64) {
  const vertical = runLength(isWallCell, x, y, 0, -1, limit) + runLength(isWallCell, x, y, 0, 1, limit);
  const horizontal = runLength(isWallCell, x, y, -1, 0, limit) + runLength(isWallCell, x, y, 1, 0, limit);
  return vertical > horizontal ? DOOR_VERTICAL : DOOR_HORIZONTAL;
}
