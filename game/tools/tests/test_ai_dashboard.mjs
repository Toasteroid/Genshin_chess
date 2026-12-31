// game/tools/tests/test_ai_dashboard.mjs
// 「敌人AI」看板后端与页面静态守卫：解释生成、每场存储/保留/校验、HTTP/SSE 集成、三 tab 与文案规范。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { fileURLToPath } from 'node:url';
import { buildNaturalExplanation, buildProgramExplanation, buildEntryExplanation } from '../ai_dashboard_explain.mjs';
import { createAiDashboardStore } from '../ai_dashboard_store.mjs';
import { startDashboardServer } from '../test_scheduler_server.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const toolsDir = path.resolve(here, '..');
const gameDir = path.resolve(toolsDir, '..');
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const dot = String.fromCharCode(183);
const pipe = String.fromCharCode(124);
let checks = 0;
let failures = 0;
function check(label, ok) {
  checks += 1;
  if (ok) console.log('  OK   ' + label);
  else { failures += 1; console.log('  FAIL ' + label); }
}
function noForbidden(text) {
  return !String(text || '').includes(dot) && !String(text || '').includes(pipe);
}
function request(url, options = {}) {
  return new Promise((resolve, reject) => {
    const method = options.method || 'GET';
    const data = options.body === undefined ? null : Buffer.from(options.body, 'utf8');
    const req = http.request(url, {
      method,
      timeout: options.timeout || 4000,
      headers: data ? { 'Content-Type': 'application/json', 'Content-Length': data.length } : {},
    }, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => {
        const text = Buffer.concat(chunks).toString('utf8');
        let json = null;
        try { json = text ? JSON.parse(text) : null; } catch { json = null; }
        resolve({ status: res.statusCode, text, json, headers: res.headers });
      });
    });
    req.on('timeout', () => { req.destroy(new Error('timeout')); });
    req.on('error', reject);
    if (data) req.write(data);
    req.end();
  });
}
function openSse(url, onEvent) {
  const events = [];
  const req = http.get(url, (res) => {
    res.setEncoding('utf8');
    let buffer = '';
    res.on('data', (chunk) => {
      buffer += chunk;
      let idx;
      while ((idx = buffer.indexOf('\n\n')) >= 0) {
        const block = buffer.slice(0, idx);
        buffer = buffer.slice(idx + 2);
        let event = 'message';
        const dataLines = [];
        for (const line of block.split('\n')) {
          if (line.startsWith('event:')) event = line.slice(6).trim();
          else if (line.startsWith('data:')) dataLines.push(line.slice(5).trim());
        }
        if (dataLines.length === 0) continue;
        let payload = null;
        try { payload = JSON.parse(dataLines.join('\n')); } catch { continue; }
        const item = { event, payload };
        events.push(item);
        onEvent(item);
      }
    });
  });
  req.on('error', () => {});
  return { events, close() { try { req.destroy(); } catch { /* ignore */ } } };
}

