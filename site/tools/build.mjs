// tools/build.mjs — orchestrator (zero-dependency static generator)
import fs from 'node:fs';
import path from 'node:path';
import { SITE, DIST, SRC, facts, SITE_INFO, absUrl, esc, clean } from './lib/core.mjs';
import { buildHome } from './pages/home.mjs';
import { buildIntro, buildGameplay, buildChapters, buildChapterPages, buildCharacters, buildCharacterPages } from './pages/intro.mjs';
import { buildGallery, buildDevlog, buildDevlogPosts } from './pages/media.mjs';
import { buildDownload, buildStudio, buildStack, buildFaq, buildCredits, buildNotFound } from './pages/misc.mjs';

// fresh dist
fs.rmSync(DIST, { recursive: true, force: true });
fs.mkdirSync(DIST, { recursive: true });
fs.cpSync(path.join(SITE, 'public'), DIST, { recursive: true });
fs.mkdirSync(path.join(DIST, 'assets/css'), { recursive: true });
fs.mkdirSync(path.join(DIST, 'assets/js'), { recursive: true });
fs.copyFileSync(path.join(SRC, 'styles/tokens.css'), path.join(DIST, 'assets/css/tokens.css'));
fs.copyFileSync(path.join(SRC, 'styles/site.css'), path.join(DIST, 'assets/css/site.css'));
fs.copyFileSync(path.join(SRC, 'scripts/app.js'), path.join(DIST, 'assets/js/app.js'));

import { layout } from './lib/core.mjs';
const routes = [];
const emit = (route, title, description, main, opts = {}) => {
  const html = layout({
    route, title, description, main,
    isHome: !!opts.isHome,
    extraHead: opts.extraHead || '',
    bodyClass: opts.bodyClass || '',
    base: opts.base || '',
  });
  const out = opts.outFile ? path.join(DIST, opts.outFile) : (route === '' ? path.join(DIST, 'index.html') : path.join(DIST, route, 'index.html'));
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, html);
  if (!opts.noRoute) routes.push(route);
};

buildHome(emit);
buildIntro(emit);
buildGameplay(emit);
buildChapters(emit);
buildChapterPages(emit);
buildCharacters(emit);
buildCharacterPages(emit);
buildGallery(emit);
buildDevlog(emit);
buildDevlogPosts(emit);
buildDownload(emit);
buildStudio(emit);
buildStack(emit);
buildFaq(emit);
buildCredits(emit);
buildNotFound(emit);

// sitemap + robots
const urls = Array.from(new Set(routes)).sort((a, b) => a.localeCompare(b));
const sitemap = '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
  + urls.map((r) => '  <url><loc>' + esc(absUrl(r)) + '</loc><lastmod>' + esc(facts.build_date) + '</lastmod></url>').join('\n')
  + '\n</urlset>\n';
fs.writeFileSync(path.join(DIST, 'sitemap.xml'), sitemap);
fs.writeFileSync(path.join(DIST, 'robots.txt'), 'User-agent: *\nAllow: /\nSitemap: ' + SITE_INFO.siteUrl + 'sitemap.xml\n');
fs.writeFileSync(path.join(SITE, 'dist/routes.json'), JSON.stringify(urls, null, 2));
console.log('[build] pages', urls.length, '| sitemap written | dist=' + DIST);
