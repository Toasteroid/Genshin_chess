// tools/lib/core.mjs — data loading, layout shell and shared components
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { siteInfo, intro, gameplay, chapterExtras, studio, stackSections, faqGroups, credits, notFound, home } from '../../src/content/pages.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
export const ASSET_VERSION = 'v=' + Date.now().toString(36);
export const SITE = path.resolve(here, '../..');
export const ROOT = path.resolve(SITE, '..');
export const DIST = path.join(SITE, 'dist');
export const SRC = path.join(SITE, 'src');
const GEN = path.join(SRC, 'data/generated');

export const readJson = (p) => JSON.parse(fs.readFileSync(p, 'utf8'));
export const facts = readJson(path.join(GEN, 'facts.json'));
export const chaptersData = readJson(path.join(GEN, 'chapters.json'));
export const unitsData = readJson(path.join(GEN, 'units.json'));
export const galleryData = readJson(path.join(SITE, 'src/data/gallery.json'));
export const releaseData = readJson(path.join(SITE, 'src/data/release.json'));
export const placeholdersData = readJson(path.join(SITE, 'src/data/placeholders.json'));
export const placeholderById = Object.fromEntries(placeholdersData.items.map((p) => [p.id, p]));
export const SITE_INFO = siteInfo;
export const HOME = home;
export const INTRO = intro;
export const GAMEPLAY = gameplay;
export const CHAPTER_EXTRAS = chapterExtras;
export const STUDIO = studio;
export const STACK = stackSections;
export const FAQ = faqGroups;
export const CREDITS = credits;
export const NOT_FOUND = notFound;

export const chapters = chaptersData.chapters;
export const chapterBySlug = Object.fromEntries(chapters.map((c) => [c.slug, c]));
export const units = unitsData.units;
export const unitById = Object.fromEntries(units.map((u) => [u.id, u]));

