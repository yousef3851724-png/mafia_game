'use strict';

function leagueFor(rating) {
  if (rating >= 3000) return 'Diamond';
  if (rating >= 2000) return 'Platinum';
  if (rating >= 1000) return 'Gold';
  if (rating >= 500) return 'Silver';
  return 'Bronze';
}

function scoreForPlayer({ winner, role, rating }) {
  if (!['town', 'mafia'].includes(winner)) {
    throw new TypeError('A finished ranked game must have a valid winner.');
  }
  if (!['mafia', 'doctor', 'detective', 'citizen'].includes(role)) {
    throw new TypeError('Player role must be valid.');
  }
  if (!Number.isInteger(rating) || rating < 0) {
    throw new TypeError('Player rating must be a non-negative integer.');
  }
  const won = (winner === 'mafia') === (role === 'mafia');
  const nextRating = Math.max(0, rating + (won ? 25 : -15));
  return {
    won,
    ratingDelta: nextRating - rating,
    rating: nextRating,
    league: leagueFor(nextRating)
  };
}

module.exports = { leagueFor, scoreForPlayer };
