import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';

const _permissions = {
  'writeSettings': ('시스템 설정 변경', '밝기, 화면 꺼짐, 자동 회전'),
  'usageAccess': ('사용 정보 접근', '실행 중인 앱 감지'),
  'dndAccess': ('방해 금지 접근', '무음 모드 전환'),
  'notifications': ('알림', '실행 상태 알림 표시'),
  'batteryOptimization': ('배터리 최적화 제외', '백그라운드에서 계속 동작'),
  'overlay': ('다른 앱 위에 표시 (선택)', '예쁜 적용 알림. 없으면 시스템 토스트'),
};

const _adbCommand =
    'adb shell pm grant com.jacky92q.autopreset android.permission.WRITE_SECURE_SETTINGS';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final granted = ref.watch(permissionsProvider).value ?? const {};
    final mode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('권한·설정')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final e in _permissions.entries)
            Card(
              child: ListTile(
                leading: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Icon(
                    granted[e.key] == true
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    key: ValueKey(granted[e.key]),
                  ),
                ),
                title: Text(e.value.$1),
                subtitle: Text(e.value.$2),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => ref.read(platformProvider).openPermission(e.key),
              ),
            ),
          Card(
            child: ListTile(
              title: Text(
                granted['secureSettings'] == true
                    ? '다크 모드 전환: 허용됨 (실험적)'
                    : '다크 모드 전환 (선택, ADB 필요)',
              ),
              subtitle: const Text(_adbCommand),
              trailing: const Icon(Icons.copy),
              onTap: () {
                Clipboard.setData(const ClipboardData(text: _adbCommand));
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('명령어를 복사했습니다.')));
              },
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.dark, label: Text('다크')),
              ButtonSegment(value: ThemeMode.light, label: Text('라이트')),
              ButtonSegment(value: ThemeMode.system, label: Text('시스템')),
            ],
            selected: {mode},
            onSelectionChanged: (s) =>
                ref.read(themeModeProvider.notifier).set(s.first),
          ),
        ],
      ),
    );
  }
}
