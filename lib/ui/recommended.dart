import 'package:material_ui/material_ui.dart';

import '../models/preset.dart';
import 'tuning.dart';

class RecommendedPreset {
  const RecommendedPreset(this.name, this.icon, this.conditions, this.actions);

  final String name;
  final IconData icon;
  final Map<String, dynamic> conditions;
  final Map<String, dynamic> actions;

  Preset create() => Preset(
    id: newPresetId(),
    name: name,
    conditions: {...conditions},
    actions: {...actions},
  );
}

const _everyDay = <int>[];

/// 앱 조건은 사용자마다 달라 넣지 않습니다.
const recommendedPresets = [
  RecommendedPreset(
    '취침',
    Icons.bedtime_outlined,
    {
      'time': {'start': 1380, 'end': 420, 'days': _everyDay},
    },
    {
      'brightness': {'auto': false, 'level': 10},
      'ringerMode': 'vibrate',
      'mediaVolume': 20,
      'timeoutSec': 30,
    },
  ),
  RecommendedPreset(
    '어두운 곳',
    Icons.nightlight_outlined,
    {
      'light': {'max': 15},
    },
    {
      'brightness': {'auto': false, 'level': 8},
    },
  ),
  RecommendedPreset(
    '햇빛 아래',
    Icons.wb_sunny_outlined,
    {
      'light': {'min': 1000},
    },
    {
      'brightness': {'auto': false, 'level': 100},
      'timeoutSec': 120,
    },
  ),
  RecommendedPreset(
    '배터리 절약',
    Icons.battery_saver,
    {
      'battery': {'max': 20, 'charging': false},
    },
    {
      'brightness': {'auto': false, 'level': 30},
      'timeoutSec': 30,
      'autoRotate': false,
    },
  ),
  RecommendedPreset(
    '업무 시간',
    Icons.work_outline,
    {
      'time': {
        'start': 540,
        'end': 1080,
        'days': [1, 2, 3, 4, 5],
      },
    },
    {'ringerMode': 'vibrate'},
  ),
  RecommendedPreset(
    '충전 중',
    Icons.bolt_outlined,
    {
      'battery': {'charging': true},
    },
    {'timeoutSec': 600},
  ),
];
