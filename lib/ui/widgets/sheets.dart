import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/options.dart';
import '../../models/preset.dart';
import '../../platform/auto_preset_platform.dart';
import '../../state/providers.dart';
import 'digit_dial.dart';

/// 조건/액션 종류 선택. 선택하지 않고 닫으면 null.
Future<String?> pickKind(
  BuildContext context,
  String title,
  Map<String, String> options,
) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        ListTile(
          title: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        for (final o in options.entries)
          ListTile(
            title: Text(o.value),
            onTap: () => Navigator.pop(context, o.key),
          ),
      ],
    ),
  ),
);

/// 값 편집 바텀시트. "완료"를 누르면 값을 반환합니다.
Future<T?> editValue<T>(
  BuildContext context, {
  required String title,
  required T initial,
  required Widget Function(T value, ValueChanged<T> update) builder,
  bool Function(T value)? isValid,
}) {
  var value = initial;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              builder(value, (v) => setState(() => value = v)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: isValid == null || isValid(value)
                    ? () => Navigator.pop(context, value)
                    : null,
                child: const Text('완료'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _choice<T>(
  Map<T, String> options,
  T selected,
  ValueChanged<T> onChanged,
) => Wrap(
  spacing: 8,
  runSpacing: 8,
  children: [
    for (final o in options.entries)
      ChoiceChip(
        label: Text(o.value),
        selected: o.key == selected,
        onSelected: (_) => onChanged(o.key),
      ),
  ],
);

/// 퍼센트 값 설정. 음량처럼 단계가 있는 항목은 이 기기의 단계로 고릅니다.
Widget _levelDial(
  String kind,
  int percent,
  int? deviceMax,
  ValueChanged<int> onChanged,
) {
  if (deviceMax == null || deviceMax <= 0 || !kind.endsWith('Volume')) {
    return DigitDial(
      value: percent,
      max: 100,
      unit: '%',
      note: kind == 'brightness' && deviceMax != null
          ? '이 기기 값 ${(deviceMax * percent / 100).round()} / $deviceMax'
          : null,
      onChanged: onChanged,
    );
  }
  final step = (deviceMax * percent / 100).round();
  return DigitDial(
    value: step,
    max: deviceMax,
    unit: ' / $deviceMax',
    note: '이 기기에서 ${(step * 100 / deviceMax).round()}%',
    onChanged: (v) => onChanged((v * 100 / deviceMax).round()),
  );
}

Future<Map<String, dynamic>?> editCondition(
  BuildContext context,
  String kind,
  Map<String, dynamic>? current, {
  double? lux,
}) {
  switch (kind) {
    case 'light':
      return editValue<Map<String, dynamic>>(
        context,
        title: '조도 조건',
        initial: current ?? {'max': 50},
        isValid: (v) =>
            v['min'] == null ||
            v['max'] == null ||
            (v['min'] as num) <= (v['max'] as num),
        builder: (v, update) {
          final min = (v['min'] as num?)?.round();
          final max = (v['max'] as num?)?.round();
          final mode = min != null && max != null
              ? 'range'
              : max != null
              ? 'below'
              : 'above';
          Widget dial(String key, String label) => Column(
            key: ValueKey('$mode-$key'),
            children: [
              Text(label),
              DigitDial(
                value: (v[key] as num).round(),
                max: 9999,
                unit: ' lux',
                note: lux == null ? null : '지금 ${lux.round()} lux',
                onChanged: (x) => update({...v, key: x}),
              ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _choice(
                {'below': '이하', 'above': '이상', 'range': '범위'},
                mode,
                (m) => update(switch (m) {
                  'below' => {'max': 50},
                  'above' => {'min': 500},
                  _ => {'min': 30, 'max': 300},
                }),
              ),
              const SizedBox(height: 12),
              if (mode == 'range') ...[
                dial('min', '최소'),
                dial('max', '최대'),
                if (min! > max!) const Text('최소가 최대보다 커요.'),
              ] else
                dial(mode == 'below' ? 'max' : 'min', '기준값'),
            ],
          );
        },
      );
    case 'battery':
      return editValue<Map<String, dynamic>>(
        context,
        title: '배터리 조건',
        initial: current ?? {'max': 20},
        isValid: (v) => v.values.any((x) => x != null),
        builder: (v, update) {
          final level = v['max'] ?? v['min'];
          final mode = v['max'] != null
              ? 'max'
              : v['min'] != null
              ? 'min'
              : 'any';
          Map<String, dynamic> next(String m, num l, Object? charging) => {
            if (m != 'any') m: l.round(),
            'charging': ?charging,
          };
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _choice(
                {'max': '이하', 'min': '이상', 'any': '잔량 무관'},
                mode,
                (m) => update(
                  next(m, (level as num?) ?? 20, v['charging']),
                ),
              ),
              if (level != null)
                DigitDial(
                  key: ValueKey(mode),
                  value: (level as num).round(),
                  max: 100,
                  unit: '%',
                  onChanged: (x) => update(next(mode, x, v['charging'])),
                ),
              const SizedBox(height: 8),
              _choice<String>(
                {'any': '충전 무관', 'yes': '충전 중', 'no': '미충전'},
                v['charging'] == null
                    ? 'any'
                    : v['charging'] == true
                    ? 'yes'
                    : 'no',
                (c) => update(
                  next(
                    mode,
                    (level as num?) ?? 20,
                    c == 'any' ? null : c == 'yes',
                  ),
                ),
              ),
            ],
          );
        },
      );
    case 'time':
      return editValue<Map<String, dynamic>>(
        context,
        title: '시간대 조건',
        initial: current ?? {'start': 1380, 'end': 420, 'days': <int>[]},
        builder: (v, update) {
          final days = (v['days'] as List).cast<int>();
          Widget time(String key, String label) => Builder(
            builder: (context) => OutlinedButton(
              onPressed: () async {
                final m = v[key] as int;
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
                );
                if (picked != null) {
                  update({...v, key: picked.hour * 60 + picked.minute});
                }
              },
              child: Text('$label ${formatMinute(v[key] as int)}'),
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [time('start', '시작'), time('end', '종료')],
              ),
              const SizedBox(height: 12),
              const Text('반복 요일 (선택 안 하면 매일)'),
              Wrap(
                spacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(weekdayLabels[d - 1]),
                      selected: days.contains(d),
                      onSelected: (on) => update({
                        ...v,
                        'days': on
                            ? ([...days, d]..sort())
                            : days.where((x) => x != d).toList(),
                      }),
                    ),
                ],
              ),
            ],
          );
        },
      );
    case 'apps':
      return showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _AppPicker(current: current),
      );
    default:
      final option = stateConditions[kind];
      if (option == null) return Future.value(null);
      return editValue<Map<String, dynamic>>(
        context,
        title: option.$1,
        initial: current ?? {'values': <String>[]},
        isValid: (v) => (v['values'] as List).isNotEmpty,
        builder: (v, update) {
          final values = (v['values'] as List).cast<String>();
          return Wrap(
            spacing: 8,
            children: [
              for (final o in option.$2.entries)
                FilterChip(
                  label: Text(o.value),
                  selected: values.contains(o.key),
                  onSelected: (on) => update({
                    'values': on
                        ? [...values, o.key]
                        : values.where((x) => x != o.key).toList(),
                  }),
                ),
            ],
          );
        },
      );
  }
}

