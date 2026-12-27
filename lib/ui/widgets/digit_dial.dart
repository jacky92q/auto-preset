import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 자리마다 돌리거나 ▲▼ 로 한 칸씩 맞추는 숫자 다이얼. 값은 0~[max] 입니다.
class DigitDial extends StatefulWidget {
  const DigitDial({
    super.key,
    required this.value,
    required this.max,
    required this.onChanged,
    this.unit = '',
    this.note,
  });

  final int value;
  final int max;
  final ValueChanged<int> onChanged;
  final String unit;

  /// 다이얼 옆에 붙는 보조 설명(퍼센트, 기기 값 등).
  final String? note;

  @override
  State<DigitDial> createState() => _DigitDialState();
}

class _DigitDialState extends State<DigitDial> {
  static const _extent = 40.0;

  late int _value = widget.value.clamp(0, widget.max);
  late final List<int> _places = [
    for (var p = '${widget.max}'.length - 1; p >= 0; p--)
      int.parse('1${'0' * p}'),
  ];
  late final List<FixedExtentScrollController> _wheels = [
    for (final place in _places)
      FixedExtentScrollController(initialItem: _digit(place)),
  ];
  bool _syncing = false;

  int _digit(int place) => _value ~/ place % 10;

  /// 맨 앞자리는 최댓값을 넘는 숫자를 만들지 않습니다.
  int _count(int place) =>
      place == _places.first ? widget.max ~/ place + 1 : 10;

  void _set(int next) {
    final clamped = next.clamp(0, widget.max);
    if (clamped == _value) return;
    HapticFeedback.selectionClick();
    setState(() => _value = clamped);
    widget.onChanged(clamped);
  }

  void _onWheel() {
    if (_syncing) return;
    var next = 0;
    for (var i = 0; i < _places.length; i++) {
      next += _wheels[i].selectedItem * _places[i];
    }
    _set(next);
  }

  /// 최댓값에 걸렸거나 버튼으로 바꾼 값에 바퀴를 맞춥니다.
  void _sync() {
    _syncing = true;
    for (var i = 0; i < _places.length; i++) {
      if (_wheels[i].selectedItem != _digit(_places[i])) {
        _wheels[i].jumpToItem(_digit(_places[i]));
      }
    }
    _syncing = false;
  }

  void _step(int delta) {
    _set(_value + delta);
    _sync();
  }

  @override
  void dispose() {
    for (final c in _wheels) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _places.length; i++)
          SizedBox(
            width: 48,
            child: Column(
              children: [
                IconButton(
                  key: ValueKey('up-${_places[i]}'),
                  tooltip: '${_places[i]} 올리기',
                  onPressed: _value < widget.max
                      ? () => _step(_places[i])
                      : null,
                  icon: const Icon(Icons.keyboard_arrow_up),
                ),
                Container(
                  height: _extent * 3,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        height: _extent,
                        decoration: BoxDecoration(
                          border: Border.all(color: theme.colorScheme.outline),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      NotificationListener<ScrollEndNotification>(
                        onNotification: (_) {
                          // 다른 바퀴가 도는 중일 수 있어 다음 프레임에 맞춥니다.
                          if (!_syncing) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) _sync();
                            });
                          }
                          return false;
                        },
                        child: ListWheelScrollView.useDelegate(
                          controller: _wheels[i],
                          itemExtent: _extent,
                          physics: const FixedExtentScrollPhysics(),
                          overAndUnderCenterOpacity: 0.3,
                          onSelectedItemChanged: (_) => _onWheel(),
                          childDelegate: ListWheelChildBuilderDelegate(
                            childCount: _count(_places[i]),
                            builder: (_, d) => Center(
                              child: Text(
                                '$d',
                                style: theme.textTheme.headlineSmall,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('down-${_places[i]}'),
                  tooltip: '${_places[i]} 내리기',
                  onPressed: _value > 0 ? () => _step(-_places[i]) : null,
                  icon: const Icon(Icons.keyboard_arrow_down),
                ),
              ],
            ),
          ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$_value${widget.unit}',
                style: theme.textTheme.titleLarge,
              ),
              if (widget.note != null)
                Text(widget.note!, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