function makeBoard(width = 6, height = 4) {
  const rows = [];
  for (let y = 0; y < height; y += 1) {
    let row = '';
    for (let x = 0; x < width; x += 1) row += (x === 4 && y === 1) ? '2' : (x === 2 && y === 2 ? '1' : '0');
    rows.push(row);
  }
  return {
    width, height, rows,
    doors: [{ cell: [1, 1], open: false }],
    props: [[3, 3]],
  };
}
function makeUnits() {
  return [
    { id: 1, config: 'fatui_commissar', name: '愚人众政委', side: 'ENEMY', cell: [2, 1], hp: 30, max_hp: 30, status: 'active', scripted_idle: false },
    { id: 10, config: 'vodyanitsa', name: '水女', side: 'PLAYER', cell: [4, 2], hp: 50, max_hp: 50, status: 'active', scripted_idle: false },
  ];
}
function makeDecision(overrides = {}) {
  return Object.assign({
    kind: 2, kind_name: 'ATTACK', action_text: '开火攻击', reason_code: 'tactical_fire',
    reason_text: '当前站位可以开火且综合收益最高', reason: 'tactical_fire',
    target_unit_id: 10, dest_cell: [2, 1], path: [], skill_id: '', skill_label: '',
    skill_target_ids: [], direction: [1, 0], score: 41.2,
    role_id: 'artillery', role_display: '炮兵', directive_id: 'FOCUS', directive_display: '集火',
    score_items: [
      { key: 'fire', label: '开火奖励', value: 25, value_text: '+25.0' },
      { key: 'dpr', label: '伤害期望', value: 12, value_text: '+12.0' },
      { key: 'target_focus', label: '集火目标', value: 4.2, value_text: '+4.2' },
    ],
    commitment_kept: { target: true, position: false, plan: true },
    planned_action: { kind: 'ATTACK', target_unit_id: 10 },
    weights: { hp_damage: 1.0, fire_bonus: 25.0, focus_bonus: 6.0, low_hp: 1.2 },
    directive_mul: { focus: 1.4, hold: 0.9 },
    plan: { directive_id: 'FOCUS', role_id: 'artillery', focus_target_id: 10, protect_target_ids: [], flank_target_id: -1, primitives: {} },
    tactical: { tags: ['artillery'], role_fit: { artillery: 1.0 } },
    candidates: [
      { provider: 'attack', kind: 2, kind_name: 'ATTACK', action_text: '开火攻击', target_unit_id: 10, dest_cell: [2, 1], path_len: 0, skill_id: '', skill_label: '', score: 41.2, reason: '', selected: true, score_items: [{ key: 'fire', label: '开火奖励', value: 25, value_text: '+25.0' }], formula_terms: { fire: 25, dpr: 12, target_focus: 4.2 } },
      { provider: 'move', kind: 4, kind_name: 'MOVE', action_text: '移动到 (4, 2)', target_unit_id: -1, dest_cell: [4, 2], path_len: 2, skill_id: '', skill_label: '', score: 37.7, reason: '', selected: false, score_items: [], formula_terms: { travel: -2, guard: 4 } },
    ],
    gap: 3.5, source: 'planner', fixed_cycle: {},
  }, overrides);
}
function makeActionEvent(seq = 1, overrides = {}) {
  return Object.assign({
    type: 'action', battleId: 'battle-unit-1', seq, round: 3,
    actor: { id: 1, config: 'fatui_commissar', name: '愚人众政委', side: 'ENEMY', cell: [2, 1] },
    action: { kind: 'ATTACK', action_class: 'attack_action', label: '开火攻击', skill_id: '', skill_label: '', target_unit_ids: [10], target_cells: [[4, 2]], dest_cell: [2, 1], path: [[2, 1]], centers: [], radius: 0, direction: [1, 0] },
    overlay: { actor_cell: [2, 1], path: [[2, 1]], dest_cell: [2, 1], target_unit_ids: [10], target_cells: [[4, 2]], centers: [], radius: 0, direction: [1, 0], skill_id: '', kind: 'ATTACK', action_text: '开火攻击' },
    units: makeUnits(), doors: [[1, 1, 0]], at: 1700000001000,
  }, overrides);
}

