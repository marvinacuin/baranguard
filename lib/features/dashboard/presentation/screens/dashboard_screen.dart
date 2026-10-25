import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../pages/home_screen.dart';
import '../pages/report_screen.dart';
import '../pages/profile_screen.dart';
import 'package:baranguard/features/map/presentation/screens/map_screen.dart';
import 'package:baranguard/features/moderation/citizen_reporting_access.dart';
import 'package:baranguard/features/reports/presentation/screens/report_screen.dart'
    as submit_report;

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  void _diag(String event) {
    if (kDebugMode) {
      debugPrint(
        '[BG_NAV_DIAG] ${DateTime.now().toIso8601String()} '
        'Dashboard#${identityHashCode(this)} $event',
      );
    }
  }

  static const _minimumOpeningDuration = Duration(milliseconds: 350);

  int _selectedPageIndex = 0;
  bool _isOpeningReport = false;
  final _expirationCheck = SuspensionExpirationCheckCoordinator(
    CitizenReportingAccessService(),
  );
  StreamSubscription<User?>? _expirationAuth;

  @override
  void initState() {
    super.initState();
    _diag('initState selectedTab=$_selectedPageIndex');
    WidgetsBinding.instance.addObserver(this);
    _expirationAuth = FirebaseAuth.instance.authStateChanges().listen((user) {
      unawaited(_expirationCheck.check(user?.uid));
    });
    unawaited(_expirationCheck.check(FirebaseAuth.instance.currentUser?.uid));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _diag('lifecycle=${state.name} selectedTab=$_selectedPageIndex');
    if (state == AppLifecycleState.resumed) {
      unawaited(_expirationCheck.check(FirebaseAuth.instance.currentUser?.uid));
    }
  }

  @override
  void dispose() {
    _diag('dispose selectedTab=$_selectedPageIndex');
    WidgetsBinding.instance.removeObserver(this);
    _expirationAuth?.cancel();
    _expirationCheck.dispose();
    super.dispose();
  }

  final _pages = const [
    HomeScreen(),
    MapScreen(showAppBar: false),
    ReportScreen(),
    ProfileScreen(showAppBar: false),
  ];

  int get _selectedNavigationIndex => switch (_selectedPageIndex) {
    0 => 0,
    1 => 1,
    2 => 3,
    3 => 4,
    _ => 0,
  };

  Future<void> _openReport() async {
    if (_isOpeningReport) return;
    final openingTimer = Stopwatch()..start();
    setState(() => _isOpeningReport = true);
    try {
      final remaining = _minimumOpeningDuration - openingTimer.elapsed;
      if (remaining > Duration.zero) {
        await Future<void>.delayed(remaining);
      }
      if (!mounted) return;
      setState(() => _isOpeningReport = false);
      _diag('report route push selectedTab=$_selectedPageIndex');
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const submit_report.ReportScreen()),
      );
      _diag(
        'report route returned mounted=$mounted selectedTab=$_selectedPageIndex',
      );
    } finally {
      if (mounted && _isOpeningReport) {
        setState(() => _isOpeningReport = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _diag('build selectedTab=$_selectedPageIndex');
    return Scaffold(
      appBar: AppBar(title: const Text("BARANGUARD")),

      body: _pages[_selectedPageIndex],

      bottomNavigationBar: ReportingAccessGate(
        onAllowed: _openReport,
        builder: (context, suspended, onReportTap) => NavigationBar(
          height: 92,
          selectedIndex: _selectedNavigationIndex,

          onDestinationSelected: (index) {
            if (index == 2) {
              if (!_isOpeningReport) onReportTap();
              return;
            }

            final pageIndex = switch (index) {
              0 => 0,
              1 => 1,
              3 => 2,
              4 => 3,
              _ => _selectedPageIndex,
            };
            _diag('tab-select before=$_selectedPageIndex next=$pageIndex');
            setState(() {
              _selectedPageIndex = pageIndex;
            });
            _diag('tab-select after=$_selectedPageIndex');
          },
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home), label: "Home"),
            const NavigationDestination(icon: Icon(Icons.map), label: "Map"),
            NavigationDestination(
              icon: Container(
                width: 70,
                height: 70,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                ),
                child: _isOpeningReport
                    ? const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : Icon(
                        suspended ? Icons.lock_clock_outlined : Icons.add,
                        color: Colors.white,
                        size: 32,
                      ),
              ),
              label: "",
              tooltip: suspended
                  ? "Reporting temporarily unavailable"
                  : "Submit a report",
            ),
            const NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              label: "Reports",
            ),
            const NavigationDestination(
              icon: Icon(Icons.person),
              label: "Profile",
            ),
          ],
        ),
      ),
    );
  }
}
