import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/preset.dart';
import '../platform/auto_preset_platform.dart';
import '../state/providers.dart';
import 'editor_screen.dart';
import 'recommended.dart';
import 'tuning.dart';
import 'widgets/preset_card.dart';
import 'widgets/sheets.dart';
import 'widgets/status_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// 길게 눌러 고른 프리셋. 비어 있으면 선택 모드가 아닙니다.
  final Set<String> _selected = {};

  void _select(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  Future<void> _deleteSelected() async {
    final ids = {..._selected};
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('프리셋 ${ids.length}개를 삭제할까요?'),
        content: const Text('삭제하면 되돌릴 수 없어요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(_selected.clear);
    await ref.read(presetsProvider.notifier).removeAll(ids);
  }

  void _edit(BuildContext context, {Preset? preset, Preset? draft}) =>
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => EditorScreen(preset: preset, draft: draft),
        ),
      );

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final choice = await pickKind(context, '새 프리셋', const {
      'tune': '✦ 실제로 써보면서 만들기',
      'manual': '직접 입력해서 만들기',
    });
    if (choice == null || !context.mounted) return;
    if (choice == 'manual') return _edit(context);
    await startTuning(
      context,
      ref,
      Preset(id: newPresetId(), name: ''),
      isNew: true,
    );
  }

  Future<void> _setEnabled(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    HapticFeedback.mediumImpact();
    try {
      await ref.read(platformProvider).setAutomationEnabled(value);
    } on PlatformException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? '자동화를 시작하지 못했습니다.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = ref.watch(presetsProvider);
    final capabilities =
        ref.watch(capabilitiesProvider).value ?? Capabilities.fallback();
    final status =
        ref.watch(statusProvider).value ?? const DeviceStatus();
    final permissions = ref.watch(permissionsProvider).value ?? const {};
    final missing = [
      'writeSettings',
      'usageAccess',
      'dndAccess',
      'notifications',
      'batteryOptimization',
    ].where((k) => permissions[k] == false).length;
    final active = presets
        .where((p) => p.id == status.activePresetId)
        .firstOrNull;

    // 자동 반영 등으로 없어진 항목은 선택에서 뺍니다.
    _selected.retainAll(presets.map((p) => p.id).toSet());
    final selecting = _selected.isNotEmpty;

    final scaffold = Scaffold(
      appBar: selecting
          ? AppBar(
              leading: IconButton(
                tooltip: '선택 취소',
                onPressed: () => setState(_selected.clear),
                icon: const Icon(Icons.close),
              ),
              title: Text('${_selected.length}개 선택'),
              actions: [
                IconButton(
                  tooltip: '모두 선택',
                  onPressed: () => setState(
                    () => _selected.addAll(presets.map((p) => p.id)),
                  ),
                  icon: const Icon(Icons.select_all),
                ),
                IconButton(
                  tooltip: '선택 삭제',
                  onPressed: _deleteSelected,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            )
          : AppBar(title: const Text('AutoPreset')),
      floatingActionButton: selecting
          ? null
          : FloatingActionButton(
              tooltip: '프리셋 추가',
              onPressed: () => _add(context, ref),
              child: const Icon(Icons.add),
            ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        buildDefaultDragHandles: false,
        itemCount: presets.length,
        onReorderItem: (oldIndex, newIndex) {
          HapticFeedback.lightImpact();
          ref.read(presetsProvider.notifier).reorder(oldIndex, newIndex);
        },
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: SwitchListTile(
                title: const Text('자동화'),
                subtitle: Text(
                  !status.automationEnabled
                      ? '꺼짐'
                      : status.serviceRunning
                      ? '백그라운드에서 실행 중'
                      : '시작하는 중',
                ),
                value: status.automationEnabled,
                onChanged: (v) => _setEnabled(context, ref, v),
              ),
            ),
            if (missing > 0)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text('허용하지 않은 권한이 $missing개 있습니다. "권한·설정" 탭에서 확인하세요.'),
              ),
            if (status.failedActions.isNotEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('일부 설정을 적용하지 못했습니다. 권한을 확인하세요.'),
              ),
            if (status.capturing)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.auto_awesome),
                  title: const Text('설정을 맞추는 중'),
                  subtitle: const Text('자동 적용은 잠시 멈춥니다.'),
                  trailing: Wrap(
                    children: [
                      TextButton(
                        onPressed: () => ref
                            .read(platformProvider)
                            .finishCapture(save: false),
                        child: const Text('취소'),
                      ),
                      TextButton(
                        onPressed: () => ref
                            .read(platformProvider)
                            .finishCapture(save: true),
                        child: const Text('저장'),
                      ),
                    ],
                  ),
                ),
              ),
            StatusCard(
              status: status,
              supported: capabilities.conditions,
              activeName: active?.name,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
              child: Text('추천 프리셋'),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final t in recommendedPresets.where(
                    (t) => t.supportedBy(capabilities),
                  ))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        avatar: Icon(t.icon, size: 18),
                        label: Text(t.name),
                        onPressed: () => _edit(context, draft: t.create()),
                      ),
                    ),
                ],
              ),
            ),
            if (presets.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  '아직 프리셋이 없습니다.\n+ 버튼으로 만들어 보세요.',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
        itemBuilder: (context, i) {
          final p = presets[i];
          return PresetCard(
            key: ValueKey(p.id),
            preset: p,
            index: i,
            active: p.id == active?.id,
            selected: selecting ? _selected.contains(p.id) : null,
            onSelect: () => _select(p.id),
            onLongPress: () => _select(p.id),
            onToggle: (v) =>
                ref.read(presetsProvider.notifier).toggle(p.id, v),
            onEdit: () => _edit(context, preset: p),
            onTune: () => startTuning(context, ref, p, isNew: false),
            onCopy: () async {
              final copy = await ref
                  .read(presetsProvider.notifier)
                  .duplicate(p.id);
              if (context.mounted) _edit(context, preset: copy);
            },
          );
        },
      ),
    );
    // 선택 모드에서 뒤로 가기는 선택만 해제합니다.
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: scaffold,
    );
  }
}
