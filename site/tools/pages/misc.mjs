// pages/misc.mjs — download, studio, stack, faq, credits, 404
import {
  facts, releaseData, STUDIO, STACK, FAQ, CREDITS, NOT_FOUND, esc, link, breadcrumbs, pageHeader,
  placeholder, relatedLinks, numberFmt, sectionHead,
} from '../lib/core.mjs';
import { blockHead, statStrip, termWindow } from '../lib/ui.mjs';

export function buildDownload(emit) {
  const route = 'download';
  const r = releaseData;
  const released = r.status === 'released' && Array.isArray(r.links) && r.links.length > 0;
  const action = released
    ? '<a class="btn btn-primary" href="' + esc(r.links[0].url) + '"><span class="idx">[ 01 ]</span>下载发行包</a>'
    : '<span class="btn btn-disabled" aria-disabled="true"><span class="idx">[ PLACEHOLDER // release-button ]</span>发行包即将发布</span>';
  const chips = '<div class="chip-row" style="margin-top: 12px;"><span class="chip">平台 / ' + esc(r.platform) + '</span><span class="chip">版本 / ' + esc(r.version) + '</span><span class="chip">发布日期 / ' + esc(r.releaseDate) + '</span><span class="chip">大小 / ' + esc(r.size) + '</span></div>';
  const releaseCard = '<div class="release-card reveal"><div>'
    + '<div class="release-status">[ ' + esc(r.label) + ' ]</div>'
    + '<h2>Windows 发行包</h2>'
    + '<p>' + esc(r.notes) + '</p>' + chips
    + '</div><div class="release-actions">' + action
    + '<a class="btn btn-ghost" href="' + facts.repo + '" target="_blank" rel="noopener"><span class="idx">[ 02 ]</span>GitHub 仓库</a>'
    + '<a class="btn btn-ghost" href="' + facts.repo + '/releases" target="_blank" rel="noopener"><span class="idx">[ 03 ]</span>GitHub Releases ↗</a></div></div>';
  const reqRows = r.requirements.map((it) => '<tr><td class="mono">' + esc(it.label) + '</td><td>' + esc(it.value) + '</td></tr>').join('');
  const sourceCode = '<span class="prompt">&gt;</span> git clone ' + esc(facts.repo) + '.git\n<span class="prompt">&gt;</span> cd Genshin_chess\n<span class="dim"># 使用 Godot 4.7.2 .NET 打开 game/ 目录</span>\n<span class="dim"># 按 F5 运行，主场景为 studio_splash.tscn</span>';
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '获取' }])
    + pageHeader({ eyebrow: '07 // DOWNLOAD AND RUN', title: '获取', sub: 'RELEASE AND SOURCE', summary: 'Windows 发行包正在制作中。在它准备好之前，您可以直接从源码运行整个项目。' })
    + releaseCard
    + '<div style="margin: 18px 0 30px;">' + placeholder('release-banner', { what: '发行版主视觉与版本信息', size: '1600x900', aspect: '16 / 7' }) + '</div>'
    + '<div class="detail-grid"><div class="detail-main">'
    + '<section class="block reveal" id="requirements">' + blockHead('01', '系统需求', 'SYSTEM REQUIREMENTS')
    + '<div style="overflow-x:auto;"><table class="data-table"><thead><tr><th>项目</th><th>要求</th></tr></thead><tbody>' + reqRows + '</tbody></table></div>'
    + '<p class="small muted" style="margin-top:10px;">正式发行包确定后，这里会替换为真实的系统需求。</p></section>'
    + '<section class="block reveal" id="source">' + blockHead('02', '从源码运行', 'RUN FROM SOURCE')
    + termWindow('~/silent-spring/run', sourceCode)
    + '<p class="small muted" style="margin-top:10px;">源码仓库：<a href="' + facts.repo + '" target="_blank" rel="noopener">' + esc(facts.repo.replace('https://', '')) + '</a></p></section>'
    + '<section class="block reveal" id="help">' + blockHead('03', '安装与常见问题', 'HELP')
    + '<div class="related"><a href="' + link(route, 'faq') + '#platform">获取与平台</a><a href="' + link(route, 'faq') + '#play">玩法与操作</a><a href="' + link(route, 'faq') + '#license">许可与素材</a><a href="' + link(route, 'devlog') + '">更新与开发日志</a></div></section>'
    + '</div><aside class="detail-aside"><div class="aside-sticky">'
    + '<div class="toc-panel"><h3>本页目录 / ON THIS PAGE</h3><ul class="toc-list">'
    + '<li><a href="#requirements"><span class="n">01</span>系统需求</a></li>'
    + '<li><a href="#source"><span class="n">02</span>从源码运行</a></li>'
    + '<li><a href="#help"><span class="n">03</span>安装与常见问题</a></li></ul></div>'
    + '<div class="aside-box"><h3>当前状态 / STATUS</h3><p class="small" style="margin:0; line-height:1.9;">发行包：<span style="color: var(--warn);">' + esc(r.label) + '</span><br>源码运行：可用<br>统计日期：' + esc(facts.measured_at) + '</p></div>'
    + '</div></aside></div>'
    + '</div>';
  emit(route, '获取', '《寂静的春天》获取页面：Windows 发行包即将发布，当前可以从源码使用 Godot 4.7.2 .NET 运行项目。', main);
}

