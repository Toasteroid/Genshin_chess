// game/tools/mapgen/riot_pool.mjs
// vol6《天国与地狱》高价值物品池（文案池 + 图片池）生成器：
//   文本唯一来源 = doc/关卡说明/天国与地狱/天国与地狱剧本.md（第 31-35 行物品清单、第 38-103 行 A~E 文案池）
//   产物 = game/data/valuables/riot_pool.json（新内容族 valuables，volume=vol6）
// 用法：node game/tools/mapgen/riot_pool.mjs [--verify]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.join(here, '..', '..', '..');
const gameDir = path.join(here, '..', '..');
const MD_PATH = path.join(repoRoot, 'doc', '关卡说明', '天国与地狱', '天国与地狱剧本.md');
const OUT = path.join(gameDir, 'data', 'valuables', 'riot_pool.json');
const VERIFY = process.argv.includes('--verify');

const TIERS = {
  A: { hp: 10, score: 13 },
  B: { hp: 7, score: 9 },
  C: { hp: 4, score: 5 },
  D: { hp: 2, score: 3 },
  E: { hp: 1, score: 2 },
};
// 文档第 31-35 行物品清单顺序 + 图片池稳定 id（弹窗图 = assets/ui/valuables/items/<slug>.png）
const POOLS = {
  A: [['钢琴', 'A_piano'], ['大提琴', 'A_cello'], ['博古架', 'A_curio_cabinet'], ['唱片机', 'A_record_player'],
    ['套娃玩具', 'A_matryoshka'], ['桦树汁', 'A_birch_juice'], ['摩拉箱', 'A_mora_crate']],
  B: [['落地钟', 'B_floor_clock'], ['丝绸挂毯', 'B_silk_tapestry'], ['玻璃酒柜', 'B_glass_cabinet'],
    ['雕花木床', 'B_carved_bed'], ['银质茶具套装', 'B_silver_tea_set'], ['水晶吊灯', 'B_crystal_chandelier']],
  C: [['书架与精装书', 'C_bookshelf'], ['梳妆台', 'C_dressing_table'], ['缝纫机', 'C_sewing_machine'],
    ['壁挂式油画', 'C_oil_painting'], ['陶瓷家具', 'C_ceramic_set'], ['黄铜留声机', 'C_brass_gramophone']],
  D: [['小圆桌', 'D_round_table'], ['家庭相框', 'D_photo_frame'], ['一箱烈酒', 'D_liquor_crate'],
    ['旧式打字机', 'D_typewriter'], ['花盆与盆景', 'D_flowerpot'], ['木制衣箱', 'D_wooden_chest']],
  E: [['粗陶水罐', 'E_earthen_jar'], ['木制凳子', 'E_wooden_stool'], ['铜制烛台', 'E_copper_candlestick'],
    ['一篮黑麦面包', 'E_rye_basket'], ['挂钟', 'E_wall_clock'], ['小抽屉', 'E_drawer']],
};

const lines = fs.readFileSync(MD_PATH, 'utf8').split(/\r?\n/);
const sections = {};
let current = null;
for (const raw of lines) {
  const line = raw.trim();
  const head = line.match(/^【([A-E])级物品池文案】$/);
  if (head) { current = head[1]; sections[current] = []; continue; }
  if (!line) continue;
  if (/^【/.test(line)) { current = null; continue; }
  if (!current) continue;
  const idx = line.indexOf('：');
  if (idx <= 0) throw new Error('物品文案缺中文冒号：' + line.slice(0, 30));
  sections[current].push({ title: line.slice(0, idx), text: line.slice(idx + 1) });
}

const items = [];
for (const tier of ['A', 'B', 'C', 'D', 'E']) {
  const pool = POOLS[tier];
  const paras = sections[tier] || [];
  if (paras.length !== pool.length) {
    throw new Error(tier + ' 级文案条数 ' + paras.length + ' != 清单 ' + pool.length);
  }
  for (let i = 0; i < pool.length; i++) {
    const [name, slug] = pool[i];
    const para = paras[i];
    items.push({
      id: tier + '_' + slug.replace(/^[A-E]_/, ''),
      tier,
      name,
      pool_title: para.title,
      text: para.text,
      image: 'res://assets/ui/valuables/items/' + slug + '.png',
    });
  }
}
// 美术 provenance（人工验收的 game_material 产物）：礼盒 A-E / 物品合集 / 技能图标；缺文件时忽略（仅测试前未生成阶段）
const provDir = path.join(here);
let giftBoxes = [];
let itemProv = {};
let skillIcons = [];
try {
  giftBoxes = JSON.parse(fs.readFileSync(path.join(provDir, 'riot_art_provenance_gifts.json'), 'utf8'));
} catch (e) { giftBoxes = []; }
try {
  const itemsProv = JSON.parse(fs.readFileSync(path.join(provDir, 'riot_art_provenance_items.json'), 'utf8'));
  for (const rec of (itemsProv.items || [])) itemProv[rec.id] = rec;
  skillIcons = itemsProv.skill_icons || [];
} catch (e) { itemProv = {}; skillIcons = []; }
for (const item of items) {
  const pr = itemProv[item.id];
  if (pr) {
    item.provenance = {
      game_material_job_id: pr.sheet_job_id,
      sheet_index: pr.sheet_index,
      source_file: pr.source_file,
      source_sha256: pr.source_sha256,
      sheet_bbox: pr.sheet_bbox,
      final_size: pr.final_size,
      final_sha256: pr.sha256,
      processing: 'green_screen_chroma_key_local + component_cluster_slice + alpha_premultiplied_lanczos_resize',
    };
  }
}
const out = {
  schema_version: 1,
  volume: 'vol6',
  id: 'riot_pool',
  tiers: TIERS,
  items,
  gift_boxes: giftBoxes,
  skill_icons: skillIcons,
  _comment: 'vol6 高价值物品池：文案唯一来源 doc/关卡说明/天国与地狱/天国与地狱剧本.md；由 tools/mapgen/riot_pool.mjs 生成，不要手改。打碎某级物品时从该级 items 随机选一条（弹窗图像 + 文案）。',
};
const text = JSON.stringify(out, null, 2) + '\n';
if (VERIFY) {
  if (!fs.existsSync(OUT) || fs.readFileSync(OUT, 'utf8') !== text) { console.error('verify 失败：与现有文件不一致'); process.exit(1); }
  console.log('[riot_pool] verify 通过'); process.exit(0);
}
fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, text, 'utf8');
const counts = {};
for (const it of items) counts[it.tier] = (counts[it.tier] || 0) + 1;
console.log('[riot_pool] 写出 ' + path.relative(gameDir, OUT) + '：' + JSON.stringify(counts));