function testExplain() {
  console.log('=== explain generators ===');
  const ai = makeDecision();
  const entry = {
    id: 'a1', round: 3, actor: { id: 1, name: '愚人众政委', side: 'ENEMY', config: 'fatui_commissar' },
    action: { kind: 'ATTACK', label: '开火攻击' },
    overlay: { actor_cell: [2, 1], path: [[2, 1]], dest_cell: [2, 1], target_cells: [[4, 2]], target_unit_ids: [10] },
    ai, submitted: true, explanation: null,
  };
  entry.explanation = buildEntryExplanation(entry);
  const natural = entry.explanation.natural;
  const program = entry.explanation.program;
  check('自然语言含回合/角色/指令/动作/评分/原因', natural.includes('第 3 回合') && natural.includes('炮兵') && natural.includes('集火') && natural.includes('开火攻击') && natural.includes('41.20') && natural.includes('当前站位可以开火'));
  check('自然语言含下一候选与分差/承诺', natural.includes('下一候选') && natural.includes('37.70') && natural.includes('3.50') && natural.includes('承诺保持') && natural.includes('目标 是'));
  check('程序语言含权重/指令倍率/计划/候选/选中公式', program.includes('weights = ') && program.includes('"hp_damage":1') && program.includes('"fire_bonus":25') && program.includes('directive_mul = ') && program.includes('"focus":1.4') && program.includes('plan = ') && program.includes('candidates = [') && program.includes('"score":41.2') && program.includes('selected = candidates[0]') && program.includes('gap = +3.50'));
  check('解释文本不含点号与竖线', noForbidden(natural) && noForbidden(program));
  check('解释不含 undefined/null 占位', !natural.includes('undefined') && !program.includes('undefined') && !natural.includes('null'));
  const fixed = {
    id: 'a2', round: 5, actor: { id: 2, name: '气象术士', side: 'ENEMY' },
    action: { kind: 'SKILL_AREA', label: '火力支援' },
    overlay: {}, ai: makeDecision({
      kind_name: 'SKILL_AREA', action_text: '施放技能：火力支援', score: 12, role_id: 'artillery', role_display: '炮兵',
      directive_id: 'HOLD', directive_display: '固守', candidates: [], gap: 0, source: 'fixed_cycle', fixed_cycle: { action_cycle: ['meteorology_fire_support'], cursor: 0 },
    }), submitted: true,
  };
  fixed.explanation = buildEntryExplanation(fixed);
  check('固定循环自然语言提到固定行动循环，程序语言列出固定循环且无自由候选', fixed.explanation.natural.includes('固定行动循环') && fixed.explanation.program.includes('candidates = []') && fixed.explanation.program.includes('fixed_cycle = ') && fixed.explanation.program.includes('meteorology_fire_support'));
  const player = {
    id: 'a3', round: 2, actor: { id: 10, name: '水女', side: 'PLAYER' }, action: { kind: 'MOVE', label: '移动' },
    overlay: { actor_cell: [4, 2], path: [[4, 2], [5, 2]], dest_cell: [5, 2] }, ai: null, submitted: true,
  };
  player.explanation = buildEntryExplanation(player);
  check('玩家行动解释标明无 AI 评分且含路径/落点', player.explanation.natural.includes('玩家操作') && player.explanation.natural.includes('没有 AI') && player.explanation.natural.includes('(5,2)') && player.explanation.program.includes('没有权重'));
  const sparse = buildEntryExplanation({ id: 'x', round: 0, actor: {}, action: {}, overlay: {}, ai: null });
  check('缺字段条目解释不崩溃不含 undefined', !sparse.natural.includes('undefined') && !sparse.program.includes('undefined'));
}

