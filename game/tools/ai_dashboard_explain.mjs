// game/tools/ai_dashboard_explain.mjs
// 看板「敌人AI」解释生成：把 Godot 下发的只读决策遥测转成自然语言解释与程序语言伪代码/公式。
// 纯函数、无 IO；所有输出文本把点号与竖线替换为中文逗号（前端文案规范）。

export function sanitizeText(value) {
  return String(value === undefined || value === null ? '' : value)
    .split('\u00b7').join('，')
    .split('|').join('，');
}

function num(value, digits = 2) {
  const n = Number(value);
  return Number.isFinite(n) ? n.toFixed(digits) : '0.00';
}

function signed(value, digits = 1) {
  const n = Number(value);
  if (!Number.isFinite(n)) return '0.0';
  return (n >= 0 ? '+' : '') + n.toFixed(digits);
}

function yesNo(value) {
  return value ? '是' : '否';
}

function sideLabel(side) {
  if (side === 'ENEMY') return '敌方';
  if (side === 'PLAYER') return '玩家';
  return '未知阵营';
}

function actorText(actor) {
  const a = actor || {};
  return sideLabel(a.side) + ' ' + String(a.name || '单位') + '（u' + (a.id === undefined || a.id === null ? '?' : a.id) + '）';
}

function cellText(cell) {
  if (!Array.isArray(cell) || cell.length < 2) return '';
  return '(' + cell[0] + ',' + cell[1] + ')';
}

function describeOverlay(overlay) {
  const ov = overlay || {};
  const parts = [];
  const pathCells = Array.isArray(ov.path) ? ov.path : [];
  if (pathCells.length > 1) {
    parts.push('沿路径 ' + pathCells.map(cellText).join(' 到 ') + ' 移动');
  }
  if (Array.isArray(ov.dest_cell) && ov.dest_cell.length >= 2) {
    parts.push('落点 ' + cellText(ov.dest_cell));
  }
  const targets = Array.isArray(ov.target_unit_ids) ? ov.target_unit_ids : [];
  if (targets.length > 0) parts.push('目标单位 ' + targets.map((id) => 'u' + id).join('，'));
  const centers = Array.isArray(ov.centers) ? ov.centers : [];
  if (centers.length > 0) {
    parts.push('范围中心 ' + centers.map(cellText).join('，') + (ov.radius ? '，半径 ' + ov.radius : ''));
  }
  return sanitizeText(parts.join('，'));
}

function sourceText(source) {
  switch (String(source || '')) {
    case 'planner': return 'AiActionPlanner 自由候选评分';
    case 'fixed_cycle': return 'BOSS 固定行动循环';
    case 'authority_era_move': return '威权时代额外回合移动';
    case 'combo': return '强制连击';
    case 'planner_error': return '规划器异常结束回合';
    case 'inactive': return '单位无法行动';
    case 'heal': return '治疗硬边界';
    default: return source ? String(source) : '无 AI 决策';
  }
}

function scoreItemsText(items) {
  if (!Array.isArray(items) || items.length === 0) return '';
  return items.slice(0, 8).map((item) => {
    const label = String(item.label || item.key || '评分项');
    const valueText = item.value_text !== undefined ? String(item.value_text) : signed(item.value);
    return label + ' ' + valueText;
  }).join('，');
}

