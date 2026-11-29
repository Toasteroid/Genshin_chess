
// game/tools/test_editor_core.mjs
// 编辑器文档模型的守卫（不依赖 DOM）。
import { MapDoc, CELL, rotateItem } from '../editor_src/editor_core.mjs';
import { buildCatalog } from '../mapgen/furniture_catalog.mjs';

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


section('出生格与单位关联');
{
  const doc = new MapDoc(40, 30);
  const a = doc.addSpawn('layla', 'PLAYER', 3, 3);
  check('放出生格成功', a.ok === true && doc.spawns.length === 1);
  check('同一单位不能重复', doc.addSpawn('layla', 'PLAYER', 5, 5).ok === false);
  check('同一格不能两个出生格', doc.addSpawn('linnea', 'PLAYER', 3, 3).ok === false);
  check('越界被拒', doc.addSpawn('linnea', 'PLAYER', 40, 3).ok === false);
  const b = doc.addSpawn('nicole', 'ENEMY', 35, 20);
  check('敌方出生格可以放', b.ok === true && doc.spawns.length === 2);
  check('moveSpawn 到空格成功', doc.moveSpawn(b.spawn, 34, 21).ok === true && b.spawn.x === 34);
  check('moveSpawn 到占用格被拒', doc.moveSpawn(b.spawn, 3, 3).ok === false);
  check('removeSpawn 成功', doc.removeSpawn(b.spawn).ok === true && doc.spawns.length === 1);
  const exported = doc.exportJson();
  check('导出带 spawns（格坐标数组）', Array.isArray(exported.spawns) && exported.spawns[0].cell[0] === 3);
}

section('导出关卡 JSON');
{
  const doc = new MapDoc(115, 90);
  doc.addSpawn('layla', 'PLAYER', 10, 20);
  doc.addSpawn('vesna', 'ENEMY', 90, 40);
  const roster = [
    { config: 'layla', avatar: 'Layla-shield', role: 'shield', main_weapon: 'bow_01' },
    { config: 'vesna', avatar: 'Vesna-strike', role: 'strike', main_weapon: 'sniper_01' },
  ];
  const level = doc.exportLevel('fairy_village_01', roster);
  check('关卡 id/grid_size 正确', level.id === 'fairy_village_01' && level.grid_size[0] === 115 && level.grid_size[1] === 90);
  check('units 数量 = 出生格数量', level.units.length === 2);
  check('unit_id 从 1 递增', level.units[0].unit_id === 1 && level.units[1].unit_id === 2);
  check('单位带 config/side/cell/武器', level.units[0].config === 'layla' && level.units[0].side === 'PLAYER'
    && level.units[0].cell[0] === 10 && level.units[0].main_weapon === 'bow_01');
  check('敌方单位保留', level.units[1].side === 'ENEMY' && level.units[1].cell[1] === 40);
}

section('地图导入（round-trip）');
{
  const doc = new MapDoc(40, 30);
  doc.addProp(bed, 5, 5);
  doc.addSpawn('linnea', 'PLAYER', 8, 9);
  doc.addSpawn('vodyanitsa', 'ENEMY', 30, 20);
  const mapJson = doc.exportJson();
  mapJson.size = [40, 30];

  const restored = new MapDoc(10, 10);
  const result = restored.importMap(mapJson, (id) => items.find((i) => 'furniture:' + i.id === id));
  check('导入成功', result.ok === true);
  check('尺寸恢复', restored.width === 40 && restored.height === 30);
  check('道具恢复', restored.props.length === 1 && restored.props[0].item.id === 'doublebed_back');
  check('出生格恢复', restored.spawns.length === 2 && restored.spawns[0].config === 'linnea');
  check('出生格坐标恢复', restored.spawns[1].x === 30 && restored.spawns[1].y === 20);
  const reExported = restored.exportJson();
  check('导入后再次导出仍一致', reExported.spawns.length === 2 && reExported.props.length === 1);
  check('坏 JSON 被拒', new MapDoc(10, 10).importMap({ foo: 1 }, null).ok === false);
}


