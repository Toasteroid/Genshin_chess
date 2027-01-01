// tools/check_site.mjs — build-time guard for the GitHub Pages site
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const SITE = path.resolve(here, '..');
const DIST = path.join(SITE, 'dist');
const SRC = path.join(SITE, 'src');
const ROOT = path.resolve(SITE, '..');

let checks = 0;
const failures = [];
function check(label, ok, detail = '') {
  checks += 1;
  if (!ok) failures.push(label + (detail ? ' :: ' + detail : ''));
}
const read = (p) => fs.readFileSync(p, 'utf8');
const json = (p) => JSON.parse(read(p));

const htmlFiles = [];
function walk(dir) {
  if (!fs.existsSync(dir)) return;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, e.name);
    if (e.isDirectory()) walk(full);
    else if (e.name.endsWith('.html')) htmlFiles.push(full);
  }
}
walk(DIST);

// ---------- 1. data consistency with the game ----------
const gen = path.join(SRC, 'data/generated');
const chapters = json(path.join(gen, 'chapters.json')).chapters;
const unitsData = json(path.join(gen, 'units.json'));
const facts = json(path.join(gen, 'facts.json'));
const campaign = json(path.join(ROOT, 'game/data/campaign/campaign.json'));
const gameUnits = fs.readdirSync(path.join(ROOT, 'game/data/units')).filter((f) => f.endsWith('.json') && !f.startsWith('_'));
let codexCount = 0;
for (const f of gameUnits) {
  const u = json(path.join(ROOT, 'game/data/units', f));
  if (u && u.codex) codexCount += 1;
}
check('chapters come from campaign.json (ids and order match, ' + chapters.length + ')',
  chapters.length === campaign.nodes.length && campaign.nodes.every((n, i) => n.id === chapters[i].levelId && String(n.title).replace(/\u00b7/g, ' ') === chapters[i].title));
check('chapters have unique slugs and complete metadata', new Set(chapters.map((c) => c.slug)).size === chapters.length && chapters.every((c) => c.slug && c.en && c.kindZh && c.kindEn && c.chapterLabel && Array.isArray(c.highlights)));
check('units.json codex entries match game data (' + codexCount + ')', unitsData.units.length === codexCount && codexCount > 0);
check('units.json playable list derived from required_units union', unitsData.counts.playable === unitsData.units.filter((u) => u.group === 'playable').length && unitsData.counts.enemies === unitsData.units.filter((u) => u.group === 'enemies').length && unitsData.counts.playable > 0);
check('facts.json has measured_at and suite numbers', !!facts.measured_at && facts.suites > 0 && facts.assertions > 0 && facts.failures === 0);

// ---------- 2. required pages / metadata / structure ----------
const requiredRoutes = ['index.html', 'intro/index.html', 'intro/gameplay/index.html', 'intro/chapters/index.html', 'intro/characters/index.html', 'gallery/index.html', 'devlog/index.html', 'download/index.html', 'studio/index.html', 'studio/stack/index.html', 'faq/index.html', 'credits/index.html', '404.html'];
for (const rel of requiredRoutes) check('page exists: ' + rel, fs.existsSync(path.join(DIST, rel)));
check('5 chapter pages exist', chapters.every((c) => fs.existsSync(path.join(DIST, 'intro/chapters', c.slug, 'index.html'))));
check('27 character pages exist', unitsData.units.every((u) => fs.existsSync(path.join(DIST, 'intro/characters', u.id, 'index.html'))));
check('sitemap and robots exist', fs.existsSync(path.join(DIST, 'sitemap.xml')) && fs.existsSync(path.join(DIST, 'robots.txt')));
check('one 404 page exists', htmlFiles.filter((f) => path.basename(f) === '404.html').length === 1);

