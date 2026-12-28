'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { SCENARIOS, getScenario, validateRoomScenario } = require('../src/scenario-catalog');

test('server catalog contains every built-in scenario exposed by the app', () => {
  const expected = [
    'classic', 'jack', 'joker', 'prosecutor', 'zombie_20', 'hunter_15_20',
    'royal_betrayal_12', 'serial_killer', 'godfather', 'guardian', 'mayor',
    'sniper', 'psychologist', 'duel', 'investigator_10', 'commando_10',
    'negotiator_10', 'custom'
  ];
  assert.deepEqual(Object.keys(SCENARIOS).sort(), expected.sort());
});

test('scenario constraints validate player counts and ranked availability', () => {
  assert.equal(validateRoomScenario({ scenarioId: 'classic', maxPlayers: 6 }).ok, true);
  assert.equal(validateRoomScenario({ scenarioId: 'classic', maxPlayers: 3 }).code, 'SCENARIO_PLAYER_COUNT_INVALID');
  assert.equal(validateRoomScenario({ scenarioId: 'royal_betrayal_12', maxPlayers: 12 }).ok, true);
  assert.equal(validateRoomScenario({ scenarioId: 'duel', maxPlayers: 17 }).ok, false);
  assert.equal(validateRoomScenario({ scenarioId: 'jack', mode: 'ranked', maxPlayers: 10 }).code, 'SCENARIO_MODE_NOT_ALLOWED');
  assert.equal(validateRoomScenario({ scenarioId: 'investigator_10', mode: 'ranked', maxPlayers: 10 }).ok, true);
});

test('custom scenario cannot start without a server-validated custom deck', () => {
  assert.equal(getScenario('custom').requiresDeck, true);
  assert.equal(validateRoomScenario({ scenarioId: 'custom', maxPlayers: 10 }).code, 'CUSTOM_DECK_REQUIRED');
  assert.equal(getScenario('missing'), null);
});
