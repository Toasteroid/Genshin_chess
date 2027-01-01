
# GitHub Pages 文案总表（回填用）


生成日期：2027-01-01  

适用站点：site/ v5「霜夜映画」（48 页 + 404）  

生成脚本：site/tools/export_copy_sheet.mjs

这份文档收拢了网站上由站点自己写的全部文案，按页面和编号列出。你直接在里面改字，改完告诉我「回填文案」，我按编号写回源码，再重新构建并跑站点守卫。数据不是站点写的（章节简介、角色技能等）在 §16 单独说明，不在这份表里改。

## 0. 修改与回填约定


1. 每条都有编号（如 H-03、G-02）。只改引用块里「> 」后面的文字，编号和「来源」不要动。

2. 段落之间留一个只有「>」的空行。「[文字](地址)」是链接，「**文字**」是加粗；可以改文字，别把方括号、圆括号、星号删掉。不想要链接或加粗，在旁边写一句说明，我来处理结构。

3. 不要写入间隔号 U+00B7 与竖线 U+007C，站点守卫会拦住。要分隔就用斜杠、双斜杠、破折号、逗号或空格。

4. 数字、日期、版本号、章节事实不确定就先别改；要改可以写成「待确认」并加一句备注。

5. 想删掉整条，在标题旁写「删」；想新增一段，写「新增：……」，结构上的事交给我。

6. 改完保存文档即可。回填后我会重新跑构建与守卫（当前 4321 项），并把结果发给你。

## 0.1 插件安装与 AI 味审计摘要


- 宿主环境：DeepSeek Harness 0.2.0-rc.2，@deepseek-ai/cordis 4.0.4，Node 24.14.0。

- dsh-deai-style：已安装（github:wsfangyou/dsh-deai-style，0.1.0）。peer 依赖 @deepseek-ai/cordis 4.0.4 与宿主版本一致，@deepseek-ai/dsh-system-prompt ^0.2.0-rc.2 与宿主 0.2.0-rc.2 一致，无 engines 限制。已在 profile 覆盖层启用（enabled: true，scope: full，register: general），本轮文案按它的规则写：去掉套话和填充词，句长与段落长短拉开，不写整齐的三段排比和总结式收尾，多用具体名词、数字和场景。

- dsh-story-weaver：没有安装。已核对全部已发布版本：0.8.1 到 0.8.6 要求 DSH >=0.2.2-rc.3、cordis ^4.1.0；0.9.x 到 1.1.0 要求 DSH 0.3.x；1.1.1 要求 DSH 0.4.x。当前宿主 0.2.0-rc.2 与 cordis 4.0.4 都不满足；按你的要求没有安装不兼容插件。

- 审计发现的主要问题：首页有宣言式的对偶句（「不是……而是……」「不需要……本来就……」「一个人做 X，也一个人做 Y」），有整齐的三段排比和空泛收尾；部分页面摘要还是模板腔（「面向……的档案」「展示……的网页优化版本」）；FAQ 与致谢里的字体清单没跟上新版站点；404 页有一段终端玩笑；三篇日志的小标题过于对仗。

- 本轮已改：首页标语、故事区、群像区、画廊区、开发日志区、工作室区、获取区；游戏介绍导语与「适合谁」；贝特佳勒湖与演习章节的补充文案；工作室自述；FAQ 字体条目；致谢字体清单（补上思源宋体与 Bebas Neue）；404 去掉终端玩笑；三篇日志的小标题、摘要与部分语气；页脚末行；首页 SEO 标题。

- 没有动的事实：章节数量、地图尺寸、波次、剧本段数、测试与脚本数字、版本号、日期、角色与技能名。开篇诗篇原文没有改。

- 本地预览：http://127.0.0.1:8899/Genshin_chess/ （本地预览服务器，改动源码后刷新即可看到）。

## 1. 全站通用与微文案


这一节是每一页都会出现的导航、页脚、Splash、404 与按钮等。引用块里一行对应一个界面文字，按顺序排列；可以按行改。

### S-01 站点名称与署名

来源：site/src/content/pages.mjs → siteInfo；多处引用

**中文名**

> 寂静的春天

**英文名**

> THE SILENT SPRING

**工作室署名**

> LUNAR-FLARE STUDIOS

### S-02 顶部导航（含下拉与按钮）

来源：site/tools/lib/core.mjs → headerMarkup

**导航项（按显示顺序）**

> 首页
> 游戏介绍
> 总览 / OVERVIEW
> 玩法与系统 / SYSTEMS
> 章节
> 角色与敌人
> 画廊
> 开发日志
> 工作室
> 关于工作室 / STUDIO
> 技术与架构 / STACK
> 常见问题 / FAQ
> 制作与致谢 / CREDITS
> 获取 / DOWNLOAD

**移动端菜单按钮**

> MENU

**无障碍标签**

> 主导航
> 寂静的春天 首页

### S-03 页脚

来源：site/tools/lib/core.mjs → footerMarkup

**品牌**

> LUNAR-FLARE / STUDIOS

**标语（与首页共用）**

> 我们只做用心的游戏。
> We just define some COOOOL things.

**实测行（数字由构建生成）**

> MEASURED 2027-01-01 / 368 SUITES / 12,511 ASSERTIONS / 0 FAIL

**栏目 GAME**

> 游戏介绍
> 玩法与系统
> 章节索引
> 角色与敌人
> 画廊

**栏目 STUDIO**

> 开发日志
> 获取
> 关于工作室
> 技术与架构
> 常见问题
> 制作与致谢

**栏目 LINKS**

> GitHub 仓库 ↗
> 字体与素材许可
> 重播开场

**底部大字装饰**

> THE SILENT SPRING

**版权行**

> © 2026 LUNAR-FLARE STUDIOS
> BUILD 2027-01-01 / V0.1.0-preview
> SOLO DEVELOPED / PERSONAL PROJECT

### S-04 开场片头（Splash）

来源：site/tools/lib/core.mjs → splashMarkup

**左上 / 右上**

> LUNAR-FLARE STUDIOS
> SOLO DEVELOPMENT / GODOT 4.7.2

**入口态**

> LUNAR-FLARE STUDIOS
> PRESENTS
> 点击进入
> 跳过片头
> 点击进入或按 Enter

**片头态中央**

> LUNAR-FLARE STUDIOS
> 寂静的春天
> THE SILENT SPRING
> We just define some COOOOL things.

**底部行（数字由构建生成）**

> 6 CHAPTERS PLAYABLE / 368 SUITES / 12,511 ASSERTIONS / 0 FAIL

**跳过与重播**

> 跳过片头
> 重播开场

### S-05 404 页面

来源：site/tools/pages/misc.mjs → buildNotFound；site/src/content/pages.mjs → notFound

**页头小标 / 英文行**

> ERR 404 // PATH NOT FOUND

**标题**

> 路径未找到

**正文**

> 至冬的雪原很冷，荒无人烟。野兽与妖精会在此处出没，但你不会。

**按钮**

> 返回首页
> 游戏介绍

### S-06 通用按钮与无障碍文案

