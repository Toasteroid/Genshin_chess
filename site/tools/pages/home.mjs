// pages/home.mjs
import {
  facts, chapters, galleryData, releaseData,
  SITE_INFO, HOME, esc, link, asset, numberFmt, icon, splashMarkup, SPLASH_HEAD_SCRIPT,
  sectionHead, loadDevlog,
} from '../lib/core.mjs';
import { chapterRow } from '../lib/ui.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { SRC } from '../lib/core.mjs';

export function buildHome(emit) {
  const posts = loadDevlog();
  const f = facts;
  const splashCss = fs.readFileSync(path.join(SRC, 'styles/splash.css'), 'utf8');
  const heroImg = 'assets/hero/fairy_village_1.webp';
  const hero = '<section class="hero"><div class="wrap">'
    + '<div class="hero-grid">'
    + '<div class="hero-copy">'
    + '<div class="hero-eyebrow"><span class="cursor" aria-hidden="true"></span>' + esc(HOME.eyebrow) + '</div>'
    + '<h1>' + esc(SITE_INFO.nameZh) + '</h1>'
    + '<div class="hero-en">THE SILENT <span>SPRING</span></div>'
    + '<p class="hero-tagline">' + esc(HOME.tagline) + '</p>'
    + '<div class="hero-actions">'
    + '<a class="btn btn-primary" href="' + link('', 'intro/chapters') + '"><span class="idx">[ 01 ]</span>查看五章战役</a>'
    + '<a class="btn btn-ghost" href="' + link('', 'download') + '"><span class="idx">[ 02 ]</span>获取 / 即将发布</a>'
    + '</div>'
    + '<div class="hero-meta">5 CHAPTERS PLAYABLE <span class="sep">/</span> ' + f.counts.scripts + ' GDSCRIPT <span class="sep">/</span> ' + f.suites + ' SUITES <span class="sep">/</span> ' + numberFmt(f.assertions) + ' ASSERTIONS <span class="sep">/</span> 0 FAIL</div>'
    + '</div>'
    + '<div class="hero-visual"><div class="hero-frame hud-frame">'
    + '<span class="hc hc-tl" aria-hidden="true"></span><span class="hc hc-tr" aria-hidden="true"></span><span class="hc hc-bl" aria-hidden="true"></span><span class="hc hc-br" aria-hidden="true"></span>'
    + '<div class="frame-inner"><img src="' + asset('', heroImg) + '" width="1800" height="1160" alt="雪中的妖精村，蓝发女子弯腰拥抱一个长着翅膀的男孩，背景是积雪的木屋和远山。" fetchpriority="high">'
    + '<span class="scanlines" aria-hidden="true"></span>'
    + '<span class="hud-tag">STATUS: <b>PLAYABLE</b></span>'
    + '<div class="frame-caption"><span class="zh">' + esc(HOME.heroCaption) + '</span><span class="en">' + esc(HOME.heroNote) + '</span></div>'
    + '</div></div></div>'
    + '</div>'
    + '<div class="strip">'
    + '<span><b>' + f.counts.chapters + '</b>CHAPTERS</span>'
    + '<span><b>' + f.counts.units + '</b>UNITS</span>'
    + '<span><b>' + f.counts.skills + '</b>SKILLS</span>'
    + '<span><b>' + f.counts.maps + '</b>MAPS</span>'
    + '<span><b>' + f.suites + '</b>TEST SUITES</span>'
    + '<span><b class="ok">' + numberFmt(f.assertions) + '</b>ASSERTIONS</span>'
    + '<span>MEASURED ' + esc(f.measured_at) + '</span>'
    + '</div>'
    + '</div></section>';

  const pillars = '<section class="section"><div class="wrap">'
    + sectionHead({ no: '[ 01 / PILLARS ]', title: '三个支点' })
    + '<div class="pillars">' + HOME.pillars.map((p) => '<article class="pillar reveal"><div class="no">' + esc(p.no) + '</div><h3>' + esc(p.title) + '</h3><p>' + esc(p.body) + '</p></article>').join('') + '</div>'
    + '</div></section>';

  const chaptersSection = '<section class="section" id="chapters"><div class="wrap">'
    + sectionHead({ no: '[ 02 / CHAPTERS ]', title: '五章战役', hint: '5 CHAPTERS / 01 → 05' })
    + '<div class="chapter-index">' + chapters.map((c) => chapterRow('', c)).join('') + '</div>'
    + '<div class="related"><a href="' + link('', 'intro/chapters') + '">查看章节索引 <span aria-hidden="true">→</span></a><a href="' + link('', 'intro/gameplay') + '">玩法与系统 <span aria-hidden="true">→</span></a></div>'
    + '</div></section>';

  const entries = '<section class="section"><div class="wrap">'
    + sectionHead({ no: '[ 03 / EXPLORE ]', title: '继续阅读' })
    + '<div class="entry-grid">' + HOME.entries.map((e) => '<a class="entry-card reveal" href="' + link('', e.href.replace(/\/$/, '')) + '">' + icon(e.icon, 'ico') + '<span class="tag">' + esc(e.tag) + '</span><h3>' + esc(e.title) + '</h3><p>' + esc(e.desc) + '</p><span class="more">OPEN →</span></a>').join('') + '</div>'
    + '</div></section>';

  const quoteSection = '<section class="section"><div class="wrap">'
    + '<blockquote class="quote reveal">我无法寻得安宁，也无力去争斗；<br>恐惧与希望交织，燃烧又似冰封；<br>欲飞越苍穹，却陷于大地之牢；<br>拥抱整个世界，却一无所获。<small>开场诗篇 / OPENING POEM</small></blockquote>'
    + '</div></section>';

  const readyGallery = galleryData.items.filter((g) => g.status === 'ready').slice(0, 3);
  const gallerySection = '<section class="section"><div class="wrap">'
    + sectionHead({ no: '[ 04 / GALLERY ]', title: '画廊', hint: 'OFFICIAL ART / PREVIEW' })
    + '<div class="gallery-grid">' + readyGallery.map((g) => '<figure class="gallery-item reveal"><div class="gallery-media"><img src="' + asset('', g.src) + '" alt="' + esc(g.alt) + '" width="' + g.width + '" height="' + g.height + '" loading="lazy"></div><figcaption class="gallery-cap"><span class="cap-zh">' + esc(g.caption) + '</span><span class="cap-en">' + esc(g.meta) + '</span></figcaption></figure>').join('') + '</div>'
    + '<div class="related"><a href="' + link('', 'gallery') + '">进入画廊 <span aria-hidden="true">→</span></a></div>'
    + '</div></section>';

  const devlogSection = '<section class="section"><div class="wrap">'
    + sectionHead({ no: '[ 05 / DEVLOG ]', title: '开发日志', hint: 'BUILD NOTES' })
    + '<div class="post-list">' + posts.slice(0, 2).map((p) => '<a class="post-card" href="' + link('', 'devlog/' + p.slug) + '"><div class="post-date">' + esc(p.date) + '</div><div><h2>' + esc(p.title) + '</h2><p class="post-sum">' + esc(p.summary) + '</p><span class="post-more">READ →</span></div></a>').join('') + '</div>'
    + '<div class="related"><a href="' + link('', 'devlog') + '">全部日志 <span aria-hidden="true">→</span></a></div>'
    + '</div></section>';

  const studioSection = '<section class="section"><div class="wrap">'
    + sectionHead({ no: '[ 06 / STUDIO ]', title: '幕后工作室', hint: 'SOLO DEVELOPER' })
    + '<div class="studio-grid">'
    + '<div class="term reveal"><div class="term-bar"><i></i><i></i><i></i><span>~/lunar-flare/whoami</span></div><pre class="term-body"><span class="prompt">&gt;</span> whoami\nlunar-flare / solo developer / Godot 4.7.2 .NET + GDScript\n<span class="prompt">&gt;</span> ./run_all_tests.ps1\n<span class="ok">SUITES=' + f.suites + '  TOTAL=' + f.assertions + '  FAILSUITES=0  SMOKE_EXIT=0</span>\n<span class="dim"># measured ' + esc(f.measured_at) + ' / wall ' + f.wall_seconds + 's</span>\n<span class="prompt">&gt;</span> _</pre></div>'
    + '<div><div class="facts-mini">'
    + '<div class="fm"><b>' + f.counts.chapters + '</b><span>可玩章节</span></div>'
    + '<div class="fm"><b>' + f.counts.scripts + '</b><span>GDScript 脚本</span></div>'
    + '<div class="fm"><b>' + f.suites + '</b><span>测试套件</span></div>'
    + '<div class="fm"><b>' + numberFmt(f.assertions) + '</b><span>断言 / 0 失败</span></div>'
    + '</div><div class="related"><a href="' + link('', 'studio') + '">关于工作室 <span aria-hidden="true">→</span></a><a href="' + link('', 'studio/stack') + '">技术与架构 <span aria-hidden="true">→</span></a></div></div>'
    + '</div></div></section>';

  const downloadStrip = '<section class="section"><div class="wrap"><div class="release-card reveal">'
    + '<div><div class="release-status">[ ' + esc(releaseData.label) + ' ]</div><h2>Windows 发行包</h2><p>' + esc(releaseData.notes) + '</p></div>'
    + '<div class="release-actions"><a class="btn btn-primary" href="' + link('', 'download') + '"><span class="idx">[ 01 ]</span>查看获取</a><a class="btn btn-ghost" href="' + SITE_INFO.repo + '" target="_blank" rel="noopener"><span class="idx">[ 02 ]</span>GitHub 仓库</a></div>'
    + '</div></div></section>';

  const main = splashMarkup() + hero + pillars + chaptersSection + entries + quoteSection + gallerySection + devlogSection + studioSection + downloadStrip;
  emit('', '', '寂静的春天 / The Silent Spring：一个人的工作室，五个可玩的战棋章节。Godot 4.7.2 与 GDScript 打造的 2D 网格战棋，战棋 × Galgame 叙事，以及随时可停可续的存档。', main, {
    isHome: true,
    extraHead: '<style>' + splashCss + '</style>' + SPLASH_HEAD_SCRIPT,
  });
}
