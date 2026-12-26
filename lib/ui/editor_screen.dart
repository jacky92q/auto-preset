import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/preset.dart';
import '../state/providers.dart';
import 'tuning.dart';
import 'widgets/preset_card.dart';
import 'widgets/sheets.dart';

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key, this.preset, this.draft});

  /// 저장돼 있는 프리셋. 새로 만들 때는 null.
  final Preset? preset;

  /// 미리 채워 둘 값(추천 프리셋, 직접 맞춘 결과).
  final Preset? draft;

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  late Preset _draft =
      widget.draft ?? widget.preset ?? Preset(id: newPresetId(), name: '');
  late final _name = TextEditingController(text: _draft.name);
  late int _position;

  @override
  void initState() {
    super.initState();
    final list = ref.read(presetsProvider);
    final index = list.indexWhere((p) => p.id == _draft.id);
    _position = index < 0 ? list.length : index;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _draft.conditions.isNotEmpty &&
      _draft.actions.isNotEmpty;

  Future<void> _editCondition(String? kind) async {
    final key =
        kind ??
        await pickKind(context, '조건 추가', {
          for (final e in conditionLabels.entries)
            if (!_draft.conditions.containsKey(e.key)) e.key: e.value,
        });
    if (key == null || !mounted) return;
    final current = _draft.conditions[key] as Map?;
    final value = await editCondition(
      context,
      key,
      current == null ? null : Map<String, dynamic>.from(current),
    );
    if (value == null || !mounted) return;
    setState(
      () => _draft = _draft.copyWith(
        conditions: {..._draft.conditions, key: value},
      ),
    );
  }

  Future<void> _editAction(String? kind) async {
    final key =
        kind ??
        await pickKind(context, '변경할 설정 추가', {
          for (final e in actionLabels.entries)
            if (!_draft.actions.containsKey(e.key)) e.key: e.value,
        });
    if (key == null || !mounted) return;
    final value = await editAction(context, key, _draft.actions[key]);
    if (value == null || !mounted) return;
    setState(
      () => _draft = _draft.copyWith(actions: {..._draft.actions, key: value}),
    );
  }

  Future<void> _tune() async {
    final started = await startTuning(
      context,
      ref,
      _draft.copyWith(name: _name.text.trim()),
      isNew: widget.preset == null,
    );
    if (started && mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    HapticFeedback.mediumImpact();
    await ref
        .read(presetsProvider.notifier)
        .save(_draft.copyWith(name: _name.text.trim()), _position);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('프리셋을 삭제할까요?'),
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
    if (ok != true) return;
    await ref.read(presetsProvider.notifier).remove(_draft.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final count = ref
        .watch(presetsProvider)
        .where((p) => p.id != _draft.id)
        .length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.preset == null ? '새 프리셋' : '프리셋 편집'),
        actions: [
          if (widget.preset != null)
            IconButton(
              tooltip: '삭제',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OutlinedButton.icon(
            onPressed: _tune,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('실제로 써보면서 맞추기'),
          ),
          _Step(
            title: '1. 이름 & 우선순위',
            children: [
              Row(
                children: [
                  PresetBadge(
                    preset: _draft.copyWith(name: _name.text),
                    active: false,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _name,
                      decoration: const InputDecoration(labelText: '이름'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(child: Text('우선순위 ${_position + 1}')),
                  IconButton(
                    tooltip: '우선순위 올리기',
                    onPressed: _position > 0
                        ? () => setState(() => _position--)
                        : null,
                    icon: const Icon(Icons.keyboard_arrow_up),
                  ),
                  IconButton(
                    tooltip: '우선순위 내리기',
                    onPressed: _position < count
                        ? () => setState(() => _position++)
                        : null,
                    icon: const Icon(Icons.keyboard_arrow_down),
                  ),
                ],
              ),
            ],
          ),
          _Step(
            title: '2. 조건 (모두 만족할 때)',
            children: [
              for (final e in _draft.conditions.entries)
                _Item(
                  text: describeCondition(
                    e.key,
                    Map<String, dynamic>.from(e.value as Map),
                  ),
                  onTap: () => _editCondition(e.key),
                  onRemove: () => setState(
                    () => _draft = _draft.copyWith(
                      conditions: {..._draft.conditions}..remove(e.key),
                    ),
                  ),
                ),
              if (_draft.conditions.length < conditionLabels.length)
                OutlinedButton.icon(
                  onPressed: () => _editCondition(null),
                  icon: const Icon(Icons.add),
                  label: const Text('조건 추가'),
                ),
            ],
          ),
          _Step(
            title: '3. 변경할 설정',
            children: [
              for (final e in _draft.actions.entries)
                _Item(
                  text: describeAction(e.key, e.value),
                  onTap: () => _editAction(e.key),
                  onRemove: () => setState(
                    () => _draft = _draft.copyWith(
                      actions: {..._draft.actions}..remove(e.key),
                    ),
                  ),
                ),
              if (_draft.actions.length < actionLabels.length)
                OutlinedButton.icon(
                  onPressed: () => _editAction(null),
                  icon: const Icon(Icons.add),
                  label: const Text('설정 추가'),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('조건을 벗어나면 이전 값으로 복원'),
                value: _draft.restore,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(restore: v)),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _valid ? _save : null,
            child: const Text('저장'),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    ),
  );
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