来源：site/tools/pages/*.mjs、site/tools/lib/core.mjs

**按钮与提示**

> 跳到主内容
> 查看六章战役
> 获取 / 即将发布
> 查看章节详情
> 全部章节
> 查看全部档案
> 进入画廊
> 全部日志
> 关于工作室
> 查看获取方式
> GitHub 仓库
> 返回档案索引
> 点击进入
> 跳过片头
> 重播开场
> 关闭
> SCROLL

**轮播与图片**

> 主视觉
> 上一张主视觉
> 下一张主视觉
> 第 {序号} 张主视觉：{图片标题}
> 选择章节
> 项目速览
> 图片查看
> 放大查看：{图片说明}
> 跳过片头

### S-07 占位符与待补状态文案

来源：site/tools/lib/core.mjs → placeholder；site/tools/pages/misc.mjs

**占位块文字**

> IMAGE PENDING
> {待补内容}
> {占位符 id} / {计划尺寸}

**获取页占位按钮（守卫要求保留 release-button 字样，正式发行时替换）**

> [ PLACEHOLDER // release-button ] 发行包即将发布

## 2. 首页


### H-01 首屏标题区

来源：site/tools/pages/home.mjs → hero

**眉标**

> LUNAR-FLARE STUDIOS / SOLO DEVELOPED / GODOT 4.7.2

**主标题 / 英文**

> 寂静的春天
> THE SILENT SPRING

### H-02 首屏标语

来源：site/src/content/pages.mjs → home.taglineZh / home.taglineEn（首页与页脚共用）

**主文案**

> 我们只做用心的游戏。
> We just define some COOOOL things.

### H-03 首屏按钮

来源：site/tools/pages/home.mjs → hero

**按钮**

> 查看六章战役
> 获取 / 即将发布

### H-20 轮播 01：寂静的春天

来源：site/tools/pages/home.mjs → slides

**标题 / 英文 / 副题**

> 寂静的春天
> THE SILENT SPRING
> We just define some COOOOL things.

**图片说明（alt）**

> 残破的石拱下，风仙骑士薇斯纳与海妖少女沃雅妮莎隔着一枚工作室徽记相望，身后是风仙精灵与愚人众的群像。

### H-04 轮播 02：妖精村

来源：site/tools/pages/home.mjs → slides

**标题 / 英文 / 副题**

> 妖精村
> FAIRY VILLAGE
> 第一章 / 雪夜里的相遇

**图片说明（alt）**

> 在一切的故事开始之前，在一切的故事结束之后。妖精们的童话总是如此温柔，而至冬的雪不会。

### H-05 轮播 03：殿堂与火焰

来源：site/tools/pages/home.mjs → slides

**标题 / 英文 / 副题**

> 殿堂与火焰
> CHAPTER 02 / 04
> 贝特佳勒湖战役 / 第一次军事演习 上、下

**图片说明（alt）**

> 这是意志与意志的对峙。五百八十六年的执念化作了不可撼动的高山。

### H-06 轮播 04：复仇者们

来源：site/tools/pages/home.mjs → slides

**标题 / 英文 / 副题**

> 复仇者们
> THE AVENGERS
> 第五章 / 中央广场的汇合

**图片说明（alt）**

> “即使你变成了这副样子，我仍然能认出你啊，◼◼◼◼◼。”

### H-07 轮播 05：广场上的歌声

来源：site/tools/pages/home.mjs → slides

**标题 / 英文 / 副题**

> 广场上的歌声
> FROST AND WINGS
> KEY VISUAL / 主视觉

**图片说明（alt）**

> 她站在破旧的木箱上，如同至冬历史上最伟大的歌手，也如同接过白沙皇意志的传承人。

### H-08 速览条

来源：site/tools/pages/home.mjs → tick

**内容（数字由构建生成）**

> SOLO STUDIO / GODOT 4.7.2 / 6 CHAPTERS PLAYABLE / 37 UNITS / 65 SKILLS / 11 MAPS / 368 TEST SUITES / 12,511 ASSERTIONS / 0 FAIL / MEASURED 2027-01-01

### H-09 故事区：标签与标题

来源：site/tools/pages/home.mjs → story

**区块标签**

> 01  STORY / 故事

**标题**

> 长冬后的初春

### H-10 故事区：导语

来源：site/tools/pages/home.mjs → story

**导语**

> 至冬的雪冷得刺骨，至冬的故事从不温柔。

### H-11 故事区：正文两段

来源：site/tools/pages/home.mjs → story

**第一段**

> 肇始、高歌、行军、毁灭、燃烧、奉献、牺牲......一切都是至冬人的基因中不可缺少的一部分。无知的至冬人、徒劳的至冬人、不朽的至冬人、钢铁般的至冬人、百折不挠的至冬人——一切的一切，组成了至冬的故事。

**第二段**

> 历史的丰碑从来不会镌刻失败者的名字，而雪葬的坟墓会。一些成功者未必成功，而失败者也不应被历史遗忘——至冬人如此想到。

### H-12 故事区：开篇诗篇

来源：site/tools/pages/home.mjs → story（游戏原文，如无必要建议不改）

**诗篇**

> 我无法寻得安宁，也无力去争斗；
> 恐惧与希望交织，燃烧又似冰封；
> 欲飞越苍穹，却陷于大地之牢；
> 拥抱整个世界，却一无所获。
> ——彼得拉克《十四行诗》

**出处小字**

> 开场诗篇 / OPENING POEM

### H-13 故事区：链接、图注与图片说明

来源：site/tools/pages/home.mjs → story

**链接**

> 阅读游戏介绍

**左侧图注**

> 炉火旁的人们 / 官方剧情插画
> （图片说明：围炉而谈是至冬人生活中最美好的时光。）

**右侧图注**

> 睡前故事 / 官方剧情插画
> （图片说明：睡前读物上讲的是什么呢？是他会感兴趣的故事吗？还是我感兴趣的？）

**竖排小字**

> 官方剧情插画

### H-14 章节展示台：标签、按钮与图注

来源：site/tools/pages/home.mjs → showcase

**区块标签**

> 02  CHAPTERS / 六章战役

**按钮**

> 查看章节详情
> 全部章节

**图片图注**

> 游戏内剧情插画 / IN-GAME ART

**免责声明小字（章节展示台）**

> 该网站数据仅供参考，以实际游戏中显示为准。



说明：展示台里的章节编号、标题、英文名、类型、简介、尺寸、波次、难度、登场人数均来自游戏内数据（见 §16），切换按钮上的章节名同理。该网站数据仅供参考，以实际游戏中显示为准。

### H-15 群像区

来源：site/tools/pages/home.mjs → castSection

**区块标签**

> 03  CHARACTERS / 群像

**标题**

> 在线图鉴

**正文第一段**

> 本页面展示角色与敌人的详细信息与档案。

**正文第二段**

> 点击头像可查看详细信息（属性、技能）与描述。部分敌人在特定章节出场，可能会造成剧透：该类敌人的信息已默认隐藏。

**数据行**

> 10 可操作角色
> 17 敌人档案
> 62 技能定义

**链接**

> 查看全部档案

### H-16 画廊区

来源：site/tools/pages/home.mjs → gallerySection

**区块标签**

> 04  GALLERY / 画廊

**标题**

> 游戏插画

**正文**

> 这里放的是游戏里用过的剧情插画和界面背景。原图都是几 MB 的 PNG 或 JPG，网页上换成了压过的 WebP。实机截图和宣传片的位置先空着，等素材齐了再补。

**链接**

> 进入画廊

### H-17 开发日志区

来源：site/tools/pages/home.mjs → devlogSection

**区块标签**

> 05  DEVLOG / 开发日志

**标题与英文**

> 开发日志
> BUILD NOTES

**正文**

> 如果您是玩家，那么该页面上的信息可能不会对您有什么帮助；如果您是开发者、修复bug以制作自己的发行版，或为游戏添加新的章节/MOD，这部分内容会对您有帮助。
> 文章来自开发过程中大模型生成的文档与日志。任何大模型输出的信息都并非100%准确，请注意鉴别。

**链接**

> 全部日志

### H-18 工作室区

来源：site/tools/pages/home.mjs → studioSection

**区块标签**

> 06  STUDIO / 工作室

**标题**

> 在如今的时代，我们静下心，只做自己热爱的游戏。

**正文第一段**

> AI可以帮我们解决程序、美术甚至音乐，但解决不了作者性。一个优质的游戏本身也是优质的故事，而讲好故事，是我们致力研究的课题。

**正文第二段**

> 我们的游戏没有最优秀的程序，没有优质的手绘美术，但作为一个单人同人制作组，这是我所献出的——我所认为的——世间最美好的事物。我将这款游戏，如同献出一块璀璨而滚烫的红宝石一般，交予你。当你接过它时，你能听到我的心跳吗？

**链接**

> 关于工作室

**数据格标签（数字由构建生成）**

> 可玩章节 / CHAPTERS
> 测试套件 / SUITES
> 断言 / ASSERTIONS
> 失败 / FAILURES
> GDScript 脚本
> 单位配置 / UNITS
> 技能定义 / SKILLS
> 地图 JSON / MAPS

**数据行小字**

> MEASURED 2027-01-01 / WALL 112.7S / ARCH_GUARD + FRESH_GUARD + COMMIT_GUARD PASS / SMOKE EXIT 0

### H-19 获取 CTA 区

来源：site/tools/pages/home.mjs → download

**区块标签**

> 07  DOWNLOAD / 获取

**标题与英文**

> 获取
> GET THE GAME

**正文**

> Windows 版本的可执行文件会在开发完成后公布。目前可以在[Github Releases](https://github.com/Toasteroid/Genshin_chess/releases)上获取正在开发中的版本。

**按钮**

> 查看获取方式
> GitHub 仓库

**状态行**

> COMING SOON / WINDOWS / v0.1.0-PREVIEW SITE

## 3. 游戏介绍（/intro/）


### I-01 页头与导语

来源：site/tools/pages/intro.mjs → buildIntro；site/src/content/pages.mjs → intro

**眉标 / 标题 / 英文副题**

> 01 // GAME OVERVIEW
> 游戏介绍
> THE SILENT SPRING / OVERVIEW

**导语**

> 《寂静的春天 / The Silent Spring》是一款平面网格类四格战棋。其具有自研独创的战斗规则与战斗系统，以及受到《边缘世界 / Rimworld》启发的，精美的手绘美术风格素材。

**图片图注**

> 妖精村 / 第一章

**标签（每行一项，格式为 名称 / 值）**

> 类型 / 2D 网格战棋
> 平台 / 单机 PC
> 引擎 / Godot 4.7.2 .NET
> 语言 / 简体中文
> 状态 / 六章可玩 开发中

### I-02 介绍板块：游戏介绍

来源：site/src/content/pages.mjs → intro.blocks[0]

**标题 / 英文**

> 游戏介绍
> WHAT IT IS

**正文**

> 《寂静的春天 / The Silent Spring》是一款平面网格类四格战棋。其具有自研独创的战斗规则与战斗系统，以及受到《边缘世界 / Rimworld》启发的，精美的手绘美术风格素材。该游戏具有战棋的通用规则——移动、掩体、开火、蹲伏等角色通用行动。除此之外，本游戏还具备行动轴，以及行动轴插入的能力（如监视、借机攻击、受击反击）。
>
> 该游戏的一大特点是剧情即战斗，战斗即剧情。二者被无缝融入在一起，而非常见战棋的随机化/模块化生成的通用地图。每一个剧情里的重要场景（如妖精聚落、至冬宫、至冬宫前广场、科洛列夫茨基剧院）都配备了专门的地图，在同一个地点里发生的事件，也编排在同一张地图中。
>
> 该游戏具备手动与自动存档功能。

### I-03 介绍板块：世界与故事

来源：site/src/content/pages.mjs → intro.blocks[1]

**标题 / 英文**

> 世界与故事
> WORLD AND STORY

**正文**

> 一切的起点始于亥珀玻瑞亚，古老的“黄金城”。如今在至冬的边陲小镇中，黄金的造物们已然忘记了古老之城的覆灭，无忧无虑地生活着。然而，一切的和平却是灾灭的肇始。
>
> 目前已实现的主线是沃雅妮莎线。薇斯纳线与奥黛塔线已经预留路线框架，关卡内容待后续更新补充。
>
> 按顺序阅读每个章节，请前往[章节索引](chapters/)。涉及剧透的章节页面会把剧透内容默认折叠。

### I-04 介绍板块：玩法总览

来源：site/src/content/pages.mjs → intro.blocks[2]

**标题 / 英文**

> 玩法总览
> GAMEPLAY AT A GLANCE

**正文**

> 本游戏的战斗机制是自研的，具备战棋的通用规则，但也加入了独有的特征：
>
> - **AP 与行动轴**　每个单位在自己的回合获得2个AP（行动点）。主武器射击会消耗全部 AP 并结束自身的回合，副武器与换弹等次要动作只消耗 1 AP。移动根据距离的长短消耗AP，可消耗1~2不等的AP。
>
> - **命中链**　一次攻击从动作发出到结算，会经历完整的命中链。命中链分为两个阶段：命中-闪避阶段，与伤害结算阶段。
>
> - **格子掩体与探身**　掩体分为半身掩体（常见如桌子、椅子、栅栏、家具）与全身掩体（常见如墙、树）。全身掩体会阻挡LoS（Line of Sight）且不可通行，半身掩体可以通行。当角色不具备LoS，没有视线的时候，如果紧邻全身掩体，可以从掩体侧面进行探身射击，但探身射击的时候会失去全身掩体的阻挡保护。
>
> - **状态效果**　部分技能与场景效果会在角色身上施加Hediff（状态效果）。
>
> - **反应与监视**　监视会立刻结束自身的回合，但在敌人移动进入自身射程的瞬间临时打断敌人行动并追加一次主武器射击（并非X-COM系列的副武器射击）。当主武器为近战武器，且副武器为远程武器时，才会进行副武器射击。
>
> - **数据驱动关卡**　本游戏已实现全要素、全流程的数据结构化。相比于普通同人游戏，这具备更好的工程维护性、更强的可拓展性与更好的性能表现。
>
> 完整的规则说明在[玩法与系统](gameplay/)。

### I-05 介绍板块：适合谁

来源：site/src/content/pages.mjs → intro.blocks[3]

**标题 / 英文**

> 适合谁
> WHO IT IS FOR

**正文**

> - 你对《Genshin Impact》的故事、角色与历史感兴趣，愿意尝试不同风格的至冬故事。
>
> - 你对战棋规则感兴趣，想要适度的挑战但不过于困难。
>
> - 你自己在做同人项目或MOD，想看一看别人怎么做。
>
> 如果你也在一个人做项目，[技术与架构](../studio/stack/)里有能够帮助到你的东西。

### I-06 数据条、页尾与相关链接

来源：site/tools/pages/intro.mjs → buildIntro

**数据条标签**

> 可玩章节 / CHAPTERS
> 单位配置 / UNITS
> 技能定义 / SKILLS
> 地图 JSON / MAPS
> 测试套件 / TEST SUITES
> 断言 / 0 失败 / ASSERTIONS

**页尾注释**

> 数据来源：campaign.json / content_manifest.json / game/data 目录构建期生成。测量日期 2027-01-01。

**相关链接**

> 玩法与系统
> 章节索引
> 角色与敌人
> 幕后工作室

## 4. 玩法与系统（/intro/gameplay/）


### G-01 页头、摘要与侧栏

来源：site/tools/pages/intro.mjs → buildGameplay

**眉标 / 标题 / 英文副题**

> 02 // GAMEPLAY AND SYSTEMS
> 玩法与系统
> RULES, DICE AND CHAINS

**摘要**

> 本游戏的主要玩法与系统由十个部分组成，分别为：回合与行动经济、开火链、掩体与探身、回合外反应、Hediff、技能、关卡结束条件、存档与暂停、操作方式、数据驱动与可复现。

**侧栏标签**

> 本页目录 / ON THIS PAGE
> 相关 / RELATED

**相关链接**

> 章节索引
> 角色与敌人
> 技术与架构

### G-02 玩法章节：回合与行动经济

来源：site/src/content/pages.mjs → gameplay.sections[0]

**标题 / 英文**

> 回合与行动经济
> TURNS AND ACTION ECONOMY

**正文**

> 本作战斗的基本单位是大回合（局内回合）。每个大回合开始时，依照角色主动性（MOTIVE）顺序由高到低生成左侧的行动轴，每个角色轮到自身的回合（小回合）时获得2点AP。AP消耗的方式如下：
>
> - **主武器射击**消耗全部 AP，并结束这个单位的回合（如果在2AP的状态下进行主武器射击，会直接消耗全部2点AP，因此推荐先进行1AP移动再射击）。
>
> - **副武器、换弹等次要动作**只消耗 1 AP，不结束回合。因此一个单位可以在同一个自身回合内用副武器射击2次。
>
> - **移动**按路径长度消耗 AP。长度在1~SPEED之间消耗1AP，SPEED~2SPEED之间消耗2AP。
>
> - **行动轴**的顺序不一定是实际行动顺序。如果一部分单位有在自身的小回合之外行动的技能（比如监视、借机攻击、反击等），这些技能的顺序优先于行动轴。
>
> 回合顺序每轮只排序一次，平局使用确定性的次级属性，不会出现随机数导致的同主动性角色行动顺序不固定的情况。

### G-03 玩法章节：开火与命中

来源：site/src/content/pages.mjs → gameplay.sections[1]

**标题 / 英文**

> 开火与命中
> SHOOT & AIM

**正文**

> 在本作中，一次完整的开火会依次经过以下链条进行逐级判断：
>
> 命中 → 闪避 → 减伤率 → 护甲 → 护盾 → HP
>
>   BattleAction
>     → CombatFireService
>       → CombatTarget
>         → AttackResolver
>
> 一次开火成立后，首先需要经过命中-闪避对抗——敌人的防御力会根据一定的公式自动转化为基础闪避率（防御力并不是减伤属性），与敌人技能等Hediff带来的闪避率互相叠加。
> 经过命中-闪避对抗后，少数位阶较高（Inscribed/BOSS）的敌人或特殊敌人会拥有百分比减伤。在计算完百分比减伤后，开火的伤害会再次经过敌人护甲（ARMOR）的削减。
> 剩余的伤害为本次开火的真实伤害。如果敌人有护盾，会优先扣除护盾，最后才扣除敌人的生命值。
>
> 护盾有单独的削减与破盾反馈。护甲完全吸收伤害时会显示 BLOCK，而未通过命中-闪避对抗的射击会显示MISS。

### G-04 玩法章节：棋盘、掩体与探身

来源：site/src/content/pages.mjs → gameplay.sections[2]

**标题 / 英文**

> 棋盘、掩体与探身
> BOARD, COVER AND PEEK

**正文**

> 棋盘中拥有两种不同类型的掩体：全身掩体与半身掩体。二者的区别在于：
>
> - **全身掩体**不可通行，且挡住单位的视线。即使从全身掩体后探身监视或射击，探身期间挡住敌人视线的保护失效，仍然具有全身掩体固有的40%闪避率加成。
>
> - **半身掩体**可以允许单位通行，同时提供较弱的掩体保护——20%的闪避率加成。
>
> - **探身射击**在没有视线时允许单位探出与自身相邻的全身掩体完成射击。

### G-05 玩法章节：行动轴与回合外反应

来源：site/src/content/pages.mjs → gameplay.sections[3]

**标题 / 英文**

> 行动轴与回合外反应
> INTERRUPTS AND REACTIONS

**正文**

> 在本作中，存在多种超越行动轴的规则，进行自身回合（小回合）外行动的方法：
>
> - **监视**在敌人进入射程并移动时触发。和X-COM系列不一样，本作的监视得到了大幅强化，可以使用主武器（不仅限于副武器）进行射击，且**没有命中率惩罚**。因此，在部分场合使用监视，可以让敌人主动走出掩体暴露，而自己不必暴露。
>
> - **借机攻击**是特定角色的固有被动技能。当敌人进入或退出自身周围的近战控制区时，可以立即进行一次近战开火行动，而不必等到自身的回合。
>
> - **受击反击**是特定角色的固有被动技能。在受伤后，会立刻对来源进行反击，而不必等到自身的回合。

### G-06 玩法章节：状态效果

来源：site/src/content/pages.mjs → gameplay.sections[4]

**标题 / 英文**

> 状态效果
> HEDIFF

**正文**

> 一些角色、敌人的技能以及环境/关卡效果会给单位添加状态效果（Hediff）。Hediff的结算、触发、产生、终结方式各不相同，但均具备以下的特性：
>
> - 支持固定值、百分比与叠层乘算的属性修正。
>
> - 支持每回合持续伤害，例如燃烧。
>
> - 支持被特定技能解除，以及按家族覆写。
>
> 开局Hediff与波次单位也可以带着初始的状态效果入场。

### G-07 玩法章节：角色与技能

来源：site/src/content/pages.mjs → gameplay.sections[5]

**标题 / 英文**

> 角色与技能
> UNITS AND SKILLS

**正文**

> 每个角色和敌人都有不同的技能。一些低阶的敌人可能没有技能。
> 技能分为两部分：类型与机制。技能的类型有主动与被动、是否强制结束自身回合两部分。
>
> 常见机制包括：心控、飞行与穿人、强制位移与失衡、延迟区域轰炸、召唤、反击、固定行动循环，以及 BOSS 专属 UI 样式。
>
> 可操作角色与敌人的技能列表可以在[角色与敌人](../characters/)查看。

### G-08 玩法章节：关卡结束条件

来源：site/src/content/pages.mjs → gameplay.sections[6]

**标题 / 英文**

> 关卡结束条件
> LEVEL CLEAR RULES

**正文**

> 不同的关卡根据剧情需要，有不同的胜利条件。以下列出一些常见的条件：
>
> - **annihilation**　歼灭目标。
>
> - **rescue**　营救目标。
>
> - **defense**　防御。
>
> - **survival**　生存。
>
> 只有当达成关卡结束条件的时候，才会判定胜利。因此，在攻略关卡的时候，一定要提前看清——例如营救关卡中把敌人全部歼灭，并不会判定胜利。

### G-09 玩法章节：存档与暂停

来源：site/src/content/pages.mjs → gameplay.sections[7]

**标题 / 英文**

> 存档与暂停
> SAVES AND PAUSE

**正文**

> 本作在战斗中拥有**自动存档**功能。然而，仅仅依靠自动存档是不够的，在一些难度较高的关卡中，需要灵活运用局内存档（S/L）来帮助自身获得优势。以下是存档的一些简要补充：
>
> - **ESC 菜单**可以保存与读取存档，也可以暂停。
>
> - **继续游戏页**提供 50 个槽位，支持搜索、排序、改名与删除。
>
> - **战斗内保存选择**提供 10 个槽位。
>
> - **读档**为全盘恢复，应该不会导致游戏进程异常或损失（如果真的损失了，请在Github上提出Issue！）。

### G-10 玩法章节：操作方式

来源：site/src/content/pages.mjs → gameplay.sections[8]

**标题 / 英文**

> 操作方式
> CONTROLS

**正文**

> 本作拥有经过多次优化后，极简的操作系统。几乎一切的动作都可以通过鼠标完成。
>
> - 鼠标点击单位或格子进行移动、攻击与技能确认。
>
> - 底部技能栏选择通用动作与装备授予的技能，左侧SKILL使用角色技能，右侧信息栏查看状态与命中推导。
>
> - ESC 打开暂停与存档菜单。

### G-11 玩法章节：数据驱动与可复现

来源：site/src/content/pages.mjs → gameplay.sections[9]

**标题 / 英文**

> 数据驱动与可复现
> DATA DRIVEN AND REPRODUCIBLE

**正文**

> **如果您是玩家，这一章的内容对您来说可能无关紧要。这一章主要面向开发者与MOD/关卡制作人员。**
>
> 单位、技能、武器、状态、AI、地图与剧本在本作当中的数据存储形式都是 JSON文件。
> 为了保证章节隔离（章节内修改不会导致跨章节错误），在测试中章节内容有明确的归属：每个内容文件必须声明所属章节或 shared，跨章引用会在静态审计里报错。
>
> 每个章节有内容指纹与战斗摘要基线，改动共享层会让相关章节的指纹同步变化。因此，如果修改了共享层的逻辑、资源与架构，需要在确保内容无误后重新签署章节内容指纹和基线。
>
> 详细内容见[技术与架构](../../studio/stack/)。

### G-12 玩法页页尾

来源：site/tools/pages/intro.mjs → buildGameplay

**说明文字**

> 规则细节以游戏内当前版本为准。数据与规则来源：doc/战斗部分专题/战棋战斗机制.md、ARCHITECTURE.md、README.md。

**相关链接**

> 角色与敌人
> 章节索引
> 获取

## 5. 章节索引与章节页


### C-01 章节索引页头

来源：site/tools/pages/intro.mjs → buildChapters

**眉标 / 标题 / 英文副题**

> 03 // CHAPTER INDEX
> 章节索引
> PLAYABLE CHAPTERS

**摘要**

> 本章节主要介绍游戏内的可玩关卡。

**图片图注**

> 六章战役 / 从妖精村到冬宫

### C-02 主线路线面板

来源：site/tools/pages/intro.mjs → buildChapters

**面板标题**

> 主线路线 / MAIN ROUTE

**路线行（章节名来自数据）**

> 01 妖精村  →  02 贝特佳勒湖战役  →  03 第一次军事演习 上  →  04 第一次军事演习 下  →  05 复仇者们  →  06 天国与地狱

**标签**

> 沃雅妮莎线——6 章已实装
> 薇斯纳线——框架预留
> 奥黛塔线——框架预留

**说明**

> 前一章通关后解锁下一章。两条预留线的关卡内容尚未公开。

### C-03 章节卡片模板文案

来源：site/tools/lib/ui.mjs → chapterRow

**卡片小标**

> CHAPTER {两位序号} / {英文类型}

**标签**

> {类型中文}
> {HARD 或 EPIC}（仅高难度显示）
> {地图宽}×{地图高}
> {波次数} WAVES
> 含剧透（仅 spoiler 章节）

**数据行**

> {难度中文} / {剧本段数} SCRIPT PARTS / {登场人数} CAST / 查看章节 →

### C-04 章节详情页公共标签

来源：site/tools/pages/intro.mjs → buildChapterPages

**页头眉标**

> VOL.{两位序号} / CHAPTER

**页头标签（每行一项）**

> 类型 / {类型中文}
> 地图 / {宽}×{高}
> 难度 / {难度中文}
> 波次 / {波次数}
> 剧本 / {段数} 段

**数据条标签**

> 地图尺寸 / MAP
> 波次 / WAVES
> 剧本段落 / SCRIPT PARTS
> 可操作角色 / CAST
> 难度 / {难度英文}

**图片图注**

> {章节标题} / 官方剧情插画

**侧栏目录标题与条目（普通章节）**

> 本页目录 / ON THIS PAGE
> 01 故事梗概
> 02 规则与要点
> 03 登场角色
> 04 画面

**侧栏目录标题与条目（剧透章节）**

> 本页目录 / ON THIS PAGE
> 01 故事与剧透内容
> 02 规则与要点
> 03 可操作角色
> 04 画面

**信息栏**

> 章节信息 / INFO
> 卷
> 关卡 ID
> 角色线
> 需要角色
> {人数} 名

**区块标题（普通章节）**

> 故事梗概 / STORY
> 规则与要点 / RULES
> 登场角色 / ROSTER
> 画面 / SCREENS

**区块标题（剧透章节）**

> 故事与剧透内容 / STORY / SPOILER
> 规则与要点 / RULES
> 可操作角色 / PLAYABLE CAST
> 画面 / SCREENS

**章节正文内的固定标签**

> 结束条件：
> 登场敌人
> 本关没有可枚举的敌人单位。
> 可操作角色
> 画面与截图位置在正式素材到位前使用占位符。（仅含占位画面的章节显示）

**翻页与侧栏链接**

> PREV CHAPTER
> NEXT CHAPTER
> 章节索引
> 角色与敌人
> 画廊

### C-05 章节详情页的规则行与页尾文字

来源：site/tools/pages/intro.mjs → buildChapterPages

**规则行模板**

> 结束条件：**{结束条件中文}**（{clearType，若有 gate 则追加 / gate {gate}}）

**页尾注释**

> 画面与截图位置在正式素材到位前使用占位符。（仅含占位画面的章节显示）

**相关链接**

> 玩法与系统
> 角色与敌人
> 章节索引

### C-06 章节补充文案：妖精村

来源：site/src/content/chapters/fairy_village_01.json

**一句话导语（显示在页头摘要）**

> 在至冬边远的妖精聚落内，进行游戏的基础教学与第一场实战。

**亮点列表**

> - 可操作角色为三名特点各不相同的民兵，快速了解战棋中角色的分工与定位。
> - 教学章按剧本生成与回收专属靶子，讲解移动、副武器与主武器等基本概念。
> - 一场并不困难的实战——如果您有战棋类游戏的经验，应当不会在这里遇到什么阻碍。

**画面图注**

> 教学二 移动与射击演示 / PLACEHOLDER / FAIRY VILLAGE 01
> 三波敌人与心控演出 / PLACEHOLDER / FAIRY VILLAGE 02

### C-07 章节补充文案：贝特佳勒湖战役

来源：site/src/content/chapters/betegale_lake_01.json

**一句话导语（显示在页头摘要）**

> 见证滔天罪业的铸成。在这里开始你的第一场营救关卡。

**亮点列表**

> - 在营救关卡里面敌人几乎不会攻击——专注自己的事情。
> - 了解抱起、撤离区、时限的概念。
> - 与剧情完全融为一体的战斗体验。
> - 丰富的剧情与CG。

**画面图注**

> 雪原、湖泊与撤离区 / PLACEHOLDER / BETEGALE LAKE 01
> 抱起幸存者走向撤离区 / PLACEHOLDER / BETEGALE LAKE 02

### C-08 章节补充文案：第一次军事演习 上

来源：site/src/content/chapters/fairy_village_trainground.json

**一句话导语（显示在页头摘要）**

> 大战前的第一次特训，也是唯一一次。

**亮点列表**

> - 了解你的第一支五人小队——其中包括强大的星之楔持有者，薇斯纳。
> - 手把手的训练让你熟悉每一个人物的技能。
> - 支持战前选人配装，并可从敌情简报查看本关敌人规模与位阶威胁。
> - 第一次遭遇有战术配合的敌人小队——也许需要动动脑袋想了。

**画面图注**

> 特训场与训练假人 / PLACEHOLDER / TRAINING CAMP I 01
> 敌情简报与出击准备 / PLACEHOLDER / TRAINING CAMP I 02

### C-09 章节补充文案：第一次军事演习 下

来源：site/src/content/chapters/fairy_village_trainground_2.json

**一句话导语（显示在页头摘要）**

> 大人们总要替孩子们承担更多——包括更危险的战场。

**亮点列表**

> - 了解并熟悉你的第二支小队——他们将会成为此后的战斗中坚力量。
> - 时光赋予了他们更加强大的战斗能力，包括更加强大的技能。
> - 手把手的特训让你熟悉每一个单位的战斗风格、技能机制。
> - 与之前同样的敌人小队，因为自身角色不同，所需的战术也不同。

**画面图注**

> 特训课：掷网与假人 / PLACEHOLDER / TRAINING CAMP II 01
> 战后的结尾 MV / PLACEHOLDER / TRAINING CAMP II 02

### C-10 章节补充文案：复仇者们

来源：site/src/content/chapters/winter_palace_01.json

**一句话导语（显示在页头摘要）**

> 复仇者们开始行动了。对于长生者而言，活着只是活着，死亡才是意义。

**亮点列表**

> - 超大型地图，包含不同功能的战斗区块。
> - 4+4的两支可操作小队，丰富的战术可供选择。
> - 第一次遇见具有压迫感的BOSS级单位。
> - 非常困难的战斗——即使对有一定基础的战棋玩家也是如此。

**画面图注**

> 冬宫三合一地图 / PLACEHOLDER / THE AVENGERS 01
> BOSS 薇斯纳 Alter / PLACEHOLDER / THE AVENGERS 02



说明：章节标题、英文名、类型、地图尺寸、波次、难度、剧本段数、登场角色数与简介来自游戏数据，见 §16；每章的补充文案与配图来自 site/src/content/chapters/<关卡 ID>.json，新增章节只需新增该配置，无需修改页面代码。剧透提示块与规则说明段落由模板按章节动态生成，原文如下（{第N章} 按当前章节自动显示，BOSS 字样仅在关卡含 BOSS 位阶单位时出现）。

### C-11 剧透章节模板段落（按章节动态）

来源：site/tools/pages/intro.mjs → buildChapterPages（c.spoiler 分支）

**剧透提示条**

> 剧透提示  本页涉及{第N章}的剧情{、BOSS }与部分登场角色，相关内容默认折叠。

**剧透折叠标题**

> 含{第N章}剧透：剧情梗概、规则亮点{、BOSS }与登场敌人。点击展开查看。

**规则区说明**

> {第N章}的地图、可操作角色、敌人与规则细节在下方剧透折叠中。

**折叠内小标题**

> STORY
> 规则与要点

### C-12 章节补充文案：天国与地狱

来源：site/src/content/chapters/winter_palace_plaza.json

**一句话导语（显示在页头摘要）**

> 愤怒需要发泄，发泄需要限度。有限的发泄，才是沃雅妮莎的秘诀。

**亮点列表**

> - 完全不同的规则，新奇的体验。
> - 超大候选物品池，丰富的文案。
> - 剧情专属UI，提高沉浸感。

**画面图注**

> 冬宫广场之围 / SIEGE OF WINTER PALACE PLAZA
> 愤怒的发泄 / RELEASE OF ANGER

## 6. 角色与敌人


### R-01 角色索引页头

来源：site/tools/pages/intro.mjs → buildCharacters

**眉标 / 标题 / 英文副题**

> 04 // ROSTER
> 角色与敌人
> PLAYABLE CAST AND ENEMIES

**摘要**

> 本章节包含游戏内截止当前开发进度的图鉴。具体信息以游戏内为准。

**图片图注**

> 群像 / 可操作角色与敌人档案

### R-02 角色索引筛选、分组与页尾

来源：site/tools/pages/intro.mjs → buildCharacters

**筛选按钮**

> 全部 / ALL
> 可操作角色 / PLAYABLE
> 敌人 / ENEMIES

**分组标题**

> 可操作角色
> 敌人

**数据条标签**

> 可操作角色 / PLAYABLE
> 敌人 / ENEMIES
> 图鉴条目 / CODEX ENTRIES
> 全部单位配置 / ALL UNITS
> 技能定义 / SKILLS

**页尾注释**

> 图鉴口径与游戏内一致；可操作角色名单由关卡派生。另有 10 个未收录单位（训练假人、部分 NPC 等）不在本索引生成档案。数据统计于 2027-01-01。

**相关链接**

> 章节索引
> 玩法与系统
> 幕后工作室

### R-03 角色详情页模板文案

来源：site/tools/pages/intro.mjs → buildCharacterPages

**页头小标**

> ARCHIVE // {大写单位 ID} / PLAYABLE（或 ENEMY）

**返回链接**

> ← 返回档案索引

**页头标签**

> 分类 / 可操作角色（或 敌人）
> 定位 / {定位}
> 元素 / {元素}（有元素时）
> 位阶 / {位阶}
> 卷 / {所属}

**档案卡字段**

> 分类
> 定位
> 元素（有元素时）
> 位阶
> 所属
> 技能
> 反应
> 含第五章剧透（有剧透时）

**区块标题**

> 基础属性 / BASE STATS
> 技能 / SKILLS
> 被动与反应 / PASSIVE AND REACTIONS
> 出现章节 / APPEARANCES
> 人物档案长文 / LONG FORM

**技能行固定标签**

> AP
> CD
> END TURN
>  或 
> PASSIVE / REACTION

**空状态文字**

> 该单位没有可展示的基础属性数据。
> 没有登记主动技能。
> 没有在已登记的关卡中出现。

**占位块**

> 人物档案长文（占位尺寸：文本）

**剧透相关**

> 剧透提示  该单位与剧情高度相关，以下属性、技能与反应默认折叠。
> 含剧透：属性、技能与反应。点击展开查看。

**翻页与侧栏**

> PREV ARCHIVE
> NEXT ARCHIVE
> 全部档案
> 章节索引
> 玩法与系统

**页尾注释**

> 档案数据来自游戏内文件，以游戏内实际数据为准。测量日期 2027-01-01。

## 7. 画廊


### GA-01 画廊页头

来源：site/tools/pages/media.mjs → buildGallery

**眉标 / 标题 / 英文副题**

> 05 // GALLERY
> 画廊
> OFFICIAL ART AND ASSETS

**摘要**

> 游戏里的剧情插画、启动画面和界面背景放在这里。实机截图和宣传片还没放，先留占位。

**图片图注**

> 官方插画 / 霜夜映画

### GA-02 画廊筛选、说明与灯箱

来源：site/tools/pages/media.mjs → buildGallery

**筛选按钮**

> 全部 / ALL
> 剧情插画
> 界面
> 待补占位

**页尾注释**

> 官方素材只做尺寸与 WebP 格式优化，来源与许可记录在 assets/asset_manifest.json。占位素材登记在占位符台账中。

**相关链接**

> 章节索引
> 角色与敌人
> 获取

**灯箱文字**

> 关闭
> 图片查看
> 放大查看：{图片标题}

### GA-03 画廊条目 01：妖精村

来源：site/src/data/gallery.json → items[g-fairy-village]

**标题**

> 妖精村

**英文小标**

> CHAPTER 01 / FAIRY VILLAGE

**图片说明（alt）**

> 在一切的故事开始之前，在一切的故事结束之后。妖精们的童话总是如此温柔，而至冬的雪不会。

**标签**

> 剧情插画 / 第一章

### GA-04 画廊条目 02：复仇者们

来源：site/src/data/gallery.json → items[g-vesna-alter]

**标题**

> 复仇者们

**英文小标**

> KEY VISUAL / CHAPTER 05

**图片说明（alt）**

> “即使你变成了这副样子，我仍然能认出你啊，◼◼◼◼◼。”

**标签**

> 主视觉 / 第五章

### GA-05 画廊条目 03：广场上的歌声

来源：site/src/data/gallery.json → items[g-vodyanitsa-alignment-2]

**标题**

> 广场上的歌声

**英文小标**

> KEY VISUAL / FROST AND WINGS

**图片说明（alt）**

> 她站在破旧的木箱上，如同至冬历史上最伟大的歌手，也如同接过白沙皇意志的传承人。

**标签**

> 主视觉 / 群像

### GA-06 画廊条目 04：殿堂

来源：site/src/data/gallery.json → items[g-militia-brokein]

**标题**

> 殿堂

**英文小标**

> STORY SCENE / THE PALACE

**图片说明（alt）**

> 这是意志与意志的对峙。五百八十六年的执念化作了不可撼动的高山。

**标签**

> 剧情插画 / 第五章

### GA-07 画廊条目 05：炉火旁的人们

来源：site/src/data/gallery.json → items[g-fairy-village-2]

**标题**

> 炉火旁的人们

**英文小标**

> STORY SCENE / THE HEARTH

**图片说明（alt）**

> 围炉而谈是至冬人生活中最美好的时光。

**标签**

> 剧情插画 / 群像

### GA-08 画廊条目 06：睡前故事

来源：site/src/data/gallery.json → items[g-alyosha-2]

**标题**

> 睡前故事

**英文小标**

> STORY SCENE / BEDTIME

**图片说明（alt）**

> 睡前读物上讲的是什么呢？是他会感兴趣的故事吗？还是我感兴趣的？

**标签**

> 剧情插画 / 角色

### GA-09 画廊条目 07：炉边的书页

来源：site/src/data/gallery.json → items[g-alyosha-3]

**标题**

> 炉边的书页

**英文小标**

> STORY SCENE / THE BOOK

**图片说明（alt）**

> 坐在床边，历史的长河从书页里流过。一些故事被传承，被歌颂——而另一些则不会。

**标签**

> 剧情插画 / 角色

### GA-10 画廊条目 08：雪原上的少年

来源：site/src/data/gallery.json → items[g-alyosha-1]

**标题**

> 雪原上的少年

**英文小标**

> STORY SCENE / THE JOURNEY

**图片说明（alt）**

> 幸存者自湖底爬出，向回家的路途走去。他得救了，但心却永远地留在了那一天。

**标签**

> 剧情插画 / 第一章

### GA-11 画廊条目 09：雪夜的访客

来源：site/src/data/gallery.json → items[g-settle-1]

**标题**

> 雪夜的访客

**英文小标**

> CHAPTER ENDING / SETTLE 01

**图片说明（alt）**

> “春天！春天来到了！”——她的笑容好似明媚的春光。

**标签**

> 章节CG / 角色

### GA-12 画廊条目 10：训练场

来源：site/src/data/gallery.json → items[g-settle-2]

**标题**

> 训练场

**英文小标**

> CHAPTER ENDING / SETTLE 02

**图片说明（alt）**

> 那是最后一次演习了。我们的生活还能持续多久？

**标签**

> 章节CG / 训练

### GA-13 画廊条目 11：演习之后

来源：site/src/data/gallery.json → items[g-settle-3]

**标题**

> 演习之后

**英文小标**

> CHAPTER ENDING / SETTLE 03

**图片说明（alt）**

> 和平是万万不可浪费的。和平是万万不可不珍惜的。和平是有武力者才有资格去珍惜的。

**标签**

> 章节CG / 训练

### GA-14 画廊条目 12：长桌旁

来源：site/src/data/gallery.json → items[g-settle-4]

**标题**

> 长桌旁

**英文小标**

> CHAPTER ENDING / SETTLE 04

**图片说明（alt）**

> 每一次美好的聚餐，都是在将和平的滋味咽下，化开在心里。

**标签**

> 章节CG / 群像

### GA-15 画廊条目 13：茶与旧事

来源：site/src/data/gallery.json → items[g-vesna-2]

**标题**

> 茶与旧事

**英文小标**

> STORY SCENE / VESNA

**图片说明（alt）**

> 我在想什么？她在想什么？这不重要。重要的是——为什么我会想“她在想什么”？

**标签**

> 剧情插画 / 角色

### GA-16 画廊条目 14：废墟中的对峙

来源：site/src/data/gallery.json → items[g-vesna-alyosha]

**标题**

> 废墟中的对峙

**英文小标**

> STORY SCENE / THE RUINS

**图片说明（alt）**

> “我早就料到会有这一天了。没关系，即使被所有人憎恨，我也会继续战斗的啊。”

**标签**

> 剧情插画 / 第五章

### GA-17 画廊条目 15：书桌前的约定

来源：site/src/data/gallery.json → items[g-vodyanitsa-alignment]

**标题**

> 书桌前的约定

**英文小标**

> STORY SCENE / THE ACCORD

**图片说明（alt）**

> “我约定我将我的身体献给你。而你，将为我们所有人带来胜利与骄傲。”

**标签**

> 剧情插画 / 群像

### GA-18 画廊条目 16：灯下的手稿

来源：site/src/data/gallery.json → items[g-vodyanitsa-novel]

**标题**

> 灯下的手稿

**英文小标**

> STORY SCENE / THE MANUSCRIPT

**图片说明（alt）**

> 每一笔，都将文字誊写在纸上。每一笔，都将历史刻录在墓碑上。

**标签**

> 剧情插画 / 角色

### GA-19 画廊条目 17：启动画面背景

来源：site/src/data/gallery.json → items[g-splash-bg]

**标题**

> 启动画面背景

**英文小标**

> UI / LUNAR-FLARE STUDIOS

**图片说明（alt）**

> We just define some COOOOL things.

**标签**

> 界面 / 启动

### GA-20 画廊条目 18：选关界面背景

来源：site/src/data/gallery.json → items[g-level-select-bg]

**标题**

> 选关界面背景

**英文小标**

> UI / LEVEL SELECT

**图片说明（alt）**

> 选关页面使用的深色背景图。

**标签**

> 界面 / 选关

### GA-21 画廊占位 19：战斗画面

来源：site/src/data/gallery.json → items[g-placeholder-01]

**标题**

> 战斗画面

**英文小标**

> PLACEHOLDER / BATTLE 01

**标签**

> 待补占位

### GA-22 画廊占位 20：训练场画面

来源：site/src/data/gallery.json → items[g-placeholder-02]

**标题**

> 训练场画面

**英文小标**

> PLACEHOLDER / TRAINING 02

**标签**

> 待补占位

### GA-23 画廊占位 21：角色立绘

来源：site/src/data/gallery.json → items[g-placeholder-03]

**标题**

> 角色立绘

**英文小标**

> PLACEHOLDER / CHARACTER 03

**标签**

> 待补占位

### GA-24 画廊占位 22：宣传视频封面

来源：site/src/data/gallery.json → items[g-placeholder-04]

**标题**

> 宣传视频封面

**英文小标**

> PLACEHOLDER / TRAILER 04

**标签**

> 待补占位

## 8. 开发日志


### D-01 开发日志索引页

来源：site/tools/pages/media.mjs → buildDevlog

**眉标 / 标题 / 英文副题**

> 06 // DEVLOG
> 开发日志
> BUILD NOTES FROM A SOLO STUDIO

**摘要**

> **如果您是玩家，那么这里的内容对您来说可能无关紧要。这里的内容是为开发者准备的。**

**图片图注**

> 开发日志 / 构建记录

**相关链接**

> 关于工作室
> 技术与架构
> 获取

### D-02 日志：全量并行门禁与章节隔离

来源：site/src/content/devlog/2026-12-31-quality-gate.md

**标题**

> 全量并行门禁与章节隔离

**日期**

> 2026-12-31

**标签**

> 门禁 / 章节隔离 / 工程纪律

**摘要**

> 全量回归现在只跑一个并行脚本。更麻烦的是改动分级、章节指纹和 digest：定清楚这些，才敢同时开五个章节。

**正文（Markdown 原样，包含 # 小标题）**

> # 全量并行门禁与章节隔离
>
> 《寂静的春天》现在有五个可玩章节：妖精村、贝特佳勒湖战役、第一次军事演习的上、下两篇和复仇者们。章越多，为这一章的改动在另一章出事的风险就越大。
>
> ## 入口
>
> 全量回归只留一个入口：run_all_tests.ps1。它默认按 CPU 自动并发、慢套件先起跑，整套压到分钟级；除套件结果外还打印 ARCH_GUARD 与 COMMIT_GUARD 两行，任一 FAIL 都不算交付。排查顺序固定为单套件复现、相关套件、最后全量并行。20 局随机进度存档对拍约占一半时间，这段不省，因为读档回到同一手最容易被改坏。
>
> ## 影响层
>
> L0 只动本章私有内容，跑 content 档，标准是本章指纹与 digest 更新有说明、其它章一个字节不变；L1 动 shared 内容，跑 all 档，引用它的章指纹与 digest 同步变化并逐卷列出；L2 动共享逻辑、通用 UI 或剧本运行时，跑 shared 档，等于全卷 digest 加战斗核心对拍加层守卫套件加全量；L3 动战斗公式与平衡数值，再加 20 局存档对拍与大地图对拍。L2 与 L3 必须单独成提交，正文写清影响层、影响卷、每卷 digest 前后值与未验证项，出问题 revert 一个提交就能整体退回。
>
> ## 门禁
>
> 静态门在 VolumeAudit 与 ContentValidator：跨章引用、shared 只依赖 shared、campaign 与地图归属一致、不许出现未登记的内容族、资产归属必须声明。内容文件缺 volume 字段直接算错误，不默认 shared；内容族只在一处登记，审计、指纹、校验器与运行时查表都从这一处派生。
>
> 第二道是数据：每章内容指纹覆盖本章私有内容、引用闭包、引用到的资产字节与全局共享数据；每章 digest 是真实地图加固定 seed 的自动对局，再拼一段剧本控制流，缺 story 段的旧基线直接判红。
>
> 第三道在运行时：VolumeScope 只放行本章与 shared，越界拒绝开战，并在控制台和 HUD 同时留痕。第四道是流程。
>
> ## 基线
>
> 冲突最多的地方是对拍基线：先让实现正确再更新，且必须与触发它的改动同一个提交，正文写清为什么这个 diff 是对的；禁止单独提交基线，也禁止改基线掩盖差异。另一条不肯省的是真实入口：能点就真的点，全量里有真实点击验收，第五章又加了一条打到通关并校验落盘的真实全流程点击。它们慢，但抓到的都是函数返回 true、玩家却什么都没看到的那类问题。

### D-03 日志：第五章《复仇者们》落地与审计收口

来源：site/src/content/devlog/2026-12-29-vol5-audit.md

**标题**

> 第五章《复仇者们》落地与审计收口

**日期**

> 2026-12-29

**标签**

> 第五章 / 审计 / 修复

**摘要**

> 第五章落地后我请另一个模型独立复核，审计点出的在途项与归因缺口逐条收口。

**正文（Markdown 原样，包含 # 小标题）**

> # 第五章《复仇者们》落地与审计收口
>
> 第五章《复仇者们》是《寂静的春天 / The Silent Spring》的第五个可玩章节，前面依次是妖精村、贝特佳勒湖战役和第一次军事演习的上、下两篇。这一章要塞进八个新单位、两把新武器、一张三合一地图和七章剧本。动工前我先做的是划边界。
>
> ## 复用边界
>
> 动工前先分清已有模块、要新写的公用模块和纯数据内容：第五章的新东西几乎全是数据，只有八条左右的新机制需要公用模块。开火不许另起一条链，全部走 BattleAction 到 CombatFireService 到 CombatTarget 到 AttackResolver；心控、延迟区域打击、位移与失衡、Hediff、反应管线、多段射击、spawn_unit、波次与剧本动作，一律复用加受控扩展。翔风剑与视差扩区域命中形状，暴风扩全场强制位移，权能法度扩开火链的连击覆盖，百折不挠的至冬人挂在反应管线上。
>
> ## 复核
>
> 12-29 晚上，我把第五章整批改动交给另一个模型独立复核，按 AGENTS 与 DEVELOPMENT 的硬规则来。报告确认了已实现的部分：三合一地图、第一批 Inscribed 与 BOSS 级单位、指挥光环、心控、教条、信息支援，以及新增的架构守卫。它点了名：BOSS 的固定四回合循环还停在文档字段上，火力支援的 centers 是半个功能，三张分地图只是占位，AI profile 没落数据；更重的是我动过对拍基线却没写归因。另有两把新武器写成 shared，削弱了章节隔离；共享内核动了十几个文件，却没按一个契约一个提交分账。
>
> ## 收口与修复
>
> 照报告顺序收口：先补 digest 归因、全卷复跑留证，再定火力支援的处置；随后按原剧本把决战收成「象征性比划两下就撤军」，接上 enemies_leave 与尾声 level_clear，全流程真实点击第一次跑到通关与落盘。
>
> 用户实测报障逐条查根因，每轮配先红后绿的守卫：刷怪区悔棋后不再刷怪，统一收进 BattleScenario.discard_unit 这个唯一回收入口；终章阿廖莎显示成线列军，根因是陈旧视图被冒名复用；镜头跟随的顿挫改成连续世界坐标加帧率无关的指数平滑；暴风不再推到自己，舞台描述不再当成旁白。第六轮把整图生成的专属 BOSS 血条接进来，用窗口遮罩把金与银灰的填充裁在双尖内芯里，字号按用户截图等比例放大。
>
> ## 遗留
>
> 审计提的共享层分账与行数红线拆分，我排在下一轮第一件。

### D-04 日志：局外七页与局内战斗 UI 的收尾

来源：site/src/content/devlog/2026-12-27-ui-finish.md

**标题**

> 局外七页与局内战斗 UI 的收尾

**日期**

> 2026-12-27

**标签**

> 界面收尾 / 解耦 / 交接

**摘要**

> 局外七个页面和局内战斗 UI 在同一天收尾。先立皮肤层把样式和表现拆开，再换皮；下一轮开始做非 UI 的内容。

**正文（Markdown 原样，包含 # 小标题）**

> # UI开发记录
>
> Lunar-Flare Studios 只有我一个人，《寂静的春天 / The Silent Spring》用 Godot 4.7.2 .NET 和 GDScript 写。2026-12-27 这天，UI 这条线收口了：局外 7 页（欢迎与诗篇、主页、选关、继续游戏、设置、图鉴、选人/出击准备）和局内战斗 UI 全部落地。交接时写得很清楚：UI 部分已经做完，下一轮不再接换皮和补图。
>
> ## 皮肤层
>
> 前一天的调查给了我一个不太舒服的结论：界面的真相散在 BattleHud 和各个 UI 组件里，battle.tscn 只留了四个空壳，面板、边框、高亮线大多是 _draw() 或 StyleBoxFlat 手画的。把素材清单里的 key 换掉，并不会换皮。
>
> 所以这天的顺序是先立皮肤层。BattleStyle 成为取图和样式的唯一入口，core 与 systems 不再引用 ui，也不持有 UI 素材路径。这条边界交给 ARCH_GUARD 守着，每一步配样式金标与资产解析金标，先红后绿。
>
> ## 三线皮肤、动态玻璃与选人页
>
> 深色三线按 17 类乘 3 线（沃雅妮莎、薇斯纳、奥黛塔）接入并按线取图。另有 8 类乘 3 线的透明内区花边框，交给 BattleGlass 做动态玻璃。波次条放大 1.5 倍，留出文字安全区；阵亡改由单位视图画单一红叉，旧的 CorpseView 退役。7 种元素图标补齐，草与岩先预接映射，数据里写 element 就能显示。
>
> 选人页是最后一块，也是我花时间最久的：3 列右上切角名单卡，右侧卷宗与立绘，高难度警告和敌情简报。自由选人只留接口，默认关闭；多选、上限拒绝、队伍构建未接入时的出击拒绝，都留了日志和 HUD 两条通道。
>
> ## 验收
>
> UI 美术走整图生成管线，每张都登记来源与 sha256。宽高比在 1920×1080、4:3、5:4 和超宽四档设计视口下通过；20 局随机进度存档对拍不动，真实点击流程保持通过。截图按仓库约定不入库，只留文本和守卫。中文字体沿用 OFL 开源字体。
>
> ## 遗留
>
> UI 之后是内容和手感：读档精确到具体台词、第三关内容、剧本时间轴编辑、音效与 BGM，还有自由选人接真实业务。

### D-05 日志文章页模板文案

来源：site/tools/pages/media.mjs → buildDevlogPosts

**文章眉标**

> DEVLOG / {日期}

**阅读时间**

> {分钟} MIN READ

**侧栏与链接**

> 本页目录 / ON THIS PAGE
> 相关 / RELATED
> 全部日志
> 技术与架构
> 关于工作室

**翻页**

> NEWER POST
> OLDER POST

**页尾注释**

> 本文由单人开发者在制作过程中记录。数据统计日期 2027-01-01。

## 9. 获取（/download/）


### DL-01 获取页头

来源：site/tools/pages/misc.mjs → buildDownload

**眉标 / 标题 / 英文副题**

> 07 // DOWNLOAD AND RUN
> 获取
> RELEASE AND SOURCE

**摘要**

> Windows 发行包正在制作中。在它准备好之前，您可以直接从源码运行整个项目。

### DL-02 发行状态卡

来源：site/tools/pages/misc.mjs → buildDownload；site/src/data/release.json

**状态字**

> [ COMING SOON ]

**标题**

> Windows 发行包

**说明**

> Windows 发行包正在制作中。在发行包准备好之前，可以从源码运行整个项目。

**标签（每行一项）**

> 平台 / Windows
> 版本 / 待公布
> 发布日期 / 待公布
> 大小 / 待公布

**占位按钮（守卫要求保留 release-button 字样）**

> [ PLACEHOLDER // release-button ] 发行包即将发布

**仓库按钮**

> GitHub 仓库

**Releases 按钮**

> GitHub Releases ↗

### DL-03 系统需求与占位主视觉

来源：site/tools/pages/misc.mjs → buildDownload；site/src/data/release.json

**区块标题**

> 系统需求 / SYSTEM REQUIREMENTS

**表头**

> 项目
> 要求

**表格内容（每行一项：项目 / 要求）**

> 操作系统 / Windows 11
> 处理器 / U9-285K
> 内存 / 32GB
> 显卡 / RTX 3090
> 存储 / HDD

**表格下方注释**

> 正式发行包确定后，这里会替换为真实的系统需求。

**主视觉占位文字**

> IMAGE PENDING / 发行版主视觉与版本信息 / release-banner / 1600x900

### DL-04 从源码运行

来源：site/tools/pages/misc.mjs → buildDownload

**区块标题**

> 从源码运行 / RUN FROM SOURCE

**终端标题**

> ~/silent-spring/run

**终端内容**

> > git clone https://github.com/Toasteroid/Genshin_chess.git
> > cd Genshin_chess
> # 使用 Godot 4.7.2 .NET 打开 game/ 目录
> # 按 F5 运行，主场景为 studio_splash.tscn

**仓库行**

> 源码仓库：github.com/Toasteroid/Genshin_chess

### DL-05 帮助、目录与状态栏

来源：site/tools/pages/misc.mjs → buildDownload

**区块标题**

> 安装与常见问题 / HELP

**帮助链接**

> 获取与平台
> 玩法与操作
> 许可与素材
> 更新与开发日志

**侧栏目录**

> 本页目录 / ON THIS PAGE
> 01 系统需求
> 02 从源码运行
> 03 安装与常见问题

**状态栏**

> 当前状态 / STATUS
> 发行包：COMING SOON
> 源码运行：可用
> 统计日期：2027-01-01

## 10. 关于工作室（/studio/）


### ST-01 工作室页头

来源：site/tools/pages/misc.mjs → buildStudio

**眉标 / 标题 / 英文副题**

> 08 // STUDIO
> 关于工作室
> LUNAR-FLARE STUDIOS / SOLO DEVELOPER

**摘要**

> 一个人的工作室。致力于创造美好而酷的事物。

### ST-02 终端块与工程数据

来源：site/tools/pages/misc.mjs → buildStudio

**终端内容**

> > whoami
> lunar-flare / solo developer / Godot 4.7.2 .NET + GDScript
> > ls
> game/  doc/  backgrounds/  musics/  textures/  site/
> > ./run_all_tests.ps1
> SUITES=368  TOTAL=12511  FAILSUITES=0  SMOKE_EXIT=0
> # measured 2027-01-01 / wall 112.7s
> > _

**小标题**

> 可验证的工程数据

**数据格标签**

> 可玩章节
> GDScript 脚本
> 测试套件
> 断言 / 0 失败
> 单位配置
> 技能定义
> 地图 JSON
> UI 素材 key

**数据说明**

> 测量日期 2027-01-01。运行 run_all_tests.ps1 得到：368 套件，12,511 断言，0 失败。

### ST-03 一个人的工作室（正文）

来源：site/src/content/pages.mjs → studio.paragraphs

**区块标题**

> 01 一个人的工作室 / SOLO STUDIO

**正文三段**

> 1. 一个最重要的事实——Lunar-Flare Studios 只有我一个人。《寂静的春天》的设计、程序、美术统筹、文本和测试，都是我在做。虽然Studios有一个s，但这个s是为大模型们准备的——我拖了AI大人的后腿，哈哈！开个玩笑。
>
> 2. 一个人做项目，缺的往往不是点子，是拦住自己别把东西搞砸的办法。因此，这个项目很多时间花在管线上：数据和表现彻底分开，禁止平行系统，章节之间互相隔离，提交前跑全量测试、真实点击验收和存档对拍。这些东西非常的无奈和丑陋，但比起真实公司的决策会、办公室政治、扯皮，仍然好看多了。
>
> 3. 开发的过程写在开发日志里。对游玩游戏的玩家来说可能无关紧要，但我还是决定公布一部分文档——因为这是我作为“领头人”和“方向盘”，所付出的心血。

### ST-04 工作方式

来源：site/tools/pages/misc.mjs → buildStudio（method）

**区块标题**

> 02 工作方式 / HOW IT IS BUILT

**条目**

> - **数据驱动**　单位、技能、武器、状态、AI、地图与剧本都是 JSON；内容只声明数据，机制才加公用模块。
> - **唯一真相**　开火只有一个入口，存档只有一个写入口，每个状态只有一个所有者。
> - **章节隔离**　每个内容文件声明所属章节或 shared，跨章引用会被静态审计拦下。
> - **先红后绿**　修复先写会失败的断言，再改代码；用户能感知的改动必须有真实入口断言。
> - **全量门禁**　并行套件、真实点击验收、20 局存档对拍与架构守卫一起运行，失败即不算完成。

### ST-05 侧栏与状态

来源：site/tools/pages/misc.mjs → buildStudio

**继续阅读**

> 继续阅读 / NEXT
> 技术与架构
> 开发日志
> 制作与致谢
> GitHub 仓库

**状态栏**

> 当前状态 / STATUS
> 版本：v0.1.0-preview
> 构建日期：2027-01-01
> 章节：6 / 6 可玩
> 质量门禁：全量通过

## 11. 技术与架构（/studio/stack/）


### K-01 技术页页头

来源：site/tools/pages/misc.mjs → buildStack

**眉标 / 标题 / 英文副题**

> 09 // STACK AND ARCHITECTURE
> 技术与架构
> ENGINEERING NOTES

**摘要**

> **这部分内容同样对于玩家而言，可能无关紧要。它真正的价值是给想看项目实现的人：五层架构、开火链为什么只有一条、章节怎么隔离、提交前跑哪些检查，以及存档和界面素材怎么管。这些架构可以跨项目迁移，在自己的项目中同样可以如此管理。**

### K-02 技术页数据条

来源：site/tools/pages/misc.mjs → buildStack

**数据条标签**

> 可玩章节 / CHAPTERS
> GDScript 脚本 / SCRIPTS
> 测试套件 / TEST SUITES
> 断言 / 0 失败 / ASSERTIONS
> 单位配置 / UNITS
> UI 素材 key / UI KEYS

### K-03 架构章节：技术栈

来源：site/src/content/pages.mjs → stackSections[0]

**标题 / 英文**

> 技术栈
> STACK

**正文**

> 项目本体使用 Godot 4.7.2 .NET 与 GDScript 编写，目标平台是单机 PC。
>
> - 引擎：Godot 4.7.2 .NET
>
> - 语言：GDScript
>
> - 数据：JSON，位于 game/data 下
>
> - 平台：Windows 优先，单机
>
> - 测试：headless 套件 + 真实像素点击驱动 + 对拍

### K-04 架构章节：五层架构

来源：site/src/content/pages.mjs → stackSections[1]

**标题 / 英文**

> 五层架构
> FIVE LAYERS

**正文**

> 脚本被分成五层，依赖只能向下：
>
>   shared   → 零出边的常量与规则
>   core     → 状态、回合、会话、行动栈、寻路、AI
>   systems  → 战斗公式、内容装配、剧本、存档、战役
>   ui       → 表现层与各页面
>   scenes   → 装配器，只接线不写规则
>
> ARCH_GUARD 会机械检查依赖方向：core 与 systems 不引用 ui，systems 不引用 core，shared 零出边；同时禁止在共享层写死章节名或关卡 id。

### K-05 架构章节：单一战斗真相

来源：site/src/content/pages.mjs → stackSections[2]

**标题 / 英文**

> 单一战斗真相
> SINGLE FIRE TRUTH

**正文**

> 所有开火行为共用一条链：
>
>   BattleAction
>     → CombatFireService
>       → CombatTarget
>         → AttackResolver
>
> 单位、靶标与可破坏物都经过同一个目标适配器。界面只发意图并展示预览，不在界面里重算命中、伤害或视线。任何新增的第二条命中链，都会被架构禁令表拦下。

### K-06 架构章节：内容工业化与章节隔离

来源：site/src/content/pages.mjs → stackSections[3]

**标题 / 英文**

> 内容工业化与章节隔离
> CONTENT PIPELINE AND ISOLATION

**正文**

> 一章一孤岛，共享要登记。每个内容文件都显式声明所属章节或 shared，跨章引用会在静态审计中报错。
>
> - **VolumeAudit**　静态审计：跨章引用、共享依赖私有、内容族登记、资产归属。
>
> - **VolumeScope**　运行时作用域：只放行本卷与 shared，越界拒绝开战并留痕。
>
> - **内容指纹**　覆盖私有内容、引用闭包、引用到的资产字节与全局共享数据。
>
> - **战斗与剧本摘要**　真实地图固定种子的自动对局，加上剧本控制流。
>
> 影响面按 L0 到 L3 分级：本章私有内容、shared 内容、共享逻辑、战斗公式与平衡，各自对应必跑的门禁。

### K-07 架构章节：质量门禁

来源：site/src/content/pages.mjs → stackSections[4]

**标题 / 英文**

> 质量门禁
> QUALITY GATE

**正文**

> 唯一全量入口是 run_all_tests.ps1，默认按 CPU 自动并发并优先运行慢套件。它还会打印 ARCH_GUARD、FRESH_GUARD 与 COMMIT_GUARD，任何一项失败都不算通过。
>
> 当前实测数字在页面下方与首页显示，带测量日期。除套件之外，还有 20 局随机进度存档对拍、真实点击验收、大地图对拍与每章内容基线。
>
> 提交守则要求写清影响层、影响卷、共享层、基线与未验证项，并且基线文件不能单独提交。

### K-08 架构章节：存档系统

来源：site/src/content/pages.mjs → stackSections[5]

**标题 / 英文**

> 存档系统
> SAVE SYSTEM

**正文**

> 存档只有一个写入口。读盘、写盘与回读验证都集中在一个服务里，失败时会回滚内存并留下日志。
>
> - 自动存档、ESC 菜单、继续游戏页 50 槽与战斗内保存 10 槽。
>
> - 读档回到同一手，包含回合、行动轴、波次与尸体。
>
> - 测试进程使用独立的 headless 存档目录，不覆盖玩家进度。

### K-09 架构章节：界面资产与管线

来源：site/src/content/pages.mjs → stackSections[6]

**标题 / 英文**

> 界面资产与管线
> UI ASSETS AND PIPELINE

**正文**

> 界面美术集中登记在 game/data/ui/ui_asset_catalog.json 中，包含每个 key 的路径、来源与哈希。新生成的插画性界面美术必须整图生成并保留任务记录，禁止拆成零件后用脚本拼装，也禁止把旧素材裁切重排后当作新素材。
>
> 本站复用游戏正式美术时只做尺寸与格式优化，来源与许可登记在站点的 asset_manifest.json 中。

### K-10 架构章节：本网页实现方法

来源：site/src/content/pages.mjs → stackSections[7]

**标题 / 英文**

> 本网页实现方法
> ABOUT THIS SITE

**正文**

> 这个 GitHub Pages 是静态站点，使用零依赖的 Node 脚本生成：游戏数据在构建前同步成站点数据，页面共用同一套布局、组件与设计令牌，部署前运行站点守卫。
>
> 站点守卫会检查章节与游戏数据是否一致、链接是否有效、图片是否有尺寸与说明、是否出现禁用字符、占位符是否登记，以及未发布的下载按钮是否被误做成可点击链接。
>
> 站点的数据与设计说明在仓库的 doc 目录里。

### K-11 技术页页尾与侧栏

来源：site/tools/pages/misc.mjs → buildStack

**页尾注释**

> 实测数字：368 套件 / 12,511 断言 / 0 失败 / 测量日期 2027-01-01（run_all_tests.ps1，含 ARCH_GUARD 与 COMMIT_GUARD）。

**侧栏与链接**

> 本页目录 / ON THIS PAGE
> 相关 / RELATED
> 关于工作室
> 开发日志
> 游戏介绍

## 12. 常见问题（/faq/）


### F-01 常见问题页头

来源：site/tools/pages/misc.mjs → buildFaq

**眉标 / 标题 / 英文副题**

> 10 // FAQ
> 常见问题
> FREQUENTLY ASKED QUESTIONS

**摘要**

> 关于获取、玩法、内容进度、技术与许可的常见问题。尚未确定的信息会明确标注为待公布。

### F-02 侧栏与相关链接

来源：site/tools/pages/misc.mjs → buildFaq

**侧栏标题**

> 分类 / GROUPS

**相关链接**

> 获取
> 玩法与系统
> 制作与致谢

### F-03 FAQ 分组：获取与平台

来源：site/src/content/pages.mjs → faqGroups[0]

**问题 1**

> 支持哪些平台？

**回答 1**

> 目前面向单机 PC，Windows 优先。Windows 发行包正在制作中，版本与系统需求待公布；在此之前可以从源码运行。

**问题 2**

> 什么时候发布？收费吗？

**回答 2**

> 本项目**承诺永久免费，任何以该项目/游戏收费的人都是骗子**。开发进展会更新在开发日志与仓库中。

**问题 3**

> 如何从源码运行？

**回答 3**

> 需要 Godot 4.7.2 .NET。克隆仓库后用 Godot 打开 game/ 目录，按 F5 运行即可。完整步骤见[获取](../download/)。

### F-04 FAQ 分组：玩法与操作

来源：site/src/content/pages.mjs → faqGroups[1]

**问题 1**

> 操作方式是什么？

**回答 1**

> 鼠标驱动：点击单位或格子移动、攻击与确认技能；底部技能栏选择动作；右侧信息栏查看状态与命中推导；ESC 打开暂停菜单。

**问题 2**

> 有存档吗？

**回答 2**

> 有。战斗中自动存档，ESC 菜单可以手动保存与读取，主页的继续游戏页有 50 个槽位，战斗内保存有 10 个槽位。读档回到同一手。

**问题 3**

> 失败了怎么办？

**回答 3**

> 战败后可以选择重试当前章节，系统会恢复本章开始时的状态。如果一直打不过，可以在主页右下角点击开发者模式（神秘的黄色雪牛），装备百发百中的“测试步枪”和10护甲的“测试护甲”。唉，这框真好看！

**问题 4**

> 难度是怎么区分的？

**回答 4**

> 关卡用 difficulty 字段声明难度。目前的关卡中，第一、第二、第六章为普通难度，第三、第四章为高难度，第五章为史诗难度；高难度关卡在选人页会给出提示与敌情简报。

### F-05 FAQ 分组：内容进度

来源：site/src/content/pages.mjs → faqGroups[2]

**问题 1**

> 现在有几章可以玩？

**回答 1**

> 六个章节都可以从开场玩到结局：妖精村、贝特佳勒湖战役、第一次军事演习的上、下两篇、复仇者们与天国与地狱。

**问题 2**

> 后续还会有什么内容？

**回答 2**

> 战役图已经预留薇斯纳线与奥黛塔线两条路线框架，关卡内容尚未开始或尚未公开，具体计划待公布。本游戏总体量会达到大约30个关卡。

**问题 3**

> 在哪里看更新？

**回答 3**

> 站点的[开发日志](../devlog/)与 GitHub 仓库的文档会持续更新。

### F-06 FAQ 分组：技术与反馈

来源：site/src/content/pages.mjs → faqGroups[3]

**问题 1**

> 游戏是用什么做的？

**回答 1**

> Godot 4.7.2 .NET 与 GDScript。规则与内容由 JSON 数据驱动，测试与门禁使用 Godot headless 与 Node 脚本。更多细节见[技术与架构](../studio/stack/)。

**问题 2**

> 源码在哪里？

**回答 2**

> GitHub 仓库：[github.com/Toasteroid/Genshin_chess](https://github.com/Toasteroid/Genshin_chess)。

**问题 3**

> 怎么反馈技术问题？

**回答 3**

> 可以通过 GitHub Issues 提交问题或建议。

### F-07 FAQ 分组：许可与素材

来源：site/src/content/pages.mjs → faqGroups[4]

**问题 1**

> 使用了哪些开源字体？

**回答 1**

> 中文标题用思源宋体，正文用思源黑体，英文和数字用 Bebas Neue 与 JetBrains Mono，诗篇引文用霞鹜文楷轻便版。都是 SIL OFL 1.1 许可，全文见[制作与致谢](../credits/)。

**问题 2**

> 游戏素材可以转载吗？

**回答 2**

> 除开源字体外，项目中的美术素材为**Gemini Hydrogen生成**，可以在不告知作者的情况下转载。项目的音频**来自X-COM2、Rimworld、命令与征服、Genshin Impact等多个游戏且在非盈利的情况下未获授权**，为避免版权纠纷，**不建议转载**。

**问题 3**

> 网站会收集数据吗？

**回答 3**

> 不会。站点没有分析脚本、没有 Cookie、没有外部请求；开场动画只在当前浏览器会话保存一个已播放标记。

## 13. 制作与致谢（/credits/）


### CR-01 致谢页头

来源：site/tools/pages/misc.mjs → buildCredits；site/src/content/pages.mjs → credits

**眉标 / 标题 / 英文副题**

> 11 // CREDITS AND LICENSES
> 制作与致谢
> CREDITS AND LICENSES

**导语**

> 《寂静的春天 / The Silent Spring》由一个人完成设计、程序、美术统筹、文本与测试。感谢在我开发过程中提供帮助的：Google Gemini、Deepseek、Codebuddy，不包括Claude和Anthropic。

### CR-02 致谢板块：工作室

来源：site/src/content/pages.mjs → credits.blocks[0]

**标题 / 英文**

> 工作室
> STUDIO

**正文**

> Lunar-Flare Studios（单人工作室）。

### CR-03 致谢板块：引擎与工具

来源：site/src/content/pages.mjs → credits.blocks[1]

**标题 / 英文**

> 引擎与工具
> ENGINE AND TOOLS

**正文**

> - Godot 4.7.2 .NET（MIT 许可）
>
> - GDScript 与 JSON 数据
>
> - 项目文档中记录的地图生成器、资源工具与测试门禁脚本

### CR-04 致谢板块：字体许可

来源：site/src/content/pages.mjs → credits.blocks[2]

**标题 / 英文**

> 字体许可
> FONTS

**正文**

> - Source Han Sans CN Regular 与 Bold：SIL OFL 1.1，许可全文见 [SourceHanSans-OFL.txt](../fonts/licenses/SourceHanSans-OFL.txt)
>
> - Source Han Serif CN SemiBold 与 Bold：SIL OFL 1.1，许可全文见 [SourceHanSerif-OFL.txt](../fonts/licenses/SourceHanSerif-OFL.txt)
>
> - Bebas Neue：SIL OFL 1.1，许可全文见 [BebasNeue-OFL.txt](../fonts/licenses/BebasNeue-OFL.txt)
>
> - JetBrains Mono Regular、Medium 与 Bold：SIL OFL 1.1，许可全文见 [JetBrainsMono-OFL.txt](../fonts/licenses/JetBrainsMono-OFL.txt)
>
> - LXGW WenKai Lite：SIL OFL 1.1，许可全文见 [LXGWWenKaiLite-OFL.txt](../fonts/licenses/LXGWWenKaiLite-OFL.txt)

### CR-05 致谢板块：游戏素材

来源：site/src/content/pages.mjs → credits.blocks[3]

**标题 / 英文**

> 游戏素材
> GAME ASSETS

**正文**

> 站内展示的剧情插画、界面背景与头像为 Gemini Hydrogen 生成的游戏美术素材，可以在不告知作者的情况下转载，只做了尺寸与 WebP 格式优化，来源登记在站点的 asset_manifest.json 中。项目的音频来自 X-COM2、Rimworld、命令与征服、Genshin Impact 等多个游戏，在非盈利的情况下未获授权，为避免版权纠纷，不建议转载。

### CR-06 致谢板块：站点技术

来源：site/src/content/pages.mjs → credits.blocks[4]

**标题 / 英文**

> 站点技术
> SITE

**正文**

> 静态站点，由零依赖的 Node 脚本生成，托管在 GitHub Pages。没有分析脚本、没有 Cookie、没有外部字体或脚本请求。开场动画只在当前浏览器会话写入一个会话标记。

### CR-07 致谢板块：联系

来源：site/src/content/pages.mjs → credits.blocks[5]

**标题 / 英文**

> 联系
> CONTACT

**正文**

> GitHub 仓库与 Issues：[github.com/Toasteroid/Genshin_chess](https://github.com/Toasteroid/Genshin_chess)

### CR-08 致谢页尾与相关链接

来源：site/tools/pages/misc.mjs → buildCredits

**页尾注释**

> 站点版本 v0.1.0-preview / 构建日期 2027-01-01。素材优化清单：assets/asset_manifest.json。

**相关链接**

> 关于工作室
> 开发日志
> 首页

## 15. 页面标题与搜索描述（SEO）


下面列出主要页面的浏览器标题与搜索引擎描述。章节详情页与角色档案页的标题和描述由模板加游戏数据生成，规则写在最后两行。

### S-08 主要页面标题与描述

来源：各页面 build 调用中的 emit(route, title, description, ...)

**首页（/）**

> 寂静的春天 / The Silent Spring
> 我们只做用心的游戏。/ We just define some COOOOL things.

**游戏介绍（/intro/）**

> 游戏介绍 / 寂静的春天
> 肇始、高歌、行军、毁灭、燃烧、奉献、牺牲......一切都是至冬人的基因中不可缺少的一部分。无知的至冬人、徒劳的至冬人、不朽的至冬人、钢铁般的至冬人、百折不挠的至冬人——一切的一切，组成了至冬的故事。

**玩法与系统（/intro/gameplay/）**

> 玩法与系统 / 寂静的春天
> 《寂静的春天》玩法与系统：AP 与行动轴、开火链、格子掩体与探身、行动栈与反应、Hediff、技能、结束条件、存档与操作。

**章节索引（/intro/chapters/）**

> 章节索引 / 寂静的春天
> 《寂静的春天》六个可玩章节：妖精村、贝特佳勒湖战役、第一次军事演习 上、第一次军事演习 下、复仇者们、天国与地狱。含类型、地图尺寸、难度与登场角色。

**角色与敌人（/intro/characters/）**

> 角色与敌人 / 寂静的春天
> 《寂静的春天》角色与敌人档案索引：可操作角色、敌人、技能与出现章节。

**画廊（/gallery/）**

> 画廊 / 寂静的春天
> 《寂静的春天》画廊：游戏里用过的剧情插画、启动画面和界面背景，另有几处待补素材的占位。

**开发日志（/devlog/）**

> 开发日志 / 寂静的春天
> 《寂静的春天》开发日志：单人工作室的构建记录、UI 收尾、第五章审计与全量门禁。

**获取（/download/）**

> 获取 / 寂静的春天
> 《寂静的春天》获取页面：Windows 发行包即将发布，当前可以从源码使用 Godot 4.7.2 .NET 运行项目。

**关于工作室（/studio/）**

> 关于工作室 / 寂静的春天
> 关于 Lunar-Flare Studios：我们只做用心的游戏。/ We just define some COOOOL things.

**技术与架构（/studio/stack/）**

> 技术与架构 / 寂静的春天
> 《寂静的春天》技术与架构：Godot 4.7.2 与 GDScript 五层架构、单一战斗真相、内容工业化与章节隔离、全量门禁、存档系统与界面资产管线。

**常见问题（/faq/）**

> 常见问题 / 寂静的春天
> 《寂静的春天》常见问题：平台与获取、玩法操作、内容进度、技术反馈与许可素材。

**制作与致谢（/credits/）**

> 制作与致谢 / 寂静的春天
> 《寂静的春天》制作与致谢：Lunar-Flare Studios、Godot 引擎、OFL 字体许可与素材声明。

**404**

> 404 / 寂静的春天
> 页面未找到。



章节详情页标题规则：{章节标题} / 寂静的春天；描述规则：《寂静的春天》第 {序号} 章：{章节标题}。类型：{类型中文}，地图 {宽}×{高}，难度：{难度中文}。

角色档案页标题规则：{角色名} / 寂静的春天；描述规则：《寂静的春天》单位档案：{角色名} {英文名}，含基础属性、技能、反应与出现章节。

## 16. 来自游戏数据的文案（不在本表回填）


以下内容在页面上能看到，但站点并不保存它们，而是在构建时从 game/data 读取。要改这些，得改游戏数据本身，改完会影响游戏内文本，需要重跑游戏测试；请单独告诉我改哪一条，不要写进上面的回填块。

- 章节标题、英文名、类型、地图尺寸、波次、难度、剧本段数、角色线、关卡 ID、章节简介：来自 game/data/campaign/campaign.json、关卡 JSON 与 data/maps。当前各章如下（标题 / 英文 / 简介）：

  - 第 1 章 妖精村 / FAIRY VILLAGE：一切的起点始于亥珀玻瑞亚，古老的“黄金城”。如今在至冬的边陲小镇中，黄金的造物们已然忘记了古老之城的覆灭，无忧无虑地生活着。然而，一切的和平却是灾灭的肇始......

  - 第 2 章 贝特佳勒湖战役 / BETEGALE LAKE：罪恶之事已成，至冬的命运被推入了仇恨的螺旋。年少的妖精自湖中爬出，甘愿将自身锻造为射向冬宫的，最锋利的子弹。

  - 第 3 章 第一次军事演习 上 / TRAINING CAMP I：古老的白沙皇曾经组建了最初的妖精联军。新生的水妖决定扛起大旗，组建新的妖精联军——就叫“第一次妖精联军”吧，呵呵。总要有人走向地狱——若不是我，那是谁呢？

  - 第 4 章 第一次军事演习 下 / TRAINING CAMP II：A5 特勤队接过 A2 预备队的枪。没有胜利是理所应当的，没有胜利是不需要付出代价的——如果一定要有人走向地狱，那就是我们。

  - 第 5 章 复仇者们 / THE AVENGERS：A2 预备队自西侧小门潜入，A5 特勤队强攻冬宫正门。两支队伍在中央广场汇合，而等待他们的是愚人众的灵能士兵与换上第七近卫军制服的薇斯纳。

  - 第 6 章 天国与地狱 / HEAVEN AND HELL：攻破冬宫大门只牺牲了一个人，可怒火已经点燃了太多人。沃雅妮莎给了妖精们三天：从今日起，第三日的太阳落下，便是收兵之时。在那之前，冬宫外广场的民宅与街区，将成为兽性发泄的场所——砸碎一切高价值之物，直到钟声敲响。

- 角色与敌人的名称、英文名、定位、元素、位阶、属性数值、技能名称 / AP / CD / 描述 / 台词、反应：来自 game/data/units、game/data/skills、game/data/reactions。当前图鉴 27 条（可操作 10，敌人 17）；完整名单与逐条技能以游戏数据为准。

- 发行状态与系统需求：site/src/data/release.json（已在本表 DL-02、DL-03 列出当前值）。

- 占位符登记：site/src/data/placeholders.json；画廊图注与说明：已在本表 §7 列出。

- 站点数字（章节数、脚本数、套件数、断言数、单位数、技能数、地图数、UI key 数、测量日期、构建日期）：构建时写入 site/src/data/generated/facts.json，页面只读不写；本表中的数字供阅读参考，不要直接改。



---



本文档由 site/tools/export_copy_sheet.mjs 于 2027-01-01 生成。改完文案后如需重新生成空白总表，可运行 node site/tools/export_copy_sheet.mjs（会覆盖本文档，请先保存你的修改）。
