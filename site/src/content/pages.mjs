// Page copy for the GitHub Pages site (content only; data numbers are injected from generated facts).
// HARD RULE: never use the middle dot (U+00B7) or pipe (U+007C) character in anything user-visible.

export const siteInfo = {
  nameZh: '寂静的春天',
  nameEn: 'THE SILENT SPRING',
  studio: 'LUNAR-FLARE STUDIOS',
  repo: 'https://github.com/Toasteroid/Genshin_chess',
  siteUrl: 'https://toasteroid.github.io/Genshin_chess/',
};

export const home = {
  eyebrow: 'LUNAR-FLARE STUDIOS // SOLO DEV // GODOT 4.7',
  statusLabel: 'STATUS: PLAYABLE',
  taglineZh: '我们只做用心的游戏。',
  taglineEn: 'We just define some COOOOL things.',
  heroCaption: 'CHAPTER 01 / FAIRY VILLAGE',
  heroNote: '官方剧情插画 第一章 妖精村',
  pillars: [
    { no: '01', title: '行动栈与格子掩体', body: '每个行动都有代价。掩体是棋盘上的格子：全身挡视线，半身可通行，没有视线时可以探身射击。' },
    { no: '02', title: '战棋与 Galgame 叙事', body: '台词气泡、镜头锁定与演出直接运行在战场上。剧本是关卡单文件里的数据，不离开战斗场景。' },
    { no: '03', title: '随时可停可续', body: '自动存档加 ESC 存取，主页 50 槽管理。读档回到同一手：血量、AP、站位、回合、行动轴、波次、尸体与倒地倒计时全部还原。' },
  ],
  entries: [
    { href: 'intro/gameplay/', tag: 'SYSTEMS', title: '玩法与系统', desc: 'AP 与行动轴、开火链、掩体与探身、反应、Hediff、存档。', icon: 'circuit' },
    { href: 'intro/chapters/', tag: 'CHAPTERS', title: '章节与故事', desc: '五个可玩章节的路线、规则、登场角色与画面。', icon: 'star' },
    { href: 'intro/characters/', tag: 'ROSTER', title: '角色与敌人', desc: '可操作角色与敌人的档案、技能与出现章节。', icon: 'hex' },
    { href: 'studio/', tag: 'STUDIO', title: '幕后工作室', desc: '一个人的工作室，以及可验证的工程数据。', icon: 'terminal' },
  ],
};

