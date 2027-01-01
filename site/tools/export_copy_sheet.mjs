// export_copy_sheet.mjs — generate the editable copy ledger (doc/网站/GitHubPages_文案总表.md)
// The website's source files stay the single source of truth; this script only prints their copy.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import * as C from '../src/content/pages.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const SITE = path.resolve(here, '..');
const ROOT = path.resolve(SITE, '..');
const DIST = path.join(SITE, 'dist');
const OUT = path.join(ROOT, 'doc', '网站', 'GitHubPages_文案总表.md');
const facts = JSON.parse(fs.readFileSync(path.join(SITE, 'src/data/generated/facts.json'), 'utf8'));
const chapters = JSON.parse(fs.readFileSync(path.join(SITE, 'src/data/generated/chapters.json'), 'utf8')).chapters;
const CN_NUM = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];
const cnNum = (n) => CN_NUM[n] || String(n);
const chapterRouteLine = chapters.map((c) => String(c.index).padStart(2, '0') + ' ' + c.title).join('  →  ');
const vodyCount = chapters.filter((c) => c.line === 'vodyanitsa').length;
const units = JSON.parse(fs.readFileSync(path.join(SITE, 'src/data/generated/units.json'), 'utf8')).units;
const gallery = JSON.parse(fs.readFileSync(path.join(SITE, 'src/data/gallery.json'), 'utf8')).items;
const release = JSON.parse(fs.readFileSync(path.join(SITE, 'src/data/release.json'), 'utf8'));

function decode(s) {
  return String(s).replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ');
}
function stripTags(s) { return decode(String(s).replace(/<[^>]+>/g, '')); }
function htmlToCopy(html) {
  let s = String(html);
  s = s.replace(/<pre[^>]*>\s*<code>([\s\S]*?)<\/code>\s*<\/pre>/g, (m, code) => '\n\n' + decode(code).replace(/\n+$/, '').split('\n').map((l) => '  ' + l).join('\n') + '\n\n');
  s = s.replace(/<a href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/g, (m, href, t) => '[' + stripTags(t).trim() + '](' + href + ')');
  s = s.replace(/<strong>([\s\S]*?)<\/strong>/g, (m, t) => '**' + stripTags(t).trim() + '**');
  s = s.replace(/<br\s*\/?>(\s*)/g, '\n');
  s = s.replace(/<h3[^>]*>([\s\S]*?)<\/h3>/g, (m, t) => '\n\n### ' + stripTags(t).trim() + '\n\n');
  s = s.replace(/<li>([\s\S]*?)<\/li>/g, (m, t) => '\n- ' + t.replace(/<[^>]+>/g, '').replace(/\s*\n\s*/g, ' ').trim() + '\n');
  s = s.replace(/<\/p>/g, '\n\n');
  s = s.replace(/<p[^>]*>/g, '');
  s = s.replace(/<\/?(ul|ol)[^>]*>/g, '\n');
  s = s.replace(/<[^>]+>/g, '');
  s = decode(s);
  s = s.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
  return s;
}
function quote(text) {
  return String(text).split('\n').map((l) => (l.length ? '> ' + l : '>')).join('\n');
}
const out = [];
const H = (n, t) => out.push('', '#'.repeat(n) + ' ' + t, '');
const P = (t) => out.push('', t);
function entry(id, title, source, blocks, note) {
  out.push('', '### ' + id + ' ' + title, '', '来源：' + source);
  if (note) out.push('', note);
  for (const b of blocks) {
    if (b[0]) out.push('', '**' + b[0] + '**', '');
    out.push(quote(b[1]));
  }
}
function loadPosts() {
  const dir = path.join(SITE, 'src/content/devlog');
  const posts = [];
  for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.md'))) {
    const raw = fs.readFileSync(path.join(dir, f), 'utf8').replace(/\r\n/g, '\n');
    const m = raw.match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/);
    if (!m) continue;
    const meta = {};
    for (const line of m[1].split('\n')) {
      const i = line.indexOf(':');
      if (i < 0) continue;
      meta[line.slice(0, i).trim()] = line.slice(i + 1).trim();
    }
    posts.push({ file: f, slug: meta.slug || f.replace(/\.md$/, ''), title: meta.title, date: meta.date, tags: meta.tags, summary: meta.summary, body: m[2].trim() });
  }
  posts.sort((a, b) => b.date.localeCompare(a.date));
  return posts;
}
function metaOf(route) {
  const f = route === '' ? path.join(DIST, 'index.html') : path.join(DIST, route, 'index.html');
  const html = fs.readFileSync(f, 'utf8');
  const title = (html.match(/<title>([\s\S]*?)<\/title>/) || [])[1] || '';
  const desc = (html.match(/<meta name="description" content="([^"]*)"/) || [])[1] || '';
  return { title: decode(title), desc: decode(desc) };
}

