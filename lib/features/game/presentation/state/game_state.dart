import 'package:equatable/equatable.dart';

import '../../domain/entities/player.dart';

enum GameStatus { initial, loading, loaded, error }

class GameState extends Equatable {
  final String phase;
  final int round;
  final int secondsLeft;
  final String? myRole;
  final String? privateNotice;
  final bool isHost;

  final GameStatus status;
  final List<Player> players;
  final Map<String, int> votes;
  final List<String> options;
  final String currentPlayerId;
  final String roomId;
  final String? errorMessage;

  const GameState({
    this.status = GameStatus.initial,
    this.players = const [],
    this.votes = const {},
    this.options = const ['A', 'B', 'C', 'D'],
    this.currentPlayerId = '',
    this.roomId = '',
    this.errorMessage,
  
    this.phase = 'day',
    this.round = 1,
    this.secondsLeft = 0,
    this.myRole,
    this.privateNotice,
    this.isHost = false,
  });

  GameState copyWith({
    GameStatus? status,
    List<Player>? players,
    Map<String, int>? votes,
    List<String>? options,
    String? currentPlayerId,
    String? roomId,
    String? errorMessage,
    bool clearError = false,
  
      String? phase,
      int? round,
      int? secondsLeft,
      String? myRole,
      String? privateNotice,
      bool? isHost,}) {
    return GameState(
      status: status ?? this.status,
      players: players ?? this.players,
      votes: votes ?? this.votes,
      options: options ?? this.options,
      currentPlayerId: currentPlayerId ?? this.currentPlayerId,
      roomId: roomId ?? this.roomId,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    
      phase: phase ?? this.phase,
      round: round ?? this.round,
      secondsLeft: secondsLeft ?? this.secondsLeft,
      myRole: myRole ?? this.myRole,
      privateNotice: privateNotice ?? this.privateNotice,
      isHost: isHost ?? this.isHost,);
  }

  @override
  List<Object?> get props => [
        phase,
        round,
        secondsLeft,
        myRole,
        privateNotice,
        isHost,
        status,
        players,
        votes,
        options,
        currentPlayerId,
        roomId,
        errorMessage,
      ];
}
