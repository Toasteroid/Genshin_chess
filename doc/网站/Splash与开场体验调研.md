# 首页 Splash 与开场体验调研

> 调研日期：2027-01-01。对象：本站（《寂静的春天》GitHub Pages 预览站）首页 Splash，以及对主流游戏官网、企业官网、项目/作品集网站的横向观察。
>
> 关联文档：[GitHub Pages 设计方案](GitHubPages_设计方案.md)、[游戏官网设计学习：五站调研与 Pages 迁移](游戏官网设计学习_五站调研与Pages迁移.md)、[主页宣传插画调研](主页宣传插画_电影海报构图调研与候选方案.md)。
>
> 说明：官网与作品集会频繁改版，文中的案例描述以调研当天能打开到的页面为准；设计原则部分引用 Nielsen Norman Group、W3C WCAG、MDN、web.dev、Codrops 等公开资料，链接见文末。

## 0. 结论先行

本站现在的 Splash 已经比常见的小工作室官网讲究：它不加载额外图片，直接拿首屏第一张主视觉当背景，按一次会话只播一次，能跳过，也照顾了减少动效偏好。它的问题不在"不够花哨"，而在三件事：

1. **时长与首屏内容无关**：固定 2.55 秒后自动退场，首屏图或字体没就绪时也照退；底部那根 2.45 秒的进度条只是装饰，不是真实加载进度。
2. **片头标题与 Hero 大标题重复**：Splash 里已经出现过"寂静的春天 / THE SILENT SPRING"，退场后 Hero 立刻再出现一次同样文字。视觉上是"淡出再淡入"，而不是一次有因果的交接。
3. **缺少电影感的核心动作**：现在是透明度溶解。真正令人记住的开场通常有一个明确的镜头语言：幕布拉开、画框收束、景别推进、标识落定，然后交给首屏。本站的首屏主视觉本身带 1.07→1.01 的缓慢推镜，但它在 Splash 期间就开始了，揭幕时最好的那一段动势已经过去。

对本站，最划算的升级不是加长动画或上 WebGL，而是：**把 Splash 缩短到 1.7–2.0 秒；把退场绑定到首屏图/fonts 真正就绪（带 2 秒级超时兜底）；把"片头标题退场"与"Hero 标题入场"做成同一次镜头交接；把装饰进度条换成真实就绪或干脆去掉；补齐无障碍语义与回访策略。** 这一步低风险、不加资源、不拖慢站点，观感提升最明显。第二步再考虑幕布/画框式揭幕、雪尘粒子、可选的音效开关。

行业并不存在"越长的开场越高级"。企业官网、SaaS、产品发布页的主流选择是**根本不挡内容**；游戏官网和创意机构用开场，是因为它们卖的第一件东西是氛围和美术，而且往往有明确的"点击进入"动作来解锁声音或全屏。两类场景的目标不同，不能直接照搬。

## 1. 先把五种东西拆开

中文里大家常把所有"进站前看到的东西"都叫 Splash，其实它们在体验里承担的任务不同：

| 形态 | 用户在等什么 | 典型时长 | 是否应该反映真实加载 | 适合谁 |
|---|---|---|---|---|
| 片头 / 标题序列 Title sequence | 等一个态度、一种气氛 | 1–3 秒，可跳过 | 否，它是内容不是进度 | 游戏、电影、音乐、品牌站 |
| 预加载 Preloader | 等资源真正下载完 | 只在资源重时出现 | 是 | WebGL、重视频、作品集、活动微站 |
| 局部加载态 Skeleton / spinner | 等某个模块的数据 | 组件级 | 是 | SaaS、后台、内容流 |
| 入口页 / 点击进入 Gate | 用户主动点"进入" | 用户决定 | 否 | 需要解锁声音/全屏/年龄确认的沉浸站 |
| 转场 Transition | 从上一画面到下一画面 | 0.3–0.8 秒 | 否 | 所有需要连贯感的站 |

本站的 Splash 本质是**片头**，不是预加载。它用时间控制节奏而不是资源加载，这是合理的；不合理的是它放了一根"假装在加载"的进度条，又用固定时长结束，让人误以为它在等什么。

## 2. 各类网站现在怎么做

### 2.1 游戏官网：主视觉本身就是产品

游戏官网的第一屏通常先给世界观和角色，而不是先给公司介绍。常见形态有三种：

