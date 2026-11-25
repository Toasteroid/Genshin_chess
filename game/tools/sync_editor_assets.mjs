
// game/tools/sync_editor_assets.mjs
// 把「地图素材索引 + 家具清单」合并成编辑器用的分类清单：每类一个页签。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..');
const indexPath = path.join(gameDir, 'data', 'mapgen', 'asset_index.json');
const furniturePath = path.join(gameDir, 'data', 'mapgen', 'furniture_catalog.json');
const outPath = path.join(gameDir, 'data', 'mapgen', 'editor_assets.json');

const index = JSON.parse(fs.readFileSync(indexPath, 'utf8'));
const furniture = JSON.parse(fs.readFileSync(furniturePath, 'utf8'));

// 声明表里的 kind → 中文徽标
const KIND_LABEL = {
  OPEN: '空地',
  PASSABLE_COVER: '半掩体',
  IMPASSABLE_COVER: '全掩体',
  BLOCKER: '障碍',
  DEEP_WATER: '深水',
};

const TABS = [
  { id: 'ground', label: '地面', hint: '地基层，全部可通行', layer: 'terrain' },
  { id: 'grass', label: '植被', hint: '32×32 草丛、花、作物，全部可通行', layer: 'grass' },
  { id: 'tree', label: '树', hint: '64×64，逻辑只占 1 格，全身掩体', layer: 'trees' },
  { id: 'debris', label: '碎石', hint: '32×32 散落石块，可通行', layer: 'debris' },
  { id: 'wall', label: '墙', hint: '墙与掩体，不可通行或半掩体', layer: 'walls' },
];

function resToRel(resPath) {
  return resPath.replace(/^res:\/\//, '');
}

function singleItemFromIndex(entry, layer) {
  const file = resToRel(entry.path);
  const parts = file.split('/');
  const base = parts[parts.length - 1].replace(/\.png$/i, '');
  const parent = parts[parts.length - 2] || '';
  const w = Math.max(1, Math.round(entry.size[0] / 32));
  const h = Math.max(1, Math.round(entry.size[1] / 32));
  return {
    id: entry.path,
    label: base,
    dir: parent,
    layer,
    kind: entry.kind,
    w,
    h,
    pieces: [{ file, col: 0, row: 0 }],
  };
}

const tabs = [];
for (const tab of TABS) {
  const entries = index.assets.filter((a) => a.layer_hint === tab.id);
  const items = entries.map((entry) => {
    const item = singleItemFromIndex(entry, tab.layer);
    if (tab.id === 'tree') {
      // Q-1（用户 2026-11-24）：树**逻辑只占 1 格**，树根对齐格心；64×64 只是视觉溢出
      item.visual = [item.w, item.h];
      item.w = 1;
      item.h = 1;
    }
    return item;
  });
  tabs.push({ ...tab, items });
}

// 家具：直接用还原后的整件（多格拼好）
const furnitureItems = furniture.items.map((item) => ({
  id: 'furniture:' + item.id,
  label: item.id.replace(/_/g, ' '),
  dir: 'furniture',
  layer: 'furniture',
  kind: 'PASSABLE_COVER',
  w: item.w,
  h: item.h,
  complete: item.complete,
  pieces: item.pieces.map((piece) => ({
    file: 'assets/ui/furniture/' + piece.file,
    col: piece.col,
    row: piece.row,
  })),
}));
tabs.push({ id: 'furniture', label: '家具', hint: '已按行列还原成整件，多格一次落位', layer: 'furniture', items: furnitureItems });

const payload = {
  _comment: '编辑器素材清单（由 tools/sync_editor_assets.mjs 生成，勿手改）。每个页签一个类别。',
  version: 1,
  cell_px: 32,
  kind_labels: KIND_LABEL,
  tabs,
};
fs.writeFileSync(outPath, JSON.stringify(payload, null, 2), 'utf8');
console.log('编辑器分类清单：' + tabs.length + ' 个页签');
for (const tab of tabs) {
  console.log('  ' + tab.label.padEnd(3, ' ') + ' (' + tab.id + ')：' + tab.items.length + ' 件');
}
