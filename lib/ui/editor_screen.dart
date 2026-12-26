import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/preset.dart';
import '../state/providers.dart';
import 'branch_screen.dart';
import 'tuning.dart';
import 'widgets/preset_card.dart';
import 'widgets/rule_lists.dart';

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
      (_draft.actions.isNotEmpty || _draft.branches.isNotEmpty);

  void _setBranches(List<Map<String, dynamic>> branches) =>
      setState(() => _draft = _draft.copyWith(branches: branches));

  Future<void> _editBranch(int? index) async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => BranchScreen(
          branch: index == null ? null : _draft.branches[index],
        ),
      ),
    );
    if (result == null || !mounted) return;
    final list = [..._draft.branches];
    index == null ? list.add(result) : list[index] = result;
    _setBranches(list);
  }

  /// 조도에 따른 밝기 3단계: 30 lux 이하 / 300 lux 이하 / 그 밖(기본 설정).
  void _addLightSteps() {
    Map<String, dynamic> step(int lux, int level) => {
      'conditions': {
        'light': {'max': lux},
      },
      'actions': {
        'brightness': {'auto': false, 'level': level},
      },
    };
    setState(
      () => _draft = _draft.copyWith(
        actions: {
          'brightness': {'auto': false, 'level': 70},
          ..._draft.actions,
        },
        branches: [..._draft.branches, step(30, 15), step(300, 40)],
      ),
    );
  }

  String _describeBranch(Map<String, dynamic> branch) {
    final conditions = (branch['conditions'] as Map).entries.map(
      (e) => describeCondition(
        e.key as String,
        Map<String, dynamic>.from(e.value as Map),
      ),
    );
    final actions = (branch['actions'] as Map).entries.map(
      (e) => describeAction(e.key as String, e.value),
    );
    return '${conditions.join(' · ')}\n→ ${actions.join(', ')}';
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
    final hasLight =
        ref.watch(capabilitiesProvider).value?.conditions.contains('light') ??
        true;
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
              ConditionList(
                conditions: _draft.conditions,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(conditions: v)),
              ),
            ],
          ),
          _Step(
            title: '3. 변경할 설정',
            children: [
              ActionList(
                actions: _draft.actions,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(actions: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('조건을 벗어나면 이전 값으로 복원'),
                value: _draft.restore,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(restore: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('적용 중 바꾼 값 저장'),
                subtitle: const Text('밝기·음량 등을 직접 바꾸면 이 프리셋에 반영해요.'),
                value: _draft.learn,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(learn: v)),
              ),
            ],
          ),
          _Step(
            title: '4. 조건 분기 (선택)',
            children: [
              const Text('위에서부터 처음 맞는 분기 하나를 적용하고, 없으면 3번 설정을 씁니다.'),
              for (final (i, branch) in _draft.branches.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_describeBranch(branch)),
                  onTap: () => _editBranch(i),
                  trailing: Wrap(
                    children: [
                      if (i > 0)
                        IconButton(
                          tooltip: '위로',
                          icon: const Icon(Icons.keyboard_arrow_up),
                          onPressed: () {
                            final list = [..._draft.branches];
                            list.insert(i - 1, list.removeAt(i));
                            _setBranches(list);
                          },
                        ),
                      IconButton(
                        tooltip: '제거',
                        icon: const Icon(Icons.close),
                        onPressed: () => _setBranches(
                          [..._draft.branches]..removeAt(i),
                        ),
                      ),
                    ],
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => _editBranch(null),
                icon: const Icon(Icons.call_split),
                label: const Text('분기 추가'),
              ),
              if (hasLight && _draft.branches.isEmpty)
                TextButton(
                  onPressed: _addLightSteps,
                  child: const Text('조도별 밝기 3단계 자동 추가'),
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
