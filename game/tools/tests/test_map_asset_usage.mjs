// game/tools/tests/test_map_asset_usage.mjs
// 地图素材使用频率看板守卫：
//   ① 扫描器对真实仓库给出确定性的排序 / 计数 / 元数据；
//   ② 扫描器对合成地图的 RLE、家具 pieces、缺失素材与非法层给出可验证结果；
//   ③ Dashboard 多文件前端与服务器 API/SSE/缩略图路由可用。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { fileURLToPath } from 'node:url';
import { buildMapAssetUsage } from '../map_asset_usage.mjs';
import { startDashboardServer } from '../test_scheduler_server.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const toolsDir = path.join(here, '..');
const gameDir = path.join(toolsDir, '..');

let checks = 0;
let failures = 0;
function check(label, ok) {
  checks += 1;
  if (ok) console.log('  OK   ' + label);
  else { failures += 1; console.log('  [FAIL] ' + label); }
}
function section(name) { console.log(''); console.log('=== ' + name + ' ==='); }
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const PNG_1X1 = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Y9Zl1sAAAAASUVORK5CYII=', 'base64');
function writePng(file) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, PNG_1X1);
}
function writeJson(file, value) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(value, null, 2));
}
function httpGet(url) {
  return new Promise((resolve, reject) => {
    const req = http.get(url, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, body: Buffer.concat(chunks) }));
    });
    req.on('error', reject);
  });
}
function makeSyntheticProject(withMissingGrass = false) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_map_assets_'));
  writeJson(path.join(root, 'data/campaign/campaign.json'), {
    nodes: [{ id: 'demo_level', title: '演示关卡', volume: 'volx', line: 'demo', level_path: 'res://data/maps/demo_level.json', requires: [] }],
  });
  writeJson(path.join(root, 'data/content_manifest.json'), {
    volumes: { shared: { title: '公共' }, volx: { title: '演示卷' } },
  });
  writeJson(path.join(root, 'data/maps/demo_level.json'), {
    id: 'demo_level', version: 1, size: [2, 2],
    palette: { terrain: ['soil'], grass: ['res://assets/ui/plant/grass/grassa.png'] },
    layers: {
      terrain: [[[2, 0]], [[2, 0]]],
      grass: [[[1, 0], [1, -1]], [[2, -1]]],
    },
    props: [
      { item: 'furniture:demo', pieces: [{ file: 'assets/misc_baked/demo_a.png', col: 0, row: 0 }, { file: 'assets/misc_baked/demo_a.png', col: 1, row: 0 }] },
      { item: 'furniture:demo2', pieces: [{ file: 'res://assets/misc_baked/demo_b.png', col: 0, row: 0 }] },
    ],
  });
  writePng(path.join(root, 'assets/tiles/soil.png'));
  if (!withMissingGrass) writePng(path.join(root, 'assets/ui/plant/grass/grassa.png'));
  writePng(path.join(root, 'assets/misc_baked/demo_a.png'));
  writePng(path.join(root, 'assets/misc_baked/demo_b.png'));
  return root;
}

