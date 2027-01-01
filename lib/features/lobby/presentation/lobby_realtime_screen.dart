import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

import '../domain/lobby_realtime_state.dart';
import '../providers/lobby_realtime_provider.dart';

const _apiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: String.fromEnvironment(
    'MAFIA_API_BASE_URL',
    defaultValue: 'https://api.yh-avid.ir',
  ),
);

const _gold = Color(0xFFD9A84E);
const _goldBright = Color(0xFFF1CB7E);
const _borderGold = Color(0x99D9A84E);
const _panelColor = Color(0xE60B0B0F);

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

  bool _chatOpen = true;
  bool _emojiOpen = true;
  int _emojiTab = 0;
  bool _micOn = false;
  bool _locked = false;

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
        Uri.parse(
            '$_apiBase/api/v1/rooms/${Uri.encodeComponent(widget.roomId)}/state'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) return;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['room'] is! Map || !mounted) return;
      final room = decoded['room'] as Map;
      final id = room['scenarioId']?.toString() ?? 'classic';
      setState(() => _scenarioTitle = _scenarioTitles[id] ?? id);
    } catch (_) {}
  }

  Future<void> _startOnlineGame() async {
    if (_starting || _token == null) return;
    setState(() => _starting = true);
    try {
      final response = await http.post(
        Uri.parse(
            '$_apiBase/api/v1/rooms/${Uri.encodeComponent(widget.roomId)}/start'),
        headers: {
          'Authorization': 'Bearer $_token',
          'Content-Type': 'application/json',
        },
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

  Future<void> _copyRoomCode() async {
    await Clipboard.setData(ClipboardData(text: widget.roomId));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('کد لابی کپی شد'), duration: Duration(seconds: 1)),
    );
  }

  void _showSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF121214),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('تنظیمات بازی',
                  style: TextStyle(
                      color: _goldBright,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              _settingRow('سناریو', _scenarioTitle),
              _settingRow('نقش‌ها', 'پیش‌فرض'),
              _settingRow('زمان روز', '۱۲۰ ثانیه'),
              _settingRow('زمان شب', '۶۰ ثانیه'),
              _settingRow('ویس چت', 'فعال'),
              const SizedBox(height: 8),
              const Text('تنظیمات از میزبان اتاق دریافت می‌شود.',
                  style: TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _settingRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            Expanded(
                child: Text(label,
                    style: const TextStyle(color: Colors.white60, fontSize: 12))),
            Text(value,
                textAlign: TextAlign.end,
                style: const TextStyle(color: _goldBright, fontSize: 12)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lobbyRealtimeProvider);
    final controller = ref.read(lobbyRealtimeProvider.notifier);

    final mq = MediaQuery.of(context);
    final safeBottom = mq.padding.bottom;
    final screenW = mq.size.width;
    final screenH = mq.size.height;
    final panelW = ((screenW - 36) / 2).clamp(140.0, 280.0).toDouble();
    final panelH = (screenH * 0.30).clamp(200.0, 300.0).toDouble();
    const bottomBarH = 76.0;
    final anyOpen = _chatOpen || _emojiOpen;
    final baseBottom = safeBottom + bottomBarH;

    ref.listen<int>(
      lobbyRealtimeProvider.select((s) => s.chatMessages.length),
      (prev, next) {
        if (next > (prev ?? 0)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_chatScroll.hasClients) {
              _chatScroll.animateTo(
                _chatScroll.position.maxScrollExtent,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
              );
            }
          });
        }
      },
    );

    LobbyPlayerRT? host;
    for (final p in state.players) {
      if (p.isHost) {
        host = p;
        break;
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFF07060A),
      body: Stack(
        children: [
          const Positioned.fill(child: _LobbyBackground()),
          SafeArea(
            child: Column(
              children: [
                _TopBar(
                  roomCode: widget.roomId,
                  host: host,
                  locked: _locked,
                  onExit: () {
                    controller.leave();
                    Navigator.of(context).maybePop();
                  },
                  onCopyCode: _copyRoomCode,
                  onToggleLock: () => setState(() => _locked = !_locked),
                  onOpenSettings: _showSettingsSheet,
                ),
                Expanded(child: _RoundTable(state: state)),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  height: anyOpen ? panelH : 0,
                  child: anyOpen
                      ? Stack(
                          children: [
                            if (_chatOpen)
                              Positioned(
                                left: 12,
                                bottom: 0,
                                child: _ChatPanel(
                                  width: panelW,
                                  height: panelH,
                                  messages: state.chatMessages,
                                  controller: _chatController,
                                  scroll: _chatScroll,
                                  onSend: _sendChat,
                                ),
                              ),
                            if (_emojiOpen)
                              Positioned(
                                right: 12,
                                bottom: 0,
                                child: _EmojiPanel(
                                  width: panelW,
                                  height: panelH,
                                  tab: _emojiTab,
                                  onTabChanged: (t) =>
                                      setState(() => _emojiTab = t),
                                  onSendEmoji: (e) => controller.sendChat(e),
                                ),
                              ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
                _BottomBar(
                  isHost: state.isHost,
                  amReady: state.amReady,
                  allReady: state.allReady,
                  starting: _starting,
                  micOn: _micOn,
                  onMic: () => setState(() => _micOn = !_micOn),
                  onStart: _token == null || _starting ? null : _startOnlineGame,
                  onReady: controller.toggleReady,
                ),
              ],
            ),
          ),
          Positioned(
            left: _chatOpen ? (12 + panelW - 34) : 12,
            bottom: baseBottom + (_chatOpen ? panelH - 22 : 8),
            child: _CircleIconButton(
              icon: Icons.chat_bubble_outline,
              active: _chatOpen,
              size: 44,
              onTap: () => setState(() => _chatOpen = !_chatOpen),
            ),
          ),
          Positioned(
            right: _emojiOpen ? (12 + panelW - 34) : 12,
            bottom: baseBottom + (_emojiOpen ? panelH - 22 : 8),
            child: _CircleIconButton(
              icon: Icons.emoji_emotions_outlined,
              active: _emojiOpen,
              size: 44,
              onTap: () => setState(() => _emojiOpen = !_emojiOpen),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Background ----------

class _LobbyBackground extends StatelessWidget {
  const _LobbyBackground();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.1),
              radius: 1.15,
              colors: [Color(0xFF2A1730), Color(0xFF0E0714), Color(0xFF050407)],
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 300,
          child: Opacity(
            opacity: 0.7,
            child: CustomPaint(painter: _CityLightsPainter()),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 0.95,
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.75),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CityLightsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(42);
    final paints = [
      Paint()..color = const Color(0xFF7B4BFF).withValues(alpha: 0.35),
      Paint()..color = const Color(0xFF4B8BFF).withValues(alpha: 0.30),
      Paint()..color = const Color(0xFFFFB74B).withValues(alpha: 0.30),
      Paint()..color = const Color(0xFFB84BFF).withValues(alpha: 0.25),
    ];
    for (var i = 0; i < 70; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height * 0.85;
      final r = 1.5 + rnd.nextDouble() * 4;
      canvas.drawCircle(Offset(x, y), r, paints[rnd.nextInt(paints.length)]);
    }
    for (var i = 0; i < 9; i++) {
      final x = (i / 9) * size.width + rnd.nextDouble() * 10;
      final h = size.height * (0.3 + rnd.nextDouble() * 0.6);
      canvas.drawRect(
        Rect.fromLTWH(x, size.height - h, 18 + rnd.nextDouble() * 22, h),
        Paint()..color = const Color(0xFF120B1C).withValues(alpha: 0.6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------- Top bar ----------

class _TopBar extends StatelessWidget {
  final String roomCode;
  final LobbyPlayerRT? host;
  final bool locked;
  final VoidCallback onExit;
  final VoidCallback onCopyCode;
  final VoidCallback onToggleLock;
  final VoidCallback onOpenSettings;

  const _TopBar({
    required this.roomCode,
    required this.host,
    required this.locked,
    required this.onExit,
    required this.onCopyCode,
    required this.onToggleLock,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      child: Stack(
        children: [
          Positioned(
            left: 6,
            top: 0,
            bottom: 0,
            child: Row(
              textDirection: TextDirection.ltr,
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: onExit,
                  icon: const Icon(Icons.arrow_back, color: _goldBright),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('لابی دوستانه',
                        style: TextStyle(
                            color: _goldBright,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Row(
                      textDirection: TextDirection.ltr,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('کد لابی: $roomCode',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11)),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: onCopyCode,
                          child: const Icon(Icons.copy, size: 14, color: _gold),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Center(child: _HostBadge(host: host)),
          ),
          Positioned(
            right: 12,
            top: 0,
            bottom: 0,
            child: Row(
              textDirection: TextDirection.ltr,
              mainAxisSize: MainAxisSize.min,
              children: [
                _SquareIconButton(
                  icon: locked ? Icons.lock : Icons.lock_open,
                  onTap: onToggleLock,
                ),
                const SizedBox(width: 8),
                _SquareIconButton(icon: Icons.settings, onTap: onOpenSettings),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HostBadge extends StatelessWidget {
  final LobbyPlayerRT? host;
  const _HostBadge({this.host});

  @override
  Widget build(BuildContext context) {
    final name = host?.name ?? 'سازنده لابی';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xD90E0E12),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: _borderGold, width: 1.2),
      ),
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _goldBright, width: 2),
                ),
                child: ClipOval(child: _avatar(host?.avatarUrl, name, 34)),
              ),
              const Positioned(
                top: -6,
                right: -4,
                child: Text('👑', style: TextStyle(fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
              const Text('سازنده لابی',
                  style: TextStyle(color: _gold, fontSize: 9)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _SquareIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xCC0E0E12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _borderGold, width: 1.2),
          ),
          child: Icon(icon, color: _goldBright, size: 20),
        ),
      );
}

// ---------- Round table ----------

class _RoundTable extends StatelessWidget {
  final LobbyRealtimeState state;
  const _RoundTable({required this.state});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final h = c.maxHeight;
      final cx = w / 2;
      final cy = h * 0.54;
      final rx = (w * 0.37).clamp(60.0, 230.0);
      final ry = (h * 0.36).clamp(60.0, 220.0);
      final tableW = (w * 0.72).clamp(200.0, 480.0);
      final tableH = (tableW * 0.50).clamp(100.0, 240.0);

      final bySeat = <int, LobbyPlayerRT>{};
      for (final p in state.players) {
        if (p.seat >= 0 && p.seat < 10 && !bySeat.containsKey(p.seat)) {
          bySeat[p.seat] = p;
        }
      }
      for (final p in state.players) {
        if (bySeat.containsValue(p)) continue;
        for (var i = 0; i < 10; i++) {
          if (!bySeat.containsKey(i)) {
            bySeat[i] = p;
            break;
          }
        }
      }

      const seatW = 68.0;
      const seatH = 76.0;
      final seats = <Widget>[];

      for (var i = 0; i < 10; i++) {
        final angle = -math.pi / 2 + (i * 2 * math.pi / 10);
        final sx = cx + rx * math.cos(angle);
        final sy = cy + ry * math.sin(angle);
        final left = (sx - seatW / 2)
            .clamp(0.0, math.max(0.0, w - seatW))
            .toDouble();
        final top = (sy - seatH / 2)
            .clamp(0.0, math.max(0.0, h - seatH))
            .toDouble();
        seats.add(
          Positioned(
            left: left,
            top: top,
            child: _SeatWidget(index: i, player: bySeat[i]),
          ),
        );
      }

      return Stack(
        children: [
          Positioned(
            left: cx - tableW / 2,
            top: cy - tableH / 2,
            child: _TableGraphic(width: tableW, height: tableH),
          ),
          ...seats,
        ],
      );
    });
  }
}

class _TableGraphic extends StatelessWidget {
  final double width, height;
  const _TableGraphic({required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.all(Radius.elliptical(width / 2, height / 2)),
        gradient: const RadialGradient(
          colors: [Color(0xFF7A4322), Color(0xFF2B150B)],
        ),
        border: Border.all(color: const Color(0xFFC99A4A), width: 4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.75),
            blurRadius: 30,
            spreadRadius: 8,
          ),
        ],
      ),
      child: const Center(
        child: Text(
          'MAFIA\nRADICAL',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFFB8874A),
            fontSize: 22,
            fontWeight: FontWeight.w900,
            letterSpacing: 3,
            height: 1.05,
          ),
        ),
      ),
    );
  }
}

class _SeatWidget extends StatelessWidget {
  final int index;
  final LobbyPlayerRT? player;
  const _SeatWidget({required this.index, this.player});

  @override
  Widget build(BuildContext context) {
    final p = player;
    final ready = p?.ready ?? false;
    final statusColor = p == null
        ? const Color(0xFFE04B4B)
        : (ready ? const Color(0xFF4CD964) : const Color(0xFFE04B4B));

    return SizedBox(
      width: 68,
      height: 76,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 10,
            left: 8,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _goldBright, width: 2.5),
                boxShadow: const [
                  BoxShadow(
                      color: Colors.black87,
                      blurRadius: 8,
                      offset: Offset(0, 2)),
                ],
              ),
              child: ClipOval(
                child: p == null
                    ? Container(
                        color: const Color(0xFF1B1B20),
                        child: const Icon(Icons.person_outline,
                            color: Color(0xFF5A5A63), size: 30),
                      )
                    : _avatar(p.avatarUrl, p.name, 52),
              ),
            ),
          ),
          Positioned(
            top: 2,
            left: 0,
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF121214),
                shape: BoxShape.circle,
                border: Border.all(color: _gold, width: 1.6),
              ),
              child: Text('${index + 1}',
                  style: const TextStyle(
                      color: _goldBright,
                      fontSize: 10,
                      fontWeight: FontWeight.bold)),
            ),
          ),
          Positioned(
            top: 54,
            left: 28,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF0B0B0E), width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Chat panel ----------

class _ChatPanel extends StatelessWidget {
  final double width, height;
  final List<LobbyChatMessage> messages;
  final TextEditingController controller;
  final ScrollController scroll;
  final VoidCallback onSend;

  const _ChatPanel({
    required this.width,
    required this.height,
    required this.messages,
    required this.controller,
    required this.scroll,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderGold, width: 1.2),
      ),
      child: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? const Center(
                    child: Text('هنوز پیامی نیست',
                        style: TextStyle(color: Colors.white38, fontSize: 12)),
                  )
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
                    itemCount: messages.length,
                    itemBuilder: (_, i) => _ChatBubble(msg: messages[i]),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF151518),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _borderGold, width: 1),
              ),
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onSend(),
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                      decoration: const InputDecoration(
                        hintText: 'پیام خود را بنویسید...',
                        hintStyle:
                            TextStyle(color: Colors.white38, fontSize: 11),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onSend,
                    child: const Icon(Icons.send, color: _goldBright, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final LobbyChatMessage msg;
  const _ChatBubble({required this.msg});

  @override
  Widget build(BuildContext context) {
    final color = msg.isHost ? _goldBright : _senderColor(msg.sender);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: _gold.withValues(alpha: 0.6), width: 1.5),
            ),
            child: ClipOval(child: _avatar(msg.avatarUrl, msg.sender, 32)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    Flexible(
                      child: Text(
                        msg.sender,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (msg.isHost) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1A12),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                              color: _gold.withValues(alpha: 0.5)),
                        ),
                        child: const Text('سازنده',
                            style: TextStyle(color: _gold, fontSize: 8)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(msg.text,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 12, height: 1.2)),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Text(_fmtTime(msg.time),
              style: const TextStyle(color: Colors.white38, fontSize: 9)),
        ],
      ),
    );
  }
}

