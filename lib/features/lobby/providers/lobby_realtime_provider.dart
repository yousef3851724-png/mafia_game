// lib/features/lobby/providers/lobby_realtime_provider.dart
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/lobby_socket.dart';
import '../domain/lobby_realtime_state.dart';

const kLobbyWsUrl = String.fromEnvironment('MAFIA_WS_URL',
    defaultValue: 'wss://api.yh-avid.ir/lobby');
const kLobbyUseMock = bool.fromEnvironment('MAFIA_USE_MOCK', defaultValue: false);

final lobbyRealtimeProvider =
    StateNotifierProvider.autoDispose<LobbyRealtimeController, LobbyRealtimeState>(
  (ref) {
    final controller = LobbyRealtimeController();
    ref.onDispose(() => controller.dispose());
    return controller;
  },
);

class LobbyRealtimeController extends StateNotifier<LobbyRealtimeState> {
  LobbyRealtimeController() : super(const LobbyRealtimeState());

  LobbySocket? _socket;
  StreamSubscription? _statusSub;
  StreamSubscription? _playersSub;
  StreamSubscription? _errorSub;
  StreamSubscription? _chatSub;
  int _joinGeneration = 0;

  Future<void> join({
    required String roomId,
    required String playerId,
    String? token,
  }) async {
    final generation = ++_joinGeneration;
    final previousStatusSub = _statusSub;
    final previousPlayersSub = _playersSub;
    final previousErrorSub = _errorSub;
    final previousChatSub = _chatSub;
    final previousSocket = _socket;
    _statusSub = null;
    _playersSub = null;
    _errorSub = null;
    _chatSub = null;
    _socket = null;

    await previousStatusSub?.cancel();
    await previousPlayersSub?.cancel();
    await previousErrorSub?.cancel();
    await previousChatSub?.cancel();
    await previousSocket?.dispose();
    if (!mounted || generation != _joinGeneration) return;

    final socket = LobbySocket(
      url: kLobbyWsUrl,
      autoReconnect: true,
      mock: kLobbyUseMock,
    );
    _socket = socket;

    _statusSub = socket.statusStream.listen((status) {
      if (mounted && identical(_socket, socket)) {
        state = state.copyWith(status: status);
      }
    });

    _playersSub = socket.playersStream.listen((players) {
      if (mounted && identical(_socket, socket)) {
        state = state.copyWith(players: players, lastUpdate: DateTime.now());
      }
    });

    _chatSub = socket.chatStream.listen((message) {
      if (mounted && identical(_socket, socket)) {
        final username = message['username']?.toString() ?? 'بازیکن';
        final text = message['text']?.toString() ?? '';
        if (text.isEmpty) return;

        final senderId =
            message['playerId']?.toString() ?? message['id']?.toString();
        LobbyPlayerRT? sender;
        for (final p in state.players) {
          if ((senderId != null && p.id == senderId) || p.name == username) {
            sender = p;
            break;
          }
        }
        final isHost = (message['isHost'] as bool?) ?? sender?.isHost ?? false;
        final avatarUrl =
            message['avatarUrl']?.toString() ?? sender?.avatarUrl;

        state = state.copyWith(
          chatMessages: [
            ...state.chatMessages,
            LobbyChatMessage(
              sender: username,
              text: text,
              time: DateTime.now(),
              avatarUrl: avatarUrl,
              isHost: isHost,
            ),
          ],
        );
      }
    });

    _chatSub = socket.chatStream.listen((message) {
      if (mounted && identical(_socket, socket)) {
        final username = message['username']?.toString() ?? 'بازیکن';
        final body = message['text']?.toString() ?? '';
        if (body.isNotEmpty) {
          state = state.copyWith(chatMessages: [...state.chatMessages, '$username: $body']);
        }
      }
    });

    _errorSub = socket.errorStream.listen((error) {
      if (mounted && identical(_socket, socket)) {
        state = state.copyWith(error: error);
      }
    });

    await socket.connect(roomId: roomId, playerId: playerId, token: token);

    if (!mounted || generation != _joinGeneration) return;
    state = state.copyWith(roomId: roomId, myId: playerId);
  }

  Future<void> leave() async {
    _joinGeneration++;
    final statusSub = _statusSub;
    final playersSub = _playersSub;
    final errorSub = _errorSub;
    final chatSub = _chatSub;
    final socket = _socket;
    _statusSub = null;
    _playersSub = null;
    _errorSub = null;
    _chatSub = null;
    _socket = null;

    await statusSub?.cancel();
    await playersSub?.cancel();
    await errorSub?.cancel();
    await chatSub?.cancel();
    await socket?.dispose();
    if (mounted) state = const LobbyRealtimeState();
  }

  void toggleReady() {
    _socket?.setReady(!state.amReady);
  }

  void kick(String playerId) {
    if (!state.isHost) return;
    _socket?.kick(playerId);
  }

  void startGame() {
    if (!state.isHost || !state.allReady) return;
    _socket?.startGame();
  }

  void sendChat(String text) {
    if (text.trim().isEmpty) return;
    _socket?.sendChat(text.trim());
  }

  void changeSeat(int seat) {
    _socket?.changeSeat(seat);
  }

  void clearError() {
    state = state.copyWith(error: null);
  }

  @override
  void dispose() {
    _joinGeneration++;
    _statusSub?.cancel();
    _playersSub?.cancel();
    _errorSub?.cancel();
    _chatSub?.cancel();
    _socket?.dispose();
    super.dispose();
  }
}

final lobbyStatusProvider = Provider.autoDispose<LobbyConnectionStatus>(
  (ref) => ref.watch(lobbyRealtimeProvider.select((s) => s.status)),
);
final lobbyPlayersProvider = Provider.autoDispose<List<LobbyPlayerRT>>(
  (ref) => ref.watch(lobbyRealtimeProvider.select((s) => s.players)),
);
final lobbyAmReadyProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(lobbyRealtimeProvider.select((s) => s.amReady)),
);
final lobbyIsHostProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(lobbyRealtimeProvider.select((s) => s.isHost)),
);
final lobbyAllReadyProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(lobbyRealtimeProvider.select((s) => s.allReady)),
);
final lobbyErrorProvider = Provider.autoDispose<String?>(
  (ref) => ref.watch(lobbyRealtimeProvider.select((s) => s.error)),
);