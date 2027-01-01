// pages/intro.mjs — intro overview, gameplay, chapters, characters
import {
  facts, chapters, chapterBySlug, units, unitById, INTRO, GAMEPLAY,
  esc, link, asset, numberFmt, breadcrumbs, subnav, pageHeader, sectionHead, placeholder, relatedLinks,
  primaryChapterClear, roleLabel, elementLabel, clean, cnNum,
} from '../lib/core.mjs';
import { chapterRow, unitCard, spoilerBlock, blockHead, statStrip, placeholderFigure, chapterArt } from '../lib/ui.mjs';

export function buildIntro(emit) {
  const route = 'intro';
  const strip = statStrip([
    { value: facts.counts.chapters, label: '可玩章节', en: 'CHAPTERS' },
    { value: facts.counts.units, label: '单位配置', en: 'UNITS' },
    { value: facts.counts.skills, label: '技能定义', en: 'SKILLS' },
    { value: facts.counts.maps, label: '地图 JSON', en: 'MAPS' },
    { value: facts.suites, label: '测试套件', en: 'TEST SUITES' },
    { value: numberFmt(facts.assertions), label: '断言 / 0 失败', en: 'ASSERTIONS', cls: 'ok' },
  ]);
  const blocks = INTRO.blocks.map((b) => '<section class="block reveal" id="' + esc(b.id) + '">' + blockHead(b.no, b.title, b.en) + b.html + '</section>').join('');
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '游戏介绍' }])
    + pageHeader({ eyebrow: '01 // GAME OVERVIEW', title: '游戏介绍', sub: 'THE SILENT SPRING / OVERVIEW', summary: INTRO.lead, meta: INTRO.meta, image: asset(route, 'assets/gallery/fairy_village_1.webp'), imageAlt: '雪中的妖精村，蓝发女子拥抱长着翅膀的男孩。', imageCaption: '妖精村 / 第一章' })
    + subnav(route)
    + '<div style="height: 26px;"></div>'
    + strip
    + '<div style="height: 30px;"></div>'
    + blocks
    + '<div class="note-date">数据来源：campaign.json / content_manifest.json / game/data 目录构建期生成。测量日期 ' + esc(facts.measured_at) + '。</div>'
    + relatedLinks(route, [['玩法与系统', 'intro/gameplay'], ['章节索引', 'intro/chapters'], ['角色与敌人', 'intro/characters'], ['幕后工作室', 'studio']])
    + '</div>';
  emit(route, '游戏介绍', '肇始、高歌、行军、毁灭、燃烧、奉献、牺牲......一切都是至冬人的基因中不可缺少的一部分。无知的至冬人、徒劳的至冬人、不朽的至冬人、钢铁般的至冬人、百折不挠的至冬人——一切的一切，组成了至冬的故事。', main);
}

export function buildGameplay(emit) {
  const route = 'intro/gameplay';
  const toc = '<aside class="detail-aside"><div class="aside-sticky">'
    + '<div class="toc-panel"><h3>本页目录 / ON THIS PAGE</h3><ul class="toc-list">'
    + GAMEPLAY.sections.map((s) => '<li><a href="#' + esc(s.id) + '"><span class="n">' + esc(s.no) + '</span>' + esc(s.title) + '</a></li>').join('')
    + '</ul></div>'
    + '<div class="aside-box"><h3>相关 / RELATED</h3><div class="related" style="margin-top:0;">'
    + '<a href="' + link(route, 'intro/chapters') + '">章节索引</a><a href="' + link(route, 'intro/characters') + '">角色与敌人</a><a href="' + link(route, 'studio/stack') + '">技术与架构</a>'
    + '</div></div></div></aside>';
  const body = GAMEPLAY.sections.map((s) => '<section class="block reveal" id="' + esc(s.id) + '">' + blockHead(s.no, s.title, s.en) + s.html + '</section>').join('');
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '游戏介绍', route: 'intro' }, { label: '玩法与系统' }])
    + pageHeader({ eyebrow: '02 // GAMEPLAY AND SYSTEMS', title: '玩法与系统', sub: 'RULES, DICE AND CHAINS', summary: '本游戏的主要玩法与系统由十个部分组成，分别为：回合与行动经济、开火链、掩体与探身、回合外反应、Hediff、技能、关卡结束条件、存档与暂停、操作方式、数据驱动与可复现。' })
    + subnav(route)
    + '<div style="height: 20px;"></div>'
    + '<div class="detail-grid"><div class="detail-main">' + body + '<div class="note-date">规则细节以游戏内当前版本为准。数据与规则来源：doc/战斗部分专题/战棋战斗机制.md、ARCHITECTURE.md、README.md。</div>' + relatedLinks(route, [['角色与敌人', 'intro/characters'], ['章节索引', 'intro/chapters'], ['获取', 'download']]) + '</div>' + toc + '</div>'
    + '</div>';
  emit(route, '玩法与系统', '《寂静的春天》玩法与系统：AP 与行动轴、开火链、格子掩体与探身、行动栈与反应、Hediff、技能、结束条件、存档与操作。', main);
}