H(1, 'GitHub Pages 文案总表（回填用）');
P('生成日期：2027-01-01  ');
P('适用站点：site/ v5「霜夜映画」（48 页 + 404）  ');
P('生成脚本：site/tools/export_copy_sheet.mjs');
P('这份文档收拢了网站上由站点自己写的全部文案，按页面和编号列出。你直接在里面改字，改完告诉我「回填文案」，我按编号写回源码，再重新构建并跑站点守卫。数据不是站点写的（章节简介、角色技能等）在 §16 单独说明，不在这份表里改。');
H(2, '0. 修改与回填约定');
P('1. 每条都有编号（如 H-03、G-02）。只改引用块里「> 」后面的文字，编号和「来源」不要动。');
P('2. 段落之间留一个只有「>」的空行。「[文字](地址)」是链接，「**文字**」是加粗；可以改文字，别把方括号、圆括号、星号删掉。不想要链接或加粗，在旁边写一句说明，我来处理结构。');
P('3. 不要写入间隔号 U+00B7 与竖线 U+007C，站点守卫会拦住。要分隔就用斜杠、双斜杠、破折号、逗号或空格。');
P('4. 数字、日期、版本号、章节事实不确定就先别改；要改可以写成「待确认」并加一句备注。');
P('5. 想删掉整条，在标题旁写「删」；想新增一段，写「新增：……」，结构上的事交给我。');
P('6. 改完保存文档即可。回填后我会重新跑构建与守卫（当前 4321 项），并把结果发给你。');
H(2, '0.1 插件安装与 AI 味审计摘要');
P('- 宿主环境：DeepSeek Harness 0.2.0-rc.2，@deepseek-ai/cordis 4.0.4，Node 24.14.0。');
P('- dsh-deai-style：已安装（github:wsfangyou/dsh-deai-style，0.1.0）。peer 依赖 @deepseek-ai/cordis 4.0.4 与宿主版本一致，@deepseek-ai/dsh-system-prompt ^0.2.0-rc.2 与宿主 0.2.0-rc.2 一致，无 engines 限制。已在 profile 覆盖层启用（enabled: true，scope: full，register: general），本轮文案按它的规则写：去掉套话和填充词，句长与段落长短拉开，不写整齐的三段排比和总结式收尾，多用具体名词、数字和场景。');
P('- dsh-story-weaver：没有安装。已核对全部已发布版本：0.8.1 到 0.8.6 要求 DSH >=0.2.2-rc.3、cordis ^4.1.0；0.9.x 到 1.1.0 要求 DSH 0.3.x；1.1.1 要求 DSH 0.4.x。当前宿主 0.2.0-rc.2 与 cordis 4.0.4 都不满足；按你的要求没有安装不兼容插件。');
P('- 审计发现的主要问题：首页有宣言式的对偶句（「不是……而是……」「不需要……本来就……」「一个人做 X，也一个人做 Y」），有整齐的三段排比和空泛收尾；部分页面摘要还是模板腔（「面向……的档案」「展示……的网页优化版本」）；FAQ 与致谢里的字体清单没跟上新版站点；404 页有一段终端玩笑；三篇日志的小标题过于对仗。');
P('- 本轮已改：首页标语、故事区、群像区、画廊区、开发日志区、工作室区、获取区；游戏介绍导语与「适合谁」；贝特佳勒湖与演习章节的补充文案；工作室自述；FAQ 字体条目；致谢字体清单（补上思源宋体与 Bebas Neue）；404 去掉终端玩笑；三篇日志的小标题、摘要与部分语气；页脚末行；首页 SEO 标题。');
P('- 没有动的事实：章节数量、地图尺寸、波次、剧本段数、测试与脚本数字、版本号、日期、角色与技能名。开篇诗篇原文没有改。');
P('- 本地预览：http://127.0.0.1:8899/Genshin_chess/ （本地预览服务器，改动源码后刷新即可看到）。');

H(2, '1. 全站通用与微文案');
P('这一节是每一页都会出现的导航、页脚、Splash、404 与按钮等。引用块里一行对应一个界面文字，按顺序排列；可以按行改。');
entry('S-01', '站点名称与署名', 'site/src/content/pages.mjs → siteInfo；多处引用', [
  ['中文名', '寂静的春天'],
  ['英文名', 'THE SILENT SPRING'],
  ['工作室署名', 'LUNAR-FLARE STUDIOS'],
]);
entry('S-02', '顶部导航（含下拉与按钮）', 'site/tools/lib/core.mjs → headerMarkup', [
  ['导航项（按显示顺序）', '首页\n游戏介绍\n总览 / OVERVIEW\n玩法与系统 / SYSTEMS\n章节\n角色与敌人\n画廊\n开发日志\n工作室\n关于工作室 / STUDIO\n技术与架构 / STACK\n常见问题 / FAQ\n制作与致谢 / CREDITS\n获取 / DOWNLOAD'],
  ['移动端菜单按钮', 'MENU'],
  ['无障碍标签', '主导航\n寂静的春天 首页'],
]);
entry('S-03', '页脚', 'site/tools/lib/core.mjs → footerMarkup', [
  ['品牌', 'LUNAR-FLARE / STUDIOS'],
  ['标语（与首页共用）', C.home.taglineZh + '\n' + C.home.taglineEn],
  ['实测行（数字由构建生成）', 'MEASURED ' + facts.measured_at + ' / ' + facts.suites + ' SUITES / ' + Number(facts.assertions).toLocaleString('en-US') + ' ASSERTIONS / 0 FAIL'],
  ['栏目 GAME', '游戏介绍\n玩法与系统\n章节索引\n角色与敌人\n画廊'],
  ['栏目 STUDIO', '开发日志\n获取\n关于工作室\n技术与架构\n常见问题\n制作与致谢'],
  ['栏目 LINKS', 'GitHub 仓库 ↗\n字体与素材许可\n重播开场'],
  ['底部大字装饰', 'THE SILENT SPRING'],
  ['版权行', '© 2026 LUNAR-FLARE STUDIOS\nBUILD ' + facts.build_date + ' / V' + facts.site_version + '\nSOLO DEVELOPED / PERSONAL PROJECT'],
]);
entry('S-04', '开场片头（Splash）', 'site/tools/lib/core.mjs → splashMarkup', [
  ['左上 / 右上', 'LUNAR-FLARE STUDIOS\nSOLO DEVELOPMENT / GODOT 4.7.2'],
  ['入口态', 'LUNAR-FLARE STUDIOS\nPRESENTS\n点击进入\n跳过片头\n点击进入或按 Enter'],
  ['片头态中央', 'LUNAR-FLARE STUDIOS\n寂静的春天\nTHE SILENT SPRING\nWe just define some COOOOL things.'],
  ['底部行（数字由构建生成）', facts.counts.chapters + ' CHAPTERS PLAYABLE / ' + facts.suites + ' SUITES / ' + Number(facts.assertions).toLocaleString('en-US') + ' ASSERTIONS / 0 FAIL'],
  ['跳过与重播', '跳过片头\n重播开场'],
]);
entry('S-05', '404 页面', 'site/tools/pages/misc.mjs → buildNotFound；site/src/content/pages.mjs → notFound', [
  ['页头小标 / 英文行', 'ERR 404 // PATH NOT FOUND'],
  ['标题', '路径未找到'],
  ['正文', C.notFound.body],
  ['按钮', '返回首页\n游戏介绍'],
]);
entry('S-06', '通用按钮与无障碍文案', 'site/tools/pages/*.mjs、site/tools/lib/core.mjs', [
  ['按钮与提示', ['跳到主内容', '查看' + cnNum(chapters.length) + '章战役', '获取 / 即将发布', '查看章节详情', '全部章节', '查看全部档案', '进入画廊', '全部日志', '关于工作室', '查看获取方式', 'GitHub 仓库', '返回档案索引', '点击进入', '跳过片头', '重播开场', '关闭', 'SCROLL'].join('\n')],
  ['轮播与图片', '主视觉\n上一张主视觉\n下一张主视觉\n第 {序号} 张主视觉：{图片标题}\n选择章节\n项目速览\n图片查看\n放大查看：{图片说明}\n跳过片头'],
]);
entry('S-07', '占位符与待补状态文案', 'site/tools/lib/core.mjs → placeholder；site/tools/pages/misc.mjs', [
  ['占位块文字', 'IMAGE PENDING\n{待补内容}\n{占位符 id} / {计划尺寸}'],
  ['获取页占位按钮（守卫要求保留 release-button 字样，正式发行时替换）', '[ PLACEHOLDER // release-button ] 发行包即将发布'],
]);

