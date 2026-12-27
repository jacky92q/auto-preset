import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/preset.dart';
import '../platform/auto_preset_platform.dart';

final preferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('main() 에서 override 합니다.'),
);

final platformProvider = Provider<AutoPresetPlatform>(
  (ref) => AutoPresetPlatform(),
);

final statusProvider = StreamProvider<DeviceStatus>(
  (ref) => ref.watch(platformProvider).status(),
);

final permissionsProvider = FutureProvider<Map<String, bool>>(
  (ref) => ref.watch(platformProvider).permissions(),
);

final capabilitiesProvider = FutureProvider<Capabilities>(
  (ref) => ref.watch(platformProvider).capabilities(),
);

final installedAppsProvider = FutureProvider.autoDispose<List<InstalledApp>>(
  (ref) => ref.watch(platformProvider).installedApps(),
);

/// 프리셋 목록. 앞에 있을수록 우선순위가 높습니다.
class PresetsNotifier extends Notifier<List<Preset>> {
  static const _key = 'presets';

  @override
  List<Preset> build() {
    var list = <Preset>[];
    final raw = ref.watch(preferencesProvider).getString(_key);
    if (raw != null) {
      try {
        list = [
          for (final e in jsonDecode(raw) as List)
            Preset.fromJson(e as Map<String, dynamic>),
        ]..sort((a, b) => b.priority.compareTo(a.priority));
      } on Object catch (e) {
        debugPrint('저장된 프리셋을 읽지 못했습니다: $e');
      }
    }
    Future.microtask(pull);
    return list;
  }

  String _encode(List<Preset> list) =>
      jsonEncode([for (final p in list) p.toJson()]);

  /// 네이티브가 모아 둔 변경을 반영한 뒤 저장하고 다시 내려보냅니다.
  Future<void> pull() async {
    final platform = ref.read(platformProvider);
    final raw = await platform.takeLearned();
    if (raw != null) {
      for (final patch in (jsonDecode(raw) as List)) {
        state = [
          for (final p in state)
            applyLearned(p, patch as Map<String, dynamic>),
        ];
      }
    }
    final json = _encode(state);
    await ref.read(preferencesProvider).setString(_key, json);
    await platform.syncPresets(json);
  }

  /// 화면은 바로 바꾸고 저장은 뒤이어 합니다.
  Future<void> _commit(List<Preset> list) {
    state = [
      for (var i = 0; i < list.length; i++)
        list[i].copyWith(priority: list.length - i),
    ];
    return pull();
  }

  /// [position] 은 0 부터 시작하는 우선순위 위치입니다.
  Future<void> save(Preset preset, int position) async {
    // 편집해서 저장하는 값이 이전에 자동 반영된 값보다 우선합니다.
    await pull();
    final list = state.where((p) => p.id != preset.id).toList();
    list.insert(position.clamp(0, list.length), preset);
    return _commit(list);
  }

  Future<void> remove(String id) => removeAll({id});

  Future<void> removeAll(Set<String> ids) =>
      _commit(state.where((p) => !ids.contains(p.id)).toList());

  Future<void> toggle(String id, bool enabled) => _commit([
    for (final p in state) p.id == id ? p.copyWith(enabled: enabled) : p,
  ]);

  /// 바로 아래에 꺼진 상태의 복사본을 만듭니다.
  Future<Preset> duplicate(String id) async {
    final index = state.indexWhere((p) => p.id == id);
    final source = state[index];
    final copy = Preset.fromJson({
      ...jsonDecode(jsonEncode(source.toJson())) as Map<String, dynamic>,
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'name': '${source.name} 복사본',
      'enabled': false,
    });
    await _commit([...state]..insert(index + 1, copy));
    return copy;
  }

  Future<void> reorder(int oldIndex, int newIndex) {
    final list = [...state];
    list.insert(newIndex, list.removeAt(oldIndex));
    return _commit(list);
  }
}

final presetsProvider = NotifierProvider<PresetsNotifier, List<Preset>>(
  PresetsNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final name = ref.watch(preferencesProvider).getString('themeMode');
    return ThemeMode.values.asNameMap()[name] ?? ThemeMode.dark;
  }

  void set(ThemeMode mode) {
    state = mode;
    ref.read(preferencesProvider).setString('themeMode', mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
