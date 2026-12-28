'use strict';

const SCENARIOS = Object.freeze({
  classic: { title: 'کلاسیک', minPlayers: 4, maxPlayers: 20, modes: ['friendly', 'ranked'], engine: 'classic' },
  jack: { title: 'جک', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  joker: { title: 'جوکر', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  prosecutor: { title: 'دادستان', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  zombie_20: { title: 'زامبی ۲۰ نفره', minPlayers: 12, maxPlayers: 20, modes: ['friendly'], engine: null },
  hunter_15_20: { title: 'شکارچی', minPlayers: 15, maxPlayers: 20, modes: ['friendly'], engine: null },
  royal_betrayal_12: { title: 'پادشاهی خیانت', minPlayers: 12, maxPlayers: 12, modes: ['friendly'], engine: null },
  serial_killer: { title: 'قاتل مستقل', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  godfather: { title: 'پدرخوانده', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  guardian: { title: 'محافظ', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  mayor: { title: 'شهردار', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  sniper: { title: 'تک‌تیرانداز', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  psychologist: { title: 'روانشناس', minPlayers: 8, maxPlayers: 20, modes: ['friendly'], engine: null },
  duel: { title: 'دوئل', minPlayers: 8, maxPlayers: 16, modes: ['friendly'], engine: null },
  investigator_10: { title: 'بازپرس', minPlayers: 10, maxPlayers: 10, modes: ['friendly', 'ranked'], engine: null },
  commando_10: { title: 'تکاور', minPlayers: 10, maxPlayers: 10, modes: ['friendly', 'ranked'], engine: null },
  negotiator_10: { title: 'مذاکره', minPlayers: 10, maxPlayers: 10, modes: ['friendly', 'ranked'], engine: null },
  custom: { title: 'سناریوی دست‌ساز', minPlayers: 6, maxPlayers: 20, modes: ['friendly'], engine: null, requiresDeck: true }
});

function getScenario(id) {
  return typeof id === 'string' ? SCENARIOS[id] || null : null;
}

function validateRoomScenario({ scenarioId, mode = 'friendly', maxPlayers }) {
  const scenario = getScenario(scenarioId);
  if (!scenario) return { ok: false, code: 'UNKNOWN_SCENARIO' };
  if (!scenario.modes.includes(mode)) return { ok: false, code: 'SCENARIO_MODE_NOT_ALLOWED' };
  if (!Number.isInteger(maxPlayers) || maxPlayers < scenario.minPlayers || maxPlayers > scenario.maxPlayers) {
    return { ok: false, code: 'SCENARIO_PLAYER_COUNT_INVALID' };
  }
  if (scenario.requiresDeck) return { ok: false, code: 'CUSTOM_DECK_REQUIRED' };
  return { ok: true, scenario };
}

module.exports = { SCENARIOS, getScenario, validateRoomScenario };
