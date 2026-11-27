// game/tools/editor_render.mjs
// 纯几何：家具/植被的每一片贴图应该画在哪个屏幕矩形。
// 不碰 DOM、不读图片；尺寸由调用方传入（浏览器传 naturalWidth，Node 测试传固定值）。
export function pieceRects(item, cellX, cellY, size, cellPx, sizeOf, toScreen) {
  const vw = item.visual ? item.visual[0] : item.w;
  const vh = item.visual ? item.visual[1] : item.h;
  const offX = (vw - item.w) / 2;
  // 树：树根（贴图底部中心）对齐格心；其余物件：贴图中心对齐格心
  const offY = item.layer === 'trees' ? (vh - 0.5) : (vh - item.h) / 2;
  const rects = [];
  for (const piece of item.pieces) {
    const measured = sizeOf ? sizeOf(piece.file) : null;
    const imgW = measured && measured.w > 0 ? measured.w : cellPx;
    const imgH = measured && measured.h > 0 ? measured.h : cellPx;
    const [sx, sy] = toScreen(cellX + piece.col - offX, cellY + piece.row - offY);
    rects.push({
      file: piece.file,
      sx,
      sy,
      w: size * (imgW / cellPx),
      h: size * (imgH / cellPx),
      // 整件家具旋转时，每一片贴图也要跟着转（床头才不会留在原来的朝向）
      angle: ((item.rotated || 0) % 4) * 90,
    });
  }
  return rects;
}
