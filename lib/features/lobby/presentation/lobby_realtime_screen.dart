import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

import '../../../core/theme/radical_theme.dart';
import '../domain/lobby_realtime_state.dart';
import '../providers/lobby_realtime_provider.dart';

const _apiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: String.fromEnvironment(
    'MAFIA_API_BASE_URL',
    defaultValue: 'https://api.yh-avid.ir',
  ),
);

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

class _LobbyRealtimeScreenState extends ConsumerState<LobbyRealtimeScreen> {
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScroll = ScrollController();
  String? _token;
  bool _starting = false;
  String _scenarioTitle = 'کلاسیک';

  static const _scenarioTitles = <String, String>{
    'classic': 'کلاسیک',
    'jack': 'جک',
    'joker': 'جوکر',
    'prosecutor': 'دادستان',
    'zombie_20': 'زامبی ۲۰ نفره',
    'hunter_15_20': 'شکارچی',
    'royal_betrayal_12': 'پادشاهی خیانت',
    'serial_killer': 'قاتل مستقل',
    'godfather': 'پدرخوانده',
    'guardian': 'محافظ',
    'mayor': 'شهردار',
    'sniper': 'تک‌تیرانداز',
    'psychologist': 'روانشناس',
    'duel': 'دوئل',
    'investigator_10': 'بازپرس',
    'commando_10': 'تکاور',
    'negotiator_10': 'مذاکره',
    'custom': 'سناریوی دست‌ساز',
  };

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _chatController.dispose();
    _chatScroll.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('mafia_radical_access_token');
    final playerId = prefs.getString('mafia_radical_player_id');
    if (!mounted) return;
    if (token == null || token.isEmpty || playerId == null || playerId.isEmpty) {
      return;
    }
    _token = token;
    await _loadRoomDetails(token);
    if (!mounted) return;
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
      if (decoded is! Map || decoded['room'] is! Map || !mounted) return;
      final room = decoded['room'] as Map;
      final id = room['scenarioId']?.toString() ?? 'classic';
      setState(() => _scenarioTitle = _scenarioTitles[id] ?? id);
    } catch (_) {
      // The live room snapshot remains authoritative; keep the default title.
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
      if (mounted) context.go('/game/${widget.roomId}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _sendChat() {
    final text = _chatController.text.trim();
    if (text.isEmpty) return;
    ref.read(lobbyRealtimeProvider.notifier).sendChat(text);
    _chatController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lobbyRealtimeProvider);
    final controller = ref.read(lobbyRealtimeProvider.notifier);
    final isWide = MediaQuery.sizeOf(context).width >= 700;

    return Scaffold(
      backgroundColor: const Color(0xFF080909),
      body: SafeArea(
        child: Column(
          children: [
            _LobbyHeader(
              roomCode: widget.roomId,
              status: state.status,
              readyCount: state.readyCount,
              playerCount: state.players.length,
              onExit: () {
                controller.leave();
                Navigator.of(context).maybePop();
              },
            ),
            Expanded(
              child: isWide
                  ? Row(
                      children: [
                        SizedBox(width: 190, child: _SettingsPanel(scenario: _scenarioTitle)),
                        Expanded(child: _RoundTable(state: state)),
                      ],
                    )
                  : _RoundTable(state: state),
            ),
            _LobbyBottom(
              state: state,
              chatController: _chatController,
              chatScroll: _chatScroll,
              onSend: _sendChat,
              onReady: controller.toggleReady,
              onStart: _starting || _token == null ? null : _startOnlineGame,
            ),
          ],
        ),
      ),
    );
  }
}

class _LobbyHeader extends StatelessWidget {
  const _LobbyHeader({
    required this.roomCode,
    required this.status,
    required this.readyCount,
    required this.playerCount,
    required this.onExit,
  });