H(2, '2. 首页');
entry('H-01', '首屏标题区', 'site/tools/pages/home.mjs → hero', [
  ['眉标', 'LUNAR-FLARE STUDIOS / SOLO DEVELOPED / GODOT 4.7.2'],
  ['主标题 / 英文', '寂静的春天\nTHE SILENT SPRING'],
]);
entry('H-02', '首屏标语', 'site/src/content/pages.mjs → home.taglineZh / home.taglineEn（首页与页脚共用）', [
  ['主文案', C.home.taglineZh + '\n' + C.home.taglineEn],
]);
entry('H-03', '首屏按钮', 'site/tools/pages/home.mjs → hero', [
  ['按钮', ['查看' + cnNum(chapters.length) + '章战役', '获取 / 即将发布'].join('\n')],
]);
const slides = [
  ['H-20', '轮播 01：寂静的春天', 'We just define some COOOOL things.', 'THE SILENT SPRING', '残破的石拱下，风仙骑士薇斯纳与海妖少女沃雅妮莎隔着一枚工作室徽记相望，身后是风仙精灵与愚人众的群像。'],
  ['H-04', '轮播 02：妖精村', '第一章 / 雪夜里的相遇', 'FAIRY VILLAGE', '在一切的故事开始之前，在一切的故事结束之后。妖精们的童话总是如此温柔，而至冬的雪不会。'],
  ['H-05', '轮播 03：殿堂与火焰', '贝特佳勒湖战役 / 第一次军事演习 上、下', 'CHAPTER 02 / 04', '这是意志与意志的对峙。五百八十六年的执念化作了不可撼动的高山。'],
  ['H-06', '轮播 04：复仇者们', '第五章 / 中央广场的汇合', 'THE AVENGERS', '“即使你变成了这副样子，我仍然能认出你啊，◼◼◼◼◼。”'],
  ['H-07', '轮播 05：广场上的歌声', 'KEY VISUAL / 主视觉', 'FROST AND WINGS', '她站在破旧的木箱上，如同至冬历史上最伟大的歌手，也如同接过白沙皇意志的传承人。'],
];
for (const [id, title, sub, en, alt] of slides) {
  const name = title.split('：')[1];
  entry(id, title, 'site/tools/pages/home.mjs → slides', [
    ['标题 / 英文 / 副题', name + '\n' + en + '\n' + sub],
    ['图片说明（alt）', alt],
  ]);
}
entry('H-08', '速览条', 'site/tools/pages/home.mjs → tick', [
  ['内容（数字由构建生成）', 'SOLO STUDIO / GODOT 4.7.2 / ' + facts.counts.chapters + ' CHAPTERS PLAYABLE / ' + facts.counts.units + ' UNITS / ' + facts.counts.skills + ' SKILLS / ' + facts.counts.maps + ' MAPS / ' + facts.suites + ' TEST SUITES / ' + Number(facts.assertions).toLocaleString('en-US') + ' ASSERTIONS / 0 FAIL / MEASURED ' + facts.measured_at],
]);
entry('H-09', '故事区：标签与标题', 'site/tools/pages/home.mjs → story', [
  ['区块标签', '01  STORY / 故事'],
  ['标题', '长冬后的初春'],
]);
entry('H-10', '故事区：导语', 'site/tools/pages/home.mjs → story', [
  ['导语', '至冬的雪冷得刺骨，至冬的故事从不温柔。'],
]);
entry('H-11', '故事区：正文两段', 'site/tools/pages/home.mjs → story', [
  ['第一段', '肇始、高歌、行军、毁灭、燃烧、奉献、牺牲......一切都是至冬人的基因中不可缺少的一部分。无知的至冬人、徒劳的至冬人、不朽的至冬人、钢铁般的至冬人、百折不挠的至冬人——一切的一切，组成了至冬的故事。'],
  ['第二段', '历史的丰碑从来不会镌刻失败者的名字，而雪葬的坟墓会。一些成功者未必成功，而失败者也不应被历史遗忘——至冬人如此想到。'],
]);
entry('H-12', '故事区：开篇诗篇', 'site/tools/pages/home.mjs → story（游戏原文，如无必要建议不改）', [
  ['诗篇', '我无法寻得安宁，也无力去争斗；\n恐惧与希望交织，燃烧又似冰封；\n欲飞越苍穹，却陷于大地之牢；\n拥抱整个世界，却一无所获。\n——彼得拉克《十四行诗》'],
  ['出处小字', '开场诗篇 / OPENING POEM'],
]);
entry('H-13', '故事区：链接、图注与图片说明', 'site/tools/pages/home.mjs → story', [
  ['链接', '阅读游戏介绍'],
  ['左侧图注', '炉火旁的人们 / 官方剧情插画\n（图片说明：围炉而谈是至冬人生活中最美好的时光。）'],
  ['右侧图注', '睡前故事 / 官方剧情插画\n（图片说明：睡前读物上讲的是什么呢？是他会感兴趣的故事吗？还是我感兴趣的？）'],
  ['竖排小字', '官方剧情插画'],
]);
entry('H-14', '章节展示台：标签、按钮与图注', 'site/tools/pages/home.mjs → showcase', [
  ['区块标签', '02  CHAPTERS / ' + cnNum(chapters.length) + '章战役'],
  ['按钮', '查看章节详情\n全部章节'],
  ['图片图注', '游戏内剧情插画 / IN-GAME ART'],
  ['免责声明小字（章节展示台）', '该网站数据仅供参考，以实际游戏中显示为准。'],
]);
P('');
P('说明：展示台里的章节编号、标题、英文名、类型、简介、尺寸、波次、难度、登场人数均来自游戏内数据（见 §16），切换按钮上的章节名同理。该网站数据仅供参考，以实际游戏中显示为准。');
entry('H-15', '群像区', 'site/tools/pages/home.mjs → castSection', [
  ['区块标签', '03  CHARACTERS / 群像'],
  ['标题', '在线图鉴'],
  ['正文第一段', '本页面展示角色与敌人的详细信息与档案。'],
  ['正文第二段', '点击头像可查看详细信息（属性、技能）与描述。部分敌人在特定章节出场，可能会造成剧透：该类敌人的信息已默认隐藏。'],
  ['数据行', '10 可操作角色\n17 敌人档案\n62 技能定义'],
  ['链接', '查看全部档案'],
]);
entry('H-16', '画廊区', 'site/tools/pages/home.mjs → gallerySection', [
  ['区块标签', '04  GALLERY / 画廊'],
  ['标题', '游戏插画'],
  ['正文', '这里放的是游戏里用过的剧情插画和界面背景。原图都是几 MB 的 PNG 或 JPG，网页上换成了压过的 WebP。实机截图和宣传片的位置先空着，等素材齐了再补。'],
  ['链接', '进入画廊'],
]);
entry('H-17', '开发日志区', 'site/tools/pages/home.mjs → devlogSection', [
  ['区块标签', '05  DEVLOG / 开发日志'],
  ['标题与英文', '开发日志\nBUILD NOTES'],
  ['正文', '如果您是玩家，那么该页面上的信息可能不会对您有什么帮助；如果您是开发者、修复bug以制作自己的发行版，或为游戏添加新的章节/MOD，这部分内容会对您有帮助。\n文章来自开发过程中大模型生成的文档与日志。任何大模型输出的信息都并非100%准确，请注意鉴别。'],
  ['链接', '全部日志'],
]);
entry('H-18', '工作室区', 'site/tools/pages/home.mjs → studioSection', [
  ['区块标签', '06  STUDIO / 工作室'],
  ['标题', '在如今的时代，我们静下心，只做自己热爱的游戏。'],
  ['正文第一段', 'AI可以帮我们解决程序、美术甚至音乐，但解决不了作者性。一个优质的游戏本身也是优质的故事，而讲好故事，是我们致力研究的课题。'],
  ['正文第二段', '我们的游戏没有最优秀的程序，没有优质的手绘美术，但作为一个单人同人制作组，这是我所献出的——我所认为的——世间最美好的事物。我将这款游戏，如同献出一块璀璨而滚烫的红宝石一般，交予你。当你接过它时，你能听到我的心跳吗？'],
  ['链接', '关于工作室'],
  ['数据格标签（数字由构建生成）', '可玩章节 / CHAPTERS\n测试套件 / SUITES\n断言 / ASSERTIONS\n失败 / FAILURES\nGDScript 脚本\n单位配置 / UNITS\n技能定义 / SKILLS\n地图 JSON / MAPS'],
  ['数据行小字', 'MEASURED ' + facts.measured_at + ' / WALL ' + facts.wall_seconds + 'S / ARCH_GUARD + FRESH_GUARD + COMMIT_GUARD PASS / SMOKE EXIT 0'],
]);
entry('H-19', '获取 CTA 区', 'site/tools/pages/home.mjs → download', [
  ['区块标签', '07  DOWNLOAD / 获取'],
  ['标题与英文', '获取\nGET THE GAME'],
  ['正文', 'Windows 版本的可执行文件会在开发完成后公布。目前可以在[Github Releases](https://github.com/Toasteroid/Genshin_chess/releases)上获取正在开发中的版本。'],
  ['按钮', '查看获取方式\nGitHub 仓库'],
  ['状态行', 'COMING SOON / WINDOWS / v0.1.0-PREVIEW SITE'],
]);