export const intro = {
  meta: [
    ['类型', '2D 网格战棋'],
    ['平台', '单机 PC'],
    ['引擎', 'Godot 4.7.2 .NET'],
    ['语言', '简体中文'],
    ['状态', '五章可玩 开发中'],
  ],
  lead: '《寂静的春天 / The Silent Spring》是一款平面网格类四格战棋。其具有自研独创的战斗规则与战斗系统，以及受到《边缘世界 / Rimworld》启发的，精美的手绘美术风格素材。',
  blocks: [
    {
      id: 'what',
      no: '01',
      title: '游戏介绍',
      en: 'WHAT IT IS',
      html: [
        '<p>《寂静的春天 / The Silent Spring》是一款平面网格类四格战棋。其具有自研独创的战斗规则与战斗系统，以及受到《边缘世界 / Rimworld》启发的，精美的手绘美术风格素材。该游戏具有战棋的通用规则——移动、掩体、开火、蹲伏等角色通用行动。除此之外，本游戏还具备行动轴，以及行动轴插入的能力（如监视、借机攻击、受击反击）。</p>',
        '<p>该游戏的一大特点是剧情即战斗，战斗即剧情。二者被无缝融入在一起，而非常见战棋的随机化/模块化生成的通用地图。每一个剧情里的重要场景（如妖精聚落、至冬宫、至冬宫前广场、科洛列夫茨基剧院）都配备了专门的地图，在同一个地点里发生的事件，也编排在同一张地图中。</p>',
        '<p>该游戏具备手动与自动存档功能。</p>',
      ].join(''),
    },
    {
      id: 'world',
      no: '02',
      title: '世界与故事',
      en: 'WORLD AND STORY',
      html: [
        '<p>一切的起点始于亥珀玻瑞亚，古老的“黄金城”。如今在至冬的边陲小镇中，黄金的造物们已然忘记了古老之城的覆灭，无忧无虑地生活着。然而，一切的和平却是灾灭的肇始。</p>',
        '<p>目前已实现的主线是沃雅妮莎线。薇斯纳线与奥黛塔线已经预留路线框架，关卡内容待后续更新补充。</p>',
        '<p>按顺序阅读每个章节，请前往<a href="chapters/">章节索引</a>。第五章相关页面会把剧透内容默认折叠。</p>',
      ].join(''),
    },
    {
      id: 'glance',
      no: '03',
      title: '玩法总览',
      en: 'GAMEPLAY AT A GLANCE',
      html: [
        '<p>本游戏的战斗机制是自研的，具备战棋的通用规则，但也加入了独有的特征：</p>',
        '<ul class="feature-list">',
        '<li><strong>AP 与行动轴</strong>　每个单位在自己的回合获得2个AP（行动点）。主武器射击会消耗全部 AP 并结束自身的回合，副武器与换弹等次要动作只消耗 1 AP。移动根据距离的长短消耗AP，可消耗1~2不等的AP。</li>',
        '<li><strong>命中链</strong>　一次攻击从动作发出到结算，会经历完整的命中链。命中链分为两个阶段：命中-闪避阶段，与伤害结算阶段。</li>',
        '<li><strong>格子掩体与探身</strong>　掩体分为半身掩体（常见如桌子、椅子、栅栏、家具）与全身掩体（常见如墙、树）。全身掩体会阻挡LoS（Line of Sight）且不可通行，半身掩体可以通行。当角色不具备LoS，没有视线的时候，如果紧邻全身掩体，可以从掩体侧面进行探身射击，但探身射击的时候会失去全身掩体的阻挡保护。</li>',
        '<li><strong>状态效果</strong>　部分技能与场景效果会在角色身上施加Hediff（状态效果）。</li>',
        '<li><strong>反应与监视</strong>　监视会立刻结束自身的回合，但在敌人移动进入自身射程的瞬间临时打断敌人行动并追加一次主武器射击（并非X-COM系列的副武器射击）。当主武器为近战武器，且副武器为远程武器时，才会进行副武器射击。</li>',
        '<li><strong>数据驱动关卡</strong>　本游戏已实现全要素、全流程的数据结构化。相比于普通同人游戏，这具备更好的工程维护性、更强的可拓展性与更好的性能表现。</li>',
        '</ul>',
        '<p>完整的规则说明在<a href="gameplay/">玩法与系统</a>。</p>',
      ].join(''),
    },
    {
      id: 'audience',
      no: '04',
      title: '适合谁',
      en: 'WHO IT IS FOR',
      html: [
        '<ul class="feature-list">',
        '<li>你对《Genshin Impact》的故事、角色与历史感兴趣，愿意尝试不同风格的至冬故事。</li>',
        '<li>你对战棋规则感兴趣，想要适度的挑战但不过于困难。</li>',
        '<li>你自己在做同人项目或MOD，想看一看别人怎么做。</li>',
        '</ul>',
        '<p>如果你也在一个人做项目，<a href="../studio/stack/">技术与架构</a>里有能够帮助到你的东西。</p>',
      ].join(''),
    },
  ],
};

