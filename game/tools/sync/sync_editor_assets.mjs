
// game/tools/sync_editor_assets.mjs
// 把「地图素材索引 + 家具清单」合并成编辑器用的分类清单：每类一个页签。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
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
  { id: 'fence', label: '栅栏', hint: '4×4 组合图拆切；半身掩体、可通行', layer: 'walls' },
  { id: 'door', label: '门', hint: '门与门牌图标（装饰，不挡路）', layer: 'walls' },
  { id: 'filth', label: '污渍', hint: '血迹、油迹、碎石堆，贴在地表上的叠加层', layer: 'filth' },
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
const doorTabDef = TABS.find((tab) => tab.id === 'door');
for (const tab of TABS) {
  if (tab.id === 'door') continue;   // 由「墙」拆分时一起加
  if (tab.id === 'filth') {
    // 污渍：assets/filth 下 64×64 的贴花，逻辑 1 格、视觉 2×2
    const filthDir = path.join(gameDir, 'assets', 'filth');
    const items = [];
    if (fs.existsSync(filthDir)) {
      for (const sub of fs.readdirSync(filthDir, { withFileTypes: true })) {
        if (!sub.isDirectory()) continue;
        for (const name of fs.readdirSync(path.join(filthDir, sub.name))) {
          if (!name.endsWith('.png')) continue;
          items.push({
            id: 'assets/filth/' + sub.name + '/' + name,
            label: name.replace(/\.png$/i, ''),
            dir: 'filth/' + sub.name,
            layer: 'filth',
            kind: 'OPEN',
            w: 1,
            h: 1,
            visual: [2, 2],
            pieces: [{ file: 'assets/filth/' + sub.name + '/' + name, col: 0, row: 0 }],
          });
        }
      }
    }
    tabs.push({ ...tab, items });
    continue;
  }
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
  if (tab.id === 'fence') {
    const fenceDir = path.join(gameDir, 'assets', 'ui', 'fence');
    const items = [];
    if (fs.existsSync(fenceDir)) {
      for (const series of fs.readdirSync(fenceDir, { withFileTypes: true })) {
        if (!series.isDirectory()) continue;
        for (const name of fs.readdirSync(path.join(fenceDir, series.name))) {
          if (!name.endsWith('.png')) continue;
          items.push({
            id: 'fence:' + series.name + '/' + name.replace(/\.png$/i, ''),
            label: name.replace(/\.png$/i, ''),
            dir: series.name,
            layer: 'walls',
            fence: true,
            kind: 'PASSABLE_COVER',
            w: 1, h: 1,
            pieces: [{ file: 'assets/ui/fence/' + series.name + '/' + name, col: 0, row: 0 }],
          });
        }
      }
    }
    tabs.push({ ...tab, items });
    continue;
  }
  if (tab.id === 'wall') {
    // 墙页签里 kind 为 OPEN 的 6 张是门与门牌图标 → 拆到「门」页签
    // 墙 = 非 OPEN 的 32×32 块；门 = 烘焙出来的 32×32 门图标（原始 64/128 大图不进编辑器）
    tabs.push({ ...tab, items: items.filter((item) => item.kind !== 'OPEN' && item.w === 1 && item.h === 1) });
    if (doorTabDef) {
      tabs.push({ ...doorTabDef, items: items.filter((item) => item.kind === 'OPEN' && item.w === 1 && item.h === 1) });
    }
    continue;
  }
  tabs.push({ ...tab, items });
}

// 家具：直接用还原后的整件（多格拼好）
const furniturePiece = (piece) => ({
  file: String(piece.file || '').startsWith('assets/') ? piece.file : ('assets/ui/furniture/' + piece.file),
  col: piece.col,
  row: piece.row,
});
const furnitureItems = furniture.items.map((item) => ({
  id: 'furniture:' + item.id,
  label: item.label || item.id.replace(/_/g, ' '),
  dir: 'furniture',
  layer: 'furniture',
  kind: item.kind || 'PASSABLE_COVER',
  tintable: !!item.tintable,
  w: item.w,
  h: item.h,
  complete: item.complete,
  pieces: item.pieces.map(furniturePiece),
  variants: Array.isArray(item.variants) ? item.variants.map((v) => ({
    w: v.w, h: v.h, pieces: v.pieces.map(furniturePiece),
  })) : undefined,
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
