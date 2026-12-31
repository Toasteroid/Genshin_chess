// game/tools/sync/sync_editor_assets.mjs
// 把「地图素材索引 + 家具清单」合并成编辑器用的分类清单：每类一个页签。
// 唯一构造实现 = buildEditorAssets()：CLI 写盘与守卫（tools/tests/test_generated_data_fresh.mjs 重算比对）
// 共用这一份（2026-12-31，REGRESSIONS 四十三：产物过期必须由守卫抓，不能再靠人记得重跑）。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { isMain } from './is_main.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const indexPath = path.join(gameDir, 'data', 'mapgen', 'asset_index.json');
const furniturePath = path.join(gameDir, 'data', 'mapgen', 'furniture_catalog.json');
const outPath = path.join(gameDir, 'data', 'mapgen', 'editor_assets.json');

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
  { id: 'door', label: '门', hint: '门与门牌图标（0 AP 开关；关闭时全身掩体、不可通行）', layer: 'walls' },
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
  // 占格以索引物化的 cells_w/cells_h 为准（256 HD 墙/门/地表仍 1×1，不能按像素/32 算成 8×8）
  const w = Math.max(1, Math.round(Number(entry.cells_w ?? (entry.size[0] / 32))));
  const h = Math.max(1, Math.round(Number(entry.cells_h ?? (entry.size[1] / 32))));
  return {
    id: entry.path,
    label: base,
    dir: parent,
    layer,
    kind: entry.kind,
    // 门的唯一真相 = 声明表的 door 字段（AssetIndexBuilder 已物化进索引）。
    // 旧代码用 kind==='OPEN' 当门的代理 —— 声明改成 IMPASSABLE_COVER 后就失效了（REGRESSIONS 四十三）。
    door: !!entry.door,
    w,
    h,
    pieces: [{ file, col: 0, row: 0 }],
  };
}

function buildFenceItems() {
  const fenceDir = path.join(gameDir, 'assets', 'ui', 'fence');
  const items = [];
  if (!fs.existsSync(fenceDir)) return items;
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
  return items;
}

function buildFilthItems() {
  // 污渍：assets/filth 下 64×64 的贴花，逻辑 1 格、视觉 2×2
  const filthDir = path.join(gameDir, 'assets', 'filth');
  const items = [];
  if (!fs.existsSync(filthDir)) return items;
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
  return items;
}

function buildFurnitureItems(furniture) {
  const furniturePiece = (piece) => ({
    file: String(piece.file || '').startsWith('assets/') ? piece.file : ('assets/ui/furniture/' + piece.file),
    col: piece.col,
    row: piece.row,
  });
  return furniture.items.map((item) => ({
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
}

/** 纯构造：读当前 asset_index.json + furniture_catalog.json + 素材目录，返回编辑器清单对象。 */
export function buildEditorAssets() {
  const index = JSON.parse(fs.readFileSync(indexPath, 'utf8'));
  const furniture = JSON.parse(fs.readFileSync(furniturePath, 'utf8'));
  const tabs = [];
  const doorTabDef = TABS.find((tab) => tab.id === 'door');
  for (const tab of TABS) {
    if (tab.id === 'door') continue;   // 由「墙」拆分时一起加
    if (tab.id === 'filth') {
      tabs.push({ ...tab, items: buildFilthItems() });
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
      tabs.push({ ...tab, items: buildFenceItems() });
      continue;
    }
    if (tab.id === 'wall') {
      // 墙 / 门 的拆分判据 = 声明表的 door 字段（不是 kind —— kind 是格子语义，门关着时是 IMPASSABLE_COVER）
      tabs.push({ ...tab, items: items.filter((item) => !item.door && item.w === 1 && item.h === 1) });
      if (doorTabDef) {
        tabs.push({ ...doorTabDef, items: items.filter((item) => item.door && item.w === 1 && item.h === 1) });
      }
      continue;
    }
    tabs.push({ ...tab, items });
  }
  tabs.push({
    id: 'furniture', label: '家具', hint: '已按行列还原成整件，多格一次落位', layer: 'furniture',
    items: buildFurnitureItems(furniture),
  });
  return {
    _comment: '编辑器素材清单（由 tools/sync/sync_editor_assets.mjs 生成，勿手改）。每个页签一个类别。',
    version: 1,
    cell_px: 32,
    kind_labels: KIND_LABEL,
    tabs,
  };
}

/** 写盘文本（守卫按同一序列化比对）。 */
export function serializeEditorAssets() {
  return JSON.stringify(buildEditorAssets(), null, 2);
}

export function writeEditorAssets() {
  const payload = buildEditorAssets();
  fs.writeFileSync(outPath, JSON.stringify(payload, null, 2), 'utf8');
  return payload;
}

if (isMain(import.meta.url)) {
  const payload = writeEditorAssets();
  console.log('编辑器分类清单：' + payload.tabs.length + ' 个页签');
  for (const tab of payload.tabs) {
    console.log('  ' + tab.label.padEnd(3, ' ') + ' (' + tab.id + ')：' + tab.items.length + ' 件');
  }
}