export const gameplay = {
  sections: [
    {
      id: 'turn', no: '01', title: '回合与行动经济', en: 'TURNS AND ACTION ECONOMY',
      html: [
        '<p>本作战斗的基本单位是大回合（局内回合）。每个大回合开始时，依照角色主动性（MOTIVE）顺序由高到低生成左侧的行动轴，每个角色轮到自身的回合（小回合）时获得2点AP。AP消耗的方式如下：</p>',
        '<ul>',
        '<li><strong>主武器射击</strong>消耗全部 AP，并结束这个单位的回合（如果在2AP的状态下进行主武器射击，会直接消耗全部2点AP，因此推荐先进行1AP移动再射击）。</li>',
        '<li><strong>副武器、换弹等次要动作</strong>只消耗 1 AP，不结束回合。因此一个单位可以在同一个自身回合内用副武器射击2次。</li>',
        '<li><strong>移动</strong>按路径长度消耗 AP。长度在1~SPEED之间消耗1AP，SPEED~2SPEED之间消耗2AP。</li>',
        '<li><strong>行动轴</strong>的顺序不一定是实际行动顺序。如果一部分单位有在自身的小回合之外行动的技能（比如监视、借机攻击、反击等），这些技能的顺序优先于行动轴。</li>',
        '</ul>',
        '<p>回合顺序每轮只排序一次，平局使用确定性的次级属性，不会出现随机数导致的同主动性角色行动顺序不固定的情况。</p>',
      ].join(''),
    },
    {
      id: 'fire', no: '02', title: '开火与命中', en: 'SHOOT & AIM',
      html: [
        '<p>在本作中，一次完整的开火会依次经过以下链条进行逐级判断：</p>',
        '<p class="chain-line">命中 → 闪避 → 减伤率 → 护甲 → 护盾 → HP</p>',
        '<pre class="code-block"><code>BattleAction\n  → CombatFireService\n    → CombatTarget\n      → AttackResolver</code></pre>',
        '<p>一次开火成立后，首先需要经过命中-闪避对抗——敌人的防御力会根据一定的公式自动转化为基础闪避率（防御力并不是减伤属性），与敌人技能等Hediff带来的闪避率互相叠加。<br>经过命中-闪避对抗后，少数位阶较高（Inscribed/BOSS）的敌人或特殊敌人会拥有百分比减伤。在计算完百分比减伤后，开火的伤害会再次经过敌人护甲（ARMOR）的削减。<br>剩余的伤害为本次开火的真实伤害。如果敌人有护盾，会优先扣除护盾，最后才扣除敌人的生命值。</p>',
        '<p>护盾有单独的削减与破盾反馈。护甲完全吸收伤害时会显示 BLOCK，而未通过命中-闪避对抗的射击会显示MISS。</p>',
      ].join(''),
    },
    {
      id: 'board', no: '03', title: '棋盘、掩体与探身', en: 'BOARD, COVER AND PEEK',
      html: [
        '<p>棋盘中拥有两种不同类型的掩体：全身掩体与半身掩体。二者的区别在于：</p>',
        '<ul>',
        '<li><strong>全身掩体</strong>不可通行，且挡住单位的视线。即使从全身掩体后探身监视或射击，探身期间挡住敌人视线的保护失效，仍然具有全身掩体固有的40%闪避率加成。</li>',
        '<li><strong>半身掩体</strong>可以允许单位通行，同时提供较弱的掩体保护——20%的闪避率加成。</li>',
        '<li><strong>探身射击</strong>在没有视线时允许单位探出与自身相邻的全身掩体完成射击。</li>',
        '</ul>',
      ].join(''),
    },
    {
      id: 'reactions', no: '04', title: '行动轴与回合外反应', en: 'INTERRUPTS AND REACTIONS',
      html: [
        '<p>在本作中，存在多种超越行动轴的规则，进行自身回合（小回合）外行动的方法：</p>',
        '<ul>',
        '<li><strong>监视</strong>在敌人进入射程并移动时触发。和X-COM系列不一样，本作的监视得到了大幅强化，可以使用主武器（不仅限于副武器）进行射击，且<strong>没有命中率惩罚</strong>。因此，在部分场合使用监视，可以让敌人主动走出掩体暴露，而自己不必暴露。</li>',
        '<li><strong>借机攻击</strong>是特定角色的固有被动技能。当敌人进入或退出自身周围的近战控制区时，可以立即进行一次近战开火行动，而不必等到自身的回合。</li>',
        '<li><strong>受击反击</strong>是特定角色的固有被动技能。在受伤后，会立刻对来源进行反击，而不必等到自身的回合。</li>',
        '</ul>',
      ].join(''),
    },
    {
      id: 'hediffs', no: '05', title: '状态效果', en: 'HEDIFF',
      html: [
        '<p>一些角色、敌人的技能以及环境/关卡效果会给单位添加状态效果（Hediff）。Hediff的结算、触发、产生、终结方式各不相同，但均具备以下的特性：</p>',
        '<ul>',
        '<li>支持固定值、百分比与叠层乘算的属性修正。</li>',
        '<li>支持每回合持续伤害，例如燃烧。</li>',
        '<li>支持被特定技能解除，以及按家族覆写。</li>',
        '</ul>',
        '<p>开局Hediff与波次单位也可以带着初始的状态效果入场。</p>',
      ].join(''),
    },
    {
      id: 'skills', no: '06', title: '角色与技能', en: 'UNITS AND SKILLS',
      html: [
        '<p>每个角色和敌人都有不同的技能。一些低阶的敌人可能没有技能。<br>技能分为两部分：类型与机制。技能的类型有主动与被动、是否强制结束自身回合两部分。</p>',
        '<p>常见机制包括：心控、飞行与穿人、强制位移与失衡、延迟区域轰炸、召唤、反击、固定行动循环，以及 BOSS 专属 UI 样式。</p>',
        '<p>可操作角色与敌人的技能列表可以在<a href="../characters/">角色与敌人</a>查看。</p>',
      ].join(''),
    },
    {
      id: 'clear', no: '07', title: '关卡结束条件', en: 'LEVEL CLEAR RULES',
      html: [
        '<p>不同的关卡根据剧情需要，有不同的胜利条件。以下列出一些常见的条件：</p>',
        '<ul>',
        '<li><strong>annihilation</strong>　歼灭目标。</li>',
        '<li><strong>rescue</strong>　营救目标。</li>',
        '<li><strong>defense</strong>　防御。</li>',
        '<li><strong>survival</strong>　生存。</li>',
        '</ul>',
        '<p>只有当达成关卡结束条件的时候，才会判定胜利。因此，在攻略关卡的时候，一定要提前看清——例如营救关卡中把敌人全部歼灭，并不会判定胜利。</p>',
      ].join(''),
    },
    {
      id: 'save', no: '08', title: '存档与暂停', en: 'SAVES AND PAUSE',
      html: [
        '<ul>',
        '<p>本作在战斗中拥有<strong>自动存档</strong>功能。然而，仅仅依靠自动存档是不够的，在一些难度较高的关卡中，需要灵活运用局内存档（S/L）来帮助自身获得优势。以下是存档的一些简要补充：</p>',
        '<ul>',
        '<li><strong>ESC 菜单</strong>可以保存与读取存档，也可以暂停。</li>',
        '<li><strong>继续游戏页</strong>提供 50 个槽位，支持搜索、排序、改名与删除。</li>',
        '<li><strong>战斗内保存选择</strong>提供 10 个槽位。</li>',
        '<li><strong>读档</strong>为全盘恢复，应该不会导致游戏进程异常或损失（如果真的损失了，请在Github上提出Issue！）。</li>',
        '</ul>',
      ].join(''),
    },
    {
      id: 'controls', no: '09', title: '操作方式', en: 'CONTROLS',
      html: [
        '<p>本作拥有经过多次优化后，极简的操作系统。几乎一切的动作都可以通过鼠标完成。</p>',
        '<ul>',
        '<li>鼠标点击单位或格子进行移动、攻击与技能确认。</li>',
        '<li>底部技能栏选择通用动作与装备授予的技能，左侧SKILL使用角色技能，右侧信息栏查看状态与命中推导。</li>',
        '<li>ESC 打开暂停与存档菜单。</li>',
        '</ul>',
      ].join(''),
    },
    {
      id: 'data', no: '10', title: '数据驱动与可复现', en: 'DATA DRIVEN AND REPRODUCIBLE',
      html: [
        '<p><strong>如果您是玩家，这一章的内容对您来说可能无关紧要。这一章主要面向开发者与MOD/关卡制作人员。</strong></p>',
        '<p>单位、技能、武器、状态、AI、地图与剧本在本作当中的数据存储形式都是 JSON文件。<br>为了保证章节隔离（章节内修改不会导致跨章节错误），在测试中章节内容有明确的归属：每个内容文件必须声明所属章节或 shared，跨章引用会在静态审计里报错。</p>',
        '<p>每个章节有内容指纹与战斗摘要基线，改动共享层会让相关章节的指纹同步变化。因此，如果修改了共享层的逻辑、资源与架构，需要在确保内容无误后重新签署章节内容指纹和基线。</p>',
        '<p>详细内容见<a href="../../studio/stack/">技术与架构</a>。</p>',
      ].join(''),
    },
  ],
};

