import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/dashboard_shell.dart';
import 'screens/login_screen.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const WorkOpsApp());
}

class WorkOpsApp extends StatefulWidget {
  const WorkOpsApp({super.key});

  @override
  State<WorkOpsApp> createState() => _WorkOpsAppState();
}

class _WorkOpsAppState extends State<WorkOpsApp> {
  final ApiClient _apiClient = ApiClient();
  AuthSession? _session;
  bool _offlineDemo = false;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final restored = await _apiClient.restoreSession();
    if (!mounted) return;
    setState(() {
      _session = restored;
      _restoring = false;
    });
  }

  Future<void> _signOut() async {
    await _apiClient.logout();
    if (!mounted) return;
    setState(() {
      _session = null;
      _offlineDemo = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, mode, _) {
        AppColors.isDark = mode == ThemeMode.dark;
        return MaterialApp(
          title: 'WorkOps — Work & Site Management',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            FlutterQuillLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('en'),
          ],
          home: KeyedSubtree(
            key: ValueKey(mode),
            child: _restoring
                ? Scaffold(
                    backgroundColor: AppColors.pageBg,
                    body: const Center(child: CircularProgressIndicator()),
                  )
                : _session != null
                    ? DashboardShell(
                        apiClient: _apiClient,
                        session: _session,
                        onSignOut: _signOut,
                      )
                    : _offlineDemo
                        ? DashboardShell(onSignOut: _signOut)
                        : LoginScreen(
                            apiClient: _apiClient,
                            onLoggedIn: (s) => setState(() => _session = s),
                            onContinueOfflineDemo: () =>
                                setState(() => _offlineDemo = true),
                          ),
          ),
        );
      },
    );
  }
}
