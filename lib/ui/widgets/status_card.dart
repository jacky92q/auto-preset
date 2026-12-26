import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/options.dart';
import '../../models/preset.dart';
import '../../platform/auto_preset_platform.dart';

/// 타일 하나가 이 너비보다 좁아지지 않도록 한 줄의 개수를 정합니다.
const _minTileWidth = 96.0;

/// [count] 개를 한 줄 최대 [columns] 개로, 줄마다 개수가 고르게 나눕니다.
List<int> tileRows(int count, int columns) {
  if (count == 0) return [];
  final rows = (count / columns).ceil();
  return [
    for (var i = 0; i < rows; i++) count ~/ rows + (i < count % rows ? 1 : 0),
  ];
}

const _icons = {
  'apps': Icons.apps,
  'light': Icons.light_mode_outlined,
  'battery': Icons.battery_std,
  'time': Icons.schedule,
  'fold': Icons.unfold_more,
  'audio': Icons.headphones_outlined,
  'orientation': Icons.screen_rotation,
  'network': Icons.wifi,
  'mediaPlaying': Icons.play_circle_outline,
  'call': Icons.call_outlined,
  'powerSave': Icons.battery_saver,
  'faceDown': Icons.flip_to_back,
};

/// 실시간 기기 상태. 이 기기가 지원하는 조건을 모두 타일로 보여줍니다.
class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.status,
    required this.supported,
    this.activeName,
  });

  final DeviceStatus status;
  final Set<String> supported;
  final String? activeName;

  String _value(String key) {
    switch (key) {
      case 'apps':
        return status.foregroundLabel ?? '감지 안 됨';
      case 'light':
        return status.lux == null ? '—' : '${status.lux!.round()} lux';
      case 'battery':
        final level = status.battery;
        if (level == null) return '—';
        return status.charging ? '$level% 충전' : '$level%';
      case 'time':
        final now = DateTime.now();
        return '${weekdayLabels[now.weekday - 1]} '
            '${formatMinute(now.hour * 60 + now.minute)}';
      default:
        final value = status.states[key];
        return stateConditions[key]?.$2[value] ?? '—';
    }
  }

  /// 조도·배터리는 정도를 막대로도 보여줍니다.
  double? _ratio(String key) => switch (key) {
    // 조도는 범위가 넓어 로그 스케일을 씁니다(1 ~ 10,000 lux).
    'light' => (math.log((status.lux ?? 0) + 1) / math.log(10001)).clamp(0, 1),
    'battery' => (status.battery ?? 0) / 100,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final keys = conditionLabels.keys.where(supported.contains).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                // 글자를 키운 경우에는 타일도 넓게 잡습니다.
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final columns = math.max(
                  1,
                  math.min(
                    6,
                    constraints.maxWidth ~/ (_minTileWidth * scale),
                  ),
                );
                var next = 0;
                return Column(
                  children: [
                    for (final size in tileRows(keys.length, columns))
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final key in keys.sublist(next, next += size))
                              Expanded(
                                child: _Tile(
                                  icon: _icons[key] ?? Icons.tune,
                                  label: conditionLabels[key]!,
                                  value: _value(key),
                                  ratio: _ratio(key),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              '적용 중: ${activeName ?? '없음'}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    this.ratio,
  });

  final IconData icon;
  final String label;
  final String value;
  final double? ratio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$label $value',
      child: Container(
        margin: const EdgeInsets.all(3),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20),
            const SizedBox(height: 4),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                value,
                key: ValueKey(value),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall,
            ),
            if (ratio != null) ...[
              const SizedBox(height: 6),
              TweenAnimationBuilder<double>(
                tween: Tween(end: ratio),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: theme.colorScheme.outlineVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
