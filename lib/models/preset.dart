/// 프리셋 모델. JSON 구조는 네이티브(Kotlin) `Preset` 과 공유합니다.
///
/// conditions: light{min,max} · battery{min,max,charging} · apps{packages,labels} · time{start,end,days}
/// actions: brightness{auto,level} · timeoutSec · darkMode · mediaVolume · ringVolume ·
///          notificationVolume · ringerMode · autoRotate
class Preset {
  const Preset({
    required this.id,
    required this.name,
    this.enabled = true,
    this.priority = 0,
    this.restore = true,
    this.conditions = const {},
    this.actions = const {},
  });

  factory Preset.fromJson(Map<String, dynamic> json) => Preset(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    priority: json['priority'] as int? ?? 0,
    restore: json['restore'] as bool? ?? true,
    conditions: Map<String, dynamic>.from(json['conditions'] as Map? ?? {}),
    actions: Map<String, dynamic>.from(json['actions'] as Map? ?? {}),
  );

  final String id;
  final String name;
  final bool enabled;
  final int priority;
  final bool restore;
  final Map<String, dynamic> conditions;
  final Map<String, dynamic> actions;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'enabled': enabled,
    'priority': priority,
    'restore': restore,
    'conditions': conditions,
    'actions': actions,
  };

  Preset copyWith({
    String? name,
    bool? enabled,
    int? priority,
    bool? restore,
    Map<String, dynamic>? conditions,
    Map<String, dynamic>? actions,
  }) => Preset(
    id: id,
    name: name ?? this.name,
    enabled: enabled ?? this.enabled,
    priority: priority ?? this.priority,
    restore: restore ?? this.restore,
    conditions: conditions ?? this.conditions,
    actions: actions ?? this.actions,
  );
}

const conditionLabels = {
  'light': '조도',
  'battery': '배터리',
  'apps': '실행 중인 앱',
  'time': '시간대',
};

const actionLabels = {
  'brightness': '화면 밝기',
  'timeoutSec': '화면 자동 꺼짐',
  'darkMode': '다크 모드 (ADB 필요)',
  'ringerMode': '소리 모드',
  'mediaVolume': '미디어 음량',
  'ringVolume': '벨소리 음량',
  'notificationVolume': '알림 음량',
  'autoRotate': '화면 자동 회전',
};

const weekdayLabels = ['월', '화', '수', '목', '금', '토', '일'];

String formatMinute(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

String formatTimeout(int seconds) =>
    seconds < 60 ? '$seconds초' : '${seconds ~/ 60}분';

String describeCondition(String key, Map<String, dynamic> v) {
  switch (key) {
    case 'light':
      final min = v['min'], max = v['max'];
      if (min != null && max != null) return '조도 $min~$max lux';
      return min != null ? '조도 $min lux 이상' : '조도 $max lux 이하';
    case 'battery':
      final parts = [
        if (v['min'] != null) '${v['min']}% 이상',
        if (v['max'] != null) '${v['max']}% 이하',
        if (v['charging'] != null) v['charging'] == true ? '충전 중' : '미충전',
      ];
      return '배터리 ${parts.join(' · ')}';
    case 'apps':
      final labels = (v['labels'] as List?)?.cast<String>() ?? const [];
      return '앱 ${labels.join(', ')}';
    case 'time':
      final days = (v['days'] as List).cast<int>();
      final dayText = days.isEmpty || days.length == 7
          ? '매일'
          : days.map((d) => weekdayLabels[d - 1]).join('');
      return '$dayText ${formatMinute(v['start'] as int)}~${formatMinute(v['end'] as int)}';
    default:
      return key;
  }
}

String describeAction(String key, Object? v) {
  final label = actionLabels[key] ?? key;
  switch (key) {
    case 'brightness':
      final m = v as Map;
      return m['auto'] == true ? '자동 밝기' : '밝기 ${m['level']}%';
    case 'timeoutSec':
      return '$label ${formatTimeout(v as int)}';
    case 'darkMode':
      return v == true ? '다크 모드 켜기' : '다크 모드 끄기';
    case 'autoRotate':
      return v == true ? '자동 회전 켜기' : '자동 회전 끄기';
    case 'ringerMode':
      return const {'normal': '소리', 'vibrate': '진동', 'silent': '무음'}[v] ?? '$v';
    default:
      return '$label $v%';
  }
}
