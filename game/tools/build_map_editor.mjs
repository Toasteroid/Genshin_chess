
// game/tools/build_map_editor.mjs
// 把 editor_core.mjs 与 furniture_catalog.json 打进 tools/map_editor.html。
// 为什么不用 <script type="module">：编辑器要能直接双击用 file:// 打开，
// 浏览器对 file:// 下的 ES module 有 CORS 限制；打进单文件最稳。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const gameDir = path.join(here, '..');
const templatePath = path.join(here, 'map_editor_template.html');
const corePath = path.join(here, 'editor_core.mjs');
const catalogPath = path.join(gameDir, 'data', 'mapgen', 'furniture_catalog.json');
const outPath = path.join(here, 'map_editor.html');

const template = fs.readFileSync(templatePath, 'utf8');
const catalog = fs.readFileSync(catalogPath, 'utf8').trim();

// 去掉 export 关键字，包进 IIFE 暴露成全局 EditorCore
let core = fs.readFileSync(corePath, 'utf8');
core = core.replace(/^export\s+/gm, '');
core = core
  .split('\n')
  .filter((line) => !line.trim().startsWith('//'))
  .join('\n');
core = 'var EditorCore = (function () {\n' + core + '\nreturn { MapDoc: MapDoc, CELL: CELL, MAX_UNDO: MAX_UNDO };\n})();';

if (!template.includes('/*BUNDLE_CORE*/') || !template.includes('/*BUNDLE_CATALOG*/')) {
  console.error('模板缺少 BUNDLE 占位符');
  process.exit(1);
}
let html = template.replace('/*BUNDLE_CATALOG*/', catalog);
html = html.replace('/*BUNDLE_CORE*/', core);
fs.writeFileSync(outPath, html, 'utf8');

console.log('已生成 ' + outPath);
console.log('体积 ' + (Buffer.byteLength(html) / 1024).toFixed(1) + 'KB，家具 ' + JSON.parse(catalog).items.length + ' 件');