export const chapterExtras = {
  'fairy-village': {
    tagline: '在至冬边远的妖精聚落内，进行游戏的基础教学与第一场实战。',
    tags: ['教学', '歼灭', '第一章'],
    highlights: [
      '可操作角色为三名特点各不相同的民兵，快速了解战棋中角色的分工与定位。',
      '教学章按剧本生成与回收专属靶子，讲解移动、副武器与主武器等基本概念。',
      '一场并不困难的实战——如果您有战棋类游戏的经验，应当不会在这里遇到什么阻碍。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '教学二 移动与射击演示', meta: 'PLACEHOLDER / FAIRY VILLAGE 01' },
      { id: 'chapter-shot-2', caption: '三波敌人与心控演出', meta: 'PLACEHOLDER / FAIRY VILLAGE 02' },
    ],
  },
  'betegale-lake': {
    tagline: '见证滔天罪业的铸成。在这里开始你的第一场营救关卡。',
    tags: ['营救', '第二章'],
    highlights: [
      '在营救关卡里面敌人几乎不会攻击——专注自己的事情。',
      '了解抱起、撤离区、时限的概念。',
      '与剧情完全融为一体的战斗体验。',
      '丰富的剧情与CG。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '雪原、湖泊与撤离区', meta: 'PLACEHOLDER / BETEGALE LAKE 01' },
      { id: 'chapter-shot-2', caption: '抱起幸存者走向撤离区', meta: 'PLACEHOLDER / BETEGALE LAKE 02' },
    ],
  },
  'training-camp-i': {
    tagline: '大战前的第一次特训，也是唯一一次。',
    tags: ['高难度', '特训', '第三章'],
    highlights: [
      '了解你的第一支五人小队——其中包括强大的星之楔持有者，薇斯纳。',
      '手把手的训练让你熟悉每一个人物的技能。',
      '支持战前选人配装，并可从敌情简报查看本关敌人规模与位阶威胁。',
      '第一次遭遇有战术配合的敌人小队——也许需要动动脑袋想了。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '特训场与训练假人', meta: 'PLACEHOLDER / TRAINING CAMP I 01' },
      { id: 'chapter-shot-2', caption: '敌情简报与出击准备', meta: 'PLACEHOLDER / TRAINING CAMP I 02' },
    ],
  },
  'training-camp-ii': {
    tagline: '大人们总要替孩子们承担更多——包括更危险的战场。',
    tags: ['高难度', '特训', '第四章'],
    highlights: [
      '了解并熟悉你的第二支小队——他们将会成为此后的战斗中坚力量。',
      '时光赋予了他们更加强大的战斗能力，包括更加强大的技能。',
      '手把手的特训让你熟悉每一个单位的战斗风格、技能机制。',
      '与之前同样的敌人小队，因为自身角色不同，所需的战术也不同。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '特训课：掷网与假人', meta: 'PLACEHOLDER / TRAINING CAMP II 01' },
      { id: 'chapter-shot-2', caption: '战后的结尾 MV', meta: 'PLACEHOLDER / TRAINING CAMP II 02' },
    ],
  },
  'avengers': {
    tagline: '复仇者们开始行动了。对于长生者而言，活着只是活着，死亡才是意义。',
    tags: ['第五章', 'BOSS', '史诗难度'],
    highlights: [
      '超大型地图，包含不同功能的战斗区块。',
      '4+4的两支可操作小队，丰富的战术可供选择。',
      '第一次遇见具有压迫感的BOSS级单位。',
      '非常困难的战斗——即使对有一定基础的战棋玩家也是如此。',
    ],
    spoiler: true,
    spoilerNote: '本页有第五章的登场角色、BOSS 与剧情摘要，默认折叠。展开就会看到剧透。',
    screenshots: [
      { id: 'chapter-shot-1', caption: '冬宫三合一地图', meta: 'PLACEHOLDER / THE AVENGERS 01' },
      { id: 'chapter-shot-2', caption: 'BOSS 薇斯纳 Alter', meta: 'PLACEHOLDER / THE AVENGERS 02' },
    ],
  },
};

