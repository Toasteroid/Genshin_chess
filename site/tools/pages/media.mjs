// pages/media.mjs — gallery, devlog index and posts
import {
  facts, galleryData, placeholderById, loadDevlog, esc, link, asset, breadcrumbs, pageHeader,
  relatedLinks, placeholder, numberFmt, clean,
} from '../lib/core.mjs';
import { blockHead } from '../lib/ui.mjs';

export function buildGallery(emit) {
  const route = 'gallery';
  const filters = '<div class="filter-bar" role="group" aria-label="画廊筛选">'
    + '<button class="btn-filter active" type="button" data-filter="all">全部 / ALL</button>'
    + '<button class="btn-filter" type="button" data-filter="剧情插画">剧情插画</button>'
    + '<button class="btn-filter" type="button" data-filter="界面">界面</button>'
    + '<button class="btn-filter" type="button" data-filter="待补占位">待补占位</button>'
    + '</div>';
  const items = galleryData.items.map((g) => {
    if (g.status === 'ready') {
      const tagList = g.tags.join(' ');
      return '<figure class="gallery-item reveal" data-tag-list="' + esc(tagList) + '">'
        + '<button class="gallery-trigger" type="button" aria-label="放大查看：' + esc(g.caption) + '" data-full="' + asset(route, g.src) + '" data-caption="' + esc(g.caption + ' / ' + g.meta) + '" data-alt="' + esc(g.alt) + '">'
        + '<span class="gallery-media"><img src="' + asset(route, g.src) + '" alt="' + esc(g.alt) + '" width="' + g.width + '" height="' + g.height + '" loading="lazy"></span>'
        + '</button>'
        + '<figcaption class="gallery-cap"><span class="cap-zh">' + esc(g.caption) + '</span><span class="cap-en">' + esc(g.meta) + '</span><span class="cap-tags">' + g.tags.map((t) => '<span class="chip">' + esc(t) + '</span>').join('') + '</span></figcaption></figure>';
    }
    const pid = 'gallery-' + g.id.slice(-2);
    const reg = placeholderById[pid] || {};
    return '<figure class="gallery-item reveal" data-tag-list="待补占位">'
      + '<div class="gallery-media">' + placeholder(pid, { what: g.caption, aspect: g.aspect || '16 / 10', size: reg.preferredSize || '' }) + '</div>'
      + '<figcaption class="gallery-cap"><span class="cap-zh">' + esc(g.caption) + '</span><span class="cap-en">' + esc(g.meta) + '</span><span class="cap-tags"><span class="chip warn">待补占位</span></span></figcaption></figure>';
  }).join('');
  const dialog = '<dialog id="lightbox" class="lightbox" aria-label="图片查看">'
    + '<div class="lightbox-inner"><div class="lightbox-media"><img alt="" width="1100" height="733"></div>'
    + '<div class="lightbox-bar"><span class="lb-cap"></span><button class="lb-close" type="button">关闭</button></div></div></dialog>';
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '画廊' }])
    + pageHeader({ eyebrow: '05 // GALLERY', title: '画廊', sub: 'OFFICIAL ART AND ASSETS', summary: '游戏里的剧情插画、启动画面和界面背景放在这里。实机截图和宣传片还没放，先留占位。', image: asset(route, 'assets/gallery/vodyanitsa_novel.webp'), imageAlt: '温暖灯下，蓝发女子坐在书桌前写信，壁炉里燃着火。', imageCaption: '官方插画 / 霜夜映画' })
    + '<div data-filter-group>' + filters
    + '<div class="gallery-grid">' + items + '</div></div>'
    + '<div class="note-date">官方素材只做尺寸与 WebP 格式优化，来源与许可记录在 assets/asset_manifest.json。占位素材登记在占位符台账中。</div>'
    + relatedLinks(route, [['章节索引', 'intro/chapters'], ['角色与敌人', 'intro/characters'], ['获取', 'download']])
    + dialog + '</div>';
  emit(route, '画廊', '《寂静的春天》画廊：游戏里用过的剧情插画、启动画面和界面背景，另有几处待补素材的占位。', main);
}