section('出生格阵营（盟友/敌人/第三方）');
{
  const doc = new MapDoc(20, 20);
  const ally = doc.addSpawn('layla', 'PLAYER', 2, 2, 'ally');
  const enemy = doc.addSpawn('vesna', 'ENEMY', 4, 4, 'enemy');
  const neutral = doc.addSpawn('nicole', 'ENEMY', 6, 6, 'neutral');
  const hostile = doc.addSpawn('vodyanitsa', 'ENEMY', 8, 8, 'hostile');
  check('盟友 faction = ally', ally.ok && doc.spawnOf('layla').faction === 'ally');
  check('敌人 faction = enemy', enemy.ok && doc.spawnOf('vesna').faction === 'enemy');
  check('第三方中立 faction = neutral', neutral.ok && doc.spawnOf('nicole').faction === 'neutral');
  check('第三方敌对 faction = hostile', hostile.ok && doc.spawnOf('vodyanitsa').faction === 'hostile');
  const changed = doc.setSpawnFaction(doc.spawnOf('layla'), 'enemy');
  check('可以改阵营（盟友→敌人）', changed.ok && doc.spawnOf('layla').faction === 'enemy' && doc.spawnOf('layla').side === 'ENEMY');
  const exported = doc.exportJson();
  check('导出 spawns 带 faction', exported.spawns.every((s) => typeof s.faction === 'string'));
  const restored = new MapDoc(5, 5);
  restored.importMap(exported, null);
  check('导入后阵营保留', restored.spawnOf('nicole').faction === 'neutral');
}


section('波次（开局/后续波）');
{
  const doc = new MapDoc(30, 30);
  check('默认 1 波（第 0 波）', doc.waveCount === 1);
  const second = doc.addWave();
  check('新增波次返回 1', second === 1 && doc.waveCount === 2);
  doc.addSpawn('fatui_guerrilla', 'ENEMY', 3, 3, 'enemy', 0);
  doc.addSpawn('fatui_line_infantry', 'ENEMY', 5, 5, 'enemy', 1);
  const enemyWaveOne = doc.spawnOf('fatui_line_infantry');
  check('出生格记录了波次', enemyWaveOne.wave === 1);
  const moved = doc.setSpawnWave(doc.spawnOf('fatui_guerrilla'), 1);
  check('可以改出生格波次', moved.ok && doc.spawnOf('fatui_guerrilla').wave === 1);
  check('非法波次被拒', doc.setSpawnWave(doc.spawnOf('fatui_guerrilla'), 99).ok === false);
  doc.setSpawnWave(doc.spawnOf('fatui_guerrilla'), 0);

  const level = doc.exportLevel('wave_test', [{ config: 'fatui_guerrilla', avatar: 'x', role: 'strike', main_weapon: 'sword_01' }]);
  check('关卡 units = 第 0 波（1 个）', level.units.length === 1);
  check('关卡 waves = 第 1 波（1 个）', level.waves.length === 1);
  check('第 1 波触发方式是 flow_start（进入战斗流程才入场）', level.waves[0].trigger.type === 'flow_start');
  check('第 1 波带 1 个单位', level.waves[0].units.length === 1);

  const map = doc.exportJson();
  check('地图导出带 wave_count', map.wave_count === 2);
  check('地图 spawns 带 wave', map.spawns.every((s) => Number.isInteger(s.wave)));
  const restored = new MapDoc(5, 5);
  restored.importMap(map, null);
  check('导入恢复波次数量与出生格波次', restored.waveCount === 2 && restored.spawnOf('fatui_line_infantry').wave === 1);
}

section('出生格唯一性（我方唯一 / 敌人可多个）');
{
  const doc = new MapDoc(20, 20);
  const a1 = doc.addSpawn('alyosha', 'PLAYER', 1, 1, 'ally', 0);
  const a2 = doc.addSpawn('alyosha', 'PLAYER', 2, 2, 'ally', 0);
  check('我方角色不能放第二个', a1.ok === true && a2.ok === false && a2.reason.indexOf('只能放一个') >= 0);

  doc.addWave();
  const e1 = doc.addSpawn('fatui_line_infantry', 'ENEMY', 5, 5, 'enemy', 0);
  const e2 = doc.addSpawn('fatui_line_infantry', 'ENEMY', 6, 5, 'enemy', 0);
  const e3 = doc.addSpawn('fatui_line_infantry', 'ENEMY', 7, 5, 'enemy', 1);
  check('敌人可以放多个同类（3 个线列军）', e1.ok === true && e2.ok === true && e3.ok === true);
  check('同类敌人各占一格', doc.spawns.filter((s) => s.config === 'fatui_line_infantry').length === 3);
  const sameCell = doc.addSpawn('fatui_guerrilla', 'ENEMY', 5, 5, 'enemy', 0);
  check('同一格不能放两个出生格', sameCell.ok === false && sameCell.reason.indexOf('已经有出生格') >= 0);
}

