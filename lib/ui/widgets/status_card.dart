import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/options.dart';
import '../../platform/auto_preset_platform.dart';

/// 실시간 기기 상태 카드.
class StatusCard extends StatelessWidget {
  const StatusCard({super.key, required this.status, this.activeName});

  final DeviceStatus status;
  final String? activeName;

  @override
  Widget build(BuildContext context) {
    final lux = status.lux;
    // 조도는 범위가 넓어 로그 스케일로 표시합니다(1 ~ 10,000 lux).
    final luxRatio = lux == null
        ? 0.0
        : (math.log(lux + 1) / math.log(10001)).clamp(0.0, 1.0);
    final battery = status.battery;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _Gauge(
                    ratio: luxRatio,
                    value: !status.hasLightSensor
                        ? '센서 없음'
                        : lux == null
                        ? '—'
                        : '${lux.round()}',
                    label: '조도 (lux)',
                  ),
                ),
                Expanded(
                  child: _Gauge(
                    ratio: (battery ?? 0) / 100,
                    value: battery == null ? '—' : '$battery%',
                    label: status.charging ? '충전 중' : '배터리',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Line('앱', status.foregroundLabel ?? '감지 안 됨'),
            for (final key in ['fold', 'audio'])
              if (status.states[key] case final value?)
                _Line(
                  stateConditions[key]!.$1,
                  stateConditions[key]!.$2[value] ?? value,
                ),
            _Line('적용 중', activeName ?? '없음'),
          ],
        ),
      ),
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({required this.ratio, required this.value, required this.label});

  final double ratio;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$label $value',
      child: Column(
        children: [
          SizedBox.square(
            dimension: 104,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.square(
                  dimension: 104,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: ratio),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => CircularProgressIndicator(
                      value: v,
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      backgroundColor: theme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
                Text(value, style: theme.textTheme.titleLarge),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(label, style: theme.textTheme.labelMedium),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        SizedBox(width: 72, child: Text(label)),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Align(
              key: ValueKey(value),
              alignment: Alignment.centerRight,
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
