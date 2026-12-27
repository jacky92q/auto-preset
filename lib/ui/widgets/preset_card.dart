import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/preset.dart';

/// 프리셋의 첫 글자 배지. 편집 화면과 Hero 로 이어집니다.
class PresetBadge extends StatelessWidget {
  const PresetBadge({super.key, required this.preset, required this.active});

  final Preset preset;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Hero(
      tag: 'badge-${preset.id}',
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? scheme.primary : Colors.transparent,
            border: Border.all(color: scheme.primary, width: 1.5),
          ),
          child: Text(
            preset.name.isEmpty ? '?' : preset.name.characters.first,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: active ? scheme.onPrimary : scheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class PresetCard extends StatefulWidget {
  const PresetCard({
    super.key,
    required this.preset,
    required this.index,
    required this.active,
    required this.onToggle,
    required this.onEdit,
    required this.onTune,
    required this.onCopy,
    required this.onLongPress,
    this.selected,
    this.onSelect,
  });

  final Preset preset;
  final int index;
  final bool active;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onTune;
  final VoidCallback onCopy;
  final VoidCallback onLongPress;

  /// null 이 아니면 선택 모드이며 눌러서 선택/해제합니다.
  final bool? selected;
  final VoidCallback? onSelect;

  @override
  State<PresetCard> createState() => _PresetCardState();
}

class _PresetCardState extends State<PresetCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final preset = widget.preset;
    final theme = Theme.of(context);
    final selecting = widget.selected != null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: selecting
            ? widget.onSelect
            : () => setState(() => _expanded = !_expanded),
        onLongPress: selecting ? widget.onSelect : widget.onLongPress,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: preset.enabled ? 1 : 0.45,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      PresetBadge(preset: preset, active: widget.active),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              preset.name,
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              '${widget.index + 1}순위${widget.active ? ' · 적용 중' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (selecting)
                        Checkbox(
                          value: widget.selected,
                          onChanged: (_) => widget.onSelect?.call(),
                        )
                      else ...[
                        Switch(
                          value: preset.enabled,
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            widget.onToggle(v);
                          },
                        ),
                        ReorderableDragStartListener(
                          index: widget.index,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_expanded && !selecting) ...[
                    const Divider(height: 24),
                    Text('조건', style: theme.textTheme.labelLarge),
                    for (final e in preset.conditions.entries)
                      Text(
                        describeCondition(
                          e.key,
                          Map<String, dynamic>.from(e.value as Map),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text('설정', style: theme.textTheme.labelLarge),
                    for (final e in preset.actions.entries)
                      Text(describeAction(e.key, e.value)),
                    if (preset.branches.isNotEmpty)
                      Text('조건 분기 ${preset.branches.length}개'),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: widget.onTune,
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          label: const Text('실제로 맞추기'),
                        ),
                        TextButton(
                          onPressed: widget.onCopy,
                          child: const Text('복사'),
                        ),
                        TextButton(
                          onPressed: widget.onEdit,
                          child: const Text('편집'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