export function buildChapters(emit) {
  const route = 'intro/chapters';
  const routeMap = '<div class="toc-panel" style="margin-bottom: 26px;"><h3>主线路线 / MAIN ROUTE</h3>'
    + '<div class="mono" style="font-size:12px; color: var(--star-1); line-height:2;">' + chapters.map((c) => String(c.index).padStart(2, '0') + ' ' + esc(c.title)).join('  →  ') + '</div>'
    + '<div class="chip-row" style="margin-top: 12px;"><span class="chip signal">沃雅妮莎线——' + chapters.filter((c) => c.line === 'vodyanitsa').length + ' 章已实装</span><span class="chip">薇斯纳线——框架预留</span><span class="chip">奥黛塔线——框架预留</span></div>'
    + '<p class="small muted" style="margin: 10px 0 0;">前一章通关后解锁下一章。两条预留线的关卡内容尚未公开。</p></div>';
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '游戏介绍', route: 'intro' }, { label: '章节' }])
    + pageHeader({ eyebrow: '03 // CHAPTER INDEX', title: '章节索引', sub: 'PLAYABLE CHAPTERS', summary: '本章节主要介绍游戏内的可玩关卡。', image: asset(route, 'assets/gallery/vesna_alter_keyart.webp'), imageAlt: '战场上，戴军帽的带翼女子举起长剑，身后是军队与燃烧的城池。', imageCaption: cnNum(chapters.length) + '章战役 / 从妖精村到冬宫' })
    + subnav(route)
    + '<div style="height: 20px;"></div>'
    + routeMap
    + '<div class="chapter-index">' + chapters.map((c) => chapterRow(route, c)).join('') + '</div>'
    + '<div class="note-date">章节数据来源：game/data/campaign/campaign.json、content_manifest.json 与 data/maps 关卡 JSON。涉及剧透的章节内容默认折叠。</div>'
    + relatedLinks(route, [['角色与敌人', 'intro/characters'], ['玩法与系统', 'intro/gameplay'], ['画廊', 'gallery']])
    + '</div>';
  emit(route, '章节索引', '《寂静的春天》' + cnNum(chapters.length) + '个可玩章节：' + chapters.map((c) => c.title).join('、') + '。含类型、地图尺寸、难度与登场角色。', main);
}

function enemyChips(route, c) {
  if (!c.enemyIds.length) return '<p class="small muted">本关没有可枚举的敌人单位。</p>';
  return '<div class="chip-row">' + c.enemyIds.map((id) => {
    const u = unitById[id];
    if (u) return '<a class="chip" href="' + link(route, 'intro/characters/' + u.id) + '">' + esc(u.displayName) + '</a>';
    return '<span class="chip">' + esc(id) + '</span>';
  }).join('') + '</div>';
}