// ---------------------------------------------------------------------------
H(2, '3. 游戏介绍（/intro/）');
entry('I-01', '页头与导语', 'site/tools/pages/intro.mjs → buildIntro；site/src/content/pages.mjs → intro', [
  ['眉标 / 标题 / 英文副题', '01 // GAME OVERVIEW\n游戏介绍\nTHE SILENT SPRING / OVERVIEW'],
  ['导语', C.intro.lead],
  ['图片图注', '妖精村 / 第一章'],
  ['标签（每行一项，格式为 名称 / 值）', C.intro.meta.map((m) => m[0] + ' / ' + m[1]).join('\n')],
]);
for (let i = 0; i < C.intro.blocks.length; i++) {
  const b = C.intro.blocks[i];
  entry('I-0' + (i + 2), '介绍板块：' + b.title, 'site/src/content/pages.mjs → intro.blocks[' + i + ']', [
    ['标题 / 英文', b.title + '\n' + b.en],
    ['正文', htmlToCopy(b.html)],
  ]);
}
entry('I-06', '数据条、页尾与相关链接', 'site/tools/pages/intro.mjs → buildIntro', [
  ['数据条标签', '可玩章节 / CHAPTERS\n单位配置 / UNITS\n技能定义 / SKILLS\n地图 JSON / MAPS\n测试套件 / TEST SUITES\n断言 / 0 失败 / ASSERTIONS'],
  ['页尾注释', '数据来源：campaign.json / content_manifest.json / game/data 目录构建期生成。测量日期 ' + facts.measured_at + '。'],
  ['相关链接', '玩法与系统\n章节索引\n角色与敌人\n幕后工作室'],
]);

H(2, '4. 玩法与系统（/intro/gameplay/）');
entry('G-01', '页头、摘要与侧栏', 'site/tools/pages/intro.mjs → buildGameplay', [
  ['眉标 / 标题 / 英文副题', '02 // GAMEPLAY AND SYSTEMS\n玩法与系统\nRULES, DICE AND CHAINS'],
  ['摘要', '本游戏的主要玩法与系统由十个部分组成，分别为：回合与行动经济、开火链、掩体与探身、回合外反应、Hediff、技能、关卡结束条件、存档与暂停、操作方式、数据驱动与可复现。'],
  ['侧栏标签', '本页目录 / ON THIS PAGE\n相关 / RELATED'],
  ['相关链接', '章节索引\n角色与敌人\n技术与架构'],
]);
C.gameplay.sections.forEach((s, i) => {
  entry('G-' + String(i + 2).padStart(2, '0'), '玩法章节：' + s.title, 'site/src/content/pages.mjs → gameplay.sections[' + i + ']', [
    ['标题 / 英文', s.title + '\n' + s.en],
    ['正文', htmlToCopy(s.html)],
  ]);
});
entry('G-12', '玩法页页尾', 'site/tools/pages/intro.mjs → buildGameplay', [
  ['说明文字', '规则细节以游戏内当前版本为准。数据与规则来源：doc/战斗部分专题/战棋战斗机制.md、ARCHITECTURE.md、README.md。'],
  ['相关链接', '角色与敌人\n章节索引\n获取'],
]);