// ---------- Emoji panel ----------

class _EmojiPanel extends StatelessWidget {
  final double width, height;
  final int tab;
  final ValueChanged<int> onTabChanged;
  final ValueChanged<String> onSendEmoji;

  const _EmojiPanel({
    required this.width,
    required this.height,
    required this.tab,
    required this.onTabChanged,
    required this.onSendEmoji,
  });

  static const _emojis = [
    '😂', '😭', '😍', '😎', '😡',
    '😱', '🤔', '😊', '👍', '👎',
    '❤️', '💔', '🔥', '👏', '💯',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderGold, width: 1.2),
      ),
      child: Column(
        children: [
          Container(
            height: 38,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: _gold.withValues(alpha: 0.25)),
              ),
            ),
            child: Row(
              textDirection: TextDirection.ltr,
              children: [
                _EmojiTab(
                  icon: Icons.emoji_emotions_outlined,
                  active: tab == 0,
                  onTap: () => onTabChanged(0),
                ),
                _EmojiTab(
                  icon: Icons.sentiment_satisfied_alt,
                  active: tab == 1,
                  onTap: () => onTabChanged(1),
                ),
                _EmojiTab(
                  icon: Icons.gif_box_outlined,
                  active: tab == 2,
                  onTap: () => onTabChanged(2),
                ),
              ],
            ),
          ),
          Expanded(
            child: tab == 0
                ? GridView.count(
                    crossAxisCount: 5,
                    padding: const EdgeInsets.all(8),
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    children: [
                      for (final e in _emojis)
                        InkWell(
                          onTap: () => onSendEmoji(e),
                          borderRadius: BorderRadius.circular(8),
                          child: Center(
                            child: Text(e,
                                style: const TextStyle(fontSize: 24)),
                          ),
                        ),
                    ],
                  )
                : tab == 1
                    ? const Center(
                        child: Text('استیکرها به‌زودی',
                            style: TextStyle(
                                color: Colors.white38, fontSize: 12)),
                      )
                    : const Center(
                        child: Text('GIF به‌زودی',
                            style: TextStyle(
                                color: Colors.white38, fontSize: 12)),
                      ),
          ),
        ],
      ),
    );
  }
}