export function buildChapterPages(emit) {
  chapters.forEach((c, idx) => {
    const route = 'intro/chapters/' + c.slug;
    const title = c.title;
    const meta = [
      ['类型', c.kindZh],
      ['地图', c.size.w + '×' + c.size.h],
      ['难度', c.difficultyLabel],
      ['波次', String(c.waves)],
      ['剧本', c.scriptChapters + ' 段'],
    ];
    const stats = statStrip([
      { value: c.size.w + '×' + c.size.h, label: '地图尺寸', en: 'MAP' },
      { value: String(c.waves), label: '波次', en: 'WAVES' },
      { value: String(c.scriptChapters), label: '剧本段落', en: 'SCRIPT PARTS' },
      { value: String(c.requiredUnits.length), label: '可操作角色', en: 'CAST' },
      { value: c.difficultyLabel, label: '难度', en: c.difficultyEn },
    ]);
    const art = chapterArt(c);
    const chapterLabel = c.chapterLabel || ('第' + c.index + '章');
    const storyHtml = '<p>' + esc(c.description) + '</p>' + (c.tagline ? '<p class="muted">' + esc(c.tagline) + '</p>' : '');
    const highlightsHtml = (Array.isArray(c.highlights) && c.highlights.length)
      ? '<ul class="feature-list">' + c.highlights.map((h) => '<li>' + esc(h) + '</li>').join('') + '</ul>'
      : '';
    const rulesHtml = '<p>结束条件：<strong>' + esc(primaryChapterClear(c)) + '</strong> <span class="mono small muted">' + esc(c.clearType) + (c.clear.gate ? ' / gate ' + esc(c.clear.gate) : '') + '</span></p>' + highlightsHtml;
    const rosterPlayable = '<div class="unit-grid">' + c.requiredUnits.map((r) => {
      const u = unitById[r.id];
      return u ? unitCard(route, u, { tagList: '' }) : '<span class="chip">' + esc(r.name) + '</span>';
    }).join('') + '</div>';
    const rosterEnemy = '<h3 style="margin: 22px 0 10px; font-size: 16px;">登场敌人</h3>' + enemyChips(route, c);
    const shots = (c.screenshots || []).map((shot) => {
      if (shot.img) {
        return '<figure class="gallery-item reveal"><div class="gallery-media"><img src="' + asset(route, shot.img) + '" alt="' + esc(shot.alt || shot.caption) + '" width="' + (shot.width || 1400) + '" height="' + (shot.height || 900) + '" loading="lazy"></div>'
          + '<figcaption class="gallery-cap"><span class="cap-zh">' + esc(shot.caption) + '</span><span class="cap-en">' + esc(shot.meta) + '</span></figcaption></figure>';
      }
      return placeholderFigure(shot.id, shot.caption, shot.meta, '16 / 9');
    }).join('');
    const shotsBlock = '<div class="gallery-grid" style="grid-template-columns: repeat(2, minmax(0, 1fr));">' + shots + '</div>';
    const aside = '<aside class="detail-aside"><div class="aside-sticky">'
      + '<div class="toc-panel"><h3>本页目录 / ON THIS PAGE</h3><ul class="toc-list">'
      + '<li><a href="#story"><span class="n">01</span>故事梗概</a></li>'
      + '<li><a href="#rules"><span class="n">02</span>规则与要点</a></li>'
      + '<li><a href="#roster"><span class="n">03</span>登场角色</a></li>'
      + '<li><a href="#shots"><span class="n">04</span>画面</a></li>'
      + '</ul></div>'
      + '<div class="aside-box"><h3>章节信息 / INFO</h3><dl class="small" style="margin:0; display:grid; grid-template-columns:auto 1fr; gap:6px 10px;">'
      + '<dt class="mono muted">卷</dt><dd style="margin:0;">' + esc(c.volume || '—') + '</dd>'
      + '<dt class="mono muted">关卡 ID</dt><dd class="mono" style="margin:0; word-break:break-all;">' + esc(c.levelId) + '</dd>'
      + '<dt class="mono muted">角色线</dt><dd style="margin:0;">' + esc(c.lineName || '—') + '</dd>'
      + '<dt class="mono muted">需要角色</dt><dd style="margin:0;">' + c.requiredUnits.length + ' 名</dd>'
      + '</dl></div>'
      + '<div class="aside-box"><h3>相关 / RELATED</h3><div class="related" style="margin-top:0;">'
      + '<a href="' + link(route, 'intro/chapters') + '">章节索引</a><a href="' + link(route, 'intro/characters') + '">角色与敌人</a><a href="' + link(route, 'gallery') + '">画廊</a>'
      + '</div></div></div></aside>';
    let body;
    if (c.spoiler) {
      const spoilerSummary = '含' + chapterLabel + '剧透：剧情梗概、规则亮点' + (c.hasBoss ? '、BOSS 与登场敌人' : '与登场敌人') + '。点击展开查看。';
      const wrapped = spoilerBlock(spoilerSummary, '<h3 style="margin-top:0;">STORY</h3>' + storyHtml + '<h3>规则与要点</h3>' + rulesHtml + rosterEnemy);
      body = '<div class="callout"><b>剧透提示</b> 本页涉及' + chapterLabel + '的剧情' + (c.hasBoss ? '、BOSS 与部分登场角色' : '与部分登场角色') + '，相关内容默认折叠。</div>'
        + '<section class="block reveal" id="story">' + blockHead('01', '故事与剧透内容', 'STORY / SPOILER') + wrapped + '</section>'
        + '<section class="block reveal" id="rules">' + blockHead('02', '规则与要点', 'RULES') + '<p>' + chapterLabel + '的地图、可操作角色、敌人与规则细节在下方剧透折叠中。</p></section>'
        + '<section class="block reveal" id="roster">' + blockHead('03', '可操作角色', 'PLAYABLE CAST') + rosterPlayable + '</section>'
        + '<section class="block reveal" id="shots">' + blockHead('04', '画面', 'SCREENS') + shotsBlock + '</section>';
    } else {
      body = '<section class="block reveal" id="story">' + blockHead('01', '故事梗概', 'STORY') + storyHtml + '</section>'
        + '<section class="block reveal" id="rules">' + blockHead('02', '规则与要点', 'RULES') + rulesHtml + '</section>'
        + '<section class="block reveal" id="roster">' + blockHead('03', '登场角色', 'ROSTER') + rosterPlayable + rosterEnemy + '</section>'
        + '<section class="block reveal" id="shots">' + blockHead('04', '画面', 'SCREENS') + shotsBlock + '</section>';
    }
    const prev = idx > 0 ? chapters[idx - 1] : null;
    const next = idx < chapters.length - 1 ? chapters[idx + 1] : null;
    const pager = '<div class="pager">'
      + (prev ? '<a href="' + link(route, 'intro/chapters/' + prev.slug) + '"><span class="lab">PREV CHAPTER</span><span>' + esc(prev.title) + '</span></a>' : '<span class="empty"></span>')
      + (next ? '<a class="next" href="' + link(route, 'intro/chapters/' + next.slug) + '"><span class="lab">NEXT CHAPTER</span><span>' + esc(next.title) + '</span></a>' : '<span class="empty"></span>')
      + '</div>';
    const main = '<div class="wrap">'
      + breadcrumbs(route, [{ label: '游戏介绍', route: 'intro' }, { label: '章节', route: 'intro/chapters' }, { label: title }])
      + pageHeader({ eyebrow: 'VOL.' + String(c.index).padStart(2, '0') + ' / CHAPTER', title, sub: c.en, summary: c.tagline || '', meta, image: asset(route, art.img), imageAlt: art.alt, imageCaption: title + ' / 官方剧情插画' })
      + subnav(route)
      + '<div style="height: 18px;"></div>'
      + stats
      + '<div style="height: 28px;"></div>'
      + '<div class="detail-grid"><div class="detail-main">' + body + pager
      + ((c.screenshots || []).some((shot) => !shot.img) ? '<div class="note-date">画面与截图位置在正式素材到位前使用占位符。</div>' : '')
      + relatedLinks(route, [['玩法与系统', 'intro/gameplay'], ['角色与敌人', 'intro/characters'], ['章节索引', 'intro/chapters']]) + '</div>' + aside + '</div>'
      + '</div>';
    emit(route, title, '《寂静的春天》第 ' + c.index + ' 章：' + title + '。类型：' + c.kindZh + '，地图 ' + c.size.w + '×' + c.size.h + '，难度：' + c.difficultyLabel + '。', main);
  });
}

