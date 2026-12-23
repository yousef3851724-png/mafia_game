import 'package:mafia_radical/core/utils/fa_digits.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/scenario_catalog.dart';
import '../../router/app_router.dart';

class PassAndPlayScreen extends StatefulWidget {
  const PassAndPlayScreen({super.key});

  @override
  State<PassAndPlayScreen> createState() => _PassAndPlayScreenState();
}

class _PassAndPlayScreenState extends State<PassAndPlayScreen> {
  String _scenarioId = 'classic';
  int _playerCount = 6;

  @override
  Widget build(BuildContext context) {
    final scenario = ScenarioCatalog.byId(_scenarioId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('بازی گروهی (یک گوشی)'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('انتخاب سناریو:', style: TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            DropdownButton<String>(
              value: _scenarioId,
              isExpanded: true,
              items: ScenarioCatalog.allScenarios
                  .map((s) => DropdownMenuItem(
                        value: s.id,
                        child: Text(s.displayNameFa),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                final next = ScenarioCatalog.byId(v);
                setState(() {
                  _scenarioId = v;
                  _playerCount = _playerCount
                      .clamp(next.minPlayers, next.maxPlayers);
                });
              },
            ),
            const SizedBox(height: 24),
            Text('تعداد بازیکن: ${faDigits(_playerCount)}',
                style: const TextStyle(fontSize: 16)),
            Slider(
              value: _playerCount.toDouble(),
              min: scenario.minPlayers.toDouble(),
              max: scenario.maxPlayers.toDouble(),
              divisions: scenario.maxPlayers - scenario.minPlayers,
              label: faDigits(_playerCount),
              onChanged: (v) => setState(() => _playerCount = v.round()),
            ),
            const Spacer(),
            ElevatedButton(
              onPressed: () {
                context.push(
                  '/pass-and-play/game/$_scenarioId/$_playerCount',
                );
              },
              child: const Text('شروع بازی'),
            ),
          ],
        ),
      ),
    );
  }
}