H(2, '5. 章节索引与章节页');
entry('C-01', '章节索引页头', 'site/tools/pages/intro.mjs → buildChapters', [
  ['眉标 / 标题 / 英文副题', '03 // CHAPTER INDEX\n章节索引\nPLAYABLE CHAPTERS'],
  ['摘要', '本章节主要介绍游戏内的可玩关卡。'],
  ['图片图注', cnNum(chapters.length) + '章战役 / 从妖精村到冬宫'],
]);
entry('C-02', '主线路线面板', 'site/tools/pages/intro.mjs → buildChapters', [
  ['面板标题', '主线路线 / MAIN ROUTE'],
  ['路线行（章节名来自数据）', chapterRouteLine],
  ['标签', '沃雅妮莎线——' + vodyCount + ' 章已实装\n薇斯纳线——框架预留\n奥黛塔线——框架预留'],
  ['说明', '前一章通关后解锁下一章。两条预留线的关卡内容尚未公开。'],
]);
entry('C-03', '章节卡片模板文案', 'site/tools/lib/ui.mjs → chapterRow', [
  ['卡片小标', 'CHAPTER {两位序号} / {英文类型}'],
  ['标签', '{类型中文}\n{HARD 或 EPIC}（仅高难度显示）\n{地图宽}×{地图高}\n{波次数} WAVES\n含剧透（仅 spoiler 章节）'],
  ['数据行', '{难度中文} / {剧本段数} SCRIPT PARTS / {登场人数} CAST / 查看章节 →'],
]);
entry('C-04', '章节详情页公共标签', 'site/tools/pages/intro.mjs → buildChapterPages', [
  ['页头眉标', 'VOL.{两位序号} / CHAPTER'],
  ['页头标签（每行一项）', '类型 / {类型中文}\n地图 / {宽}×{高}\n难度 / {难度中文}\n波次 / {波次数}\n剧本 / {段数} 段'],
  ['数据条标签', '地图尺寸 / MAP\n波次 / WAVES\n剧本段落 / SCRIPT PARTS\n可操作角色 / CAST\n难度 / {难度英文}'],
  ['图片图注', '{章节标题} / 官方剧情插画'],
  ['侧栏目录标题与条目（普通章节）', '本页目录 / ON THIS PAGE\n01 故事梗概\n02 规则与要点\n03 登场角色\n04 画面'],
  ['侧栏目录标题与条目（剧透章节）', '本页目录 / ON THIS PAGE\n01 故事与剧透内容\n02 规则与要点\n03 可操作角色\n04 画面'],
  ['信息栏', '章节信息 / INFO\n卷\n关卡 ID\n角色线\n需要角色\n{人数} 名'],
  ['区块标题（普通章节）', '故事梗概 / STORY\n规则与要点 / RULES\n登场角色 / ROSTER\n画面 / SCREENS'],
  ['区块标题（剧透章节）', '故事与剧透内容 / STORY / SPOILER\n规则与要点 / RULES\n可操作角色 / PLAYABLE CAST\n画面 / SCREENS'],
  ['章节正文内的固定标签', '结束条件：\n登场敌人\n本关没有可枚举的敌人单位。\n可操作角色\n画面与截图位置在正式素材到位前使用占位符。（仅含占位画面的章节显示）'],
  ['翻页与侧栏链接', 'PREV CHAPTER\nNEXT CHAPTER\n章节索引\n角色与敌人\n画廊'],
]);
entry('C-05', '章节详情页的规则行与页尾文字', 'site/tools/pages/intro.mjs → buildChapterPages', [
  ['规则行模板', '结束条件：**{结束条件中文}**（{clearType，若有 gate 则追加 / gate {gate}}）'],
  ['页尾注释', '画面与截图位置在正式素材到位前使用占位符。（仅含占位画面的章节显示）'],
  ['相关链接', '玩法与系统\n角色与敌人\n章节索引'],
]);
function chapterCopyId(index) {
  const legacy = { 1: 'C-06', 2: 'C-07', 3: 'C-08', 4: 'C-09', 5: 'C-10' };
  return legacy[index] || ('C-' + (index + 6));
}
for (const c of chapters.filter((x) => x.index <= 5)) {
  entry(chapterCopyId(c.index), '章节补充文案：' + c.title, 'site/src/content/chapters/' + c.levelId + '.json', [
    ['一句话导语（显示在页头摘要）', c.tagline],
    ['亮点列表', c.highlights.map((h) => '- ' + h).join('\n')],
    ['画面图注', c.screenshots.map((shot) => shot.caption + ' / ' + shot.meta).join('\n')],
  ]);
}
P('');
P('说明：章节标题、英文名、类型、地图尺寸、波次、难度、剧本段数、登场角色数与简介来自游戏数据，见 §16；每章的补充文案与配图来自 site/src/content/chapters/<关卡 ID>.json，新增章节只需新增该配置，无需修改页面代码。剧透提示块与规则说明段落由模板按章节动态生成，原文如下（{第N章} 按当前章节自动显示，BOSS 字样仅在关卡含 BOSS 位阶单位时出现）。');
entry('C-11', '剧透章节模板段落（按章节动态）', 'site/tools/pages/intro.mjs → buildChapterPages（c.spoiler 分支）', [
  ['剧透提示条', '剧透提示  本页涉及{第N章}的剧情{、BOSS }与部分登场角色，相关内容默认折叠。'],
  ['剧透折叠标题', '含{第N章}剧透：剧情梗概、规则亮点{、BOSS }与登场敌人。点击展开查看。'],
  ['规则区说明', '{第N章}的地图、可操作角色、敌人与规则细节在下方剧透折叠中。'],
  ['折叠内小标题', 'STORY\n规则与要点'],
]);
for (const c of chapters.filter((x) => x.index > 5)) {
  entry(chapterCopyId(c.index), '章节补充文案：' + c.title, 'site/src/content/chapters/' + c.levelId + '.json', [
    ['一句话导语（显示在页头摘要）', c.tagline],
    ['亮点列表', c.highlights.map((h) => '- ' + h).join('\n')],
    ['画面图注', c.screenshots.map((shot) => shot.caption + ' / ' + shot.meta).join('\n')],
  ]);
}

