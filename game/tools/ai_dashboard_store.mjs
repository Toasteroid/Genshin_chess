// game/tools/ai_dashboard_store.mjs
// 「敌人AI」看板后端存储：每场战斗独立 JSON 文件（<dataDir>/ai_battles/<battleId>.json）；
// 初始静态棋盘只存一次，每步只存精简 units/doors/overlay/解释。内存态供 SSE 实时推送与 HTTP 查询。
import fs from 'node:fs';
import path from 'node:path';
import { buildEntryExplanation, sanitizeText } from './ai_dashboard_explain.mjs';

const BATTLE_ID_RE = /^[A-Za-z0-9._-]{1,120}$/;

function isObj(value) {
  return Boolean(value) && typeof value === 'object' && !Array.isArray(value);
}

function toInt(value, fallback = 0) {
  const n = Number(value);
  return Number.isFinite(n) ? Math.trunc(n) : fallback;
}

function cloneJson(value) {
  try {
    return JSON.parse(JSON.stringify(value));
  } catch {
    return null;
  }
}

function validateBoard(board) {
  if (!isObj(board)) return { error: 'board is required' };
  const width = toInt(board.width, 0);
  const height = toInt(board.height, 0);
  if (width < 1 || width > 512 || height < 1 || height > 512) return { error: 'invalid board size' };
  if (!Array.isArray(board.rows) || board.rows.length !== height) return { error: 'board rows length mismatch' };
  const rows = [];
  for (const row of board.rows) {
    if (typeof row !== 'string' || row.length !== width) return { error: 'invalid board row length' };
    if (!/^[0-4]+$/.test(row)) return { error: 'invalid board cell code' };
    rows.push(row);
  }
  const doors = [];
  if (Array.isArray(board.doors)) {
    for (const d of board.doors) {
      if (isObj(d) && Array.isArray(d.cell) && d.cell.length === 2) {
        doors.push({ cell: [toInt(d.cell[0]), toInt(d.cell[1])], open: Boolean(d.open) });
      } else if (Array.isArray(d) && d.length >= 3) {
        doors.push({ cell: [toInt(d[0]), toInt(d[1])], open: Boolean(d[2]) });
      }
    }
  }
  const props = [];
  if (Array.isArray(board.props)) {
    for (const p of board.props) {
      if (Array.isArray(p) && p.length >= 2) props.push([toInt(p[0]), toInt(p[1])]);
    }
  }
  return { board: { width, height, rows, doors, props } };
}

function normalizeActor(value) {
  if (!isObj(value)) return null;
  const id = toInt(value.id, -1);
  if (id < 0) return null;
  return {
    id,
    config: String(value.config || ''),
    name: sanitizeText(value.name || ('u' + id)),
    side: value.side === 'ENEMY' ? 'ENEMY' : (value.side === 'PLAYER' ? 'PLAYER' : String(value.side || '')),
    cell: Array.isArray(value.cell) && value.cell.length >= 2 ? [toInt(value.cell[0]), toInt(value.cell[1])] : null,
  };
}

function normalizeUnits(value) {
  if (!Array.isArray(value)) return [];
  const out = [];
  for (const u of value) {
    if (!isObj(u)) continue;
    const id = toInt(u.id, -1);
    if (id < 0) continue;
    const cell = Array.isArray(u.cell) && u.cell.length >= 2 ? [toInt(u.cell[0]), toInt(u.cell[1])] : null;
    out.push({
      id,
      config: String(u.config || ''),
      name: sanitizeText(u.name || ('u' + id)),
      side: u.side === 'ENEMY' ? 'ENEMY' : (u.side === 'PLAYER' ? 'PLAYER' : String(u.side || '')),
      cell,
      hp: toInt(u.hp, 0),
      max_hp: toInt(u.max_hp, 0),
      status: String(u.status || 'active'),
      scripted_idle: Boolean(u.scripted_idle),
    });
  }
  return out;
}

