'use strict';

const RANKED_POINTS = Object.freeze({ win: 25, loss: -15, initial: 1000 });

function rankedPointsDelta(playerRole, winner) {
  if (!['mafia', 'doctor', 'detective', 'citizen'].includes(playerRole)) {
    throw new TypeError('Unknown player role');
  }
  if (!['mafia', 'town'].includes(winner)) {
    throw new TypeError('Unknown winning team');
  }
  const team = playerRole === 'mafia' ? 'mafia' : 'town';
  return team === winner ? RANKED_POINTS.win : RANKED_POINTS.loss;
}

module.exports = { RANKED_POINTS, rankedPointsDelta };
