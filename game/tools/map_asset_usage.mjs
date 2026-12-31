// game/tools/map_asset_usage.mjs
// 地图素材使用频率扫描器（测试调度台「地图素材」看板的唯一数据源）。
// 统计口径：正式关卡（campaign.json 中的 nodes）里实际铺到地图上的素材出现次数。
//   - terrain / grass / trees / debris / walls / filth：按图层 RLE 的 count 累加；
//   - furniture：按 props[].pieces[] 的每一片贴图累加；
//   - 调色板里声明了但地图上没铺的素材不计入排行。
// 错误策略：结构错误（战役图/地图 JSON/RLE/调色板/家具 pieces）显式抛 MapAssetUsageError；
// 素材文件缺失不吞掉，进入 missing_assets 与 summary.missing_asset_count。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

export class MapAssetUsageError extends Error {
  constructor(message) {
    super(message);
    this.name = 'MapAssetUsageError';
  }
}

const LAYER_ORDER = ['terrain', 'grass', 'trees', 'debris', 'walls', 'filth'];
const CATEGORY_ORDER = ['terrain', 'grass', 'trees', 'debris', 'walls', 'filth', 'furniture'];
const BASE_CELL_PX = 32;

function readJsonFile(filePath, label) {
  if (!fs.existsSync(filePath)) throw new MapAssetUsageError(label + ' 不存在：' + filePath);
  let parsed;
  try {
    parsed = JSON.parse(fs.readFileSync(filePath, 'utf8'));
  } catch (error) {
    throw new MapAssetUsageError(label + ' JSON 解析失败：' + filePath + '（' + String(error && error.message ? error.message : error) + '）');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new MapAssetUsageError(label + ' 顶层必须是对象：' + filePath);
  }
  return parsed;
}

function normalizeAssetPath(raw, layer, mapId, paletteIndex) {
  const value = String(raw || '').trim();
  if (!value) throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' palette[' + paletteIndex + '] 为空');
  const slashed = value.replace(/\\/g, '/');
  if (/^[a-zA-Z]+:\/\//.test(slashed)) return slashed;
  if (slashed.startsWith('assets/')) return 'res://' + slashed;
  if (layer === 'terrain') return 'res://assets/tiles/' + (slashed.endsWith('.png') ? slashed : slashed + '.png');
  return 'res://' + slashed.replace(/^\/+/, '');
}

