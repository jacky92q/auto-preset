import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/preset.dart';
import '../state/providers.dart';
import 'editor_screen.dart';

String newPresetId() => DateTime.now().microsecondsSinceEpoch.toString();

/// 안내 후 "직접 맞추기"를 시작합니다. 시작했으면 true.
Future<bool> startTuning(
  BuildContext context,
  WidgetRef ref,
  Preset preset, {
  required bool isNew,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.auto_awesome),
      title: const Text('실제로 써보면서 맞추기'),
      content: const Text(
        '원하는 앱(예: 영상 앱)으로 이동해 밝기와 음량을 맞춘 뒤, '
        '떠 있는 ✦ 버튼이나 알림의 "저장"을 누르세요.\n\n'
        '고정 밝기를 저장하려면 자동 밝기를 꺼 주세요. '
        '끝나면 원래 설정으로 돌아갑니다.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('시작'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  try {
    await ref
        .read(platformProvider)
        .startCapture(
          jsonEncode({'preset': preset.toJson(), 'isNew': isNew}),
        );
    return true;
  } on PlatformException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message ?? '시작하지 못했습니다.')));
    }
    return false;
  }
}

class CaptureResult {
  CaptureResult.parse(String raw) : _json = jsonDecode(raw) as Map;

  final Map<dynamic, dynamic> _json;

  Preset get preset =>
      Preset.fromJson(Map<String, dynamic>.from(_json['preset'] as Map));
  bool get isNew => _json['isNew'] as bool? ?? true;
  Map<String, dynamic> get values =>
      Map<String, dynamic>.from(_json['values'] as Map? ?? {});
  Set<String> get changed =>
      (_json['changed'] as List? ?? []).cast<String>().toSet();
  String? get app => _json['app'] as String?;
  String get appLabel => _json['appLabel'] as String? ?? app ?? '';
  double? get lux => (_json['lux'] as num?)?.toDouble();
  String? get fold => _json['fold'] as String?;

  /// 저장 당시 밝기를 기준으로 한 조도 조건 제안.
  Map<String, dynamic>? get light {
    final v = lux;
    if (v == null) return null;
    return v <= 100
        ? {'max': math.max(10, (v * 1.5).round())}
        : {'min': math.min(2000, (v * 0.7).round())};
  }
}

/// 선택한 항목을 프리셋에 반영합니다. 선택하지 않은 측정 항목은 뺍니다.
Preset applyCapture(
  Preset base,
  CaptureResult result, {
  required Set<String> actions,
  required bool useApp,
  required bool useLight,
  bool useFold = false,
}) {
  final nextActions = {...base.actions};
  for (final e in result.values.entries) {
    if (actions.contains(e.key)) {
      nextActions[e.key] = e.value;
    } else {
      nextActions.remove(e.key);
    }
  }
  final conditions = {...base.conditions};
  final app = result.app;
  if (useApp && app != null) {
    final old = conditions['apps'] as Map?;
    final apps = <String, String>{
      if (old != null)
        for (var i = 0; i < (old['packages'] as List).length; i++)
          (old['packages'] as List)[i] as String:
              (old['labels'] as List)[i] as String,
      app: result.appLabel,
    };
    conditions['apps'] = {
      'packages': apps.keys.toList(),
      'labels': apps.values.toList(),
    };
  }
  final light = result.light;
  if (useLight && light != null) conditions['light'] = light;
  final fold = result.fold;
  if (useFold && fold != null) {
    conditions['fold'] = {
      'values': [fold],
    };
  }
  return base.copyWith(
    name: base.name.isEmpty && useApp && app != null
        ? '${result.appLabel} 모드'
        : base.name,
    actions: nextActions,
    conditions: conditions,
  );
}

Future<void> openCaptureResult(
  BuildContext context,
  WidgetRef ref,
  String raw,
) async {
  final result = CaptureResult.parse(raw);
  final draft = await showModalBottomSheet<Preset>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    builder: (_) => _ReviewSheet(result),
  );
  if (draft == null || !context.mounted) return;
  final saved = ref
      .read(presetsProvider)
      .where((p) => p.id == draft.id)
      .firstOrNull;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => EditorScreen(preset: saved, draft: draft),
    ),
  );
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet(this.result);

  final CaptureResult result;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late final Preset _base = widget.result.preset;
  late final Set<String> _actions = () {
    final keys = {
      ...widget.result.changed,
      ..._base.actions.keys,
    }.where(widget.result.values.containsKey).toSet();
    // 바뀐 게 없으면 가장 흔한 두 항목을 골라 둡니다.
    return keys.isEmpty ? {'brightness', 'mediaVolume'} : keys;
  }();
  late bool _useApp =
      widget.result.app != null && !_base.conditions.containsKey('apps');
  bool _useLight = false;
  bool _useFold = false;

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final light = result.light;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('✦ 지금 설정 가져오기', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('설정'),
          for (final e in result.values.entries)
            CheckboxListTile(
              title: Text(describeAction(e.key, e.value)),
              subtitle: result.changed.contains(e.key)
                  ? const Text('방금 바꾼 값')
                  : null,
              value: _actions.contains(e.key),
              onChanged: (on) => setState(
                () => on == true ? _actions.add(e.key) : _actions.remove(e.key),
              ),
            ),
          if (result.app != null || light != null || result.fold != null)
            const Text('조건'),
          if (result.fold case final fold?)
            CheckboxListTile(
              title: Text(
                '${describeCondition('fold', {
                  'values': [fold],
                })} 상태일 때',
              ),
              value: _useFold,
              onChanged: (on) => setState(() => _useFold = on ?? false),
            ),
          if (result.app != null)
            CheckboxListTile(
              title: Text('${result.appLabel} 실행 중일 때'),
              value: _useApp,
              onChanged: (on) => setState(() => _useApp = on ?? false),
            ),
          if (light != null)
            CheckboxListTile(
              title: Text('${describeCondition('light', light)}일 때'),
              value: _useLight,
              onChanged: (on) => setState(() => _useLight = on ?? false),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              applyCapture(
                _base,
                result,
                actions: _actions,
                useApp: _useApp,
                useLight: _useLight,
                useFold: _useFold,
              ),
            ),
            child: const Text('편집 화면에서 확인'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('버리기'),
          ),
        ],
      ),
    );
  }
}