export function buildCharacters(emit) {
  const route = 'intro/characters';
  const playable = units.filter((u) => u.group === 'playable');
  const enemies = units.filter((u) => u.group === 'enemies');
  const strip = statStrip([
    { value: playable.length, label: '可操作角色', en: 'PLAYABLE' },
    { value: enemies.length, label: '敌人', en: 'ENEMIES' },
    { value: units.length, label: '图鉴条目', en: 'CODEX ENTRIES' },
    { value: facts.counts.units, label: '全部单位配置', en: 'ALL UNITS' },
    { value: facts.counts.skills, label: '技能定义', en: 'SKILLS' },
  ]);
  const filters = '<div class="filter-bar" role="group" aria-label="按分组筛选">'
    + '<button class="btn-filter active" type="button" data-filter="all">全部 / ALL</button>'
    + '<button class="btn-filter" type="button" data-filter="playable">可操作角色 / PLAYABLE</button>'
    + '<button class="btn-filter" type="button" data-filter="enemies">敌人 / ENEMIES</button>'
    + '</div>';
  const grid = (list, tag) => '<div class="unit-grid">' + list.map((u) => unitCard(route, u, { tagList: tag })).join('') + '</div>';
  const body = '<div data-filter-group>'
    + filters
    + '<h2 class="unit-group-title">可操作角色 <span>' + playable.length + ' ENTRIES</span></h2>' + grid(playable, 'playable')
    + '<h2 class="unit-group-title">敌人 <span>' + enemies.length + ' ENTRIES</span></h2>' + grid(enemies, 'enemies')
    + '</div>';
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '游戏介绍', route: 'intro' }, { label: '角色与敌人' }])
    + pageHeader({ eyebrow: '04 // ROSTER', title: '角色与敌人', sub: 'PLAYABLE CAST AND ENEMIES', summary: '本章节包含游戏内截止当前开发进度的图鉴。具体信息以游戏内为准。', image: asset(route, 'assets/gallery/vodyanitsa_alignment_2.webp'), imageAlt: '夕阳下的广场，蓝发歌手站在木箱上歌唱，周围是妖精与村民。', imageCaption: '群像 / 可操作角色与敌人档案' })
    + subnav(route)
    + '<div style="height: 20px;"></div>'
    + strip
    + '<div style="height: 28px;"></div>'
    + body
    + '<div class="note-date">图鉴口径与游戏内一致；可操作角色名单由关卡派生。另有 ' + (facts.counts.units - units.length) + ' 个未收录单位（训练假人、部分 NPC 等）不在本索引生成档案。数据统计于 ' + esc(facts.measured_at) + '。</div>'
    + relatedLinks(route, [['章节索引', 'intro/chapters'], ['玩法与系统', 'intro/gameplay'], ['幕后工作室', 'studio']])
    + '</div>';
  emit(route, '角色与敌人', '《寂静的春天》角色与敌人档案索引：可操作角色、敌人、技能与出现章节。', main);
}