async function testRealRepo() {
  section('真实仓库：地图素材使用排序');
  const data = buildMapAssetUsage({ projectDir: gameDir, toolsDir });
  const assets = data.assets;
  check('schema_version=1 且生成时间可读', data.schema_version === 1 && !Number.isNaN(Date.parse(data.generated_at)));
  check('收录 5 个正式关卡（按战役图顺序）', data.maps.map((m) => m.id).join(',') === 'fairy_village_01,betegale_lake_01,fairy_village_trainground,fairy_village_trainground_2,winter_palace_01');
  check('关卡尺寸与战役数据一致', data.maps.every((m) => m.width > 0 && m.height > 0) && data.maps.find((m) => m.id === 'winter_palace_01').width === 150 && data.maps.find((m) => m.id === 'betegale_lake_01').height === 60);
  check('素材种类 211 / 总出现次数 57535', data.summary.asset_count === 211 && data.summary.placement_total === 57535);
  check('没有缺失素材文件或扫描告警', data.summary.missing_asset_count === 0 && data.warnings.length === 0);
  let sorted = true;
  for (let i = 1; i < assets.length; i += 1) {
    const a = assets[i - 1]; const b = assets[i];
    if (a.total < b.total) sorted = false;
    if (a.total === b.total && a.map_count < b.map_count) sorted = false;
    if (a.total === b.total && a.map_count === b.map_count && a.path.localeCompare(b.path) > 0) sorted = false;
  }
  check('按出现次数降序、覆盖关卡降序、路径升序稳定排序', sorted);
  check('rank 连续且等于排序下标', assets.every((a, i) => a.rank === i + 1));
  check('头号素材为 soil.png（15942 次，5 关，32x32）', assets[0].path === 'res://assets/tiles/soil.png' && assets[0].total === 15942 && assets[0].map_count === 5 && assets[0].size[0] === 32 && assets[0].size[1] === 32 && assets[0].primary_category === 'terrain');
  check('前 5 名 = soil / mud / marsh / woodfloor / void', assets.slice(0, 5).map((a) => a.name).join(',') === 'soil.png,mud.png,marsh.png,woodfloor.png,void.png');
  const cat = Object.fromEntries(data.summary.categories.map((c) => [c.id, c]));
  check('分类总计：terrain 43950 / grass 7568 / walls 3639 / furniture 1284 / trees 836 / debris 190 / filth 68',
    cat.terrain.placements === 43950 && cat.grass.placements === 7568 && cat.walls.placements === 3639 && cat.furniture.placements === 1284 && cat.trees.placements === 836 && cat.debris.placements === 190 && cat.filth.placements === 68);
  check('分类素材数合计 = 素材总数（本仓库素材无跨分类复用）', data.summary.categories.reduce((s, c) => s + c.assets, 0) === data.summary.asset_count);
  check('每个素材 total 等于各关卡计数之和', assets.every((a) => a.map_usage.reduce((s, m) => s + m.count, 0) === a.total && a.map_usage.reduce((s, m) => s + m.count, 0) === a.total));
  check('share 归一（合计约 1）', Math.abs(assets.reduce((s, a) => s + a.share, 0) - 1) < 1e-6);
  check('每张素材都带像素尺寸与 res:// 路径，且文件存在', assets.every((a) => a.exists && a.path.startsWith('res://assets/') && a.width > 0 && a.height > 0 && fs.existsSync(path.join(gameDir, a.path.slice(6)))));
  check('家具 pieces（misc_baked）也被计入', assets.some((a) => a.directory === 'assets/misc_baked' && a.primary_category === 'furniture' && a.total > 0));
  check('多关卡共用素材 map_count 正确（soil=5）', assets[0].map_usage.length === 5);
  check('summary 总次数 = 各关卡合计 = 各分类合计', data.summary.placement_total === data.maps.reduce((s, m) => s + m.placement_total, 0) && data.summary.placement_total === data.summary.categories.reduce((s, c) => s + c.placements, 0));
}

