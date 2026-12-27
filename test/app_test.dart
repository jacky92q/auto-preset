import 'dart:convert';

import 'package:auto_preset/main.dart';
import 'package:auto_preset/models/preset.dart';
import 'package:auto_preset/platform/auto_preset_platform.dart';
import 'package:auto_preset/state/providers.dart';
import 'package:auto_preset/ui/recommended.dart';
import 'package:auto_preset/ui/tuning.dart';
import 'package:auto_preset/ui/widgets/digit_dial.dart';
import 'package:auto_preset/ui/widgets/status_card.dart';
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

  test('상태 타일은 줄마다 고르게 나눈다', () {
    expect(tileRows(12, 3), [3, 3, 3, 3]);
    expect(tileRows(11, 3), [3, 3, 3, 2]);
    expect(tileRows(7, 3), [3, 2, 2]);
    expect(tileRows(2, 3), [2]);
  });

  testWidgets('좁은 화면에서도 지원 조건을 모두 표시', (tester) async {
    tester.view.physicalSize = const Size(320, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatusCard(
              status: const DeviceStatus(states: {'faceDown': 'on'}),
              supported: conditionLabels.keys.toSet(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in conditionLabels.values) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  test('바꾼 값은 분기가 덮어쓰던 항목이면 분기에 저장', () {
    const preset = Preset(
      id: '1',
      name: 'a',
      actions: {'mediaVolume': 40, 'timeoutSec': 30},
      branches: [
        {
          'conditions': <String, dynamic>{},
          'actions': {'mediaVolume': 20},
        },
      ],
    );
    final result = applyLearned(preset, {
      'id': '1',
      'branch': 0,
      'actions': {'mediaVolume': 70, 'timeoutSec': 60},
    });
    expect(result.actions, {'mediaVolume': 40, 'timeoutSec': 60});
    expect(result.branches.single['actions'], {'mediaVolume': 70});
    expect(result.learn, isTrue);
  });

  test('JSON 왕복', () {
    final copy = Preset.fromJson(
      jsonDecode(jsonEncode(_preset.toJson())) as Map<String, dynamic>,
    );
    expect(copy.toJson(), _preset.toJson());
  });

  testWidgets('다이얼은 버튼과 바퀴로 맞추고 최댓값을 넘지 않는다', (tester) async {
    var value = 95;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DigitDial(value: value, max: 100, onChanged: (v) => value = v),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('up-1')));
    await tester.pumpAndSettle();
    expect(value, 96);
    await tester.tap(find.byKey(const ValueKey('up-10')));
    await tester.pumpAndSettle();
    expect(value, 100);
    await tester.tap(find.byKey(const ValueKey('down-10')));
    await tester.pumpAndSettle();
    expect(value, 90);

    // 일의 자리 바퀴를 위로 밀면 다음 숫자가 됩니다.
    await tester.drag(
      find.byType(ListWheelScrollView).last,
      const Offset(0, -40),
    );
    await tester.pumpAndSettle();
    expect(value, greaterThan(90));
    expect(tester.takeException(), isNull);
  });

  testWidgets('길게 눌러 여러 프리셋을 삭제', (tester) async {
    SharedPreferences.setMockInitialValues({
      'presets': jsonEncode([
        _preset.toJson(),
        {..._preset.toJson(), 'id': '2', 'name': '내 업무'},
      ]),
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
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('내 업무'),
      200,
      scrollable: scrollable,
    );
    await tester.longPress(find.text('내 업무'));
    await tester.pumpAndSettle();
    expect(find.text('1개 선택'), findsOneWidget);
    await tester.tap(find.byTooltip('모두 선택'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('선택 삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(jsonDecode(preferences.getString('presets')!), isEmpty);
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
