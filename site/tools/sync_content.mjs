// sync_content.mjs — bridge game data into site data (single source of truth)
// Reads only from game/data; writes site/src/data/generated/*.json
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const SITE = path.resolve(here, '..');
const ROOT = path.resolve(SITE, '..');
const GAME = path.join(ROOT, 'game');
const OUT = path.join(SITE, 'src/data/generated');
fs.mkdirSync(OUT, { recursive: true });

const readJson = (p) => JSON.parse(fs.readFileSync(p, 'utf8'));
const clean = (s) => String(s ?? '').replace(/\u00b7/g, ' ').replace(/\|/g, '/');

function listJson(dir) {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir).filter((f) => f.endsWith('.json') && !f.startsWith('_')).sort();
}
function countFiles(dir, filter, recursive = false) {
  let n = 0;
  if (!fs.existsSync(dir)) return 0;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) { if (recursive) n += countFiles(full, filter, recursive); }
    else if (filter(entry.name)) n += 1;
  }
  return n;
}

const CHAPTER_DIR = path.join(SITE, 'src/content/chapters');
const CN_NUM = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];
const CLEAR_KIND = {
  annihilation: { zh: '歼灭型', en: 'ANNIHILATION' },
  rescue: { zh: '营救型', en: 'RESCUE' },
  defense: { zh: '防御型', en: 'DEFENSE' },
  survival: { zh: '生存型', en: 'SURVIVAL' },
  riot: { zh: '作乱', en: 'RIOT' },
};
function readChapterConfigs() {
  const configs = {};
  if (!fs.existsSync(CHAPTER_DIR)) return configs;
  for (const f of fs.readdirSync(CHAPTER_DIR).filter((n) => n.endsWith('.json')).sort()) {
    const cfg = readJson(path.join(CHAPTER_DIR, f));
    const levelId = cfg.levelId || f.replace('.json', '');
    if (configs[levelId]) throw new Error('[sync] duplicate chapter config for ' + levelId);
    configs[levelId] = cfg;
  }
  return configs;
}
function slugify(value) {
  return String(value || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
}

const campaign = readJson(path.join(GAME, 'data/campaign/campaign.json'));
const manifest = readJson(path.join(GAME, 'data/content_manifest.json'));
// Every campaign node is published automatically; per-chapter copy/art lives in site/src/content/chapters/<level_id>.json.
// Missing config falls back to safe defaults so a new chapter never needs a site code change.
const chapterConfigs = readChapterConfigs();
const nodes = campaign.nodes || [];
const lines = Object.fromEntries((campaign.lines || []).map((l) => [l.id, l]));

// ---------- skills ----------
const skillsRaw = {};
for (const f of listJson(path.join(GAME, 'data/skills'))) {
  const s = readJson(path.join(GAME, 'data/skills', f));
  if (!s || !s.id) continue;
  skillsRaw[s.id] = {
    id: s.id,
    name: clean(s.name),
    kind: s.kind || 'active',
    ap: s.ap ?? null,
    cd: s.cd ?? null,
    end_turn: !!s.end_turn,
    description: clean(s.description || s.long_description || ''),
    quote: clean(s.quote || ''),
    volume: s.volume || '',
  };
}

// ---------- reactions ----------
const reactionsRaw = {};
for (const f of listJson(path.join(GAME, 'data/reactions'))) {
  const r = readJson(path.join(GAME, 'data/reactions', f));
  if (!r || !r.id) continue;
  reactionsRaw[r.id] = {
    id: r.id,
    label: clean(r.label || r.id),
    description: clean(r.description || ''),
    passive: !!r.passive,
  };
}

// ---------- units ----------
const unitsDir = path.join(GAME, 'data/units');
const units = [];
const playableSet = new Set();
const mapsDir = path.join(GAME, 'data/maps');
const mapCache = {};
for (const f of listJson(mapsDir)) {
  const m = readJson(path.join(mapsDir, f));
  if (m && m.level_id) mapCache[m.level_id] = m;
}

const usedSlugs = new Set();
const chapterMetaByLevel = {};
nodes.forEach((node, i) => {
  const level = mapCache[node.id] || {};
  const cfg = chapterConfigs[node.id] || {};
  const clearType = (level.clear && level.clear.type) || 'annihilation';
  const fallbackKind = CLEAR_KIND[clearType] || { zh: clearType, en: String(clearType).toUpperCase() };
  let slug = slugify(cfg.slug || node.id);
  if (!slug) slug = 'chapter-' + (i + 1);
  if (usedSlugs.has(slug)) {
    console.warn('[sync] duplicate chapter slug ' + slug + ' (level ' + node.id + '); suffixing with index');
    slug = slug + '-' + (i + 1);
  }
  usedSlugs.add(slug);
  chapterMetaByLevel[node.id] = {
    cfg,
    slug,
    clearType,
    kindZh: clean(cfg.kindZh || fallbackKind.zh),
    kindEn: clean(cfg.kindEn || fallbackKind.en),
  };
});
for (const id of Object.keys(chapterConfigs)) {
  if (!mapCache[id]) console.warn('[sync] chapter config ' + id + '.json has no matching map under game/data/maps; using defaults');
  if (!nodes.some((n) => n.id === id)) console.warn('[sync] chapter config ' + id + '.json is not present in campaign.json; ignored');
}
for (const node of nodes) {
  for (const u of node.unit_ids || []) playableSet.add(u);
}
for (const level of Object.values(mapCache)) {
  for (const u of level.required_units || []) playableSet.add(u);
}

function unitsInLevel(level) {
  const ids = new Set();
  for (const u of level.units || []) if (u.config) ids.add(u.config);
  for (const w of level.waves || []) for (const u of w.units || []) if (u.config) ids.add(u.config);
  for (const u of level.script?.idle_units || []) if (u && u.config) ids.add(u.config);
  return [...ids];
}

const unitChapterMap = {};
for (const level of Object.values(mapCache)) {
  const meta = chapterMetaByLevel[level.level_id];
  if (!meta) continue;
  for (const id of new Set([...(level.required_units || []), ...unitsInLevel(level)])) {
    (unitChapterMap[id] ||= []).push(meta.slug);
  }
}

for (const f of listJson(unitsDir)) {
  const u = readJson(path.join(unitsDir, f));
  if (!u || !u.id) continue;
  const codex = u.codex && typeof u.codex === 'object' ? u.codex : null;
  const skills = (u.skills || []).map((sid) => skillsRaw[sid]).filter(Boolean);
  const reactions = (u.reactions || []).map((rid) => reactionsRaw[rid]).filter(Boolean);
  const level1 = u.level1 && typeof u.level1 === 'object' ? u.level1 : {};
  const isPlayable = playableSet.has(u.id);
  units.push({
    id: u.id,
    name: clean(u.name || u.id),
    displayName: clean(codex?.display_name || u.name || u.id),
    nameEn: clean(u.name_en || ''),
    role: u.role || '',
    element: u.element || '',
    rank: u.rank || 'Normal',
    volume: u.volume || 'shared',
    tab: codex?.tab || '',
    order: codex?.order ?? 9999,
    avatarKey: u.avatar || '',
    avatar: codex ? 'assets/avatars/' + u.id + '.webp' : '',
    level1,
    skills,
    reactions,
    playable: isPlayable,
    group: isPlayable ? 'playable' : 'enemies',
    spoiler: u.volume === 'vol5' || u.id === 'Vesna_alter',
    chapterSlugs: unitChapterMap[u.id] || [],
    hasCodex: !!codex,
  });
}
units.sort((a, b) => {
  if (a.group !== b.group) return a.group === 'playable' ? -1 : 1;
  return (a.order - b.order) || a.id.localeCompare(b.id);
});
const codexUnits = units.filter((u) => u.hasCodex);

// ---------- chapters ----------
const chapters = [];
nodes.forEach((node, i) => {
  const meta = chapterMetaByLevel[node.id];
  const cfg = meta.cfg;
  const level = mapCache[node.id] || {};
  const size = level.size || level.grid_size || [0, 0];
  const clear = level.clear || {};
  const scriptChapters = level.script?.chapters?.length || 0;
  const waves = (level.waves || []).length;
  const required = (level.required_units || []).map((id) => {
    const u = units.find((x) => x.id === id);
    return u ? { id: u.id, name: u.displayName, avatar: u.avatar } : { id, name: id, avatar: '' };
  });
  const enemyIds = [...new Set((level.units || []).filter((u) => u.side === 'ENEMY' || u.faction === 'enemy').map((u) => u.config).concat(...(level.waves || []).map((w) => (w.units || []).filter((u) => u.side === 'ENEMY').map((u) => u.config))))].filter(Boolean);
  const idleCount = (level.script?.idle_units || level.idle_units || []).length;
  const hasBoss = enemyIds.some((id) => {
    const u = units.find((x) => x.id === id);
    return u && u.rank === 'BOSS';
  });
  const title = clean(node.title || meta.slug);
  const chapterNum = CN_NUM[i + 1] || String(i + 1);
  const art = cfg.art && cfg.art.img
    ? { img: clean(cfg.art.img), alt: clean(cfg.art.alt || (title + ' 章节插画')), width: Number(cfg.art.width) || 1400, height: Number(cfg.art.height) || 900 }
    : null;
  const screenshots = Array.isArray(cfg.screenshots) && cfg.screenshots.length
    ? cfg.screenshots.map((shot, si) => {
        const out = { id: clean(shot.id || ('chapter-shot-' + (si + 1))), caption: clean(shot.caption || ''), meta: clean(shot.meta || '') };
        if (shot.img) {
          out.img = clean(shot.img);
          out.alt = clean(shot.alt || shot.caption || title);
          out.width = Number(shot.width) || 1400;
          out.height = Number(shot.height) || 900;
        }
        return out;
      })
    : [
        { id: 'chapter-shot-1', caption: title + ' 画面 01', meta: 'PLACEHOLDER / ' + meta.slug.toUpperCase().replace(/-/g, ' ') + ' 01' },
        { id: 'chapter-shot-2', caption: title + ' 画面 02', meta: 'PLACEHOLDER / ' + meta.slug.toUpperCase().replace(/-/g, ' ') + ' 02' },
      ];
  const highlights = Array.isArray(cfg.highlights) && cfg.highlights.length
    ? cfg.highlights.map(clean)
    : [
        '地图尺寸 ' + (size[0] || 0) + '×' + (size[1] || 0) + '，' + (waves > 0 ? waves + ' 波敌人。' : '无波次，按剧本推进。'),
        scriptChapters + ' 段剧本，' + (level.required_units || []).length + ' 名可操作角色。',
        '结束条件：' + ((CLEAR_KIND[meta.clearType] && CLEAR_KIND[meta.clearType].zh) || meta.clearType) + '。',
      ];
  chapters.push({
    index: i + 1,
    chapterLabel: '第' + chapterNum + '章',
    slug: meta.slug,
    levelId: node.id,
    volume: node.volume || '',
    title,
    manifestTitle: clean(manifest.volumes?.[node.volume]?.title || ''),
    en: clean(cfg.en || String(node.id).replace(/_/g, ' ').toUpperCase()),
    kindZh: meta.kindZh,
    kindEn: meta.kindEn,
    description: clean(node.description || ''),
    tagline: clean(cfg.tagline || node.description || ''),
    tags: Array.isArray(cfg.tags) ? cfg.tags.map(clean) : [],
    highlights,
    screenshots,
    art,
    spoiler: cfg.spoiler !== undefined ? !!cfg.spoiler : true,
    spoilerNote: clean(cfg.spoilerNote || ''),
    hasBoss,
    line: node.line || '',
    lineName: clean(lines[node.line]?.name || ''),
    lineColor: lines[node.line]?.color || '#7FD4FF',
    requires: node.requires || [],
    size: { w: size[0] || 0, h: size[1] || 0 },
    difficulty: level.difficulty || 'normal',
    difficultyLabel: level.difficulty === 'hard' ? '高难度' : level.difficulty === 'epic' ? '史诗难度' : '普通',
    difficultyEn: level.difficulty ? String(level.difficulty).toUpperCase() : 'NORMAL',
    clear,
    clearType: meta.clearType,
    waves,
    scriptChapters,
    requiredUnits: required,
    requiredIds: (level.required_units || []),
    enemyIds,
    idleCount,
  });
});

fs.writeFileSync(path.join(OUT, 'chapters.json'), JSON.stringify({
  chapters,
  generatedFrom: ['game/data/campaign/campaign.json', 'game/data/content_manifest.json', 'game/data/maps/*.json', 'site/src/content/chapters/*.json'],
}, null, 2));

fs.writeFileSync(path.join(OUT, 'units.json'), JSON.stringify({
  units: codexUnits,
  allUnitsCount: units.length,
  playable: codexUnits.filter((u) => u.group === 'playable').map((u) => u.id),
  enemies: codexUnits.filter((u) => u.group === 'enemies').map((u) => u.id),
  counts: { total: units.length, codex: codexUnits.length, playable: codexUnits.filter((u) => u.group === 'playable').length, enemies: codexUnits.filter((u) => u.group === 'enemies').length },
  generatedFrom: ['game/data/units/*.json', 'game/data/skills/*.json', 'game/data/reactions/*.json', 'game/data/maps/*.json'],
}, null, 2));

// ---------- facts ----------
const uiCatalogPath = path.join(GAME, 'data/ui/ui_asset_catalog.json');
let uiKeys = 0, uiFiles = 0;
if (fs.existsSync(uiCatalogPath)) {
  const catalog = readJson(uiCatalogPath);
  const assets = catalog.assets && typeof catalog.assets === 'object' ? catalog.assets : {};
  uiKeys = Object.keys(assets).length;
  const paths = new Set(Object.values(assets).map((a) => a && a.path).filter(Boolean));
  uiFiles = [...paths].filter((p) => fs.existsSync(path.join(ROOT, p.replace(/^res:\/\//, 'game/')))).length;
}
const counts = {
  scripts: countFiles(path.join(GAME, 'scripts'), (n) => n.endsWith('.gd'), true),
  testFiles: countFiles(path.join(GAME, 'tests'), (n) => n.startsWith('test_') && n.endsWith('.gd')),
  gdScripts: 0,
  maps: listJson(mapsDir).length,
  units: listJson(unitsDir).length,
  skills: listJson(path.join(GAME, 'data/skills')).length,
  chapters: chapters.length,
  uiKeys,
  uiFiles,
};
counts.gdScripts = counts.scripts;

// measured by run_all_tests.ps1 on 2027-01-01 (see conversation log)
const measured = { measured_at: '2027-01-01', suites: 368, assertions: 12511, failures: 0, wall_seconds: 112.7, engines: 'ARCH_GUARD / FRESH_GUARD / COMMIT_GUARD PASS' };
if (counts.testFiles !== measured.suites) {
  console.warn('[sync] test file count ' + counts.testFiles + ' differs from measured suites ' + measured.suites + '; update measured facts after running the gate.');
}
const facts = {
  ...measured,
  counts,
  build_date: '2027-01-01',
  site_version: '0.1.0-preview',
  repo: 'https://github.com/Toasteroid/Genshin_chess',
  site_url: 'https://toasteroid.github.io/Genshin_chess/',
};
fs.writeFileSync(path.join(OUT, 'facts.json'), JSON.stringify(facts, null, 2));

console.log('[sync] chapters', chapters.length, '| codex units', codexUnits.length, '| all units', units.length, '| skills', counts.skills, '| scripts', counts.scripts, '| tests', counts.testFiles, '| ui', uiKeys, '/', uiFiles);
console.log('[sync] outputs:', fs.readdirSync(OUT).join(', '));
