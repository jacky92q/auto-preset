import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'state/providers.dart';
import 'ui/home_screen.dart';
import 'ui/permission_guide.dart';
import 'ui/settings_screen.dart';
import 'ui/theme.dart';
import 'ui/tuning.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [preferencesProvider.overrideWithValue(preferences)],
      child: const AutoPresetApp(),
    ),
  );
}

class AutoPresetApp extends ConsumerWidget {
  const AutoPresetApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'AutoPreset',
    debugShowCheckedModeBanner: false,
    theme: monochromeTheme(Brightness.light),
    darkTheme: monochromeTheme(Brightness.dark),
    themeMode: ref.watch(themeModeProvider),
    locale: const Locale('ko'),
    supportedLocales: const [Locale('ko')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: child!,
    ),
    home: const _Shell(),
  );
}

class _Shell extends ConsumerStatefulWidget {
  const _Shell();

  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  int _tab = 0;
  bool _guideChecked = false;
  bool _handling = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // 시스템 설정 화면에서 돌아오면 권한 상태를 다시 읽습니다.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(permissionsProvider),
    );
    // 앱을 켤 때 필요한 권한이 없으면 한 번 안내합니다.
    ref.listenManual(permissionsProvider, fireImmediately: true, (_, next) {
      final granted = next.value;
      if (granted == null || _guideChecked) return;
      _guideChecked = true;
      if (!needsGuide(granted)) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => const PermissionGuide(),
          ),
        );
      });
    });
    ref.listenManual(statusProvider, (_, next) {
      if (next.value?.captureReady ?? false) _handleCapture();
      if (next.value?.learnedReady ?? false) {
        ref.read(presetsProvider.notifier).pull();
      }
    });
  }

  Future<void> _handleCapture() async {
    if (_handling) return;
    _handling = true;
    final raw = await ref.read(platformProvider).takeCaptureResult();
    if (raw != null && mounted) await openCaptureResult(context, ref, raw);
    _handling = false;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: _tab == 0 ? const HomeScreen() : const SettingsScreen(),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.tune), label: '홈'),
        NavigationDestination(
          icon: Icon(Icons.verified_user_outlined),
          label: '권한·설정',
        ),
      ],
    ),
  );
}
