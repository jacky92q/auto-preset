import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/options.dart';
import '../../models/preset.dart';
import '../../platform/auto_preset_platform.dart';
import '../../state/providers.dart';
import 'sheets.dart';

Capabilities _capabilities(WidgetRef ref) =>
    ref.watch(capabilitiesProvider).value ?? Capabilities.fallback();

/// 조건 목록 편집. 추가 목록에는 이 기기가 지원하는 것만 나옵니다.
class ConditionList extends ConsumerWidget {
  const ConditionList({
    super.key,
    required this.conditions,
    required this.onChanged,
  });

  final Map<String, dynamic> conditions;
  final ValueChanged<Map<String, dynamic>> onChanged;

  Future<void> _edit(
    BuildContext context,
    Set<String> supported,
    String? kind, {
    double? lux,
  }) async {
    final key =
        kind ??
        await pickKind(context, '조건 추가', {
          for (final e in conditionLabels.entries)
            if (supported.contains(e.key) && !conditions.containsKey(e.key))
              e.key: e.value,
        });
    if (key == null || !context.mounted) return;
    final current = conditions[key] as Map?;
    final value = await editCondition(
      context,
      key,
      current == null ? null : Map<String, dynamic>.from(current),
      lux: lux,
    );
    if (value != null) onChanged({...conditions, key: value});
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supported = _capabilities(ref).conditions;
    final lux = ref.watch(statusProvider).value?.lux;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in conditions.entries)
          _Item(
            text: describeCondition(
              e.key,
              Map<String, dynamic>.from(e.value as Map),
            ),
            onTap: () => _edit(context, supported, e.key, lux: lux),
            onRemove: () => onChanged({...conditions}..remove(e.key)),
          ),
        OutlinedButton.icon(
          onPressed: () => _edit(context, supported, null, lux: lux),
          icon: const Icon(Icons.add),
          label: const Text('조건 추가'),
        ),
      ],
    );
  }
}

/// 설정 목록 편집.
class ActionList extends ConsumerWidget {
  const ActionList({
    super.key,
    required this.actions,
    required this.onChanged,
  });

  final Map<String, dynamic> actions;
  final ValueChanged<Map<String, dynamic>> onChanged;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    Set<String> supported,
    String? kind,
  ) async {
    final key =
        kind ??
        await pickKind(context, '변경할 설정 추가', {
          for (final e in actionLabels.entries)
            if (supported.contains(e.key) && !actions.containsKey(e.key))
              e.key: e.value,
        });
    if (key == null || !context.mounted) return;
    final value = await editAction(
      context,
      key,
      actions[key],
      deviceMax: _capabilities(ref).maxima[key],
    );
    if (value == null || !context.mounted) return;
    onChanged({...actions, key: value});

    final granted = ref.read(permissionsProvider).value ?? const {};
    if (overlayActions.contains(key) && granted['overlay'] == false) {
      final platform = ref.read(platformProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('"다른 앱 위에 표시" 권한이 필요해요.'),
          action: SnackBarAction(
            label: '허용',
            onPressed: () => platform.openPermission('overlay'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supported = _capabilities(ref).actions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in actions.entries)
          _Item(
            text: describeAction(e.key, e.value),
            onTap: () => _edit(context, ref, supported, e.key),
            onRemove: () => onChanged({...actions}..remove(e.key)),
          ),
        OutlinedButton.icon(
          onPressed: () => _edit(context, ref, supported, null),
          icon: const Icon(Icons.add),
          label: const Text('설정 추가'),
        ),
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.text,
    required this.onTap,
    required this.onRemove,
  });

  final String text;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(text),
    onTap: onTap,
    trailing: IconButton(
      tooltip: '제거',
      onPressed: onRemove,
      icon: const Icon(Icons.close),
    ),
  );
}
