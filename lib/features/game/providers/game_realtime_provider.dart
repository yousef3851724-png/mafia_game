
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/game_socket.dart';
import '../domain/entities/game_phase.dart';
import '../domain/entities/game_role.dart';
import '../domain/game_realtime_state.dart';

const kGameWsUrl = String.fromEnvironment(
  'MAFIA_WS_URL',
  defaultValue: 'wss://api.yh-avid.ir/lobby',
);

const kGameUseMock = bool.fromEnvironment(
  'MAFIA_USE_MOCK',
  defaultValue: false,
);

final gameRealtimeProvider =
    StateNotifierProvider.autoDispose<
        GameRealtimeController,
        GameRealtimeState>(
  (ref) => GameRealtimeController(),
);

class GameRealtimeController extends StateNotifier<GameRealtimeState> {
  GameRealtimeController() : super(const GameRealtimeState());

  GameSocket? _socket;
  StreamSubscription<GameRealtimeState>? _stateSub;
  StreamSubscription<String>? _errorSub;
  int _joinGeneration = 0;

  Future<void> join({
    required String roomId,
    required String playerId,
    String? token,
  }) async {
    final generation = ++_joinGeneration;
    final previousStateSub = _stateSub;
    final previousErrorSub = _errorSub;
    final previousSocket = _socket;
    _stateSub = null;
    _errorSub = null;
    _socket = null;

    await previousStateSub?.cancel();
    await previousErrorSub?.cancel();
    await previousSocket?.dispose();
    if (!mounted || generation != _joinGeneration) return;

    final socket = GameSocket(
      url: kGameWsUrl,
      autoReconnect: true,
      mock: kGameUseMock,
    );

    _socket = socket;

    _stateSub = socket.stateStream.listen((newState) {
      if (mounted && identical(_socket, socket)) {
        state = newState;
      }
    });

    _errorSub = socket.errorStream.listen((error) {
      if (mounted && identical(_socket, socket)) {
        state = state.copyWith(error: error);
      }
    });

    await socket.connect(
      roomId: roomId,
      playerId: playerId,
      token: token,
    );
  }

  void vote(String targetId) {
    if (!state.isVoting || !state.amAlive) return;
    _socket?.vote(targetId);
  }

  void nightAction(String targetId) {
    if (!state.isNight || !state.amAlive) return;
    _socket?.nightAction(targetId);
  }

  void skip() {
    if (!canAct()) return;
    _socket?.skip();
  }

  void sendChat(String text) {
    final message = text.trim();
    if (message.isEmpty) return;
    _socket?.sendChat(message);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  Future<void> leave() async {
    _joinGeneration++;
    final stateSub = _stateSub;
    final errorSub = _errorSub;
    final socket = _socket;
    _stateSub = null;
    _errorSub = null;
    _socket = null;

    await stateSub?.cancel();
    await errorSub?.cancel();
    await socket?.dispose();

    if (mounted) {
      state = const GameRealtimeState();
    }
  }

  List<GamePlayerRT> getTargets() {
    return state.alivePlayers.where((p) => !p.isMe).toList();
  }

  bool canAct() {
    if (!state.amAlive) return false;

    switch (state.phase) {
      case GamePhase.night:
        return state.myRole == GameRole.mafia ||
            state.myRole == GameRole.detective ||
            state.myRole == GameRole.doctor;
      case GamePhase.voting:
        return true;
      default:
        return false;
    }
  }

  @override
  void dispose() {
    _joinGeneration++;
    final stateSub = _stateSub;
    final errorSub = _errorSub;
    final socket = _socket;
    _stateSub = null;
    _errorSub = null;
    _socket = null;
    unawaited(stateSub?.cancel());
    unawaited(errorSub?.cancel());
    unawaited(socket?.dispose());
    super.dispose();
  }
}

final gamePhaseProvider = Provider.autoDispose<GamePhase>(
  (ref) => ref.watch(gameRealtimeProvider.select((s) => s.phase)),
);

final gamePlayersProvider = Provider.autoDispose<List<GamePlayerRT>>(
  (ref) => ref.watch(gameRealtimeProvider.select((s) => s.players)),
);

final gameMyRoleProvider = Provider.autoDispose<GameRole?>(
  (ref) => ref.watch(gameRealtimeProvider.select((s) => s.myRole)),
);

final gameAmAliveProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(gameRealtimeProvider.select((s) => s.amAlive)),
);

final gameSecondsProvider = Provider.autoDispose<int>(
  (ref) => ref.watch(gameRealtimeProvider.select((s) => s.secondsLeft)),
);

final gameRoundProvider = Provider.autoDispose<int>(
  (ref) => ref.watch(gameRealtimeProvider.select((s) => s.round)),
);

final gameErrorProvider = Provider.autoDispose<String?>(
  (ref) => ref.watch(gameRealtimeProvider.select((s) => s.error)),
);
