'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { getRoleCounts, assignRoles, getWinner } = require('./game-rules');

test('role counts cover every player for supported room sizes', () => {
  for (let count = 4; count <= 20; count++) {
    const roles = getRoleCounts(count);
    assert.equal(roles.mafia + roles.doctor + roles.detective + roles.citizen, count);
    assert.ok(roles.mafia >= 1);
    assert.equal(roles.doctor, 1);
    assert.equal(roles.detective, 1);
  }
});

test('role assignment is unique, complete and uses secure random callback', () => {
  const ids = Array.from({ length: 12 }, (_, i) => `player-${i}`);
  const assigned = assignRoles(ids, max => max - 1);
  assert.equal(assigned.length, ids.length);
  assert.deepEqual(new Set(assigned.map(item => item.playerId)), new Set(ids));
  assert.equal(assigned.filter(item => item.role === 'mafia').length, 3);
});

test('role assignment rejects unsupported player counts and duplicate ids', () => {
  assert.throws(() => assignRoles(['a', 'b', 'c'], () => 0), RangeError);
  assert.throws(() => assignRoles(['a', 'a', 'b', 'c'], () => 0), /unique/);
});

test('winner is determined only when one team has won', () => {
  assert.equal(getWinner(['citizen', 'doctor']), 'town');
  assert.equal(getWinner(['mafia', 'mafia', 'citizen']), 'mafia');
  assert.equal(getWinner(['mafia', 'citizen', 'citizen']), null);
});
