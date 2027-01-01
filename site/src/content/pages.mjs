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
  tagline: '一个人做的战棋游戏，五个章节都能从头打到尾。故事和台词就长在棋盘上，存档随时可以停。',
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
  lead: '《寂静的春天 / The Silent Spring》是 2D 平面网格战棋。战斗节奏学 X-COM，棋盘上的信息密度学 RimWorld；行动栈规则、叙事、存档和界面都是自己写的。',
  blocks: [
    {
      id: 'what',
      no: '01',
      title: '这是什么游戏',
      en: 'WHAT IT IS',
      html: [
        '<p>你带一支小队在方格棋盘上移动、找掩体、开火。行动点决定这个回合能做什么，行动轴决定谁先动。监视、借机攻击和受击反击会在别人的回合里插进来。</p>',
        '<p>故事也在棋盘上。选关对话、战斗中的台词气泡、镜头锁定和演出都跑在战斗场景里；剧本是关卡数据的一部分，台词由触发器推动。</p>',
        '<p>存档随时能停，回来还是同一手。自动存档、ESC 菜单存读，加上主页继续游戏页的 50 个槽位。</p>',
      ].join(''),
    },
    {
      id: 'world',
      no: '02',
      title: '世界与故事',
      en: 'WORLD AND STORY',
      html: [
        '<p>一切的起点始于亥珀玻瑞亚，古老的“黄金城”。如今在至冬的边陲小镇中，黄金的造物们已然忘记了古老之城的覆灭，无忧无虑地生活着。然而，一切的和平却是灾灭的肇始。</p>',
        '<p>主线沿沃雅妮莎线推进：妖精村、贝特佳勒湖战役、第一次军事演习的上、下两篇，以及复仇者们。薇斯纳线与奥黛塔线已经预留路线框架，关卡内容待后续。</p>',
        '<p>想按顺序阅读每个章节，请前往<a href="chapters/">章节索引</a>。第五章相关页面会把剧透内容默认折叠。</p>',
      ].join(''),
    },
    {
      id: 'glance',
      no: '03',
      title: '玩法一瞥',
      en: 'GAMEPLAY AT A GLANCE',
      html: [
        '<p>六件事决定了这盘棋的样貌：</p>',
        '<ul class="feature-list">',
        '<li><strong>AP 与行动轴</strong>　每个单位在自己的回合有行动点。主武器射击消耗全部 AP 并结束回合，副武器与换弹只花 1 AP。移动有代价，扣减之前先校验。</li>',
        '<li><strong>命中链</strong>　命中，闪避，减伤率，护甲，护盾，最后到 HP。逐层放行，界面不重算，AI 的预判和真实开火共用同一套结算器。</li>',
        '<li><strong>格子掩体与探身</strong>　全身掩体挡住视线，半身掩体可以通行；没有视线的时候可以探身射击。</li>',
        '<li><strong>状态效果</strong>　Hediff 用数据描述，支持固定值、百分比、叠层乘算、持续伤害与蹲伏解除。</li>',
        '<li><strong>反应与监视</strong>　监视、借机攻击、受击反击登记在统一的反应源上，同一种反应只保留一份。</li>',
        '<li><strong>数据驱动关卡</strong>　单位、技能、武器、状态、地图、剧本全部是 JSON。新内容默认只加数据，机制才加公用模块。</li>',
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
        '<li>喜欢 X-COM 那套掩体和行动点，同时也想看故事、记角色的玩家。</li>',
        '<li>乐意算命中率和护盾收益，会认真读规则说明的人。</li>',
        '<li>自己也在做项目，想看看别人怎么搭工程的人。</li>',
        '</ul>',
        '<p>如果你也一个人做项目，<a href="../studio/stack/">技术与架构</a>里写得更细。</p>',
      ].join(''),
    },
  ],
};