  final String roomCode;
  final LobbyConnectionStatus status;
  final int readyCount;
  final int playerCount;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final connected = status == LobbyConnectionStatus.connected;
    final color = connected ? const Color(0xFF48B85B) : const Color(0xFFE0A33C);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xF0141515),
        border: Border(bottom: BorderSide(color: Color(0xFF765222))),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onExit,
            icon: const Icon(Icons.arrow_back, color: Color(0xFFE8C17B)),
          ),
          const SizedBox(width: 4),
          const Expanded(
            child: Text('لابی دوستانه',
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('کد لابی: $roomCode',
                style: const TextStyle(color: Color(0xFFD8C18F), fontSize: 12)),
              Text(connected ? 'در انتظار شروع بازی' : _statusText(status),
                style: TextStyle(color: color, fontSize: 11)),
            ],
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF8C6936)),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text('$playerCount / 10',
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  static String _statusText(LobbyConnectionStatus status) => switch (status) {
    LobbyConnectionStatus.connecting => 'در حال اتصال...',
    LobbyConnectionStatus.reconnecting => 'اتصال مجدد...',
    LobbyConnectionStatus.error => 'خطای اتصال',
    LobbyConnectionStatus.disconnected => 'قطع اتصال',
    LobbyConnectionStatus.connected => 'متصل',
  };
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.scenario});
  final String scenario;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xE5101111),
        border: Border.all(color: const Color(0xFF604A2C)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('تنظیمات بازی', style: TextStyle(color: Color(0xFFE7C17C), fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          _SettingLine(label: 'سناریو', value: scenario),
          _SettingLine(label: 'نقش‌ها', value: 'پیش‌فرض'),
          const _SettingLine(label: 'زمان روز', value: '۱۲۰ ثانیه'),
          const _SettingLine(label: 'زمان شب', value: '۶۰ ثانیه'),
          const _SettingLine(label: 'ویس چت', value: 'فعال'),
          const Spacer(),
          const Text('تنظیمات از میزبان اتاق دریافت می‌شود.',
            style: TextStyle(color: Colors.white54, fontSize: 11)),
        ],
      ),
    );
  }
}

class _SettingLine extends StatelessWidget {
  const _SettingLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12))),
        Flexible(child: Text(value, textAlign: TextAlign.end,
          style: const TextStyle(color: Color(0xFFE0BB77), fontSize: 12))),
      ],
    ),
  );
}

class _RoundTable extends StatelessWidget {
  const _RoundTable({required this.state});
  final LobbyRealtimeState state;

  static const _gold = Color(0xFFD4A34E);
  static const _seatAngles = <double>[
    -1.5708, -0.9425, -0.3142, 0.3142, 0.9425,
    1.5708, 2.1991, 2.8274, 3.4558, 4.0841,
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final diameter = (width < height ? width : height) * 0.52;
      final center = Offset(width / 2, height / 2);
      final radiusX = (width * 0.39).clamp(75.0, 260.0);
      final radiusY = (height * 0.36).clamp(90.0, 280.0);
      final players = [...state.players]..sort((a, b) => a.seat.compareTo(b.seat));

      return Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [const Color(0xFF24180F).withValues(alpha: .72), const Color(0xFF080909)],
                  radius: .9,
                ),
              ),
            ),
          ),
          Container(
            width: diameter,
            height: diameter * .76,
            decoration: BoxDecoration(
              shape: BoxShape.rectangle,
              borderRadius: BorderRadius.circular(180),
              gradient: const RadialGradient(colors: [Color(0xFF5A321D), Color(0xFF1C100B)]),
              border: Border.all(color: _gold.withValues(alpha: .65), width: 5),
              boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 24, spreadRadius: 5)],
            ),
            child: const Center(
              child: Text('MAFIA\nRADICAL',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF9C7040), fontSize: 25, height: 1.0,
                  fontWeight: FontWeight.w900, letterSpacing: 2)),
            ),
          ),
          for (var i = 0; i < players.length && i < 10; i++)
            Positioned(
              left: (center.dx + radiusX * _cos(_seatAngles[i]) - 47).clamp(0.0, width - 94),
              top: (center.dy + radiusY * _sin(_seatAngles[i]) - 50).clamp(0.0, height - 100),
              child: _SeatCard(player: players[i], isMe: players[i].id == state.myId),
            ),
          if (players.isEmpty)
            const Text('در انتظار ورود بازیکنان...',
              style: TextStyle(color: Colors.white70, fontSize: 13)),
          Positioned(
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xE5141110),
                border: Border.all(color: _gold.withValues(alpha: .7)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('جایگاه گرداننده • آماده: ${state.readyCount}/${state.players.length}',
                style: const TextStyle(color: Color(0xFFE0BB77), fontSize: 12)),
            ),
          ),
        ],
      );
    });
  }

  static double _cos(double x) => _sin(x + 1.57079632679);
  static double _sin(double x) {
    // The seat layout only uses fixed angles; dart:math is intentionally avoided
    // here by a compact lookup-compatible approximation through the standard math.
    return _trig(x, sine: true);
  }
  static double _trig(double x, {required bool sine}) {
    // Taylor approximation is accurate enough for the fixed seat positions.
    var y = x;
    while (y > 3.14159265359) { y -= 6.28318530718; }
    while (y < -3.14159265359) { y += 6.28318530718; }
    if (!sine) y += 1.57079632679;
    final y2 = y * y;
    return y * (1 - y2 / 6 + y2 * y2 / 120 - y2 * y2 * y2 / 5040);
  }
}

