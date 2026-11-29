
// game/tools/sync_furniture_catalog.mjs
// 扫描 game/assets/ui/furniture/*.png，读每张图的像素尺寸（直接解析 PNG 头，无需依赖），
// 用 furniture_catalog.mjs 分组，输出 data/mapgen/furniture_catalog.json。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildCatalog, validateCatalog } from '../mapgen/furniture_catalog.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..', '..');
const dir = path.join(gameDir, 'assets', 'ui', 'furniture');
const outPath = path.join(gameDir, 'data', 'mapgen', 'furniture_catalog.json');

/** 读 PNG 的 IHDR 宽高（PNG 前 24 字节：8 字节签名 + 4 长度 + 4 'IHDR' + 4 宽 + 4 高）。 */
function pngSize(filePath) {
  const fd = fs.openSync(filePath, 'r');
  const buf = Buffer.alloc(24);
  fs.readSync(fd, buf, 0, 24, 0);
  fs.closeSync(fd);
  if (buf.readUInt32BE(12) !== 0x49484452) throw new Error('不是 PNG：' + filePath);
  return { w: buf.readUInt32BE(16), h: buf.readUInt32BE(20) };
}

const files = [];
for (const name of fs.readdirSync(dir).sort()) {
  if (!name.endsWith('.png')) continue;
  const size = pngSize(path.join(dir, name));
  files.push({ file: name, w: size.w, h: size.h });
}

const items = buildCatalog(files);

// 整图家具（assets/misc_baked/*_r0.png 等）由 bake_new_furniture.py 产出，记在 new_furniture_catalog.json。
// 以前这一步是手工合并的，sync 一跑就把 31 件整图家具冲掉；现在并进来，保证 sync 可重复执行。
const extraPath = path.join(gameDir, 'data', 'mapgen', 'new_furniture_catalog.json');
const extraItems = [];
if (fs.existsSync(extraPath)) {
  const extra = JSON.parse(fs.readFileSync(extraPath, 'utf8'));
  for (const item of extra.items || []) {
    // 整图家具的 piece 没写像素尺寸：按实际 PNG 补上，validateCatalog / cellsOf 才算得出占格
    const fill = (pieces) => {
      for (const piece of pieces || []) {
        if (piece.w > 0 && piece.h > 0) continue;
        const abs = path.join(gameDir, String(piece.file));
        if (fs.existsSync(abs)) {
          const size = pngSize(abs);
          piece.w = size.w;
          piece.h = size.h;
        }
      }
    };
    fill(item.pieces);
    for (const variant of item.variants || []) fill(variant.pieces);
    extraItems.push(item);
  }
}
const knownIds = new Set(items.map((item) => item.id));
const merged = [...items, ...extraItems.filter((item) => !knownIds.has(item.id))];
merged.sort((a, b) => (a.base || a.id).localeCompare(b.base || b.id) || String(a.orientation || '').localeCompare(String(b.orientation || '')));
const issues = validateCatalog(merged);
const multi = merged.filter((item) => item.w > 1 || item.h > 1);
const catalog = {
  _comment: '家具清单（由 tools/sync_furniture_catalog.mjs 生成，勿手改）。小块按 r行/c列 还原成整件。',
  version: 1,
  cell_px: 32,
  asset_dir: 'res://assets/ui/furniture/',
  counts: { files: files.length, items: merged.length, multi_cell: multi.length },
  items: merged,
};
fs.mkdirSync(path.dirname(outPath), { recursive: true });
fs.writeFileSync(outPath, JSON.stringify(catalog, null, 2), 'utf8');

console.log('家具清单：' + items.length + ' 件（其中多格 ' + multi.length + ' 件），' + files.length + ' 张小图');
console.log('多格家具：' + multi.map((i) => i.id + ' ' + i.w + '×' + i.h).join(', '));
if (issues.length) {
  console.log('校验问题 ' + issues.length + ' 条：');
  for (const issue of issues) console.log('  - ' + issue);
  process.exitCode = 1;
} else {
  console.log('校验通过（无空格、无重复格、尺寸都是 32 的整数倍）');
}
