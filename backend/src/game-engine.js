'use strict';

// Pure turn logic for online games. State is the JSON stored in game_rooms.game_state.
const { getWinner } = require('./game-rules');

const NIGHT_ROLES = new Set(['mafia', 'doctor', 'detective']);

const roleOf = (state, id) => state.roles.find(item => item.playerId === id)?.role || null;
const isAlive = (state, id) => state.alivePlayerIds.includes(id);

function expectedActors(state) {
  if (state.phase === 'night') return state.alivePlayerIds.filter(id => NIGHT_ROLES.has(roleOf(state, id)));
  if (state.phase === 'day') return [...state.alivePlayerIds];
  return [];
}

const pendingMap = state => (state.phase === 'night' ? state.nightActions : state.votes);

// Highest count wins. A tie returns null unless a tie breaker is given.
function topTarget(targets, breakTie) {
  const counts = new Map();
  for (const target of targets) if (target) counts.set(target, (counts.get(target) || 0) + 1);
  if (!counts.size) return null;
  const best = Math.max(...counts.values());
  const leaders = [...counts].filter(([, count]) => count === best).map(([id]) => id);
  if (leaders.length === 1) return leaders[0];
  return breakTie ? leaders[breakTie(leaders.length)] : null;
}

function resolvePhase(state, randomInt) {
  const next = structuredClone(state);
  let out = null;
  if (state.phase === 'night') {
    const actions = Object.entries(state.nightActions);
    const kill = topTarget(actions.filter(([id]) => roleOf(state, id) === 'mafia').map(([, t]) => t), randomInt);
    const saved = actions.find(([id]) => roleOf(state, id) === 'doctor')?.[1] || null;
    if (kill && kill !== saved) out = kill;
  } else if (state.phase === 'day') {
    out = topTarget(Object.values(state.votes));
  } else {
    return next;
  }
  if (out) next.alivePlayerIds = next.alivePlayerIds.filter(id => id !== out);
  next.lastResult = { phase: state.phase, round: state.round, eliminatedId: out };
  next.nightActions = {};
  next.votes = {};
  const winner = getWinner(next.alivePlayerIds.map(id => roleOf(next, id)));
  if (winner) {
    next.phase = 'finished';
    next.winner = winner;
  } else if (state.phase === 'night') {
    next.phase = 'day';
  } else {
    next.phase = 'night';
    next.round += 1;
  }
  return next;
}

// Returns { state } on success or { error } with a stable code.
function applyAction(state, actorId, targetId, randomInt) {
  if (state.phase !== 'night' && state.phase !== 'day') return { error: 'GAME_OVER' };
  if (!isAlive(state, actorId)) return { error: 'PLAYER_DEAD' };
  if (!expectedActors(state).includes(actorId)) return { error: 'NO_NIGHT_ACTION' };
  if (Object.hasOwn(pendingMap(state), actorId)) return { error: 'ALREADY_ACTED' };
  const role = roleOf(state, actorId);
  // Only day votes may abstain (null target).
  if (targetId === null && state.phase !== 'day') return { error: 'INVALID_TARGET' };
  if (targetId !== null) {
    if (!isAlive(state, targetId)) return { error: 'INVALID_TARGET' };
    if (state.phase === 'day' && targetId === actorId) return { error: 'INVALID_TARGET' };
    if (state.phase === 'night' && role === 'mafia' && roleOf(state, targetId) === 'mafia') return { error: 'INVALID_TARGET' };
    if (state.phase === 'night' && role === 'detective' && targetId === actorId) return { error: 'INVALID_TARGET' };
  }
  const next = structuredClone(state);
  pendingMap(next)[actorId] = targetId;
  if (next.phase === 'night' && role === 'detective') {
    next.detectiveResults = [...(next.detectiveResults || []), {
      detectiveId: actorId, targetId, round: next.round, isMafia: roleOf(next, targetId) === 'mafia'
    }];
  }
  const done = expectedActors(next).every(id => Object.hasOwn(pendingMap(next), id));
  return { state: done ? resolvePhase(next, randomInt) : next };
}

// What one player is allowed to see. Never leaks other players' roles mid-game.
function viewFor(state, playerId, players) {
  const ownRole = roleOf(state, playerId);
  const finished = state.phase === 'finished';
  const pending = state.phase === 'finished' ? {} : pendingMap(state);
  return {
    phase: state.phase,
    round: state.round,
    ownRole,
    alive: isAlive(state, playerId),
    alivePlayerIds: state.alivePlayerIds,
    canAct: expectedActors(state).includes(playerId) && !Object.hasOwn(pending, playerId),
    winner: state.winner || null,
    lastResult: state.lastResult || null,
    detectiveResults: (state.detectiveResults || [])
      .filter(item => item.detectiveId === playerId)
      .map(({ targetId, round, isMafia }) => ({ targetId, round, isMafia })),
    players: players.map(player => ({
      id: player.id,
      username: player.username,
      seat: player.seat,
      alive: isAlive(state, player.id),
      role: finished || player.id === playerId || (ownRole === 'mafia' && roleOf(state, player.id) === 'mafia')
        ? roleOf(state, player.id) : null
    }))
  };
}

module.exports = { applyAction, resolvePhase, expectedActors, viewFor };