function normalizeDoors(value) {
  if (!Array.isArray(value)) return [];
  const out = [];
  for (const d of value) {
    if (Array.isArray(d) && d.length >= 3) out.push([toInt(d[0]), toInt(d[1]), d[2] ? 1 : 0]);
    else if (isObj(d) && Array.isArray(d.cell) && d.cell.length === 2) out.push([toInt(d.cell[0]), toInt(d.cell[1]), d.open ? 1 : 0]);
  }
  return out;
}

function normalizeOverlay(value) {
  if (!isObj(value)) {
    return { actor_cell: null, path: [], dest_cell: null, target_unit_ids: [], target_cells: [], centers: [], radius: 0, direction: null, skill_id: '', kind: '', action_text: '' };
  }
  const cells = (arr) => (Array.isArray(arr) ? arr.filter((c) => Array.isArray(c) && c.length >= 2).map((c) => [toInt(c[0]), toInt(c[1])]) : []);
  return {
    actor_cell: Array.isArray(value.actor_cell) && value.actor_cell.length >= 2 ? [toInt(value.actor_cell[0]), toInt(value.actor_cell[1])] : null,
    path: cells(value.path),
    dest_cell: Array.isArray(value.dest_cell) && value.dest_cell.length >= 2 ? [toInt(value.dest_cell[0]), toInt(value.dest_cell[1])] : null,
    target_unit_ids: Array.isArray(value.target_unit_ids) ? value.target_unit_ids.map((id) => toInt(id, -1)).filter((id) => id >= 0) : [],
    target_cells: cells(value.target_cells),
    centers: cells(value.centers),
    radius: Math.max(0, toInt(value.radius, 0)),
    direction: Array.isArray(value.direction) && value.direction.length >= 2 ? [toInt(value.direction[0]), toInt(value.direction[1])] : null,
    skill_id: String(value.skill_id || ''),
    kind: String(value.kind || ''),
    action_text: sanitizeText(value.action_text || ''),
  };
}

function normalizeAction(value) {
  if (!isObj(value)) return null;
  const out = cloneJson(value);
  if (!isObj(out)) return null;
  if (out.label !== undefined) out.label = sanitizeText(out.label);
  if (out.skill_label !== undefined) out.skill_label = sanitizeText(out.skill_label);
  return out;
}

function normalizeDecision(value) {
  if (!isObj(value)) return null;
  const out = cloneJson(value);
  if (!isObj(out)) return null;
  for (const key of ['action_text', 'reason_text', 'reason', 'role_display', 'directive_display', 'skill_label']) {
    if (out[key] !== undefined) out[key] = sanitizeText(out[key]);
  }
  return out;
}

function actionFromDecision(decision) {
  return {
    kind: String(decision.kind_name || decision.kind || 'DECISION'),
    action_class: 'ai_decision',
    label: sanitizeText(decision.action_text || decision.kind_name || '决策'),
    skill_id: String(decision.skill_id || ''),
    skill_label: sanitizeText(decision.skill_label || ''),
    target_unit_ids: Array.isArray(decision.skill_target_ids) ? decision.skill_target_ids.slice() : [],
    dest_cell: Array.isArray(decision.dest_cell) ? decision.dest_cell.slice() : null,
  };
}

