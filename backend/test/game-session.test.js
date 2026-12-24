'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { startGameState, applyGameAction, advanceExpiredPhase } = require('../src/game-session');

const roles = [
  { playerId: 'm', role: 'mafia' },
  { playerId: 'd', role: 'doctor' },
  { playerId: 's', role: 'detective' },
  { playerId: 'c', role: 'citizen' }
];
const ids = roles.map(item => item.playerId);
const state = () => startGameState(roles, ids, 1_000);

test('night resolves only after all living power roles act and doctor can save target', () => {
  let current = state();
  current = applyGameAction(current, 'm', { type: 'night_action', targetId: 'c' }, 2_000).state;
  current = applyGameAction(current, 'd', { type: 'night_action', targetId: 'c' }, 2_000).state;
  const result = applyGameAction(current, 's', { type: 'night_action', targetId: 'm' }, 2_000);
  assert.deepEqual(result.state.alivePlayerIds, ids);
  assert.equal(result.state.phase, 'discussion');
  assert.equal(result.privateResults[0].isMafia, true);
});

test('night eliminates a target when not protected', () => {
  let current = state();
  current = applyGameAction(current, 'm', { type: 'night_action', targetId: 'c' }, 2_000).state;
  current = applyGameAction(current, 'd', { type: 'night_action', targetId: 's' }, 2_000).state;
  const result = applyGameAction(current, 's', { type: 'skip' }, 2_000);
  assert.equal(result.state.alivePlayerIds.includes('c'), false);
  assert.equal(result.events.killed, 'c');
});

test('voting resolves elimination and mafia victory at parity', () => {
  let current = { ...state(), alivePlayerIds: ['m', 'd', 'c'], phase: 'voting', phaseEndsAt: null };
  current = applyGameAction(current, 'm', { type: 'vote', targetId: 'd' }, 3_000).state;
  current = applyGameAction(current, 'd', { type: 'vote', targetId: 'c' }, 3_000).state;
  const result = applyGameAction(current, 'c', { type: 'vote', targetId: 'd' }, 3_000);
  assert.equal(result.state.alivePlayerIds.includes('d'), false);
  assert.equal(result.state.phase, 'ended');
  assert.equal(result.state.winner, 'mafia');
});

test('expired discussion advances to voting and expired voting resolves safely', () => {
  let current = { ...state(), phase: 'discussion', phaseEndsAt: new Date(2_000).toISOString() };
  const voting = advanceExpiredPhase(current, 3_000);
  assert.equal(voting.state.phase, 'voting');
  const finished = advanceExpiredPhase({ ...voting.state, phaseEndsAt: new Date(2_000).toISOString() }, 3_000);
  assert.equal(finished.state.phase, 'night');
  assert.equal(finished.state.round, 2);
});

test('rejects actions from dead players, self-targeting, and actions in wrong phase', () => {
  assert.equal(applyGameAction({ ...state(), alivePlayerIds: ['d','s','c'] }, 'm', { type:'skip' }).error, 'PLAYER_ELIMINATED');
  assert.equal(applyGameAction(state(), 'm', { type:'night_action', targetId:'m' }).error, 'SELF_TARGET_NOT_ALLOWED');
  assert.equal(applyGameAction({ ...state(), phase:'discussion' }, 'm', { type:'vote', targetId:'c' }).error, 'WRONG_PHASE');
});