export function buildNaturalExplanation(entry) {
  if (!entry || typeof entry !== 'object') return '';
  const ai = entry.ai && typeof entry.ai === 'object' ? entry.ai : null;
  const round = entry.round === undefined || entry.round === null ? 0 : entry.round;
  const actor = entry.actor || {};
  const action = entry.action || {};
  const lines = [];
  if (!ai) {
    const label = action.label || action.kind || '行动';
    lines.push('第 ' + round + ' 回合，' + actorText(actor) + '执行了' + label + '。');
    const ovText = describeOverlay(entry.overlay);
    if (ovText) lines.push('行动摘要：' + ovText + '。');
    if (actor.side === 'PLAYER') {
      lines.push('这是玩家操作，没有 AI 决策评分；看板只记录动作事实与棋盘快照。');
    } else {
      lines.push('该敌方行动没有附带 AI 计划器解释，可能来自反应、固定循环或剧本。');
    }
    return sanitizeText(lines.join('\n'));
  }
  const directive = ai.directive_display ? ai.directive_display + '（' + (ai.directive_id || '?') + '）' : (ai.directive_id || '默认');
  const role = ai.role_display ? ai.role_display + '（' + (ai.role_id || '?') + '）' : (ai.role_id || '默认');
  const label = ai.action_text || action.label || ai.kind_name || '行动';
  lines.push('第 ' + round + ' 回合，' + actorText(actor) + '在' + directive + '指令下，以' + role + '角色做出决策。');
  lines.push('选中动作：' + label + '，综合评分 ' + num(ai.score) + '。');
  const reason = ai.reason_text || ai.reason || '';
  if (reason) lines.push('为什么这样走：' + reason + '。');
  const itemsText = scoreItemsText(ai.score_items);
  if (itemsText) lines.push('评分构成：' + itemsText + '。');
  const candidates = Array.isArray(ai.candidates) ? ai.candidates : [];
  if (candidates.length > 1) {
    const next = candidates[1] || {};
    const gap = ai.gap !== undefined ? ai.gap : (Number(candidates[0].score || 0) - Number(next.score || 0));
    lines.push('候选对比：下一候选是「' + (next.action_text || next.kind_name || '候选') + '」评分 ' + num(next.score) + '，落后 ' + num(gap) + ' 分。');
  } else if (candidates.length === 1) {
    lines.push('候选对比：没有其它可行候选，评分 ' + num(candidates[0].score) + '。');
  } else {
    lines.push('候选对比：本次没有自由候选评分（来源：' + sourceText(ai.source) + '）。');
  }
  if (ai.commitment_kept && typeof ai.commitment_kept === 'object') {
    const ck = ai.commitment_kept;
    lines.push('承诺保持：目标 ' + yesNo(ck.target) + '，站位 ' + yesNo(ck.position) + '，计划 ' + yesNo(ck.plan) + '。');
  }
  const fixed = ai.fixed_cycle && typeof ai.fixed_cycle === 'object' ? ai.fixed_cycle : null;
  if (fixed && Array.isArray(fixed.action_cycle) && fixed.action_cycle.length > 0) {
    lines.push('固定行动循环：当前游标 ' + (fixed.cursor === undefined ? 0 : fixed.cursor) + '，序列 ' + fixed.action_cycle.map((s) => '「' + s + '」').join(' 到 ') + '。');
  } else if (ai.source && ai.source !== 'planner') {
    lines.push('决策来源：' + sourceText(ai.source) + '。');
  }
  if (entry.submitted === false && ai.kind_name === 'END_TURN') {
    lines.push('这一步没有提交实际行动：该单位选择结束回合。');
  } else if (entry.submitted === false) {
    lines.push('这一步决策未成功提交为实际行动。');
  }
  return sanitizeText(lines.join('\n'));
}

function safeJson(value) {
  if (value === undefined) return 'null';
  try {
    const text = JSON.stringify(value);
    return text === undefined ? 'null' : text;
  } catch {
    return 'null';
  }
}