function skillRow(s) {
  const kind = String(s.kind || 'active').toUpperCase();
  const meta = [kind];
  if (s.ap !== null && s.ap !== undefined) meta.push('AP ' + (Array.isArray(s.ap) ? s.ap.join(' 或 ') : s.ap));
  if (s.cd !== null && s.cd !== undefined) meta.push('CD ' + (Array.isArray(s.cd) ? s.cd.join(' 或 ') : s.cd));
  if (s.end_turn) meta.push('END TURN');
  return '<div class="skill-row"><div class="skill-head"><span class="skill-name">' + esc(s.name || s.id) + '</span><span class="skill-meta">' + esc(meta.join(' / ')) + '</span></div>'
    + (s.description ? '<p class="skill-desc">' + esc(s.description) + '</p>' : '')
    + (s.quote ? '<p class="skill-quote">' + esc(s.quote) + '</p>' : '') + '</div>';
}

export function buildCharacterPages(emit) {
  units.forEach((u, idx) => {
    const route = 'intro/characters/' + u.id;
    const meta = [
      ['分类', u.group === 'playable' ? '可操作角色' : '敌人'],
      ['定位', roleLabel(u.role) || '—'],
      ['位阶', u.rank || 'Normal'],
      ['卷', u.volume || 'shared'],
    ];
    if (u.element) meta.splice(2, 0, ['元素', elementLabel(u.element)]);
    const profile = '<aside class="detail-aside"><div class="aside-sticky">'
      + '<div class="profile-card">'
      + (u.avatar ? '<img src="' + asset(route, u.avatar) + '" alt="' + esc(u.displayName) + ' 头像" width="192" height="192">' : '<span class="ph-what">NO IMAGE</span>')
      + '<div><div class="p-name">' + esc(u.displayName) + '</div><div class="p-en">' + esc(u.nameEn) + '</div></div>'
      + '<dl>'
      + '<dt>分类</dt><dd>' + (u.group === 'playable' ? '可操作角色' : '敌人') + '</dd>'
      + '<dt>定位</dt><dd>' + esc(roleLabel(u.role) || '—') + '</dd>'
      + (u.element ? '<dt>元素</dt><dd>' + esc(elementLabel(u.element)) + '</dd>' : '')
      + '<dt>位阶</dt><dd>' + esc(u.rank || 'Normal') + '</dd>'
      + '<dt>所属</dt><dd>' + esc(u.volume || 'shared') + '</dd>'
      + '<dt>技能</dt><dd>' + u.skills.length + '</dd>'
      + '<dt>反应</dt><dd>' + u.reactions.length + '</dd>'
      + '</dl>'
      + (u.spoiler ? '<span class="badge-spoiler">含第五章剧透</span>' : '')
      + '</div>'
      + '<div class="aside-box"><h3>相关 / RELATED</h3><div class="related" style="margin-top:0;"><a href="' + link(route, 'intro/characters') + '">全部档案</a><a href="' + link(route, 'intro/chapters') + '">章节索引</a></div></div>'
      + '</div></aside>';
    const statEntries = Object.entries(u.level1 || {});
    const statsHtml = statEntries.length
      ? '<div class="stats-grid">' + statEntries.map(([k, v]) => '<div class="sg"><div class="k">' + esc(String(k).toUpperCase()) + '</div><div class="v">' + esc(String(v)) + '</div></div>').join('') + '</div>'
      : '<p class="small muted">该单位没有可展示的基础属性数据。</p>';
    const skillsHtml = u.skills.length ? '<div class="skill-list">' + u.skills.map(skillRow).join('') + '</div>' : '<p class="small muted">没有登记主动技能。</p>';
    const reactionsHtml = u.reactions.length
      ? '<div class="skill-list">' + u.reactions.map((r) => '<div class="skill-row"><div class="skill-head"><span class="skill-name">' + esc(r.label) + '</span><span class="skill-meta">PASSIVE / REACTION</span></div>' + (r.description ? '<p class="skill-desc">' + esc(r.description) + '</p>' : '') + '</div>').join('') + '</div>'
      : '';
    const chaptersHtml = u.chapterSlugs.length
      ? '<div class="related">' + u.chapterSlugs.map((slug) => {
          const c = chapterBySlug[slug];
          return c ? '<a href="' + link(route, 'intro/chapters/' + c.slug) + '">' + esc(c.title) + ' <span aria-hidden="true">→</span></a>' : '';
        }).join('') + '</div>'
      : '<p class="small muted">没有在已登记的关卡中出现。</p>';
    let content = '<section class="block reveal" id="stats">' + blockHead('01', '基础属性', 'BASE STATS') + statsHtml + '</section>'
      + '<section class="block reveal" id="skills">' + blockHead('02', '技能', 'SKILLS') + skillsHtml + '</section>';
    if (reactionsHtml) content += '<section class="block reveal" id="reactions">' + blockHead('03', '被动与反应', 'PASSIVE AND REACTIONS') + reactionsHtml + '</section>';
    content += '<section class="block reveal" id="chapters">' + blockHead('04', '出现章节', 'APPEARANCES') + chaptersHtml + '</section>'
      + '<section class="block reveal" id="bio">' + blockHead('05', '人物档案长文', 'LONG FORM') + placeholder('character-bio', { what: '人物档案长文', size: '文本', aspect: '16 / 5' }) + '</section>';
    if (u.spoiler) {
      content = '<div class="callout"><b>剧透提示</b> 该单位与剧情高度相关，以下属性、技能与反应默认折叠。</div>'
        + spoilerBlock('含剧透：属性、技能与反应。点击展开查看。', content);
    }
    const prev = idx > 0 ? units[idx - 1] : null;
    const next = idx < units.length - 1 ? units[idx + 1] : null;
    const pager = '<div class="pager">'
      + (prev ? '<a href="' + link(route, 'intro/characters/' + prev.id) + '"><span class="lab">PREV ARCHIVE</span><span>' + esc(prev.displayName) + '</span></a>' : '<span class="empty"></span>')
      + (next ? '<a class="next" href="' + link(route, 'intro/characters/' + next.id) + '"><span class="lab">NEXT ARCHIVE</span><span>' + esc(next.displayName) + '</span></a>' : '<span class="empty"></span>')
      + '</div>';
    const stage = '<header class="unit-stage">'
      + '<img class="us-cover" src="' + asset(route, u.avatar) + '" alt="" width="420" height="420">'
      + '<span class="us-veil" aria-hidden="true"></span>'
      + '<div class="wrap us-inner">'
      + '<div class="us-copy"><div class="eyebrow">ARCHIVE // ' + esc(u.id.toUpperCase()) + ' / ' + (u.group === 'playable' ? 'PLAYABLE' : 'ENEMY') + '</div>'
      + '<h1>' + esc(u.displayName) + '</h1><div class="us-en">' + esc(u.nameEn) + '</div>'
      + '<div class="page-meta us-meta">' + meta.map(([k, v]) => '<span class="chip">' + esc(k) + ' / ' + esc(v) + '</span>').join('') + '</div>'
      + '<a class="us-back" href="' + link(route, 'intro/characters') + '"><span aria-hidden="true">←</span> 返回档案索引</a></div>'
      + '<figure class="us-portrait"><img src="' + asset(route, u.avatar) + '" alt="' + esc(u.displayName) + ' 头像" width="420" height="420"></figure>'
      + '</div></header>';
    const main = '<div class="wrap">'
      + breadcrumbs(route, [{ label: '游戏介绍', route: 'intro' }, { label: '角色与敌人', route: 'intro/characters' }, { label: u.displayName }])
      + stage
      + subnav(route)
      + '<div style="height: 18px;"></div>'
      + '<div class="detail-grid"><div class="detail-main">' + content + pager
      + '<div class="note-date">档案数据来自游戏内文件，以游戏内实际数据为准。测量日期 ' + esc(facts.measured_at) + '。</div>'
      + relatedLinks(route, [['全部档案', 'intro/characters'], ['章节索引', 'intro/chapters'], ['玩法与系统', 'intro/gameplay']]) + '</div>' + profile + '</div>'
      + '</div>';
    emit(route, u.displayName, '《寂静的春天》单位档案：' + u.displayName + ' ' + u.nameEn + '，含基础属性、技能、反应与出现章节。', main);
  });
}
