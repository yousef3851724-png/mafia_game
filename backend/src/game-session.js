'use strict';

const PHASE_SECONDS = Object.freeze({ night: 45, discussion: 60, voting: 30 });

function cloneState(state) {
  return {
    ...state,
    alivePlayerIds: [...(state.alivePlayerIds || [])],
    roles: [...(state.roles || [])],
    votes: { ...(state.votes || {}) },
    nightActions: { ...(state.nightActions || {}) }
  };
}

function roleOf(state, playerId) {
  return state.roles.find(item => item.playerId === playerId)?.role || null;
}

function isAlive(state, playerId) {
  return state.alivePlayerIds.includes(playerId);
}

function livingPlayersByRole(state, role) {
  return state.alivePlayerIds.filter(id => roleOf(state, id) === role);
}

function deadline(now, seconds) {
  return new Date(now + seconds * 1000).toISOString();
}

function startGameState(roleMap, playerIds, now = Date.now()) {
  return {
    phase: 'night',
    round: 1,
    alivePlayerIds: [...playerIds],
    roles: [...roleMap],
    votes: {},
    nightActions: {},
    phaseEndsAt: deadline(now, PHASE_SECONDS.night),
    winner: null,
    lastEvent: 'بازی آغاز شد؛ شب اول است.'
  };
}

function finishIfWinner(state) {
  const mafiaCount = livingPlayersByRole(state, 'mafia').length;
  const townCount = state.alivePlayerIds.length - mafiaCount;
  if (mafiaCount === 0) state.winner = 'town';
  else if (mafiaCount >= townCount) state.winner = 'mafia';
  if (state.winner) {
    state.phase = 'ended';
    state.phaseEndsAt = null;
    state.lastEvent = state.winner === 'town'
      ? 'شهروندان پیروز شدند.'
      : 'مافیا پیروز شد.';
  }
  return Boolean(state.winner);
}

function pluralityTarget(counts) {
  const entries = Object.entries(counts);
  if (!entries.length) return null;
  const max = Math.max(...entries.map(([, count]) => count));
  const leaders = entries.filter(([, count]) => count === max);
  return leaders.length === 1 ? leaders[0][0] : null;
}

function resolveNight(state, now) {
  const mafiaVotes = {};
  for (const [actorId, action] of Object.entries(state.nightActions)) {
    if (action.role === 'mafia' && isAlive(state, actorId) && isAlive(state, action.targetId)) {
      mafiaVotes[action.targetId] = (mafiaVotes[action.targetId] || 0) + 1;
    }
  }
  const mafiaTarget = pluralityTarget(mafiaVotes);
  const doctor = livingPlayersByRole(state, 'doctor')[0];
  const savedTarget = doctor ? state.nightActions[doctor]?.targetId : null;
  const killed = mafiaTarget && mafiaTarget !== savedTarget ? mafiaTarget : null;
  if (killed) state.alivePlayerIds = state.alivePlayerIds.filter(id => id !== killed);
  const detective = livingPlayersByRole(state, 'detective')[0];
  const detectiveAction = detective ? state.nightActions[detective] : null;
  const privateResults = detectiveAction
    ? [{ playerId: detective, type: 'investigation_result', targetId: detectiveAction.targetId,
        isMafia: roleOf(state, detectiveAction.targetId) === 'mafia' }]
    : [];
  state.nightActions = {};
  if (finishIfWinner(state)) return { state, privateResults, killed };
  state.phase = 'discussion';
  state.phaseEndsAt = deadline(now, PHASE_SECONDS.discussion);
  state.lastEvent = killed ? 'صبح شد؛ یک بازیکن از بازی خارج شده است.' : 'صبح شد؛ دیشب کسی از بازی خارج نشد.';
  return { state, privateResults, killed };
}

function resolveVote(state, now) {
  const counts = {};
  for (const [actorId, targetId] of Object.entries(state.votes)) {
    if (isAlive(state, actorId) && isAlive(state, targetId) && actorId !== targetId) {
      counts[targetId] = (counts[targetId] || 0) + 1;
    }
  }
  const eliminated = pluralityTarget(counts);
  if (eliminated) state.alivePlayerIds = state.alivePlayerIds.filter(id => id !== eliminated);
  state.votes = {};
  if (finishIfWinner(state)) return { state, eliminated };
  state.round += 1;
  state.phase = 'night';
  state.phaseEndsAt = deadline(now, PHASE_SECONDS.night);
  state.lastEvent = eliminated ? 'رأی‌گیری انجام شد و یک بازیکن حذف شد.' : 'رأی‌گیری مساوی شد؛ کسی حذف نشد.';
  return { state, eliminated };
}