class _EmojiTab extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _EmojiTab({
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: active ? _goldBright : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Icon(icon,
                color: active ? _goldBright : Colors.white38, size: 20),
          ),
        ),
      );
}

// ---------- Bottom bar ----------

class _BottomBar extends StatelessWidget {
  final bool isHost, amReady, allReady, starting, micOn;
  final VoidCallback? onStart;
  final VoidCallback onReady;
  final VoidCallback onMic;

  const _BottomBar({
    required this.isHost,
    required this.amReady,
    required this.allReady,
    required this.starting,
    required this.micOn,
    required this.onStart,
    required this.onReady,
    required this.onMic,
  });

  @override
  Widget build(BuildContext context) {
    final hostEnabled = isHost && allReady && !starting && onStart != null;
    return SizedBox(
      height: 76,
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          const SizedBox(width: 12),
          _CircleIconButton(
            icon: micOn ? Icons.mic : Icons.mic_none,
            active: micOn,
            size: 46,
            onTap: onMic,
          ),
          const Spacer(),
          _StartButton(
            isHost: isHost,
            amReady: amReady,
            allReady: allReady,
            starting: starting,
            enabled: isHost ? hostEnabled : true,
            onTap: isHost ? (hostEnabled ? onStart : null) : onReady,
          ),
          const Spacer(),
          const SizedBox(width: 58),
        ],
      ),
    );
  }
}

