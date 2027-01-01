// tools/lib/ui.mjs — shared content components (Frost Cinema)
import {
  esc, link, asset, roleLabel, elementLabel, placeholder, clean,
} from './core.mjs';

export const CHAPTER_ART = {
  'fairy-village': { img: 'assets/gallery/fairy_village_1.webp', alt: '雪中的妖精村，蓝发女子拥抱长着翅膀的男孩。' },
  'betegale-lake': { img: 'assets/gallery/alyosha_1.webp', alt: '雪原上独自前行的少年。' },
  'training-camp-i': { img: 'assets/gallery/settle_2.webp', alt: '晴朗草地上，妖精与村民在训练场边。' },
  'training-camp-ii': { img: 'assets/gallery/settle_3.webp', alt: '村庄训练场上，妖精与守卫带着盾牌列队。' },
  'avengers': { img: 'assets/gallery/militia_brokein.webp', alt: '燃烧的殿堂中持剑的带翼女子。' },
};
export function chapterArt(slug) {
  return CHAPTER_ART[slug] || { img: 'assets/gallery/fairy_village_1.webp', alt: '官方剧情插画' };
}

export function chapterRow(route, c) {
  const art = chapterArt(c.slug);
  const tags = [];
  tags.push('<span class="chip signal">' + esc(c.kindZh) + '</span>');
  if (c.difficulty !== 'normal') tags.push('<span class="chip warn">' + esc(c.difficultyEn) + '</span>');
  tags.push('<span class="chip">' + c.size.w + '×' + c.size.h + '</span>');
  tags.push('<span class="chip">' + c.waves + ' WAVES</span>');
  if (c.spoiler) tags.push('<span class="chip danger">含剧透</span>');
  return '<a class="chapter-row line-' + (c.line || 'vodyanitsa') + '" href="' + link(route, 'intro/chapters/' + c.slug) + '">'
    + '<span class="cr-media"><img src="' + asset(route, art.img) + '" alt="' + esc(art.alt) + '" width="1400" height="900" loading="lazy"><span class="cr-num" aria-hidden="true">' + String(c.index).padStart(2, '0') + '</span></span>'
    + '<span class="cr-body">'
    + '<span class="cr-kicker">CHAPTER ' + String(c.index).padStart(2, '0') + ' / ' + esc(c.kindEn) + '</span>'
    + '<span class="cr-title-row"><h3>' + esc(c.title) + '</h3><span class="cr-en">' + esc(c.en) + '</span></span>'
    + '<span class="cr-desc">' + esc(c.description) + '</span>'
    + '<span class="chip-row">' + tags.join('') + '</span>'
    + '<span class="cr-meta"><span>' + esc(c.difficultyLabel) + '</span><span>' + c.scriptChapters + ' SCRIPT PARTS</span><span>' + c.requiredUnits.length + ' CAST</span><span class="cr-go">查看章节 <span aria-hidden="true">→</span></span></span>'
    + '</span></a>';
}

export function unitCard(route, u, opts = {}) {
  const chips = [];
  if (u.role) chips.push('<span class="chip">' + esc(roleLabel(u.role)) + '</span>');
  if (u.element) chips.push('<span class="chip">' + esc(elementLabel(u.element)) + '</span>');
  if (u.rank && u.rank !== 'Normal') chips.push('<span class="chip ' + (u.rank === 'BOSS' || u.rank === 'Inscribed' ? 'warn' : '') + '">' + esc(u.rank) + '</span>');
  if (u.spoiler) chips.push('<span class="chip danger">SPOILER</span>');
  const avatar = u.avatar
    ? '<img src="' + asset(route, u.avatar) + '" alt="' + esc(u.displayName) + ' 头像" width="420" height="420" loading="lazy">'
    : '<span class="unit-ph">NO IMG</span>';
  const tagList = opts.tagList || '';
  return '<a class="unit-card ' + (u.group === 'enemies' ? 'is-enemy' : 'is-playable') + '" href="' + link(route, 'intro/characters/' + u.id) + '" data-tag-list="' + esc(tagList) + '">'
    + '<span class="uc-media">' + avatar + '<span class="uc-stripe" aria-hidden="true"></span></span>'
    + '<span class="uc-info"><span class="u-name">' + esc(u.displayName) + '</span>'
    + '<span class="u-en">' + esc(u.nameEn) + '</span>'
    + '<span class="u-meta">' + chips.join('') + '</span></span></a>';
}

export function spoilerBlock(summary, html) {
  return '<details class="spoiler"><summary>' + esc(summary) + '</summary><div class="spoiler-body">' + html + '</div></details>';
}

export function blockHead(no, title, en) {
  return '<div class="block-head"><span class="no">' + esc(no) + '</span><div><h2>' + esc(title) + '</h2>' + (en ? '<span class="en">' + esc(en) + '</span>' : '') + '</div></div>';
}

export function statStrip(items) {
  return '<div class="stat-strip">' + items.map((it) =>
    '<div class="stat"><div class="value' + (it.cls ? ' ' + it.cls : '') + '">' + it.value + '</div>'
    + '<div class="label">' + esc(it.label) + (it.en ? '<span class="en">' + esc(it.en) + '</span>' : '') + '</div></div>'
  ).join('') + '</div>';
}

export function termWindow(pathLabel, bodyHtml) {
  return '<div class="term"><div class="term-bar"><i></i><i></i><i></i><span>' + esc(pathLabel) + '</span></div><pre class="term-body">' + bodyHtml + '</pre></div>';
}

export function placeholderFigure(id, caption, meta, aspect = '16 / 9') {
  return '<figure class="gallery-item"><div class="gallery-media">' + placeholder(id, { aspect, what: caption }) + '</div>'
    + '<figcaption class="gallery-cap"><span class="cap-zh">' + esc(caption) + '</span><span class="cap-en">' + esc(meta) + '</span></figcaption></figure>';
}