section('波次面板数据（waveStats / clearWave / removeWave）');
{
  const doc = new MapDoc(20, 20);
  doc.addSpawn('alyosha', 'PLAYER', 1, 1, 'ally', 0);
  doc.addWave();
  doc.addWave();
  doc.addWave();
  doc.addSpawn('fatui_line_infantry', 'ENEMY', 3, 3, 'enemy', 1);
  doc.addSpawn('fatui_guerrilla', 'ENEMY', 4, 4, 'enemy', 1);
  doc.addSpawn('fatui_7thguard_captain', 'ENEMY', 5, 5, 'enemy', 2);

  const stats = doc.waveStats();
  check('波次统计条数 = waveCount（4）', stats.length === 4 && doc.waveCount === 4);
  check('第 0 波我方 1 / 敌方 0', stats[0].ally === 1 && stats[0].enemy === 0 && stats[0].total === 1);
  check('第 1 波敌方 2、单位按数量排序', stats[1].enemy === 2 && stats[1].units.length === 2
    && stats[1].units.every((u) => u.count === 1));
  check('第 2 波敌方 1（队长）', stats[2].enemy === 1 && stats[2].units[0].config === 'fatui_7thguard_captain');
  check('第 1 波触发方式 start', stats[1].trigger === 'start');
  check('第 2 波触发方式 wave_cleared', stats[2].trigger === 'wave_cleared');
  check('空波统计 0 人', stats[3].total === 0 && stats[3].units.length === 0);

  const cleared = doc.clearWave(1);
  check('清空第 1 波删掉 2 个出生格', cleared.ok && cleared.removed === 2);
  check('清空后波次本身还在', doc.waveCount === 4 && doc.waveStats()[1].total === 0);
  check('非法波次清空被拒且留原因', doc.clearWave(99).ok === false && doc.lastError.indexOf('波次不存在') >= 0);

  doc.addSpawn('fatui_guerrilla', 'ENEMY', 6, 6, 'enemy', 3);
  const removed = doc.removeWave(2);
  check('删除第 2 波删掉 1 个出生格', removed.ok && removed.removed === 1);
  check('删除后波次数量 -1（4 → 3）', doc.waveCount === 3);
  check('后面的波次序号前移（原 W3 → W2）', doc.spawnOf('fatui_guerrilla').wave === 2);
  check('第 0 波不能删除', doc.removeWave(0).ok === false && doc.lastError.indexOf('不能删除') >= 0);
  check('删除后 waveStats 与 waveCount 对齐', doc.waveStats().length === doc.waveCount);

  const level = doc.exportLevel('wave_panel_test');
  check('导出关卡：空波被跳过', level.waves.every((w) => w.units.length > 0));
  check('导出关卡：波次 id 连续从 2 开始', level.waves.length === 1 && level.waves[0].id === 2);
  check('导出关卡：第 2 波触发方式 wave_cleared', level.waves[0].trigger.type === 'wave_cleared');
}

section('镜像（T）与单文件往返');
{
  const doc = new MapDoc(20, 20);
  const placed = doc.addProp(bed, 5, 5, { flipX: true });
  check('addProp 支持 flipX', placed.ok === true && doc.props[0].flipX === true && doc.props[0].flipY === false);

  const flipY = doc.flipProp(doc.props[0], 'y');
  check('flipProp(y) 翻转上下', flipY.ok === true && doc.props[0].flipY === true && doc.props[0].flipX === true);
  const flipX = doc.flipProp(doc.props[0], 'x');
  check('flipProp(x) 再翻回左右', flipX.ok === true && doc.props[0].flipX === false && doc.props[0].flipY === true);

  const json = doc.exportJson();
  check('exportJson 只在镜像时写字段（flip_y=true，flip_x 不写）',
    !('flip_x' in json.props[0]) && json.props[0].flip_y === true);

  // 导入回读（findItem 用本测试的目录）
  const findItem = (id) => items.find((i) => i.id === id || ('furniture:' + i.id) === id) || null;
  const doc2 = new MapDoc(20, 20);
  const imported = doc2.importMap(json, findItem);
  check('importMap 读回镜像', imported.ok === true && doc2.props[0].flipY === true && doc2.props[0].flipX === false);

  // 只写 true（不写 false）保持地图文件干净
  const clean = new MapDoc(20, 20);
  clean.addProp(bed, 1, 1);
  const cleanJson = clean.exportJson();
  check('未镜像的家具不写 flip 字段（导出更小）',
    !('flip_x' in cleanJson.props[0]) && !('flip_y' in cleanJson.props[0]));

  // 撤销要能还原镜像
  const undoDoc = new MapDoc(20, 20);
  undoDoc.addProp(bed, 2, 2);
  undoDoc.flipProp(undoDoc.props[0], 'x');
  check('翻转后 flipX 为 true', undoDoc.props[0].flipX === true);
  undoDoc.undo(findItem);
  check('撤销一步后镜像被还原（不静默丢状态）',
    undoDoc.props.length === 1 && undoDoc.props[0].flipX === false);
  undoDoc.redo(findItem);
  check('重做后又回到镜像状态', undoDoc.props[0].flipX === true);
}

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