export const studio = {
  whoami: [
    '> whoami',
    'lunar-flare / solo developer / Godot 4.7.2 .NET + GDScript',
    '> ls',
    'game/  doc/  backgrounds/  musics/  textures/  site/',
    '> ./run_all_tests.ps1',
  ],
  paragraphs: [
    '一个最重要的事实——Lunar-Flare Studios 只有我一个人。《寂静的春天》的设计、程序、美术统筹、文本和测试，都是我在做。虽然Studios有一个s，但这个s是为大模型们准备的——我拖了AI大人的后腿，哈哈！开个玩笑。',
    '一个人做项目，缺的往往不是点子，是拦住自己别把东西搞砸的办法。因此，这个项目很多时间花在管线上：数据和表现彻底分开，禁止平行系统，章节之间互相隔离，提交前跑全量测试、真实点击验收和存档对拍。这些东西非常的无奈和丑陋，但比起真实公司的决策会、办公室政治、扯皮，仍然好看多了。',
    '开发的过程写在开发日志里。对游玩游戏的玩家来说可能无关紧要，但我还是决定公布一部分文档——因为这是我作为“领头人”和“方向盘”，所付出的心血。',
  ],
};

export const stackSections = [
  {
    id: 'stack', no: '01', title: '技术栈', en: 'STACK',
    html: [
      '<p>项目本体使用 Godot 4.7.2 .NET 与 GDScript 编写，目标平台是单机 PC。</p>',
      '<ul>',
      '<li>引擎：Godot 4.7.2 .NET</li>',
      '<li>语言：GDScript</li>',
      '<li>数据：JSON，位于 game/data 下</li>',
      '<li>平台：Windows 优先，单机</li>',
      '<li>测试：headless 套件 + 真实像素点击驱动 + 对拍</li>',
      '</ul>',
    ].join(''),
  },
  {
    id: 'layers', no: '02', title: '五层架构', en: 'FIVE LAYERS',
    html: [
      '<p>脚本被分成五层，依赖只能向下：</p>',
      '<pre class="code-block"><code>shared   → 零出边的常量与规则\ncore     → 状态、回合、会话、行动栈、寻路、AI\nsystems  → 战斗公式、内容装配、剧本、存档、战役\nui       → 表现层与各页面\nscenes   → 装配器，只接线不写规则</code></pre>',
      '<p>ARCH_GUARD 会机械检查依赖方向：core 与 systems 不引用 ui，systems 不引用 core，shared 零出边；同时禁止在共享层写死章节名或关卡 id。</p>',
    ].join(''),
  },
  {
    id: 'fire', no: '03', title: '单一战斗真相', en: 'SINGLE FIRE TRUTH',
    html: [
      '<p>所有开火行为共用一条链：</p>',
      '<pre class="code-block"><code>BattleAction\n  → CombatFireService\n    → CombatTarget\n      → AttackResolver</code></pre>',
      '<p>单位、靶标与可破坏物都经过同一个目标适配器。界面只发意图并展示预览，不在界面里重算命中、伤害或视线。任何新增的第二条命中链，都会被架构禁令表拦下。</p>',
    ].join(''),
  },
  {
    id: 'content', no: '04', title: '内容工业化与章节隔离', en: 'CONTENT PIPELINE AND ISOLATION',
    html: [
      '<p>一章一孤岛，共享要登记。每个内容文件都显式声明所属章节或 shared，跨章引用会在静态审计中报错。</p>',
      '<ul>',
      '<li><strong>VolumeAudit</strong>　静态审计：跨章引用、共享依赖私有、内容族登记、资产归属。</li>',
      '<li><strong>VolumeScope</strong>　运行时作用域：只放行本卷与 shared，越界拒绝开战并留痕。</li>',
      '<li><strong>内容指纹</strong>　覆盖私有内容、引用闭包、引用到的资产字节与全局共享数据。</li>',
      '<li><strong>战斗与剧本摘要</strong>　真实地图固定种子的自动对局，加上剧本控制流。</li>',
      '</ul>',
      '<p>影响面按 L0 到 L3 分级：本章私有内容、shared 内容、共享逻辑、战斗公式与平衡，各自对应必跑的门禁。</p>',
    ].join(''),
  },
  {
    id: 'gate', no: '05', title: '质量门禁', en: 'QUALITY GATE',
    html: [
      '<p>唯一全量入口是 run_all_tests.ps1，默认按 CPU 自动并发并优先运行慢套件。它还会打印 ARCH_GUARD、FRESH_GUARD 与 COMMIT_GUARD，任何一项失败都不算通过。</p>',
      '<p>当前实测数字在页面下方与首页显示，带测量日期。除套件之外，还有 20 局随机进度存档对拍、真实点击验收、大地图对拍与每章内容基线。</p>',
      '<p>提交守则要求写清影响层、影响卷、共享层、基线与未验证项，并且基线文件不能单独提交。</p>',
    ].join(''),
  },
  {
    id: 'save', no: '06', title: '存档系统', en: 'SAVE SYSTEM',
    html: [
      '<p>存档只有一个写入口。读盘、写盘与回读验证都集中在一个服务里，失败时会回滚内存并留下日志。</p>',
      '<ul>',
      '<li>自动存档、ESC 菜单、继续游戏页 50 槽与战斗内保存 10 槽。</li>',
      '<li>读档回到同一手，包含回合、行动轴、波次与尸体。</li>',
      '<li>测试进程使用独立的 headless 存档目录，不覆盖玩家进度。</li>',
      '</ul>',
    ].join(''),
  },
  {
    id: 'assets', no: '07', title: '界面资产与管线', en: 'UI ASSETS AND PIPELINE',
    html: [
      '<p>界面美术集中登记在 game/data/ui/ui_asset_catalog.json 中，包含每个 key 的路径、来源与哈希。新生成的插画性界面美术必须整图生成并保留任务记录，禁止拆成零件后用脚本拼装，也禁止把旧素材裁切重排后当作新素材。</p>',
      '<p>本站复用游戏正式美术时只做尺寸与格式优化，来源与许可登记在站点的 asset_manifest.json 中。</p>',
    ].join(''),
  },
  {
    id: 'site', no: '08', title: '本网页实现方法', en: 'ABOUT THIS SITE',
    html: [
      '<p>这个 GitHub Pages 是静态站点，使用零依赖的 Node 脚本生成：游戏数据在构建前同步成站点数据，页面共用同一套布局、组件与设计令牌，部署前运行站点守卫。</p>',
      '<p>站点守卫会检查章节与游戏数据是否一致、链接是否有效、图片是否有尺寸与说明、是否出现禁用字符、占位符是否登记，以及未发布的下载按钮是否被误做成可点击链接。</p>',
      '<p>站点的数据与设计说明在仓库的 doc 目录里。</p>',
    ].join(''),
  },
];