async function testSynthetic() {
  section('合成地图：RLE / 家具 pieces / 缺失素材 / 错误路径');
  const root = makeSyntheticProject(false);
  try {
    const data = buildMapAssetUsage({ projectDir: root, toolsDir });
    const byPath = Object.fromEntries(data.assets.map((a) => [a.path, a]));
    check('RLE 解码：terrain soil=4，grass=1', byPath['res://assets/tiles/soil.png'].total === 4 && byPath['res://assets/ui/plant/grass/grassa.png'].total === 1);
    check('家具 pieces 计次：demo_a=2，demo_b=1，并归为 furniture', byPath['res://assets/misc_baked/demo_a.png'].total === 2 && byPath['res://assets/misc_baked/demo_b.png'].total === 1 && byPath['res://assets/misc_baked/demo_a.png'].primary_category === 'furniture');
    check('排序：soil(4) > demo_a(2) > demo_b(1) > grassa(1)（并列按路径）', data.assets.map((a) => a.name).join(',') === 'soil.png,demo_a.png,demo_b.png,grassa.png');
    check('关卡标题/卷名从 manifest 读取', data.maps[0].title === '演示关卡' && data.maps[0].volume_title === '演示卷');
    check('layer_totals 记录地形与植被格数', data.maps[0].layers.find((l) => l.id === 'terrain').cells === 4 && data.maps[0].layers.find((l) => l.id === 'grass').cells === 1);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }

  const missingRoot = makeSyntheticProject(true);
  try {
    const data = buildMapAssetUsage({ projectDir: missingRoot, toolsDir });
    const grass = data.assets.find((a) => a.path === 'res://assets/ui/plant/grass/grassa.png');
    check('缺失素材不静默：exists=false、missing_asset_count=1、列入 missing_assets', grass && grass.exists === false && data.summary.missing_asset_count === 1 && data.missing_assets.includes(grass.path));
  } finally { fs.rmSync(missingRoot, { recursive: true, force: true }); }

  const badRoot = makeSyntheticProject(false);
  try {
    const mapPath = path.join(badRoot, 'data/maps/demo_level.json');
    const map = JSON.parse(fs.readFileSync(mapPath, 'utf8'));
    map.layers.terrain = [[[1, 0]], [[1, 0]]];
    writeJson(mapPath, map);
    let message = '';
    try { buildMapAssetUsage({ projectDir: badRoot, toolsDir }); } catch (error) { message = String(error && error.message ? error.message : error); }
    check('RLE 总格数不等于 width*height 时显式抛错（不静默）', /demo_level/.test(message) && /terrain/.test(message) && /格数/.test(message));
  } finally { fs.rmSync(badRoot, { recursive: true, force: true }); }
}

function testStaticFiles() {
  section('多文件前端资源与入口');
  const htmlPath = path.join(toolsDir, 'test_dashboard.html');
  const html = fs.readFileSync(htmlPath, 'utf8');
  const jsPath = path.join(toolsDir, 'map_assets_dashboard.js');
  const cssPath = path.join(toolsDir, 'map_assets_dashboard.css');
  check('独立地图素材 JS/CSS 文件存在', fs.existsSync(jsPath) && fs.existsSync(cssPath));
  const js = fs.existsSync(jsPath) ? fs.readFileSync(jsPath, 'utf8') : '';
  const css = fs.existsSync(cssPath) ? fs.readFileSync(cssPath, 'utf8') : '';
  const server = fs.readFileSync(path.join(toolsDir, 'test_scheduler_server.mjs'), 'utf8');
  check('HTML 含视图切换 tab 与地图素材面板容器', html.includes('class="view-tab') && html.includes('id="testView"') && html.includes('id="assetsView"'));
  check('HTML 引用独立 map-assets 样式与脚本', html.includes('/assets/map-assets.css') && html.includes('/assets/map-assets.js'));
  check('JS 走 /api/map-assets 与 SSE 流', js.includes('/api/map-assets') && js.includes('/api/map-assets/stream') && js.includes('/api/map-assets/image'));
  check('服务器注册独立静态资源与 API 路由', server.includes('/assets/map-assets.css') && server.includes('/assets/map-assets.js') && server.includes("pathname === '/api/map-assets'") && server.includes("pathname === '/api/map-assets/stream'"));
  check('新前端文件不含中点分隔符与竖线分隔符', !/[\u00b7]/.test(js + css) && !js.includes(' | ') && !css.includes(' | '));
}

