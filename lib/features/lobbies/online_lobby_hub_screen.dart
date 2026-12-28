import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../../core/theme/radical_theme.dart';
import '../ranking/ranking_screen.dart';
import '../../router/app_router.dart';

const _apiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: String.fromEnvironment('MAFIA_API_BASE_URL', defaultValue: 'https://api.yh-avid.ir'),
);

class OnlineLobbyHubScreen extends StatefulWidget {
  const OnlineLobbyHubScreen({super.key});

  @override
  State<OnlineLobbyHubScreen> createState() => _OnlineLobbyHubScreenState();
}

class _OnlineLobbyHubScreenState extends State<OnlineLobbyHubScreen> {
  final _roomCode = TextEditingController();
  bool _busy = false;
  bool _ranked = false;
  String? _error;
  List<Map<String, dynamic>> _rooms = const [];

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  @override
  void dispose() {
    _roomCode.dispose();
    super.dispose();
  }

  Future<String> _token() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('mafia_radical_access_token');
    if (token == null || token.isEmpty) {
      throw Exception('نشست ورود پیدا نشد؛ لطفاً دوباره وارد حساب شوید.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final token = await _token();
    final uri = Uri.parse('$_apiBase$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
    };
    final response = method == 'GET'
        ? await http.get(uri, headers: headers).timeout(const Duration(seconds: 15))
        : await http.post(uri, headers: headers, body: jsonEncode(body ?? const {})).timeout(const Duration(seconds: 15));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded is Map ? decoded['error'] : null;
      throw Exception(error is Map ? (error['message'] ?? 'درخواست ناموفق بود.') : 'خطای سرور: HTTP ${response.statusCode}');
    }
    if (decoded is! Map<String, dynamic>) throw Exception('پاسخ سرور معتبر نیست.');
    return decoded;
  }

  Future<void> _loadRooms() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final data = await _request('GET', '/api/v1/rooms');
      final list = data['rooms'];
      if (list is! List) throw Exception('فهرست اتاق‌ها معتبر نیست.');
      if (mounted) setState(() => _rooms = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createRoom() async {
    await _run(() async {
      final data = await _request('POST', '/api/v1/rooms', body: {
        'mode': _ranked ? 'ranked' : 'friendly',
        'maxPlayers': _ranked ? 10 : 20,
      });
      final room = data['room'];
      if (room is! Map || room['code'] is! String) throw Exception('سرور کد اتاق برنگرداند.');
      await _openRoom(room['code'] as String);
    });
  }

  Future<void> _joinRoom() async {
    final code = _roomCode.text.trim().toUpperCase();
    if (code.isEmpty) return;
    await _run(() async {
      final data = await _request('POST', '/api/v1/rooms/join', body: {'code': code});
      final room = data['room'];
      final actualCode = room is Map ? room['code'] : null;
      if (actualCode is! String) throw Exception('سرور اطلاعات اتاق را برنگرداند.');
      await _openRoom(actualCode);
    });
  }

  Future<void> _openRoom(String code) async {
    if (!mounted) return;
    context.go(RadicalRoutes.lobbyPath(code));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try { await action(); }
    catch (e) { if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: RadicalTheme.ink,
        appBar: AppBar(
          title: const Text('بازی آنلاین'),
          backgroundColor: RadicalTheme.panel,
          actions: [
            IconButton(
              tooltip: 'جدول امتیازها',
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const RankingScreen(),
                        ),
                      ),
              icon: const Icon(Icons.leaderboard),
            ),
            IconButton(onPressed: _busy ? null : _loadRooms, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: RadicalTheme.glass(accent: true),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('اتصال به سرور Mafia Radical', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                const SizedBox(height: 8),
                const Text('اتاق‌ها از سرور دریافت می‌شوند و بازیکنان با گوشی‌های جداگانه متصل می‌شوند.', style: TextStyle(color: RadicalTheme.smoke)),
                const SizedBox(height: 14),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('دوستانه')),
                    ButtonSegment(value: true, label: Text('امتیازی • ۱۰ نفر')),
                  ],
                  selected: {_ranked},
                  onSelectionChanged: _busy
                      ? null
                      : (selection) => setState(() => _ranked = selection.single),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _createRoom,
                  icon: const Icon(Icons.add),
                  label: Text(_ranked ? 'ساخت اتاق امتیازی' : 'ساخت اتاق دوستانه'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _roomCode,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z2-9]')), LengthLimitingTextInputFormatter(6)],
                  decoration: const InputDecoration(labelText: 'کد اتاق', hintText: 'مثلاً A2BC34'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _joinRoom,
                  icon: const Icon(Icons.login),
                  label: const Text('پیوستن به اتاق'),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            const Text('اتاق‌های در انتظار', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_busy) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
            if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
            if (!_busy && _rooms.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('اتاق فعالی پیدا نشد. می‌توانی اتاق جدید بسازی.', style: TextStyle(color: RadicalTheme.smoke))),
            for (final room in _rooms) Card(
              color: RadicalTheme.panel,
              child: ListTile(
                title: Text('اتاق ${room['code'] ?? '—'}'),
                subtitle: Text(
                  '${room['mode'] == 'ranked' ? 'امتیازی' : 'دوستانه'} • '
                  '${room['playerCount'] ?? 0} / ${room['maxPlayers'] ?? 0} بازیکن • '
                  'میزبان: ${room['ownerName'] ?? '—'}',
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: _busy ? null : () { _roomCode.text = (room['code'] ?? '').toString(); _joinRoom(); },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
