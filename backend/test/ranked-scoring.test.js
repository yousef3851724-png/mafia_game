'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { RANKED_POINTS, rankedPointsDelta } = require('../src/ranked-scoring');

test('ranked scoring rewards every winning team member and penalizes losing team', () => {
  assert.equal(rankedPointsDelta('mafia', 'mafia'), 25);
  assert.equal(rankedPointsDelta('citizen', 'town'), 25);
  assert.equal(rankedPointsDelta('doctor', 'town'), 25);
  assert.equal(rankedPointsDelta('detective', 'town'), 25);
  assert.equal(rankedPointsDelta('mafia', 'town'), -15);
  assert.equal(rankedPointsDelta('citizen', 'mafia'), -15);
});

test('ranked scoring rejects invalid roles and winners', () => {
  assert.throws(() => rankedPointsDelta('joker', 'town'), TypeError);
  assert.throws(() => rankedPointsDelta('mafia', 'draw'), TypeError);
});

test('ranked initial rating is 1000 and score values are stable', () => {
  assert.equal(RANKED_POINTS.initial, 1000);
  assert.equal(RANKED_POINTS.win, 25);
  assert.equal(RANKED_POINTS.loss, -15);
});