async function testLiveServer() {
  section('服务器 API / 缩略图 / SSE 实时更新');
  let server = null;
  const root = makeSyntheticProject(false);
  try {
    const stateRef = { state: { status: 'idle', runId: null, alerts: [] } };
    server = await startDashboardServer({
      projectDir: root, toolsDir, port: 0, config: {},
      stateRef,
      onHistoryList: async () => [], onHistoryRun: async () => null, onLogs: async () => null,
    });
    const base = server.url.replace(/\/$/, '');
    const api = await httpGet(base + '/api/map-assets');
    const payload = JSON.parse(api.body.toString('utf8'));
    check('GET /api/map-assets 返回扫描结果', api.status === 200 && payload.assets.length === 4 && payload.summary.placement_total === 8);
    const img = await httpGet(base + '/api/map-assets/image?path=' + encodeURIComponent('res://assets/tiles/soil.png'));
    check('缩略图路由只服务地图素材 PNG', img.status === 200 && String(img.headers['content-type']).startsWith('image/png') && img.body.subarray(0, 4).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47])));
    const denied = await httpGet(base + '/api/map-assets/image?path=' + encodeURIComponent('res://data/campaign/campaign.json'));
    check('缩略图路由拒绝非素材路径（不读项目内任意文件）', denied.status === 404);
    const js = await httpGet(base + '/assets/map-assets.js');
    const css = await httpGet(base + '/assets/map-assets.css');
    const page = await httpGet(base + '/');
    check('静态资源与首页路由可用', js.status === 200 && css.status === 200 && page.status === 200 && page.body.toString('utf8').includes('id="assetsView"'));

    // SSE：先收到初始快照，再改地图文件，收到实时更新
    const events = [];
    let writeError = null;
    await new Promise((resolve, reject) => {
      const req = http.get(base + '/api/map-assets/stream', (res) => {
        let buf = '';
        res.setEncoding('utf8');
        res.on('data', (chunk) => {
          buf += chunk;
          let idx;
          while ((idx = buf.indexOf('\n\n')) >= 0) {
            const block = buf.slice(0, idx); buf = buf.slice(idx + 2);
            const lines = block.split('\n');
            const ev = lines.find((l) => l.startsWith('event: '));
            const dataLine = lines.find((l) => l.startsWith('data: '));
            if (ev && dataLine) events.push({ event: ev.slice(7), data: JSON.parse(dataLine.slice(6)) });
          }
          if (events.length >= 2) { req.destroy(); resolve(); }
        });
        res.on('error', () => {});
      });
      req.on('error', (err) => { if (events.length >= 2) resolve(); else reject(err); });
      setTimeout(() => { try { req.destroy(); } catch {} resolve(); }, 5000);
      setTimeout(() => {
        try {
          const mapPath = path.join(root, 'data/maps/demo_level.json');
          const map = JSON.parse(fs.readFileSync(mapPath, 'utf8'));
          map.props.push({ item: 'furniture:extra', pieces: [{ file: 'assets/misc_baked/demo_b.png', col: 0, row: 0 }] });
          writeJson(mapPath, map);
        } catch (error) { writeError = String(error && error.message ? error.message : error); }
      }, 700);
    });
    check('SSE 初始推送 map_assets 事件', events.length >= 1 && events[0].event === 'map_assets' && events[0].data.summary.placement_total === 8);
    check('修改地图文件后 SSE 推送更新（demo_b 1→2，总次数 8→9）', !writeError && events.length >= 2 && events[events.length - 1].event === 'map_assets' && events[events.length - 1].data.summary.placement_total === 9 && events[events.length - 1].data.assets.find((a) => a.name === 'demo_b.png').total === 2);
  } finally {
    if (server) { try { await server.close(); } catch {} }
    try { fs.rmSync(root, { recursive: true, force: true }); } catch {}
  }
}

try {
  await testRealRepo();
  await testSynthetic();
  testStaticFiles();
  await testLiveServer();
} catch (error) {
  failures += 1;
  console.log('  [FAIL] 测试异常：' + String(error && error.stack ? error.stack : error));
}
console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
process.exit(failures > 0 ? 1 : 0);