function testStore() {
  console.log('=== store (per-battle JSON & validation) ===');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_ai_store_'));
  try {
    const store = createAiDashboardStore({ dataDir: tmp, maxBattles: 2, maxEvents: 3 });
    const start = store.ingest({
      type: 'battle_start', battleId: 'battle-unit-1', title: '测试关', levelId: 'test_level', at: 1000,
      board: makeBoard(), units: makeUnits(), doors: [[1, 1, 0]],
    });
    check('battle_start 创建当前场次并落盘', start.ok && start.type === 'battle_start' && start.created && start.persisted && store.getState().liveBattleId === 'battle-unit-1');
    const file = path.join(tmp, 'ai_battles', 'battle-unit-1.json');
    check('每场独立 JSON 文件已写入且含静态棋盘/无重复 board 字段', fs.existsSync(file) && (() => {
      const raw = JSON.parse(fs.readFileSync(file, 'utf8'));
      return raw.board.width === 6 && raw.events.length === 0 && !JSON.stringify(raw.events).includes('"board"');
    })());
    const action = store.ingest(makeActionEvent(1));
    check('action 事件追加条目并生成玩家/敌方通用解释', action.ok && action.entry.id === 'a1' && action.entry.ai === null && action.entry.explanation && action.entry.explanation.natural.includes('开火攻击'));
    const decision = makeDecision();
    const merged = store.ingest({ type: 'ai_decision', battleId: 'battle-unit-1', round: 3, actor: { id: 1, name: '愚人众政委', side: 'ENEMY' }, decision, submitted: true, action_seq: 1, at: 1700000002000 });
    check('ai_decision 按 action_seq 合并到同一步并生成双解释', merged.ok && merged.updated && merged.entry.id === 'a1' && merged.entry.ai && merged.entry.explanation.natural.includes('为什么这样走') && merged.entry.explanation.program.includes('weights = '));
    check('合并后时间线仍只有 1 步，不重复快照', (() => {
      const state = store.getState();
      return state.currentBattle.events.length === 1 && state.currentBattle.events[0].units.length === 2 && state.currentBattle.events[0].doors.length === 1;
    })());
    const replay = store.ingest({ type: 'ai_decision', battleId: 'battle-unit-1', round: 3, actor: { id: 1, name: '愚人众政委', side: 'ENEMY' }, decision, submitted: true, action_seq: 1, at: 1700000002000 });
    check('重复 ai_decision 幂等不追加', replay.ok && store.getState().currentBattle.events.length === 1);
    const standalone = store.ingest({
      type: 'ai_decision', battleId: 'battle-unit-1', round: 4, actor: { id: 1, name: '愚人众政委', side: 'ENEMY' },
      decision: makeDecision({ kind_name: 'END_TURN', action_text: '结束回合', score: 0, candidates: [], gap: 0, source: 'planner' }),
      submitted: false, action_seq: -1, overlay: { actor_cell: [2, 1], path: [[2, 1]] }, units: makeUnits(), doors: [[1, 1, 0]], at: 1700000003000,
    });
    check('无 action_seq 的 AI 决策成为独立步骤（带快照与解释）', standalone.ok && standalone.entry.id === 'd0' && standalone.entry.standalone && standalone.entry.units.length === 2 && standalone.entry.explanation.natural.includes('结束回合'));
    const playerMove = store.ingest(makeActionEvent(2, {
      actor: { id: 10, config: 'vodyanitsa', name: '水女', side: 'PLAYER', cell: [4, 2] },
      action: { kind: 'MOVE', action_class: 'move_action', label: '移动', target_unit_ids: [], path: [[4, 2], [5, 2]], dest_cell: [5, 2] },
      overlay: { actor_cell: [4, 2], path: [[4, 2], [5, 2]], dest_cell: [5, 2], target_unit_ids: [], target_cells: [] },
    }));
    check('玩家行动记录为普通步骤并生成无 AI 解释', playerMove.ok && playerMove.entry.id === 'a2' && playerMove.entry.ai === null && playerMove.entry.explanation.natural.includes('玩家操作'));
    // 校验失败路径
    check('非法 battleId 被拒绝（含路径穿越）', !store.ingest({ type: 'battle_start', battleId: '../evil', board: makeBoard() }).ok && store.ingest({ type: 'action', battleId: '../evil' }).code === 'invalid_battle_id');
    check('未知事件类型被拒绝', store.ingest({ type: 'bogus', battleId: 'battle-unit-1' }).code === 'invalid_type');
    check('未开始场次的 action 被拒绝', store.ingest(makeActionEvent(1, { battleId: 'missing-battle' })).code === 'battle_not_found');
    check('非法棋盘（行长度错误）被拒绝', store.ingest({ type: 'battle_start', battleId: 'bad-board', board: { width: 3, height: 2, rows: ['000', '99'] } }).code === 'invalid_board');
    check('action_seq 找不到对应步骤被拒绝', store.ingest({ type: 'ai_decision', battleId: 'battle-unit-1', round: 9, actor: { id: 1, name: 'x', side: 'ENEMY' }, decision: makeDecision(), action_seq: 999 }).code === 'action_not_found');
    check('事件上限 event_limit 被拒绝且不破坏已有数据', (() => {
      store.ingest(makeActionEvent(3));
      const fourth = store.ingest(makeActionEvent(4));
      return fourth.code === 'event_limit' && store.getState().currentBattle.events.length === 3;
    })());
    const ended = store.ingest({ type: 'battle_end', battleId: 'battle-unit-1', at: 1700000009000, result: '胜利' });
    check('battle_end 记录结束/结果并清空实时标记', ended.ok && ended.battle.endedAt === 1700000009000 && ended.battle.result === '胜利' && store.getState().liveBattleId === null);
    // 保留最近 N 场（maxBattles=2）
    for (const [id, startedAt] of [['battle-old', 500], ['battle-new', 5000]]) {
      store.ingest({ type: 'battle_start', battleId: id, title: id, at: startedAt, board: makeBoard(), units: makeUnits(), doors: [] });
      store.ingest(makeActionEvent(1, { battleId: id }));
    }
    const list = store.listBattles();
    check('保留最近 maxBattles 场并清理最旧文件', list.length === 2 && list[0].battleId === 'battle-new' && !fs.existsSync(path.join(tmp, 'ai_battles', 'battle-old.json')) && fs.existsSync(path.join(tmp, 'ai_battles', 'battle-new.json')));
    check('历史列表与详情读取可用', store.getBattle('battle-new') !== null && store.getBattle('nope') === null && store.getState().currentBattleId === 'battle-new');
    // 重启加载
    const reloaded = createAiDashboardStore({ dataDir: tmp, maxBattles: 5 });
    const st = reloaded.getState();
    check('重启后从每场 JSON 加载历史并重建解释', st.battles.length >= 2 && st.currentBattle && st.currentBattle.battleId === 'battle-new' && st.currentBattle.events[0].explanation.natural.includes('开火攻击') && reloaded.loadErrors === 0);
    // 损坏文件跳过并记录
    fs.writeFileSync(path.join(tmp, 'ai_battles', 'broken.json'), '{not json', 'utf8');
    const reloaded2 = createAiDashboardStore({ dataDir: tmp, maxBattles: 5 });
    check('损坏历史文件跳过并记录 loadErrors', reloaded2.loadErrors >= 1 && reloaded2.listBattles().length >= 2);
  } finally {
    try { fs.rmSync(tmp, { recursive: true, force: true }); } catch { /* ignore */ }
  }
}

