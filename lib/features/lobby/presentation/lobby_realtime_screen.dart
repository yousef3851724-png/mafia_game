import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../../../core/theme/radical_theme.dart';
import '../domain/lobby_realtime_state.dart';
import '../providers/lobby_realtime_provider.dart';

class LobbyRealtimeScreen extends ConsumerStatefulWidget {
  const LobbyRealtimeScreen({
    super.key,
    required this.roomId,
    required this.playerId,
    this.playerName = 'من',
  });

  final String roomId;
  final String playerId;
  final String playerName;

  @override
  ConsumerState<LobbyRealtimeScreen> createState() => _LobbyRealtimeScreenState();
}

const _apiBase = String.fromEnvironment('API_BASE_URL', defaultValue: String.fromEnvironment('MAFIA_API_BASE_URL', defaultValue: 'https://api.yh-avid.ir'));

class _LobbyRealtimeScreenState extends ConsumerState<LobbyRealtimeScreen> {
  String? _token;
  bool _starting = false;
  String _scenarioTitle = 'در حال دریافت سناریو...';
  int? _roomCapacity;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('mafia_radical_access_token');
    final playerId = prefs.getString('mafia_radical_player_id');
    if (!mounted) return;
    if (token == null || token.isEmpty || playerId == null || playerId.isEmpty) {
      setState(() {});
      return;
    }
    _token = token;
    await _loadRoomDetails(token);
    await ref.read(lobbyRealtimeProvider.notifier).join(
      roomId: widget.roomId,
      playerId: playerId,
      token: token,
    );
  }

  Future<void> _loadRoomDetails(String token) async {
    try {
      final response = await http.get(
        Uri.parse('$_apiBase/api/v1/rooms/${Uri.encodeComponent(widget.roomId)}/state'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) return;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return;
      final room = decoded['room'];
      if (room is! Map || !mounted) return;
      const titles = <String, String>{
        'classic': 'کلاسیک', 'jack': 'جک', 'joker': 'جوکر',
        'prosecutor': 'دادستان', 'zombie_20': 'زامبی ۲۰ نفره',
        'hunter_15_20': 'شکارچی', 'royal_betrayal_12': 'پادشاهی خیانت',
        'serial_killer': 'قاتل مستقل', 'godfather': 'پدرخوانده',
        'guardian': 'محافظ', 'mayor': 'شهردار', 'sniper': 'تک‌تیرانداز',
        'psychologist': 'روانشناس', 'duel': 'دوئل',
        'investigator_10': 'بازپرس', 'commando_10': 'تکاور',
        'negotiator_10': 'مذاکره', 'custom': 'سناریوی دست‌ساز',
      };
      final id = room['scenarioId']?.toString() ?? 'classic';
      setState(() {
        _scenarioTitle = titles[id] ?? id;
        _roomCapacity = (room['maxPlayers'] as num?)?.toInt();
      });
    } catch (_) {
      if (mounted) setState(() => _scenarioTitle = 'سناریوی اتاق');
    }
  }

  Future<void> _startOnlineGame() async {
    if (_starting || _token == null) return;
    setState(() => _starting = true);
    try {
      final response = await http.post(
        Uri.parse('$_apiBase/api/v1/rooms/${Uri.encodeComponent(widget.roomId)}/start'),
        headers: {'Authorization': 'Bearer $_token', 'Content-Type': 'application/json'},
        body: jsonEncode(const <String, dynamic>{}),
      ).timeout(const Duration(seconds: 15));
      final body = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = body is Map ? body['error'] : null;
        throw Exception(error is Map ? error['message'] : 'شروع بازی ناموفق بود.');
      }
      if (!mounted) return;
      context.go("/game/${widget.roomId}");
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lobbyRealtimeProvider);
    final controller = ref.read(lobbyRealtimeProvider.notifier);

    return Scaffold(
      backgroundColor: RadicalTheme.ink,
      appBar: AppBar(
        backgroundColor: RadicalTheme.panel,
        title: Text('لابی — ${widget.roomId}'),
        actions: [
          _StatusBadge(status: state.status),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: RadicalTheme.panel3,
            child: Text(
              'سناریو: $_scenarioTitle${_roomCapacity == null ? '' : ' • ظرفیت: $_roomCapacity نفر'}',
              style: const TextStyle(color: RadicalTheme.goldBright, fontWeight: FontWeight.bold),
            ),
          ),
          if (state.error != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              color: Colors.red.shade900,
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.error!,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => controller.clearError(),
                  ),
                ],
              ),
            ),
          Expanded(
            child: state.players.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(color: RadicalTheme.gold),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: state.players.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _PlayerTile(
                      player: state.players[i],
                      isMe: state.players[i].id == state.myId,
                    ),
                  ),
          ),
          _BottomBar(
            state: state,
            onReady: () => controller.toggleReady(),
            onStart: _starting || _token == null ? null : _startOnlineGame,
            onLeave: () {
              controller.leave();
              Navigator.of(context).maybePop();
            },
          ),
        ],
      ),
    );
  }
}
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final LobbyConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (status) {
      LobbyConnectionStatus.connected => Colors.green,
      LobbyConnectionStatus.connecting => Colors.orange,
      LobbyConnectionStatus.reconnecting => Colors.orange,
      LobbyConnectionStatus.error => Colors.red,
      LobbyConnectionStatus.disconnected => Colors.grey,
    };
    final String label = switch (status) {
      LobbyConnectionStatus.connected => 'متصل',
      LobbyConnectionStatus.connecting => 'اتصال...',
      LobbyConnectionStatus.reconnecting => 'اتصال مجدد...',
      LobbyConnectionStatus.error => 'خطا',
      LobbyConnectionStatus.disconnected => 'قطع',
    };

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ],
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  const _PlayerTile({
    required this.player,
    required this.isMe,
  });

  final LobbyPlayerRT player;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMe ? RadicalTheme.panel3 : RadicalTheme.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: player.ready ? Colors.green : RadicalTheme.line,
          width: player.ready ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: RadicalTheme.violet,
            child: Text(
              player.name.isNotEmpty ? player.name.characters.first : '?',
              style: const TextStyle(color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        player.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (player.isHost) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.star, color: RadicalTheme.gold, size: 16),
                    ],
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      const Text('(من)',
                          style: TextStyle(
                              color: RadicalTheme.smoke, fontSize: 12)),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'صندلی ${player.seat + 1}',
                  style: const TextStyle(color: RadicalTheme.smoke, fontSize: 12),
                ),
              ],
            ),
          ),
          if (player.ready)
            const Icon(Icons.check_circle, color: Colors.green)
          else
            const Icon(Icons.hourglass_empty, color: RadicalTheme.smoke),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.state,
    required this.onReady,
    required this.onStart,
    required this.onLeave,
  });

  final LobbyRealtimeState state;
  final VoidCallback onReady;
  final VoidCallback? onStart;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final canStart = state.isHost && state.allReady;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: Colors.red,
        border: Border(top: BorderSide(color: Colors.yellow, width: 3)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            TextButton.icon(
              onPressed: onLeave,
              icon: const Icon(Icons.exit_to_app, color: RadicalTheme.smoke),
              label: const Text('خروج',
                  style: TextStyle(color: RadicalTheme.smoke)),
            ),
            const Spacer(),
            Text(
              '${state.readyCount}/${state.players.length}',
              style: const TextStyle(color: RadicalTheme.smoke),
            ),
            const SizedBox(width: 12),
            if (state.isHost)
              ElevatedButton.icon(
                onPressed: canStart ? onStart : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('شروع بازی'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: RadicalTheme.gold,
                  foregroundColor: Colors.black,
                ),
              )
            else
              ElevatedButton.icon(
                onPressed: onReady,
                icon: Icon(state.amReady ? Icons.cancel : Icons.check),
                label: Text(state.amReady ? 'لغو آماده' : 'آماده'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: state.amReady
                      ? Colors.red.shade700
                      : Colors.green.shade700,
                  foregroundColor: Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