export const gameplay = {
  sections: [
    {
      id: 'turn', no: '01', title: '回合与行动经济', en: 'TURNS AND ACTION ECONOMY',
      html: [
        '<p>战斗按大回合推进。每个大回合开始时重新确定行动轴，单位在自己的回合里拥有行动点（AP）。</p>',
        '<ul>',
        '<li><strong>主武器射击</strong>消耗全部 AP，并结束这个单位的回合。</li>',
        '<li><strong>副武器、换弹等轻动作</strong>只消耗 1 AP，不结束回合。</li>',
        '<li><strong>移动</strong>按路径消耗 AP。任何动作在扣 AP 之前都要先通过可执行校验，不允许先扣后验。</li>',
        '<li><strong>行动栈</strong>在回合之间保留插入点。监视、借机攻击与受击反击会在这些插入点入栈，插进当前正在进行的行动里。</li>',
        '</ul>',
        '<p>回合顺序每轮只排序一次，平局使用确定性的次级属性，不引入随机平局。</p>',
      ].join(''),
    },
    {
      id: 'fire', no: '02', title: '一次射击的完整链条', en: 'ONE SHOT, ONE TRUTH',
      html: [
        '<p>一次开火依次经过这些环节：</p>',
        '<p class="chain-line">命中 → 闪避 → 减伤率 → 护甲 → 护盾 → HP</p>',
        '<p>界面上看到的命中率、伤害预览与掩体提示，全部来自同一个结算器的预览输出，界面自己不算公式。敌人 AI 的预判与真实开火也共用这套结算器。唯一开火链是：</p>',
        '<pre class="code-block"><code>BattleAction\n  → CombatFireService\n    → CombatTarget\n      → AttackResolver</code></pre>',
        '<p>单位、靶标与可破坏物都先转成同一种战斗目标。靶标必中是目标档案里的数据策略，仍然共享射程、视线与弹药规则，不是第二条命中链。</p>',
        '<p>护盾有单独的削减与破盾反馈，护甲完全吸收伤害时会显示 BLOCK，不会和 MISS 混淆。</p>',
      ].join(''),
    },
    {
      id: 'board', no: '03', title: '棋盘、掩体与探身', en: 'BOARD, COVER AND PEEK',
      html: [
        '<p>棋盘状态的事实来源是逻辑网格，不是节点层级。寻路严格使用 AStarGrid2D，修改障碍或地形之后会先刷新寻路结果。</p>',
        '<ul>',
        '<li><strong>全身掩体</strong>挡住视线。</li>',
        '<li><strong>半身掩体</strong>可以允许单位通行，同时提供掩体。</li>',
        '<li><strong>探身射击</strong>在没有视线时允许单位探出掩体完成射击。</li>',
        '</ul>',
        '<p>地图从 90×60 的湖岸到 150×50 的三合一冬宫，大小差异全部由地图数据声明。</p>',
      ].join(''),
    },
    {
      id: 'reactions', no: '04', title: '行动栈与回合外反应', en: 'INTERRUPTS AND REACTIONS',
      html: [
        '<p>监视、借机攻击与受击反击都是独立的反应模块，不属于某一个技能的特例。</p>',
        '<ul>',
        '<li><strong>监视</strong>在敌人进入射程并移动时触发，开火成功后才发出触发事件，被拒绝的行动不会让子弹先飞出去。</li>',
        '<li><strong>借机攻击</strong>是被动反应，敌人离开相邻格时触发近战攻击。</li>',
        '<li><strong>受击反击</strong>在受伤后，若伤害来源位于近战范围内，立刻还击一次。</li>',
        '</ul>',
        '<p>同一单位与同一反应定义只对应一个反应模块，重复开启等于替换，避免同一个插入点被执行两次。</p>',
      ].join(''),
    },
    {
      id: 'hediffs', no: '05', title: '状态效果 Hediff', en: 'HEDIFF',
      html: [
        '<p>状态效果使用一套简化的 Hediff 数据：定义在 data/hediffs 下，由单位状态持有并统一修改。</p>',
        '<ul>',
        '<li>支持固定值、百分比与叠层乘算的属性修正。</li>',
        '<li>支持每回合持续伤害，例如燃烧。</li>',
        '<li>支持被蹲伏解除，以及按家族覆写。</li>',
        '<li>所有状态的写入都经过单位状态自己的入口，不直接改字段。</li>',
        '</ul>',
        '<p>开局 Hediff 与波次单位也可以带着初始状态入场，数据写在关卡或波次的单位条目里。</p>',
      ].join(''),
    },
    {
      id: 'skills', no: '06', title: '角色与技能', en: 'UNITS AND SKILLS',
      html: [
        '<p>每个技能都是 data/skills 下的独立文件，记录 AP、冷却、段数、目标与参数。角色、敌人和 NPC 共用同一套单位运行时，只是数据与 AI 档案不同。</p>',
        '<p>常见机制包括：心控、飞行与穿人、强制位移与失衡、延迟区域轰炸、召唤、反击、固定行动循环，以及 BOSS 专属 UI 样式。这些机制注册为公用模块，技能文件只放参数。</p>',
        '<p>可操作角色与敌人的技能列表可以在<a href="../characters/">角色与敌人</a>查看。</p>',
      ].join(''),
    },
    {
      id: 'clear', no: '07', title: '关卡结束条件', en: 'LEVEL CLEAR RULES',
      html: [
        '<p>胜负不由场景临时判断，而是关卡 JSON 的 clear 段统一声明：</p>',
        '<ul>',
        '<li><strong>annihilation</strong>　歼灭目标。</li>',
        '<li><strong>rescue</strong>　营救目标，按获救人数给出三档评价。</li>',
        '<li><strong>defense</strong>　防御。</li>',
        '<li><strong>survival</strong>　生存。</li>',
        '</ul>',
        '<p>剧本里的 gate 决定何时允许判定结束，避免剧情还在进行时就提前结算。营救关不会因为巡逻兵被全灭而误判胜利。</p>',
      ].join(''),
    },
    {
      id: 'save', no: '08', title: '存档与暂停', en: 'SAVES AND PAUSE',
      html: [
        '<ul>',
        '<li><strong>自动存档</strong>在战斗中定期写入，服务层做节流。</li>',
        '<li><strong>ESC 菜单</strong>可以保存与读取存档，也可以暂停。</li>',
        '<li><strong>继续游戏页</strong>提供 50 个槽位，支持搜索、排序、改名与删除。</li>',
        '<li><strong>战斗内保存选择</strong>提供 10 个槽位。</li>',
        '<li><strong>读档</strong>回到同一手：血量、AP、站位、大回合、行动轴、波次、尸体与倒地倒计时全部还原。</li>',
        '</ul>',
        '<p>存档系统经历过 20 局随机进度存档与读档对拍验证，逐项一致。测试进程与正式存档使用相互隔离的目录。</p>',
      ].join(''),
    },
    {
      id: 'controls', no: '09', title: '操作方式', en: 'CONTROLS',
      html: [
        '<ul>',
        '<li>鼠标点击单位或格子进行移动、攻击与技能确认。</li>',
        '<li>底部技能栏选择通用动作与角色技能，右侧信息栏查看状态与命中推导。</li>',
        '<li>ESC 打开暂停与存档菜单。</li>',
        '<li>点击输入以事件坐标为准，不读取系统鼠标位置，保证玩家点击与自动化测试走同一条输入真相。</li>',
        '</ul>',
      ].join(''),
    },
    {
      id: 'data', no: '10', title: '数据驱动与可复现', en: 'DATA DRIVEN AND REPRODUCIBLE',
      html: [
        '<p>单位、技能、武器、状态、AI、地图与剧本都是 JSON。章节内容有明确的归属：每个内容文件必须声明所属章节或 shared，跨章引用会在静态审计里报错。</p>',
        '<p>每个章节有内容指纹与战斗摘要基线，改动共享层会让相关章节的指纹同步变化。全量并行门禁、真实点击验收与 20 局存档对拍共同守住五章内容。</p>',
        '<p>详细数字见<a href="../../studio/stack/">技术与架构</a>。</p>',
      ].join(''),
    },
  ],
};

