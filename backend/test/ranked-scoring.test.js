'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { leagueFor, scoreForPlayer } = require('../src/ranked-scoring');

test('awards ranked points to winners and removes points from losers', () => {
  assert.deepEqual(scoreForPlayer({ winner: 'town', role: 'citizen', rating: 100 }), {
    won: true, ratingDelta: 25, rating: 125, league: 'Bronze'
  });
  assert.deepEqual(scoreForPlayer({ winner: 'town', role: 'mafia', rating: 100 }), {
    won: false, ratingDelta: -15, rating: 85, league: 'Bronze'
  });
});

test('does not let a loss reduce rating below zero and selects leagues by rating', () => {
  assert.deepEqual(scoreForPlayer({ winner: 'mafia', role: 'citizen', rating: 3 }), {
    won: false, ratingDelta: -3, rating: 0, league: 'Bronze'
  });
  assert.equal(leagueFor(500), 'Silver');
  assert.equal(leagueFor(1000), 'Gold');
  assert.equal(leagueFor(2000), 'Platinum');
  assert.equal(leagueFor(3000), 'Diamond');
});

test('rejects invalid game outcomes and ratings', () => {
  assert.throws(() => scoreForPlayer({ winner: null, role: 'citizen', rating: 10 }), TypeError);
  assert.throws(() => scoreForPlayer({ winner: 'town', role: 'citizen', rating: -1 }), TypeError);
  assert.throws(() => scoreForPlayer({ winner: 'town', role: 'unknown', rating: 1 }), TypeError);
});
