import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';

import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'features/auth/presentation/screens/auth_wrapper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (kDebugMode) {
    debugPrint('[BG_NAV_DIAG] ${DateTime.now().toIso8601String()} main runApp');
  }
  runApp(const BaranguardApp());
}

class BaranguardApp extends StatelessWidget {
  const BaranguardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'BARANGUARD',
      theme: AppTheme.lightTheme,
      home: const AuthWrapper(),
      navigatorObservers: [if (kDebugMode) _bgNavDiagnosticObserver],
      //home: const AdminMainScreen(),
    );
  }
}

final _bgNavDiagnosticObserver = _BgNavDiagnosticObserver();

class _BgNavDiagnosticObserver extends NavigatorObserver {
  String _id(Route<dynamic>? route) => route == null
      ? 'none'
      : '${route.runtimeType}#${identityHashCode(route)}';

  void _diag(String event) {
    if (kDebugMode) {
      debugPrint(
        '[BG_NAV_DIAG] ${DateTime.now().toIso8601String()} Navigator $event',
      );
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _diag('push route=${_id(route)} previous=${_id(previousRoute)}');
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _diag('pop route=${_id(route)} previous=${_id(previousRoute)}');
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _diag('replace old=${_id(oldRoute)} new=${_id(newRoute)}');
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _diag('remove route=${_id(route)} previous=${_id(previousRoute)}');
  }

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    _diag('gesture-start route=${_id(route)} previous=${_id(previousRoute)}');
  }

  @override
  void didStopUserGesture() {
    _diag('gesture-stop');
  }
}