- **全屏主视觉入口站**：米哈游系与鹰角系的若干官网（如 [Genshin Impact 国际站](https://genshin.hoyoverse.com/en/)、[Arknights Global](https://arknights.global/)）把官网做成一个独立的入口客户端：全屏主视觉、章节/区域切换、少量文字，首屏 HTML 极简，内容交给脚本渲染。这类站点常配"点击进入"、声音开关或版本活动页；具体形态随版本迭代，不能当作固定模板。它们的共同点是：主视觉足够强，入口本身就是内容。
- **内容聚合型品牌站**：以 [Riot Games 官网](https://www.riotgames.com/en) 为代表，首页是新闻、游戏矩阵、视频和赛事入口的集合，打开就是内容，不做全屏遮挡。
- **把宣传片当内容放，而不是当门**：不少 3A 游戏官网把 CG、预告片、开发者视频放在媒体中心供用户主动点播，而不是强迫每个访客先看完。例如《魔兽世界》的过场动画位于媒体库中，用户想看的才会播放，见 [World of Warcraft Media Gallery](https://worldofwarcraft.blizzard.com/zh-cn/media/video/visions-of-nzoth-intro-cinematic)。

**值得学的**：把最强的一张美术放在第一帧；主视觉与站点使用同一套美术资产；如果要有入场，入场时间要短且明确可跳过。
**不要照搬的**：重客户端式入口对静态站太重（SEO、首屏性能、无 JS 可读性都吃亏）；独立小站没有持续更新的海量宣发素材，做一个空壳入口页很容易只剩"仪式感"。

### 2.2 工作室 / 作品集 / 创意机构：开场就是作品的一部分

Awwwards、Codrops 上被反复讨论的开场页几乎都来自工作室、个人作品集、实验性产品页。它们的第一目标是展示工艺和审美，所以愿意投入一个精编 Preloader。两个有细节的参考：

- [Codrops：Goodgrowth: Boot Sequences, Spinning Discs, and the Art of the Portfolio（2026-08-27）](https://tympanus.net/codrops/2026/08/27/goodgrowth-boot-sequences-spinning-discs-and-the-art-of-the-portfolio/)：作者先做了一张 "Insert Disc" 入口屏，明确为了确保声音能在用户手势后播放；随后是带真实加载数字的预加载页，数字直接嵌进 Logo 字符里；再让作品缩略图以角度与半径解算的方式螺旋收拢，最后才进入主页。这里"惊艳"来自三个手工细节：声音的合法解锁、进度与品牌字形绑定、预加载到主内容的连续变换。
- Awwwards 获奖案例 [SALT AND PEPPER](https://workspace.ru/awards/en/cases/freshman/)（作品集站，Site of the Day / WDA 2026 入围）同样用 Loader 作为品牌气质的一部分，案例页把 Loader 与动效风格单独列出。

Codrops 的 [preloader 标签页](https://tympanus.net/codrops/tag/preloader/) 里积累了从 SVG 线性绘制、纯 CSS Loader 到整页预加载过渡的教程（最早到 2012 年），说明这是个长期存在、但主要服务于"体验型站点"的手法。

**值得学的**：如果要有开场，就让它与首屏有连续的动作和视觉母题，而不是加载条转完切一刀；加载数字/进度如果出现，应该诚实。
**不要照搬的**：作品集首页内容少、交互重，可以拿 2–4 秒做气氛；一个有 48 个页面、需要被搜索到、需要快速给玩家信息的游戏官网站，不能把每次访问都当成看 Showreel。

### 2.3 企业 / SaaS / 产品发布：内容先到，动效后到

- [Stripe](https://stripe.com/)：打开即首屏标题、产品说明、行动按钮，没有全屏遮挡；动效集中在局部演示和滚动段落。
- [Apple iPhone](https://www.apple.com/iphone/)：没有独立 Splash，首屏直接是产品主视觉与导航；惊艳感来自长页面的滚动叙事、产品渲染和材质演示，而不是进站前的黑屏。
- Riot Games 首页、多数 Google / Microsoft 产品页同理：不做全站遮挡，保证首屏信息、SEO 和可访问性。

这类站点的共识是：**用户是带着任务来的。** 任何延迟首屏的装饰都必须有明确回报；回报不够就删。PageSpeed / 搜索引擎也不会因为你有一段开场动画而加分。

### 2.4 系统级启动画面：品牌连续性，不是加载动画

移动端与桌面应用也有"启动画面"，但目标与网站不同：Apple 的 Launch Screen 与 Android 的 Splash Screen 是系统在应用进程冷启动时显示的过渡快照，用来让用户确信"点对了应用、它正在启动"，而不是用来展示 3 秒品牌动画。Android 官方文档也强调启动画面应保持短暂并尽快进入应用内容，常驻的自定义动画会拖慢启动感受。

对网站的启发只有一条：**第一帧就要有品牌与画面，不要白屏或黑屏。** 本站已经做到了。

## 3. 业界公认的底层原则

### 3.1 时间预算：1 秒、10 秒与"感知时间"

Nielsen Norman Group 的经典三阈值至今仍好用：**0.1 秒**内响应被视为"瞬时"；**1 秒**左右用户仍能保持思路连贯；**10 秒**是注意力的极限，超过就会离开或做别的事。开场动画每多 1 秒，都是在花用户注意力的预算，而这份预算本可以花在主视觉、故事或下载入口上。

这不等于"超过 1 秒的动画都错"，而是说：超过 1 秒的每一段都必须值得，并且要让用户能立刻结束它。本站目前从起播到 Hero UI 完全稳定大约 3.4 秒（2.55 秒停留 + 0.3 秒淡出 + 0.55 秒 Hero 叠入），接近"注意力开始游移"的区间；对一个已经知道站点的回访者，这段明显偏长。

### 3.2 首屏内容与 LCP

web.dev 的 [Largest Contentful Paint（LCP）](https://web.dev/articles/lcp) 解释了为什么"主要内容尽快画出来"是 Core Web Vitals 的核心。LCP 的推荐良好阈值是 **2.5 秒**以内。需要注意，如果真正的首屏内容被一层开场遮住，LCP 时间看起来漂亮并不等于用户"看到了"——**转场应该发生在首屏内容就绪之后，而不是用一个定时器赌它已经好了。**

对本站的具体含义：首屏第一张主视觉（目前是 2880×1620 WebP）与标题字体是揭幕时必须就绪的元素，应该用加载完成/解码完成信号来触发退场，并设置硬超时兜底，避免图慢时先露出半张图。

### 3.3 动效偏好与无障碍

- **WCAG 2.2 SC 2.2.2 Pause, Stop, Hide（A）**：自动开始、持续超过 5 秒、且与其它内容并行的移动/闪烁/滚动信息，必须提供暂停、停止或隐藏机制。本站 Splash 动画本身不足 5 秒，不受这一条直接触发；但全站还有无限滚动的 ticker、自动轮播的 Hero，这些才是这条标准真正约束的对象。
- **WCAG 2.2 SC 2.3.3 Animation from Interactions（AAA）**：由交互触发的动效应可关闭，除非是功能必需。MDN 的 [prefers-reduced-motion](https://developer.mozilla.org/en-US/docs/Web/CSS/@media/prefers-reduced-motion) 也明确提醒：缩放、平移大物体等动效可能触发前庭障碍用户的不适。本站已经尊重 prefers-reduced-motion，这是加分项；后续做镜头推进时也要继续尊重，不要只关掉 Splash 而让 Hero 继续大幅缩放。
- **语义与焦点**：开场覆盖层如果是装饰性的，容器可以保持 role="presentation" / aria-hidden，但跳过按钮必须是真实的 button，有可见焦点，能被 Tab 到达、能被 Enter/Space 触发；如果整个开场是一段需要被理解的对话，则应使用 dialog 语义并管理焦点。当前实现在这一点上还有改进空间。
- **声音**：浏览器普遍限制未经用户手势的有声自动播放（见 [MDN Autoplay guide](https://developer.mozilla.org/en-US/docs/Web/Media/Guides/Autoplay)）。如果未来加入环境音/音效，必须通过明显的开启按钮或"点击进入"来解锁，并记住静音偏好；不要默认外放。

### 3.4 真实进度 vs 假进度

Baymard 在 [Progress Indicators for UI/UX](https://baymard.com/blog/progress-indicator-ui-ux) 中总结过进度指示的核心价值：让用户知道系统在工作、还要多久，从而降低不确定感。但如果进度条只是按固定秒数走，它就会从"信息"变成"舞台道具"：用户很快能察觉它和真实加载无关，信任反而受损。

本站的进度条是 2.45 秒线性填满的装饰条，且 aria-hidden。它不骗读屏用户，但会骗眼睛。两条路：要么把它绑定到真实就绪（hero 图解码 + 首屏字体 ready + 最短展示时间），要么承认这是标题序列，把它改成与文字/线条同步的节奏装饰，而不是看起来像加载进度。

### 3.5 不挡路原则：可跳过、可深链、可重播

- **可跳过**：首次访问也必须有醒目的 Skip，点击、Escape、Enter、Space 都应有反馈；跳过要立即生效，不要再播退场动画的完整时长。
- **可深链**：带 hash、带具体路由（如从分享链接直接打开某章节页）、或二次访问时不应强制开场。本站目前对首页 hash 与子页面不播 Splash，逻辑方向正确。
- **可重播**：给愿意再看一次的访客留入口（目前是 ?splash=1），但不要放在干扰阅读的位置。
- **不阻断内容**：HTML 里的真实内容始终在 DOM 中，开场只是覆盖层；这样即使脚本失败或用户禁用 JS，站点仍然可读。本站采用的就是覆盖层而不是"等动画解锁再注内容"，方向是对的。
- **回访策略**：按会话记忆（sessionStorage）是最轻的；如果希望"一天只看一次"或"只在重大版本更新时播放"，可以用带版本号与时间戳的 localStorage，但要提供无痕可用的兜底。

### 3.6 连续感比堆积特效更重要

从 Splash 退到 Hero 的 300–800 毫秒，是用户感受"这个站很贵"或"这个站很糙"的关键窗口。有效的连续感来自：

1. **同一张美术**：Splash 背景就是 Hero 第一张图，退场时背景不要重载、不要闪黑。本站已经做到。
2. **可追踪的视觉锚点**：片头标题的某个元素（竖线、字标、副标题）在退场时落在 Hero 标题的同一位置，再让 Hero 文案从它周围展开；或者反过来，Hero 标题从片头字标里"长出来"。比交叉淡入高级得多。
3. **镜头连续性**：从轻微推近的静帧收回到 Hero 的构图，而不是先放大再跳回。Hero 的 Ken Burns 推镜应该从揭幕那一刻才开始，而不是幕后自己播了一半。
4. **时间上的错峰**：背景先稳定，标题再退，辅助信息最后出现；不要所有元素同时淡出淡入。

### 3.7 动效性能与成本

CSS 的 opacity、transform、clip-path 动画在合成层上代价低；filter（大范围 blur）、修改布局属性、canvas/WebGL 逐帧重绘代价高。本站已经选择了纯 CSS 的 opacity/transform/clip-path 方案，没有额外库和外链请求，这是很值得保留的工程基础。升级时优先再加 CSS 层的能力，其次才是轻量 canvas 粒子；只有当开场本身是核心卖点（作品集、活动微站）时才考虑 WebGL。

### 3.8 导航转场：View Transitions 是另一条路线

现代浏览器已经提供 [View Transitions API](https://developer.mozilla.org/en-US/docs/Web/API/View_Transition_API)，可以在同文档视图切换（SPA）与跨文档导航（MPA）之间做平滑过渡。Chrome 官方文档 [Smooth transitions with the View Transition API](https://developer.chrome.com/docs/web-platform/view-transitions) 提供了同文档与跨文档两套玩法。

对本站（零依赖静态多页面站）来说，它不解决"首页 Splash"，但可以用于**列表页→详情页**等站内导航的渐进增强：支持的浏览器获得更连贯的过渡，不支持的浏览器照常跳转。可以作为独立课题，优先级低于首页开场本身。

## 4. 令人惊艳的开场通常赢在哪

把优秀案例拆开看，"惊艳"往往不是特效数量，而是几件很具体的事：

| 手法 | 具体做法 | 适合 | 代价与注意事项 |
|---|---|---|---|
| 字形与排版编排 | 衬线中文大字配窄体英文、细线生长、遮罩逐行升起；标题与副标题错开 200–400ms | 几乎所有品牌站 | 中文字体加载体积大，必须子集化并 preload；别让 FOUT 打断揭幕 |
| 标识落定 | 先用 2–3 秒给工作室徽记/字标一个小动作（细线、星芒、音效），再交给作品标题 | 有辨识度的独立工作室 | 别放公司简介长句；一次只做一个动作 |
| 幕布/画框/光阑 | 上下黑边收束再打开、胶片遮罩撤走、圆形光阑扩张，露出完整主视觉 | 电影感强烈的游戏/影像站 | 需真机验证宽高比与移动端；避免大面积高帧率模糊 |
| 景别推进与落定 | Splash 背景从 1.06 缓慢推到 1.02，退场时停止并交给 Hero 的 1.04→1.01 | 有强主视觉的站 | 与 Hero 动画时间轴统一，别两边同时跑 |
| 同一元素的跨阶段变形 | 片头标题缩小/上移成为 Hero 眉标，或字标笔画延伸为分隔线 | 品牌资产明确的站 | 需要精确到像素的布局与响应式规则，受益也最大 |
| 诚实进度 | 数字/线条绑定真实 decode/字体加载，加载完成即结束，最短展示约 0.6 秒 | 有重资源的微站/作品集 | 静态站无需真预加载；没有真实等待就别伪造 |
| 声音设计 | 风、冰裂、很轻的钟声或三音 Motif，由用户手势开启，有静音与记忆 | 游戏/电影/音乐 | 自动播放会被拦；永远别默认外放；提供明显开关 |
| 雪尘/火星等粒子 | 低频、低密度、与鼠标/镜头有弱交互的小粒子 | 冬季、电影感主题 | 需尊重 reduced-motion；移动端降密或关闭；别盖住文字与 CTA |
| 点击进入 Gate | 全屏主视觉 + 明确的"进入"按钮，点击同时解锁声音/全屏 | 活动页、预告站、强音频体验 | 多一次点击，一定有用户流失；必须有非 JS/低端回退；不适合作为普通官网默认 |
| 章节式开场 | 2–3 个短镜头讲完一句主题，可跳过 | 有大宣发素材的项目 | 制作成本高，且需要持续维护；独立站维护不起 |

回到游戏官网的语境：真正让人记住的往往不是"进站动画多长"，而是**进站后的第一屏是否立刻值得那张门票**。如果主视觉、标题排版和首屏动效本身不够好，再长的片头也只是把失望推迟 3 秒。

## 5. 对本站当前 Splash 的审计

### 5.1 现状拆解

实现分布在三个文件：

- [site/tools/lib/core.mjs](../../site/tools/lib/core.mjs)：splashMarkup() 生成覆盖层 DOM；SPLASH_HEAD_SCRIPT 在首帧前内联执行，根据 ?splash=0、URL hash、sessionStorage 的 lfs_intro_seen、?splash=1 与 prefers-reduced-motion 决定是否给 html 加上 splash-on（强制重播 + 减少动效时加 splash-static）。
- [site/src/styles/splash.css](../../site/src/styles/splash.css)：覆盖层 display:flex、position:fixed、z-index:400；背景不引自己的图，直接露出 Hero 第一张主视觉；splash-on 期间隐藏站点 header 与 Hero 文案/控制条；标题各元素在 0.15–0.86 秒之间依次入场；底部 2px 进度条 2.45 秒线性走满；退场是 opacity 0.3 秒；Hero UI 以 opacity 0.55 秒、延迟 0.24 秒淡入；移动端与 max-height:560px 有单独排版；reduced-motion 下禁用动画并提供静态卡。
- [site/src/scripts/app.js](../../site/src/scripts/app.js)：2550ms（减少动效时 600ms）后自动 finishSplash()；点击覆盖层、Skip 按钮、Escape/Enter/Space/任意单字符键都会跳过；退场后重置滚动位置并移除节点；首屏 Hero 轮播与定时器在 Splash 后方照常运行。

### 5.2 已经做对的部分

- **没有额外的 Splash 图片请求**，首屏主视觉就是背景；打开页面时不会出现"先黑屏再加载图"。
- **首帧即显示**：SPLASH_HEAD_SCRIPT 在 head 内同步执行，先加 class 再绘制，避免了先闪一下 Hero 再出现 Splash 的闪烁。
- **一次性与可重播**：sessionStorage + ?splash=1 的组合简单可靠。
- **可跳过**：Skip 按钮、点击、键盘都能结束；跳过不会有二次等待。
- **尊重减少动效**：prefers-reduced-motion 下默认不播，?splash=1 强制时静态显示，不播动画。
- **连续背景**：Splash 与 Hero 共用第一张主视觉，退场时背景没有重新加载或闪黑。
- **纯 CSS 动效**：无外部库、无阻塞脚本，成本低。
- **文案克制**：工作室名、标题、英文名、一句 Slogan、一条数据与跳过提示，没有塞大段介绍。

### 5.3 可以更好的地方

按收益排序：

1. **时长固定，且没有与首屏就绪状态绑定**。2.55 秒是按时钟结束，而不是按"主视觉解码完成、标题字体就绪"结束。慢网下可能出现揭幕时首屏图还在解码/字体替换；快网下又白白多等。建议：以首屏图 decode() 与 document.fonts.ready 为就绪条件，设置最短展示约 0.8–1.0 秒、最长等待约 1.8–2.0 秒，完成即退。首屏加载本来就是最快的路径，不需要为它多等。
2. **片头标题与 Hero 标题重复，且退场是纯透明度**。可以改成"片头标题上移/遮罩收起，Hero 标题在其下方接棒"的接力；至少让 Splash 标题退场比 Hero UI 入场快一点，错开两者的重叠时间。更好的做法是共享同一基线或同一竖线锚点。
3. **Hero 推镜在 Splash 期间偷偷开始**。Hero 第一张图的 8.5 秒 zoom 在页面加载时就跑了，揭幕时已经过去 2.5 秒。建议给 Hero 的入场动画加一个延迟或暂停控制，等 Splash 开始退场时再启动，把最完整的推镜留给观众。
4. **进度条是时间装饰**。要么删掉，要么绑定真实就绪；如果保留装饰属性，就别让它看起来像加载百分比。
5. **无障碍细节**：覆盖层容器是 role="presentation" 但内含跳过按钮；键盘监听是 document 级别且任意键（包括 Tab）都会触发跳过；没有把焦点送到跳过按钮，也没有对读屏用户说明这是开场覆盖层。建议：把跳过按钮做成真正的可控焦点，提供 Escape/Enter/Space 与点击；容器加合适的 aria 属性；跳过或自然结束后不把焦点留在已移除的节点；开场期间用 aria-live 或 sr-only 文案说明状态。另外，reduced-motion 强制静态卡只显示 600ms 就消失，实际阅读时间偏短，可以给静态卡同样 1.2–1.5 秒或由用户关闭。
6. **回访策略只有 sessionStorage**。同会话内刷新不会重播（已做到），但第二天、下一周再来还会播 2.5 秒。建议考虑带版本的 localStorage（例如 24 小时内只播一次），同时保留 ?splash=1 与 ?splash=0。对回访者，直接进入 Hero 配合一个更短的标题入场，比重复整段片头体验更好。
7. **没有利用声音，但也不必强行加**。本站的基调是安静的雪夜电影感，可以在点击进入的前提下加很轻的风雪/冰晶音效作为可选开关，但默认静音、与星座粒子一样克制；千万不要自动播放。
8. **跨页导航仍然是硬跳转**。这不是 Splash 的锅，但如果后续想让"霜夜映画"的整体电影感更完整，可以评估跨文档 View Transitions 的渐进增强（先做首页→章节详情这一条路径），而不是继续给首页加料。

## 6. 四条可选路线

| 路线 | 做法 | 改造成本 | 体验收益 | 风险 | 建议 |
|---|---|---|---|---|---|
| A. 精修保留（推荐先做） | 保持覆盖层与共用主视觉；时长改成"就绪驱动 + 最短 0.9s/最长 1.9s"；片头与 Hero 标题做接力；Hero 推镜延后到揭幕；进度条改为真实就绪或移除；补齐 aria/焦点/静态卡时长；仍按会话一次 | 低；只动 core.mjs、splash.css、app.js 与站点守卫 | 高；几乎不增加资源，解决最明显的重复与拖时问题 | 低；需回归 reduced-motion、移动端、?splash=0/1、hash 与滚动复位 | **优先做** |
| B. 电影感升级（第二步） | 在 A 的基础上加：上下画框（letterbox）收束/拉开或遮罩揭幕；背景 1.045→1.00 景别落定；稀疏雪尘粒子；可选声音开关；标题落定动作；总时长仍 ≤2.2s | 中；需要新 CSS 动画、少量 JS 状态与开关、更细的移动端适配 | 高；能形成"电影开场"记忆点，与霜夜映画方向一致 | 中；长帧、字体切换、移动端性能与可访问性需要真机验证 | 在 A 稳定后做，做 A/B 测试 |
| C. 入口页（点击进入） | 全屏主视觉 + 大按钮"进入"，点击后解锁声音/全屏并进入站点 | 中高；需要维护入口页与回退路径；所有站内链接需考虑绕过 | 取决于音频/主视觉质量；对首次访客有仪式感 | 高；多一次点击流失，对 SEO/分享链接/无 JS 不友好 | **只用于特别活动页/预告微站**，不作为主站默认 |
| D. 直接 Hero 入场（无 Splash） | 首屏直接显示主视觉与标题，用 0.6–0.9s 的错峰入场让标题/按钮从画面中浮现；无遮挡 | 低到中；删除或跳过 Splash，重排 Hero 入场动画 | 高；首屏最快，回访体验最好；贴近 Apple/Stripe 的内容优先策略 | 低；失去"开场仪式感"，需要 Hero 自身的动效撑住第一印象 | 可与 A 结合：**首次/新版本播 A，回访直接走 D**；用 A/B 对比决定 |

## 7. 推荐落地规格

### 7.1 推荐采用：A + 回访分流

- **首次访问（或 24 小时内首次）**：播放 A 方案的精修片头，总时长目标 1.8 秒，绝对不超过 2.4 秒。
- **同一会话/24 小时内回访**：跳过覆盖层，让 Hero 直接做 0.7 秒的错峰入场（D 方案）——不再让熟客看第二遍同一段片头。
- **移动端、prefers-reduced-motion、带 hash/深链、脚本失败**：一律直接给 Hero，或只显示可关闭的静态品牌卡。
- **?splash=1**：允许重播精修片头；**?splash=0**：强制跳过。

### 7.2 时间轴草案（首次访问）

| 时间 | 发生什么 | 实现要点 |
|---|---|---|
| 0–120ms | 覆盖层首帧可见，背景是第一张 Hero 主视觉，标题与细线开始入场 | 内联 head 脚本照旧先加 class；不等待网络 |
| 150–650ms | 工作室字标、主标题遮罩 Reveal、英文副题与 Slogan 依次错峰入场 | 只用 opacity/transform/clip-path；中文字体已 preload |
| 约 700ms | 首屏图 decode 与字体就绪检查完成；未完成则继续等到上限 1.9s | Promise.race([decode, fonts.ready, timeout])；失败也继续，不阻塞 |
| 1.7–1.9s 或用户跳过 | 开始退场：片头标题上移/遮罩收起 → 背景从轻微推近落定 → Hero 文案与控件错峰出现 | Hero 推镜从此处才启动；总退场 ≤0.6s；不交叉重叠两套标题 |
| 退场结束 | 移除覆盖层节点，恢复滚动，焦点回到页面 | 跳过按钮视觉保留；可加 sr-only 状态播报 |

### 7.3 验收清单

- **性能**：首屏 LCP 不因开场变慢；不新增阻塞资源；首屏图保持 fetchpriority="high"；字体仍为子集化自托管；退场前首屏图已解码（网络正常时）。
- **行为**：跳过按钮、点击、Escape、Enter、Space 均能立即结束；?splash=0、?splash=1、hash、回访存储行为符合预期；退场后滚动位置为 0 且可正常滚动；首屏轮播定时器不在 Splash 期间抢跑。
- **无障碍**：跳过按钮可聚焦、有可见焦点；覆盖层不困住焦点；读屏用户可获知开场状态；prefers-reduced-motion 下不播放位移/缩放，静态卡时长足够；无 >3Hz 闪烁。
- **响应式**：390×844、768×1024、1280×720、1440×900、1526×1090 无溢出、无标题折行、跳过按钮可点；max-height:560px 横屏可用。
- **降级**：禁用 JS 时站点内容正常；首屏图 404/超时时不卡死；外部存储被禁用时仍可访问。
- **数据**：至少记录 LCP p75、跳出率、Splash 跳过率、Hero 停留/点击率；A/B 对比"精修片头 vs 直接 Hero"，不要只凭感觉。
- **守卫**：站点 check_site.mjs 增加静态断言：Splash 只在首页、?splash=0/1 行为、prefers-reduced-motion 规则存在、退场兜底超时存在、不新增外链脚本等。

### 7.4 如果要走 B（电影感升级）再加的东西

- 用上下画框或竖向遮罩做一次开合，替代单纯 opacity 淡出；画框打开时让背景同步从 1.035 回落到 1.0。
- 在背景上叠一层极低密度雪尘/冰晶（CSS 或 canvas 均可，粒子数控制在几十以内），可轻微随鼠标漂移，但在移动端与 reduced-motion 下关闭。
- 可选声音：由"进入"按钮解锁，默认静音；音效只做 2–3 秒的风/冰/低音氛围，可关闭并记忆，不自动播放。
- 仍然保留一个明显的跳过；总时长不加长，反而可以因为画面本身更有内容而缩短到 1.5 秒。

## 8. 业界共识清单（可直接执行）

1. 先问"用户来这里的第一任务是什么"，再决定是否要开场；内容型首页默认不遮挡。
2. 开场的第一帧必须已经有品牌与画面，不能白屏等资源。
3. 时长控制在 1–2 秒级；超过 1 秒就要给跳过；超过 2.5 秒必须有非常强的理由。
4. 不要用定时器假装加载；有真实等待就让进度反映真实等待，没有就承认它是片头。
5. 背景与首屏共用一张主视觉，退场不重载、不闪黑。
6. 片头与 Hero 必须是一次交接，不是两次重复的标题。
7. 首屏内容与字体就绪后再退场，并保留硬超时兜底。
8. 尊重 prefers-reduced-motion；跳过、静音、减少动效都要可被用户控制。
9. 声音必须由用户手势解锁，默认静音，可记忆。
10. 只按会话或时间记住"已看过"，提供重播入口，不反复骚扰回访者。
11. 任何开场都不应挡住深链、分享页、搜索引擎和禁用 JS 的用户。
12. 用数据决定要不要保留：LCP、跳过率、Hero 点击率、回访行为，而不是只看"第一次看很酷"。

## 9. 参考资料

1. Jakob Nielsen, *Response Time Limits: Article by Jakob Nielsen*, Nielsen Norman Group. https://www.nngroup.com/articles/response-times-3-important-limits/
2. W3C WAI, *Understanding Success Criterion 2.2.2: Pause, Stop, Hide (WCAG 2.2)*. https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide
3. W3C WAI, *Understanding Success Criterion 2.3.3: Animation from Interactions (WCAG 2.2)*. https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions
4. MDN Web Docs, *prefers-reduced-motion CSS media feature*. https://developer.mozilla.org/en-US/docs/Web/CSS/@media/prefers-reduced-motion
5. web.dev, *Largest Contentful Paint (LCP)*. https://web.dev/articles/lcp
6. web.dev, *Optimize Largest Contentful Paint*. https://web.dev/articles/optimize-lcp
7. MDN Web Docs, *View Transition API*. https://developer.mozilla.org/en-US/docs/Web/API/View_Transition_API
8. Chrome for Developers, *Smooth transitions with the View Transition API*. https://developer.chrome.com/docs/web-platform/view-transitions
9. Matt Stone, *Goodgrowth: Boot Sequences, Spinning Discs, and the Art of the Portfolio*, Codrops, 2026-08-27. https://tympanus.net/codrops/2026/08/27/goodgrowth-boot-sequences-spinning-discs-and-the-art-of-the-portfolio/
10. Codrops, *preloader* tag archive. https://tympanus.net/codrops/tag/preloader/
11. Workspace Digital Awards, *Case "SALT AND PEPPER: Portfolio website for a Canadian production company"*. https://workspace.ru/awards/en/cases/freshman/
12. Baymard Institute, *Progress Indicators for UI/UX: Definition & Ecommerce Best Practices*. https://baymard.com/blog/progress-indicator-ui-ux
13. MDN Web Docs, *Autoplay guide for media and Web Audio APIs*. https://developer.mozilla.org/en-US/docs/Web/Media/Guides/Autoplay
14. Apple Human Interface Guidelines, *Launching*. https://developer.apple.com/design/human-interface-guidelines/launching
15. Android Developers, *Splash screens*. https://developer.android.com/develop/ui/views/launch/splash-screen
16. 公开官网（2027-01-01 访问，页面会随版本更新）：Genshin Impact https://genshin.hoyoverse.com/en/ ；Arknights Global https://arknights.global/ ；Riot Games https://www.riotgames.com/en ；Stripe https://stripe.com/ ；Apple iPhone https://www.apple.com/iphone/ ；World of Warcraft Media Gallery https://worldofwarcraft.blizzard.com/zh-cn/media/video/visions-of-nzoth-intro-cinematic