export function buildStudio(emit) {
  const route = 'studio';
  const f = facts;
  const whoami = '<span class="prompt">&gt;</span> whoami\nlunar-flare / solo developer / Godot 4.7.2 .NET + GDScript\n'
    + '<span class="prompt">&gt;</span> ls\ngame/  doc/  backgrounds/  musics/  textures/  site/\n'
    + '<span class="prompt">&gt;</span> ./run_all_tests.ps1\n'
    + '<span class="ok">SUITES=' + f.suites + '  TOTAL=' + f.assertions + '  FAILSUITES=0  SMOKE_EXIT=0</span>\n'
    + '<span class="dim"># measured ' + esc(f.measured_at) + ' / wall ' + f.wall_seconds + 's</span>\n'
    + '<span class="prompt">&gt;</span> _';
  const factsGrid = '<div class="facts-mini">'
    + '<div class="fm"><b>' + f.counts.chapters + '</b><span>可玩章节</span></div>'
    + '<div class="fm"><b>' + f.counts.scripts + '</b><span>GDScript 脚本</span></div>'
    + '<div class="fm"><b>' + f.suites + '</b><span>测试套件</span></div>'
    + '<div class="fm"><b>' + numberFmt(f.assertions) + '</b><span>断言 / 0 失败</span></div>'
    + '<div class="fm"><b>' + f.counts.units + '</b><span>单位配置</span></div>'
    + '<div class="fm"><b>' + f.counts.skills + '</b><span>技能定义</span></div>'
    + '<div class="fm"><b>' + f.counts.maps + '</b><span>地图 JSON</span></div>'
    + '<div class="fm"><b>' + f.counts.uiKeys + '</b><span>UI 素材 key</span></div>'
    + '</div>';
  const method = '<ul class="feature-list">'
    + '<li><strong>数据驱动</strong>　单位、技能、武器、状态、AI、地图与剧本都是 JSON；内容只声明数据，机制才加公用模块。</li>'
    + '<li><strong>唯一真相</strong>　开火只有一个入口，存档只有一个写入口，每个状态只有一个所有者。</li>'
    + '<li><strong>章节隔离</strong>　每个内容文件声明所属章节或 shared，跨章引用会被静态审计拦下。</li>'
    + '<li><strong>先红后绿</strong>　修复先写会失败的断言，再改代码；用户能感知的改动必须有真实入口断言。</li>'
    + '<li><strong>全量门禁</strong>　并行套件、真实点击验收、20 局存档对拍与架构守卫一起运行，失败即不算完成。</li>'
    + '</ul>';
  const links = '<ul class="link-list">'
    + '<li><a href="' + link(route, 'studio/stack') + '">技术与架构 <span class="go">OPEN →</span></a></li>'
    + '<li><a href="' + link(route, 'devlog') + '">开发日志 <span class="go">OPEN →</span></a></li>'
    + '<li><a href="' + link(route, 'credits') + '">制作与致谢 <span class="go">OPEN →</span></a></li>'
    + '<li><a href="' + f.repo + '" target="_blank" rel="noopener">GitHub 仓库 <span class="go">OPEN →</span></a></li>'
    + '</ul>';
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '工作室' }])
    + pageHeader({ eyebrow: '08 // STUDIO', title: '关于工作室', sub: 'LUNAR-FLARE STUDIOS / SOLO DEVELOPER', summary: '一个人的工作室。致力于创造美好而酷的事物。' })
    + '<div style="height: 20px;"></div>'
    + '<div class="studio-grid reveal">'
    + termWindow('~/lunar-flare/whoami', whoami)
    + '<div><h2 style="font-size:20px; margin-bottom:14px;">可验证的工程数据</h2>' + factsGrid
    + '<div class="note-date">测量日期 ' + esc(f.measured_at) + '。运行 run_all_tests.ps1 得到：' + f.suites + ' 套件，' + numberFmt(f.assertions) + ' 断言，0 失败。</div></div>'
    + '</div>'
    + '<div style="height: 34px;"></div>'
    + '<div class="detail-grid"><div class="detail-main">'
    + '<section class="block">' + blockHead('01', '一个人的工作室', 'SOLO STUDIO') + STUDIO.paragraphs.map((p) => '<p>' + esc(p) + '</p>').join('') + '</section>'
    + '<section class="block">' + blockHead('02', '工作方式', 'HOW IT IS BUILT') + method + '</section>'
    + '</div><aside class="detail-aside"><div class="aside-sticky">'
    + '<div class="aside-box"><h3>继续阅读 / NEXT</h3>' + links + '</div>'
    + '<div class="aside-box"><h3>当前状态 / STATUS</h3><p class="small" style="margin:0; line-height:1.9;">版本：v' + esc(f.site_version) + '<br>构建日期：' + esc(f.build_date) + '<br>章节：' + facts.counts.chapters + ' / ' + facts.counts.chapters + ' 可玩<br>质量门禁：全量通过</p></div>'
    + '</div></aside></div>'
    + '</div>';
  emit(route, '关于工作室', '关于 Lunar-Flare Studios：我们只做用心的游戏。/ We just define some COOOOL things.', main);
}