export const faqGroups = [
  {
    id: 'platform', title: '获取与平台',
    items: [
      { q: '支持哪些平台？', a: '<p>目前面向单机 PC，Windows 优先。Windows 发行包正在制作中，版本与系统需求待公布；在此之前可以从源码运行。</p>' },
      { q: '什么时候发布？收费吗？', a: '<p>本项目<strong>承诺永久免费，任何以该项目/游戏收费的人都是骗子</strong>。开发进展会更新在开发日志与仓库中。</p>' },
      { q: '如何从源码运行？', a: '<p>需要 Godot 4.7.2 .NET。克隆仓库后用 Godot 打开 game/ 目录，按 F5 运行即可。完整步骤见<a href="../download/">获取</a>。</p>' },
    ],
  },
  {
    id: 'play', title: '玩法与操作',
    items: [
      { q: '操作方式是什么？', a: '<p>鼠标驱动：点击单位或格子移动、攻击与确认技能；底部技能栏选择动作；右侧信息栏查看状态与命中推导；ESC 打开暂停菜单。</p>' },
      { q: '有存档吗？', a: '<p>有。战斗中自动存档，ESC 菜单可以手动保存与读取，主页的继续游戏页有 50 个槽位，战斗内保存有 10 个槽位。读档回到同一手。</p>' },
      { q: '失败了怎么办？', a: '<p>战败后可以选择重试当前章节，系统会恢复本章开始时的状态。如果一直打不过，可以在主页右下角点击开发者模式（神秘的黄色雪牛），装备百发百中的“测试步枪”和10护甲的“测试护甲”。唉，这框真好看！</p>' },
      { q: '难度是怎么区分的？', a: '<p>关卡用 difficulty 字段声明难度。目前的关卡中，第三、第四章为高难度，第五章为史诗难度，前两章为普通难度；高难度关卡在选人页会给出提示与敌情简报。</p>' },
    ],
  },
  {
    id: 'content', title: '内容进度',
    items: [
      { q: '现在有几章可以玩？', a: '<p>五个章节都可以从开场玩到结局：妖精村、贝特佳勒湖战役、第一次军事演习的上、下两篇，以及复仇者们。</p>' },
      { q: '后续还会有什么内容？', a: '<p>战役图已经预留薇斯纳线与奥黛塔线两条路线框架，关卡内容尚未开始或尚未公开，具体计划待公布。本游戏总体量会达到大约30个关卡。</p>' },
      { q: '在哪里看更新？', a: '<p>站点的<a href="../devlog/">开发日志</a>与 GitHub 仓库的文档会持续更新。</p>' },
    ],
  },
  {
    id: 'tech', title: '技术与反馈',
    items: [
      { q: '游戏是用什么做的？', a: '<p>Godot 4.7.2 .NET 与 GDScript。规则与内容由 JSON 数据驱动，测试与门禁使用 Godot headless 与 Node 脚本。更多细节见<a href="../studio/stack/">技术与架构</a>。</p>' },
      { q: '源码在哪里？', a: '<p>GitHub 仓库：<a href="https://github.com/Toasteroid/Genshin_chess" rel="noopener" target="_blank">github.com/Toasteroid/Genshin_chess</a>。</p>' },
      { q: '怎么反馈技术问题？', a: '<p>可以通过 GitHub Issues 提交问题或建议。</p>' },
    ],
  },
  {
    id: 'license', title: '许可与素材',
    items: [
      { q: '使用了哪些开源字体？', a: '<p>中文标题用思源宋体，正文用思源黑体，英文和数字用 Bebas Neue 与 JetBrains Mono，诗篇引文用霞鹜文楷轻便版。都是 SIL OFL 1.1 许可，全文见<a href="../credits/">制作与致谢</a>。</p>' },
      { q: '游戏素材可以转载吗？', a: '<p>除开源字体外，项目中的美术素材为<strong>Gemini Hydrogen生成</strong>，可以在不告知作者的情况下转载。项目的音频<strong>来自X-COM2、Rimworld、命令与征服、Genshin Impact等多个游戏且在非盈利的情况下未获授权</strong>，为避免版权纠纷，<strong>不建议转载</strong>。</p>' },
      { q: '网站会收集数据吗？', a: '<p>不会。站点没有分析脚本、没有 Cookie、没有外部请求；开场动画只在当前浏览器会话保存一个已播放标记。</p>' },
    ],
  },
];