export function buildProgramExplanation(entry) {
  if (!entry || typeof entry !== 'object') return '';
  const ai = entry.ai && typeof entry.ai === 'object' ? entry.ai : null;
  const actor = entry.actor || {};
  const action = entry.action || {};
  const round = entry.round === undefined || entry.round === null ? 0 : entry.round;
  const lines = [];
  lines.push('// 第 ' + round + ' 回合，' + (actor.side === 'ENEMY' ? '敌方' : actor.side === 'PLAYER' ? '玩家' : '其他') + '单位 ' + String(actor.name || '单位') + ' (u' + (actor.id === undefined || actor.id === null ? '?' : actor.id) + ')');
  lines.push('actor = ' + safeJson({ id: actor.id, config: actor.config, name: actor.name, side: actor.side }));
  lines.push('action = ' + safeJson({
    kind: action.kind || (ai && ai.kind_name) || '',
    label: action.label || (ai && ai.action_text) || '',
    skill_id: action.skill_id || (ai && ai.skill_id) || '',
    skill_label: action.skill_label || (ai && ai.skill_label) || '',
    target_unit_ids: action.target_unit_ids || (ai && ai.target_unit_ids) || [],
    dest_cell: action.dest_cell || (ai && ai.dest_cell) || null,
  }));
  lines.push('overlay = ' + safeJson({
    actor_cell: (entry.overlay || {}).actor_cell || null,
    path: (entry.overlay || {}).path || [],
    dest_cell: (entry.overlay || {}).dest_cell || null,
    target_cells: (entry.overlay || {}).target_cells || [],
    centers: (entry.overlay || {}).centers || [],
    radius: (entry.overlay || {}).radius || 0,
  }));
  if (!ai) {
    lines.push('// 玩家或非 AI 行动：没有权重、候选评分与承诺数据；仅记录动作事实与棋盘快照。');
    if (entry.explanation && !entry.explanation.program) lines.push('// 解释生成中');
    return sanitizeText(lines.join('\n'));
  }
  lines.push('// 决策来源：' + sourceText(ai.source));
  lines.push('role = ' + safeJson(ai.role_id || '') + ' // ' + sanitizeText(ai.role_display || ''));
  lines.push('directive = ' + safeJson(ai.directive_id || '') + ' // ' + sanitizeText(ai.directive_display || ''));
  lines.push('directive_mul = ' + safeJson(ai.directive_mul || {}));
  lines.push('plan = ' + safeJson(ai.plan || {}));
  lines.push('weights = ' + safeJson(ai.weights || {}));
  lines.push('score_items = ' + safeJson(ai.score_items || []));
  const candidates = Array.isArray(ai.candidates) ? ai.candidates : [];
  if (candidates.length > 0) {
    lines.push('candidates = [');
    for (let i = 0; i < candidates.length; i += 1) {
      const c = candidates[i] || {};
      lines.push('  ' + safeJson({
        provider: c.provider,
        kind: c.kind_name || c.kind,
        action: c.action_text,
        target_unit_id: c.target_unit_id,
        dest_cell: c.dest_cell,
        skill_id: c.skill_id,
        score: c.score,
        selected: Boolean(c.selected),
        formula_terms: c.formula_terms || {},
      }) + ',');
    }
    lines.push(']');
    const gap = ai.gap !== undefined ? ai.gap : 0;
    lines.push('selected = candidates[0] // score = ' + num(ai.score) + '，gap = ' + signed(gap, 2) + '，决策分 = 选中候选分');
  } else {
    lines.push('candidates = [] // 无自由候选（' + sourceText(ai.source) + '）');
    lines.push('decision_score = ' + num(ai.score));
  }
  lines.push('commitment_kept = ' + safeJson(ai.commitment_kept || {}));
  if (ai.fixed_cycle && typeof ai.fixed_cycle === 'object' && Object.keys(ai.fixed_cycle).length > 0) {
    lines.push('fixed_cycle = ' + safeJson(ai.fixed_cycle));
  }
  if (ai.source === 'planner') {
    lines.push('// 公式：score = Σ(breakdown 数值项)；candidates 已按 score 降序，selected = candidates[0]');
  }
  return sanitizeText(lines.join('\n'));
}

export function buildEntryExplanation(entry) {
  return {
    natural: buildNaturalExplanation(entry),
    program: buildProgramExplanation(entry),
  };
}