class _SeatCard extends StatelessWidget {
  const _SeatCard({required this.player, required this.isMe});
  final LobbyPlayerRT player;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD5A653);
    return SizedBox(
      width: 94,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 62,
                height: 62,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: player.ready ? Colors.green : gold, width: 2),
                  boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 8)],
                ),
                child: ClipOval(
                  child: player.avatarUrl != null && player.avatarUrl!.startsWith('http')
                      ? Image.network(player.avatarUrl!, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _AvatarFallback(name: player.name))
                      : _AvatarFallback(name: player.name),
                ),
              ),
              Positioned(
                left: -7,
                top: -4,
                child: CircleAvatar(
                  radius: 13,
                  backgroundColor: const Color(0xFF171717),
                  foregroundColor: gold,
                  child: Text('${player.seat + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
              if (player.isHost)
                const Positioned(right: -5, top: -7,
                  child: Icon(Icons.workspace_premium, color: gold, size: 23)),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            width: 94,
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xED111212),
              border: Border.all(color: gold.withValues(alpha: .35)),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Column(
              children: [
                Text(player.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(player.ready ? 'آماده' : 'در انتظار',
                  style: TextStyle(color: player.ready ? Colors.green : Colors.white54, fontSize: 10)),
                if (isMe)
                  const Text('شما', style: TextStyle(color: gold, fontSize: 9)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF29221B),
    alignment: Alignment.center,
    child: Text(name.isEmpty ? '?' : name.characters.first,
      style: const TextStyle(color: Color(0xFFE2C18B), fontSize: 23, fontWeight: FontWeight.bold)),
  );
}

class _LobbyBottom extends StatelessWidget {
  const _LobbyBottom({
    required this.state,
    required this.chatController,
    required this.chatScroll,
    required this.onSend,
    required this.onReady,
    required this.onStart,
  });

  final LobbyRealtimeState state;
  final TextEditingController chatController;
  final ScrollController chatScroll;
  final VoidCallback onSend;
  final VoidCallback onReady;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final isHost = state.isHost;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xF00D0F0F),
        border: Border(top: BorderSide(color: Color(0xFF74542B))),
      ),
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: const ['😀', '😭', '😍', '😎', '😡', '😱', '👏', '👍', '👎', '❤️', '🔥', '👑']
                    .map((emoji) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 25))),
                    )).toList(),
              ),
            ),
            if (state.chatMessages.isNotEmpty)
              SizedBox(
                height: 76,
                child: ListView.builder(
                  controller: chatScroll,
                  itemCount: state.chatMessages.length,
                  itemBuilder: (_, index) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 5),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(state.chatMessages[index],
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: chatController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'پیام خود را وارد کنید...',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                      filled: true,
                      fillColor: const Color(0xFF171919),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF70542E))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF70542E))),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: onSend,
                  icon: const Icon(Icons.send, color: Color(0xFFE4B65E)),
                ),
                const SizedBox(width: 4),
                if (isHost)
                  ElevatedButton(
                    onPressed: onStart,
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD6A34E), foregroundColor: Colors.black),
                    child: const Text('شروع'),
                  )
                else
                  ElevatedButton(
                    onPressed: onReady,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: state.amReady ? Colors.red.shade800 : Colors.green.shade800,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(state.amReady ? 'لغو آمادگی' : 'آماده‌ام'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
