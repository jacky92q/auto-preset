import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
}