function normalizePiecePath(raw, mapId, item) {
  const value = String(raw || '').trim();
  if (!value) throw new MapAssetUsageError('地图 ' + mapId + ' 的家具 ' + item + ' 有 piece 缺少 file');
  const slashed = value.replace(/\\/g, '/');
  if (/^[a-zA-Z]+:\/\//.test(slashed)) return slashed;
  return 'res://' + slashed.replace(/^\/+/, '');
}

function readPngSize(absPath) {
  const fd = fs.openSync(absPath, 'r');
  try {
    const header = Buffer.alloc(24);
    const read = fs.readSync(fd, header, 0, 24, 0);
    const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    if (read < 24 || !header.subarray(0, 8).equals(signature)) return null;
    return [header.readUInt32BE(16), header.readUInt32BE(20)];
  } finally {
    fs.closeSync(fd);
  }
}

function decodeLayer(map, mapId, layer) {
  const rows = map.layers[layer];
  if (!Array.isArray(rows)) throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层不是数组');
  const palette = map.palette && Array.isArray(map.palette[layer]) ? map.palette[layer] : null;
  if (!palette || palette.length === 0) throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层缺少 palette');
  const totalCells = mapWidth(map, mapId) * mapHeight(map, mapId);
  const counts = new Map();
  let index = 0;
  for (let rowIndex = 0; rowIndex < rows.length; rowIndex += 1) {
    const row = rows[rowIndex];
    if (!Array.isArray(row)) throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层第 ' + rowIndex + ' 行不是数组');
    for (let pairIndex = 0; pairIndex < row.length; pairIndex += 1) {
      const pair = row[pairIndex];
      if (!Array.isArray(pair) || pair.length !== 2) {
        throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层第 ' + rowIndex + ' 行 RLE 项不是 [count, value]');
      }
      const count = Number(pair[0]);
      const value = Number(pair[1]);
      if (!Number.isInteger(count) || count < 0) throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层 RLE count 非法：' + String(pair[0]));
      if (!Number.isInteger(value) || value < -1 || value >= palette.length) {
        throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层引用了越界 palette 下标：' + String(pair[1]));
      }
      if (count > 0) {
        index += count;
        if (index > totalCells) {
          throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层格数溢出：' + index + ' > ' + totalCells);
        }
        if (value >= 0) counts.set(value, (counts.get(value) || 0) + count);
      }
    }
  }
  if (index !== totalCells) {
    throw new MapAssetUsageError('地图 ' + mapId + ' 的 ' + layer + ' 层格数不符：RLE 解码 ' + index + ' 格，期望 ' + totalCells + ' 格（width*height）');
  }
  let placements = 0;
  const assetCounts = new Map();
  for (const [value, count] of counts.entries()) {
    const assetPath = normalizeAssetPath(palette[value], layer, mapId, value);
    assetCounts.set(assetPath, (assetCounts.get(assetPath) || 0) + count);
    placements += count;
  }
  return { placements, assetCounts };
}

function mapWidth(map, mapId) {
  const size = Array.isArray(map.size) ? map.size : map.grid_size;
  if (!Array.isArray(size) || size.length !== 2 || !Number.isFinite(Number(size[0])) || Number(size[0]) <= 0) {
    throw new MapAssetUsageError('地图 ' + mapId + ' 缺少合法 size');
  }
  return Number(size[0]);
}
function mapHeight(map, mapId) {
  const size = Array.isArray(map.size) ? map.size : map.grid_size;
  if (!Array.isArray(size) || size.length !== 2 || !Number.isFinite(Number(size[1])) || Number(size[1]) <= 0) {
    throw new MapAssetUsageError('地图 ' + mapId + ' 缺少合法 size');
  }
  return Number(size[1]);
}

export function buildMapAssetUsage(options = {}) {
  const toolsDir = options.toolsDir || path.dirname(fileURLToPath(import.meta.url));
  const projectDir = options.projectDir || path.join(toolsDir, '..');
  const warnings = [];
  const campaignPath = path.join(projectDir, 'data', 'campaign', 'campaign.json');
  const campaign = readJsonFile(campaignPath, '战役图');
  if (!Array.isArray(campaign.nodes) || campaign.nodes.length === 0) {
    throw new MapAssetUsageError('战役图没有 nodes：' + campaignPath);
  }
  const manifestPath = path.join(projectDir, 'data', 'content_manifest.json');
  let manifest = null;
  if (fs.existsSync(manifestPath)) {
    try { manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8')); } catch { manifest = null; }
  }
  const volumeTitles = manifest && manifest.volumes && typeof manifest.volumes === 'object' ? manifest.volumes : {};
  const maps = [];
  const assetUsage = new Map();

  function addUsage(assetPath, mapId, category, count, itemLabel) {
    if (count <= 0) return;
    let entry = assetUsage.get(assetPath);
    if (!entry) {
      entry = { path: assetPath, total: 0, mapCounts: new Map(), categoryCounts: new Map(), sources: [] };
      assetUsage.set(assetPath, entry);
    }
    entry.total += count;
    entry.mapCounts.set(mapId, (entry.mapCounts.get(mapId) || 0) + count);
    entry.categoryCounts.set(category, (entry.categoryCounts.get(category) || 0) + count);
    if (itemLabel) entry.sources.push(itemLabel);
  }

  const seenMaps = new Set();
  for (const node of campaign.nodes) {
    if (!node || typeof node !== 'object') throw new MapAssetUsageError('战役图 node 不是对象');
    const levelPath = String(node.level_path || '');
    if (!levelPath) throw new MapAssetUsageError('战役图节点 ' + String(node.id || '?') + ' 缺少 level_path');
    const rel = levelPath.startsWith('res://') ? levelPath.slice('res://'.length) : levelPath;
    const absMap = path.join(projectDir, rel);
    const map = readJsonFile(absMap, '地图 ' + String(node.id || rel));
    const mapId = String(node.id || map.id || path.basename(rel, '.json'));
    if (seenMaps.has(mapId)) throw new MapAssetUsageError('战役图存在重复关卡 id：' + mapId);
    seenMaps.add(mapId);
    if (map.id && String(map.id) !== mapId) {
      warnings.push('关卡 ' + mapId + ' 的 map.id=' + String(map.id) + ' 与 campaign 节点 id 不一致');
    }
    const width = mapWidth(map, mapId);
    const height = mapHeight(map, mapId);
    const volume = String(node.volume || map.volume || 'shared');
    const volumeTitle = String((volumeTitles[volume] && volumeTitles[volume].title) || volume);
    const hasAnyLayer = map.layers && typeof map.layers === 'object' && Object.keys(map.layers).length > 0;
    if (!hasAnyLayer) warnings.push('关卡 ' + mapId + ' 没有 layers，按 0 次素材计入');
    if (!hasAnyLayer && (!map.palette || Object.keys(map.palette).length === 0)) {
      // 无地图图层的关卡（纯遭遇/测试）允许存在，但不静默：已在 warnings 标记
    }
    const layerSummaries = [];
    let mapPlacements = 0;
    const presentLayers = LAYER_ORDER.filter((layer) => map.layers && Object.prototype.hasOwnProperty.call(map.layers, layer));
    for (const layer of presentLayers) {
      const decoded = decodeLayer(map, mapId, layer);
      layerSummaries.push({ id: layer, cells: decoded.placements });
      mapPlacements += decoded.placements;
      for (const [assetPath, count] of decoded.assetCounts.entries()) addUsage(assetPath, mapId, layer, count);
    }
    const props = map.props === undefined ? [] : map.props;
    if (!Array.isArray(props)) throw new MapAssetUsageError('地图 ' + mapId + ' 的 props 不是数组');
    for (const prop of props) {
      if (!prop || typeof prop !== 'object') throw new MapAssetUsageError('地图 ' + mapId + ' 的 props 条目不是对象');
      const item = String(prop.item || 'prop');
      const pieces = prop.pieces;
      if (!Array.isArray(pieces)) throw new MapAssetUsageError('地图 ' + mapId + ' 的家具 ' + item + ' 缺少 pieces 数组');
      for (const piece of pieces) {
        if (!piece || typeof piece !== 'object') throw new MapAssetUsageError('地图 ' + mapId + ' 的家具 ' + item + ' 有非法 piece');
        const piecePath = normalizePiecePath(piece.file, mapId, item);
        addUsage(piecePath, mapId, 'furniture', 1, item);
        mapPlacements += 1;
      }
    }
    maps.push({
      id: mapId, title: String(node.title || map.title || mapId), volume, volume_title: volumeTitle,
      line: String(node.line || ''), path: levelPath, width, height,
      layers: layerSummaries, prop_count: props.length, placement_total: mapPlacements,
    });
  }

  const missingAssets = [];
  const assets = [];
  for (const entry of assetUsage.values()) {
    const rel = entry.path.startsWith('res://') ? entry.path.slice('res://'.length) : entry.path;
    const abs = path.join(projectDir, rel);
    const exists = fs.existsSync(abs) && fs.statSync(abs).isFile();
    let size = null;
    let bytes = 0;
    if (exists) {
      bytes = fs.statSync(abs).size;
      size = readPngSize(abs);
      if (!size) warnings.push('素材不是合法 PNG：' + entry.path);
    } else {
      missingAssets.push(entry.path);
    }
    const categories = [...entry.categoryCounts.entries()]
      .map(([id, count]) => ({ id, count }))
      .sort((a, b) => (CATEGORY_ORDER.indexOf(a.id) - CATEGORY_ORDER.indexOf(b.id)) || (b.count - a.count));
    const primaryCategory = categories.slice().sort((a, b) => (b.count - a.count) || (CATEGORY_ORDER.indexOf(a.id) - CATEGORY_ORDER.indexOf(b.id)))[0].id;
    const mapUsage = maps.filter((m) => entry.mapCounts.has(m.id)).map((m) => ({ id: m.id, count: entry.mapCounts.get(m.id) }));
    const total = entry.total;
    assets.push({
      path: entry.path, name: path.posix.basename(rel), directory: path.posix.dirname(rel),
      exists, width: size ? size[0] : null, height: size ? size[1] : null, size,
      bytes, total, map_count: mapUsage.length,
      primary_category: primaryCategory, categories, map_usage: mapUsage,
      source_items: [...new Set(entry.sources)].sort(),
    });
  }
  assets.sort((a, b) => (b.total - a.total) || (b.map_count - a.map_count) || a.path.localeCompare(b.path));
  const placementTotal = assets.reduce((sum, a) => sum + a.total, 0);
  for (let i = 0; i < assets.length; i += 1) {
    assets[i].rank = i + 1;
    assets[i].share = placementTotal > 0 ? assets[i].total / placementTotal : 0;
    assets[i].map_usage = assets[i].map_usage.map((m) => ({ id: m.id, count: m.count, share: assets[i].total > 0 ? m.count / assets[i].total : 0 }));
  }
  missingAssets.sort();
  const categories = CATEGORY_ORDER.map((id) => {
    let assetCount = 0;
    let placements = 0;
    for (const a of assets) {
      const c = a.categories.find((x) => x.id === id);
      if (c) { assetCount += 1; placements += c.count; }
    }
    return { id, assets: assetCount, placements };
  }).filter((c) => c.placements > 0);
  const summary = {
    map_count: maps.length,
    asset_count: assets.length,
    placement_total: placementTotal,
    missing_asset_count: missingAssets.length,
    base_cell_px: BASE_CELL_PX,
    categories,
    top_asset: assets.length ? { path: assets[0].path, name: assets[0].name, total: assets[0].total, share: assets[0].share } : null,
  };
  return {
    schema_version: 1,
    generated_at: new Date().toISOString(),
    project: { maps_root: 'res://data/maps', campaign: 'res://data/campaign/campaign.json' },
    summary, maps, assets, missing_assets: missingAssets, warnings,
  };
}

export function formatUsageSummary(data) {
  const lines = [];
  lines.push('地图素材使用排行：' + data.summary.asset_count + ' 种素材 / ' + data.summary.placement_total + ' 次出现 / ' + data.summary.map_count + ' 个正式关卡');
  if (data.summary.missing_asset_count > 0) lines.push('警告：缺失素材 ' + data.summary.missing_asset_count + ' 个');
  for (const a of data.assets.slice(0, 20)) {
    const size = a.size ? a.size[0] + 'x' + a.size[1] : '缺失';
    lines.push('  #' + String(a.rank).padStart(3, ' ') + '  ' + String(a.total).padStart(6, ' ') + ' 次  ' + size.padEnd(8, ' ') + '  ' + a.path + '  [' + a.primary_category + ']');
  }
  return lines.join('\n');
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  try {
    const data = buildMapAssetUsage({ projectDir: path.join(path.dirname(fileURLToPath(import.meta.url)), '..') });
    if (process.argv.includes('--json')) process.stdout.write(JSON.stringify(data, null, 2) + '\n');
    else process.stdout.write(formatUsageSummary(data) + '\n');
    if (data.summary.missing_asset_count > 0) process.exitCode = 2;
  } catch (error) {
    console.error('[map_asset_usage] ' + String(error && error.stack ? error.stack : error));
    process.exit(1);
  }
}
