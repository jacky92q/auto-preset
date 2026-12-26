import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';

const permissionInfo = {
  'writeSettings': ('시스템 설정 변경', '밝기, 화면 꺼짐, 자동 회전'),
  'notifications': ('알림', '실행 상태와 저장 버튼 표시'),
  'usageAccess': ('사용 정보 접근', '실행 중인 앱 감지'),
  'dndAccess': ('방해 금지 접근', '무음 모드 전환'),
  'batteryOptimization': ('배터리 최적화 제외', '백그라운드에서 계속 동작'),
  'overlay': ('다른 앱 위에 표시 (선택)', '적용 알림과 떠 있는 저장 버튼'),
};

/// 선택 권한을 뺀 나머지 중 하나라도 없으면 안내합니다.
bool needsGuide(Map<String, bool> granted) =>
    permissionInfo.keys.any((k) => k != 'overlay' && granted[k] == false);

class PermissionGuide extends ConsumerWidget {
  const PermissionGuide({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final granted = ref.watch(permissionsProvider).value ?? const {};
    final keys = permissionInfo.keys.toList();
    final done = keys.where((k) => granted[k] == true).length;
    final next = keys.where((k) => granted[k] != true).firstOrNull;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('시작하기 전에')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('자동으로 설정을 바꾸려면 아래 권한이 필요해요. ($done/${keys.length})'),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(end: done / keys.length),
            duration: const Duration(milliseconds: 400),
            builder: (_, v, _) => LinearProgressIndicator(value: v),
          ),
          const SizedBox(height: 12),
          for (final (i, key) in keys.indexed)
            Card(
              child: ListTile(
                leading: granted[key] == true
                    ? const Icon(Icons.check_circle)
                    : CircleAvatar(radius: 12, child: Text('${i + 1}')),
                title: Text(permissionInfo[key]!.$1),
                subtitle: Text(permissionInfo[key]!.$2),
                trailing: granted[key] == true
                    ? null
                    : key == next
                    ? FilledButton(
                        onPressed: () =>
                            ref.read(platformProvider).openPermission(key),
                        child: const Text('허용'),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: () => ref.read(platformProvider).openPermission(key),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(next == null ? '시작하기' : '나중에 하기'),
          ),
        ),
      ),
    );
  }
}