export function createAiDashboardStore(options = {}) {
  const dataDir = options.dataDir ? String(options.dataDir) : '';
  const aiBattlesDir = dataDir ? path.join(dataDir, 'ai_battles') : '';
  const maxBattles = Math.max(1, toInt(options.maxBattles, 20));
  const maxEvents = Math.max(1, toInt(options.maxEvents, 2000));
  const battles = new Map();
  let currentBattleId = null;
  let liveBattleId = null;
  let loadErrors = 0;

  function battleSummary(b) {
    const lastRound = b.events.length > 0 ? toInt(b.events[b.events.length - 1].round, 0) : 0;
    return {
      battleId: b.battleId,
      title: b.title,
      levelId: b.levelId,
      startedAt: b.startedAt,
      endedAt: b.endedAt || null,
      result: b.result || '',
      eventCount: b.events.length,
      lastRound,
      width: b.board.width,
      height: b.board.height,
      live: b.battleId === liveBattleId,
    };
  }

  function serializeBattle(b) {
    return {
      schema_version: 1,
      battleId: b.battleId,
      title: b.title,
      levelId: b.levelId,
      startedAt: b.startedAt,
      endedAt: b.endedAt || null,
      result: b.result || '',
      board: b.board,
      units: b.units || [],
      doors: b.doors || [],
      events: b.events,
      nextDecisionSeq: b.nextDecisionSeq || 0,
    };
  }

  function persistBattle(b) {
    if (!aiBattlesDir) return false;
    try {
      fs.mkdirSync(aiBattlesDir, { recursive: true });
      const file = path.join(aiBattlesDir, b.battleId + '.json');
      const tmp = file + '.tmp';
      fs.writeFileSync(tmp, JSON.stringify(serializeBattle(b)), 'utf8');
      fs.renameSync(tmp, file);
      return true;
    } catch (error) {
      console.warn('[ai-dashboard] persist failed for ' + b.battleId + ': ' + String(error && error.message ? error.message : error));
      return false;
    }
  }

  function pruneBattles() {
    if (battles.size <= maxBattles) return;
    const ordered = Array.from(battles.values()).sort((a, b) => (a.startedAt || 0) - (b.startedAt || 0));
    while (ordered.length > maxBattles) {
      const victim = ordered.shift();
      if (!victim || victim.battleId === currentBattleId) {
        if (victim) ordered.push(victim);
        if (ordered.every((b) => b.battleId === currentBattleId)) break;
        continue;
      }
      battles.delete(victim.battleId);
      if (aiBattlesDir) {
        try { fs.unlinkSync(path.join(aiBattlesDir, victim.battleId + '.json')); } catch { /* ignore */ }
      }
    }
  }

  function loadExisting() {
    if (!aiBattlesDir || !fs.existsSync(aiBattlesDir)) return;
    let files = [];
    try {
      files = fs.readdirSync(aiBattlesDir).filter((name) => name.endsWith('.json')).sort();
    } catch {
      files = [];
    }
    for (const file of files) {
      try {
        const raw = JSON.parse(fs.readFileSync(path.join(aiBattlesDir, file), 'utf8'));
        if (!isObj(raw) || !BATTLE_ID_RE.test(String(raw.battleId || ''))) { loadErrors += 1; continue; }
        const boardResult = validateBoard(raw.board);
        if (!boardResult.board) { loadErrors += 1; continue; }
        const battle = {
          battleId: String(raw.battleId),
          title: String(raw.title || raw.battleId),
          levelId: String(raw.levelId || ''),
          startedAt: toInt(raw.startedAt, Date.now()),
          endedAt: raw.endedAt ? toInt(raw.endedAt, 0) : null,
          result: String(raw.result || ''),
          board: boardResult.board,
          units: normalizeUnits(raw.units),
          doors: normalizeDoors(raw.doors),
          events: [],
          nextDecisionSeq: toInt(raw.nextDecisionSeq, 0),
        };
        const seen = new Set();
        for (const rawEntry of (Array.isArray(raw.events) ? raw.events : [])) {
          if (!isObj(rawEntry)) continue;
          const entry = {
            id: String(rawEntry.id || ''),
            kind: String(rawEntry.kind || 'action'),
            seq: rawEntry.seq === undefined ? null : toInt(rawEntry.seq, 0),
            round: toInt(rawEntry.round, 0),
            at: toInt(rawEntry.at, 0),
            actor: normalizeActor(rawEntry.actor) || { id: -1, config: '', name: '单位', side: '', cell: null },
            action: normalizeAction(rawEntry.action) || { kind: 'UNKNOWN', label: '行动' },
            overlay: normalizeOverlay(rawEntry.overlay),
            units: normalizeUnits(rawEntry.units),
            doors: normalizeDoors(rawEntry.doors),
            ai: rawEntry.ai ? normalizeDecision(rawEntry.ai) : null,
            submitted: rawEntry.submitted !== false,
            standalone: Boolean(rawEntry.standalone),
            aiActionSeq: rawEntry.aiActionSeq === undefined ? null : rawEntry.aiActionSeq,
            explanation: null,
          };
          if (!entry.id || seen.has(entry.id)) continue;
          seen.add(entry.id);
          entry.explanation = buildEntryExplanation(entry);
          battle.events.push(entry);
        }
        battles.set(battle.battleId, battle);
      } catch {
        loadErrors += 1;
      }
    }
    const ordered = Array.from(battles.values()).sort((a, b) => (b.startedAt || 0) - (a.startedAt || 0));
    if (ordered.length > 0) currentBattleId = ordered[0].battleId;
    pruneBattles();
  }

  function listBattles() {
    return Array.from(battles.values())
      .sort((a, b) => (b.startedAt || 0) - (a.startedAt || 0))
      .map(battleSummary);
  }

  function getBattle(id) {
    const b = battles.get(String(id || ''));
    return b ? serializeBattle(b) : null;
  }

  function getState() {
    const current = currentBattleId ? battles.get(currentBattleId) : null;
    return {
      ok: true,
      currentBattleId,
      liveBattleId,
      battles: listBattles(),
      currentBattle: current ? serializeBattle(current) : null,
    };
  }

  function fail(code, error) {
    return { ok: false, code, error };
  }

  function ingest(rawEvent) {
    if (!isObj(rawEvent)) return fail('invalid_payload', 'event must be a JSON object');
    const type = String(rawEvent.type || '');
    const battleId = String(rawEvent.battleId || '');
    if (!BATTLE_ID_RE.test(battleId)) return fail('invalid_battle_id', 'invalid or missing battleId');
    if (!['battle_start', 'action', 'ai_decision', 'battle_end'].includes(type)) return fail('invalid_type', 'unknown event type');
    if (type === 'battle_start') {
      const boardResult = validateBoard(rawEvent.board);
      if (!boardResult.board) return fail('invalid_board', boardResult.error);
      const battle = {
        battleId,
        title: sanitizeText(rawEvent.title || battleId),
        levelId: String(rawEvent.levelId || ''),
        startedAt: toInt(rawEvent.at, Date.now()),
        endedAt: null,
        result: '',
        board: boardResult.board,
        units: normalizeUnits(rawEvent.units),
        doors: normalizeDoors(rawEvent.doors),
        events: [],
        nextDecisionSeq: 0,
      };
      battles.set(battleId, battle);
      currentBattleId = battleId;
      liveBattleId = battleId;
      pruneBattles();
      const persisted = persistBattle(battle);
      return { ok: true, type, battleId, created: true, persisted, battle: serializeBattle(battle) };
    }
    const battle = battles.get(battleId);
    if (!battle) return fail('battle_not_found', 'battle_start must be received before events for ' + battleId);
    if (type === 'battle_end') {
      battle.endedAt = toInt(rawEvent.at, Date.now());
      battle.result = sanitizeText(rawEvent.result || '');
      if (liveBattleId === battleId) liveBattleId = null;
      const persisted = persistBattle(battle);
      return { ok: true, type, battleId, persisted, battle: serializeBattle(battle) };
    }
    if (type === 'action') {
      const actor = normalizeActor(rawEvent.actor);
      const action = normalizeAction(rawEvent.action);
      if (!actor) return fail('invalid_actor', 'action event requires actor.id');
      if (!action) return fail('invalid_action', 'action event requires action object');
      const seq = toInt(rawEvent.seq, -1);
      if (seq < 0) return fail('invalid_seq', 'action event requires non-negative seq');
      const id = 'a' + seq;
      const existing = battle.events.find((e) => e.id === id);
      if (!existing && battle.events.length >= maxEvents) return fail('event_limit', 'battle event limit reached');
      const entry = existing || {
        id,
        kind: 'action',
        seq,
        round: toInt(rawEvent.round, 0),
        at: toInt(rawEvent.at, Date.now()),
        actor,
        action,
        overlay: normalizeOverlay(rawEvent.overlay),
        units: [],
        doors: [],
        ai: null,
        submitted: true,
        standalone: false,
        aiActionSeq: null,
        explanation: null,
      };
      entry.actor = actor;
      entry.action = action;
      entry.round = toInt(rawEvent.round, entry.round || 0);
      entry.at = toInt(rawEvent.at, entry.at || Date.now());
      entry.overlay = normalizeOverlay(rawEvent.overlay);
      entry.units = normalizeUnits(rawEvent.units);
      entry.doors = normalizeDoors(rawEvent.doors);
      if (!existing) battle.events.push(entry);
      if (entry.units.length > 0) battle.units = entry.units;
      if (entry.doors.length > 0 || rawEvent.doors !== undefined) battle.doors = entry.doors;
      entry.explanation = buildEntryExplanation(entry);
      const persisted = persistBattle(battle);
      return { ok: true, type, battleId, updated: Boolean(existing), persisted, entry };
    }
    // ai_decision
    const decision = normalizeDecision(rawEvent.decision);
    const actor = normalizeActor(rawEvent.actor);
    if (!decision) return fail('invalid_decision', 'ai_decision requires decision object');
    if (!actor) return fail('invalid_actor', 'ai_decision requires actor.id');
    const actionSeq = rawEvent.action_seq === undefined || rawEvent.action_seq === null ? -1 : toInt(rawEvent.action_seq, -1);
    const submitted = rawEvent.submitted !== false;
    if (actionSeq >= 0) {
      const target = battle.events.find((e) => e.id === 'a' + actionSeq);
      if (!target) return fail('action_not_found', 'action_seq ' + actionSeq + ' not found');
      target.ai = decision;
      target.submitted = submitted;
      target.aiActionSeq = actionSeq;
      target.explanation = buildEntryExplanation(target);
      const persisted = persistBattle(battle);
      return { ok: true, type, battleId, updated: true, persisted, entry: target };
    }
    if (battle.events.length >= maxEvents) return fail('event_limit', 'battle event limit reached');
    const id = 'd' + (battle.nextDecisionSeq || 0);
    battle.nextDecisionSeq = (battle.nextDecisionSeq || 0) + 1;
    const entry = {
      id,
      kind: 'decision',
      seq: null,
      round: toInt(rawEvent.round, 0),
      at: toInt(rawEvent.at, Date.now()),
      actor,
      action: actionFromDecision(decision),
      overlay: normalizeOverlay(rawEvent.overlay),
      units: normalizeUnits(rawEvent.units),
      doors: normalizeDoors(rawEvent.doors),
      ai: decision,
      submitted,
      standalone: true,
      aiActionSeq: null,
      explanation: null,
    };
    entry.explanation = buildEntryExplanation(entry);
    battle.events.push(entry);
    if (entry.units.length > 0) battle.units = entry.units;
    if (entry.doors.length > 0 || rawEvent.doors !== undefined) battle.doors = entry.doors;
    const persisted = persistBattle(battle);
    return { ok: true, type, battleId, updated: false, persisted, entry };
  }

  loadExisting();

  return {
    aiBattlesDir,
    maxBattles,
    maxEvents,
    loadErrors,
    ingest,
    getState,
    listBattles,
    getBattle,
    battleSummary,
  };
}
