import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/mafia_api_client.dart';
import '../../core/theme/radical_theme.dart';
import '../../core/utils/fa_digits.dart';
import '../../router/app_router.dart';

const _roleNames = {
  'mafia': 'مافیا',
  'doctor': 'دکتر',
  'detective': 'کارآگاه',
  'citizen': 'شهروند',
};

/// بازی آنلاین: ساخت یا پیوستن به اتاق، انتظار و خود بازی.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key});

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _OnlineScreenState extends State<OnlineScreen> {
  static const _roomKey = 'online_room_code';

  final _api = MafiaApiClient();
  final _codeInput = TextEditingController();

  WebSocket? _socket;
  Timer? _retry;
  String? _code;
  String? _lastCode;
  String? _me;
  String? _error;
  bool _isOwner = false;
  bool _busy = false;
  bool _online = false;
  bool _needsLogin = false;
  List<Map<String, dynamic>> _players = [];
  Map<String, dynamic>? _game;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  @override
  void dispose() {
    _code = null;
    _retry?.cancel();
    _socket?.close();
    _api.close();
    _codeInput.dispose();
    super.dispose();
  }

  Future<void> _loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _api.setAccessToken(prefs.getString('mafia_radical_access_token'));
    setState(() {
      _needsLogin = !_api.isAuthenticated;
      _lastCode = prefs.getString(_roomKey);
    });
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } on MafiaApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          if (e.statusCode == 401) _needsLogin = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'اتصال به سرور برقرار نشد.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() => _run(() async {
        final result = await _api.createRoom();
        await _enter((result['room'] as Map)['code'] as String);
      });

  Future<void> _join() => _run(() async {
        final result = await _api.joinRoom(_codeInput.text);
        await _enter((result['room'] as Map)['code'] as String);
      });

  Future<void> _enter(String code) async {
    final state = await _api.roomState(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_roomKey, code);
    if (!mounted) return;
    setState(() {
      _code = code;
      _lastCode = code;
      _apply(state);
    });
    await _connect();
  }

  void _apply(Map<String, dynamic> state) {
    _me = state['you'] as String?;
    _isOwner = state['isOwner'] == true;
    final game = state['game'];
    _game = game is Map ? Map<String, dynamic>.from(game) : null;
    _players = _list(state['players']);
  }

  List<Map<String, dynamic>> _list(Object? value) => value is List
      ? value.map((e) => Map<String, dynamic>.from(e as Map)).toList()
      : [];

  Future<void> _refresh() async {
    final code = _code;
    if (code == null) return;
    final id = ++_request;
    try {
      final state = await _api.roomState(code);
      if (mounted && id == _request && code == _code) {
        setState(() => _apply(state));
      }
    } on MafiaApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'به‌روزرسانی انجام نشد.');
    }
  }

  Future<void> _connect() async {
    final code = _code;
    if (code == null) return;
    _retry?.cancel();
    try {
      final socket =
          await WebSocket.connect(_api.lobbyWebSocketUri(code).toString())
              .timeout(const Duration(seconds: 10));
      if (!mounted || code != _code) {
        await socket.close();
        return;
      }
      socket.pingInterval = const Duration(seconds: 20);
      _socket = socket;
      setState(() => _online = true);
      socket.listen(_onMessage,
          onDone: _reconnectLater, onError: (_) {}, cancelOnError: false);
      await _refresh();
    } catch (_) {
      _reconnectLater();
    }
  }

  void _reconnectLater() {
    if (!mounted || _code == null) return;
    setState(() => _online = false);
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 3), _connect);
  }

  void _onMessage(dynamic raw) {
    if (!mounted || raw is! String) return;
    final message = jsonDecode(raw) as Map<String, dynamic>;
    if (message['type'] == 'refresh') {
      _refresh();
    } else if (message['type'] == 'players' && _game == null) {
      setState(() => _players = _list(message['players']));
    }
  }

  void _leave() {
    _retry?.cancel();
    final socket = _socket;
    setState(() {
      _code = null;
      _socket = null;
      _game = null;
      _players = [];
      _online = false;
      _error = null;
    });
    socket?.close();
  }

  void _setReady(bool ready) =>
      _socket?.add(jsonEncode({'type': 'ready', 'ready': ready}));

  Future<void> _start() => _run(() async {
        await _api.startRoom(_code!);
        await _refresh();
      });

  Future<void> _act(String? targetId) => _run(() async {
        final game = _game!;
        await _api.act(_code!,
            phase: game['phase'] as String,
            round: game['round'] as int,
            targetId: targetId);
        await _refresh();
      });

  Future<void> _advance() => _run(() async {
        final game = _game!;
        await _api.advance(_code!,
            phase: game['phase'] as String, round: game['round'] as int);
        await _refresh();
      });

  String _name(Object? id) {
    for (final player in _players) {
      if (player['id'] == id) return player['username'] as String;
    }
    return 'بازیکن';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: RadicalTheme.ink,
        appBar: AppBar(
          backgroundColor: RadicalTheme.panel,
          title: const Text('بازی آنلاین'),
          actions: [
            if (_code != null)
              IconButton(
                  onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_error!,
                      style:
                          const TextStyle(color: RadicalTheme.crimsonBright)),
                ),
              if (_needsLogin)
                FilledButton(
                  onPressed: () => context.go(RadicalRoutes.auth),
                  child: const Text('ورود به حساب'),
                )
              else if (_code == null)
                ..._entry()
              else if (_game == null)
                ..._waiting()
              else
                ..._playing(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _entry() => [
        FilledButton(
            onPressed: _busy ? null : _create,
            child: const Text('ساخت اتاق جدید')),
        const SizedBox(height: 24),
        TextField(
          controller: _codeInput,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'کد اتاق'),
        ),
        OutlinedButton(
            onPressed: _busy ? null : _join,
            child: const Text('پیوستن با کد')),
        if (_lastCode != null)
          TextButton(
            onPressed: _busy ? null : () => _run(() => _enter(_lastCode!)),
            child: Text('بازگشت به اتاق $_lastCode'),
          ),
      ];

  List<Widget> _waiting() {
    final ready = _players.any((p) => p['id'] == _me && p['ready'] == true);
    return [
      Card(
        child: ListTile(
          title: const Text('کد اتاق'),
          subtitle: Text(_code!,
              textDirection: TextDirection.ltr,
              style:
                  const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          trailing: IconButton(
            icon: const Icon(Icons.copy_rounded),
            onPressed: () => Clipboard.setData(ClipboardData(text: _code!)),
          ),
        ),
      ),
      Text(_online
          ? '${faDigits(_players.length)} بازیکن (حداقل ${faDigits(4)})'
          : 'در حال اتصال…'),
      for (final p in _players)
        ListTile(
          leading: CircleAvatar(child: Text(faDigits(p['seat']))),
          title: Text(p['username'] as String),
          trailing: Icon(
              p['ready'] == true ? Icons.check_circle : Icons.hourglass_empty,
              color: p['ready'] == true
                  ? RadicalTheme.gold
                  : RadicalTheme.smoke),
        ),
      FilledButton(
        onPressed: _online ? () => _setReady(!ready) : null,
        child: Text(ready ? 'آماده نیستم' : 'آماده‌ام'),
      ),
      if (_isOwner)
        OutlinedButton(
            onPressed: _busy ? null : _start, child: const Text('شروع بازی')),
      TextButton(onPressed: _leave, child: const Text('خروج')),
    ];
  }

  List<Widget> _playing() {
    final game = _game!;
    final phase = game['phase'] as String;
    final ownRole = game['ownRole'] as String?;
    final canAct = game['canAct'] == true;
    final alive = game['alive'] == true;
    final last = game['lastResult'];
    final finished = phase == 'finished';

    String hint;
    if (finished) {
      hint = game['winner'] == 'mafia' ? 'مافیا برنده شد' : 'شهر برنده شد';
    } else if (!alive) {
      hint = 'حذف شده‌ای؛ تماشا کن.';
    } else if (canAct) {
      hint = phase == 'day'
          ? 'به یک نفر رأی بده.'
          : ownRole == 'mafia'
              ? 'هدف امشب را انتخاب کن.'
              : ownRole == 'doctor'
                  ? 'چه کسی را نجات می‌دهی؟'
                  : 'چه کسی را استعلام می‌کنی؟';
    } else {
      hint = 'منتظر بقیه باش.';
    }

    bool selectable(Map<String, dynamic> p) {
      if (!canAct || p['alive'] != true) return false;
      if (phase == 'day') return p['id'] != _me;
      if (ownRole == 'mafia') return p['role'] != 'mafia';
      if (ownRole == 'detective') return p['id'] != _me;
      return true;
    }

    return [
      Text(
          finished
              ? 'پایان بازی'
              : '${phase == 'night' ? 'شب' : 'روز'} ${faDigits(game['round'])}',
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
      Text('نقش تو: ${_roleNames[ownRole] ?? '-'}',
          style: const TextStyle(color: RadicalTheme.gold)),
      if (last is Map)
        Text(last['eliminatedId'] == null
            ? 'کسی حذف نشد.'
            : '${_name(last['eliminatedId'])} حذف شد.'),
      for (final r in _list(game['detectiveResults']))
        Text(
            'استعلام ${_name(r['targetId'])}: ${r['isMafia'] == true ? 'مافیا است' : 'مافیا نیست'}'),
      const SizedBox(height: 12),
      Text(hint),
      for (final p in _players)
        Card(
          child: ListTile(
            enabled: p['alive'] == true,
            title: Text(p['username'] as String),
            subtitle: p['role'] == null ? null : Text(_roleNames[p['role']]!),
            trailing: selectable(p)
                ? FilledButton(
                    onPressed: _busy ? null : () => _act(p['id'] as String),
                    child: const Text('انتخاب'))
                : p['alive'] == true
                    ? null
                    : const Text('حذف'),
          ),
        ),
      if (canAct && phase == 'day')
        OutlinedButton(
            onPressed: _busy ? null : () => _act(null),
            child: const Text('رأی ممتنع')),
      if (_isOwner && !finished)
        TextButton(
            onPressed: _busy ? null : _advance,
            child: const Text('بستن مرحله (اگر کسی جواب نمی‌دهد)')),
      TextButton(onPressed: _leave, child: const Text('خروج')),
    ];
  }
}
