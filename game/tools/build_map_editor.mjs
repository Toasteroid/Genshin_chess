// game/tools/build_map_editor.mjs
// 把 editor_core.mjs 与家具/素材/名册/关卡预置打进 tools/map_editor.html。
// 为什么不用 <script type="module">：编辑器要能直接双击用 file:// 打开，
// 浏览器对 file:// 下的 ES module 有 CORS 限制；打进单文件最稳。
// 唯一构造实现 = buildEditorHtml()：CLI 写盘与守卫（tools/tests/test_generated_data_fresh.mjs 重算比对）共用。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { isMain } from './sync/is_main.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const srcDir = path.join(here, 'editor_src');
const gameDir = path.join(here, '..');
const templatePath = path.join(srcDir, 'editor_template.html');
const corePath = path.join(srcDir, 'editor_core.mjs');
const assetsPath = path.join(gameDir, 'data', 'mapgen', 'editor_assets.json');
const outPath = path.join(here, 'map_editor.html');

/** 纯构造：按当前 editor_src/* + data/mapgen/* + data/maps/* 生成单文件编辑器 HTML 文本。 */
export function buildEditorHtml() {
  const template = fs.readFileSync(templatePath, 'utf8');
  const assetsJson = fs.readFileSync(assetsPath, 'utf8').trim();
  const colorsPath = path.join(gameDir, 'data', 'mapgen', 'tile_colors.json');
  const colorsJson = JSON.stringify(JSON.parse(fs.readFileSync(colorsPath, 'utf8')).colors);
  const mapgenPath = path.join(here, 'mapgen', 'mapgen.mjs');
  const rosterPath = path.join(gameDir, 'data', 'mapgen', 'unit_roster.json');
  const rosterJson = fs.readFileSync(rosterPath, 'utf8').trim();
  // 地图预置：把 data/maps/*.json 烘进编辑器，双击打开也能直接载入底图（file:// 下 fetch 不可靠）
  const mapsDir = path.join(gameDir, 'data', 'maps');
  const mapPresets = [];
  if (fs.existsSync(mapsDir)) {
    for (const name of fs.readdirSync(mapsDir).sort()) {
      if (!name.endsWith('.json')) continue;
      if (name.startsWith('_')) continue;   // _ 开头 = 生成器草稿，不作为关卡预置
      const raw = fs.readFileSync(path.join(mapsDir, name), 'utf8');
      mapPresets.push({ id: name.replace(/\.json$/, ''), path: 'res://data/maps/' + name, json: JSON.parse(raw) });
    }
  }
  const mapPresetsJson = JSON.stringify(mapPresets);
  // 关卡预置不再单独烘：单文件关卡就是 data/maps/*.json（地图 + 单位 + 波次），
  // 编辑器载入地图预置时会连 units/waves 一起读进来（importMapJson 已支持）。

  // 去掉 export 关键字，包进 IIFE 暴露成全局 EditorCore
  let core = fs.readFileSync(corePath, 'utf8');
  core = core.replace(/^export\s+/gm, '');
  core = core
    .split('\n')
    .filter((line) => !line.trim().startsWith('//'))
    .join('\n');
  core = 'var EditorCore = (function () {\n' + core + '\nreturn { MapDoc: MapDoc, CELL: CELL, MAX_UNDO: MAX_UNDO, rotateItem: rotateItem };\n})();';

  if (!template.includes('/*BUNDLE_CORE*/') || !template.includes('/*BUNDLE_ASSETS*/') || !template.includes('/*BUNDLE_MAPGEN*/')) {
    throw new Error('模板缺少 BUNDLE 占位符');
  }
  // 生成算法：去 export 后包 IIFE（file:// 下不能用 ES module）
  let mapgen = fs.readFileSync(mapgenPath, 'utf8');
  mapgen = mapgen
    .split('\n')
    .filter((line) => !line.trim().startsWith('//'))
    .join('\n')
    .replace(/^export\s+/gm, '');
  mapgen = 'var MapGen = (function () {\n' + mapgen + '\nreturn {'
    + 'paintToLabel: paintToLabel, paintedLakeMask: paintedLakeMask, generateMap: generateMap,'
    + 'exportMap: exportMap, BIOME_TILES: BIOME_TILES, DEFAULTS: DEFAULTS, createRng: createRng,'
    + 'makeGrid: makeGrid, rleEncode: rleEncode, rleDecode: rleDecode, idx: idx };\n})();';

  // 纯几何模块：去 export 后包 IIFE（file:// 下不能用 ES module）
  let render = fs.readFileSync(path.join(srcDir, 'editor_render.mjs'), 'utf8');
  render = render
    .split('\n')
    .filter((line) => !line.trim().startsWith('//'))
    .join('\n')
    .replace(/^export\s+/gm, '');
  render = 'var EditorRender = (function () {\n' + render + '\nreturn { pieceRects: pieceRects };\n})();';

  // 门朝向规则：生成器与编辑器共用的唯一实现（Node 与浏览器都跑同一份）
  let doorOrient = fs.readFileSync(path.join(here, 'mapgen', 'door_orient.mjs'), 'utf8');
  doorOrient = doorOrient
    .split('\n')
    .filter((line) => !line.trim().startsWith('//'))
    .join('\n')
    .replace(/^export\s+/gm, '');
  doorOrient = 'var DoorOrient = (function () {\n' + doorOrient
    + '\nreturn { doorOrientation: doorOrientation, DOOR_HORIZONTAL: DOOR_HORIZONTAL, DOOR_VERTICAL: DOOR_VERTICAL };\n})();';

  const appParts = ['app_state.js', 'app_tools.js', 'app_toolbar.js', 'app_roster.js', 'app_waves.js', 'app_tint.js', 'app_io.js', 'app_main.js']
    .map((name) => fs.readFileSync(path.join(srcDir, name), 'utf8'))
    .join('\n');
  const styles = fs.readFileSync(path.join(srcDir, 'styles.css'), 'utf8');
  const shell = fs.readFileSync(path.join(srcDir, 'shell.html'), 'utf8');

  let html = template.replace('/*BUNDLE_STYLES*/', styles);
  html = html.replace('<!--BUNDLE_SHELL-->', shell);
  html = html.replace('/*BUNDLE_APP*/', appParts);
  html = html.replace('/*BUNDLE_ASSETS*/', assetsJson);
  html = html.replace('/*BUNDLE_ROSTER*/', rosterJson);
  html = html.replace('/*BUNDLE_MAPS*/', mapPresetsJson);
  html = html.replace('/*BUNDLE_LEVELS*/', '[]');
  html = html.replace('/*BUNDLE_COLORS*/', colorsJson);
  html = html.replace('/*BUNDLE_MAPGEN*/', mapgen);
  html = html.replace('/*BUNDLE_RENDER*/', render);
  html = html.replace('/*BUNDLE_DOORORIENT*/', doorOrient);
  html = html.replace('/*BUNDLE_CORE*/', core);
  return html;
}

export function writeEditorHtml() {
  const html = buildEditorHtml();
  fs.writeFileSync(outPath, html, 'utf8');
  return html;
}

if (isMain(import.meta.url)) {
  const html = writeEditorHtml();
  console.log('已生成 ' + outPath);
  const parsed = JSON.parse(fs.readFileSync(assetsPath, 'utf8'));
  const totalItems = parsed.tabs.reduce((sum, tab) => sum + tab.items.length, 0);
  console.log('体积 ' + (Buffer.byteLength(html) / 1024).toFixed(1) + 'KB，' + parsed.tabs.length + ' 个分类，共 ' + totalItems + ' 件素材');
}
