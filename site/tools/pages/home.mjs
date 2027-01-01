// pages/home.mjs — cinematic game-site homepage (Frost Cinema)
import {
  facts, chapters, galleryData, releaseData, units, unitById,
  SITE_INFO, HOME, esc, link, asset, numberFmt, splashMarkup, SPLASH_HEAD_SCRIPT,
  roleLabel, loadDevlog, SRC,
} from '../lib/core.mjs';
import { chapterArt } from '../lib/ui.mjs';
import fs from 'node:fs';
import path from 'node:path';

export function buildHome(emit) {
  const posts = loadDevlog();
  const f = facts;
  const splashCss = fs.readFileSync(path.join(SRC, 'styles/splash.css'), 'utf8');
  const playable = units.filter((u) => u.group === 'playable');
  const enemies = units.filter((u) => u.group === 'enemies');

  // ---- hero slides ----
  const slides = [
    { img: 'assets/gallery/fairy_village_1.webp', w: 1400, h: 902, alt: '雪中的妖精村，蓝发女子弯腰拥抱一个长着翅膀的男孩。', title: '妖精村', en: 'FAIRY VILLAGE', sub: '第一章 / 雪夜里的相遇', href: 'intro/chapters/fairy-village' },
    { img: 'assets/gallery/militia_brokein.webp', w: 1400, h: 1045, alt: '燃烧的殿堂中，持剑的带翼女子站在红毯前。', title: '殿堂与火焰', en: 'CHAPTER 02 / 04', sub: '贝特佳勒湖战役 / 第一次军事演习 上、下', href: 'intro/chapters' },
    { img: 'assets/gallery/vesna_alter_keyart.webp', w: 1400, h: 900, alt: '战场上，戴军帽的带翼女子举起长剑，身后是军队与燃烧的城池。', title: '复仇者们', en: 'THE AVENGERS', sub: '第五章 / 五年后的冬宫广场', href: 'intro/chapters/avengers' },
    { img: 'assets/gallery/vodyanitsa_alignment_2.webp', w: 1400, h: 1045, alt: '夕阳下的广场，蓝发歌手站在木箱上歌唱，周围是妖精与村民。', title: '寂静的春天', en: 'THE SILENT SPRING', sub: '一个人的工作室 / 五个可玩的战棋章节', href: 'intro' },
  ];
  const heroSlides = slides.map((s, i) =>
    '<figure class="hero-slide' + (i === 0 ? ' is-active' : '') + '" data-hero-slide data-title="' + esc(s.title) + '" data-en="' + esc(s.en) + '" data-sub="' + esc(s.sub) + '" data-href="' + link('', s.href) + '" aria-hidden="' + (i === 0 ? 'false' : 'true') + '">'
    + '<img src="' + asset('', s.img) + '" alt="' + esc(s.alt) + '" width="' + s.w + '" height="' + s.h + '"' + (i === 0 ? ' fetchpriority="high"' : ' loading="lazy"') + '></figure>').join('');
  const heroDots = slides.map((s, i) => '<button type="button" class="hero-dot' + (i === 0 ? ' is-active' : '') + '" data-hero-dot aria-label="第 ' + (i + 1) + ' 张主视觉：' + esc(s.title) + '"' + (i === 0 ? ' aria-current="true"' : '') + '></button>').join('');
  const hero = '<section class="hero" data-hero aria-label="主视觉">'
    + '<div class="hero-stage">' + heroSlides + '</div>'
    + '<span class="hero-veil" aria-hidden="true"></span>'
    + '<div class="wrap hero-wrap">'
    + '<div class="hero-copy">'
    + '<div class="hero-eyebrow">LUNAR-FLARE STUDIOS / SOLO DEVELOPED / GODOT 4.7.2</div>'
    + '<h1>' + esc(SITE_INFO.nameZh) + '</h1>'
    + '<div class="hero-en">THE SILENT SPRING</div>'
    + '<p class="hero-tagline">' + esc(HOME.tagline) + '</p>'
    + '<div class="hero-actions">'
    + '<a class="btn btn-solid" href="' + link('', 'intro/chapters') + '">查看五章战役 <span aria-hidden="true">→</span></a>'
    + '<a class="btn btn-line" href="' + link('', 'download') + '">获取 / 即将发布</a>'
    + '</div></div>'
    + '<div class="hero-foot">'
    + '<div class="hero-caption"><span class="hc-en" data-hero-en>' + esc(slides[0].en) + '</span>'
    + '<a class="hc-title" data-hero-link href="' + link('', slides[0].href) + '"><span data-hero-title>' + esc(slides[0].title) + '</span> <span aria-hidden="true">→</span></a>'
    + '<span class="hc-sub" data-hero-sub>' + esc(slides[0].sub) + '</span></div>'
    + '<div class="hero-controls"><button type="button" data-hero-prev aria-label="上一张主视觉">←</button><span class="hero-index" data-hero-index>01 / 0' + slides.length + '</span><button type="button" data-hero-next aria-label="下一张主视觉">→</button></div>'
    + '</div>'
    + '<div class="hero-dots">' + heroDots + '</div>'
    + '</div>'
    + '<a class="hero-scroll" href="#story">SCROLL <span aria-hidden="true">↓</span></a>'
    + '</section>';

  // ---- ticker ----
  const tick = ['SOLO STUDIO', 'GODOT 4.7.2', f.counts.chapters + ' CHAPTERS PLAYABLE', f.counts.units + ' UNITS', f.counts.skills + ' SKILLS', f.counts.maps + ' MAPS', f.suites + ' TEST SUITES', numberFmt(f.assertions) + ' ASSERTIONS', '0 FAIL', 'MEASURED ' + f.measured_at];
  const tickHtml = tick.map((t) => '<span>' + esc(t) + '</span>').join('<i aria-hidden="true">/</i>');
  const ticker = '<div class="ticker" aria-label="项目速览"><div class="ticker-track"><div class="ticker-group">' + tickHtml + '</div><div class="ticker-group" aria-hidden="true">' + tickHtml + '</div></div></div>';

  // ---- story section ----
  const story = '<section class="paper story-sec" id="story"><div class="wrap">'
    + '<div class="sec-label"><span class="sl-no">01</span><span>STORY / 故事</span></div>'
    + '<div class="story-head"><h2>雪落进妖精村的<br>那一夜</h2><p class="story-lead">在妖精村的雪夜里，阿廖沙与沃雅妮莎相遇。五年之后，战火从贝特佳勒湖一路烧到冬宫的中央广场。五个可玩的战棋章节，把一段关于守护、背叛与复仇的故事，放进一张张可以反复重开的棋盘。</p></div>'
    + '<div class="story-body">'
    + '<div class="story-text"><p>这是一个关于「寂静的春天」的故事。它从一场教学开始，穿过湖畔的营救、两次军事演习，最后抵达复仇者们的决战。每一章都由地图、遭遇、剧本与可操作角色组成，既可以一路推进，也可以在失败后重新布阵。</p>'
    + '<p>战斗之外，角色在棋盘上说话、在战前与战后留下台词；叙事与战棋共用同一张舞台。你不需要在对话与棋盘之间来回切换，它们本来就发生在同一个地方。</p>'
    + '<blockquote class="poem"><p>我无法寻得安宁，也无力去争斗；<br>恐惧与希望交织，燃烧又似冰封；<br>欲飞越苍穹，却陷于大地之牢；<br>拥抱整个世界，却一无所获。</p><cite>开场诗篇 / OPENING POEM</cite></blockquote>'
    + '<a class="text-link" href="' + link('', 'intro') + '">阅读游戏介绍 <span aria-hidden="true">→</span></a></div>'
    + '<div class="story-collage">'
    + '<figure class="snap snap-a"><img src="' + asset('', 'assets/gallery/fairy_village_2.webp') + '" alt="木屋里，蓝发妖精们与村民围在炉火旁交谈。" width="1400" height="900" loading="lazy"><figcaption>炉火旁的人们 / 官方剧情插画</figcaption></figure>'
    + '<figure class="snap snap-b"><img src="' + asset('', 'assets/gallery/alyosha_2.webp') + '" alt="木屋卧室里，蓝发女子坐在床边给男孩读书。" width="1400" height="900" loading="lazy"><figcaption>睡前故事 / 官方剧情插画</figcaption></figure>'
    + '<span class="snap-mark" aria-hidden="true">ART FROM THE GAME</span>'
    + '</div></div></div></section>';

  // ---- chapter showcase ----
  const first = chapters[0];
  const firstArt = chapterArt(first.slug);
  const tabs = chapters.map((c, i) => {
    const art = chapterArt(c.slug);
    return '<button type="button" class="ct-tab' + (i === 0 ? ' is-active' : '') + '" data-chapter-tab aria-pressed="' + (i === 0 ? 'true' : 'false') + '"'
      + ' data-num="' + String(c.index).padStart(2, '0') + '" data-title="' + esc(c.title) + '" data-en="' + esc(c.en) + '" data-desc="' + esc(c.description) + '"'
      + ' data-kind="' + esc(c.kindZh + ' / ' + c.kindEn) + '" data-size="' + c.size.w + '×' + c.size.h + '" data-waves="' + c.waves + ' WAVES" data-diff="' + esc(c.difficultyLabel) + '"'
      + ' data-href="' + link('', 'intro/chapters/' + c.slug) + '" data-img="' + asset('', art.img) + '" data-imgalt="' + esc(art.alt) + '">'
      + '<span class="ct-num">' + String(c.index).padStart(2, '0') + '</span><span class="ct-title">' + esc(c.title) + '</span></button>';
  }).join('');
  const showcase = '<section class="dark showcase-sec" id="chapters" data-showcase><div class="wrap">'
    + '<div class="sec-label"><span class="sl-no">02</span><span>CHAPTERS / 五章战役</span></div>'
    + '<div class="showcase">'
    + '<div class="showcase-copy">'
    + '<div class="sc-num" data-c-num>01</div>'
    + '<div class="sc-kicker"><span data-c-kind>' + esc(first.kindZh + ' / ' + first.kindEn) + '</span></div>'
    + '<h2 data-c-title>' + esc(first.title) + '</h2>'
    + '<div class="sc-en" data-c-en>' + esc(first.en) + '</div>'
    + '<p class="sc-desc" data-c-desc>' + esc(first.description) + '</p>'
    + '<div class="sc-meta"><span data-c-size>' + first.size.w + '×' + first.size.h + '</span><span data-c-waves>' + first.waves + ' WAVES</span><span data-c-diff>' + esc(first.difficultyLabel) + '</span></div>'
    + '<div class="sc-actions"><a class="btn btn-solid" data-c-link href="' + link('', 'intro/chapters/' + first.slug) + '">查看章节详情 <span aria-hidden="true">→</span></a><a class="btn btn-line" href="' + link('', 'intro/chapters') + '">全部章节</a></div>'
    + '</div>'
    + '<figure class="showcase-art"><img data-c-art src="' + asset('', firstArt.img) + '" alt="' + esc(firstArt.alt) + '" width="1400" height="900" loading="lazy"><figcaption>OFFICIAL STORY ART / CHAPTER 01</figcaption></figure>'
    + '<div class="showcase-tabs" role="group" aria-label="选择章节">' + tabs + '</div>'
    + '</div></div></section>';

  // ---- cast ----
  const castIds = ['vodyanitsa', 'vesna', 'alyosha', 'maxim'];
  const cast = castIds.map((id) => unitById[id]).filter(Boolean);
  const castCards = cast.map((u, i) => '<a class="cast-card cast-' + (i + 1) + '" href="' + link('', 'intro/characters/' + u.id) + '">'
    + '<span class="cast-media"><img src="' + asset('', u.avatar) + '" alt="' + esc(u.displayName) + ' 头像" width="420" height="420" loading="lazy"></span>'
    + '<span class="cast-info"><span class="cast-role">' + esc(roleLabel(u.role) || '可操作角色') + '</span><span class="cast-name">' + esc(u.displayName) + '</span><span class="cast-en">' + esc(u.nameEn) + '</span></span></a>').join('');
  const castSection = '<section class="paper cast-sec" id="cast"><div class="wrap">'
    + '<div class="sec-label"><span class="sl-no">03</span><span>CHARACTERS / 群像</span></div>'
    + '<div class="cast-layout">'
    + '<div class="cast-intro"><h2>他们，<br>走上同一张棋盘。</h2>'
    + '<p>' + playable.length + ' 位可操作角色与 ' + enemies.length + ' 类敌人，每一条图鉴都有独立档案：属性、技能、被动与登场章节。</p>'
    + '<p>从妖精村的雪夜到冬宫的广场，他们随着章节逐一登场，也随着你的每次布阵改变结局。</p>'
    + '<div class="cast-facts"><span><b>' + playable.length + '</b> 可操作角色</span><span><b>' + enemies.length + '</b> 敌人档案</span><span><b>' + f.counts.skills + '</b> 技能定义</span></div>'
    + '<a class="text-link" href="' + link('', 'intro/characters') + '">查看全部档案 <span aria-hidden="true">→</span></a></div>'
    + '<div class="cast-grid">' + castCards + '</div>'
    + '</div></div></section>';

  // ---- gallery preview ----
  const galleryIds = ['g-vesna-alter', 'g-fairy-village', 'g-alyosha-2', 'g-vodyanitsa-novel'];
  const gLookup = Object.fromEntries(galleryData.items.map((g) => [g.id, g]));
  const gp = galleryIds.map((id) => gLookup[id]).filter((g) => g && g.status === 'ready').map((g, i) =>
    '<figure class="gallery-item gp-' + (i + 1) + '"><div class="gallery-media"><img src="' + asset('', g.src) + '" alt="' + esc(g.alt) + '" width="' + g.width + '" height="' + g.height + '" loading="lazy"></div>'
    + '<figcaption class="gallery-cap"><span class="cap-zh">' + esc(g.caption) + '</span><span class="cap-en">' + esc(g.meta) + '</span></figcaption></figure>').join('');
  const gallerySection = '<section class="paper gallery-sec" id="gallery-preview"><div class="wrap">'
    + '<div class="sec-label"><span class="sl-no">04</span><span>GALLERY / 画廊</span></div>'
    + '<div class="gp-head"><h2>官方插画与<br>游戏画面</h2><div><p>项目自有的剧情插画与界面背景，已做 WebP 与尺寸优化。实机截图与宣传影像将在正式素材到位后补入。</p><a class="text-link" href="' + link('', 'gallery') + '">进入画廊 <span aria-hidden="true">→</span></a></div></div>'
    + '<div class="gp-grid">' + gp + '</div>'
    + '</div></section>';

  // ---- devlog ----
  const devlogRows = posts.slice(0, 3).map((p) => '<a class="devlog-row" href="' + link('', 'devlog/' + p.slug) + '">'
    + '<span class="dr-date">' + esc(p.date) + '</span>'
    + '<span class="dr-body"><span class="dr-title">' + esc(p.title) + '</span><span class="dr-sum">' + esc(p.summary) + '</span>'
    + '<span class="dr-tags">' + p.tags.map((t) => '<span class="chip">' + esc(t) + '</span>').join('') + '</span></span>'
    + '<span class="dr-go" aria-hidden="true">→</span></a>').join('');
  const devlogSection = '<section class="dark devlog-sec" id="devlog"><div class="wrap">'
    + '<div class="sec-label"><span class="sl-no">05</span><span>DEVLOG / 开发日志</span></div>'
    + '<div class="devlog-layout">'
    + '<div class="devlog-head"><h2>开发日志</h2><div class="dv-en">BUILD NOTES</div><p>一个人的工作室如何把五个章节做出来，以及中途踩过与堵住的坑。文章按日期倒序排列。</p><a class="text-link" href="' + link('', 'devlog') + '">全部日志 <span aria-hidden="true">→</span></a></div>'
    + '<div class="devlog-list">' + devlogRows + '</div>'
    + '</div></div></section>';

  // ---- studio ----
  const studioSection = '<section class="paper studio-sec" id="studio"><div class="wrap">'
    + '<div class="sec-label"><span class="sl-no">06</span><span>STUDIO / 工作室</span></div>'
    + '<div class="studio-layout">'
    + '<div class="studio-copy"><h2>一个人的工作室，<br>五个章节的工程。</h2>'
    + '<p>Lunar-Flare Studios 由一位开发者完成设计、程序、美术统筹、文本与测试。这个站点与游戏本身一样，所有关键数据都在构建期从仓库生成。</p>'
    + '<p>不是概念稿：五个章节已经可以从头玩到尾。每一次提交都跑过测试、守卫与对拍，数字写在右侧，也写在页脚。</p>'
    + '<a class="text-link" href="' + link('', 'studio') + '">关于工作室 <span aria-hidden="true">→</span></a></div>'
    + '<div class="studio-nums">'
    + '<div class="sn"><b>' + f.counts.chapters + '</b><span>可玩章节 / CHAPTERS</span></div>'
    + '<div class="sn"><b>' + f.suites + '</b><span>测试套件 / SUITES</span></div>'
    + '<div class="sn"><b>' + numberFmt(f.assertions) + '</b><span>断言 / ASSERTIONS</span></div>'
    + '<div class="sn sn-ok"><b>0</b><span>失败 / FAILURES</span></div>'
    + '<div class="sn"><b>' + f.counts.scripts + '</b><span>GDScript 脚本</span></div>'
    + '<div class="sn"><b>' + f.counts.units + '</b><span>单位配置 / UNITS</span></div>'
    + '<div class="sn"><b>' + f.counts.skills + '</b><span>技能定义 / SKILLS</span></div>'
    + '<div class="sn"><b>' + f.counts.maps + '</b><span>地图 JSON / MAPS</span></div>'
    + '</div></div>'
    + '<div class="studio-note">MEASURED ' + esc(f.measured_at) + ' / WALL ' + f.wall_seconds + 'S / ARCH_GUARD + FRESH_GUARD + COMMIT_GUARD PASS / SMOKE EXIT 0</div>'
    + '</div></section>';

  // ---- download CTA ----
  const download = '<section class="cta-sec" id="download-cta">'
    + '<img class="cta-bg" src="' + asset('', 'assets/gallery/fairy_village_1.webp') + '" alt="" width="1400" height="902" loading="lazy">'
    + '<span class="cta-veil" aria-hidden="true"></span>'
    + '<div class="wrap cta-inner">'
    + '<div class="sec-label"><span class="sl-no">07</span><span>DOWNLOAD / 获取</span></div>'
    + '<h2>获取</h2><div class="cta-en">GET THE GAME</div>'
    + '<p>Windows 版仍在准备中。发行包、发布日期与系统需求会在确认后公布；源码与开发进度已在 GitHub 公开。</p>'
    + '<div class="cta-actions"><a class="btn btn-solid" href="' + link('', 'download') + '">查看获取方式 <span aria-hidden="true">→</span></a><a class="btn btn-line" href="' + SITE_INFO.repo + '" target="_blank" rel="noopener">GitHub 仓库 ↗</a></div>'
    + '<div class="cta-status"><span class="status-dot" aria-hidden="true"></span>COMING SOON / WINDOWS / v0.1.0-PREVIEW SITE</div>'
    + '</div></section>';

  const main = hero + ticker + story + showcase + castSection + gallerySection + devlogSection + studioSection + download + splashMarkup();
  const extraHead = SPLASH_HEAD_SCRIPT + '<style>' + splashCss + '</style>';
  emit('', '首页', '《寂静的春天 / The Silent Spring》官方网站：一个人的工作室，五个可玩的战棋章节。剧情、章节、角色档案、画廊与开发日志。', main, { isHome: true, extraHead });
}