function testFrontendStatic() {
  console.log('=== frontend static guards ===');
  const html = fs.readFileSync(path.join(toolsDir, 'test_dashboard.html'), 'utf8');
  const js = fs.readFileSync(path.join(toolsDir, 'ai_dashboard.js'), 'utf8');
  const css = fs.readFileSync(path.join(toolsDir, 'ai_dashboard.css'), 'utf8');
  const dashJs = fs.readFileSync(path.join(toolsDir, 'test_dashboard.js'), 'utf8');
  check('HTML 有三个视图 tab 与敌人AI分页主体', html.includes('viewTabTest') && html.includes('viewTabAssets') && html.includes('viewTabAi') && html.includes('id="aiView"') && html.includes('data-view="ai"'));
  check('敌人AI分页包含时间线/自然解释/程序解释/示意棋盘/候选/原始JSON', ['aiTimeline', 'aiNatural', 'aiProgram', 'aiBoardCanvas', 'aiCandidates', 'aiRawJson', 'aiBattleSelect', 'aiRoundFilter', 'aiSideFilter', 'aiFollowCheck', 'aiBackLiveBtn', 'aiFullMapCheck'].every((id) => html.includes('id="' + id + '"')));
  check('HTML 引入 ai-dashboard.css/js', html.includes('/assets/ai-dashboard.css') && html.includes('/assets/ai-dashboard.js'));
  check('AI JS 使用真实 API 与 SSE 事件并渲染只读棋盘', js.includes('/api/ai/state') && js.includes('/api/ai/battles/') && js.includes('/api/ai/stream') && js.includes("addEventListener('ai_event'") && js.includes('function renderBoard()') && js.includes('getContext') && js.includes('selectUnitLatest'));
  check('AI JS 支持历史回看/跟随最新/筛选/回到实时', js.includes('fetchHistoryBattle') && js.includes('backToLive') && js.includes('followLatest') && js.includes('roundFilter') && js.includes('sideFilter'));
  check('AI 前端源码/样式/HTML 不含点号，HTML 不含竖线', !js.includes(dot) && !css.includes(dot) && !html.includes(dot) && !html.includes(pipe) && js.includes('String.fromCharCode(183)'));
  check('主看板 view switch 支持 ai 视图且保留自动切回测试', dashJs.includes("view === 'ai'") && dashJs.includes("$('aiView')") && dashJs.includes("body.classList.toggle('view-ai'") && dashJs.includes("applyView('test')"));
}

