import 'package:material_ui/material_ui.dart';

import '../models/preset.dart';
import '../platform/auto_preset_platform.dart';
import 'tuning.dart';

class RecommendedPreset {
  const RecommendedPreset(this.name, this.icon, this.conditions, this.actions);

  final String name;
  final IconData icon;
  final Map<String, dynamic> conditions;
  final Map<String, dynamic> actions;

  bool supportedBy(Capabilities c) =>
      conditions.keys.every(c.conditions.contains) &&
      actions.keys.every(c.actions.contains);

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
  RecommendedPreset(
    '눈 편한 밤',
    Icons.visibility_outlined,
    {
      'time': {'start': 1260, 'end': 360, 'days': _everyDay},
    },
    {'blueFilter': 45, 'extraDim': 15},
  ),
  RecommendedPreset(
    '이어폰 연결',
    Icons.headphones_outlined,
    {
      'audio': {
        'values': ['wired', 'bluetooth'],
      },
    },
    {'mediaVolume': 40},
  ),
  RecommendedPreset(
    '가로 영상',
    Icons.stay_current_landscape_outlined,
    {
      'orientation': {
        'values': ['landscape'],
      },
      'mediaPlaying': {
        'values': ['on'],
      },
    },
    {'timeoutSec': 600, 'dnd': true},
  ),
  RecommendedPreset(
    '뒤집으면 조용히',
    Icons.do_not_disturb_on_outlined,
    {
      'faceDown': {
        'values': ['on'],
      },
    },
    {'dnd': true},
  ),
  RecommendedPreset(
    '펼쳐서 보기',
    Icons.unfold_more,
    {
      'fold': {
        'values': ['open'],
      },
    },
    {'timeoutSec': 300, 'autoRotate': true},
  ),
];