export function buildStack(emit) {
  const route = 'studio/stack';
  const f = facts;
  const strip = statStrip([
    { value: f.counts.chapters, label: '可玩章节', en: 'CHAPTERS' },
    { value: f.counts.scripts, label: 'GDScript 脚本', en: 'SCRIPTS' },
    { value: f.suites, label: '测试套件', en: 'TEST SUITES' },
    { value: numberFmt(f.assertions), label: '断言 / 0 失败', en: 'ASSERTIONS', cls: 'ok' },
    { value: f.counts.units, label: '单位配置', en: 'UNITS' },
    { value: f.counts.uiKeys, label: 'UI 素材 key', en: 'UI KEYS' },
  ]);
  const toc = '<aside class="detail-aside"><div class="aside-sticky">'
    + '<div class="toc-panel"><h3>本页目录 / ON THIS PAGE</h3><ul class="toc-list">'
    + STACK.map((s) => '<li><a href="#' + esc(s.id) + '"><span class="n">' + esc(s.no) + '</span>' + esc(s.title) + '</a></li>').join('')
    + '</ul></div>'
    + '<div class="aside-box"><h3>相关 / RELATED</h3><div class="related" style="margin-top:0;"><a href="' + link(route, 'studio') + '">关于工作室</a><a href="' + link(route, 'devlog') + '">开发日志</a><a href="' + link(route, 'intro/gameplay') + '">玩法与系统</a></div></div>'
    + '</div></aside>';
  const body = STACK.map((s) => '<section class="block reveal" id="' + esc(s.id) + '">' + blockHead(s.no, s.title, s.en) + s.html + '</section>').join('');
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '工作室', route: 'studio' }, { label: '技术与架构' }])
    + pageHeader({ eyebrow: '09 // STACK AND ARCHITECTURE', title: '技术与架构', sub: 'ENGINEERING NOTES', htmlSummary: '<strong>这部分内容同样对于玩家而言，可能无关紧要。它真正的价值是给想看项目实现的人：五层架构、开火链为什么只有一条、章节怎么隔离、提交前跑哪些检查，以及存档和界面素材怎么管。这些架构可以跨项目迁移，在自己的项目中同样可以如此管理。</strong>' })
    + '<div style="height: 20px;"></div>'
    + strip
    + '<div style="height: 26px;"></div>'
    + '<div class="detail-grid"><div class="detail-main">' + body + '<div class="note-date">实测数字：' + f.suites + ' 套件 / ' + numberFmt(f.assertions) + ' 断言 / 0 失败 / 测量日期 ' + esc(f.measured_at) + '（run_all_tests.ps1，含 ARCH_GUARD 与 COMMIT_GUARD）。</div>'
    + relatedLinks(route, [['关于工作室', 'studio'], ['开发日志', 'devlog'], ['游戏介绍', 'intro']]) + '</div>' + toc + '</div>'
    + '</div>';
  emit(route, '技术与架构', '《寂静的春天》技术与架构：Godot 4.7.2 与 GDScript 五层架构、单一战斗真相、内容工业化与章节隔离、全量门禁、存档系统与界面资产管线。', main);
}

