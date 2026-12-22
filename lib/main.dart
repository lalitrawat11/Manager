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
    return MaterialApp(
      title: 'WorkOps — Work & Site Management',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en'),
      ],
      home: _session != null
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
    );
  }
}