H(2, '6. 角色与敌人');
entry('R-01', '角色索引页头', 'site/tools/pages/intro.mjs → buildCharacters', [
  ['眉标 / 标题 / 英文副题', '04 // ROSTER\n角色与敌人\nPLAYABLE CAST AND ENEMIES'],
  ['摘要', '本章节包含游戏内截止当前开发进度的图鉴。具体信息以游戏内为准。'],
  ['图片图注', '群像 / 可操作角色与敌人档案'],
]);
entry('R-02', '角色索引筛选、分组与页尾', 'site/tools/pages/intro.mjs → buildCharacters', [
  ['筛选按钮', '全部 / ALL\n可操作角色 / PLAYABLE\n敌人 / ENEMIES'],
  ['分组标题', '可操作角色\n敌人'],
  ['数据条标签', '可操作角色 / PLAYABLE\n敌人 / ENEMIES\n图鉴条目 / CODEX ENTRIES\n全部单位配置 / ALL UNITS\n技能定义 / SKILLS'],
  ['页尾注释', '图鉴口径与游戏内一致；可操作角色名单由关卡派生。另有 10 个未收录单位（训练假人、部分 NPC 等）不在本索引生成档案。数据统计于 ' + facts.measured_at + '。'],
  ['相关链接', '章节索引\n玩法与系统\n幕后工作室'],
]);
entry('R-03', '角色详情页模板文案', 'site/tools/pages/intro.mjs → buildCharacterPages', [
  ['页头小标', 'ARCHIVE // {大写单位 ID} / PLAYABLE（或 ENEMY）'],
  ['返回链接', '← 返回档案索引'],
  ['页头标签', '分类 / 可操作角色（或 敌人）\n定位 / {定位}\n元素 / {元素}（有元素时）\n位阶 / {位阶}\n卷 / {所属}'],
  ['档案卡字段', '分类\n定位\n元素（有元素时）\n位阶\n所属\n技能\n反应\n含第五章剧透（有剧透时）'],
  ['区块标题', '基础属性 / BASE STATS\n技能 / SKILLS\n被动与反应 / PASSIVE AND REACTIONS\n出现章节 / APPEARANCES\n人物档案长文 / LONG FORM'],
  ['技能行固定标签', 'AP\nCD\nEND TURN\n 或 \nPASSIVE / REACTION'],
  ['空状态文字', '该单位没有可展示的基础属性数据。\n没有登记主动技能。\n没有在已登记的关卡中出现。'],
  ['占位块', '人物档案长文（占位尺寸：文本）'],
  ['剧透相关', '剧透提示  该单位与剧情高度相关，以下属性、技能与反应默认折叠。\n含剧透：属性、技能与反应。点击展开查看。'],
  ['翻页与侧栏', 'PREV ARCHIVE\nNEXT ARCHIVE\n全部档案\n章节索引\n玩法与系统'],
  ['页尾注释', '档案数据来自游戏内文件，以游戏内实际数据为准。测量日期 ' + facts.measured_at + '。'],
]);

H(2, '7. 画廊');
entry('GA-01', '画廊页头', 'site/tools/pages/media.mjs → buildGallery', [
  ['眉标 / 标题 / 英文副题', '05 // GALLERY\n画廊\nOFFICIAL ART AND ASSETS'],
  ['摘要', '游戏里的剧情插画、启动画面和界面背景放在这里。实机截图和宣传片还没放，先留占位。'],
  ['图片图注', '官方插画 / 霜夜映画'],
]);
entry('GA-02', '画廊筛选、说明与灯箱', 'site/tools/pages/media.mjs → buildGallery', [
  ['筛选按钮', '全部 / ALL\n剧情插画\n界面\n待补占位'],
  ['页尾注释', '官方素材只做尺寸与 WebP 格式优化，来源与许可记录在 assets/asset_manifest.json。占位素材登记在占位符台账中。'],
  ['相关链接', '章节索引\n角色与敌人\n获取'],
  ['灯箱文字', '关闭\n图片查看\n放大查看：{图片标题}'],
]);
let gi = 3;
for (const g of gallery) {
  const id = 'GA-' + String(gi++).padStart(2, '0');
  if (g.status === 'ready') {
    entry(id, '画廊条目 ' + String(gi - 3).padStart(2, '0') + '：' + g.caption, 'site/src/data/gallery.json → items[' + g.id + ']', [
      ['标题', g.caption],
      ['英文小标', g.meta],
      ['图片说明（alt）', g.alt],
      ['标签', g.tags.join(' / ')],
    ]);
  } else {
    entry(id, '画廊占位 ' + String(gi - 3).padStart(2, '0') + '：' + g.caption, 'site/src/data/gallery.json → items[' + g.id + ']', [
      ['标题', g.caption],
      ['英文小标', g.meta],
      ['标签', g.tags.join(' / ')],
    ]);
  }
}
const gaEnd = 'GA-' + String(gi).padStart(2, '0');

H(2, '8. 开发日志');
entry('D-01', '开发日志索引页', 'site/tools/pages/media.mjs → buildDevlog', [
  ['眉标 / 标题 / 英文副题', '06 // DEVLOG\n开发日志\nBUILD NOTES FROM A SOLO STUDIO'],
  ['摘要', '**如果您是玩家，那么这里的内容对您来说可能无关紧要。这里的内容是为开发者准备的。**'],
  ['图片图注', '开发日志 / 构建记录'],
  ['相关链接', '关于工作室\n技术与架构\n获取'],
]);
const posts = loadPosts();
posts.forEach((p, i) => {
  entry('D-0' + (i + 2), '日志：' + p.title, 'site/src/content/devlog/' + p.file, [
    ['标题', p.title],
    ['日期', p.date],
    ['标签', p.tags.replace(/^\[|\]$/g, '').split(',').map((x) => x.trim()).join(' / ')],
    ['摘要', p.summary],
    ['正文（Markdown 原样，包含 # 小标题）', p.body],
  ]);
});
entry('D-0' + (posts.length + 2), '日志文章页模板文案', 'site/tools/pages/media.mjs → buildDevlogPosts', [
  ['文章眉标', 'DEVLOG / {日期}'],
  ['阅读时间', '{分钟} MIN READ'],
  ['侧栏与链接', '本页目录 / ON THIS PAGE\n相关 / RELATED\n全部日志\n技术与架构\n关于工作室'],
  ['翻页', 'NEWER POST\nOLDER POST'],
  ['页尾注释', '本文由单人开发者在制作过程中记录。数据统计日期 ' + facts.measured_at + '。'],
]);