function requiredNightActors(state) {
  return [
    ...livingPlayersByRole(state, 'mafia'),
    ...livingPlayersByRole(state, 'doctor'),
    ...livingPlayersByRole(state, 'detective')
  ];
}

function applyGameAction(currentState, actorId, message, now = Date.now()) {
  const state = cloneState(currentState);
  if (!isAlive(state, actorId)) return { error: 'PLAYER_ELIMINATED' };
  if (message.type === 'night_action') {
    if (state.phase !== 'night') return { error: 'WRONG_PHASE' };
    const role = roleOf(state, actorId);
    if (!['mafia', 'doctor', 'detective'].includes(role)) return { error: 'ROLE_CANNOT_ACT' };
    const targetId = message.targetId;
    if (typeof targetId !== 'string' || !isAlive(state, targetId)) return { error: 'INVALID_TARGET' };
    if (targetId === actorId) return { error: 'SELF_TARGET_NOT_ALLOWED' };
    if (role === 'mafia' && roleOf(state, targetId) === 'mafia') return { error: 'INVALID_TARGET' };
    state.nightActions[actorId] = { role, targetId };
    const required = requiredNightActors(state);
    if (required.every(id => state.nightActions[id])) {
      const resolved = resolveNight(state, now);
      return { state: resolved.state, events: resolved, privateResults: resolved.privateResults || [] };
    }
    return { state, events: { actionRecorded: true }, privateResults: [] };
  }
  if (message.type === 'vote') {
    if (state.phase !== 'voting') return { error: 'WRONG_PHASE' };
    const targetId = message.targetId;
    if (typeof targetId !== 'string' || !isAlive(state, targetId) || targetId === actorId) return { error: 'INVALID_TARGET' };
    state.votes[actorId] = targetId;
    if (state.alivePlayerIds.every(id => state.votes[id])) {
      const resolved = resolveVote(state, now);
      return { state: resolved.state, events: resolved, privateResults: [] };
    }
    return { state, events: { voteRecorded: true }, privateResults: [] };
  }
  if (message.type === 'skip') {
    if (state.phase === 'night') {
      const role = roleOf(state, actorId);
      if (!['mafia', 'doctor', 'detective'].includes(role)) return { error: 'ROLE_CANNOT_ACT' };
      state.nightActions[actorId] = { role, targetId: null };
      const required = requiredNightActors(state);
      if (required.every(id => state.nightActions[id])) {
        const resolved = resolveNight(state, now);
        return { state: resolved.state, events: resolved, privateResults: resolved.privateResults || [] };
      }
      return { state, events: { actionRecorded: true }, privateResults: [] };
    }
    if (state.phase === 'voting') {
      state.votes[actorId] = null;
      if (state.alivePlayerIds.every(id => Object.hasOwn(state.votes, id))) {
        const resolved = resolveVote(state, now);
        return { state: resolved.state, events: resolved, privateResults: [] };
      }
      return { state, events: { voteRecorded: true }, privateResults: [] };
    }
    return { error: 'WRONG_PHASE' };
  }
  if (message.type === 'begin_voting') {
    if (state.phase !== 'discussion') return { error: 'WRONG_PHASE' };
    const ownerId = message.ownerId;
    if (ownerId !== actorId) return { error: 'OWNER_ONLY' };
    state.phase = 'voting';
    state.votes = {};
    state.phaseEndsAt = deadline(now, PHASE_SECONDS.voting);
    state.lastEvent = 'زمان رأی‌گیری فرا رسیده است.';
    return { state, events: { phaseChanged: true }, privateResults: [] };
  }
  return { error: 'UNSUPPORTED_OPERATION' };
}

function advanceExpiredPhase(currentState, now = Date.now()) {
  const state = cloneState(currentState);
  if (!state.phaseEndsAt || new Date(state.phaseEndsAt).getTime() > now) return null;
  if (state.phase === 'night') {
    const resolved = resolveNight(state, now);
    return { state: resolved.state, events: resolved, privateResults: resolved.privateResults || [] };
  }
  if (state.phase === 'discussion') {
    state.phase = 'voting';
    state.votes = {};
    state.phaseEndsAt = deadline(now, PHASE_SECONDS.voting);
    state.lastEvent = 'زمان رأی‌گیری فرا رسیده است.';
    return { state, events: { phaseChanged: true }, privateResults: [] };
  }
  if (state.phase === 'voting') {
    const resolved = resolveVote(state, now);
    return { state: resolved.state, events: resolved, privateResults: [] };
  }
  return null;
}

module.exports = { PHASE_SECONDS, startGameState, applyGameAction, advanceExpiredPhase };