export const chapterExtras = {
  'fairy-village': {
    tagline: '从妖精村出发，学会走位、射击与看清战场。',
    tags: ['教学', '歼灭', '第一章'],
    highlights: [
      '出村、三段教学、三波敌人，再加上心控演出，基础流程在这一章走完。',
      '可操作角色为阿廖沙与沃雅妮莎，两人各有自己的技能组。',
      '教学章按剧本生成与回收专属靶子，讲解移动、副武器与主武器。',
      '6 段剧本加尾声，3 波敌人，歼灭型结束条件由剧本 gate 放行。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '教学二 移动与射击演示', meta: 'PLACEHOLDER / FAIRY VILLAGE 01' },
      { id: 'chapter-shot-2', caption: '三波敌人与心控演出', meta: 'PLACEHOLDER / FAIRY VILLAGE 02' },
    ],
  },
  'betegale-lake': {
    tagline: '雪原上躺着八十个人。能带几个走到撤离区，看你的。',
    tags: ['营救', '第二章'],
    highlights: [
      '80 名倒地幸存者分散在雪原上，6 名巡逻兵绕湖巡逻。',
      '抱起幸存者只花 0 AP，需要正交相邻；走进撤离区才算获救。',
      '营救 3 人通关，6 人优秀，9 人完美，结算页给出对应评价。',
      '地图由固定种子生成，可逐字节复现。9 段剧本从开场演到战后。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '雪原、湖泊与撤离区', meta: 'PLACEHOLDER / BETEGALE LAKE 01' },
      { id: 'chapter-shot-2', caption: '抱起幸存者走向撤离区', meta: 'PLACEHOLDER / BETEGALE LAKE 02' },
    ],
  },
  'training-camp-i': {
    tagline: '五个人的第一次合练，从训练假人开始。',
    tags: ['高难度', '特训', '第三章'],
    highlights: [
      '5 人出战：马克西姆、阿廖沙、安妮西娅、帕拉萨提与薇斯纳。',
      '训练假人、靶子按章生成与回收，特训期间只允许操作被特训者。',
      '战前选人配装，并可从敌情简报查看本关敌人规模与位阶威胁。',
      '8 段剧本，3 波敌人，难度为 hard。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '特训场与训练假人', meta: 'PLACEHOLDER / TRAINING CAMP I 01' },
      { id: 'chapter-shot-2', caption: '敌情简报与出击准备', meta: 'PLACEHOLDER / TRAINING CAMP I 02' },
    ],
  },
  'training-camp-ii': {
    tagline: 'A5 特勤队接过 A2 预备队的枪。',
    tags: ['高难度', '特训', '第四章'],
    highlights: [
      '5 人锁定出战：耶利米亚、西蒙、维萨戈、叶甫格尼雅与薇斯纳。',
      '9 个角色技能覆盖掷网、翔闪、专注、沧桑、腾挪、劫越与来去无踪等。',
      '训练假人按章生成与回收，部分假人会用统一开火链还击。',
      '8 段剧本，3 波敌人，难度 hard。打完还有一段结尾 MV。',
    ],
    screenshots: [
      { id: 'chapter-shot-1', caption: '特训课：掷网与假人', meta: 'PLACEHOLDER / TRAINING CAMP II 01' },
      { id: 'chapter-shot-2', caption: '战后的结尾 MV', meta: 'PLACEHOLDER / TRAINING CAMP II 02' },
    ],
  },
  'avengers': {
    tagline: 'A2 预备队与 A5 特勤队，在中央广场汇合。',
    tags: ['第五章', 'BOSS', '史诗难度'],
    highlights: [
      '150×50 的三合一冬宫地图，非战场区域用不可通行格填充。',
      '8 名可操作角色，9 个第五章新单位与 19 个第五章技能。',
      'BOSS 薇斯纳 Alter 使用 4 回合固定行动循环，并拥有专属 BOSS 血条与数字 UI。',
      '6 波敌人，7 段剧本，难度为 epic。',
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
    'Lunar-Flare Studios 只有我一个人。《寂静的春天 / The Silent Spring》的设计、程序、美术统筹、文本和测试，都是我在做。',
    '一个人做项目，缺的往往不是点子，是拦住自己别把东西改坏的办法。所以这个项目很多时间花在管线上：数据和表现分开，开火只留一个入口，章节之间互相隔离，提交前跑全量测试、真实点击验收和存档对拍。这些东西不好看，但第五章做完之后我还敢回头改第一章的代码，靠的就是它们。',
    '过程写在开发日志里，测试数字直接摆在页面上，都可以自己核对。',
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
    id: 'site', no: '08', title: '本站是怎么做的', en: 'ABOUT THIS SITE',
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
      { q: '什么时候发布？收费吗？', a: '<p>发行时间与定价待公布。开发进展会更新在开发日志与仓库中。</p>' },
      { q: '如何从源码运行？', a: '<p>需要 Godot 4.7.2 .NET。克隆仓库后用 Godot 打开 game/ 目录，按 F5 运行即可。完整步骤见<a href="../download/">获取</a>。</p>' },
    ],
  },
  {
    id: 'play', title: '玩法与操作',
    items: [
      { q: '操作方式是什么？', a: '<p>鼠标驱动：点击单位或格子移动、攻击与确认技能；底部技能栏选择动作；右侧信息栏查看状态与命中推导；ESC 打开暂停菜单。</p>' },
      { q: '有存档吗？', a: '<p>有。战斗中自动存档，ESC 菜单可以手动保存与读取，主页的继续游戏页有 50 个槽位，战斗内保存有 10 个槽位。读档回到同一手。</p>' },
      { q: '失败了怎么办？', a: '<p>战败后可以选择重试当前章节，系统会恢复本章开始时的状态。</p>' },
      { q: '难度是怎么区分的？', a: '<p>关卡用 difficulty 字段声明难度。第三、第四章为高难度，第五章为史诗难度，前两章为普通难度；高难度关卡在选人页会给出提示与敌情简报。</p>' },
    ],
  },
  {
    id: 'content', title: '内容进度',
    items: [
      { q: '现在有几章可以玩？', a: '<p>五个章节都可以从开场玩到结局：妖精村、贝特佳勒湖战役、第一次军事演习的上、下两篇，以及复仇者们。</p>' },
      { q: '后续还会有什么内容？', a: '<p>战役图已经预留薇斯纳线与奥黛塔线两条路线框架，关卡内容尚未开始或尚未公开，具体计划待公布。</p>' },
      { q: '在哪里看更新？', a: '<p>站点的<a href="../devlog/">开发日志</a>与 GitHub 仓库的文档会持续更新。</p>' },
    ],
  },
  {
    id: 'tech', title: '技术与反馈',
    items: [
      { q: '游戏是用什么做的？', a: '<p>Godot 4.7.2 .NET 与 GDScript。规则与内容由 JSON 数据驱动，测试与门禁使用 Godot headless 与 Node 脚本。更多细节见<a href="../studio/stack/">技术与架构</a>。</p>' },
      { q: '源码在哪里？', a: '<p>GitHub 仓库：<a href="https://github.com/Toasteroid/Genshin_chess" rel="noopener" target="_blank">github.com/Toasteroid/Genshin_chess</a>。</p>' },
      { q: '怎么反馈问题？', a: '<p>可以通过 GitHub Issues 提交问题或建议。</p>' },
    ],
  },
  {
    id: 'license', title: '许可与素材',
    items: [
      { q: '使用了哪些开源字体？', a: '<p>中文标题用思源宋体，正文用思源黑体，英文和数字用 Bebas Neue 与 JetBrains Mono，诗篇引文用霞鹜文楷轻便版。都是 SIL OFL 1.1 许可，全文见<a href="../credits/">制作与致谢</a>。</p>' },
      { q: '游戏素材可以转载吗？', a: '<p>除开源字体外，项目中的美术、音频等素材暂未附开源许可证。如需引用请先联系作者。</p>' },
      { q: '网站会收集数据吗？', a: '<p>不会。站点没有分析脚本、没有 Cookie、没有外部请求；开场动画只在当前浏览器会话保存一个已播放标记。</p>' },
    ],
  },
];

export const credits = {
  lead: '《寂静的春天 / The Silent Spring》由一个人完成设计、程序、美术统筹、文本与测试。',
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
      html: '<p>站内展示的官方剧情插画、界面背景与头像来自游戏项目自有素材，只做了尺寸与 WebP 格式优化，来源登记在站点的 asset_manifest.json 中。游戏素材除开源字体外暂未附开源许可证，如需引用请先联系作者。</p>',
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
  body: '这个地址没有对应的页面。它可能是被移动了，也可能从未存在。',
};