H(2, '9. 获取（/download/）');
entry('DL-01', '获取页头', 'site/tools/pages/misc.mjs → buildDownload', [
  ['眉标 / 标题 / 英文副题', '07 // DOWNLOAD AND RUN\n获取\nRELEASE AND SOURCE'],
  ['摘要', 'Windows 发行包正在制作中。在它准备好之前，您可以直接从源码运行整个项目。'],
]);
entry('DL-02', '发行状态卡', 'site/tools/pages/misc.mjs → buildDownload；site/src/data/release.json', [
  ['状态字', '[ ' + release.label + ' ]'],
  ['标题', 'Windows 发行包'],
  ['说明', release.notes],
  ['标签（每行一项）', '平台 / ' + release.platform + '\n版本 / ' + release.version + '\n发布日期 / ' + release.releaseDate + '\n大小 / ' + release.size],
  ['占位按钮（守卫要求保留 release-button 字样）', '[ PLACEHOLDER // release-button ] 发行包即将发布'],
  ['仓库按钮', 'GitHub 仓库'],
  ['Releases 按钮', 'GitHub Releases ↗'],
]);
entry('DL-03', '系统需求与占位主视觉', 'site/tools/pages/misc.mjs → buildDownload；site/src/data/release.json', [
  ['区块标题', '系统需求 / SYSTEM REQUIREMENTS'],
  ['表头', '项目\n要求'],
  ['表格内容（每行一项：项目 / 要求）', release.requirements.map((r) => r.label + ' / ' + r.value).join('\n')],
  ['表格下方注释', '正式发行包确定后，这里会替换为真实的系统需求。'],
  ['主视觉占位文字', 'IMAGE PENDING / 发行版主视觉与版本信息 / release-banner / 1600x900'],
]);
entry('DL-04', '从源码运行', 'site/tools/pages/misc.mjs → buildDownload', [
  ['区块标题', '从源码运行 / RUN FROM SOURCE'],
  ['终端标题', '~/silent-spring/run'],
  ['终端内容', '> git clone ' + facts.repo + '.git\n> cd Genshin_chess\n# 使用 Godot 4.7.2 .NET 打开 game/ 目录\n# 按 F5 运行，主场景为 studio_splash.tscn'],
  ['仓库行', '源码仓库：' + facts.repo.replace('https://', '')],
]);
entry('DL-05', '帮助、目录与状态栏', 'site/tools/pages/misc.mjs → buildDownload', [
  ['区块标题', '安装与常见问题 / HELP'],
  ['帮助链接', '获取与平台\n玩法与操作\n许可与素材\n更新与开发日志'],
  ['侧栏目录', '本页目录 / ON THIS PAGE\n01 系统需求\n02 从源码运行\n03 安装与常见问题'],
  ['状态栏', '当前状态 / STATUS\n发行包：' + release.label + '\n源码运行：可用\n统计日期：' + facts.measured_at],
]);

H(2, '10. 关于工作室（/studio/）');
entry('ST-01', '工作室页头', 'site/tools/pages/misc.mjs → buildStudio', [
  ['眉标 / 标题 / 英文副题', '08 // STUDIO\n关于工作室\nLUNAR-FLARE STUDIOS / SOLO DEVELOPER'],
  ['摘要', '一个人的工作室。致力于创造美好而酷的事物。'],
]);
entry('ST-02', '终端块与工程数据', 'site/tools/pages/misc.mjs → buildStudio', [
  ['终端内容', '> whoami\nlunar-flare / solo developer / Godot 4.7.2 .NET + GDScript\n> ls\ngame/  doc/  backgrounds/  musics/  textures/  site/\n> ./run_all_tests.ps1\nSUITES=' + facts.suites + '  TOTAL=' + facts.assertions + '  FAILSUITES=0  SMOKE_EXIT=0\n# measured ' + facts.measured_at + ' / wall ' + facts.wall_seconds + 's\n> _'],
  ['小标题', '可验证的工程数据'],
  ['数据格标签', '可玩章节\nGDScript 脚本\n测试套件\n断言 / 0 失败\n单位配置\n技能定义\n地图 JSON\nUI 素材 key'],
  ['数据说明', '测量日期 ' + facts.measured_at + '。运行 run_all_tests.ps1 得到：' + facts.suites + ' 套件，' + Number(facts.assertions).toLocaleString('en-US') + ' 断言，0 失败。'],
]);
entry('ST-03', '一个人的工作室（正文）', 'site/src/content/pages.mjs → studio.paragraphs', [
  ['区块标题', '01 一个人的工作室 / SOLO STUDIO'],
  ['正文三段', C.studio.paragraphs.map((p, i) => (i + 1) + '. ' + p).join('\n\n')],
]);
entry('ST-04', '工作方式', 'site/tools/pages/misc.mjs → buildStudio（method）', [
  ['区块标题', '02 工作方式 / HOW IT IS BUILT'],
  ['条目', '- **数据驱动**　单位、技能、武器、状态、AI、地图与剧本都是 JSON；内容只声明数据，机制才加公用模块。\n- **唯一真相**　开火只有一个入口，存档只有一个写入口，每个状态只有一个所有者。\n- **章节隔离**　每个内容文件声明所属章节或 shared，跨章引用会被静态审计拦下。\n- **先红后绿**　修复先写会失败的断言，再改代码；用户能感知的改动必须有真实入口断言。\n- **全量门禁**　并行套件、真实点击验收、20 局存档对拍与架构守卫一起运行，失败即不算完成。'],
]);
entry('ST-05', '侧栏与状态', 'site/tools/pages/misc.mjs → buildStudio', [
  ['继续阅读', '继续阅读 / NEXT\n技术与架构\n开发日志\n制作与致谢\nGitHub 仓库'],
  ['状态栏', '当前状态 / STATUS\n版本：v' + facts.site_version + '\n构建日期：' + facts.build_date + '\n章节：' + facts.counts.chapters + ' / ' + facts.counts.chapters + ' 可玩\n质量门禁：全量通过'],
]);

H(2, '11. 技术与架构（/studio/stack/）');
entry('K-01', '技术页页头', 'site/tools/pages/misc.mjs → buildStack', [
  ['眉标 / 标题 / 英文副题', '09 // STACK AND ARCHITECTURE\n技术与架构\nENGINEERING NOTES'],
  ['摘要', '**这部分内容同样对于玩家而言，可能无关紧要。它真正的价值是给想看项目实现的人：五层架构、开火链为什么只有一条、章节怎么隔离、提交前跑哪些检查，以及存档和界面素材怎么管。这些架构可以跨项目迁移，在自己的项目中同样可以如此管理。**'],
]);
entry('K-02', '技术页数据条', 'site/tools/pages/misc.mjs → buildStack', [
  ['数据条标签', '可玩章节 / CHAPTERS\nGDScript 脚本 / SCRIPTS\n测试套件 / TEST SUITES\n断言 / 0 失败 / ASSERTIONS\n单位配置 / UNITS\nUI 素材 key / UI KEYS'],
]);
C.stackSections.forEach((s, i) => {
  entry('K-' + String(i + 3).padStart(2, '0'), '架构章节：' + s.title, 'site/src/content/pages.mjs → stackSections[' + i + ']', [
    ['标题 / 英文', s.title + '\n' + s.en],
    ['正文', htmlToCopy(s.html)],
  ]);
});
entry('K-11', '技术页页尾与侧栏', 'site/tools/pages/misc.mjs → buildStack', [
  ['页尾注释', '实测数字：' + facts.suites + ' 套件 / ' + Number(facts.assertions).toLocaleString('en-US') + ' 断言 / 0 失败 / 测量日期 ' + facts.measured_at + '（run_all_tests.ps1，含 ARCH_GUARD 与 COMMIT_GUARD）。'],
  ['侧栏与链接', '本页目录 / ON THIS PAGE\n相关 / RELATED\n关于工作室\n开发日志\n游戏介绍'],
]);