Future<Object?> editAction(
  BuildContext context,
  String kind,
  Object? current, {
  int? deviceMax,
}) {
  Future<bool?> onOff(bool initial) => editValue<bool>(
    context,
    title: actionLabels[kind]!,
    initial: initial,
    builder: (v, update) => _choice({true: '켜기', false: '끄기'}, v, update),
  );
  switch (kind) {
    case 'brightness':
      return editValue<Map<String, dynamic>>(
        context,
        title: '화면 밝기',
        initial: current == null
            ? {'auto': false, 'level': 50}
            : Map<String, dynamic>.from(current as Map),
        builder: (v, update) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _choice(
              {false: '고정값', true: '자동 밝기'},
              v['auto'] as bool,
              (a) => update({...v, 'auto': a}),
            ),
            if (v['auto'] == false) ...[
              const SizedBox(height: 12),
              _levelDial(
                kind,
                (v['level'] as num).round(),
                deviceMax,
                (x) => update({...v, 'level': x}),
              ),
            ],
          ],
        ),
      );
    case 'timeoutSec':
      return editValue<int>(
        context,
        title: '화면 자동 꺼짐',
        initial: current as int? ?? 60,
        builder: (v, update) => _choice(
          {
            for (final s in [15, 30, 60, 120, 300, 600, 1800])
              s: formatTimeout(s),
          },
          v,
          update,
        ),
      );
    case 'ringerMode':
      return editValue<String>(
        context,
        title: '소리 모드',
        initial: current as String? ?? 'vibrate',
        builder: (v, update) => _choice(
          {'normal': '소리', 'vibrate': '진동', 'silent': '무음'},
          v,
          update,
        ),
      );
    case 'autoRotate' || 'touchSound' || 'haptics' || 'dnd':
      return onOff(current as bool? ?? true);
    case 'fontScale':
      return editValue<int>(
        context,
        title: '글자 크기',
        initial: current as int? ?? 100,
        builder: (v, update) => _choice(
          {85: '작게', 100: '기본', 115: '크게', 130: '아주 크게'},
          v,
          update,
        ),
      );
    default:
      return editValue<int>(
        context,
        title: actionLabels[kind]!,
        initial: current as int? ?? 50,
        builder: (v, update) => _levelDial(kind, v, deviceMax, update),
      );
  }
}

class _AppPicker extends ConsumerStatefulWidget {
  const _AppPicker({this.current});

  final Map<String, dynamic>? current;

  @override
  ConsumerState<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends ConsumerState<_AppPicker> {
  late final Map<String, String> _selected = {
    if (widget.current case final c?)
      for (var i = 0; i < (c['packages'] as List).length; i++)
        (c['packages'] as List)[i] as String: (c['labels'] as List)[i] as String,
  };
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(installedAppsProvider);
    bool matches(InstalledApp a) =>
        a.label.toLowerCase().contains(_query) || a.package.contains(_query);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: '앱 검색',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => _query = v.toLowerCase()),
              ),
            ),
            Expanded(
              child: apps.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => const Center(child: Text('앱 목록을 불러오지 못했습니다.')),
                data: (list) {
                  final shown = list.where(matches).toList();
                  return ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final app = shown[i];
                      return CheckboxListTile(
                        title: Text(app.label),
                        subtitle: Text(app.package),
                        value: _selected.containsKey(app.package),
                        onChanged: (on) => setState(() {
                          if (on == true) {
                            _selected[app.package] = app.label;
                          } else {
                            _selected.remove(app.package);
                          }
                        }),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.pop(context, <String, dynamic>{
                          'packages': _selected.keys.toList(),
                          'labels': _selected.values.toList(),
                        }),
                  child: Text('${_selected.length}개 선택 완료'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
