'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { applyAction, resolvePhase, viewFor } = require('../src/game-engine');

const first = () => 0;
const game = () => ({
  phase: 'night', round: 1, alivePlayerIds: ['m', 'd', 'x', 'c', 'e'], votes: {}, nightActions: {},
  roles: [['m', 'mafia'], ['d', 'doctor'], ['x', 'detective'], ['c', 'citizen'], ['e', 'citizen']]
    .map(([playerId, role]) => ({ playerId, role }))
});
const play = (state, moves) => moves.reduce((s, [a, t]) => {
  const result = applyAction(s, a, t, first);
  assert.ok(result.state, result.error);
  return result.state;
}, state);

test('doctor save prevents the night kill', () => {
  const state = play(game(), [['m', 'c'], ['d', 'c'], ['x', 'm']]);
  assert.equal(state.phase, 'day');
  assert.equal(state.lastResult.eliminatedId, null);
  assert.equal(state.detectiveResults[0].isMafia, true);
});

test('tied vote eliminates nobody and starts the next night', () => {
  const state = play({ ...game(), phase: 'day' }, [['m', 'c'], ['d', 'm'], ['x', 'm'], ['c', 'e'], ['e', 'c']]);
  assert.equal(state.lastResult.eliminatedId, null);
  assert.equal(state.phase, 'night');
  assert.equal(state.round, 2);
});

test('voting out the last mafia ends the game', () => {
  const state = play({ ...game(), phase: 'day' }, [['m', 'c'], ['d', 'm'], ['x', 'm'], ['c', 'm'], ['e', 'm']]);
  assert.equal(state.winner, 'town');
  assert.equal(applyAction(state, 'd', 'c', first).error, 'GAME_OVER');
});

test('illegal actions are rejected', () => {
  assert.equal(applyAction(game(), 'c', 'm', first).error, 'NO_NIGHT_ACTION');
  assert.equal(applyAction(game(), 'm', 'm', first).error, 'INVALID_TARGET');
  assert.equal(applyAction(game(), 'm', null, first).error, 'INVALID_TARGET');
  assert.equal(applyAction(play(game(), [['m', 'c']]), 'm', 'e', first).error, 'ALREADY_ACTED');
});

test('force resolve works with missing players and views hide roles', () => {
  const players = game().alivePlayerIds.map((id, i) => ({ id, username: id, seat: i + 1 }));
  assert.equal(resolvePhase(game(), first).phase, 'day');
  const view = viewFor(game(), 'c', players);
  assert.deepEqual(view.players.filter(p => p.role).map(p => p.id), ['c']);
});
