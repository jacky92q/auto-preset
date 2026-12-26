import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';
import 'permission_guide.dart';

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
          for (final e in permissionInfo.entries)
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
              leading: const Icon(Icons.auto_awesome),
              title: const Text('적용 알림 미리보기'),
              subtitle: const Text('토스트가 보이는지 확인합니다.'),
              onTap: () => ref.read(platformProvider).testToast(),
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