class _StartButton extends StatelessWidget {
  final bool isHost, amReady, allReady, starting, enabled;
  final VoidCallback? onTap;

  const _StartButton({
    required this.isHost,
    required this.amReady,
    required this.allReady,
    required this.starting,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    late String label;
    late List<Color> colors;
    late Color textColor;

    if (isHost) {
      if (starting) {
        label = 'در حال شروع...';
      } else if (!allReady) {
        label = 'در انتظار آمادگی';
      } else {
        label = 'شروع بازی';
      }
      colors = enabled
          ? const [Color(0xFFF6D48C), Color(0xFFC98E33)]
          : const [Color(0xFF4A3B22), Color(0xFF342816)];
      textColor = enabled ? const Color(0xFF2A1A05) : Colors.white38;
    } else {
      label = amReady ? 'لغو آمادگی' : 'آماده‌ام';
      colors = amReady
          ? const [Color(0xFFC24A4A), Color(0xFF7A2020)]
          : const [Color(0xFF58A862), Color(0xFF2E6E38)];
      textColor = Colors.white;
    }

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 210,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(colors: colors),
          border: Border.all(
            color: _goldBright.withValues(alpha: enabled ? 0.9 : 0.35),
            width: 1.2,
          ),
          boxShadow: enabled
              ? [BoxShadow(color: _gold.withValues(alpha: 0.35), blurRadius: 16)]
              : null,
        ),
        child: Text(label,
            style: TextStyle(
                color: textColor, fontSize: 16, fontWeight: FontWeight.bold)),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final bool active;
  final double size;
  final VoidCallback onTap;

  const _CircleIconButton({
    required this.icon,
    required this.active,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? const Color(0xCC1E180E) : const Color(0xCC0E0E12),
          border: Border.all(color: _goldBright, width: 1.8),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 8),
          ],
        ),
        child: Icon(icon,
            color: active ? _goldBright : _gold, size: size * 0.48),
      ),
    );
  }
}

// ---------- Helpers ----------

Widget _avatar(String? url, String name, double size) {
  if (url != null && url.startsWith('http')) {
    return Image.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => _initialAvatar(name, size),
    );
  }
  return _initialAvatar(name, size);
}

Widget _initialAvatar(String name, double size) => Container(
      color: const Color(0xFF2A2118),
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '?' : name.characters.first,
        style: TextStyle(
          color: const Color(0xFFE2C18B),
          fontSize: size * 0.4,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

Color _senderColor(String name) {
  const palette = [
    Color(0xFFE05A5A),
    Color(0xFF6DCF6D),
    Color(0xFF6DA9E0),
    Color(0xFFC58BE0),
    Color(0xFFE0A46D),
    Color(0xFF6DD6CF),
  ];
  return palette[name.hashCode.abs() % palette.length];
}

String _fmtTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';