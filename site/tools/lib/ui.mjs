// tools/lib/ui.mjs — shared content components
import {
  esc, link, asset, roleLabel, elementLabel, placeholder, clean,
} from './core.mjs';

export function chapterRow(route, c) {
  const tags = [];
  tags.push('<span class="chip signal">' + esc(c.kindZh) + '</span>');
  if (c.difficulty !== 'normal') tags.push('<span class="chip warn">' + esc(c.difficultyEn) + '</span>');
  tags.push('<span class="chip">' + c.size.w + '×' + c.size.h + '</span>');
  tags.push('<span class="chip">' + c.waves + ' WAVES</span>');
  if (c.spoiler) tags.push('<span class="chip warn">SPOILER</span>');
  return '<a class="chapter-row line-' + (c.line || 'vodyanitsa') + '" href="' + link(route, 'intro/chapters/' + c.slug) + '">'
    + '<div class="chapter-index">' + String(c.index).padStart(2, '0') + '<small>/ 05</small></div>'
    + '<div class="chapter-main"><h3>' + esc(c.title) + '</h3>'
    + '<p class="chapter-desc">' + esc(c.description) + '</p>'
    + '<div class="chip-row chapter-tags">' + tags.join('') + '</div></div>'
    + '<div class="chapter-meta"><div><b>' + esc(c.kindEn) + '</b></div><div>' + esc(c.difficultyLabel) + '</div><div>' + c.scriptChapters + ' SCRIPT PARTS</div></div>'
    + '</a>';
}

export function unitCard(route, u, opts = {}) {
  const chips = [];
  if (u.role) chips.push('<span class="chip">' + esc(roleLabel(u.role)) + '</span>');
  if (u.element) chips.push('<span class="chip">' + esc(elementLabel(u.element)) + '</span>');
  if (u.rank && u.rank !== 'Normal') chips.push('<span class="chip ' + (u.rank === 'BOSS' || u.rank === 'Inscribed' ? 'warn' : '') + '">' + esc(u.rank) + '</span>');
  if (u.spoiler) chips.push('<span class="badge-spoiler">SPOILER</span>');
  const avatar = u.avatar
    ? '<img src="' + asset(route, u.avatar) + '" alt="' + esc(u.displayName) + ' 头像" width="62" height="62" loading="lazy">'
    : '<span class="unit-ph">NO IMG</span>';
  const tagList = opts.tagList || '';
  return '<a class="unit-card" href="' + link(route, 'intro/characters/' + u.id) + '" data-tag-list="' + esc(tagList) + '">'
    + avatar
    + '<span class="u-text"><span class="u-name">' + esc(u.displayName) + '</span>'
    + '<span class="u-en">' + esc(u.nameEn) + '</span>'
    + '<span class="u-meta">' + chips.join('') + '</span></span></a>';
}

export function spoilerBlock(summary, html) {
  return '<details class="spoiler"><summary>' + esc(summary) + '</summary><div class="spoiler-body">' + html + '</div></details>';
}

export function blockHead(no, title, en) {
  return '<div class="block-head"><span class="no">' + esc(no) + '</span><h2>' + esc(title) + '</h2>' + (en ? '<span class="en">' + esc(en) + '</span>' : '') + '</div>';
}

export function statStrip(items) {
  return '<div class="stat-strip">' + items.map((it) =>
    '<div class="stat"><div class="value' + (it.cls ? ' ' + it.cls : '') + '">' + it.value + '</div>'
    + '<div class="label">' + esc(it.label) + (it.en ? '<span class="en">' + esc(it.en) + '</span>' : '') + '</div></div>'
  ).join('') + '</div>';
}

export function termWindow(pathLabel, bodyHtml) {
  return '<div class="term reveal"><div class="term-bar"><i></i><i></i><i></i><span>' + esc(pathLabel) + '</span></div><pre class="term-body">' + bodyHtml + '</pre></div>';
}

export function placeholderFigure(id, caption, meta, aspect = '16 / 9') {
  return '<figure class="gallery-item"><div class="gallery-media">' + placeholder(id, { aspect, what: caption }) + '</div>'
    + '<figcaption class="gallery-cap"><span class="cap-zh">' + esc(caption) + '</span><span class="cap-en">' + esc(meta) + '</span></figcaption></figure>';
}