function readingMinutes(md) {
  const plain = String(md).replace(/[#*`>\-\n\s]/g, '');
  return Math.max(1, Math.round(plain.length / 350));
}

export function buildDevlog(emit) {
  const route = 'devlog';
  const posts = loadDevlog();
  const list = posts.length
    ? '<div class="post-list">' + posts.map((p) => '<a class="post-card" href="' + link(route, 'devlog/' + p.slug) + '">'
      + '<div class="post-date">' + esc(p.date) + '</div>'
      + '<div><h2>' + esc(p.title) + '</h2><p class="post-sum">' + esc(p.summary) + '</p>'
      + '<div class="chip-row">' + p.tags.map((t) => '<span class="chip">' + esc(t) + '</span>').join('') + '<span class="chip signal">' + readingMinutes(p.body) + ' MIN READ</span></div>'
      + '<div style="margin-top:10px;"><span class="post-more">READ →</span></div></div></a>').join('') + '</div>'
    : '<p class="muted">暂无日志。</p>';
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '开发日志' }])
    + pageHeader({ eyebrow: '06 // DEVLOG', title: '开发日志', sub: 'BUILD NOTES FROM A SOLO STUDIO', htmlSummary: '<strong>如果您是玩家，那么这里的内容对您来说可能无关紧要。这里的内容是为开发者准备的。</strong>', image: asset(route, 'assets/gallery/settle_4.webp'), imageAlt: '木屋里众人围坐在餐桌旁，蓝发与金发妖精坐在中间。', imageCaption: '开发日志 / 构建记录' })
    + list
    + relatedLinks(route, [['关于工作室', 'studio'], ['技术与架构', 'studio/stack'], ['获取', 'download']])
    + '</div>';
  emit(route, '开发日志', '《寂静的春天》开发日志：单人工作室的构建记录、UI 收尾、第五章审计与全量门禁。', main);
}

function headingId(text) {
  return 'h-' + String(text).replace(/[^\w\u4e00-\u9fa5]+/g, '-').replace(/^-+|-+$/g, '').toLowerCase();
}

export function buildDevlogPosts(emit) {
  const posts = loadDevlog();
  posts.forEach((p, idx) => {
    const route = 'devlog/' + p.slug;
    const tocItems = p.headings.map((h) => '<li><a href="#' + esc(headingId(h)) + '"><span class="n">#</span>' + esc(h) + '</a></li>').join('');
    const toc = tocItems ? '<aside class="detail-aside"><div class="aside-sticky">'
      + '<div class="toc-panel"><h3>本页目录 / ON THIS PAGE</h3><ul class="toc-list">' + tocItems + '</ul></div>'
      + '<div class="aside-box"><h3>相关 / RELATED</h3><div class="related" style="margin-top:0;"><a href="' + link(route, 'devlog') + '">全部日志</a><a href="' + link(route, 'studio/stack') + '">技术与架构</a><a href="' + link(route, 'studio') + '">关于工作室</a></div></div>'
      + '</div></aside>' : '';
    const older = posts[idx + 1] || null;
    const newer = posts[idx - 1] || null;
    const pager = '<div class="pager">'
      + (newer ? '<a href="' + link(route, 'devlog/' + newer.slug) + '"><span class="lab">NEWER POST</span><span>' + esc(newer.title) + '</span></a>' : '<span class="empty"></span>')
      + (older ? '<a class="next" href="' + link(route, 'devlog/' + older.slug) + '"><span class="lab">OLDER POST</span><span>' + esc(older.title) + '</span></a>' : '<span class="empty"></span>')
      + '</div>';
    const article = '<div class="article-head">'
      + '<div class="eyebrow">DEVLOG / ' + esc(p.date) + '</div>'
      + '<h1>' + esc(p.title) + '</h1>'
      + '<div class="article-meta"><span>' + esc(p.date) + '</span><span>' + readingMinutes(p.body) + ' MIN READ</span>'
      + p.tags.map((t) => '<span class="chip">' + esc(t) + '</span>').join('') + '</div>'
      + (p.summary ? '<p class="lede">' + esc(p.summary) + '</p>' : '')
      + '</div>'
      + '<div class="article-body">' + p.html + '</div>' + pager
      + '<div class="note-date">本文由单人开发者在制作过程中记录。数据统计日期 ' + esc(facts.measured_at) + '。</div>';
    const main = '<div class="wrap">'
      + breadcrumbs(route, [{ label: '开发日志', route: 'devlog' }, { label: p.title }])
      + '<div class="detail-grid" style="padding-top: 26px;"><div class="detail-main">' + article + '</div>' + toc + '</div>'
      + '</div>';
    emit(route, p.title, clean(p.summary || p.title), main);
  });
}