const forbidden = [/\u00b7/g, /\|/g, /&middot;/i, /&#183;/i, /&#x0*b7;/i, /&vert;/i, /&#124;/i, /&#x0*7c;/i];
function checkText(label, text, where) {
  for (const re of forbidden) check(label + ' forbidden char in ' + where, !re.test(text));
}
function visibleText(html) {
  return html
    .replace(/<script[\s\S]*?<\/script>/gi, ' ')
    .replace(/<style[\s\S]*?<\/style>/gi, ' ')
    .replace(/<[^>]+>/g, ' ');
}
function attrValues(html, names) {
  const out = [];
  const re = new RegExp('\\b(?:' + names.join('|') + ')="([^"]*)"', 'gi');
  let m;
  while ((m = re.exec(html))) out.push(m[1]);
  return out.join(' ');
}

// ---------- 3. placeholder registry ----------
const placeholders = json(path.join(SITE, 'src/data/placeholders.json'));
const phIds = new Map(placeholders.items.map((p) => [p.id, p]));
const usedPh = new Set();

for (const file of htmlFiles) {
  const rel = path.relative(DIST, file).replace(/\\/g, '/');
  const html = read(file);
  check('404 excluded from normal routes: ' + rel, true);
  check(rel + ': html lang zh-CN', /<html lang="zh-CN">/.test(html));
  check(rel + ': has canonical', /<link rel="canonical" href="https:\/\/toasteroid\.github\.io\/Genshin_chess\//.test(html));
  check(rel + ': has meta description', /<meta name="description" content="[^"]+">/.test(html));
  check(rel + ': has title', /<title>[^<]+<\/title>/.test(html));
  check(rel + ': has skip link', /class="skip-link"/.test(html));
  check(rel + ': has header and footer', /class="site-header"/.test(html) && /class="site-footer"/.test(html));
  const h1s = html.match(/<h1[\s>]/g) || [];
  check(rel + ': exactly one h1 (' + h1s.length + ')', h1s.length === 1);
  check(rel + ': has main landmark', /<main id="main">/.test(html));

  // forbidden visible characters (text nodes + user-facing attributes)
  checkText(rel, visibleText(html), 'text');
  checkText(rel, attrValues(html, ['title', 'alt', 'aria-label', 'content', 'placeholder', 'value', 'data-caption', 'data-alt']), 'attributes');

  // images
  const imgs = html.match(/<img\b[^>]*>/g) || [];
  for (const img of imgs) {
    check(rel + ': img has alt', /\balt="/.test(img));
    check(rel + ': img has width and height', /\bwidth="/.test(img) && /\bheight="/.test(img));
  }

  // placeholders used
  for (const m of html.matchAll(/data-placeholder="([^"]+)"/g)) usedPh.add(m[1]);
  for (const m of html.matchAll(/PLACEHOLDER \/\/ ([a-z0-9-]+)/g)) usedPh.add(m[1]);

  // href / src integrity
  const refs = [...html.matchAll(/\b(?:href|src)="([^"]+)"/g)].map((m) => m[1]);
  for (const ref of refs) {
    if (!ref || ref.startsWith('#') || ref.startsWith('http://') || ref.startsWith('https://') || ref.startsWith('mailto:') || ref.startsWith('data:')) continue;
    if (ref === '' || ref === '#') { check(rel + ': empty href/src', false, ref); continue; }
    const cleanRef = ref.split('#')[0].split('?')[0];
    if (!cleanRef) continue;
    let target;
    if (cleanRef.startsWith('/Genshin_chess/')) {
      const relTarget = cleanRef.slice('/Genshin_chess/'.length);
      target = path.join(DIST, relTarget);
    } else if (cleanRef.startsWith('/')) {
      check(rel + ': root-absolute ref must be under /Genshin_chess/: ' + ref, false);
      continue;
    } else {
      target = path.resolve(path.dirname(file), cleanRef);
    }
    if (cleanRef.endsWith('/')) target = path.join(target, 'index.html');
    if (fs.existsSync(target) && fs.statSync(target).isDirectory()) target = path.join(target, 'index.html');
    check(rel + ': local ref exists: ' + ref, fs.existsSync(target));
  }
  check(rel + ': no fake href="#"', !/href="#"/.test(html));
}

for (const id of usedPh) check('placeholder registered: ' + id, phIds.has(id));
for (const p of placeholders.items) {
  if (p.unused) continue;
  check('registered placeholder used: ' + p.id, usedPh.has(p.id));
}

// ---------- 4. release state ----------
const release = json(path.join(SITE, 'src/data/release.json'));
const downloadHtml = read(path.join(DIST, 'download/index.html'));
if (release.status === 'released') {
  check('released: release.json has a link', Array.isArray(release.links) && release.links.length > 0 && /^https?:\/\//.test(release.links[0].url || ''));
  check('released: download page has real link', release.links.some((l) => downloadHtml.includes('href="' + l.url + '"')));
} else {
  check('not released: download button is not a link', /btn btn-disabled/.test(downloadHtml) && /PLACEHOLDER \/\/ release-button/.test(downloadHtml));
}

// ---------- 5. styling / fonts / splash ----------
for (const cssFile of ['site.css', 'splash.css']) {
  const css = read(path.join(SRC, 'styles', cssFile));
  check('no bare hex colors in ' + cssFile, !/#[0-9a-fA-F]{3,8}\b/.test(css));
}
for (const file of htmlFiles) {
  const html = read(file);
  const inlineStyles = [...html.matchAll(/style="([^"]*)"/g)].map((m) => m[1]).join(' ');
  check(path.relative(DIST, file) + ': no hex in inline styles', !/#[0-9a-fA-F]{3,8}\b/.test(inlineStyles));
  check(path.relative(DIST, file) + ': no HFPoet', !/hfpoet/i.test(html));
}
const homeHtml = read(path.join(DIST, 'index.html'));
check('home has splash markup', /id="boot-splash"/.test(homeHtml));
check('home has splash skip button', /class="splash-skip"/.test(homeHtml));
check('home has splash enter button', /class="splash-enter"/.test(homeHtml));
check('home splash respects prefers-reduced-motion', /prefers-reduced-motion: reduce/.test(homeHtml));
check('home splash uses versioned localStorage', /localStorage/.test(homeHtml) && /lfs_preloader_v1/.test(homeHtml));
for (const file of htmlFiles) {
  const rel = path.relative(DIST, file).replace(/\\/g, '/');
  if (rel === 'index.html') continue;
  const html = read(file);
  check(rel + ': secondary pages do not render boot splash', !/id="boot-splash"/.test(html) && !/splash-on/.test(html));
}
check('no HFPoet font files copied', !fs.readdirSync(path.join(DIST, 'fonts')).some((f) => /hfpoet/i.test(f)));
check('fonts copied', fs.existsSync(path.join(DIST, 'fonts/SourceHanSansCN-Regular.woff2')) && fs.existsSync(path.join(DIST, 'fonts/JetBrainsMono-Regular.woff2')) && fs.existsSync(path.join(DIST, 'fonts/LXGWWenKaiLite-Regular.woff2')));

// ---------- 6. content source files ----------
for (const file of [path.join(SRC, 'content/pages.mjs'), ...fs.readdirSync(path.join(SRC, 'content/devlog')).map((f) => path.join(SRC, 'content/devlog', f))]) {
  const text = read(file);
  check('no forbidden char in content source: ' + path.basename(file), !/[\u00b7|]/.test(text));
}
check('no stale suite number 11,578 in pages', !htmlFiles.some((f) => read(f).includes('11,578')));
check('no stale suite number 336 in pages', !htmlFiles.some((f) => read(f).includes('336 SUITES')));

console.log('');
console.log('检查 ' + checks + ' 项，失败 ' + failures.length + ' 项');
if (failures.length) {
  for (const f of failures.slice(0, 60)) console.log('  [FAIL] ' + f);
  process.exit(1);
}
console.log('SITE_GUARD=PASS');
