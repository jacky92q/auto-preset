import 'options.dart';

/// 프리셋 모델. JSON 구조는 네이티브(Kotlin) `Preset` 과 공유합니다.
///
/// conditions: light{min,max} · battery{min,max,charging} · apps{packages,labels} · time{start,end,days}
/// actions: brightness{auto,level} · timeoutSec · mediaVolume · ringVolume ·
///          notificationVolume · ringerMode · autoRotate
class Preset {
  const Preset({
    required this.id,
    required this.name,
    this.enabled = true,
    this.priority = 0,
    this.restore = true,
    this.learn = true,
    this.conditions = const {},
    this.actions = const {},
    this.branches = const [],
  });

  factory Preset.fromJson(Map<String, dynamic> json) => Preset(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    priority: json['priority'] as int? ?? 0,
    restore: json['restore'] as bool? ?? true,
    learn: json['learn'] as bool? ?? true,
    conditions: Map<String, dynamic>.from(json['conditions'] as Map? ?? {}),
    // 다크 모드 액션은 지원을 중단했습니다.
    actions: Map<String, dynamic>.from(json['actions'] as Map? ?? {})
      ..remove('darkMode'),
    branches: [
      for (final b in json['branches'] as List? ?? const [])
        Map<String, dynamic>.from(b as Map),
    ],
  );

  final String id;
  final String name;
  final bool enabled;
  final int priority;
  final bool restore;

  /// 적용 중 사용자가 바꾼 설정값을 이 프리셋에 저장합니다.
  final bool learn;
  final Map<String, dynamic> conditions;
  final Map<String, dynamic> actions;

  /// {conditions, actions} 목록. 처음으로 만족하는 분기가 기본 설정을 덮어씁니다.
  final List<Map<String, dynamic>> branches;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'enabled': enabled,
    'priority': priority,
    'restore': restore,
    'learn': learn,
    'conditions': conditions,
    'actions': actions,
    'branches': branches,
  };

  Preset copyWith({
    String? name,
    bool? enabled,
    int? priority,
    bool? restore,
    bool? learn,
    Map<String, dynamic>? conditions,
    Map<String, dynamic>? actions,
    List<Map<String, dynamic>>? branches,
  }) => Preset(
    id: id,
    name: name ?? this.name,
    enabled: enabled ?? this.enabled,
    priority: priority ?? this.priority,
    restore: restore ?? this.restore,
    learn: learn ?? this.learn,
    conditions: conditions ?? this.conditions,
    actions: actions ?? this.actions,
    branches: branches ?? this.branches,
  );
}

final conditionLabels = <String, String>{
  'apps': '실행 중인 앱',
  'light': '조도',
  'battery': '배터리',
  'time': '시간대',
  for (final e in stateConditions.entries) e.key: e.value.$1,
};

const actionLabels = {
  'brightness': '화면 밝기',
  'timeoutSec': '화면 자동 꺼짐',
  'blueFilter': '블루라이트 필터',
  'extraDim': '화면 추가 어둡게',
  'ringerMode': '소리 모드',
  'dnd': '방해 금지',
  'mediaVolume': '미디어 음량',
  'ringVolume': '벨소리 음량',
  'notificationVolume': '알림 음량',
  'alarmVolume': '알람 음량',
  'touchSound': '터치음',
  'haptics': '터치 진동',
  'autoRotate': '화면 자동 회전',
  'fontScale': '글자 크기',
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
      final option = stateConditions[key];
      if (option == null) return key;
      return (v['values'] as List).map((x) => option.$2[x] ?? x).join(' 또는 ');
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
    case 'autoRotate' || 'touchSound' || 'haptics' || 'dnd':
      return '$label ${v == true ? '켜기' : '끄기'}';
    case 'ringerMode':
      return const {'normal': '소리', 'vibrate': '진동', 'silent': '무음'}[v] ?? '$v';
    default:
      return '$label $v%';
  }
}

/// 네이티브가 알려 준 변경({id, branch, actions})을 반영합니다.
Preset applyLearned(Preset preset, Map<String, dynamic> patch) {
  if (preset.id != patch['id']) return preset;
  final index = patch['branch'] as int;
  final actions = {...preset.actions};
  final branches = [...preset.branches];
  final branch = index >= 0 && index < branches.length ? branches[index] : null;
  final branchActions = Map<String, dynamic>.from(
    branch?['actions'] as Map? ?? {},
  );
  for (final e in (patch['actions'] as Map).entries) {
    final key = e.key as String;
    (branchActions.containsKey(key) ? branchActions : actions)[key] = e.value;
  }
  if (branch != null) {
    branches[index] = {...branch, 'actions': branchActions};
  }
  return preset.copyWith(actions: actions, branches: branches);
}
