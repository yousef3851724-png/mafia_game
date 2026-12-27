import 'package:mafia_radical/core/utils/fa_digits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../state/game_bloc.dart';
import '../state/game_state.dart';
import '../widgets/player_avatar_card.dart';
import '../../../../core/theme/radical_theme.dart';

class GameRoomScreen extends StatefulWidget {
  final String roomId;
  final String playerName;
  final GameBloc bloc;

  const GameRoomScreen({
    super.key,
    required this.roomId,
    required this.playerName,
    required this.bloc,
  });

  @override
  State<GameRoomScreen> createState() => _GameRoomScreenState();
}

class _GameRoomScreenState extends State<GameRoomScreen> {
  String? selectedPlayerId;
  bool _joined = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _joined) return;
      _joined = true;
      context.read<GameBloc>().add(
            JoinRoomRequested(
              roomId: widget.roomId,
              playerName: widget.playerName,
            ),
          );
    });
  }

  String _roleLabel(String? role) {
    switch (role) {
      case 'mafia':
        return 'مافیا';
      case 'citizen':
        return 'شهروند';
      case 'doctor':
        return 'پزشک';
      case 'detective':
        return 'کارآگاه';
      default:
        return role ?? '—';
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: widget.bloc,
      child: BlocConsumer<GameBloc, GameState>(
        listener: (context, state) {
          if (state.status == GameStatus.error && state.errorMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.errorMessage!)),
            );
          }
        },
        builder: (context, state) {
          return Scaffold(
            appBar: AppBar(
              title: Text('اتاق ${widget.roomId}'),
              centerTitle: true,
              actions: [
                IconButton(
                  tooltip: 'خروج',
                  icon: const Icon(Icons.exit_to_app),
                  onPressed: () {
                    context.read<GameBloc>().add(const LeaveRoomRequested());
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
            body: _buildBody(context, state),
          );
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, GameState state) {
    if (state.status == GameStatus.loading && state.players.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.status == GameStatus.error && state.players.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 12),
              Text(state.errorMessage ?? 'خطای ناشناخته'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => context.read<GameBloc>().add(
                      JoinRoomRequested(
                        roomId: widget.roomId,
                        playerName: widget.playerName,
                      ),
                    ),
                child: const Text('تلاش دوباره'),
              ),
            ],
          ),
        ),
      );
    }

    final players = state.players;
    final currentPlayer = players.firstWhereOrNull(
      (player) => player.id == state.currentPlayerId,
    );
    final hasVoted = currentPlayer?.vote != null;

    final phase = state.phase;
    final isNight = phase == 'night';
    final isVotingPhase = phase == 'day' || phase == 'voting';

    final IconData phaseIcon =
        isNight ? Icons.nightlight_round : Icons.wb_sunny;
    final Color phaseColor = isNight ? Colors.indigoAccent : Colors.amber;
    final String phaseTitle = isNight
        ? 'فاز شب: اقدام مافیا'
        : (phase == 'voting' ? 'فاز رأی‌گیری' : 'فاز روز: گفت‌وگو و رأی‌گیری');

    final showPrivate =
        (state.myRole != null && state.myRole!.isNotEmpty) ||
            (state.privateNotice != null && state.privateNotice!.isNotEmpty);

    return SafeArea(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: RadicalTheme.panel,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(phaseIcon, color: phaseColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    phaseTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (state.secondsLeft > 0) ...[
                  Text(
                    '${faDigits(state.secondsLeft)} ثانیه',
                    style: const TextStyle(color: RadicalTheme.smoke),
                  ),
                  const SizedBox(width: 8),
                ],
                Text('${faDigits(players.length)} بازیکن'),
              ],
            ),
          ),
          if (showPrivate)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: RadicalTheme.panel.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: phaseColor.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (state.myRole != null && state.myRole!.isNotEmpty)
                    Text(
                      'نقش شما: ${_roleLabel(state.myRole)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  if (state.privateNotice != null &&
                      state.privateNotice!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(state.privateNotice!),
                  ],
                ],
              ),
            ),
          Expanded(
            child: players.isEmpty
                ? const Center(child: Text('هنوز بازیکنی وارد اتاق نشده است.'))
                : GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.05,
                    ),
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final player = players[index];
                      final voteCount = state.votes[player.id] ?? 0;

                      return Stack(
                        children: [
                          Positioned.fill(
                            child: PlayerAvatarCard(
                              playerName: player.name,
                              isSelected: selectedPlayerId == player.id,
                              onTap: () {
                                if (!isVotingPhase ||
                                    hasVoted ||
                                    player.id == state.currentPlayerId) {
                                  return;
                                }
                                setState(() => selectedPlayerId = player.id);
                              },
                            ),
                          ),
                          if (voteCount > 0)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: CircleAvatar(
                                radius: 13,
                                child: Text(faDigits(voteCount)),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: (!isVotingPhase ||
                        selectedPlayerId == null ||
                        hasVoted)
                    ? null
                    : () {
                        context.read<GameBloc>().add(
                              VoteRequested(selectedPlayerId!),
                            );
                        setState(() => selectedPlayerId = null);
                      },
                icon: const Icon(Icons.how_to_vote),
                label: Text(
                  !isVotingPhase
                      ? 'در فاز شب رأی‌گیری ممکن نیست'
                      : (hasVoted ? 'رأی ثبت شده است' : 'ثبت رأی'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T item) test) {
    for (final item in this) {
      if (test(item)) return item;
    }
    return null;
  }
}
