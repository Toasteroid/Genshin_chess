
// game/tools/test_furniture_catalog.mjs
// 多格家具还原的守卫：分组、行列偏移、完整性、方向分离、重叠判定。
import { parsePieceName, buildCatalog, validateCatalog, cellsOf, overlaps, pixelRect, CELL } from '../mapgen/furniture_catalog.mjs';

let checks = 0, failures = 0;
const check = (label, ok) => { checks++; if (!ok) { failures++; console.log('  [FAIL] ' + label); } };
const section = (s) => console.log('--- ' + s + ' ---');

section('文件名解析');
{
  const a = parsePieceName('bed_front_r1c0');
  check('多格：base/朝向/行列', a.base === 'bed' && a.orientation === 'front' && a.row === 1 && a.col === 0 && a.positional === true);
  const b = parsePieceName('armchair_back');
  check('单格带朝向：orientation=back、可定位', b.base === 'armchair' && b.orientation === 'back' && b.positional === false);
  const c = parsePieceName('chesstable');
  check('单格无朝向', c.base === 'chesstable' && c.orientation === '' && c.positional === false);
  const d = parsePieceName('doublebed_side_r1c1');
  check('两格宽两格高', d.base === 'doublebed' && d.row === 1 && d.col === 1);
  const e = parsePieceName('tablebutcher_side_r0c2');
  check('三格：列号解析正确', e.col === 2);
}

section('分组成整件家具');
{
  const files = [
    { file: 'bed_back_r0c0.png', w: 32, h: 32 },
    { file: 'bed_back_r1c0.png', w: 32, h: 32 },
    { file: 'doublebed_back_r0c0.png', w: 32, h: 32 },
    { file: 'doublebed_back_r0c1.png', w: 32, h: 32 },
    { file: 'doublebed_back_r1c0.png', w: 32, h: 32 },
    { file: 'doublebed_back_r1c1.png', w: 32, h: 32 },
    { file: 'chesstable.png', w: 32, h: 32 },
  ];
  const items = buildCatalog(files);
  check('分组成 3 件', items.length === 3);
  const bed = items.find((i) => i.id === 'bed_back');
  check('bed_back 还原成 1×2', bed && bed.w === 1 && bed.h === 2);
  check('bed_back 的两块行列正确', bed.pieces[0].row === 0 && bed.pieces[1].row === 1 && bed.pieces[0].col === 0);
  const dbl = items.find((i) => i.id === 'doublebed_back');
  check('doublebed_back 还原成 2×2', dbl && dbl.w === 2 && dbl.h === 2);
  check('doublebed_back 四块齐全且顺序稳定', dbl.pieces.length === 4 &&
    dbl.pieces[0].row === 0 && dbl.pieces[0].col === 0 &&
    dbl.pieces[3].row === 1 && dbl.pieces[3].col === 1);
  check('单格家具仍然是 1×1', items.find((i) => i.id === 'chesstable').w === 1);
  check('校验无问题', validateCatalog(items).length === 0);
}

section('方向必须分开成不同家具');
{
  const items = buildCatalog([
    { file: 'shelf_back_r0c0.png', w: 32, h: 32 },
    { file: 'shelf_back_r0c1.png', w: 32, h: 32 },
    { file: 'shelf_side_r0c0.png', w: 32, h: 32 },
    { file: 'shelf_side_r1c0.png', w: 32, h: 32 },
  ]);
  check('back 与 side 是两件', items.length === 2);
  check('shelf_back 是 2×1', items.find((i) => i.id === 'shelf_back').w === 2);
  check('shelf_side 是 1×2', items.find((i) => i.id === 'shelf_side').h === 2);
}

section('缺格 / 重复格 / 尺寸异常 都要报出来');
{
  const gap = buildCatalog([
    { file: 'tablelong_back_r0c0.png', w: 32, h: 32 },
    { file: 'tablelong_back_r0c2.png', w: 32, h: 32 },
  ]);
  check('缺格被标记 incomplete', gap[0].complete === false);
  check('缺格出现在 issues 里', validateCatalog(gap).some((s) => s.includes('有空格')));
  const dup = buildCatalog([
    { file: 'a_back_r0c0.png', w: 32, h: 32 },
    { file: 'a_back_r0c0.png', w: 32, h: 32 },
  ]);
  check('同一格重复被报出来', validateCatalog(dup).some((s) => s.includes('同一格有两块')));
  const odd = buildCatalog([{ file: 'weird.png', w: 40, h: 32 }]);
  check('非 32 整数倍尺寸被报出来', validateCatalog(odd).some((s) => s.includes('不是 32 的整数倍')));
}

section('落点换算');
{
  const items = buildCatalog([
    { file: 'doublebed_front_r0c0.png', w: 32, h: 32 },
    { file: 'doublebed_front_r0c1.png', w: 32, h: 32 },
    { file: 'doublebed_front_r1c0.png', w: 32, h: 32 },
    { file: 'doublebed_front_r1c1.png', w: 32, h: 32 },
  ]);
  const item = items[0];
  const cells = cellsOf(item, 10, 20);
  check('2×2 占 4 格', cells.length === 4);
  check('格子坐标正确', JSON.stringify(cells.sort()) === JSON.stringify([[10, 20], [10, 21], [11, 20], [11, 21]]));
  const rect = pixelRect(item, 10, 20);
  check('像素包围盒 = 格×32', rect.x === 320 && rect.y === 640 && rect.w === 64 && rect.h === 64);
  const other = items[0];
  check('同位置重叠', overlaps(item, 10, 20, other, 10, 20));
  check('错开一格不重叠', !overlaps(item, 10, 20, other, 12, 20));
  check('CELL 常量为 32', CELL === 32);
}

section('整图家具（一片占多格）');
{
  // 用户 2026-11-28 加的 target.png 是一张 256×256 的整图（8×8 格），
  // 以前完检只按「一片=一格」算，会误判成「有空格」。
  const whole = buildCatalog([{ file: 'target.png', w: 256, h: 256 }]);
  check('整图家具尺寸 = 8×8 格', whole.length === 1 && whole[0].w === 8 && whole[0].h === 8);
  check('整图家具不算缺格（complete）', whole[0].complete === true);
  check('整图家具校验无问题（' + JSON.stringify(validateCatalog(whole)) + '）',
    validateCatalog(whole).length === 0);
  const cells = cellsOf(whole[0], 2, 3);
  check('整图家具占满 64 格（' + cells.length + '）', cells.length === 64);
  check('格坐标从原点铺开（含 2,3 与 9,10）',
    cells.some((c) => c[0] === 2 && c[1] === 3) && cells.some((c) => c[0] === 9 && c[1] === 10));
  const overlap = overlaps(whole[0], 0, 0, whole[0], 7, 7);
  check('整图家具与错开 1 格的同类会重叠（重叠判定按整块算）', overlap === true);
}

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