async function testServerIntegration() {
  console.log('=== HTTP/SSE integration ===');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gmat_ai_srv_'));
  const stateRef = { state: { status: 'idle', runId: 'server-ai-test', alerts: [] } };
  let server = null;
  let sse = null;
  try {
    server = await startDashboardServer({
      projectDir: gameDir, toolsDir, port: 0, config: {}, stateRef, dataDir: tmp,
      onHistoryList: async () => [], onHistoryRun: async () => null, onLogs: async () => null,
    });
    const base = server.url.replace(/\/$/, '');
    const health = await request(base + '/api/ai/health');
    check('GET /api/ai/health 返回服务信息', health.status === 200 && health.json && health.json.ok === true && health.json.service === 'ai-dashboard');
    const jsAsset = await request(base + '/assets/ai-dashboard.js');
    const cssAsset = await request(base + '/assets/ai-dashboard.css');
    check('AI 静态资源通过 /assets 提供', jsAsset.status === 200 && jsAsset.text.includes('AiDashboard') && cssAsset.status === 200 && cssAsset.text.includes('.ai-view'));
    sse = openSse(base + '/api/ai/stream', () => {});
    await sleep(150);
    const start = await request(base + '/api/ai/event', {
      method: 'POST',
      body: JSON.stringify({ type: 'battle_start', battleId: 'battle-http-1', title: 'HTTP 关', levelId: 'level_http', at: 1000, board: makeBoard(), units: makeUnits(), doors: [[1, 1, 0]] }),
    });
    check('POST battle_start 成功并持久化', start.status === 200 && start.json && start.json.ok === true && start.json.persisted === true);
    const action = await request(base + '/api/ai/event', { method: 'POST', body: JSON.stringify(makeActionEvent(1, { battleId: 'battle-http-1' })) });
    check('POST action 成功', action.status === 200 && action.json && action.json.entryId === 'a1');
    const ai = await request(base + '/api/ai/event', {
      method: 'POST',
      body: JSON.stringify({ type: 'ai_decision', battleId: 'battle-http-1', round: 3, actor: { id: 1, name: '愚人众政委', side: 'ENEMY' }, decision: makeDecision(), submitted: true, action_seq: 1, at: 1700000002000 }),
    });
    check('POST ai_decision 合并成功', ai.status === 200 && ai.json && ai.json.entryId === 'a1' && ai.json.updated === true);
    const stateResp = await request(base + '/api/ai/state');
    check('GET /api/ai/state 返回当前场次（合并后的 1 步含双解释）', stateResp.status === 200 && stateResp.json && stateResp.json.currentBattleId === 'battle-http-1' && stateResp.json.currentBattle.events.length === 1 && stateResp.json.currentBattle.events[0].ai && stateResp.json.currentBattle.events[0].explanation && stateResp.json.currentBattle.events[0].explanation.program.includes('weights'));
    const battlesResp = await request(base + '/api/ai/battles');
    check('GET /api/ai/battles 返回场次列表', battlesResp.status === 200 && battlesResp.json && battlesResp.json.battles.length === 1 && battlesResp.json.battles[0].battleId === 'battle-http-1');
    const detail = await request(base + '/api/ai/battles/battle-http-1');
    check('GET /api/ai/battles/:id 返回完整场次', detail.status === 200 && detail.json && detail.json.battle.battleId === 'battle-http-1' && detail.json.battle.board.rows.length === 4);
    let hadInitialSnapshot = false;
    let eventEv = null;
    let updatedEv = null;
    for (let i = 0; i < 30; i += 1) {
      await sleep(100);
      for (const ev of sse.events) {
        if (ev.event === 'ai_snapshot' && ev.payload) hadInitialSnapshot = true;
        if (ev.event === 'ai_event' && ev.payload && ev.payload.entry && ev.payload.entry.id === 'a1') {
          if (ev.payload.entry.ai) updatedEv = ev.payload; else eventEv = ev.payload;
        }
      }
      if (hadInitialSnapshot && eventEv && updatedEv) break;
    }
    check('SSE 连接时先收到 ai_snapshot 初始快照', hadInitialSnapshot === true);
    check('SSE 实时推送 action 与合并后的 ai_decision 更新', Boolean(eventEv) && Boolean(updatedEv) && updatedEv.entry.ai && updatedEv.entry.explanation);
    // new SSE client gets current snapshot state
    const sse2 = openSse(base + '/api/ai/stream', () => {});
    await sleep(150);
    check('后连接的 SSE 客户端直接收到当前完整快照', sse2.events.some((ev) => ev.event === 'ai_snapshot' && ev.payload.currentBattleId === 'battle-http-1'));
    sse2.close();
    // battle_end
    const end = await request(base + '/api/ai/event', { method: 'POST', body: JSON.stringify({ type: 'battle_end', battleId: 'battle-http-1', at: 1700000009000, result: '胜利' }) });
    check('POST battle_end 成功', end.status === 200 && end.json && end.json.ok === true);
    // errors
    const badJson = await request(base + '/api/ai/event', { method: 'POST', body: '{oops' });
    check('非法 JSON 返回 400 JSON error', badJson.status === 400 && badJson.json && badJson.json.code === 'invalid_json');
    const badEvent = await request(base + '/api/ai/event', { method: 'POST', body: JSON.stringify({ type: 'action', battleId: 'missing', seq: 1 }) });
    check('未开始场次返回 409 JSON error', badEvent.status === 409 && badEvent.json && badEvent.json.code === 'battle_not_found');
    const getEvent = await request(base + '/api/ai/event');
    check('GET /api/ai/event 返回 405', getEvent.status === 405);
    const missingHistory = await request(base + '/api/ai/battles/not-there');
    check('不存在的历史场次返回 404', missingHistory.status === 404);
    const badId = await request(base + '/api/ai/battles/bad%2Fid');
    check('非法历史场次 id 返回 400', badId.status === 400);
    const testState = await request(base + '/api/state');
    const history = await request(base + '/api/history');
    check('AI 遥测不写入测试调度 state/history', testState.status === 200 && testState.json && testState.json.status === 'idle' && history.status === 200 && Array.isArray(history.json.runs) && history.json.runs.length === 0);
  } finally {
    if (sse) sse.close();
    if (server) { try { await server.close(); } catch { /* ignore */ } }
    try { fs.rmSync(tmp, { recursive: true, force: true }); } catch { /* ignore */ }
  }
}

async function main() {
  console.log('=== AI dashboard self-tests ===');
  testExplain();
  testStore();
  testFrontendStatic();
  await testServerIntegration();
  console.log('');
  console.log('检查 ' + checks + ' 项，失败 ' + failures + ' 项');
  process.exitCode = failures > 0 ? 1 : 0;
}
main().catch((error) => { console.error(error); process.exitCode = 1; });
