import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/preset.dart';

class DeviceStatus {
  const DeviceStatus({
    this.lux,
    this.hasLightSensor = true,
    this.battery,
    this.charging = false,
    this.foregroundApp,
    this.foregroundLabel,
    this.automationEnabled = false,
    this.serviceRunning = false,
    this.activePresetId,
    this.failedActions = const [],
    this.capturing = false,
    this.captureReady = false,
    this.learnedReady = false,
    this.states = const {},
  });

  factory DeviceStatus.fromMap(Map<dynamic, dynamic> m) => DeviceStatus(
    lux: (m['lux'] as num?)?.toDouble(),
    hasLightSensor: m['hasLightSensor'] as bool? ?? true,
    battery: m['battery'] as int?,
    charging: m['charging'] as bool? ?? false,
    foregroundApp: m['foregroundApp'] as String?,
    foregroundLabel: m['foregroundLabel'] as String?,
    automationEnabled: m['automationEnabled'] as bool? ?? false,
    serviceRunning: m['serviceRunning'] as bool? ?? false,
    activePresetId: m['activePresetId'] as String?,
    failedActions: (m['failedActions'] as List?)?.cast<String>() ?? const [],
    capturing: m['capturing'] as bool? ?? false,
    captureReady: m['captureReady'] as bool? ?? false,
    learnedReady: m['learnedReady'] as bool? ?? false,
    states: (m['states'] as Map?)?.cast<String, String>() ?? const {},
  );

  final double? lux;
  final bool hasLightSensor;
  final int? battery;
  final bool charging;
  final String? foregroundApp;
  final String? foregroundLabel;
  final bool automationEnabled;
  final bool serviceRunning;
  final String? activePresetId;
  final List<String> failedActions;
  final bool capturing;
  final bool captureReady;
  final bool learnedReady;
  final Map<String, String> states;
}

/// 기기에서 지원하는 조건·설정 키. iOS 등은 지원하는 것만 돌려주면 UI 가 맞춰집니다.
class Capabilities {
  const Capabilities(this.conditions, this.actions, [this.maxima = const {}]);

  /// 조회 전이거나 지원 정보를 알 수 없을 때. 폴드는 확인된 기기에만 보여줍니다.
  Capabilities.fallback()
    : conditions = conditionLabels.keys.where((k) => k != 'fold').toSet(),
      actions = actionLabels.keys.toSet(),
      maxima = const {};

  final Set<String> conditions;
  final Set<String> actions;

  /// 이 기기의 음량 단계 수와 밝기 최댓값(액션 키별).
  final Map<String, int> maxima;
}

class InstalledApp {
  const InstalledApp(this.package, this.label);
  final String package;
  final String label;
}

/// 플랫폼 추상화. iOS 등을 추가할 때는 이 클래스를 구현합니다.
abstract class AutoPresetPlatform {
  factory AutoPresetPlatform() =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? AndroidAutoPresetPlatform()
      : UnsupportedAutoPresetPlatform();

  Stream<DeviceStatus> status();
  Future<void> syncPresets(String json);
  Future<void> setAutomationEnabled(bool enabled);
  Future<Map<String, bool>> permissions();
  Future<void> openPermission(String id);
  Future<List<InstalledApp>> installedApps();
  Future<void> startCapture(String draft);
  Future<void> finishCapture({required bool save});
  Future<String?> takeCaptureResult();
  Future<Capabilities> capabilities();
  Future<void> testToast();

  /// 적용 중 사용자가 바꾼 값 목록(JSON 배열). 없으면 null.
  Future<String?> takeLearned();
}

class AndroidAutoPresetPlatform implements AutoPresetPlatform {
  static const _methods = MethodChannel('autopreset/methods');
  static const _events = EventChannel('autopreset/status');

  @override
  Stream<DeviceStatus> status() => _events.receiveBroadcastStream().map(
    (e) => DeviceStatus.fromMap(e as Map<dynamic, dynamic>),
  );

  @override
  Future<void> syncPresets(String json) =>
      _methods.invokeMethod('syncPresets', json);

  @override
  Future<void> setAutomationEnabled(bool enabled) =>
      _methods.invokeMethod('setAutomationEnabled', enabled);

  @override
  Future<void> startCapture(String draft) =>
      _methods.invokeMethod('startCapture', draft);

  @override
  Future<void> finishCapture({required bool save}) =>
      _methods.invokeMethod('finishCapture', save);

  @override
  Future<String?> takeCaptureResult() =>
      _methods.invokeMethod<String>('takeCaptureResult');

  @override
  Future<Capabilities> capabilities() async {
    final m = await _methods.invokeMapMethod<String, dynamic>(
      'getCapabilities',
    );
    return Capabilities(
      (m!['conditions'] as List).cast<String>().toSet(),
      (m['actions'] as List).cast<String>().toSet(),
      Map<String, int>.from(m['maxima'] as Map),
    );
  }

  @override
  Future<void> testToast() => _methods.invokeMethod('testToast');

  @override
  Future<String?> takeLearned() => _methods.invokeMethod<String>('takeLearned');

  @override
  Future<Map<String, bool>> permissions() async =>
      await _methods.invokeMapMethod<String, bool>('getPermissions') ?? {};

  @override
  Future<void> openPermission(String id) =>
      _methods.invokeMethod('openPermission', id);

  @override
  Future<List<InstalledApp>> installedApps() async {
    final list = await _methods.invokeListMethod<Map>('getInstalledApps') ?? [];
    return [
      for (final m in list)
        InstalledApp(m['package'] as String, m['label'] as String),
    ];
  }
}

class UnsupportedAutoPresetPlatform implements AutoPresetPlatform {
  @override
  Stream<DeviceStatus> status() => Stream.value(const DeviceStatus());

  @override
  Future<void> syncPresets(String json) async {}

  @override
  Future<void> setAutomationEnabled(bool enabled) async {}

  @override
  Future<Map<String, bool>> permissions() async => {};

  @override
  Future<void> openPermission(String id) async {}

  @override
  Future<List<InstalledApp>> installedApps() async => [];

  @override
  Future<void> startCapture(String draft) async {}

  @override
  Future<void> finishCapture({required bool save}) async {}

  @override
  Future<String?> takeCaptureResult() async => null;

  @override
  Future<Capabilities> capabilities() async => Capabilities.fallback();

  @override
  Future<void> testToast() async {}

  @override
  Future<String?> takeLearned() async => null;
}
