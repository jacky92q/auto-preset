import 'dart:convert';

import 'package:auto_preset/main.dart';
import 'package:auto_preset/models/preset.dart';
import 'package:auto_preset/platform/auto_preset_platform.dart';
import 'package:auto_preset/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _preset = Preset(
  id: '1',
  name: '취침',
  conditions: {
    'time': {'start': 1380, 'end': 420, 'days': <int>[]},
  },
  actions: {'ringerMode': 'silent'},
);

void main() {
  test('JSON 왕복', () {
    final copy = Preset.fromJson(
      jsonDecode(jsonEncode(_preset.toJson())) as Map<String, dynamic>,
    );
    expect(copy.toJson(), _preset.toJson());
  });

  testWidgets('저장된 프리셋 표시와 편집 화면 이동', (tester) async {
    SharedPreferences.setMockInitialValues({
      'presets': jsonEncode([_preset.toJson()]),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          platformProvider.overrideWithValue(UnsupportedAutoPresetPlatform()),
        ],
        child: const AutoPresetApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('취침'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('취침'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('편집'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('편집'));
    await tester.pumpAndSettle();

    expect(find.text('프리셋 편집'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });
}
