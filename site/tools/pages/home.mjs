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
    { img: 'assets/splash/silent_spring_c.webp', w: 2880, h: 1620, alt: '残破的石拱下，风仙骑士薇斯纳与海妖少女沃雅妮莎隔着一枚工作室徽记相望，身后是风仙精灵与愚人众的群像。', title: '寂静的春天', en: 'THE SILENT SPRING', sub: 'We just define some COOOOL things.', href: 'intro' },
    { img: 'assets/gallery/fairy_village_1.webp', w: 1400, h: 902, alt: '在一切的故事开始之前，在一切的故事结束之后。妖精们的童话总是如此温柔，而至冬的雪不会。', title: '妖精村', en: 'FAIRY VILLAGE', sub: '第一章 / 雪夜里的相遇', href: 'intro/chapters/fairy-village' },
    { img: 'assets/gallery/militia_brokein.webp', w: 1400, h: 1045, alt: '这是意志与意志的对峙。五百八十六年的执念化作了不可撼动的高山。', title: '殿堂与火焰', en: 'CHAPTER 02 / 04', sub: '贝特佳勒湖战役 / 第一次军事演习 上、下', href: 'intro/chapters' },
    { img: 'assets/gallery/vesna_alter_keyart.webp', w: 1400, h: 900, alt: '“即使你变成了这副样子，我仍然能认出你啊，◼◼◼◼◼。”', title: '复仇者们', en: 'THE AVENGERS', sub: '第五章 / 中央广场的汇合', href: 'intro/chapters/avengers' },
    { img: 'assets/gallery/vodyanitsa_alignment_2.webp', w: 1400, h: 1045, alt: '她站在破旧的木箱上，如同至冬历史上最伟大的歌手，也如同接过白沙皇意志的传承人。', title: '广场上的歌声', en: 'FROST AND WINGS', sub: 'KEY VISUAL / 主视觉', href: 'intro' },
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
    + '<p class="hero-tagline">' + esc(HOME.taglineZh) + '<br>' + esc(HOME.taglineEn) + '</p>'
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
    + '<div class="story-head"><h2>雪落进妖精村的<br>那一夜</h2><p class="story-lead">至冬的雪冷得刺骨，至冬的故事从不温柔。</p></div>'
    + '<div class="story-body">'
    + '<div class="story-text"><p>肇始、高歌、行军、毁灭、燃烧、奉献、牺牲......一切都是至冬人的基因中不可缺少的一部分。无知的至冬人、徒劳的至冬人、不朽的至冬人、钢铁般的至冬人、百折不挠的至冬人——一切的一切，组成了至冬的故事。</p>'
    + '<p>历史的丰碑从来不会镌刻失败者的名字，而雪葬的坟墓会。一些成功者未必成功，而失败者也不应被历史遗忘——至冬人如此想到。</p>'
    + '<blockquote class="poem"><p>我无法寻得安宁，也无力去争斗；<br>恐惧与希望交织，燃烧又似冰封；<br>欲飞越苍穹，却陷于大地之牢；<br>拥抱整个世界，却一无所获。<br>——彼得拉克《十四行诗》</p><cite>开场诗篇 / OPENING POEM</cite></blockquote>'
    + '<a class="text-link" href="' + link('', 'intro') + '">阅读游戏介绍 <span aria-hidden="true">→</span></a></div>'
    + '<div class="story-collage">'
    + '<figure class="snap snap-a"><img src="' + asset('', 'assets/gallery/fairy_village_2.webp') + '" alt="围炉而谈是至冬人生活中最美好的时光。" width="1400" height="900" loading="lazy"><figcaption>炉火旁的人们 / 官方剧情插画</figcaption></figure>'
    + '<figure class="snap snap-b"><img src="' + asset('', 'assets/gallery/alyosha_2.webp') + '" alt="睡前读物上讲的是什么呢？是他会感兴趣的故事吗？还是我感兴趣的？" width="1400" height="900" loading="lazy"><figcaption>睡前故事 / 官方剧情插画</figcaption></figure>'
    + '<span class="snap-mark" aria-hidden="true">官方剧情插画</span>'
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
    + '<p class="sc-note">该网站数据仅供参考，以实际游戏中显示为准。</p>'
    + '<div class="sc-actions"><a class="btn btn-solid" data-c-link href="' + link('', 'intro/chapters/' + first.slug) + '">查看章节详情 <span aria-hidden="true">→</span></a><a class="btn btn-line" href="' + link('', 'intro/chapters') + '">全部章节</a></div>'
    + '</div>'
    + '<figure class="showcase-art"><img data-c-art src="' + asset('', firstArt.img) + '" alt="' + esc(firstArt.alt) + '" width="1400" height="900" loading="lazy"><figcaption>游戏内剧情插画 / IN-GAME ART</figcaption></figure>'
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
    + '<div class="cast-intro"><h2 class="cast-heading">该章节提供角色与敌人的详细信息。需注意：该网站数据仅供参考，以实际游戏中显示为准。</h2>'
    + '<p>本页面展示角色与敌人的详细信息与档案。</p>'
    + '<p>点击头像可查看详细信息（属性、技能）与描述。部分敌人在特定章节出场，可能会造成剧透：该类敌人的信息已默认隐藏。</p>'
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
    + '<div class="gp-head"><h2>游戏里用过的<br>剧情插画</h2><div><p>这里放的是游戏里用过的剧情插画和界面背景。原图都是几 MB 的 PNG 或 JPG，网页上换成了压过的 WebP。实机截图和宣传片的位置先空着，等素材齐了再补。</p><a class="text-link" href="' + link('', 'gallery') + '">进入画廊 <span aria-hidden="true">→</span></a></div></div>'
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
    + '<div class="devlog-head"><h2>开发日志</h2><div class="dv-en">BUILD NOTES</div><p>如果您是玩家，那么该页面上的信息可能不会对您有什么帮助；如果您是开发者、修复bug以制作自己的发行版，或为游戏添加新的章节/MOD，这部分内容会对您有帮助。<br>文章来自开发过程中大模型生成的文档与日志。任何大模型输出的信息都并非100%准确，请注意鉴别。</p><a class="text-link" href="' + link('', 'devlog') + '">全部日志 <span aria-hidden="true">→</span></a></div>'
    + '<div class="devlog-list">' + devlogRows + '</div>'
    + '</div></div></section>';

  // ---- studio ----
  const studioSection = '<section class="paper studio-sec" id="studio"><div class="wrap">'
    + '<div class="sec-label"><span class="sl-no">06</span><span>STUDIO / 工作室</span></div>'
    + '<div class="studio-layout">'
    + '<div class="studio-copy"><h2>在如今的时代，我们静下心，只做自己热爱的游戏。</h2>'
    + '<p>AI可以帮我们解决程序、美术甚至音乐，但解决不了作者性。一个优质的游戏本身也是优质的故事，而讲好故事，是我们致力研究的课题。</p>'
    + '<p>我们的游戏没有最优秀的程序，没有优质的手绘美术，但作为一个单人同人制作组，这是我所献出的——我所认为的——世间最美好的事物。我将这款游戏，如同献出一块璀璨而滚烫的红宝石一般，交予你。当你接过它时，你能听到我的心跳吗？</p>'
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
    + '<p>Windows 版本的可执行文件会在开发完成后公布。目前可以在<a href="https://github.com/Toasteroid/Genshin_chess/releases" target="_blank" rel="noopener">Github Releases</a>上获取正在开发中的版本。</p>'
    + '<div class="cta-actions"><a class="btn btn-solid" href="' + link('', 'download') + '">查看获取方式 <span aria-hidden="true">→</span></a><a class="btn btn-line" href="' + SITE_INFO.repo + '" target="_blank" rel="noopener">GitHub 仓库 ↗</a></div>'
    + '<div class="cta-status"><span class="status-dot" aria-hidden="true"></span>COMING SOON / WINDOWS / v0.1.0-PREVIEW SITE</div>'
    + '</div></section>';

  const main = hero + ticker + story + showcase + castSection + gallerySection + devlogSection + studioSection + download + splashMarkup();
  const extraHead = SPLASH_HEAD_SCRIPT + '<style>' + splashCss + '</style>';
  emit('', '', '我们只做用心的游戏。/ We just define some COOOOL things.', main, { isHome: true, extraHead });
}