export function clean(s) {
  return String(s ?? '').replace(/\u00b7/g, ' ').replace(/\|/g, '/');
}
export function esc(s) {
  return clean(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}
export function rootOf(route) {
  return route ? '../'.repeat(route.split('/').length) : './';
}
export function link(route, target = '') {
  const r = rootOf(route);
  return target === '' ? r : r + target + '/';
}
export function asset(route, rel) {
  return rootOf(route) + rel;
}
export function absUrl(route) {
  return SITE_INFO.siteUrl + (route ? route + '/' : '');
}
export function isUnder(route, target) {
  return route === target || route.startsWith(target + '/');
}

export const ROLE_ZH = { strike: '突击', shield: '防护', support: '支援' };
export const ELEMENT_ZH = { hydro: '水', fire: '火', thunder: '雷', anemo: '风', cryo: '冰', dendro: '草', geo: '岩' };
export const GROUP_ZH = { playable: '可操作角色', enemies: '敌人' };
export const CLEAR_ZH = { annihilation: '歼灭', rescue: '营救', defense: '防御', survival: '生存' };
export function primaryChapterClear(c) { return CLEAR_ZH[c.clearType] || c.clearType; }
export function roleLabel(role) { return ROLE_ZH[role] || role || ''; }
export function elementLabel(el) { return ELEMENT_ZH[el] || el || ''; }
export function numberFmt(n) { return Number(n).toLocaleString('en-US'); }

// ---------- icons ----------
export function icon(name, cls = '') {
  const c = cls ? ' class="' + cls + '"' : '';
  if (name === 'star') {
    return '<svg' + c + ' viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 1.6 14.1 9.9 22.4 12 14.1 14.1 12 22.4 9.9 14.1 1.6 12 9.9 9.9Z"/><circle cx="12" cy="12" r="1.8" fill="var(--night-0)"/></svg>';
  }
  if (name === 'circuit') {
    return '<svg' + c + ' viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"><path d="M3 17h6l3-3V6"/><path d="M9 21v-4"/><path d="M15 21V12h6"/><circle cx="12" cy="5" r="1.8"/><circle cx="7" cy="21" r="1.2"/><circle cx="21" cy="12" r="1.2"/></svg>';
  }
  if (name === 'hex') {
    return '<svg' + c + ' viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linejoin="round"><path d="M12 2.2 20.5 7v10L12 21.8 3.5 17V7Z"/><path d="M12 7.2 16.2 9.6v4.8L12 16.8 7.8 14.4V9.6Z" opacity=".6"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/></svg>';
  }
  if (name === 'terminal') {
    return '<svg' + c + ' viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="4" width="19" height="16" rx="2"/><path d="m6.5 9 3 3-3 3"/><path d="M12 15h5"/></svg>';
  }
  return '';
}

// ---------- markdown (for devlog posts) ----------
function inlineMd(text) {
  let s = esc(text);
  s = s.replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>');
  s = s.replace(/\x60([^\x60]+)\x60/g, '<code>$1</code>');
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, '<a href="$2">$1</a>');
  return s;
}
export function renderMarkdown(md) {
  const lines = String(md).replace(/\r\n/g, '\n').split('\n');
  const out = [];
  let para = [];
  let list = null;
  let code = null;
  const flushPara = () => { if (para.length) { out.push('<p>' + inlineMd(para.join(' ')) + '</p>'); para = []; } };
  const closeList = () => { if (list) { out.push('</' + list.tag + '>'); list = null; } };
  for (const raw of lines) {
    const line = raw.replace(/\s+$/, '');
    if (code !== null) {
      if (line.trim().startsWith('```')) { out.push('<pre><code>' + esc(code.join('\n')) + '</code></pre>'); code = null; }
      else code.push(raw);
      continue;
    }
    if (line.trim().startsWith('```')) { flushPara(); closeList(); code = []; continue; }
    if (!line.trim()) { flushPara(); closeList(); continue; }
    let m = line.match(/^(#{1,4})\s+(.*)$/);
    if (m) { flushPara(); closeList(); const lvl = Math.min(4, m[1].length + 1); const id = 'h-' + m[2].replace(/[^\w\u4e00-\u9fa5]+/g, '-').replace(/^-+|-+$/g, '').toLowerCase(); out.push('<h' + lvl + ' id="' + esc(id) + '">' + inlineMd(m[2]) + '</h' + lvl + '>'); continue; }
    m = line.match(/^\s*[-*]\s+(.*)$/);
    if (m) { flushPara(); if (!list || list.tag !== 'ul') { closeList(); list = { tag: 'ul', items: [] }; out.push('<ul>'); } out.push('<li>' + inlineMd(m[1]) + '</li>'); continue; }
    m = line.match(/^\s*(\d+)[.)]\s+(.*)$/);
    if (m) { flushPara(); if (!list || list.tag !== 'ol') { closeList(); list = { tag: 'ol', items: [] }; out.push('<ol>'); } out.push('<li>' + inlineMd(m[2]) + '</li>'); continue; }
    if (list) { closeList(); }
    para.push(line.trim());
  }
  if (code !== null) out.push('<pre><code>' + esc(code.join('\n')) + '</code></pre>');
  flushPara(); closeList();
  return out.join('\n');
}

export function loadDevlog() {
  const dir = path.join(SRC, 'content/devlog');
  if (!fs.existsSync(dir)) return [];
  const posts = [];
  for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.md')).sort()) {
    const raw = fs.readFileSync(path.join(dir, f), 'utf8').replace(/\r\n/g, '\n');
    const m = raw.match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/);
    if (!m) continue;
    const meta = {};
    for (const line of m[1].split('\n')) {
      const i = line.indexOf(':');
      if (i === -1) continue;
      const k = line.slice(0, i).trim();
      let v = line.slice(i + 1).trim();
      if (k === 'tags') { v = v.replace(/^\[|\]$/g, '').split(',').map((x) => clean(x.trim()).replace(/^["']|["']$/g, '')).filter(Boolean); }
      else { v = clean(v); }
      meta[k] = v;
    }
    let body = m[2].trim();
    const headings = [];
    for (const line of body.split('\n')) {
      const hm = line.match(/^#{1,3}\s+(.*)$/);
      if (hm) headings.push(hm[1]);
    }
    // The raw body starts with "# title" that repeats the frontmatter title; keep it as a lead section heading.
    posts.push({
      file: f,
      slug: meta.slug || f.replace(/\.md$/, ''),
      title: clean(meta.title || f),
      date: String(meta.date || ''),
      tags: Array.isArray(meta.tags) ? meta.tags : [],
      summary: clean(meta.summary || ''),
      body,
      html: renderMarkdown(body),
      headings,
    });
  }
  posts.sort((a, b) => String(b.date).localeCompare(String(a.date)) || a.slug.localeCompare(b.slug));
  return posts;
}

// ---------- chrome: splash, header, footer ----------
export function splashMarkup() {
  const f = facts;
  const lines = [
    ['ENGINE', 'GODOT 4.7.2 / GDSCRIPT'],
    ['CHAPTERS', '5 / 5 PLAYABLE'],
    ['CONTENT', f.counts.units + ' UNITS / ' + f.counts.skills + ' SKILLS / ' + f.counts.maps + ' MAPS'],
    ['QUALITY', f.suites + ' SUITES / ' + numberFmt(f.assertions) + ' ASSERTIONS / 0 FAIL'],
    ['STUDIO', 'SOLO / LUNAR-FLARE STUDIOS'],
  ];
  return '<div id="boot-splash">'
    + '<div class="splash-frame" aria-hidden="true">'
    + '<div class="splash-topline"><span>LUNAR-FLARE STUDIOS // BOOT</span><span>BUILD ' + esc(f.build_date) + ' / v' + esc(f.site_version) + '</span></div>'
    + '<svg class="splash-emblem" viewBox="0 0 128 128" role="presentation">'
    + '<path class="draw" d="M64 12 105 34.5 105 93.5 64 116 23 93.5 23 34.5Z"/>'
    + '<path class="draw" d="M64 25 95 42.5 95 85.5 64 103 33 85.5 33 42.5Z" opacity=".45"/>'
    + '<path class="draw draw-star" d="M64 30 70.4 57.6 98 64 70.4 70.4 64 98 57.6 70.4 30 64 57.6 57.6Z"/>'
    + '<circle class="node" cx="64" cy="64" r="3.2"/>'
    + '<circle class="node" cx="105" cy="34.5" r="2.2"/><circle class="node" cx="105" cy="93.5" r="2.2"/>'
    + '<circle class="node" cx="23" cy="93.5" r="2.2"/><circle class="node" cx="23" cy="34.5" r="2.2"/>'
    + '</svg>'
    + '<div class="splash-log">' + lines.map(([k, v]) => '<span class="ln"><span class="prompt">&gt;</span> ' + esc(k.padEnd(9, ' ')) + esc(v) + '</span>').join('') + '</div>'
    + '<div class="splash-title"><span class="en">THE SILENT SPRING</span><span class="zh">寂静的春天</span></div>'
    + '<div class="splash-progress"><i></i></div>'
    + '</div>'
    + '<span class="splash-hint" aria-hidden="true">[ CLICK / ANY KEY TO SKIP ]</span>'
    + '<button class="splash-skip" type="button" aria-label="跳过开场">SKIP ▸</button>'
    + '</div>';
}

export const SPLASH_HEAD_SCRIPT = '<script>(function(){try{var r=document.documentElement;var sp=new URLSearchParams(location.search);if(sp.get("splash")==="0"||location.hash){return;}var force=sp.get("splash")==="1";var seen=false;try{seen=sessionStorage.getItem("lfs_intro_seen")==="1";}catch(e){}var reduce=window.matchMedia&&window.matchMedia("(prefers-reduced-motion: reduce)").matches;if(force||(!seen&&!reduce)){r.classList.add("splash-on");if(reduce&&force){r.classList.add("splash-static");}try{sessionStorage.setItem("lfs_intro_seen","1");}catch(e){}}}catch(e){}})();</script>';

export function headerMarkup(route, base = '') {
  const r = base || rootOf(route);
  const L = (t) => base ? base + (t ? t + '/' : '') : link(route, t);
  const exact = (target) => (route === target ? 'current' : '');
  const navItem = (idx, label, target) => '<a class="' + exact(target) + '" href="' + L(target) + '"><span class="idx">' + idx + '</span>' + label + '</a>';
  const dropItem = (idx, label, target) => '<a class="' + exact(target) + '" href="' + L(target) + '"><span class="idx">' + idx + '</span>' + label + '</a>';
  return '<header class="site-header"><div class="wrap bar">'
    + '<a class="brand" href="' + r + '" aria-label="寂静的春天 首页">' + icon('star') + '<span class="b1">LUNAR-FLARE</span><span class="b2">/ SILENT SPRING</span></a>'
    + '<button class="nav-toggle" type="button" aria-expanded="false" aria-controls="site-nav">MENU +</button>'
    + '<nav class="nav" id="site-nav" aria-label="主导航">'
    + navItem('00', '首页', '')
    + '<details' + (isUnder(route, 'intro') ? ' class="current"' : '') + '><summary><span class="idx">01</span>游戏介绍</summary><div class="dropdown">'
    + dropItem('01', '总览', 'intro')
    + dropItem('02', '玩法与系统', 'intro/gameplay')
    + dropItem('03', '章节', 'intro/chapters')
    + dropItem('04', '角色与敌人', 'intro/characters')
    + '</div></details>'
    + navItem('02', '画廊', 'gallery')
    + navItem('03', '开发日志', 'devlog')
    + navItem('04', '获取', 'download')
    + '<details' + (isUnder(route, 'studio') ? ' class="current"' : '') + '><summary><span class="idx">05</span>工作室</summary><div class="dropdown">'
    + dropItem('01', '关于工作室', 'studio')
    + dropItem('02', '技术与架构', 'studio/stack')
    + '</div></details>'
    + '<a class="nav-external" href="' + SITE_INFO.repo + '" target="_blank" rel="noopener">GITHUB ↗</a>'
    + '</nav></div></header>';
}

export function footerMarkup(route, base = '') {
  const p = (target) => base ? base + (target ? target + '/' : '') : link(route, target);
  return '<footer class="site-footer"><div class="wrap">'
    + '<div class="footer-grid">'
    + '<div class="footer-brand"><a class="brand" href="' + (base || rootOf(route)) + '">' + icon('star') + '<span class="b1">LUNAR-FLARE</span></a>'
    + '<p>' + esc(home.tagline) + '</p></div>'
    + '<div class="footer-col"><h4>GAME</h4><ul>'
    + '<li><a href="' + p('intro') + '">游戏介绍</a></li>'
    + '<li><a href="' + p('intro/gameplay') + '">玩法与系统</a></li>'
    + '<li><a href="' + p('intro/chapters') + '">章节索引</a></li>'
    + '<li><a href="' + p('intro/characters') + '">角色与敌人</a></li>'
    + '<li><a href="' + p('gallery') + '">画廊</a></li>'
    + '</ul></div>'
    + '<div class="footer-col"><h4>MORE</h4><ul>'
    + '<li><a href="' + p('devlog') + '">开发日志</a></li>'
    + '<li><a href="' + p('download') + '">获取</a></li>'
    + '<li><a href="' + p('studio') + '">关于工作室</a></li>'
    + '<li><a href="' + p('studio/stack') + '">技术与架构</a></li>'
    + '<li><a href="' + p('faq') + '">常见问题</a></li>'
    + '<li><a href="' + p('credits') + '">制作与致谢</a></li>'
    + '</ul></div>'
    + '<div class="footer-col"><h4>LINKS</h4><ul>'
    + '<li><a href="' + SITE_INFO.repo + '" target="_blank" rel="noopener">GitHub 仓库</a></li>'
    + '<li><a href="' + p('credits') + '">字体与素材许可</a></li>'
    + '<li><a class="replay-link" href="' + p('') + '?splash=1">重播开场</a></li>'
    + '</ul></div>'
    + '</div>'
    + '<div class="footer-bottom"><span>© 2026 LUNAR-FLARE STUDIOS</span><span>BUILD ' + esc(facts.build_date) + ' / V' + esc(facts.site_version) + '</span><span>MEASURED ' + esc(facts.measured_at) + ' / ' + facts.suites + ' SUITES / ' + numberFmt(facts.assertions) + ' ASSERTIONS</span></div>'
    + '</div></footer>';
}

export function breadcrumbs(route, trail) {
  const parts = [];
  parts.push('<a href="' + rootOf(route) + '">首页</a>');
  for (const item of trail) {
    if (item.route) parts.push('<a href="' + link(route, item.route) + '">' + esc(item.label) + '</a>');
    else parts.push('<span aria-current="page">' + esc(item.label) + '</span>');
  }
  return '<nav class="breadcrumbs wrap" aria-label="面包屑">' + parts.join('<span class="sep">/</span>') + '</nav>';
}

export function subnav(route) {
  const items = [['01', '总览', 'intro'], ['02', '玩法与系统', 'intro/gameplay'], ['03', '章节', 'intro/chapters'], ['04', '角色与敌人', 'intro/characters']];
  const current = (t) => route === t || (t !== 'intro' && isUnder(route, t));
  return '<div class="wrap"><nav class="subnav" aria-label="游戏介绍导航">' + items.map(([n, label, t]) => '<a class="' + (current(t) ? 'current' : '') + '" href="' + link(route, t) + '"><span class="idx">' + n + '</span>' + label + '</a>').join('') + '</nav></div>';
}

export function pageHeader({ eyebrow, title, sub, summary, meta = [], htmlSummary = '' }) {
  return '<header class="page-header">'
    + (eyebrow ? '<div class="eyebrow">' + esc(eyebrow) + '</div>' : '')
    + '<h1>' + esc(title) + '</h1>'
    + (sub ? '<div class="page-sub">' + esc(sub) + '</div>' : '')
    + (summary ? '<p class="lede">' + esc(summary) + '</p>' : '')
    + (htmlSummary ? '<p class="lede">' + htmlSummary + '</p>' : '')
    + (meta.length ? '<div class="page-meta">' + meta.map(([k, v]) => '<span class="chip">' + esc(k) + ' / ' + esc(v) + '</span>').join('') + '</div>' : '')
    + '</header>';
}

export function sectionHead({ no, title, en, hint = '' }) {
  return '<div class="section-head"><div>'
    + (no || en ? '<div class="eyebrow">' + esc([no, en].filter(Boolean).join(' / ')) + '</div>' : '')
    + '<h2>' + esc(title) + '</h2></div>'
    + (hint ? '<div class="hint">' + esc(hint) + '</div>' : '') + '</div>';
}

export function placeholder(id, opts = {}) {
  const reg = placeholderById[id];
  const what = opts.what || (reg ? reg.what : id);
  const size = opts.size || (reg ? reg.preferredSize : '');
  const aspect = opts.aspect || '';
  const style = aspect ? ' style="aspect-ratio: ' + esc(aspect) + ';"' : '';
  return '<div class="placeholder" role="img" aria-label="占位：' + esc(what) + '" data-placeholder="' + esc(id) + '"' + style + '>'
    + '<span class="ph-id">[ PLACEHOLDER // ' + esc(id) + ' ]</span>'
    + '<span class="ph-what">' + esc(what) + ' / 待补充</span>'
    + (size ? '<span class="ph-size">计划尺寸 ' + esc(size) + '</span>' : '')
    + '</div>';
}

export function layout({ route, title, description, main, isHome = false, bodyClass = '', extraHead = '', base = '' }) {
  const r = base || rootOf(route);
  const fullTitle = title ? title + ' / 寂静的春天' : '寂静的春天 / The Silent Spring';
  const pageUrl = absUrl(route);
  const ogImage = SITE_INFO.siteUrl + 'assets/hero/fairy_village_1.webp';
  return '<!DOCTYPE html>\n<html lang="zh-CN">\n<head>\n'
    + '<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1">\n'
    + '<title>' + esc(fullTitle) + '</title>\n'
    + '<meta name="description" content="' + esc(description) + '">\n'
    + '<link rel="canonical" href="' + esc(pageUrl) + '">\n'
    + '<meta property="og:type" content="website">\n<meta property="og:title" content="' + esc(fullTitle) + '">\n'
    + '<meta property="og:description" content="' + esc(description) + '">\n'
    + '<meta property="og:url" content="' + esc(pageUrl) + '">\n<meta property="og:image" content="' + esc(ogImage) + '">\n'
    + '<meta name="twitter:card" content="summary_large_image">\n'
    + '<meta name="theme-color" content="#07182B">\n'
    + '<link rel="icon" href="' + r + 'icon.svg" type="image/svg+xml">\n'
    + '<link rel="preload" href="' + r + 'fonts/SourceHanSansCN-Bold.woff2" as="font" type="font/woff2" crossorigin>\n'
    + '<link rel="stylesheet" href="' + r + 'assets/css/tokens.css?' + ASSET_VERSION + '">\n'
    + '<link rel="stylesheet" href="' + r + 'assets/css/site.css?' + ASSET_VERSION + '">\n'
    + (extraHead || '')
    + '</head>\n<body' + (bodyClass ? ' class="' + bodyClass + '"' : '') + '>\n'
    + '<a class="skip-link" href="#main">跳到主内容</a>\n'
    + headerMarkup(route, base) + '\n'
    + '<main id="main">\n' + main + '\n</main>\n'
    + footerMarkup(route, base) + '\n'
    + '<script src="' + r + 'assets/js/app.js?' + ASSET_VERSION + '" defer></script>\n'
    + '</body>\n</html>\n';
}

export function relatedLinks(route, items) {
  return '<div class="related">' + items.map(([label, target]) => '<a href="' + link(route, target) + '">' + esc(label) + ' <span aria-hidden="true">→</span></a>').join('') + '</div>';
}
