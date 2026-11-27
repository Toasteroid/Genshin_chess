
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
const issues = validateCatalog(items);
const multi = items.filter((item) => item.w > 1 || item.h > 1);
const catalog = {
  _comment: '家具清单（由 tools/sync_furniture_catalog.mjs 生成，勿手改）。小块按 r行/c列 还原成整件。',
  version: 1,
  cell_px: 32,
  asset_dir: 'res://assets/ui/furniture/',
  counts: { files: files.length, items: items.length, multi_cell: multi.length },
  items,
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
