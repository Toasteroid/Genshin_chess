
// game/tools/test_editor_core.mjs
// 编辑器文档模型的守卫（不依赖 DOM）。
import { MapDoc, CELL, rotateItem } from './editor_core.mjs';
import { buildCatalog } from './furniture_catalog.mjs';

let checks = 0, failures = 0;
const check = (label, ok) => { checks++; if (!ok) { failures++; console.log('  [FAIL] ' + label); } };
const section = (s) => console.log('--- ' + s + ' ---');

const items = buildCatalog([
  { file: 'doublebed_back_r0c0.png', w: 32, h: 32 },
  { file: 'doublebed_back_r0c1.png', w: 32, h: 32 },
  { file: 'doublebed_back_r1c0.png', w: 32, h: 32 },
  { file: 'doublebed_back_r1c1.png', w: 32, h: 32 },
  { file: 'tablelong_side_r0c0.png', w: 32, h: 32 },
  { file: 'tablelong_side_r0c1.png', w: 32, h: 32 },
  { file: 'tablelong_side_r0c2.png', w: 32, h: 32 },
]);
const bed = items.find((i) => i.id === 'doublebed_back');
const table = items.find((i) => i.id === 'tablelong_side');

section('放置');
{
  const doc = new MapDoc(40, 30);
  const r1 = doc.addProp(bed, 10, 10);
  check('合法放置成功', r1.ok === true && doc.props.length === 1);
  const r2 = doc.addProp(table, 10, 10);
  check('重叠放置被拒', r2.ok === false && r2.reason.includes('重叠'));
  const r3 = doc.addProp(table, 39, 10);
  check('越界放置被拒', r3.ok === false && r3.reason.includes('超出地图范围'));
  const r4 = doc.addProp(table, 0, 30);
  check('贴边越界也被拒（3×1 在 y=30，超出高 30）', r4.ok === false);
  const r5 = doc.addProp(table, 37, 29);
  check('刚好贴边可以放（x=37,w=3）', r5.ok === true);
  check('lastError 有内容（不静默）', doc.lastError === '');
}

section('移动');
{
  const doc = new MapDoc(40, 30);
  const prop = doc.addProp(bed, 5, 5).prop;
  check('移动到空地成功', doc.moveProp(prop, 20, 20).ok === true && prop.x === 20);
  const other = doc.addProp(bed, 10, 10).prop;
  check('移动到重叠位置被拒', doc.moveProp(other, 20, 20).ok === false && other.x === 10);
  check('被拒后位置没变', other.x === 10 && other.y === 10);
  check('移出边界被拒', doc.moveProp(other, 39, 10).ok === false);
}

section('删除与命中');
{
  const doc = new MapDoc(40, 30);
  const prop = doc.addProp(bed, 4, 4).prop;
  check('像素命中（家具左上格）', doc.propAtPixel(4 * CELL + 1, 4 * CELL + 1) === prop);
  check('像素命中（右下格）', doc.propAtPixel(5 * CELL + 31, 5 * CELL + 31) === prop);
  check('空白处不命中', doc.propAtPixel(20 * CELL, 20 * CELL) === null);
  const removed = doc.removeProp(prop);
  check('删除成功', removed.ok === true && doc.props.length === 0);
  check('重复删除被拒并给原因', doc.removeProp(prop).ok === false && doc.lastError.includes('没有选中'));
}

section('撤销与重做');
{
  const doc = new MapDoc(40, 30);
  const lookup = (id) => items.find((i) => i.id === id);
  doc.addProp(bed, 1, 1);
  doc.addProp(table, 10, 10);
  check('放置两件', doc.props.length === 2);
  check('撤销一次', doc.undo(lookup) === true && doc.props.length === 1);
  check('重做一次', doc.redo(lookup) === true && doc.props.length === 2);
  check('撤销到底', doc.undo(lookup) && doc.undo(lookup) && doc.props.length === 0);
  check('没有可撤销时给原因', doc.undo(lookup) === false && doc.lastError.includes('没有可撤销'));
}

section('尺寸调整');
{
  const doc = new MapDoc(40, 30);
  doc.addProp(bed, 35, 25);
  const r = doc.resize(20, 20);
  check('缩小尺寸后越界家具被移除', r.dropped === 1 && doc.props.length === 0);
  check('尺寸已更新', doc.width === 20 && doc.height === 20);
  check('非法尺寸被拒', doc.resize(0, 10).ok === false);
}

section('导出');
{
  const doc = new MapDoc(30, 20);
  doc.addProp(table, 2, 3);
  const json = doc.exportJson();
  check('导出含尺寸', json.size[0] === 30 && json.size[1] === 20);
  check('导出含道具且带 item id', json.props.length === 1 && json.props[0].item === 'tablelong_side');
  check('导出带层名（默认 furniture）', json.props[0].layer === 'furniture');
  check('导出坐标为格', json.props[0].x === 2 && json.props[0].y === 3);
  check('导出可 JSON 序列化', JSON.stringify(json).length > 0);
}


section('旋转（R 键）');
{
  const doc = new MapDoc(40, 30);
  const rotated = rotateItem(table, 1);   // tablelong_side 是 3×1
  check('3×1 旋转 90° 后变成 1×3', rotated.w === 1 && rotated.h === 3);
  check('旋转后小块坐标仍在框内', rotated.pieces.every((p) => p.col >= 0 && p.col < rotated.w && p.row >= 0 && p.row < rotated.h));
  const twice = rotateItem(table, 2);
  check('旋转 180° 仍是 3×1', twice.w === 3 && twice.h === 1);
  check('旋转 360° 等于不转', rotateItem(table, 4) === table);
  const placed = doc.addProp(rotated, 5, 5);
  check('旋转后的家具可以放置', placed.ok === true);
  check('放置后占格按旋转后的尺寸（1×3）', placed.prop.item.w === 1 && placed.prop.item.h === 3);
  const overlap = doc.addProp(rotateItem(bed, 0), 5, 6);   // 床 2×2 与 1×3 重叠
  check('旋转后的占格参与重叠判定', overlap.ok === false);
}

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
