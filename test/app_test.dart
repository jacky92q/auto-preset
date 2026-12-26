import 'dart:convert';

import 'package:auto_preset/main.dart';
import 'package:auto_preset/models/preset.dart';
import 'package:auto_preset/platform/auto_preset_platform.dart';
import 'package:auto_preset/state/providers.dart';
import 'package:auto_preset/ui/recommended.dart';
import 'package:auto_preset/ui/tuning.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _preset = Preset(
  id: '1',
  name: '내 취침',
  conditions: {
    'time': {'start': 1380, 'end': 420, 'days': <int>[]},
  },
  actions: {'ringerMode': 'silent'},
);

class _NoPermissions extends UnsupportedAutoPresetPlatform {
  @override
  Future<Map<String, bool>> permissions() async => {'writeSettings': false};
}

void main() {
  test('추천 프리셋은 바로 저장할 수 있는 형태', () {
    for (final t in recommendedPresets) {
      final p = t.create();
      expect(p.conditions, isNotEmpty);
      expect(p.conditions.containsKey('apps'), isFalse);
      expect(p.actions, isNotEmpty);
    }
  });

  test('직접 맞춘 값으로 조건과 설정을 만든다', () {
    final result = applyCapture(
      const Preset(id: '1', name: ''),
      CaptureResult.parse(
        jsonEncode({
          'preset': {'id': '1', 'name': ''},
          'isNew': true,
          'values': {'mediaVolume': 80, 'autoRotate': true},
          'changed': ['mediaVolume'],
          'app': 'com.video',
          'appLabel': '영상',
        }),
      ),
      actions: {'mediaVolume'},
      useApp: true,
      useLight: false,
    );
    expect(result.name, '영상 모드');
    expect(result.actions, {'mediaVolume': 80});
    expect((result.conditions['apps'] as Map)['packages'], ['com.video']);
  });

  testWidgets('권한이 없으면 켤 때 안내 화면 표시', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          platformProvider.overrideWithValue(_NoPermissions()),
        ],
        child: const AutoPresetApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('시작하기 전에'), findsOneWidget);
  });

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
      find.text('내 취침'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('내 취침'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('편집'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('편집'));
    await tester.pumpAndSettle();

    expect(find.text('프리셋 편집'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });
}
