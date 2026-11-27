// game/tools/test_editor_render.mjs
// 纯几何守卫：多格家具的每一片都必须按自己的像素尺寸画，不能被拉伸到整件尺寸。
import { pieceRects } from '../editor_src/editor_render.mjs';
import { rotateItem } from '../editor_src/editor_core.mjs';

let checks = 0;
let failures = 0;
const check = (label, ok) => { checks++; if (!ok) { failures++; console.log('  FAIL ' + label); } };
const cellPx = 32;
const toScreen = (cx, cy) => [cx * cellPx, cy * cellPx];
const sizeOf = (file) => ({ w: file.includes('tree') ? 64 : 32, h: file.includes('tree') ? 64 : 32 });

console.log('=== 家具分片几何 ===');
const bed = {
  w: 2, h: 1,
  pieces: [
    { file: 'bed_r0c0.png', col: 0, row: 0 },
    { file: 'bed_r0c1.png', col: 1, row: 0 },
  ],
};
const bedRects = pieceRects(bed, 10, 10, 32, cellPx, sizeOf, toScreen);
check('2×1 床有 2 片', bedRects.length === 2);
check('每片 1 格（32×32），不是整件 64×32', bedRects.every((r) => r.w === 32 && r.h === 32));
check('两片横向相邻', bedRects[0].sx === 320 && bedRects[1].sx === 352);

const tree = {
  w: 1, h: 1, visual: [2, 2], layer: 'trees',
  pieces: [{ file: 'tree.png', col: 0, row: 0 }],
};
const treeRects = pieceRects(tree, 10, 10, 32, cellPx, sizeOf, toScreen);
check('2×2 视觉的树画 64×64', treeRects.length === 1 && treeRects[0].w === 64 && treeRects[0].h === 64);
check('树以格心对齐（左移半格）', treeRects[0].sx === 10 * 32 - 16);
check('树根对齐格心（上移 1.5 格）', treeRects[0].sy === 10 * 32 - 48);

const rotated = rotateItem(bed, 1);
const rotatedRects = pieceRects(rotated, 10, 10, 32, cellPx, sizeOf, toScreen);
check('旋转后 1×2，仍有 2 片', rotated.w === 1 && rotated.h === 2 && rotatedRects.length === 2);
check('旋转后每片仍 1 格', rotatedRects.every((r) => r.w === 32 && r.h === 32));
check('旋转后两片纵向相邻', rotatedRects[0].sy === 320 && rotatedRects[1].sy === 352);
check('旋转后每片贴图也转 90°（床头跟着转）', rotatedRects.every((r) => r.angle === 90));
const twice = pieceRects(rotateItem(bed, 2), 10, 10, 32, cellPx, sizeOf, toScreen);
check('旋转 180° 时贴图角度为 180', twice.every((r) => r.angle === 180));

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
