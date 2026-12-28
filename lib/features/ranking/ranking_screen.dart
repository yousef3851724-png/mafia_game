import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/radical_theme.dart';
import '../../core/utils/fa_digits.dart';
import '../../core/widgets/radical_scaffold.dart';

const _rankingApiBase = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: String.fromEnvironment(
    'MAFIA_API_BASE_URL',
    defaultValue: 'https://api.yh-avid.ir',
  ),
);

class RankingScreen extends StatefulWidget {
  const RankingScreen({super.key});

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  List<Map<String, dynamic>> _players = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadRanking();
  }

  Future<void> _loadRanking() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('mafia_radical_access_token');
      if (token == null || token.isEmpty) {
        throw Exception('برای دیدن جدول امتیازها ابتدا وارد حساب شوید.');
      }
      final response = await http.get(
        Uri.parse('$_rankingApiBase/api/v1/ranking'),
        headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded is Map ? decoded['error'] : null;
        throw Exception(
          error is Map ? error['message'] : 'دریافت جدول امتیازها ناموفق بود.',
        );
      }
      if (decoded is! Map || decoded['players'] is! List) {
        throw Exception('پاسخ جدول امتیازها معتبر نیست.');
      }
      if (!mounted) return;
      setState(() {
        _players = (decoded['players'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: RadicalScaffold(
        appBar: AppBar(
          title: const Text('جدول امتیازها'),
          actions: [
            IconButton(
              onPressed: _loading
                  ? null
                  : () {
                      setState(() => _loading = true);
                      _loadRanking();
                    },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        padded: true,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        TextButton(
                          onPressed: () {
                            setState(() => _loading = true);
                            _loadRanking();
                          },
                          child: const Text('تلاش دوباره'),
                        ),
                      ],
                    ),
                  )
                : _players.isEmpty
                    ? const Center(child: Text('هنوز بازی امتیازی ثبت نشده است.'))
                    : ListView(
                        children: [
                          const Text(
                            'برترین بازیکنان',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 16),
                          for (final player in _players)
                            _Rank(
                              rank: (player['rank'] as num?)?.toInt() ?? 0,
                              name: player['username']?.toString() ?? 'بازیکن',
                              score: (player['rating'] as num?)?.toInt() ?? 0,
                              league: player['league']?.toString() ?? 'Bronze',
                            ),
                        ],
                      ),
      ),
    );
  }
}

class _Rank extends StatelessWidget {
  const _Rank({
    required this.rank,
    required this.name,
    required this.score,
    required this.league,
  });

  final int rank;
  final String name;
  final int score;
  final String league;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: const Color(0xFF211D16),
            child: Text(
              faDigits(rank),
              style: const TextStyle(
                color: Color(0xFFFFDFA0),
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          title: Text(name),
          subtitle: Text(league),
          trailing: Text(
            faDigits(score),
            style: const TextStyle(
              color: RadicalTheme.goldSoft,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      );
}