H(2, '12. 常见问题（/faq/）');
entry('F-01', '常见问题页头', 'site/tools/pages/misc.mjs → buildFaq', [
  ['眉标 / 标题 / 英文副题', '10 // FAQ\n常见问题\nFREQUENTLY ASKED QUESTIONS'],
  ['摘要', '关于获取、玩法、内容进度、技术与许可的常见问题。尚未确定的信息会明确标注为待公布。'],
]);
entry('F-02', '侧栏与相关链接', 'site/tools/pages/misc.mjs → buildFaq', [
  ['侧栏标题', '分类 / GROUPS'],
  ['相关链接', '获取\n玩法与系统\n制作与致谢'],
]);
C.faqGroups.forEach((g, i) => {
  const blocks = [];
  g.items.forEach((it, j) => {
    blocks.push(['问题 ' + (j + 1), it.q]);
    blocks.push(['回答 ' + (j + 1), htmlToCopy(it.a)]);
  });
  entry('F-0' + (i + 3), 'FAQ 分组：' + g.title, 'site/src/content/pages.mjs → faqGroups[' + i + ']', blocks);
});

H(2, '13. 制作与致谢（/credits/）');
entry('CR-01', '致谢页头', 'site/tools/pages/misc.mjs → buildCredits；site/src/content/pages.mjs → credits', [
  ['眉标 / 标题 / 英文副题', '11 // CREDITS AND LICENSES\n制作与致谢\nCREDITS AND LICENSES'],
  ['导语', C.credits.lead],
]);
C.credits.blocks.forEach((b, i) => {
  entry('CR-0' + (i + 2), '致谢板块：' + b.title, 'site/src/content/pages.mjs → credits.blocks[' + i + ']', [
    ['标题 / 英文', b.title + '\n' + b.en],
    ['正文', htmlToCopy(b.html)],
  ]);
});
entry('CR-08', '致谢页尾与相关链接', 'site/tools/pages/misc.mjs → buildCredits', [
  ['页尾注释', '站点版本 v' + facts.site_version + ' / 构建日期 ' + facts.build_date + '。素材优化清单：assets/asset_manifest.json。'],
  ['相关链接', '关于工作室\n开发日志\n首页'],
]);

H(2, '15. 页面标题与搜索描述（SEO）');
P('下面列出主要页面的浏览器标题与搜索引擎描述。章节详情页与角色档案页的标题和描述由模板加游戏数据生成，规则写在最后两行。');
const metaRoutes = [
  ['', '首页'], ['intro', '游戏介绍'], ['intro/gameplay', '玩法与系统'], ['intro/chapters', '章节索引'], ['intro/characters', '角色与敌人'], ['gallery', '画廊'], ['devlog', '开发日志'], ['download', '获取'], ['studio', '关于工作室'], ['studio/stack', '技术与架构'], ['faq', '常见问题'], ['credits', '制作与致谢'],
];
const metaBlocks = metaRoutes.map(([r, name]) => {
  const m = metaOf(r);
  return [name + '（/' + (r ? r + '/' : '') + '）', m.title + '\n' + m.desc];
});
const nf = (() => { const html = fs.readFileSync(path.join(DIST, '404.html'), 'utf8'); return { title: decode((html.match(/<title>([\s\S]*?)<\/title>/) || [])[1] || ''), desc: decode((html.match(/<meta name="description" content="([^"]*)"/) || [])[1] || '') }; })();
metaBlocks.push(['404', nf.title + '\n' + nf.desc]);
entry('S-08', '主要页面标题与描述', '各页面 build 调用中的 emit(route, title, description, ...)', metaBlocks);
P('');
P('章节详情页标题规则：{章节标题} / 寂静的春天；描述规则：《寂静的春天》第 {序号} 章：{章节标题}。类型：{类型中文}，地图 {宽}×{高}，难度：{难度中文}。');
P('角色档案页标题规则：{角色名} / 寂静的春天；描述规则：《寂静的春天》单位档案：{角色名} {英文名}，含基础属性、技能、反应与出现章节。');

H(2, '16. 来自游戏数据的文案（不在本表回填）');
P('以下内容在页面上能看到，但站点并不保存它们，而是在构建时从 game/data 读取。要改这些，得改游戏数据本身，改完会影响游戏内文本，需要重跑游戏测试；请单独告诉我改哪一条，不要写进上面的回填块。');
P('- 章节标题、英文名、类型、地图尺寸、波次、难度、剧本段数、角色线、关卡 ID、章节简介：来自 game/data/campaign/campaign.json、关卡 JSON 与 data/maps。当前各章如下（标题 / 英文 / 简介）：');
for (const c of chapters) {
  P('  - 第 ' + c.index + ' 章 ' + c.title + ' / ' + c.en + '：' + c.description);
}
P('- 角色与敌人的名称、英文名、定位、元素、位阶、属性数值、技能名称 / AP / CD / 描述 / 台词、反应：来自 game/data/units、game/data/skills、game/data/reactions。当前图鉴 ' + units.length + ' 条（可操作 ' + units.filter((u) => u.group === 'playable').length + '，敌人 ' + units.filter((u) => u.group === 'enemies').length + '）；完整名单与逐条技能以游戏数据为准。');
P('- 发行状态与系统需求：site/src/data/release.json（已在本表 DL-02、DL-03 列出当前值）。');
P('- 占位符登记：site/src/data/placeholders.json；画廊图注与说明：已在本表 §7 列出。');
P('- 站点数字（章节数、脚本数、套件数、断言数、单位数、技能数、地图数、UI key 数、测量日期、构建日期）：构建时写入 site/src/data/generated/facts.json，页面只读不写；本表中的数字供阅读参考，不要直接改。');

P('');
P('---');
P('');
P('本文档由 site/tools/export_copy_sheet.mjs 于 2027-01-01 生成。改完文案后如需重新生成空白总表，可运行 node site/tools/export_copy_sheet.mjs（会覆盖本文档，请先保存你的修改）。');

fs.writeFileSync(OUT, out.join('\n') + '\n', 'utf8');
console.log('[copy-sheet] wrote', OUT, '| lines', out.join('\n').split('\n').length, '| chars', out.join('\n').length);