export const credits = {
  lead: '《寂静的春天 / The Silent Spring》由一个人完成设计、程序、美术统筹、文本与测试。感谢在我开发过程中提供帮助的：Google Gemini、Deepseek、Codebuddy，不包括Claude和Anthropic。',
  blocks: [
    {
      title: '工作室', en: 'STUDIO',
      html: '<p>Lunar-Flare Studios（单人工作室）。</p>',
    },
    {
      title: '引擎与工具', en: 'ENGINE AND TOOLS',
      html: '<ul><li>Godot 4.7.2 .NET（MIT 许可）</li><li>GDScript 与 JSON 数据</li><li>项目文档中记录的地图生成器、资源工具与测试门禁脚本</li></ul>',
    },
    {
      title: '字体许可', en: 'FONTS',
      html: '<ul><li>Source Han Sans CN Regular 与 Bold：SIL OFL 1.1，许可全文见 <a href="../fonts/licenses/SourceHanSans-OFL.txt">SourceHanSans-OFL.txt</a></li><li>Source Han Serif CN SemiBold 与 Bold：SIL OFL 1.1，许可全文见 <a href="../fonts/licenses/SourceHanSerif-OFL.txt">SourceHanSerif-OFL.txt</a></li><li>Bebas Neue：SIL OFL 1.1，许可全文见 <a href="../fonts/licenses/BebasNeue-OFL.txt">BebasNeue-OFL.txt</a></li><li>JetBrains Mono Regular、Medium 与 Bold：SIL OFL 1.1，许可全文见 <a href="../fonts/licenses/JetBrainsMono-OFL.txt">JetBrainsMono-OFL.txt</a></li><li>LXGW WenKai Lite：SIL OFL 1.1，许可全文见 <a href="../fonts/licenses/LXGWWenKaiLite-OFL.txt">LXGWWenKaiLite-OFL.txt</a></li></ul>',
    },
    {
      title: '游戏素材', en: 'GAME ASSETS',
      html: '<p>站内展示的剧情插画、界面背景与头像为 Gemini Hydrogen 生成的游戏美术素材，可以在不告知作者的情况下转载，只做了尺寸与 WebP 格式优化，来源登记在站点的 asset_manifest.json 中。项目的音频来自 X-COM2、Rimworld、命令与征服、Genshin Impact 等多个游戏，在非盈利的情况下未获授权，为避免版权纠纷，不建议转载。</p>',
    },
    {
      title: '站点技术', en: 'SITE',
      html: '<p>静态站点，由零依赖的 Node 脚本生成，托管在 GitHub Pages。没有分析脚本、没有 Cookie、没有外部字体或脚本请求。开场动画只在当前浏览器会话写入一个会话标记。</p>',
    },
    {
      title: '联系', en: 'CONTACT',
      html: '<p>GitHub 仓库与 Issues：<a href="https://github.com/Toasteroid/Genshin_chess" rel="noopener" target="_blank">github.com/Toasteroid/Genshin_chess</a></p>',
    },
  ],
};

export const notFound = {
  title: 'ERR 404 // PATH NOT FOUND',
  body: '至冬的雪原很冷，荒无人烟。野兽与妖精会在此处出没，但你不会。',
};