export function buildFaq(emit) {
  const route = 'faq';
  const toc = '<aside class="detail-aside"><div class="aside-sticky"><div class="toc-panel"><h3>分类 / GROUPS</h3><ul class="toc-list">'
    + FAQ.map((g, i) => '<li><a href="#' + esc(g.id) + '"><span class="n">0' + (i + 1) + '</span>' + esc(g.title) + '</a></li>').join('') + '</ul></div></div></aside>';
  const groups = FAQ.map((g, i) => '<section class="block reveal" id="' + esc(g.id) + '">' + blockHead('0' + (i + 1), g.title, 'FAQ')
    + g.items.map((it) => '<details class="faq-item"><summary>' + esc(it.q) + '</summary><div class="faq-a">' + it.a + '</div></details>').join('') + '</section>').join('');
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '常见问题' }])
    + pageHeader({ eyebrow: '10 // FAQ', title: '常见问题', sub: 'FREQUENTLY ASKED QUESTIONS', summary: '关于获取、玩法、内容进度、技术与许可的常见问题。尚未确定的信息会明确标注为待公布。' })
    + '<div style="height: 16px;"></div>'
    + '<div class="detail-grid"><div class="detail-main">' + groups + '</div>' + toc + '</div>'
    + relatedLinks(route, [['获取', 'download'], ['玩法与系统', 'intro/gameplay'], ['制作与致谢', 'credits']])
    + '</div>';
  emit(route, '常见问题', '《寂静的春天》常见问题：平台与获取、玩法操作、内容进度、技术反馈与许可素材。', main);
}

export function buildCredits(emit) {
  const route = 'credits';
  const f = facts;
  const blocks = CREDITS.blocks.map((b, i) => '<section class="block reveal"><div class="block-head"><span class="no">0' + (i + 1) + '</span><h2>' + esc(b.title) + '</h2><span class="en">' + esc(b.en) + '</span></div>' + b.html + '</section>').join('');
  const main = '<div class="wrap">'
    + breadcrumbs(route, [{ label: '制作与致谢' }])
    + pageHeader({ eyebrow: '11 // CREDITS AND LICENSES', title: '制作与致谢', sub: 'CREDITS AND LICENSES', summary: CREDITS.lead })
    + '<div style="height: 16px;"></div>'
    + blocks
    + '<div class="note-date">站点版本 v' + esc(f.site_version) + ' / 构建日期 ' + esc(f.build_date) + '。素材优化清单：assets/asset_manifest.json。</div>'
    + relatedLinks(route, [['关于工作室', 'studio'], ['开发日志', 'devlog'], ['首页', '']])
    + '</div>';
  emit(route, '制作与致谢', '《寂静的春天》制作与致谢：Lunar-Flare Studios、Godot 引擎、OFL 字体许可与素材声明。', main);
}

export function buildNotFound(emit) {
  const main = '<div class="wrap">'
    + '<div class="page-header">'
    + '<div class="eyebrow">' + esc(NOT_FOUND.title) + '</div>'
    + '<h1>路径未找到</h1>'
    + '<div class="page-sub">ERR 404 / PATH NOT FOUND</div>'
    + '<p class="lede">' + esc(NOT_FOUND.body) + '</p>'
    + '<div class="hero-actions"><a class="btn btn-primary" href="/Genshin_chess/"><span class="idx">[ 01 ]</span>返回首页</a><a class="btn btn-ghost" href="/Genshin_chess/intro/"><span class="idx">[ 02 ]</span>游戏介绍</a></div>'
    + '</div>'
    + '</div>';
  emit('', '404', '页面未找到。', main, { noRoute: true, outFile: '404.html', base: '/Genshin_chess/' });
}
